from fastapi import APIRouter, Depends, HTTPException, UploadFile, File
from sqlalchemy.orm import Session
from pathlib import Path
import shutil
import uuid
from ..database import get_db
from .. import models, dependencies

router = APIRouter()

# Make sure the directory exists
UPLOAD_DIR = Path("prescriptions")
UPLOAD_DIR.mkdir(exist_ok=True)

@router.post("/upload/{sale_item_id}")
async def upload_prescription(
    sale_item_id: int,
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(dependencies.require_roles(["admin", "pharmacist"]))
):
    # Check sale item exists
    sale_item = db.query(models.SaleItem).filter(models.SaleItem.id == sale_item_id).first()
    if not sale_item:
        raise HTTPException(status_code=404, detail="Sale item not found")

    # Generate unique filename
    ext = Path(file.filename).suffix
    filename = f"{uuid.uuid4().hex}{ext}"
    file_path = UPLOAD_DIR / filename

    with file_path.open("wb") as buffer:
        shutil.copyfileobj(file.file, buffer)

    # Save prescription record
    pres = models.Prescription(
        sale_item_id=sale_item_id,
        file_path=str(file_path),
        uploaded_by=current_user.id
    )
    db.add(pres)

    # Also update sale_item.prescription_file
    sale_item.prescription_file = str(file_path)
    db.commit()
    db.refresh(pres)

    return {"id": pres.id, "file_path": pres.file_path}