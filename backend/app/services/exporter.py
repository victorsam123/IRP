from io import BytesIO

from openpyxl import Workbook
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen import canvas

from app.models.schemas import TaxEstimate


def build_pdf_report(estimate: TaxEstimate, invoices: list[dict]) -> bytes:
    buffer = BytesIO()
    pdf = canvas.Canvas(buffer, pagesize=A4)
    width, height = A4
    y = height - 50

    pdf.setFont("Helvetica-Bold", 16)
    pdf.drawString(50, y, "Reporte IRP-RSP")
    y -= 35

    pdf.setFont("Helvetica", 11)
    lines = [
        f"Ejercicio fiscal: {estimate.fiscal_year}",
        f"Ingresos gravados: Gs. {estimate.gross_taxed_income:,}",
        f"Gastos deducibles: Gs. {estimate.deductible_expenses:,}",
        f"Gastos no deducibles: Gs. {estimate.non_deductible_expenses:,}",
        f"Renta neta imponible: Gs. {estimate.taxable_net_income:,}",
        f"Tasa aplicada: {estimate.applied_rate:.0%} ({estimate.bracket_label})",
        f"Impuesto estimado: Gs. {estimate.estimated_tax:,}",
    ]
    for line in lines:
        pdf.drawString(50, y, line)
        y -= 18

    y -= 15
    pdf.setFont("Helvetica-Bold", 12)
    pdf.drawString(50, y, "Facturas")
    y -= 20
    pdf.setFont("Helvetica", 9)

    for invoice in invoices:
        if y < 60:
            pdf.showPage()
            y = height - 50
            pdf.setFont("Helvetica", 9)
        issue_date = invoice.get("issue_date") or ""
        line = (
            f"{issue_date} | {invoice.get('ruc') or '-'} | "
            f"{invoice.get('invoice_number') or '-'} | {invoice.get('category')} | "
            f"Gs. {int(invoice.get('total') or 0):,}"
        )
        pdf.drawString(50, y, line[:120])
        y -= 14

    pdf.save()
    return buffer.getvalue()


def build_excel_report(estimate: TaxEstimate, invoices: list[dict]) -> bytes:
    workbook = Workbook()
    summary = workbook.active
    summary.title = "Resumen"
    rows = [
        ("Ejercicio fiscal", estimate.fiscal_year),
        ("Ingresos gravados", estimate.gross_taxed_income),
        ("Gastos deducibles", estimate.deductible_expenses),
        ("Gastos no deducibles", estimate.non_deductible_expenses),
        ("Renta neta imponible", estimate.taxable_net_income),
        ("Tasa aplicada", estimate.applied_rate),
        ("Tramo", estimate.bracket_label),
        ("Impuesto estimado", estimate.estimated_tax),
    ]
    for row in rows:
        summary.append(row)

    sheet = workbook.create_sheet("Facturas")
    sheet.append(
        [
            "Fecha",
            "RUC",
            "Timbrado",
            "Factura",
            "Categoria",
            "Total",
            "IVA 5%",
            "IVA 10%",
            "Exentas",
        ]
    )
    for invoice in invoices:
        sheet.append(
            [
                invoice.get("issue_date"),
                invoice.get("ruc"),
                invoice.get("timbrado"),
                invoice.get("invoice_number"),
                invoice.get("category"),
                invoice.get("total"),
                invoice.get("vat_5"),
                invoice.get("vat_10"),
                invoice.get("exempt"),
            ]
        )

    buffer = BytesIO()
    workbook.save(buffer)
    return buffer.getvalue()
