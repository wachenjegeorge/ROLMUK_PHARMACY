from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from .. import models, dependencies
from ..services.llm import InvoiceExtractor, LLMError

router = APIRouter()

ALLOWED_MIME = {
    "image/jpeg", "image/jpg", "image/png",
    "image/webp", "image/heic", "image/heif",
}
MAX_BYTES = 15 * 1024 * 1024  # 15 MB


@router.post("/extract-invoice")
async def extract_invoice(
    file: UploadFile = File(...),
    current_user: models.User = Depends(
        dependencies.require_roles(["admin", "pharmacist", "agrovet"])
    ),
):
    """
    Accept an invoice image (photo or scan), extract structured line items
    via an LLM, return them in the shape of BulkImportItem.
    """
    # ── Validate ──
    if file.content_type not in ALLOWED_MIME:
        raise HTTPException(
            400,
            f"Unsupported image type: {file.content_type}. Use JPEG, PNG, or WebP.",
        )
    image_bytes = await file.read()
    if len(image_bytes) == 0:
        raise HTTPException(400, "Empty file")
    if len(image_bytes) > MAX_BYTES:
        raise HTTPException(413, f"Image too large (max {MAX_BYTES // (1024*1024)} MB)")

    # ── Extract ──
    try:
        extractor = InvoiceExtractor()
        parsed = await extractor.extract(image_bytes, file.content_type)
    except LLMError as e:
        raise HTTPException(502, str(e))

    # ── Normalize to BulkImportItem shape ──
    items = []
    warnings = list(parsed.get("warnings") or [])

    for idx, raw in enumerate(parsed.get("items") or [], start=1):
        if not isinstance(raw, dict):
            continue
        name = (raw.get("product_name") or "").strip()
        if not name:
            warnings.append(f"Line {idx}: skipped — no product name")
            continue

        qty = raw.get("quantity")
        if qty is None or qty <= 0:
            warnings.append(f"Line {idx}: missing quantity for {name}")
            qty = 0

        buying = raw.get("buying_price")
        if buying is None or buying <= 0:
            warnings.append(f"Line {idx}: missing buying price for {name}")
            buying = 0

        category = raw.get("category") or "Drug"
        if category not in ("Drug", "Agrovet", "Other"):
            category = "Drug"

        items.append({
            "product_name": name,
            "category": category,
            "supplier": parsed.get("supplier_name"),
            "supplier_invoice": parsed.get("invoice_number"),
            "batch_number": raw.get("batch_number"),
            "quantity": int(qty),
            "buying_price": float(buying),
            "selling_price": None,  # user sets later
            "expiry_date": raw.get("expiry_date"),
            "barcode": raw.get("barcode"),
            "reorder_level": 5,
            "vat_applicable": True,
            "controlled": False,
            "max_allowed": 0,
            "molecule_id": None,
        })

    return {
        "supplier_name": parsed.get("supplier_name"),
        "invoice_number": parsed.get("invoice_number"),
        "invoice_date": parsed.get("invoice_date"),
        "items": items,
        "warnings": warnings,
        "confidence": parsed.get("confidence", 0.0),
        "raw_item_count": len(parsed.get("items") or []),
    }