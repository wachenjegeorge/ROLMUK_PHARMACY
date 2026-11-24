from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime
from ..database import get_db
from .. import models, schemas, dependencies
from .sales import generate_invoice_no, calculate_vat, deduct_stock_fefo

router = APIRouter()


# ============================================================
# HELPERS
# ============================================================
def get_cart_or_404(db: Session, cart_id: int) -> models.Cart:
    cart = db.query(models.Cart).filter(models.Cart.id == cart_id).first()
    if not cart:
        raise HTTPException(status_code=404, detail="Cart not found")
    return cart


# ============================================================
# CREATE CART  (pharmacist / agrovet — the "prepare" step)
# ============================================================
@router.post("/", response_model=schemas.CartOut, status_code=201)
def create_cart(
    cart_data: schemas.CartCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(
        dependencies.require_roles(["pharmacist", "agrovet"])
    ),
):
    """
    Pharmacist or agrovet staff builds a cart of prescription / prepared items.
    The cart then waits in 'PENDING' state for a cashier to complete payment.

    Stock is NOT deducted at creation time — only when the cashier completes.
    This prevents holding inventory on carts that are never picked up.
    """
    if not cart_data.items:
        raise HTTPException(status_code=400, detail="No items in cart")

    cart = models.Cart(created_by=current_user.id, status="PENDING")
    db.add(cart)
    db.flush()

    for item in cart_data.items:
        product = db.query(models.Product).filter(
            models.Product.id == item.product_id
        ).first()
        if not product:
            raise HTTPException(
                status_code=404,
                detail=f"Product {item.product_id} not found",
            )
        if not product.is_active:
            raise HTTPException(
                status_code=400,
                detail=f"Product {product.name} is inactive",
            )
        if item.quantity <= 0:
            raise HTTPException(
                status_code=400, detail="Quantity must be positive"
            )
        if item.quantity > product.quantity:
            raise HTTPException(
                status_code=400,
                detail=f"Insufficient stock for {product.name}",
            )
        db.add(models.CartItem(
            cart_id=cart.id,
            product_id=product.id,
            quantity=item.quantity,
        ))

    db.commit()
    db.refresh(cart)
    return cart


# ============================================================
# LIST PENDING CARTS
# ============================================================
@router.get("/pending", response_model=List[schemas.CartOut])
def list_pending_carts(
    db: Session = Depends(get_db),
    # ── CHANGED ─────────────────────────────────────────────────
    # Was:  require_role("cashier")
    # Now:  get_current_user  → any authenticated role may VIEW
    # Why:  pharmacist needs to confirm their prepared cart reached
    #       the cashier; admin needs to monitor. Only `complete`
    #       remains restricted.
    # ────────────────────────────────────────────────────────────
    current_user: models.User = Depends(dependencies.get_current_user),
):
    return db.query(models.Cart).filter(
        models.Cart.status == "PENDING"
    ).order_by(models.Cart.created_at.desc()).all()


# ============================================================
# GET ONE CART
# ============================================================
@router.get("/{cart_id}", response_model=schemas.CartOut)
def get_cart(
    cart_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    return get_cart_or_404(db, cart_id)


# ============================================================
# COMPLETE CART  (cashier / admin — the "confirm & pay" step)
# ============================================================
@router.post("/{cart_id}/complete", response_model=schemas.SaleOut)
def complete_cart(
    cart_id: int,
    payment_method: str = "Cash",
    discount: float = 0,
    customer_name: Optional[str] = None,
    customer_phone: Optional[str] = None,
    db: Session = Depends(get_db),
    # ── CHANGED ─────────────────────────────────────────────────
    # Was:  require_role("cashier")
    # Now:  require_roles(["cashier", "admin"])
    # Why:  admin may need to override in an emergency (e.g. cashier
    #       locked out mid-transaction). Pharmacist/agrovet still
    #       cannot complete their own carts — that separation keeps
    #       the workflow honest.
    # ────────────────────────────────────────────────────────────
    current_user: models.User = Depends(
        dependencies.require_roles(["cashier", "admin"])
    ),
):
    """
    Convert a PENDING cart into a completed Sale:
      • FEFO-deducts stock across batches
      • Captures per-batch buying price (true margin tracking)
      • Logs controlled-drug dispense if applicable
      • Logs StockHistory for every batch touched
      • Marks the cart COMPLETED
    """
    cart = get_cart_or_404(db, cart_id)
    if cart.status != "PENDING":
        raise HTTPException(
            status_code=400,
            detail=f"Cart is {cart.status}, not PENDING",
        )

    invoice_no = generate_invoice_no()
    subtotal = 0.0
    total_vat = 0.0
    sale_items: List[models.SaleItem] = []

    for cart_item in cart.items:
        product = cart_item.product
        if product is None:
            raise HTTPException(
                status_code=400,
                detail=f"Product {cart_item.product_id} missing from cart",
            )

        # Re-check stock: it may have sold out since the cart was created
        if cart_item.quantity > product.quantity:
            raise HTTPException(
                status_code=400,
                detail=(
                    f"Insufficient stock for {product.name} "
                    f"(need {cart_item.quantity}, have {product.quantity})"
                ),
            )

        # ── FEFO deduction across batches ──
        deductions = deduct_stock_fefo(
            db, product, cart_item.quantity, invoice_no
        )

        for d in deductions:
            sub_qty = d["qty"]
            line_price = float(product.price)
            line_vat = calculate_vat(
                line_price, sub_qty, product.vat_applicable
            )
            subtotal += line_price * sub_qty
            total_vat += line_vat

            db.add(models.StockHistory(
                product_id=product.id,
                action="SALE",
                quantity=-sub_qty,
                note=(
                    f"Sale {invoice_no} (cart #{cart.id}) | "
                    f"Batch {d['batch_number']} (exp {d['expiry_date']})"
                ),
            ))

            sale_items.append(models.SaleItem(
                product_id=product.id,
                quantity=sub_qty,
                price=product.price,
                buying_price=d["buying_price"],
                vat=line_vat,
                controlled=product.controlled,
                customer_name=customer_name,
                customer_code=None,
                prescription_file=None,
                batch_id=d["batch_id"],
            ))

        # ── Controlled drug audit log (once per original line) ──
        if product.controlled:
            db.add(models.ControlledDispense(
                product_id=product.id,
                customer_name=customer_name,
                customer_code=None,
                max_allowed=product.max_allowed,
                dispensed=cart_item.quantity,
                file_path=None,
                date=datetime.now(),
            ))

    discount = max(0.0, float(discount))
    total = subtotal + total_vat - discount

    db_sale = models.Sale(
        invoice_no=invoice_no,
        total=total,
        vat=total_vat,
        discount=discount,
        payment_method=payment_method,
        cashier_id=current_user.id,
        customer_name=customer_name,
        customer_phone=customer_phone,
        date=datetime.now(),
    )
    db.add(db_sale)
    db.flush()

    for si in sale_items:
        si.sale_id = db_sale.id
        db.add(si)

    cart.status = "COMPLETED"

    db.commit()
    db.refresh(db_sale)
    return db_sale