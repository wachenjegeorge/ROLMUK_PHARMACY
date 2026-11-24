from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import Optional, List
from datetime import datetime, date
import uuid
from ..database import get_db
from .. import models, schemas, dependencies
from ..utils.receipt import generate_receipt_pdf

router = APIRouter()

# Sentinel expiry for legacy batches (products added before batch tracking)
LEGACY_EXPIRY = date(2099, 12, 31)


def generate_invoice_no():
    return f"INV-{datetime.now().strftime('%Y%m%d%H%M%S')}-{uuid.uuid4().hex[:4].upper()}"


def calculate_vat(price: float, quantity: int, vat_applicable: bool) -> float:
    if vat_applicable:
        return (price * quantity) * 0.16  # Kenya VAT 16%
    return 0.0


# ============================================================
# FEFO — First-Expired-First-Out deduction
# ============================================================
def _ensure_legacy_batch(db: Session, product: models.Product):
    """If a product has stock but no batches (legacy data), create a single
    'LEGACY' batch so FEFO has something to deduct from."""
    active_batches = db.query(models.ProductBatch).filter(
        models.ProductBatch.product_id == product.id,
        models.ProductBatch.quantity > 0,
    ).count()
    if active_batches == 0 and product.quantity > 0:
        db.add(models.ProductBatch(
            product_id=product.id,
            batch_number=f"LEGACY-{product.id}",
            quantity=product.quantity,
            expiry_date=LEGACY_EXPIRY,
            buying_price=product.buying_price or 0,
            selling_price=product.price or 0,
            supplier=product.supplier,
        ))
        db.flush()


def deduct_stock_fefo(
    db: Session,
    product: models.Product,
    quantity: int,
    invoice_no: str,
) -> List[dict]:
    """
    Deduct `quantity` units from the product's batches, oldest expiry first.
    Returns a list of deductions:
        [{batch_id, batch_number, qty, buying_price, expiry_date}, ...]
    Raises HTTPException on insufficient stock.
    """
    if quantity <= 0:
        raise HTTPException(status_code=400, detail="Quantity must be positive")

    _ensure_legacy_batch(db, product)

    batches = db.query(models.ProductBatch).filter(
        models.ProductBatch.product_id == product.id,
        models.ProductBatch.quantity > 0,
    ).order_by(models.ProductBatch.expiry_date.asc(), models.ProductBatch.id.asc()).all()

    total_available = sum(b.quantity for b in batches)
    if total_available < quantity:
        raise HTTPException(
            status_code=400,
            detail=f"Insufficient batch stock for {product.name} "
                   f"(have {total_available}, need {quantity})",
        )

    remaining = quantity
    deductions: List[dict] = []

    for batch in batches:
        if remaining <= 0:
            break
        take = min(batch.quantity, remaining)
        batch.quantity -= take
        remaining -= take
        deductions.append({
            "batch_id": batch.id,
            "batch_number": batch.batch_number,
            "qty": take,
            "buying_price": float(batch.buying_price or product.buying_price or 0),
            "expiry_date": batch.expiry_date,
        })

    # Update aggregate product quantity
    product.quantity -= quantity

    return deductions


# ============================================================
# SALE CREATION (FEFO)
# ============================================================
@router.post("/", response_model=schemas.SaleOut, status_code=201)
def create_sale(
    sale_data: schemas.SaleCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    if not sale_data.items:
        raise HTTPException(status_code=400, detail="No items in sale")

    invoice_no = generate_invoice_no()
    subtotal = 0.0
    total_vat = 0.0
    sale_items: List[models.SaleItem] = []

    for item in sale_data.items:
        product = db.query(models.Product).filter(
            models.Product.id == item.product_id
        ).first()
        if not product:
            raise HTTPException(status_code=404, detail=f"Product {item.product_id} not found")
        if not product.is_active:
            raise HTTPException(status_code=400, detail=f"Product {product.name} is inactive")
        if item.quantity <= 0:
            raise HTTPException(status_code=400, detail="Quantity must be positive")
        if item.quantity > product.quantity:
            raise HTTPException(
                status_code=400,
                detail=f"Insufficient stock for {product.name}",
            )

        # ---- FEFO deduction ----
        deductions = deduct_stock_fefo(db, product, item.quantity, invoice_no)

        for d in deductions:
            sub_qty = d["qty"]
            line_total = float(product.price) * sub_qty
            line_vat = calculate_vat(float(product.price), sub_qty, product.vat_applicable)
            subtotal += line_total
            total_vat += line_vat

            db.add(models.StockHistory(
                product_id=product.id,
                action="SALE",
                quantity=-sub_qty,
                note=f"Sale {invoice_no} | Batch {d['batch_number']} "
                     f"(exp {d['expiry_date']})",
            ))

            sale_items.append(models.SaleItem(
                product_id=product.id,
                quantity=sub_qty,
                price=product.price,
                buying_price=d["buying_price"],
                vat=line_vat,
                controlled=product.controlled,
                customer_name=item.customer_name,
                customer_code=item.customer_code,
                prescription_file=item.prescription_file,
                batch_id=d["batch_id"],
            ))

        # Controlled drug log (once per original line)
        if product.controlled:
            db.add(models.ControlledDispense(
                product_id=product.id,
                customer_name=item.customer_name,
                customer_code=item.customer_code,
                max_allowed=product.max_allowed,
                dispensed=item.quantity,
                file_path=item.prescription_file,
                date=datetime.now(),
            ))

    discount = max(0.0, sale_data.discount)
    total = subtotal + total_vat - discount

    db_sale = models.Sale(
        invoice_no=invoice_no,
        total=total,
        vat=total_vat,
        discount=discount,
        payment_method=sale_data.payment_method,
        cashier_id=current_user.id,
        customer_name=sale_data.customer_name,
        customer_phone=sale_data.customer_phone,
        date=datetime.now(),
    )
    db.add(db_sale)
    db.flush()

    for si in sale_items:
        si.sale_id = db_sale.id
        db.add(si)

    db.commit()
    db.refresh(db_sale)
    return db_sale


# ============================================================
# LIST / GET SALES
# ============================================================
@router.get("/", response_model=List[schemas.SaleOut])
def list_sales(
    from_date: Optional[str] = Query(None, description="YYYY-MM-DD"),
    to_date: Optional[str] = Query(None, description="YYYY-MM-DD"),
    search: Optional[str] = Query(None, description="Search invoice number"),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    query = db.query(models.Sale)
    if from_date:
        query = query.filter(models.Sale.date >= datetime.strptime(from_date, "%Y-%m-%d"))
    if to_date:
        query = query.filter(models.Sale.date <= datetime.strptime(to_date + " 23:59:59", "%Y-%m-%d %H:%M:%S"))
    if search:
        query = query.filter(models.Sale.invoice_no.ilike(f"%{search}%"))
    return query.order_by(models.Sale.date.desc()).all()


@router.get("/{sale_id}", response_model=schemas.SaleOut)
def get_sale(
    sale_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    sale = db.query(models.Sale).filter(models.Sale.id == sale_id).first()
    if not sale:
        raise HTTPException(status_code=404, detail="Sale not found")
    return sale


@router.get("/{sale_id}/receipt")
def get_receipt(
    sale_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    sale = db.query(models.Sale).filter(models.Sale.id == sale_id).first()
    if not sale:
        raise HTTPException(status_code=404, detail="Sale not found")
    items = db.query(models.SaleItem).filter(models.SaleItem.sale_id == sale_id).all()
    pdf_buffer = generate_receipt_pdf(sale, items)
    return StreamingResponse(
        pdf_buffer,
        media_type="application/pdf",
        headers={"Content-Disposition": f"inline; filename=receipt_{sale.invoice_no}.pdf"}
    )