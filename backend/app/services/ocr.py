from io import BytesIO
from pathlib import Path

import pytesseract
from PIL import Image

from app.models.schemas import InvoiceExtract
from app.services.invoice_parser import parse_invoice_text


WINDOWS_TESSERACT = Path(r"C:\Program Files\Tesseract-OCR\tesseract.exe")
if WINDOWS_TESSERACT.exists():
    pytesseract.pytesseract.tesseract_cmd = str(WINDOWS_TESSERACT)


def extract_invoice_from_image(content: bytes) -> InvoiceExtract:
    image = Image.open(BytesIO(content))
    try:
        raw_text = pytesseract.image_to_string(image, lang="spa+eng")
    except pytesseract.TesseractError:
        raw_text = pytesseract.image_to_string(image, lang="eng")
    return parse_invoice_text(raw_text)
