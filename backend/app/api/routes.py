from datetime import date
from uuid import UUID

from fastapi import APIRouter, File, HTTPException, Query, UploadFile
from fastapi.responses import Response

from app.db.supabase import get_supabase
from app.models.schemas import (
    AnnualIncomeUpsert,
    DashboardResponse,
    DnitValidationResult,
    InvoiceCreate,
    InvoiceExtract,
    InvoiceRead,
    ParseInvoiceRequest,
)
from app.services.dnit import DnitClient
from app.services.exporter import build_excel_report, build_pdf_report
from app.services.invoice_parser import parse_invoice_text
from app.services.ocr import extract_invoice_from_image
from app.services.tax import calculate_estimate, is_deductible

router = APIRouter()


@router.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@router.post("/ocr/image", response_model=InvoiceExtract)
async def ocr_image(file: UploadFile = File(...)) -> InvoiceExtract:
    content = await file.read()
    try:
        return extract_invoice_from_image(content)
    except Exception as exc:
        raise HTTPException(status_code=422, detail=f"No se pudo procesar la imagen: {exc}") from exc


@router.post("/invoices/parse", response_model=InvoiceExtract)
def parse_invoice(payload: ParseInvoiceRequest) -> InvoiceExtract:
    return parse_invoice_text(payload.raw_text)


@router.post("/invoices", response_model=InvoiceRead)
def create_invoice(payload: InvoiceCreate) -> dict:
    supabase = get_supabase()
    data = payload.model_dump(mode="json")
    data["is_deductible"] = is_deductible(payload.category)
    result = supabase.table("invoices").insert(data).execute()
    if not result.data:
        raise HTTPException(status_code=500, detail="No se pudo guardar la factura.")
    return result.data[0]


@router.get("/invoices", response_model=list[InvoiceRead])
def list_invoices(user_id: UUID, fiscal_year: int = Query(default_factory=lambda: date.today().year)) -> list[dict]:
    supabase = get_supabase()
    start = f"{fiscal_year}-01-01"
    end = f"{fiscal_year}-12-31"
    result = (
        supabase.table("invoices")
        .select("*")
        .eq("user_id", str(user_id))
        .gte("issue_date", start)
        .lte("issue_date", end)
        .order("issue_date", desc=True)
        .execute()
    )
    return result.data or []


@router.put("/income")
def upsert_income(payload: AnnualIncomeUpsert) -> dict:
    supabase = get_supabase()
    result = (
        supabase.table("annual_incomes")
        .upsert(payload.model_dump(mode="json"), on_conflict="user_id,fiscal_year")
        .execute()
    )
    if not result.data:
        raise HTTPException(status_code=500, detail="No se pudo guardar el ingreso anual.")
    return result.data[0]


def load_income(user_id: UUID, fiscal_year: int) -> int:
    supabase = get_supabase()
    result = (
        supabase.table("annual_incomes")
        .select("gross_taxed_income")
        .eq("user_id", str(user_id))
        .eq("fiscal_year", fiscal_year)
        .maybe_single()
        .execute()
    )
    if not result.data:
        return 0
    return int(result.data["gross_taxed_income"] or 0)


def load_invoices(user_id: UUID, fiscal_year: int) -> list[dict]:
    supabase = get_supabase()
    start = f"{fiscal_year}-01-01"
    end = f"{fiscal_year}-12-31"
    result = (
        supabase.table("invoices")
        .select("*")
        .eq("user_id", str(user_id))
        .gte("issue_date", start)
        .lte("issue_date", end)
        .execute()
    )
    return result.data or []


@router.get("/dashboard", response_model=DashboardResponse)
def dashboard(user_id: UUID, fiscal_year: int = Query(default_factory=lambda: date.today().year)) -> DashboardResponse:
    invoices = load_invoices(user_id, fiscal_year)
    income = load_income(user_id, fiscal_year)
    estimate = calculate_estimate(
        user_id=user_id,
        fiscal_year=fiscal_year,
        gross_taxed_income=income,
        invoices=invoices,
    )

    by_category: dict[str, int] = {}
    for invoice in invoices:
        category = invoice.get("category") or "sin_categoria"
        by_category[category] = by_category.get(category, 0) + int(invoice.get("total") or 0)

    return DashboardResponse(estimate=estimate, by_category=by_category, invoice_count=len(invoices))


@router.get("/reports/{format}")
def export_report(format: str, user_id: UUID, fiscal_year: int = Query(default_factory=lambda: date.today().year)) -> Response:
    invoices = load_invoices(user_id, fiscal_year)
    estimate = calculate_estimate(
        user_id=user_id,
        fiscal_year=fiscal_year,
        gross_taxed_income=load_income(user_id, fiscal_year),
        invoices=invoices,
    )
    if format == "pdf":
        return Response(
            build_pdf_report(estimate, invoices),
            media_type="application/pdf",
            headers={"Content-Disposition": f'attachment; filename="irp_rsp_{fiscal_year}.pdf"'},
        )
    if format in {"xlsx", "excel"}:
        return Response(
            build_excel_report(estimate, invoices),
            media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            headers={"Content-Disposition": f'attachment; filename="irp_rsp_{fiscal_year}.xlsx"'},
        )
    raise HTTPException(status_code=400, detail="Formato no soportado. Use pdf o xlsx.")


@router.get("/dnit/validate", response_model=DnitValidationResult)
async def validate_dnit(ruc: str | None = None, timbrado: str | None = None, invoice_number: str | None = None):
    return await DnitClient().validate_invoice(ruc=ruc, timbrado=timbrado, invoice_number=invoice_number)
