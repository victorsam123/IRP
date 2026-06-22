import httpx

from app.core.config import get_settings
from app.models.schemas import DnitValidationResult


class DnitClient:
    def __init__(self) -> None:
        self.settings = get_settings()

    async def validate_invoice(
        self,
        *,
        ruc: str | None,
        timbrado: str | None,
        invoice_number: str | None,
    ) -> DnitValidationResult:
        if not self.settings.dnit_base_url:
            return DnitValidationResult(
                status="not_configured",
                message="Integracion DNIT pendiente de configuracion.",
                details={
                    "ruc": ruc,
                    "timbrado": timbrado,
                    "invoice_number": invoice_number,
                },
            )

        headers = {}
        if self.settings.dnit_api_key:
            headers["Authorization"] = f"Bearer {self.settings.dnit_api_key}"

        async with httpx.AsyncClient(timeout=20) as client:
            response = await client.post(
                f"{self.settings.dnit_base_url.rstrip('/')}/validate",
                headers=headers,
                json={
                    "ruc": ruc,
                    "timbrado": timbrado,
                    "invoice_number": invoice_number,
                },
            )
            response.raise_for_status()
            return DnitValidationResult(status="ok", details=response.json())
