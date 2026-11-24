from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()


@router.post("/", response_model=schemas.ReturnRefundOut, status_code=201)
def create_return(
    return_data: schemas.ReturnRefundCreate,
    db: Session = Depends(get_db),
    # WIDENED: pharmacist + admin can also reverse a sale
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "cashier"])
    ),
):
    sale = db.query(models.Sale).filter(
        models.Sale.id == return_data.original_sale_id
    ).first()
    if not sale:
        raise HTTPException(status_code=404, detail="Original sale not found")

    total_refund = 0.0
    items_to_add = []
    for item in return_data.items:
        sale_item = db.query(models.SaleItem).filter(
            models.SaleItem.id == item.sale_item_id
        ).first()
        if not sale_item or sale_item.sale_id != sale.id:
            raise HTTPException(
                status_code=400, detail=f"Invalid sale item {item.sale_item_id}"
            )
        if item.quantity <= 0 or item.quantity > sale_item.quantity:
            raise HTTPException(
                status_code=400,
                detail=f"Invalid quantity for sale item {item.sale_item_id}",
            )

        refund_amount = float(sale_item.price) * item.quantity
        total_refund += refund_amount

        items_to_add.append({
            "sale_item_id": sale_item.id,
            "product_id": sale_item.product_id,
            "quantity": item.quantity,
            "refund_amount": refund_amount,
            "product": sale_item.product,
        })

    db_return = models.ReturnRefund(
        original_sale_id=sale.id,
        user_id=current_user.id,
        total_refund=total_refund,
        reason=return_data.reason,
        status="COMPLETED",
    )
    db.add(db_return)
    db.flush()

    for item in items_to_add:
        db.add(models.ReturnRefundItem(
            return_refund_id=db_return.id,
            sale_item_id=item["sale_item_id"],
            product_id=item["product_id"],
            quantity=item["quantity"],
            refund_amount=item["refund_amount"],
        ))
        product = item["product"]
        product.quantity += item["quantity"]
        db.add(models.StockHistory(
            product_id=product.id,
            action="RETURN",
            quantity=item["quantity"],
            note=f"Return from sale {sale.invoice_no}",
        ))

    db.commit()
    db.refresh(db_return)
    return db_return


@router.get("/", response_model=List[schemas.ReturnRefundOut])
def list_returns(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    return db.query(models.ReturnRefund).order_by(
        models.ReturnRefund.return_date.desc()
    ).all()


@router.get("/{return_id}", response_model=schemas.ReturnRefundOut)
def get_return(
    return_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    ret = db.query(models.ReturnRefund).filter(
        models.ReturnRefund.id == return_id
    ).first()
    if not ret:
        raise HTTPException(status_code=404, detail="Return not found")
    return ret