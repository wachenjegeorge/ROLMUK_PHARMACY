from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import Optional, List
from datetime import datetime
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()


# ------------------------------------------------------------
# HELPERS
# ------------------------------------------------------------
def _get_stock_take_or_404(db: Session, st_id: int) -> models.StockTake:
    st = db.query(models.StockTake).filter(models.StockTake.id == st_id).first()
    if not st:
        raise HTTPException(status_code=404, detail="Stock take not found")
    return st


def _recalc_totals(db: Session, st: models.StockTake) -> None:
    """Recompute aggregate totals from items (used on submit/apply)."""
    items = db.query(models.StockTakeItem).filter(
        models.StockTakeItem.stock_take_id == st.id
    ).all()

    total_items = len(items)
    expected_units = 0
    counted_units = 0
    variance_units = 0
    variance_value = 0.0

    for it in items:
        expected_units += it.expected_qty or 0
        if it.counted_qty is not None:
            counted_units += it.counted_qty
        if it.variance is not None:
            variance_units += it.variance
        if it.variance_value is not None:
            variance_value += float(it.variance_value or 0)

    st.total_items = total_items
    st.total_expected_units = expected_units
    st.total_counted_units = counted_units
    st.total_variance_units = variance_units
    st.total_variance_value = variance_value


def _enrich(st: models.StockTake, with_items: bool = True) -> dict:
    return {
        "id": st.id,
        "user_id": st.user_id,
        "user_name": (
            st.user.full_name or st.user.username if st.user else None
        ),
        "started_at": st.started_at,
        "completed_at": st.completed_at,
        "applied_at": st.applied_at,
        "status": st.status,
        "category_filter": st.category_filter,
        "supplier_filter": st.supplier_filter,
        "notes": st.notes,
        "total_items": st.total_items or 0,
        "total_expected_units": st.total_expected_units or 0,
        "total_counted_units": st.total_counted_units or 0,
        "total_variance_units": st.total_variance_units or 0,
        "total_variance_value": float(st.total_variance_value or 0),
        "items": [schemas.StockTakeItemOut.model_validate(i).model_dump()
                  if False else
                  {
                      "id": i.id,
                      "product_id": i.product_id,
                      "batch_id": i.batch_id,
                      "product_name": i.product_name,
                      "product_code": i.product_code,
                      "batch_number": i.batch_number,
                      "expiry_date": i.expiry_date.isoformat()
                          if i.expiry_date else None,
                      "buying_price": float(i.buying_price or 0),
                      "expected_qty": i.expected_qty or 0,
                      "counted_qty": i.counted_qty,
                      "variance": i.variance,
                      "variance_value": float(i.variance_value)
                          if i.variance_value is not None else None,
                      "notes": i.notes,
                  } for i in st.items] if with_items else [],
    }


# ------------------------------------------------------------
# START STOCK TAKE
# ------------------------------------------------------------
@router.post("/", status_code=201)
def start_stock_take(
    payload: schemas.StockTakeStartRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    ),
):
    # Block if a DRAFT already exists for this user
    existing = db.query(models.StockTake).filter(
        models.StockTake.user_id == current_user.id,
        models.StockTake.status == "DRAFT",
    ).first()
    if existing:
        raise HTTPException(
            status_code=400,
            detail=(
                f"You have an open stock take (ID {existing.id}). "
                "Finish or cancel it before starting a new one."
            ),
        )

    st = models.StockTake(
        user_id=current_user.id,
        status="DRAFT",
        category_filter=payload.category_filter,
        supplier_filter=payload.supplier_filter,
        notes=payload.notes,
    )
    db.add(st)
    db.flush()

    # Build the sheet — one line per active batch
    q = db.query(models.ProductBatch).join(
        models.Product, models.ProductBatch.product_id == models.Product.id
    ).filter(models.Product.is_active == True)

    if payload.category_filter:
        q = q.filter(models.Product.category == payload.category_filter)
    if payload.supplier_filter:
        q = q.filter(models.ProductBatch.supplier == payload.supplier_filter)

    if not payload.include_zero_stock:
        q = q.filter(models.ProductBatch.quantity > 0)

    batches = q.order_by(
        models.Product.name.asc(),
        models.ProductBatch.expiry_date.asc(),
    ).all()

    for b in batches:
        product = b.product
        expected = b.quantity or 0
        db.add(models.StockTakeItem(
            stock_take_id=st.id,
            product_id=b.product_id,
            batch_id=b.id,
            product_name=product.name if product else "Unknown",
            product_code=product.product_code if product else None,
            batch_number=b.batch_number,
            expiry_date=b.expiry_date,
            buying_price=float(b.buying_price or 0),
            expected_qty=expected,
            counted_qty=None,
            variance=None,
            variance_value=None,
        ))

    _recalc_totals(db, st)
    db.commit()
    db.refresh(st)
    return _enrich(st, with_items=True)


# ------------------------------------------------------------
# LIST STOCK TAKES
# ------------------------------------------------------------
@router.get("/")
def list_stock_takes(
    limit: int = Query(30, ge=1, le=200),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    q = db.query(models.StockTake)

    # Non-admins see only their own history
    if not (current_user.role and current_user.role.name == "admin"):
        q = q.filter(models.StockTake.user_id == current_user.id)

    sts = q.order_by(models.StockTake.started_at.desc()).limit(limit).all()
    return [_enrich(s, with_items=False) for s in sts]


# ------------------------------------------------------------
# GET ONE
# ------------------------------------------------------------
@router.get("/{st_id}")
def get_stock_take(
    st_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    st = _get_stock_take_or_404(db, st_id)
    return _enrich(st, with_items=True)


# ------------------------------------------------------------
# SUBMIT COUNTS (save draft or finalize)
# ------------------------------------------------------------
@router.post("/{st_id}/submit")
def submit_stock_take(
    st_id: int,
    payload: schemas.StockTakeSubmitRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    ),
):
    st = _get_stock_take_or_404(db, st_id)
    if st.status in ("APPLIED", "CANCELLED"):
        raise HTTPException(
            status_code=400,
            detail=f"Cannot edit a {st.status} stock take",
        )
    if st.user_id != current_user.id and not (
        current_user.role and current_user.role.name == "admin"
    ):
        raise HTTPException(status_code=403, detail="Not your stock take")

    # Map of item_id -> submitted row
    incoming = {row.item_id: row for row in payload.items}

    items = db.query(models.StockTakeItem).filter(
        models.StockTakeItem.stock_take_id == st.id
    ).all()

    for it in items:
        row = incoming.get(it.id)
        if row is None:
            continue
        if row.counted_qty < 0:
            raise HTTPException(
                status_code=400,
                detail=f"Negative count not allowed (item {it.id})",
            )
        it.counted_qty = row.counted_qty
        it.variance = (row.counted_qty or 0) - (it.expected_qty or 0)
        it.variance_value = float(it.buying_price or 0) * it.variance
        if row.notes is not None:
            it.notes = row.notes

    if payload.finalize:
        st.status = "COMPLETED"
        st.completed_at = datetime.utcnow()

    _recalc_totals(db, st)
    db.commit()
    db.refresh(st)
    return _enrich(st, with_items=True)


# ------------------------------------------------------------
# APPLY VARIANCES TO STOCK
# ------------------------------------------------------------
@router.post("/{st_id}/apply")
def apply_stock_take(
    st_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist"])
    ),
):
    st = _get_stock_take_or_404(db, st_id)
    if st.status == "APPLIED":
        raise HTTPException(status_code=400, detail="Already applied")
    if st.status == "CANCELLED":
        raise HTTPException(status_code=400, detail="Cannot apply a cancelled stock take")
    if st.status != "COMPLETED":
        raise HTTPException(
            status_code=400,
            detail="Finalize the count first (submit with finalize=true)",
        )

    items = db.query(models.StockTakeItem).filter(
        models.StockTakeItem.stock_take_id == st.id
    ).all()

    # Track affected products to recompute aggregate quantity
    touched_products = set()

    for it in items:
        if it.counted_qty is None:
            continue  # skip uncounted lines

        batch = db.query(models.ProductBatch).filter(
            models.ProductBatch.id == it.batch_id
        ).first()
        if not batch:
            continue

        delta = (it.counted_qty or 0) - (batch.quantity or 0)
        if delta == 0:
            continue

        batch.quantity = it.counted_qty
        touched_products.add(it.product_id)

        db.add(models.StockHistory(
            product_id=it.product_id,
            action="STOCK_TAKE",
            quantity=delta,
            note=(
                f"Stock take #{st.id} | Batch {it.batch_number} | "
                f"{'SHORT' if delta < 0 else 'OVER'} {abs(delta)} units | "
                f"Value KSh {abs(float(it.variance_value or 0)):.2f}"
            ),
        ))

    # Recompute aggregate product quantities
    for pid in touched_products:
        total = db.query(func.coalesce(func.sum(models.ProductBatch.quantity), 0)).filter(
            models.ProductBatch.product_id == pid
        ).scalar()
        product = db.query(models.Product).filter(models.Product.id == pid).first()
        if product:
            product.quantity = int(total or 0)

    st.status = "APPLIED"
    st.applied_at = datetime.utcnow()

    db.commit()
    db.refresh(st)
    return _enrich(st, with_items=True)


# ------------------------------------------------------------
# CANCEL / DELETE DRAFT
# ------------------------------------------------------------
@router.delete("/{st_id}", status_code=204)
def cancel_stock_take(
    st_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    ),
):
    st = _get_stock_take_or_404(db, st_id)
    if st.status == "APPLIED":
        raise HTTPException(
            status_code=400,
            detail="Applied stock takes cannot be deleted (audit trail)",
        )
    if st.user_id != current_user.id and not (
        current_user.role and current_user.role.name == "admin"
    ):
        raise HTTPException(status_code=403, detail="Not your stock take")

    db.delete(st)
    db.commit()
    return None