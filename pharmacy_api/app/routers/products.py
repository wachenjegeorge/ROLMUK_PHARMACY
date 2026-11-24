import uuid
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import Optional, List
from datetime import datetime, date, timedelta
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()


def generate_product_code():
    return "DRUG-" + uuid.uuid4().hex[:6].upper()


def get_product_or_404(db: Session, product_id: int):
    product = db.query(models.Product).filter(models.Product.id == product_id).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    return product


# ---------- LIST PRODUCTS ----------
@router.get("/", response_model=List[schemas.ProductOut])
def list_products(
    search: Optional[str] = Query(None),
    category: Optional[str] = Query(None),
    supplier: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    query = db.query(models.Product).filter(models.Product.is_active == True)
    if search:
        query = query.filter(
            (models.Product.name.ilike(f"%{search}%")) |
            (models.Product.product_code.ilike(f"%{search}%")) |
            (models.Product.barcode.ilike(f"%{search}%"))
        )
    if category:
        query = query.filter(models.Product.category == category)
    if supplier:
        query = query.filter(models.Product.supplier == supplier)
    products = query.order_by(models.Product.name).all()
    return products


# ---------- BULK IMPORT ----------
@router.post("/bulk_import", response_model=schemas.BulkImportResult)
def bulk_import_products(
    items: List[schemas.BulkImportItem],
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    ),
):
    if not items:
        raise HTTPException(status_code=400, detail="No items provided")

    products_created = 0
    batches_created = 0
    batches_updated = 0
    errors: List[str] = []
    touched_product_ids = set()

    for idx, item in enumerate(items, start=1):
        try:
            # 1) Find or create product
            product = None
            if item.barcode:
                product = db.query(models.Product).filter(
                    models.Product.barcode == item.barcode
                ).first()

            if not product:
                product = db.query(models.Product).filter(
                    func.lower(models.Product.name) == item.product_name.lower().strip(),
                    models.Product.category == (item.category or "Drug"),
                ).first()

            if not product:
                product = models.Product(
                    name=item.product_name.strip(),
                    product_code=generate_product_code(),
                    barcode=item.barcode,
                    category=item.category or "Drug",
                    buying_price=item.buying_price,
                    price=item.selling_price,
                    quantity=0,  # updated after batch
                    reorder_level=item.reorder_level or 5,
                    supplier=item.supplier,
                    vat_applicable=(
                        item.vat_applicable if item.vat_applicable is not None else True
                    ),
                    controlled=(
                        item.controlled if item.controlled is not None else False
                    ),
                    max_allowed=item.max_allowed or 0,
                    molecule_id=item.molecule_id,
                    is_active=True,
                )
                db.add(product)
                db.flush()
                products_created += 1

            # 2) Find or create batch
            batch_number = item.batch_number or (
                f"BULK-{datetime.now().strftime('%Y%m%d')}-{product.id}"
            )

            batch = db.query(models.ProductBatch).filter(
                models.ProductBatch.product_id == product.id,
                models.ProductBatch.batch_number == batch_number,
                models.ProductBatch.expiry_date == item.expiry_date,
            ).first()

            if batch:
                batch.quantity += item.quantity
                batch.buying_price = item.buying_price
                batch.selling_price = item.selling_price
                if item.supplier:
                    batch.supplier = item.supplier
                batches_updated += 1
            else:
                batch = models.ProductBatch(
                    product_id=product.id,
                    batch_number=batch_number,
                    quantity=item.quantity,
                    expiry_date=item.expiry_date,
                    buying_price=item.buying_price,
                    selling_price=item.selling_price,
                    supplier=item.supplier,
                )
                db.add(batch)
                batches_created += 1

            # 3) Log stock history
            db.add(models.StockHistory(
                product_id=product.id,
                action="BULK_IMPORT",
                quantity=item.quantity,
                note=(
                    f"Batch {batch_number} | Supplier: {item.supplier or 'N/A'} | "
                    f"Expiry: {item.expiry_date}"
                ),
            ))

            # 4) Update product default prices
            product.buying_price = item.buying_price
            product.price = item.selling_price
            if item.supplier:
                product.supplier = item.supplier
            product.last_updated = datetime.utcnow()

            touched_product_ids.add(product.id)

        except Exception as e:
            errors.append(f"Row {idx}: {str(e)}")
            continue

    # 5) Recalculate quantities for touched products
    for pid in touched_product_ids:
        total = (
            db.query(func.coalesce(func.sum(models.ProductBatch.quantity), 0))
            .filter(models.ProductBatch.product_id == pid)
            .scalar()
        )
        product = db.query(models.Product).filter(models.Product.id == pid).first()
        if product:
            product.quantity = int(total)

    db.commit()

    return schemas.BulkImportResult(
        total_processed=len(items),
        products_created=products_created,
        batches_created=batches_created,
        batches_updated=batches_updated,
        errors=errors,
    )


# ---------- LOW STOCK ----------
@router.get("/low_stock", response_model=List[schemas.ProductOut])
def low_stock(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    products = db.query(models.Product).filter(
        models.Product.is_active == True,
        models.Product.quantity <= models.Product.reorder_level
    ).all()
    return products


# ---------- EXPIRING BATCHES ----------
@router.get("/batches/expiring", response_model=List[schemas.ProductBatchOut])
def expiring_batches(
    days: int = Query(30, description="Days until expiry"),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    target_date = date.today() + timedelta(days=days)
    batches = db.query(models.ProductBatch).filter(
        models.ProductBatch.expiry_date <= target_date,
        models.ProductBatch.expiry_date >= date.today(),
        models.ProductBatch.quantity > 0
    ).all()
    return batches


# ---------- GET BY BARCODE ----------
@router.get("/barcode/{barcode}", response_model=schemas.ProductOut)
def get_by_barcode(
    barcode: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    product = db.query(models.Product).filter(models.Product.barcode == barcode).first()
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    return product


# ---------- GET PRODUCT ----------
@router.get("/{product_id}", response_model=schemas.ProductOut)
def get_product(
    product_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    return get_product_or_404(db, product_id)


# ---------- CREATE PRODUCT ----------
@router.post("/", response_model=schemas.ProductOut, status_code=201)
def create_product(
    product: schemas.ProductCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    )
):
    code = product.product_code or generate_product_code()
    exists = db.query(models.Product).filter(
        models.Product.product_code == code
    ).first()
    if exists:
        raise HTTPException(status_code=400, detail="Product code already exists")
    if product.barcode:
        barcode_exists = db.query(models.Product).filter(
            models.Product.barcode == product.barcode
        ).first()
        if barcode_exists:
            raise HTTPException(status_code=400, detail="Barcode already exists")

    db_product = models.Product(
        name=product.name,
        product_code=code,
        barcode=product.barcode,
        category=product.category,
        buying_price=product.buying_price,
        price=product.price,
        quantity=product.quantity,
        reorder_level=product.reorder_level,
        supplier=product.supplier,
        supplier_invoice=product.supplier_invoice,
        vat_applicable=product.vat_applicable,
        controlled=product.controlled,
        max_allowed=product.max_allowed,
        molecule_id=product.molecule_id,
        is_active=True
    )
    db.add(db_product)
    db.commit()
    db.refresh(db_product)

    if product.quantity > 0:
        db.add(models.StockHistory(
            product_id=db_product.id,
            action="INITIAL",
            quantity=product.quantity,
            note="Initial stock"
        ))
        db.commit()
        db.refresh(db_product)

    return db_product


# ---------- UPDATE PRODUCT ----------
@router.put("/{product_id}", response_model=schemas.ProductOut)
def update_product(
    product_id: int,
    product_update: schemas.ProductUpdate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    )
):
    product = get_product_or_404(db, product_id)
    update_data = product_update.dict(exclude_unset=True)
    for field, value in update_data.items():
        setattr(product, field, value)
    product.last_updated = datetime.utcnow()
    db.commit()
    db.refresh(product)
    return product


# ---------- DELETE (SOFT) ----------
@router.delete("/{product_id}", status_code=204)
def delete_product(
    product_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_role("admin"))
):
    product = get_product_or_404(db, product_id)
    product.is_active = False
    db.commit()
    return {"message": "Product deactivated"}


# ---------- STOCK IN ----------
@router.post("/{product_id}/stock_in")
def stock_in(
    product_id: int,
    quantity: int,
    buying_price: Optional[float] = None,
    selling_price: Optional[float] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    )
):
    if quantity <= 0:
        raise HTTPException(status_code=400, detail="Quantity must be positive")
    product = get_product_or_404(db, product_id)
    product.quantity += quantity
    if buying_price is not None:
        product.buying_price = buying_price
    if selling_price is not None:
        product.price = selling_price
    db.add(models.StockHistory(
        product_id=product.id,
        action="STOCK_IN",
        quantity=quantity,
        note=f"Stocked in by {current_user.username}"
    ))
    db.commit()
    db.refresh(product)
    return product


# ---------- STOCK OUT ----------
@router.post("/{product_id}/stock_out")
def stock_out(
    product_id: int,
    quantity: int,
    note: Optional[str] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    )
):
    if quantity <= 0:
        raise HTTPException(status_code=400, detail="Quantity must be positive")
    product = get_product_or_404(db, product_id)
    if quantity > product.quantity:
        raise HTTPException(status_code=400, detail="Insufficient stock")
    product.quantity -= quantity
    db.add(models.StockHistory(
        product_id=product.id,
        action="STOCK_OUT",
        quantity=quantity,
        note=note or f"Stock out by {current_user.username}"
    ))
    db.commit()
    db.refresh(product)
    return product


# ---------- CREATE BATCH ----------
@router.post("/{product_id}/batches", response_model=schemas.ProductBatchOut, status_code=201)
def create_batch(
    product_id: int,
    batch: schemas.ProductBatchCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    )
):
    product = get_product_or_404(db, product_id)
    if batch.quantity <= 0:
        raise HTTPException(status_code=400, detail="Quantity must be positive")

    db_batch = models.ProductBatch(
        product_id=product.id,
        batch_number=batch.batch_number,
        quantity=batch.quantity,
        expiry_date=batch.expiry_date,
        buying_price=batch.buying_price if batch.buying_price is not None else product.buying_price,
        selling_price=batch.selling_price if batch.selling_price is not None else product.price,
        supplier=batch.supplier,
    )
    db.add(db_batch)

    product.quantity += batch.quantity
    if batch.buying_price is not None:
        product.buying_price = batch.buying_price
    if batch.selling_price is not None:
        product.price = batch.selling_price

    db.add(models.StockHistory(
        product_id=product.id,
        action="STOCK_IN",
        quantity=batch.quantity,
        note=f"Batch {batch.batch_number} added by {current_user.username}"
    ))

    db.commit()
    db.refresh(db_batch)
    return db_batch


# ---------- LIST BATCHES FOR PRODUCT ----------
@router.get("/{product_id}/batches", response_model=List[schemas.ProductBatchOut])
def list_batches(
    product_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    product = get_product_or_404(db, product_id)
    batches = db.query(models.ProductBatch).filter(
        models.ProductBatch.product_id == product.id
    ).order_by(models.ProductBatch.expiry_date).all()
    return batches