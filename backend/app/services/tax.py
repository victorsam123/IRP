from app.models.schemas import DEDUCTIBLE_CATEGORIES, ExpenseCategory, TaxEstimate


# Placeholder thresholds in PYG. Confirm and update against current DNIT rules
# before production use.
IRP_RSP_BRACKETS = [
    {"up_to": 50_000_000, "rate": 0.08, "label": "Hasta Gs. 50.000.000"},
    {"up_to": 150_000_000, "rate": 0.09, "label": "Gs. 50.000.001 a Gs. 150.000.000"},
    {"up_to": None, "rate": 0.10, "label": "Mas de Gs. 150.000.000"},
]


def is_deductible(category: ExpenseCategory) -> bool:
    return category in DEDUCTIBLE_CATEGORIES


def rate_for_income(taxable_net_income: int) -> tuple[float, str]:
    if taxable_net_income <= 0:
        return 0.0, "Sin renta neta imponible"
    for bracket in IRP_RSP_BRACKETS:
        if bracket["up_to"] is None or taxable_net_income <= bracket["up_to"]:
            return float(bracket["rate"]), str(bracket["label"])
    return 0.10, "Mas de Gs. 150.000.000"


def calculate_estimate(
    *,
    user_id,
    fiscal_year: int,
    gross_taxed_income: int,
    invoices: list[dict],
) -> TaxEstimate:
    deductible = 0
    non_deductible = 0

    for invoice in invoices:
        total = int(invoice.get("total") or 0)
        category = ExpenseCategory(invoice.get("category"))
        if is_deductible(category):
            deductible += total
        else:
            non_deductible += total

    taxable_net_income = max(gross_taxed_income - deductible, 0)
    rate, label = rate_for_income(taxable_net_income)
    estimated_tax = round(taxable_net_income * rate)

    return TaxEstimate(
        user_id=user_id,
        fiscal_year=fiscal_year,
        gross_taxed_income=gross_taxed_income,
        deductible_expenses=deductible,
        non_deductible_expenses=non_deductible,
        taxable_net_income=taxable_net_income,
        applied_rate=rate,
        estimated_tax=estimated_tax,
        bracket_label=label,
    )
