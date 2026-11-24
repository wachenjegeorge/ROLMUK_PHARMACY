from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from typing import List
from ..database import get_db
from .. import models, schemas, dependencies

router = APIRouter()

@router.get("/classes", response_model=List[schemas.DrugClassOut])
def list_classes(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    classes = db.query(models.DrugClass).order_by(models.DrugClass.name).all()
    return classes

@router.post("/classes", response_model=schemas.DrugClassOut, status_code=201)
def create_class(
    drug_class: schemas.DrugClassCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_role("admin"))
):
    existing = db.query(models.DrugClass).filter(models.DrugClass.name == drug_class.name).first()
    if existing:
        raise HTTPException(status_code=400, detail="Class already exists")
    db_class = models.DrugClass(name=drug_class.name)
    db.add(db_class)
    db.commit()
    db.refresh(db_class)
    return db_class

@router.get("/classes/{class_id}/molecules", response_model=List[schemas.DrugMoleculeOut])
def list_molecules(
    class_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.get_current_user)
):
    molecules = db.query(models.DrugMolecule).filter(models.DrugMolecule.class_id == class_id).order_by(models.DrugMolecule.name).all()
    return molecules

@router.post("/molecules", response_model=schemas.DrugMoleculeOut, status_code=201)
def create_molecule(
    molecule: schemas.DrugMoleculeCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_role("admin"))
):
    db_class = db.query(models.DrugClass).filter(models.DrugClass.id == molecule.class_id).first()
    if not db_class:
        raise HTTPException(status_code=404, detail="Class not found")
    existing = db.query(models.DrugMolecule).filter(
        models.DrugMolecule.class_id == molecule.class_id,
        models.DrugMolecule.name == molecule.name
    ).first()
    if existing:
        raise HTTPException(status_code=400, detail="Molecule already exists in this class")
    db_molecule = models.DrugMolecule(class_id=molecule.class_id, name=molecule.name)
    db.add(db_molecule)
    db.commit()
    db.refresh(db_molecule)
    return db_molecule