$ErrorActionPreference = "Stop"
$ServerDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$PythonExe = Join-Path $ServerDir ".venv\Scripts\python.exe"

if (-not (Test-Path $PythonExe)) {
    Write-Error "No se encontro el entorno virtual en $PythonExe"
    exit 1
}

# Detener cualquier instancia previa escuchando en el puerto 8000
$existing = Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty OwningProcess -Unique
foreach ($pidToStop in $existing) {
    if ($pidToStop -and $pidToStop -ne $PID) {
        Stop-Process -Id $pidToStop -Force -ErrorAction SilentlyContinue
    }
}

$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
    Select-Object -ExpandProperty IPAddress

Write-Host "===============================================" -ForegroundColor Cyan
Write-Host " Servidor de Notas y Transcripcion (Python 3.11)" -ForegroundColor Cyan
Write-Host "===============================================" -ForegroundColor Cyan
foreach ($ip in $ips) {
    Write-Host " URL en tu red Wi-Fi: http://$($ip):8000" -ForegroundColor Green
}
Write-Host " Abriendo navegador en http://localhost:8000 ..." -ForegroundColor Green
Write-Host " Presiona Ctrl+C para detener el servidor." -ForegroundColor Yellow
Write-Host ""

Start-Job -ScriptBlock {
    Start-Sleep -Milliseconds 1500
    Start-Process "http://localhost:8000"
} | Out-Null

Set-Location $ServerDir
& $PythonExe -m uvicorn main:app --host 0.0.0.0 --port 8000
