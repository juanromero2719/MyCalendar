# Instala el toolchain de Swift en Windows (requiere winget).
# Prerrequisito: Visual Studio / Build Tools con "Desktop development with C++" y un Windows 11 SDK.
$ErrorActionPreference = 'Stop'

# winget vive en %LOCALAPPDATA%\Microsoft\WindowsApps, que a veces no está en el PATH.
$winget = (Get-Command winget -ErrorAction SilentlyContinue).Source
if (-not $winget) {
    $candidate = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path $candidate) { $winget = $candidate }
    else { throw "No se encontró winget. Instala 'App Installer' desde Microsoft Store." }
}

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vc = if (Test-Path $vswhere) {
    & $vswhere -all -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property displayName
}
if (-not $vc) {
    Write-Host "No se encontró el toolset de C++. Instalando Visual Studio Build Tools..." -ForegroundColor Yellow
    & $winget install --id Microsoft.VisualStudio.2022.BuildTools --exact --force `
        --override "--passive --wait --add Microsoft.VisualStudio.Component.Windows11SDK.22621 --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.VC.Tools.ARM64"
} else {
    Write-Host "Toolset de C++ encontrado en: $vc" -ForegroundColor Green
}

if (Get-Command swift -ErrorAction SilentlyContinue) {
    Write-Host "Swift ya está instalado:" -ForegroundColor Green
    swift --version
} else {
    Write-Host "Instalando Swift.Toolchain..." -ForegroundColor Yellow
    & $winget install --id Swift.Toolchain -e --accept-package-agreements --accept-source-agreements
    Write-Host "Listo. Cierra y vuelve a abrir la terminal (y VS Code) para que el PATH se actualice." -ForegroundColor Green
}
