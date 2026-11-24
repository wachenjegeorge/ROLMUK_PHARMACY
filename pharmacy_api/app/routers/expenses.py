from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import Optional, List
from datetime import datetime, date, timedelta
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()


def _enrich(e: models.Expense) -> dict:
    return {
        "id": e.id,
        "user_id": e.user_id,
        "user_name": (e.user.full_name or e.user.username)
            if e.user else None,
        "shift_id": e.shift_id,
        "category": e.category,
        "description": e.description,
        "amount": float(e.amount or 0),
        "payment_method": e.payment_method,
        "reference": e.reference,
        "expense_date": e.expense_date,
        "created_at": e.created_at,
    }


# ------------------------------------------------------------
# CREATE
# ------------------------------------------------------------
@router.post("/", response_model=schemas.ExpenseOut, status_code=201)
def create_expense(
    payload: schemas.ExpenseCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    if payload.amount <= 0:
        raise HTTPException(status_code=400, detail="Amount must be positive")

    shift_id = payload.shift_id

    # If a shift_id wasn't given, attach to the cashier's currently open shift.
    if shift_id is None:
        open_shift = db.query(models.ShiftReport).filter(
            models.ShiftReport.cashier_id == current_user.id,
            models.ShiftReport.status == "OPEN",
        ).first()
        if open_shift:
            shift_id = open_shift.id

    expense = models.Expense(
        user_id=current_user.id,
        shift_id=shift_id,
        category=payload.category,
        description=payload.description,
        amount=payload.amount,
        payment_method=payload.payment_method,
        reference=payload.reference,
    )
    db.add(expense)
    db.commit()
    db.refresh(expense)
    return _enrich(expense)


# ------------------------------------------------------------
# LIST
# ------------------------------------------------------------
@router.get("/", response_model=List[schemas.ExpenseOut])
def list_expenses(
    from_date: Optional[str] = Query(None, description="YYYY-MM-DD"),
    to_date: Optional[str] = Query(None, description="YYYY-MM-DD"),
    category: Optional[str] = None,
    shift_id: Optional[int] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    q = db.query(models.Expense)

    # Non-admin users see only their own; admin sees all
    is_admin = current_user.role and current_user.role.name == "admin"
    if not is_admin:
        q = q.filter(models.Expense.user_id == current_user.id)

    if from_date:
        q = q.filter(models.Expense.expense_date >=
                     datetime.strptime(from_date, "%Y-%m-%d"))
    if to_date:
        q = q.filter(models.Expense.expense_date <=
                     datetime.strptime(to_date + " 23:59:59",
                                       "%Y-%m-%d %H:%M:%S"))
    if category:
        q = q.filter(models.Expense.category == category)
    if shift_id:
        q = q.filter(models.Expense.shift_id == shift_id)

    rows = q.order_by(models.Expense.expense_date.desc()).all()
    return [_enrich(e) for e in rows]


# ------------------------------------------------------------
# DAILY SUMMARY
# ------------------------------------------------------------
@router.get("/daily")
def daily_expenses(
    on_date: Optional[str] = Query(None, description="YYYY-MM-DD; defaults to today"),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    target = (
        datetime.strptime(on_date, "%Y-%m-%d").date()
        if on_date else date.today()
    )
    start = datetime.combine(target, datetime.min.time())
    end = datetime.combine(target, datetime.max.time())

    q = db.query(models.Expense).filter(
        models.Expense.expense_date >= start,
        models.Expense.expense_date <= end,
    )

    is_admin = current_user.role and current_user.role.name == "admin"
    if not is_admin:
        q = q.filter(models.Expense.user_id == current_user.id)

    rows = q.all()

    by_category: dict = {}
    by_method: dict = {}
    total = 0.0
    for e in rows:
        amt = float(e.amount or 0)
        total += amt
        by_category[e.category] = by_category.get(e.category, 0) + amt
        by_method[e.payment_method] = by_method.get(e.payment_method, 0) + amt

    return {
        "date": target.isoformat(),
        "total": total,
        "count": len(rows),
        "by_category": [
            {"category": k, "amount": v} for k, v in by_category.items()
        ],
        "by_payment_method": [
            {"method": k, "amount": v} for k, v in by_method.items()
        ],
    }


# ------------------------------------------------------------
# CATEGORIES (fixed list for UI dropdowns)
# ------------------------------------------------------------
@router.get("/categories")
def expense_categories(
    current_user: models.User = Depends(dependencies.get_current_user),
):
    return [
        "Transport",
        "Utilities",
        "Airtime & Internet",
        "Cleaning",
        "Meals",
        "Petty Cash",
        "Repairs",
        "Stationery",
        "Security",
        "Other",
    ]


# ------------------------------------------------------------
# DELETE
# ------------------------------------------------------------
@router.delete("/{expense_id}", status_code=204)
def delete_expense(
    expense_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    expense = db.query(models.Expense).filter(
        models.Expense.id == expense_id
    ).first()
    if not expense:
        raise HTTPException(status_code=404, detail="Expense not found")

    is_admin = current_user.role and current_user.role.name == "admin"
    if expense.user_id != current_user.id and not is_admin:
        raise HTTPException(status_code=403, detail="Not allowed")

    # If tied to an applied/closed shift, block deletion
    if expense.shift and expense.shift.status == "CLOSED":
        raise HTTPException(
            status_code=400,
            detail="Cannot delete expenses attached to a closed shift",
        )

    db.delete(expense)
    db.commit()
    return None