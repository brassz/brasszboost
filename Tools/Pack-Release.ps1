# Zip o EXE para enviar. Nao inclui Tools\private.xml.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $PSScriptRoot "Build-Exe.ps1")

$exe = Join-Path $root "dist\BrasszBoost.exe"
if (-not (Test-Path $exe)) { throw "BrasszBoost.exe nao foi gerado." }

$out = Join-Path $root "BrasszBoost-dist.zip"
if (Test-Path $out) { Remove-Item $out -Force }

$staging = Join-Path $env:TEMP ("BrasszBoost-dist-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $staging | Out-Null
Copy-Item $exe $staging
$leia = @"
Brassz Boost
============
1. Dois cliques em BrasszBoost.exe
2. Aceite o pedido de administrador do Windows
3. Entre com o email e a senha do Supabase

Sem login valido o painel nao abre.
"@
Set-Content -Path (Join-Path $staging "LEIA-ME.txt") -Value $leia -Encoding UTF8

Compress-Archive -Path (Join-Path $staging "*") -DestinationPath $out -Force
Remove-Item $staging -Recurse -Force
Write-Host "Pacote: $out"
Write-Host "Envie o ZIP + email/senha. Nao envie Tools\private.xml."
