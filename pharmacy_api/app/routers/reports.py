from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import Optional, List
from datetime import datetime, date, timedelta
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()


@router.get("/daily_summary")
def daily_summary(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    today_start = datetime.combine(date.today(), datetime.min.time())
    today_end = datetime.combine(date.today(), datetime.max.time())

    total_sales = db.query(func.coalesce(func.sum(models.Sale.total), 0)).filter(
        models.Sale.date >= today_start,
        models.Sale.date <= today_end,
    ).scalar()

    total_transactions = db.query(func.count(models.Sale.id)).filter(
        models.Sale.date >= today_start,
        models.Sale.date <= today_end,
    ).scalar()

    visits_today = db.query(func.count(models.CustomerVisit.id)).filter(
        models.CustomerVisit.visit_date >= today_start,
        models.CustomerVisit.visit_date <= today_end,
    ).scalar()

    low_stock_count = db.query(func.count(models.Product.id)).filter(
        models.Product.is_active == True,
        models.Product.quantity <= models.Product.reorder_level,
    ).scalar()

    expiring_soon = db.query(func.count(models.ProductBatch.id)).filter(
        models.ProductBatch.expiry_date <= date.today() + timedelta(days=30),
        models.ProductBatch.expiry_date >= date.today(),
        models.ProductBatch.quantity > 0,
    ).scalar()

    expired_count = db.query(func.count(models.ProductBatch.id)).filter(
        models.ProductBatch.expiry_date < date.today(),
        models.ProductBatch.quantity > 0,
    ).scalar()

    # NEW: today's expenses
    today_expenses = db.query(
        func.coalesce(func.sum(models.Expense.amount), 0)
    ).filter(
        models.Expense.expense_date >= today_start,
        models.Expense.expense_date <= today_end,
    ).scalar()

    return {
        "date": date.today().isoformat(),
        "total_sales": float(total_sales),
        "total_transactions": total_transactions,
        "visits_today": visits_today,
        "low_stock_count": low_stock_count,
        "expiring_soon_count": expiring_soon,
        "expired_count": expired_count,
        "expenses_today": float(today_expenses or 0),
        "net_after_expenses": float(total_sales) - float(today_expenses or 0),
    }


@router.get("/sales_by_category")
def sales_by_category(
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    start = datetime.strptime(from_date, "%Y-%m-%d") if from_date else datetime.combine(date.today(), datetime.min.time())
    end = datetime.strptime(to_date + " 23:59:59", "%Y-%m-%d %H:%M:%S") if to_date else datetime.combine(date.today(), datetime.max.time())

    results = db.query(
        models.Product.category,
        func.coalesce(func.sum(models.SaleItem.quantity * models.SaleItem.price), 0).label("revenue"),
    ).join(models.Sale, models.SaleItem.sale_id == models.Sale.id)\
     .join(models.Product, models.SaleItem.product_id == models.Product.id)\
     .filter(models.Sale.date >= start, models.Sale.date <= end)\
     .group_by(models.Product.category).all()

    categories = [{"category": r[0], "revenue": float(r[1])} for r in results]
    return {"from": start.isoformat(), "to": end.isoformat(), "categories": categories}


@router.get("/low_stock")
def low_stock(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    products = db.query(models.Product).filter(
        models.Product.is_active == True,
        models.Product.quantity <= models.Product.reorder_level,
    ).all()
    return [
        {
            "id": p.id,
            "name": p.name,
            "category": p.category,
            "quantity": p.quantity,
            "reorder_level": p.reorder_level,
            "product_code": p.product_code,
        }
        for p in products
    ]


@router.get("/expiry_alerts")
def expiry_alerts(
    days: int = Query(90),
    include_expired: bool = Query(True),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    today = date.today()
    cutoff = today + timedelta(days=days)
    query = db.query(models.ProductBatch).filter(models.ProductBatch.quantity > 0)
    if include_expired:
        query = query.filter(models.ProductBatch.expiry_date <= cutoff)
    else:
        query = query.filter(
            models.ProductBatch.expiry_date <= cutoff,
            models.ProductBatch.expiry_date >= today,
        )
    batches = query.order_by(models.ProductBatch.expiry_date.asc()).all()

    result = []
    for b in batches:
        product = b.product
        days_remaining = (b.expiry_date - today).days
        stock_value = float(b.buying_price or 0) * b.quantity
        retail_value = float(b.selling_price or 0) * b.quantity
        if days_remaining < 0:
            severity = "EXPIRED"
        elif days_remaining <= 30:
            severity = "CRITICAL"
        elif days_remaining <= 60:
            severity = "WARNING"
        elif days_remaining <= 90:
            severity = "WATCH"
        else:
            severity = "OK"
        result.append({
            "batch_id": b.id,
            "product_id": b.product_id,
            "product_name": product.name if product else "Unknown",
            "product_code": product.product_code if product else None,
            "category": product.category if product else None,
            "batch_number": b.batch_number,
            "supplier": b.supplier or (product.supplier if product else None),
            "quantity": b.quantity,
            "expiry_date": b.expiry_date.isoformat(),
            "days_remaining": days_remaining,
            "buying_price": float(b.buying_price or 0),
            "selling_price": float(b.selling_price or 0),
            "stock_value": stock_value,
            "retail_value": retail_value,
            "severity": severity,
        })
    return result


@router.get("/expiry_summary")
def expiry_summary(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    today = date.today()
    batches = db.query(models.ProductBatch).filter(
        models.ProductBatch.quantity > 0
    ).all()
    buckets = {
        "expired": {"count": 0, "value": 0.0},
        "within_30": {"count": 0, "value": 0.0},
        "within_60": {"count": 0, "value": 0.0},
        "within_90": {"count": 0, "value": 0.0},
    }
    for b in batches:
        if b.expiry_date is None:
            continue
        days_remaining = (b.expiry_date - today).days
        value = float(b.buying_price or 0) * b.quantity
        if days_remaining < 0:
            buckets["expired"]["count"] += 1
            buckets["expired"]["value"] += value
        elif days_remaining <= 30:
            buckets["within_30"]["count"] += 1
            buckets["within_30"]["value"] += value
        elif days_remaining <= 60:
            buckets["within_60"]["count"] += 1
            buckets["within_60"]["value"] += value
        elif days_remaining <= 90:
            buckets["within_90"]["count"] += 1
            buckets["within_90"]["value"] += value

    total_at_risk = sum(b["value"] for b in buckets.values())
    return {
        "date": today.isoformat(),
        "expired": buckets["expired"],
        "within_30": buckets["within_30"],
        "within_60": buckets["within_60"],
        "within_90": buckets["within_90"],
        "total_at_risk_value": total_at_risk,
    }


@router.get("/agent_summary")
def agent_summary(
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    start = datetime.strptime(from_date, "%Y-%m-%d") if from_date else datetime.combine(date.today(), datetime.min.time())
    end = datetime.strptime(to_date + " 23:59:59", "%Y-%m-%d %H:%M:%S") if to_date else datetime.combine(date.today(), datetime.max.time())

    summary = db.query(
        models.AgentTransaction.provider,
        models.AgentTransaction.transaction_type,
        func.coalesce(func.sum(models.AgentTransaction.amount), 0).label("total_amount"),
        func.count(models.AgentTransaction.id).label("count"),
    ).filter(
        models.AgentTransaction.created_at >= start,
        models.AgentTransaction.created_at <= end,
    ).group_by(
        models.AgentTransaction.provider,
        models.AgentTransaction.transaction_type,
    ).all()

    return [
        {
            "provider": r[0],
            "transaction_type": r[1],
            "total_amount": float(r[2]),
            "count": r[3],
        }
        for r in summary
    ]


@router.get("/profit_loss")
def profit_loss(
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    start = datetime.strptime(from_date, "%Y-%m-%d") if from_date else datetime.combine(date.today(), datetime.min.time())
    end = datetime.strptime(to_date + " 23:59:59", "%Y-%m-%d %H:%M:%S") if to_date else datetime.combine(date.today(), datetime.max.time())

    results = db.query(
        func.coalesce(func.sum(models.SaleItem.price * models.SaleItem.quantity), 0).label("revenue"),
        func.coalesce(func.sum(models.SaleItem.buying_price * models.SaleItem.quantity), 0).label("cost"),
    ).join(models.Sale, models.SaleItem.sale_id == models.Sale.id)\
     .filter(models.Sale.date >= start, models.Sale.date <= end).first()

    revenue = float(results[0] or 0)
    cost = float(results[1] or 0)
    gross_profit = revenue - cost

    # NEW: expenses in range
    expenses = db.query(
        func.coalesce(func.sum(models.Expense.amount), 0)
    ).filter(
        models.Expense.expense_date >= start,
        models.Expense.expense_date <= end,
    ).scalar()
    expenses_total = float(expenses or 0)

    return {
        "from": start.isoformat(),
        "to": end.isoformat(),
        "revenue": revenue,
        "cost": cost,
        "gross_profit": gross_profit,
        "expenses": expenses_total,
        "net_profit": gross_profit - expenses_total,
        # keep backward-compat key
        "profit": gross_profit,
    }


@router.get("/top_selling")
def top_selling(
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
    limit: int = 10,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    start = datetime.strptime(from_date, "%Y-%m-%d") if from_date else datetime.combine(date.today() - timedelta(days=30), datetime.min.time())
    end = datetime.strptime(to_date + " 23:59:59", "%Y-%m-%d %H:%M:%S") if to_date else datetime.combine(date.today(), datetime.max.time())

    results = db.query(
        models.Product.name,
        func.sum(models.SaleItem.quantity).label("total_qty"),
        func.sum(models.SaleItem.price * models.SaleItem.quantity).label("total_revenue"),
    ).join(models.Sale, models.SaleItem.sale_id == models.Sale.id)\
     .join(models.Product, models.SaleItem.product_id == models.Product.id)\
     .filter(models.Sale.date >= start, models.Sale.date <= end)\
     .group_by(models.Product.name)\
     .order_by(func.sum(models.SaleItem.quantity).desc())\
     .limit(limit).all()

    return [{"name": r[0], "quantity": int(r[1]), "revenue": float(r[2])} for r in results]


@router.get("/dead_stock")
def dead_stock(
    days_threshold: int = 90,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    cutoff = date.today() - timedelta(days=days_threshold)
    products = db.query(models.Product).filter(
        models.Product.is_active == True,
        models.Product.quantity > 0,
    ).all()
    dead = []
    for p in products:
        last_sale = db.query(func.max(models.Sale.date))\
            .join(models.SaleItem, models.SaleItem.sale_id == models.Sale.id)\
            .filter(models.SaleItem.product_id == p.id).scalar()
        if last_sale is None or last_sale.date() < cutoff:
            dead.append({
                "id": p.id,
                "name": p.name,
                "quantity": p.quantity,
                "last_sale": last_sale.isoformat() if last_sale else None,
            })
    return dead


@router.get("/stock_valuation")
def stock_valuation(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user),
):
    total_cost = total_retail = 0.0
    products = db.query(models.Product).filter(models.Product.is_active == True).all()
    for p in products:
        total_cost += float(p.buying_price or 0) * p.quantity
        total_retail += float(p.price or 0) * p.quantity
    return {
        "total_cost": total_cost,
        "total_retail": total_retail,
        "potential_profit": total_retail - total_cost,
    }