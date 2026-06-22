from datetime import date, datetime
from enum import StrEnum
from typing import Any
from uuid import UUID

from pydantic import BaseModel, Field


class ExpenseCategory(StrEnum):
    salud = "salud"
    educacion = "educacion"
    alimentacion = "alimentacion"
    vestimenta = "vestimenta"
    vivienda = "vivienda"
    servicios_basicos = "servicios_basicos"
    transporte = "transporte"
    otros_deducibles = "otros_deducibles"
    no_deducible = "no_deducible"


DEDUCTIBLE_CATEGORIES = {
    ExpenseCategory.salud,
    ExpenseCategory.educacion,
    ExpenseCategory.alimentacion,
    ExpenseCategory.vestimenta,
    ExpenseCategory.vivienda,
    ExpenseCategory.servicios_basicos,
    ExpenseCategory.transporte,
    ExpenseCategory.otros_deducibles,
}


class InvoiceExtract(BaseModel):
    ruc: str | None = None
    timbrado: str | None = None
    invoice_number: str | None = None
    issue_date: date | None = None
    total: int | None = Field(default=None, ge=0)
    vat_5: int | None = Field(default=None, ge=0)
    vat_10: int | None = Field(default=None, ge=0)
    exempt: int | None = Field(default=None, ge=0)
    raw_text: str
    confidence: float = Field(default=0.0, ge=0, le=1)
    warnings: list[str] = Field(default_factory=list)


class ParseInvoiceRequest(BaseModel):
    raw_text: str


class InvoiceCreate(BaseModel):
    user_id: UUID
    ruc: str | None = None
    timbrado: str | None = None
    invoice_number: str | None = None
    issue_date: date | None = None
    total: int = Field(ge=0)
    vat_5: int = Field(default=0, ge=0)
    vat_10: int = Field(default=0, ge=0)
    exempt: int = Field(default=0, ge=0)
    category: ExpenseCategory
    supplier_name: str | None = None
    raw_text: str | None = None
    image_path: str | None = None


class InvoiceRead(InvoiceCreate):
    id: UUID
    is_deductible: bool
    created_at: datetime


class AnnualIncomeUpsert(BaseModel):
    user_id: UUID
    fiscal_year: int = Field(ge=2020, le=2100)
    gross_taxed_income: int = Field(ge=0)


class TaxEstimate(BaseModel):
    user_id: UUID
    fiscal_year: int
    gross_taxed_income: int
    deductible_expenses: int
    non_deductible_expenses: int
    taxable_net_income: int
    applied_rate: float
    estimated_tax: int
    bracket_label: str


class DashboardResponse(BaseModel):
    estimate: TaxEstimate
    by_category: dict[str, int]
    invoice_count: int


class DnitValidationResult(BaseModel):
    status: str
    details: dict[str, Any] = Field(default_factory=dict)
    message: str | None = None
