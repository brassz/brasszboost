# Helper oculto do Brassz Boost.
# Mantem timer 1ms e prioridade High no cs2.exe sem janela.
# Instalado como tarefa no logon pelo painel. Pode fechar o painel.

$ErrorActionPreference = "SilentlyContinue"
$created = $false
$mutex = New-Object System.Threading.Mutex($true, "Global\BrasszBoostHelper", [ref]$created)
if (-not $created) { exit 0 }

$mod = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $mod "Tweaks.ps1")
. (Join-Path $mod "License.ps1")
. (Join-Path $mod "Supabase.ps1")

$login = Get-BrasszLoginStatus
$lic = Get-BrasszLicenseStatus
if (-not $login.Valid -and -not $lic.Valid) { exit 0 }

try { [BrasszNative]::TimeBeginPeriod(1) | Out-Null } catch { }

$n = 0
while ($true) {
    $n++
    if (($n % 15) -eq 0) {
        $login = Get-BrasszLoginStatus
        $lic = Get-BrasszLicenseStatus
        if (-not $login.Valid -and -not $lic.Valid) { exit 0 }
    }
    try { [BrasszNative]::TimeBeginPeriod(1) | Out-Null } catch { }
    Get-Process -Name "cs2" -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            if ($_.PriorityClass -ne "High") {
                $_.PriorityClass = "High"
                $_.PriorityBoostEnabled = $true
            }
        } catch { }
    }
    Start-Sleep -Seconds 2
}
