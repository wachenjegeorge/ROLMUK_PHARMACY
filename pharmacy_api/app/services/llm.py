import base64
import json
import os
from typing import Any, Dict
import httpx


class LLMError(Exception):
    pass


class InvoiceExtractor:
    """
    Extract structured line items from a supplier invoice image.
    Provider selectable via LLM_PROVIDER env var: 'gemini' (default) or 'openai'.
    """

    PROMPT = """You are extracting line items from a supplier invoice for a pharmacy in Kenya.

Return ONLY valid JSON matching this exact schema:

{
  "supplier_name": string | null,
  "invoice_number": string | null,
  "invoice_date": "YYYY-MM-DD" | null,
  "items": [
    {
      "product_name": string,
      "quantity": integer,
      "buying_price": number,
      "selling_price": number | null,
      "batch_number": string | null,
      "expiry_date": "YYYY-MM-DD" | null,
      "barcode": string | null,
      "category": "Drug" | "Agrovet" | "Other"
    }
  ],
  "warnings": [string],
  "confidence": number
}

Rules:
1. Extract ONLY actual line items. Skip header rows, totals, VAT summary, page numbers.
2. buying_price = unit cost from the invoice. If VAT is listed separately, use the pre-VAT unit price.
3. selling_price = ALWAYS null. The invoice is the buying side; the user sets selling price later.
4. expiry_date: convert MM/YY, DD/MM/YYYY, DD-MM-YYYY, or "Oct 2026" to YYYY-MM-DD. If only MM/YY is given, use the last day of that month. If only YYYY is given, use Dec 31.
5. batch_number: only if explicitly shown.
6. category: "Agrovet" for animal/agricultural products (pesticides, feeds, veterinary), "Drug" for human medicine, "Other" for anything else.
7. For unclear values, set null and add a warning like "Line 3: quantity unclear".
8. confidence: 1.0 for printed clean invoices, 0.6-0.8 for blurry/handwritten, 0.0-0.3 if the image is not an invoice.
9. If the image is NOT a supplier invoice at all, return items=[] and add warning "Not a supplier invoice".

Return the JSON object directly. NO markdown fences, NO prose outside the JSON.
"""

    def __init__(self, provider: str = None):
        self.provider = (provider or os.getenv("LLM_PROVIDER", "gemini")).lower()

    async def extract(self, image_bytes: bytes, mime_type: str) -> Dict[str, Any]:
        if not image_bytes:
            raise LLMError("Empty image")
        if self.provider == "gemini":
            return await self._gemini(image_bytes, mime_type)
        if self.provider == "openai":
            return await self._openai(image_bytes, mime_type)
        raise LLMError(f"Unknown LLM provider: {self.provider}")

    # ── Gemini ─────────────────────────────────────────────
    async def _gemini(self, image_bytes: bytes, mime_type: str) -> Dict[str, Any]:
        key = os.getenv("GEMINI_API_KEY")
        if not key:
            raise LLMError(
                "GEMINI_API_KEY not set. Add it to .env or switch LLM_PROVIDER=openai."
            )
        model = os.getenv("GEMINI_MODEL", "gemini-1.5-flash")
        b64 = base64.b64encode(image_bytes).decode()
        payload = {
            "contents": [{
                "parts": [
                    {"text": self.PROMPT},
                    {"inline_data": {"mime_type": mime_type, "data": b64}},
                ]
            }],
            "generationConfig": {
                "response_mime_type": "application/json",
                "temperature": 0.1,
            },
        }
        async with httpx.AsyncClient(timeout=90) as client:
            r = await client.post(
                f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
                params={"key": key},
                json=payload,
            )
        if r.status_code != 200:
            raise LLMError(f"Gemini error {r.status_code}: {r.text[:300]}")
        data = r.json()
        try:
            text = data["candidates"][0]["content"]["parts"][0]["text"]
        except (KeyError, IndexError):
            raise LLMError(f"Unexpected Gemini response: {data}")
        return self._parse(text)

    # ── OpenAI ─────────────────────────────────────────────
    async def _openai(self, image_bytes: bytes, mime_type: str) -> Dict[str, Any]:
        key = os.getenv("OPENAI_API_KEY")
        if not key:
            raise LLMError("OPENAI_API_KEY not set.")
        model = os.getenv("OPENAI_MODEL", "gpt-4o-mini")
        b64 = base64.b64encode(image_bytes).decode()
        payload = {
            "model": model,
            "response_format": {"type": "json_object"},
            "temperature": 0.1,
            "messages": [{
                "role": "user",
                "content": [
                    {"type": "text", "text": self.PROMPT},
                    {"type": "image_url", "image_url": {
                        "url": f"data:{mime_type};base64,{b64}"
                    }},
                ],
            }],
        }
        async with httpx.AsyncClient(timeout=90) as client:
            r = await client.post(
                "https://api.openai.com/v1/chat/completions",
                headers={"Authorization": f"Bearer {key}"},
                json=payload,
            )
        if r.status_code != 200:
            raise LLMError(f"OpenAI error {r.status_code}: {r.text[:300]}")
        data = r.json()
        try:
            text = data["choices"][0]["message"]["content"]
        except (KeyError, IndexError):
            raise LLMError(f"Unexpected OpenAI response: {data}")
        return self._parse(text)

    # ── JSON parsing (tolerate fences) ─────────────────────
    @staticmethod
    def _parse(text: str) -> Dict[str, Any]:
        text = text.strip()
        if text.startswith("```"):
            text = text.split("```", 2)[1]
            if text.startswith("json"):
                text = text[4:]
            text = text.rsplit("```", 1)[0].strip()
        try:
            return json.loads(text)
        except json.JSONDecodeError as e:
            raise LLMError(f"LLM returned invalid JSON: {e}. Raw: {text[:300]}")