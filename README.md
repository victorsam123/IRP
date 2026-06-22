# IRP-RSP Paraguay

Aplicacion movil Flutter con backend FastAPI y base de datos Supabase/PostgreSQL para escanear facturas paraguayas y estimar el IRP-RSP.

## Estructura

- `backend/`: API FastAPI para parsing de facturas, calculo IRP-RSP, persistencia via Supabase y exportacion PDF/Excel.
- `mobile/`: app Flutter para registro/login, carga de ingresos, OCR con camara, correccion manual y dashboard.
- `supabase/`: esquema SQL inicial con tablas, storage bucket y politicas RLS.

## Funcionalidades incluidas

- Registro/login con Supabase Auth desde Flutter.
- Carga y actualizacion de ingresos anuales gravados.
- Captura de factura con camara y OCR local usando Google ML Kit.
- Extraccion de RUC, timbrado, numero de factura, fecha, total, IVA 5%, IVA 10% y exentas.
- Clasificacion de gastos: salud, educacion, alimentacion, vestimenta, vivienda, servicios basicos, transporte, otros deducibles y no deducible.
- Correccion manual de datos extraidos antes de guardar.
- Calculo: ingresos anuales gravados - gastos deducibles = renta neta imponible.
- Tasas IRP-RSP configurables 8%, 9% o 10% segun tramo.
- Dashboard con ingresos, deducibles, no deducibles, renta neta e impuesto estimado.
- Exportacion de reporte en PDF y Excel desde el backend.
- Adaptador preparado para futura validacion DNIT de RUC, timbrado y comprobantes electronicos.

## Configuracion rapida

1. Crear un proyecto en Supabase.
2. Ejecutar `supabase/schema.sql` en el SQL editor.
3. Copiar `backend/.env.example` a `backend/.env` y completar valores.
4. Copiar `mobile/.env.example` a `mobile/.env` y completar valores.

## Backend

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn app.main:app --reload
```

La API quedara disponible en `http://127.0.0.1:8000`.

## Mobile

```powershell
cd mobile
flutter create . --platforms=android,ios
flutter pub get
flutter run
```

En emulador Android, usar `API_BASE_URL=http://10.0.2.2:8000`; en dispositivo fisico, usar la IP local de la PC. El comando `flutter create .` agrega los proyectos nativos que no se pudieron generar aqui porque Flutter no esta disponible en el PATH de esta sesion.

Para Android, confirmar permisos de camara e internet en `android/app/src/main/AndroidManifest.xml` si el scaffold no los agrega automaticamente:

```xml
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.INTERNET" />
```

## Nota tributaria

Los tramos IRP-RSP y criterios de deducibilidad estan modelados como configuracion inicial en `backend/app/services/tax.py`. Deben ser revisados por un asesor tributario o actualizados contra normativa vigente antes de uso productivo.
