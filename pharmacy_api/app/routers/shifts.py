from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import Optional, List
from datetime import datetime, date
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()

NON_SUPERVISOR_ROLES = {"cashier", "pharmacist", "agrovet"}


# ------------------------------------------------------------
# HELPERS
# ------------------------------------------------------------
def _shift_totals(db: Session, shift: models.ShiftReport) -> dict:
    start = shift.opened_at
    end = shift.closed_at or datetime.utcnow()

    sales = db.query(models.Sale).filter(
        models.Sale.cashier_id == shift.cashier_id,
        models.Sale.date >= start,
        models.Sale.date <= end,
    ).all()

    total_sales = cash_sales = mpesa_sales = card_sales = other_sales = 0.0
    total_vat = total_discount = 0.0
    for s in sales:
        amt = float(s.total or 0)
        total_sales += amt
        total_vat += float(s.vat or 0)
        total_discount += float(s.discount or 0)
        method = (s.payment_method or '').strip().lower()
        if method == 'cash':
            cash_sales += amt
        elif method in ('m-pesa', 'mpesa', 'm pesa'):
            mpesa_sales += amt
        elif method == 'card':
            card_sales += amt
        else:
            other_sales += amt

    refunds = db.query(func.coalesce(func.sum(models.ReturnRefund.total_refund), 0)).filter(
        models.ReturnRefund.user_id == shift.cashier_id,
        models.ReturnRefund.return_date >= start,
        models.ReturnRefund.return_date <= end,
    ).scalar()
    refunds_total = float(refunds or 0)

    # Expenses — scoped to the shift if present, otherwise by user + time window
    exp_query = db.query(models.Expense).filter(
        models.Expense.user_id == shift.cashier_id,
        models.Expense.expense_date >= start,
        models.Expense.expense_date <= end,
    )
    expenses = exp_query.all()
    total_expenses = sum(float(e.amount or 0) for e in expenses)
    cash_expenses = sum(
        float(e.amount or 0) for e in expenses
        if (e.payment_method or '').strip().lower() == 'cash'
    )

    expected_cash = (
        float(shift.opening_float or 0)
        + cash_sales
        - refunds_total
        - cash_expenses
    )

    return {
        "total_sales": total_sales,
        "total_cash_sales": cash_sales,
        "total_mpesa_sales": mpesa_sales,
        "total_card_sales": card_sales,
        "total_other_sales": other_sales,
        "total_vat": total_vat,
        "total_discount": total_discount,
        "transaction_count": len(sales),
        "refunds_total": refunds_total,
        "total_expenses": total_expenses,
        "cash_expenses": cash_expenses,
        "expected_cash": expected_cash,
    }


def _enrich(shift: models.ShiftReport) -> dict:
    role_name = None
    if shift.cashier and shift.cashier.role:
        role_name = shift.cashier.role.name

    return {
        "id": shift.id,
        "cashier_id": shift.cashier_id,
        "cashier_name": (
            shift.cashier.full_name or shift.cashier.username
            if shift.cashier else None
        ),
        "role": role_name,
        "opened_at": shift.opened_at,
        "closed_at": shift.closed_at,
        "opening_float": float(shift.opening_float or 0),
        "total_sales": float(shift.total_sales or 0),
        "total_cash_sales": float(shift.total_cash_sales or 0),
        "total_mpesa_sales": float(shift.total_mpesa_sales or 0),
        "total_card_sales": float(shift.total_card_sales or 0),
        "total_other_sales": float(shift.total_other_sales or 0),
        "total_vat": float(shift.total_vat or 0),
        "total_discount": float(shift.total_discount or 0),
        "transaction_count": shift.transaction_count or 0,
        "refunds_total": float(shift.refunds_total or 0),
        "total_expenses": float(shift.total_expenses or 0),
        "cash_expenses": float(shift.cash_expenses or 0),
        "expected_cash": float(shift.expected_cash)
            if shift.expected_cash is not None else None,
        "closing_cash_counted": float(shift.closing_cash_counted)
            if shift.closing_cash_counted is not None else None,
        "over_short": float(shift.over_short)
            if shift.over_short is not None else None,
        "notes": shift.notes,
        "status": shift.status,
    }


# ------------------------------------------------------------
# CURRENT SHIFT (self)
# ------------------------------------------------------------
@router.get("/current")
def get_current_shift(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    shift = db.query(models.ShiftReport).filter(
        models.ShiftReport.cashier_id == current_user.id,
        models.ShiftReport.status == "OPEN",
    ).order_by(models.ShiftReport.opened_at.desc()).first()

    if not shift:
        return {"has_shift": False, "shift": None}

    live = _shift_totals(db, shift)
    enriched = _enrich(shift)
    enriched.update(live)
    return {"has_shift": True, "shift": enriched}


# ------------------------------------------------------------
# OPEN SHIFT — blocked for admin
# ------------------------------------------------------------
@router.post("/open")
def open_shift(
    payload: schemas.ShiftOpenRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    role_name = current_user.role.name if current_user.role else None
    if role_name not in NON_SUPERVISOR_ROLES:
        raise HTTPException(
            status_code=403,
            detail="Admins are supervisors and cannot open shifts. "
                   "Sign in as a cashier, pharmacist or agrovet staff.",
        )

    existing = db.query(models.ShiftReport).filter(
        models.ShiftReport.cashier_id == current_user.id,
        models.ShiftReport.status == "OPEN",
    ).first()
    if existing:
        raise HTTPException(
            status_code=400,
            detail="You already have an open shift. Close it first.",
        )

    shift = models.ShiftReport(
        cashier_id=current_user.id,
        opening_float=payload.opening_float,
        notes=payload.notes,
        status="OPEN",
    )
    db.add(shift)
    db.commit()
    db.refresh(shift)

    enriched = _enrich(shift)
    enriched.update(_shift_totals(db, shift))
    return enriched


# ------------------------------------------------------------
# CLOSE SHIFT
# ------------------------------------------------------------
@router.post("/{shift_id}/close")
def close_shift(
    shift_id: int,
    payload: schemas.ShiftCloseRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    shift = db.query(models.ShiftReport).filter(
        models.ShiftReport.id == shift_id
    ).first()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")
    if shift.status != "OPEN":
        raise HTTPException(status_code=400, detail="Shift already closed")

    is_admin = current_user.role and current_user.role.name == "admin"
    if shift.cashier_id != current_user.id and not is_admin:
        raise HTTPException(status_code=403, detail="Not allowed to close this shift")

    shift.closed_at = datetime.utcnow()
    live = _shift_totals(db, shift)

    shift.total_sales = live["total_sales"]
    shift.total_cash_sales = live["total_cash_sales"]
    shift.total_mpesa_sales = live["total_mpesa_sales"]
    shift.total_card_sales = live["total_card_sales"]
    shift.total_other_sales = live["total_other_sales"]
    shift.total_vat = live["total_vat"]
    shift.total_discount = live["total_discount"]
    shift.transaction_count = live["transaction_count"]
    shift.refunds_total = live["refunds_total"]
    shift.total_expenses = live["total_expenses"]
    shift.cash_expenses = live["cash_expenses"]
    shift.expected_cash = live["expected_cash"]
    shift.closing_cash_counted = payload.closing_cash_counted
    shift.over_short = float(payload.closing_cash_counted) - live["expected_cash"]
    if payload.notes:
        shift.notes = (shift.notes + "\n" if shift.notes else "") + payload.notes
    shift.status = "CLOSED"

    db.commit()
    db.refresh(shift)
    return _enrich(shift)


# ------------------------------------------------------------
# GET ONE
# ------------------------------------------------------------
@router.get("/{shift_id}")
def get_shift(
    shift_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    shift = db.query(models.ShiftReport).filter(
        models.ShiftReport.id == shift_id
    ).first()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")
    return _enrich(shift)


# ------------------------------------------------------------
# LIST / HISTORY
# ------------------------------------------------------------
@router.get("/")
def list_shifts(
    limit: int = Query(30, ge=1, le=200),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    q = db.query(models.ShiftReport)
    is_admin = current_user.role and current_user.role.name == "admin"
    if not is_admin:
        q = q.filter(models.ShiftReport.cashier_id == current_user.id)

    shifts = q.order_by(models.ShiftReport.opened_at.desc()).limit(limit).all()
    return [_enrich(s) for s in shifts]


# ============================================================
# SUPERVISOR OVERVIEW — admin only
# ============================================================
@router.get("/supervisor/overview", response_model=schemas.SupervisorOverview)
def supervisor_overview(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_role("admin")),
):
    today = date.today()
    day_start = datetime.combine(today, datetime.min.time())
    day_end = datetime.combine(today, datetime.max.time())

    shifts_today = db.query(models.ShiftReport).filter(
        models.ShiftReport.opened_at >= day_start,
        models.ShiftReport.opened_at <= day_end,
    ).all()

    by_role: dict = {}
    total_sales_today = 0.0
    for s in shifts_today:
        role_name = (s.cashier.role.name if s.cashier and s.cashier.role else "unknown")
        bucket = by_role.setdefault(role_name, {
            "role": role_name,
            "shift_count": 0,
            "total_sales": 0.0,
            "total_expenses": 0.0,
            "total_expected_cash": 0.0,
            "total_over_short": 0.0,
        })
        bucket["shift_count"] += 1
        bucket["total_sales"] += float(s.total_sales or 0)
        bucket["total_expenses"] += float(s.total_expenses or 0)
        bucket["total_expected_cash"] += float(s.expected_cash or 0)
        bucket["total_over_short"] += float(s.over_short or 0)
        total_sales_today += float(s.total_sales or 0)

    # Total expenses today across all users
    exp_total = db.query(func.coalesce(func.sum(models.Expense.amount), 0)).filter(
        models.Expense.expense_date >= day_start,
        models.Expense.expense_date <= day_end,
    ).scalar()
    total_expenses_today = float(exp_total or 0)

    # Currently-open shifts
    open_shifts = db.query(models.ShiftReport).filter(
        models.ShiftReport.status == "OPEN",
    ).order_by(models.ShiftReport.opened_at.desc()).all()

    open_list = []
    for s in open_shifts:
        live = _shift_totals(db, s)
        open_list.append({
            "id": s.id,
            "cashier_name": (s.cashier.full_name or s.cashier.username)
                if s.cashier else None,
            "role": s.cashier.role.name
                if s.cashier and s.cashier.role else None,
            "opened_at": s.opened_at,
            "total_sales": live["total_sales"],
            "total_expenses": live["total_expenses"],
            "expected_cash": live["expected_cash"],
        })

    # Recent closed shifts
    recent = db.query(models.ShiftReport).filter(
        models.ShiftReport.status == "CLOSED",
    ).order_by(models.ShiftReport.closed_at.desc()).limit(10).all()

    return {
        "date": today.isoformat(),
        "total_shifts_today": len(shifts_today),
        "total_sales_today": total_sales_today,
        "total_expenses_today": total_expenses_today,
        "by_role": list(by_role.values()),
        "open_shifts": open_list,
        "recent_closed": [_enrich(s) for s in recent],
    }