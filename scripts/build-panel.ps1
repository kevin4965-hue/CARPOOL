# Compila el panel web para producción con la clave de Google Maps.
#
# La clave se lee de .secrets/maps.txt (línea panel=...), que git ignora.
# El repositorio solo guarda el marcador TU_API_KEY_DE_GOOGLE_MAPS: la clave
# real se pone en la copia compilada (apps/panel/build/web), nunca en web/.
#
# Uso, desde la raíz del repositorio:
#   powershell -ExecutionPolicy Bypass -File scripts\build-panel.ps1
#   firebase deploy --only hosting --project prod

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$secretos = Join-Path $raiz '.secrets\maps.txt'
$marcador = 'TU_API_KEY_DE_GOOGLE_MAPS'

if (-not (Test-Path $secretos)) {
    throw "Falta $secretos con la línea panel=<clave>."
}
$linea = Get-Content $secretos | Where-Object { $_.Trim().StartsWith('panel=') } | Select-Object -First 1
if (-not $linea) { throw "No hay una línea panel= en $secretos." }
$clave = $linea.Trim().Substring('panel='.Length).Trim()
if (-not $clave) { throw "La línea panel= de $secretos está vacía." }

Push-Location (Join-Path $raiz 'apps\panel')
try {
    flutter build web --release "--dart-define=MAPS_KEY=$clave"
    if ($LASTEXITCODE -ne 0) { throw "flutter build web falló ($LASTEXITCODE)." }
} finally {
    Pop-Location
}

$index = Join-Path $raiz 'apps\panel\build\web\index.html'
$html = [IO.File]::ReadAllText($index)
if (-not $html.Contains($marcador)) { throw "No se encontró $marcador en $index." }
[IO.File]::WriteAllText($index, $html.Replace($marcador, $clave), (New-Object Text.UTF8Encoding $false))
Write-Host "Panel compilado en apps\panel\build\web con la clave de Maps."
