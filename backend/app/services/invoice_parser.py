from datetime import date
import re

from dateutil import parser as date_parser

from app.models.schemas import InvoiceExtract


RUC_RE = re.compile(r"\b\d{6,8}-\d\b")
TIMBRADO_RE = re.compile(r"(?:timbrado|timbr\.?)\D*(\d{8,12})", re.IGNORECASE)
INVOICE_RE = re.compile(r"\b\d{3}-\d{3}-\d{6,9}\b")
DATE_RE = re.compile(r"\b(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})\b")


def parse_amount(value: str | None) -> int | None:
    if not value:
        return None
    normalized = re.sub(r"[^\d]", "", value)
    return int(normalized) if normalized else None


def find_labeled_amount(text: str, labels: list[str]) -> int | None:
    joined = "|".join(re.escape(label) for label in labels)
    pattern = re.compile(rf"(?:{joined})\D*([\d\.\,]+)", re.IGNORECASE)
    match = pattern.search(text)
    return parse_amount(match.group(1)) if match else None


def find_issue_date(text: str) -> date | None:
    match = DATE_RE.search(text)
    if not match:
        return None
    try:
        return date_parser.parse(match.group(1), dayfirst=True).date()
    except (ValueError, OverflowError):
        return None


def parse_invoice_text(raw_text: str) -> InvoiceExtract:
    text = " ".join(raw_text.split())
    warnings: list[str] = []

    ruc_match = RUC_RE.search(text)
    timbrado_match = TIMBRADO_RE.search(text)
    invoice_match = INVOICE_RE.search(text)
    ruc = ruc_match.group(0) if ruc_match else None
    invoice_number = invoice_match.group(0) if invoice_match else None

    total = find_labeled_amount(text, ["total a pagar", "total"])
    vat_5 = find_labeled_amount(text, ["iva 5%", "iva 5", "5%"])
    vat_10 = find_labeled_amount(text, ["iva 10%", "iva 10", "10%"])
    exempt = find_labeled_amount(text, ["exentas", "exenta"])
    issue_date = find_issue_date(text)

    required = {
        "RUC": ruc,
        "timbrado": timbrado_match.group(1) if timbrado_match else None,
        "numero de factura": invoice_number,
        "fecha": issue_date,
        "total": total,
    }
    for label, value in required.items():
        if value is None:
            warnings.append(f"No se detecto {label}.")

    score = sum(value is not None for value in required.values()) / len(required)

    return InvoiceExtract(
        ruc=ruc,
        timbrado=timbrado_match.group(1) if timbrado_match else None,
        invoice_number=invoice_number,
        issue_date=issue_date,
        total=total,
        vat_5=vat_5 or 0,
        vat_10=vat_10 or 0,
        exempt=exempt or 0,
        raw_text=raw_text,
        confidence=score,
        warnings=warnings,
    )
