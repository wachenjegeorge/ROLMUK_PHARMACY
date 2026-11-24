from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from typing import List
from ..database import get_db
from .. import models, schemas, auth
from ..dependencies import get_current_user, require_role

router = APIRouter()

@router.get("/", response_model=List[schemas.UserOut])
def list_users(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_role("admin"))
):
    users = db.query(models.User).all()
    result = []
    for u in users:
        result.append({
            "id": u.id,
            "username": u.username,
            "full_name": u.full_name,
            "phone": u.phone,
            "role": u.role.name if u.role else None,
            "is_active": u.is_active,
        })
    return result

@router.post("/", response_model=schemas.UserOut)
def create_user(
    user: schemas.UserCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_role("admin"))
):
    exists = db.query(models.User).filter(models.User.username == user.username).first()
    if exists:
        raise HTTPException(status_code=400, detail="Username already registered")
    role = db.query(models.Role).filter(models.Role.name == user.role).first()
    if not role:
        raise HTTPException(status_code=400, detail="Invalid role")
    hashed = auth.get_password_hash(user.password)
    db_user = models.User(
        username=user.username,
        password_hash=hashed,
        full_name=user.full_name,
        phone=user.phone,
        role_id=role.id
    )
    db.add(db_user)
    db.commit()
    db.refresh(db_user)
    return {
        "id": db_user.id,
        "username": db_user.username,
        "full_name": db_user.full_name,
        "phone": db_user.phone,
        "role": db_user.role.name if db_user.role else None,
        "is_active": db_user.is_active,
    }

@router.get("/me", response_model=schemas.UserOut)
def get_me(current_user: models.User = Depends(get_current_user)):
    return {
        "id": current_user.id,
        "username": current_user.username,
        "full_name": current_user.full_name,
        "phone": current_user.phone,
        "role": current_user.role.name if current_user.role else None,
        "is_active": current_user.is_active,
    }

@router.put("/me", response_model=schemas.UserOut)
def update_me(
    user_update: schemas.UserUpdate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    update_data = user_update.dict(exclude_unset=True)
    for field, value in update_data.items():
        setattr(current_user, field, value)
    db.commit()
    db.refresh(current_user)
    return {
        "id": current_user.id,
        "username": current_user.username,
        "full_name": current_user.full_name,
        "phone": current_user.phone,
        "role": current_user.role.name if current_user.role else None,
        "is_active": current_user.is_active,
    }

@router.post("/change_password")
def change_password(
    password_change: schemas.PasswordChange,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    if not auth.verify_password(password_change.old_password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Old password is incorrect")
    current_user.password_hash = auth.get_password_hash(password_change.new_password)
    db.commit()
    return {"message": "Password changed successfully"}