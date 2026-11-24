from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()

@router.post("/", response_model=schemas.AgentTransactionOut, status_code=201)
def create_agent_transaction(
    transaction: schemas.AgentTransactionCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    provider = transaction.provider.upper()
    if provider not in ["MPESA", "KCB"]:
        raise HTTPException(status_code=400, detail="Provider must be 'MPESA' or 'KCB'")
    trans_type = transaction.transaction_type.upper()
    if trans_type not in ["DEPOSIT", "WITHDRAWAL", "TRANSFER"]:
        raise HTTPException(status_code=400, detail="Transaction type must be 'DEPOSIT', 'WITHDRAWAL', or 'TRANSFER'")
    db_trans = models.AgentTransaction(
        provider=provider,
        transaction_type=trans_type,
        amount=transaction.amount,
        customer_phone=transaction.customer_phone,
        reference=transaction.reference,
        user_id=current_user.id,
        status="COMPLETED"
    )
    db.add(db_trans)
    db.commit()
    db.refresh(db_trans)
    return db_trans

@router.get("/", response_model=List[schemas.AgentTransactionOut])
def list_agent_transactions(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    transactions = db.query(models.AgentTransaction).order_by(models.AgentTransaction.created_at.desc()).all()
    return transactions