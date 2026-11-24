from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from typing import Optional, List
from datetime import datetime, date
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()


# ============================================================
# CUSTOMER CRUD
# ============================================================
@router.post("/", response_model=schemas.CustomerOut, status_code=201)
def create_customer(
    customer: schemas.CustomerCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    if customer.phone:
        existing = db.query(models.Customer).filter(models.Customer.phone == customer.phone).first()
        if existing:
            return existing
    db_customer = models.Customer(**customer.dict())
    db.add(db_customer)
    db.commit()
    db.refresh(db_customer)
    return db_customer


@router.get("/", response_model=List[schemas.CustomerOut])
def list_customers(
    search: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    query = db.query(models.Customer)
    if search:
        query = query.filter(
            (models.Customer.name.ilike(f"%{search}%")) |
            (models.Customer.phone.ilike(f"%{search}%"))
        )
    return query.order_by(models.Customer.name).all()


# ============================================================
# VISITS — must be declared BEFORE /{customer_id}
# so "visits" isn't captured as a customer id.
# ============================================================
@router.post("/visits", response_model=schemas.CustomerVisitOut, status_code=201)
def record_visit(
    visit: schemas.CustomerVisitCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    if visit.customer_id:
        customer = db.query(models.Customer).filter(models.Customer.id == visit.customer_id).first()
        if not customer:
            raise HTTPException(status_code=404, detail="Customer not found")
    db_visit = models.CustomerVisit(
        customer_id=visit.customer_id,
        user_id=current_user.id,
        notes=visit.notes,
        visit_date=datetime.now()
    )
    db.add(db_visit)
    db.commit()
    db.refresh(db_visit)
    return db_visit


@router.get("/visits/today", response_model=int)
def today_visits_count(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    today = date.today()
    count = db.query(models.CustomerVisit).filter(
        models.CustomerVisit.visit_date >= today
    ).count()
    return count


@router.get("/visits", response_model=List[schemas.CustomerVisitOut])
def list_visits(
    from_date: Optional[str] = Query(None),
    to_date: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    query = db.query(models.CustomerVisit)
    if from_date:
        query = query.filter(models.CustomerVisit.visit_date >= datetime.strptime(from_date, "%Y-%m-%d"))
    if to_date:
        query = query.filter(models.CustomerVisit.visit_date <= datetime.strptime(to_date + " 23:59:59", "%Y-%m-%d %H:%M:%S"))
    return query.order_by(models.CustomerVisit.visit_date.desc()).all()


# ============================================================
# PARAMETRIC ROUTE — keep last
# ============================================================
@router.get("/{customer_id}", response_model=schemas.CustomerOut)
def get_customer(
    customer_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    customer = db.query(models.Customer).filter(models.Customer.id == customer_id).first()
    if not customer:
        raise HTTPException(status_code=404, detail="Customer not found")
    return customer