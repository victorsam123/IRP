$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$backend = Join-Path $root "backend"

$fallback = Join-Path $env:LOCALAPPDATA "Python\pythoncore-3.14-64\python.exe"
$python = $null
if (Test-Path $fallback) {
  $python = $fallback
} else {
  $python = (Get-Command python -ErrorAction SilentlyContinue).Source
}

if (-not $python) {
  throw "No se encontro Python. Instala Python o agrega python.exe al PATH."
}

$ip = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object {
    $_.IPAddress -notlike "127.*" -and
    $_.IPAddress -notlike "169.254.*" -and
    $_.PrefixOrigin -ne "WellKnown"
  } |
  Select-Object -First 1 -ExpandProperty IPAddress)

if (-not $ip) {
  $ip = "TU_IP_LOCAL"
}

Start-Process -WindowStyle Hidden -FilePath $python -ArgumentList @(
  "-m",
  "uvicorn",
  "app.main:app",
  "--host",
  "0.0.0.0",
  "--port",
  "8000"
) -WorkingDirectory $backend

Start-Process -WindowStyle Hidden -FilePath $python -ArgumentList @(
  "-m",
  "http.server",
  "8080",
  "--bind",
  "0.0.0.0"
) -WorkingDirectory $root

Write-Host ""
Write-Host "Preview para celular:"
Write-Host "http://$ip`:8080/preview/dashboard.html"
Write-Host ""
Write-Host "Backend OCR:"
Write-Host "http://$ip`:8000/api/health"
Write-Host ""
Write-Host "Abre la URL preview en el celular conectado al mismo Wi-Fi."
