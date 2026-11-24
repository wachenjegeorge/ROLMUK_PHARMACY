from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()

@router.post("/", response_model=schemas.PurchaseOrderOut, status_code=201)
def create_purchase_order(
    order: schemas.PurchaseOrderCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_roles(["admin", "pharmacist", "agrovet"]))
):
    # Calculate total
    total = sum(item.quantity * item.buying_price for item in order.items)
    db_order = models.PurchaseOrder(
        supplier_id=order.supplier_id,
        user_id=current_user.id,
        status="PENDING",
        total_amount=total,
        note=order.note
    )
    db.add(db_order)
    db.flush()

    for item in order.items:
        db.add(models.PurchaseOrderItem(
            purchase_order_id=db_order.id,
            product_id=item.product_id,
            quantity=item.quantity,
            buying_price=item.buying_price,
            selling_price=item.selling_price,
            batch_number=item.batch_number,
            expiry_date=item.expiry_date
        ))

    db.commit()
    db.refresh(db_order)
    return db_order

@router.get("/", response_model=List[schemas.PurchaseOrderOut])
def list_purchase_orders(
    status: Optional[str] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    query = db.query(models.PurchaseOrder)
    if status:
        query = query.filter(models.PurchaseOrder.status == status)
    return query.order_by(models.PurchaseOrder.order_date.desc()).all()

@router.get("/{order_id}", response_model=schemas.PurchaseOrderOut)
def get_purchase_order(
    order_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    order = db.query(models.PurchaseOrder).filter(models.PurchaseOrder.id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Purchase order not found")
    return order

@router.post("/{order_id}/receive", response_model=schemas.PurchaseOrderOut)
def receive_purchase_order(
    order_id: int,
    receive_data: schemas.PurchaseOrderReceive,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_roles(["admin", "pharmacist", "agrovet"]))
):
    order = db.query(models.PurchaseOrder).filter(models.PurchaseOrder.id == order_id).first()
    if not order:
        raise HTTPException(status_code=404, detail="Purchase order not found")

    for item_update in receive_data.items:
        item_id = item_update.get("item_id")
        received_qty = item_update.get("received_quantity", 0)
        if received_qty <= 0:
            continue

        po_item = db.query(models.PurchaseOrderItem).filter(models.PurchaseOrderItem.id == item_id).first()
        if not po_item or po_item.purchase_order_id != order.id:
            raise HTTPException(status_code=400, detail=f"Invalid item {item_id}")

        # Update received quantity
        po_item.received_quantity = received_qty

        # Increase product stock
        product = po_item.product
        product.quantity += received_qty
        if po_item.buying_price:
            product.buying_price = po_item.buying_price
        if po_item.selling_price:
            product.price = po_item.selling_price

        # Add batch if batch_number and expiry provided
        if po_item.batch_number and po_item.expiry_date:
            db.add(models.ProductBatch(
                product_id=product.id,
                batch_number=po_item.batch_number,
                quantity=received_qty,
                expiry_date=po_item.expiry_date,
                buying_price=po_item.buying_price,
                selling_price=po_item.selling_price or product.price
            ))

        db.add(models.StockHistory(
            product_id=product.id,
            action="STOCK_IN",
            quantity=received_qty,
            note=f"Received from PO #{order.id}"
        ))

    # If all items fully received, mark as RECEIVED
    all_received = all(item.received_quantity >= item.quantity for item in order.items)
    if all_received:
        order.status = "RECEIVED"

    db.commit()
    db.refresh(order)
    return order