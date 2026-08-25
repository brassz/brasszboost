# Gera uma key temporaria. So funciona nesta maquina (precisa de Tools\private.xml).
# Exemplo: powershell -ExecutionPolicy Bypass -File .\Tools\GerarKey.ps1 -Dias 7 -Nome Joao

param(
    [int]$Dias = 7,
    [string]$Nome = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root "Modules\License.ps1")

$created = Initialize-LicenseIssuer
if ($created) {
    Write-Host "Par de chaves RSA criado."
    Write-Host "NUNCA envie a pasta Tools (private.xml) junto com o app."
    Write-Host ""
}

$lic = New-BrasszLicense -Days $Dias -Name $Nome
Write-Host "ID:     $($lic.Id)"
Write-Host "Nome:   $($lic.Name)"
Write-Host "Dias:   $($lic.Days)"
Write-Host "Expira: $($lic.ExpUtc.ToString('yyyy-MM-dd HH:mm')) UTC"
Write-Host ""
Write-Host "KEY:"
Write-Host $lic.Key
try { Set-Clipboard -Value $lic.Key; Write-Host ""; Write-Host "Copiada para a area de transferencia." } catch { }
