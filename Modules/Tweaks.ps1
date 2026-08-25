# Brassz Boost - tweaks de sistema, CS2, energia e FPS.
# Requer PowerShell 5.1+ e (para a maioria das acoes) administrador.

$script:BoostModuleRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

if (-not ("BrasszNative" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Diagnostics;
using System.Security.Principal;

public static class BrasszNative {
    [DllImport("winmm.dll", EntryPoint = "timeBeginPeriod")]
    public static extern uint TimeBeginPeriod(uint ms);

    [DllImport("winmm.dll", EntryPoint = "timeEndPeriod")]
    public static extern uint TimeEndPeriod(uint ms);

    [DllImport("psapi.dll")]
    public static extern int EmptyWorkingSet(IntPtr hProcess);

    [DllImport("ntdll.dll")]
    public static extern int NtSetSystemInformation(int classId, ref int info, int length);

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool LookupPrivilegeValue(string system, string name, out long luid);

    [DllImport("advapi32.dll", SetLastError = true)]
    public static extern bool AdjustTokenPrivileges(IntPtr token, bool disable, ref TOKEN_PRIVILEGES neu, int len, IntPtr prev, IntPtr ret);

    [StructLayout(LayoutKind.Sequential)]
    public struct TOKEN_PRIVILEGES {
        public int Count;
        public long Luid;
        public int Attr;
    }

    public static bool EnablePrivilege(string name) {
        IntPtr token;
        if (!OpenProcessToken(Process.GetCurrentProcess().Handle, 0x0028, out token)) return false;
        long luid;
        if (!LookupPrivilegeValue(null, name, out luid)) return false;
        TOKEN_PRIVILEGES tp = new TOKEN_PRIVILEGES();
        tp.Count = 1;
        tp.Luid = luid;
        tp.Attr = 2;
        return AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
    }

    public static int PurgeStandbyList() {
        EnablePrivilege("SeProfileSingleProcessPrivilege");
        EnablePrivilege("SeIncreaseQuotaPrivilege");
        int cmd = 4; // MemoryPurgeStandbyList
        return NtSetSystemInformation(80, ref cmd, 4);
    }
}
"@ -ErrorAction Stop
}

$script:BoostLog = {
    param($Message, $Level)
    $color = switch ($Level) {
        "ok"    { "Green" }
        "warn"  { "Yellow" }
        "error" { "Red" }
        default { "Gray" }
    }
    Write-Host $Message -ForegroundColor $color
}

function Set-BoostLogger {
    param([scriptblock]$Logger)
    $script:BoostLog = $Logger
}

function Write-Boost {
    param([string]$Message, [ValidateSet("info","ok","warn","error")][string]$Level = "info")
    & $script:BoostLog $Message $Level
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Ensure-RegistryKey {
    param([string]$Path)
    if (-not (Test-Path $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
}

function Set-RegValue {
    param(
        [string]$Path,
        [string]$Name,
        $Value,
        [Microsoft.Win32.RegistryValueKind]$Type = [Microsoft.Win32.RegistryValueKind]::DWord
    )
    Ensure-RegistryKey -Path $Path
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

function Invoke-Safe {
    param([string]$Label, [scriptblock]$Action)
    try {
        & $Action
        Write-Boost "$Label - ok" "ok"
        return $true
    } catch {
        Write-Boost "$Label - falhou: $($_.Exception.Message)" "error"
        return $false
    }
}

# ---------------------------------------------------------------------------
# CS2
# ---------------------------------------------------------------------------

function Get-SteamLibraries {
    $libs = New-Object System.Collections.Generic.List[string]
    $steam = $null
    try {
        $steam = (Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -ErrorAction Stop).SteamPath
    } catch { }

    if (-not $steam) { return @() }
    $steam = $steam -replace "/", "\"
    [void]$libs.Add($steam)

    $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
    if (Test-Path $vdf) {
        $text = Get-Content -Path $vdf -Raw -ErrorAction SilentlyContinue
        [regex]::Matches($text, '"path"\s+"([^"]+)"') | ForEach-Object {
            $p = $_.Groups[1].Value -replace "\\\\", "\"
            if ($p -and -not $libs.Contains($p)) { [void]$libs.Add($p) }
        }
    }
    return $libs
}

function Get-Cs2ExecutablePath {
    $running = Get-Process -Name "cs2" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($running -and $running.Path) { return $running.Path }

    foreach ($lib in Get-SteamLibraries) {
        $candidate = Join-Path $lib "steamapps\common\Counter-Strike Global Offensive\game\bin\win64\cs2.exe"
        if (Test-Path $candidate) { return $candidate }
        $alt = Join-Path $lib "steamapps\common\Counter-Strike 2\game\bin\win64\cs2.exe"
        if (Test-Path $alt) { return $alt }
    }
    return $null
}

function Get-Cs2Process {
    return Get-Process -Name "cs2" -ErrorAction SilentlyContinue
}

function Set-Cs2ProcessPriority {
    param([ValidateSet("High","AboveNormal","Realtime","Normal")][string]$Priority = "High")
    $procs = @(Get-Cs2Process)
    if ($procs.Count -eq 0) {
        Write-Boost "CS2 nao esta em execucao agora. IFEO + helper aplicam High quando o jogo abrir." "warn"
        return $false
    }
    foreach ($p in $procs) {
        $p.PriorityClass = $Priority
        try { $p.PriorityBoostEnabled = $true } catch { }
        Write-Boost "cs2.exe (PID $($p.Id)) prioridade $Priority" "ok"
    }
    return $true
}

function Set-Cs2IfeoPriority {
    # Persistente: o Windows sobe cs2.exe ja em High, sem painel aberto.
    # 3 = High (1 Idle, 2 Normal, 3 High, 4 Realtime, 5 Below, 6 Above)
    $key = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\cs2.exe\PerfOptions"
    Ensure-RegistryKey $key
    Set-RegValue $key "CpuPriorityClass" 3
    Set-RegValue $key "IoPriority" 3
    Write-Boost "IFEO: cs2.exe CpuPriorityClass=3 (High) persistente" "ok"
}

function Remove-Cs2IfeoPriority {
    $key = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\cs2.exe\PerfOptions"
    if (Test-Path $key) { Remove-Item -Path $key -Recurse -Force -ErrorAction SilentlyContinue }
    Write-Boost "IFEO de prioridade do CS2 removido" "ok"
}

function Set-Cs2FullscreenOptimizationsOff {
    $path = Get-Cs2ExecutablePath
    if (-not $path) {
        Write-Boost "cs2.exe nao encontrado. Abra o CS2 uma vez ou instale via Steam." "warn"
        return $false
    }
    $key = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers"
    Ensure-RegistryKey $key
    $flags = "~ DISABLEDXMAXIMIZEDWINDOWEDMODE HIGHDPIAWARE"
    New-ItemProperty -Path $key -Name $path -Value $flags -PropertyType String -Force | Out-Null
    Write-Boost "Otimizacoes de tela cheia desativadas para CS2" "ok"
    return $true
}

function Set-Cs2HighPerformanceGpu {
    $path = Get-Cs2ExecutablePath
    if (-not $path) {
        Write-Boost "cs2.exe nao encontrado para preferencia de GPU." "warn"
        return $false
    }
    $keys = @(
        "HKLM:\SOFTWARE\Microsoft\DirectX\UserGpuPreference",
        "HKLM:\SOFTWARE\Microsoft\DirectX\UserGpuPreferences",
        "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
    )
    foreach ($key in $keys) {
        Ensure-RegistryKey $key
        New-ItemProperty -Path $key -Name $path -Value "GpuPreference=2;" -PropertyType String -Force | Out-Null
    }
    Write-Boost "GPU alto desempenho (GpuPreference=2) no cs2.exe (HKLM + HKCU)" "ok"
    return $true
}

function Remove-Cs2HighPerformanceGpu {
    $path = Get-Cs2ExecutablePath
    if (-not $path) { return }
    foreach ($key in @(
        "HKLM:\SOFTWARE\Microsoft\DirectX\UserGpuPreference",
        "HKLM:\SOFTWARE\Microsoft\DirectX\UserGpuPreferences",
        "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
    )) {
        if (Test-Path $key) {
            Remove-ItemProperty -Path $key -Name $path -Force -ErrorAction SilentlyContinue
        }
    }
}

function Disable-Cs2PowerThrottling {
    Set-RegValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" -Name "PowerThrottlingOff" -Value 1
    Write-Boost "Power throttling do Windows desativado (EcoQoS)" "ok"
}

# ---------------------------------------------------------------------------
# Energia
# ---------------------------------------------------------------------------

function Get-ActivePowerPlan {
    $out = powercfg /getactivescheme 2>$null | Out-String
    if ($out -match '([0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})\s+\((.+)\)') {
        return [pscustomobject]@{ Guid = $Matches[1]; Name = $Matches[2].Trim() }
    }
    return [pscustomobject]@{ Guid = $null; Name = "Desconhecido" }
}

function Get-PowerPlanGuidByName {
    param([string]$Pattern, [string]$Exclude = "")
    $lines = powercfg /list 2>$null
    foreach ($line in $lines) {
        if ($line -match '([0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})\s+\((.+)\)') {
            $guid = $Matches[1]
            $name = $Matches[2].Trim()
            if ($Exclude -and $name -match $Exclude) { continue }
            if ($name -match $Pattern) { return $guid }
        }
    }
    return $null
}

function Enable-UltimatePerformancePlan {
    $ultimate = "e9a42b02-d5df-448d-aa00-03f14749eb61"
    $existing = Get-PowerPlanGuidByName -Pattern "Desempenho M"
    if (-not $existing) {
        $existing = Get-PowerPlanGuidByName -Pattern "Ultimate Performance" -Exclude "ExitLag|Star Boost"
    }
    if (-not $existing) {
        powercfg -duplicatescheme $ultimate | Out-Null
        $existing = Get-PowerPlanGuidByName -Pattern "Desempenho M"
        if (-not $existing) {
            $existing = Get-PowerPlanGuidByName -Pattern "Ultimate Performance" -Exclude "ExitLag|Star Boost"
        }
    }
    if (-not $existing) {
        Write-Boost "Plano Ultimate Performance indisponivel neste Windows. Aplicando Alto Desempenho." "warn"
        return Enable-HighPerformancePlan
    }
    powercfg /setactive $existing | Out-Null
    Set-GamingPowerSettings
    Write-Boost "Plano Ultimate Performance ativado" "ok"
    return $true
}

function Enable-HighPerformancePlan {
    $guid = Get-PowerPlanGuidByName -Pattern "High performance|Alto desempenho"
    if (-not $guid) { $guid = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c" }
    powercfg /setactive $guid | Out-Null
    Set-GamingPowerSettings
    Write-Boost "Plano Alto Desempenho ativado" "ok"
    return $true
}

function Restore-BalancedPowerPlan {
    $guid = Get-PowerPlanGuidByName -Pattern "Balanced|Equilibrado"
    if (-not $guid) { $guid = "381b4222-f694-41f0-9685-ff5bb260df2e" }
    powercfg /setactive $guid | Out-Null
    Write-Boost "Plano Equilibrado restaurado" "ok"
}

function Set-GamingPowerSettings {
    # CPU sempre em 100% no AC, sem parking, sem ASPM, sem suspensao USB.
    powercfg /setacvalueindex scheme_current sub_processor PROCTHROTTLEMIN 100 | Out-Null
    powercfg /setacvalueindex scheme_current sub_processor PROCTHROTTLEMAX 100 | Out-Null
    powercfg /setdcvalueindex scheme_current sub_processor PROCTHROTTLEMIN 100 | Out-Null
    powercfg /setdcvalueindex scheme_current sub_processor PROCTHROTTLEMAX 100 | Out-Null

    powercfg /setacvalueindex scheme_current SUB_PCIEXPRESS ASPM 0 | Out-Null
    powercfg /setdcvalueindex scheme_current SUB_PCIEXPRESS ASPM 0 | Out-Null

    # USB selective suspend
    powercfg /setacvalueindex scheme_current 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0 | Out-Null
    powercfg /setdcvalueindex scheme_current 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0 | Out-Null

    # Core parking min cores (nem todos os Windows expoe o alias)
    powercfg /setacvalueindex scheme_current sub_processor CPMINCORES 100 2>$null | Out-Null
    powercfg /setdcvalueindex scheme_current sub_processor CPMINCORES 100 2>$null | Out-Null

    # Processor performance boost: Aggressive (2)
    powercfg /setacvalueindex scheme_current sub_processor PERFBOOSTMODE 2 2>$null | Out-Null

    # Hard disk never sleep
    powercfg /setacvalueindex scheme_current sub_disk DISKIDLE 0 | Out-Null

    # Display timeout 15 min (nao desliga no meio de uma fila)
    powercfg /setacvalueindex scheme_current sub_video VIDEOIDLE 900 | Out-Null

    powercfg /setactive scheme_current | Out-Null
    Write-Boost "Ajustes de energia gamer aplicados (CPU 100%, ASPM off, USB off)" "ok"
}

# ---------------------------------------------------------------------------
# FPS / sistema
# ---------------------------------------------------------------------------

function Enable-WindowsGameMode {
    Set-RegValue "HKCU:\Software\Microsoft\GameBar" "AllowAutoGameMode" 1
    Set-RegValue "HKCU:\Software\Microsoft\GameBar" "AutoGameModeEnabled" 1
    Set-RegValue "HKCU:\Software\Microsoft\GameBar" "UseNexusForGameBarEnabled" 0
    Write-Boost "Modo Jogo do Windows ativado" "ok"
}

function Disable-XboxGameDvr {
    Set-RegValue "HKCU:\System\GameConfigStore" "GameDVR_Enabled" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" "AppCaptureEnabled" 0
    Set-RegValue "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" "AllowGameDVR" 0
    Set-RegValue "HKCU:\Software\Microsoft\GameBar" "ShowStartupPanel" 0
    Write-Boost "Xbox Game Bar / Game DVR desativados (menos overlay = mais FPS)" "ok"
}

function Enable-HardwareGpuScheduling {
    Set-RegValue "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" "HwSchMode" 2
    Write-Boost "Agendamento de GPU por hardware ativado (reinicie o PC para aplicar)" "warn"
}

function Set-VisualEffectsForPerformance {
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects" "VisualFXSetting" 2
    $desk = "HKCU:\Control Panel\Desktop"
    Set-RegValue $desk "DragFullWindows" 0
    Set-RegValue $desk "MenuShowDelay" 0
    New-ItemProperty -Path $desk -Name "UserPreferencesMask" -Value ([byte[]](0x90,0x12,0x03,0x80,0x10,0x00,0x00,0x00)) -PropertyType Binary -Force | Out-Null
    Set-RegValue "HKCU:\Control Panel\Desktop\WindowMetrics" "MinAnimate" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "ListviewAlphaSelect" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "TaskbarAnimations" 0
    Set-RegValue "HKCU:\Software\Microsoft\Windows\DWM" "EnableAeroPeek" 0
    Write-Boost "Efeitos visuais ajustados para desempenho" "ok"
}

function Restore-VisualEffectsDefault {
    Set-RegValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects" "VisualFXSetting" 0
    Write-Boost "Efeitos visuais restaurados para o padrao do Windows" "ok"
}

function Set-RegOnControlSets {
    param(
        [string]$Tail,
        [string]$Name,
        $Value,
        [Microsoft.Win32.RegistryValueKind]$Type = [Microsoft.Win32.RegistryValueKind]::DWord
    )
    foreach ($set in @("CurrentControlSet", "ControlSet001")) {
        $p = "HKLM:\SYSTEM\$set\$Tail"
        if ($set -eq "CurrentControlSet" -or (Test-Path "HKLM:\SYSTEM\$set")) {
            Set-RegValue -Path $p -Name $Name -Value $Value -Type $Type
        }
    }
}

function Set-ForegroundProcessorScheduling {
    # Decimal 26 (0x1A): short quantum, variable, foreground boost.
    Set-RegOnControlSets -Tail "Control\PriorityControl" -Name "Win32PrioritySeparation" -Value 26
    Write-Boost "Win32PrioritySeparation=26 em CurrentControlSet e ControlSet001" "ok"
}

function Restore-ForegroundProcessorScheduling {
    Set-RegOnControlSets -Tail "Control\PriorityControl" -Name "Win32PrioritySeparation" -Value 2
    Write-Boost "Win32PrioritySeparation restaurado para 2 (padrao)" "ok"
}

function Disable-NduService {
    # Start=4 Disabled. NDU pode causar stutter / RAM extra.
    Set-RegOnControlSets -Tail "Services\Ndu" -Name "Start" -Value 4
    Stop-Service -Name "Ndu" -Force -ErrorAction SilentlyContinue
    Write-Boost "NDU desativado (Start=4). Reinicie o PC para aplicar 100%." "warn"
}

function Restore-NduService {
    Set-RegOnControlSets -Tail "Services\Ndu" -Name "Start" -Value 2
    Write-Boost "NDU restaurado (Start=2 Automatic). Reinicie o PC." "warn"
}

function Set-NetworkGamingTweaks {
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "NetworkThrottlingIndex" -1
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "SystemResponsiveness" 0

    Ensure-RegistryKey "HKLM:\SOFTWARE\Microsoft\MSMQ\Parameters"
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\MSMQ\Parameters" "TCPNoDelay" 1

    $ifRoot = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces"
    if (Test-Path $ifRoot) {
        Get-ChildItem $ifRoot | ForEach-Object {
            $p = $_.PSPath
            $ip = (Get-ItemProperty $p -ErrorAction SilentlyContinue).IPAddress
            $dhcp = (Get-ItemProperty $p -ErrorAction SilentlyContinue).DhcpIPAddress
            if ($ip -or $dhcp) {
                New-ItemProperty -Path $p -Name "TcpAckFrequency" -Value 1 -PropertyType DWord -Force | Out-Null
                New-ItemProperty -Path $p -Name "TCPNoDelay" -Value 1 -PropertyType DWord -Force | Out-Null
            }
        }
    }

    # Evita que o Windows limite trafego em segundo plano
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "NoLazyMode" 1
    Write-Boost "Tweaks de rede aplicados (Nagle off, sem throttle de multimedia)" "ok"
}

function Restore-NetworkGamingTweaks {
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "NetworkThrottlingIndex" 10
    Set-RegValue "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" "SystemResponsiveness" 20
    Write-Boost "Throttle de rede multimedia restaurado" "ok"
}

function Set-MmCssGamesProfile {
    $key = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games"
    Ensure-RegistryKey $key
    New-ItemProperty -Path $key -Name "Affinity" -Value 0 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $key -Name "Background Only" -Value "False" -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $key -Name "Clock Rate" -Value 10000 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $key -Name "GPU Priority" -Value 8 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $key -Name "Priority" -Value 6 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $key -Name "Scheduling Category" -Value "High" -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $key -Name "SFIO Priority" -Value "High" -PropertyType String -Force | Out-Null
    Write-Boost "Perfil MMCSS Games (prioridade de GPU/IO) aplicado" "ok"
}

function Disable-MouseAcceleration {
    Set-RegValue "HKCU:\Control Panel\Mouse" "MouseSpeed" 0
    Set-RegValue "HKCU:\Control Panel\Mouse" "MouseThreshold1" 0
    Set-RegValue "HKCU:\Control Panel\Mouse" "MouseThreshold2" 0
    Write-Boost "Aceleracao do mouse desativada (raw input do CS2 agradece)" "ok"
}

function Enable-TimerResolution {
    [BrasszNative]::TimeBeginPeriod(1) | Out-Null
    Write-Boost "Timer resolution 1ms neste processo" "ok"
}

function Disable-TimerResolution {
    [BrasszNative]::TimeEndPeriod(1) | Out-Null
}

function Clear-BackgroundWorkingSets {
    $skip = @("cs2","csgo","steam","steamservice","steamwebhelper","dwm","csrss","winlogon","lsass","services","smss","system")
    $n = 0
    Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.Id -ne $PID -and $skip -notcontains $_.ProcessName.ToLowerInvariant()
    } | ForEach-Object {
        try {
            [void][BrasszNative]::EmptyWorkingSet($_.Handle)
            $n++
        } catch { }
    }
    Write-Boost "Working set liberado em $n processos (CS2/Steam preservados)" "ok"
}

function Clear-StandbyList {
    $code = [BrasszNative]::PurgeStandbyList()
    if ($code -eq 0) {
        Write-Boost "Lista de memoria standby limpa" "ok"
        return $true
    }
    Write-Boost "Falha ao limpar standby (codigo $code). Rode como admin." "error"
    return $false
}

function Disable-SysMainService {
    Stop-Service -Name "SysMain" -Force -ErrorAction SilentlyContinue
    Set-Service -Name "SysMain" -StartupType Manual -ErrorAction Stop
    Write-Boost "SysMain (Superfetch) parado - menos I/O em background" "ok"
}

function Restore-SysMainService {
    Set-Service -Name "SysMain" -StartupType Automatic -ErrorAction Stop
    Start-Service -Name "SysMain" -ErrorAction SilentlyContinue
    Write-Boost "SysMain restaurado" "ok"
}

# ---------------------------------------------------------------------------
# Win11Debloat (oficial)
# ---------------------------------------------------------------------------

function Start-Win11DebloatGui {
    Write-Boost "Baixando e abrindo Win11Debloat (Raphire)..." "info"
    $cmd = '& ([scriptblock]::Create((irm "https://debloat.raphi.re/")))'
    Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoProfile", "-ExecutionPolicy", "Bypass", "-NoExit", "-Command", $cmd
    )
    Write-Boost "Win11Debloat aberto em outra janela. Use a interface oficial." "ok"
}

function Start-Win11DebloatGaming {
    Write-Boost "Aplicando Debloat Gamer via Win11Debloat oficial (pode demorar)..." "info"
    $params = @(
        "-CreateRestorePoint",
        "-DisableTelemetry",
        "-DisableSuggestions",
        "-DisableDVR",
        "-DisableGameBarIntegration",
        "-DisableWidgets",
        "-DisableCopilot",
        "-DisableBing",
        "-DisableAnimations",
        "-DisableTransparency",
        "-DisableMouseAcceleration",
        "-DisableStickyKeys",
        "-DisableFastStartup",
        "-Silent"
    )
    $joined = $params -join " "
    $cmd = "& ([scriptblock]::Create((irm 'https://debloat.raphi.re/'))) $joined"
    Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoProfile", "-ExecutionPolicy", "Bypass", "-NoExit", "-Command", $cmd
    )
    Write-Boost "Debloat Gamer iniciado em outra janela (Win11Debloat oficial)." "ok"
}

function Get-HelperScriptPath {
    return (Join-Path $script:BoostModuleRoot "Helper.ps1")
}

function Test-BrasszHelperRunning {
    try {
        $m = [System.Threading.Mutex]::OpenExisting("Global\BrasszBoostHelper")
        $m.Dispose()
        return $true
    } catch {
        return $false
    }
}

function Install-BrasszHelper {
    $helper = Get-HelperScriptPath
    if (-not (Test-Path $helper)) { throw "Helper.ps1 nao encontrado" }

    $taskName = "BrasszBoost Helper"
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

    $arg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$helper`""
    $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument $arg
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
    $principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -RunLevel Highest -LogonType Interactive
    $settings = $null
    try {
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
    } catch {
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    }
    try { $settings.Hidden = $true } catch { }
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null

    Start-BrasszHelperNow
    Write-Boost "Helper oculto instalado no logon (timer 1ms + prioridade CS2). Pode fechar o painel." "ok"
}

function Start-BrasszHelperNow {
    if (Test-BrasszHelperRunning) { return }
    $helper = Get-HelperScriptPath
    Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -WindowStyle Hidden -ArgumentList @(
        "-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", $helper
    ) | Out-Null
    Start-Sleep -Milliseconds 400
}

function Uninstall-BrasszHelper {
    Unregister-ScheduledTask -TaskName "BrasszBoost Helper" -Confirm:$false -ErrorAction SilentlyContinue
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object {
        $_.CommandLine -and $_.CommandLine -like "*Helper.ps1*"
    } | ForEach-Object {
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Write-Boost "Helper oculto removido" "ok"
}

# ---------------------------------------------------------------------------
# Pacotes
# ---------------------------------------------------------------------------

function Invoke-FullFpsBoost {
    Invoke-Safe "Plano Ultimate Performance" { Enable-UltimatePerformancePlan | Out-Null }
    Invoke-Safe "Modo Jogo" { Enable-WindowsGameMode }
    Invoke-Safe "Game DVR off" { Disable-XboxGameDvr }
    Invoke-Safe "HAGS" { Enable-HardwareGpuScheduling }
    Invoke-Safe "Efeitos visuais" { Set-VisualEffectsForPerformance }
    Invoke-Safe "Win32PrioritySeparation 26" { Set-ForegroundProcessorScheduling }
    Invoke-Safe "NDU off" { Disable-NduService }
    Invoke-Safe "Rede" { Set-NetworkGamingTweaks }
    Invoke-Safe "MMCSS" { Set-MmCssGamesProfile }
    Invoke-Safe "Mouse" { Disable-MouseAcceleration }
    Invoke-Safe "Power throttling" { Disable-Cs2PowerThrottling }
    Invoke-Safe "FSO CS2" { Set-Cs2FullscreenOptimizationsOff | Out-Null }
    Invoke-Safe "GPU CS2 (regedit)" { Set-Cs2HighPerformanceGpu | Out-Null }
    Invoke-Safe "IFEO prioridade CS2" { Set-Cs2IfeoPriority }
    Invoke-Safe "Prioridade CS2 agora" { Set-Cs2ProcessPriority -Priority High | Out-Null }
    Invoke-Safe "Helper persistente" { Install-BrasszHelper }
    Write-Boost "Boost persistente aplicado. Pode fechar o painel. Reinicie o PC para NDU/HAGS/Win32Priority." "ok"
}

function Invoke-RestoreDefaults {
    Restore-BalancedPowerPlan
    Restore-VisualEffectsDefault
    Restore-NetworkGamingTweaks
    Restore-ForegroundProcessorScheduling
    Restore-NduService
    Remove-Cs2IfeoPriority
    Remove-Cs2HighPerformanceGpu
    Uninstall-BrasszHelper
    Disable-TimerResolution
    try { Restore-SysMainService } catch { }
    Write-Boost "Ajustes reversiveis restaurados. Debloat de apps nao e desfeito por aqui." "warn"
}

function Get-SystemSnapshot {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $gpu = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -and $_.Name -notmatch "Microsoft Basic"
    } | Select-Object -First 1)

    $cpuPct = 0
    try {
        $perf = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction Stop
        $cpuPct = [int]$perf.PercentProcessorTime
    } catch {
        if ($cpu -and $cpu.LoadPercentage) { $cpuPct = [int]$cpu.LoadPercentage }
    }
    if ($cpuPct -lt 0) { $cpuPct = 0 }
    if ($cpuPct -gt 100) { $cpuPct = 100 }

    $ramPct = 0
    $ramGb = 0
    if ($os) {
        $total = [double]$os.TotalVisibleMemorySize
        $free = [double]$os.FreePhysicalMemory
        if ($total -gt 0) {
            $ramPct = [int][Math]::Round(100.0 * ($total - $free) / $total)
            $ramGb = [Math]::Round($total / 1MB, 1)
        }
    }

    $ping = $null
    try {
        $r = Test-Connection -ComputerName "1.1.1.1" -Count 1 -ErrorAction Stop
        if ($r.ResponseTime -ne $null) { $ping = [int]$r.ResponseTime }
        elseif ($r.Latency -ne $null) { $ping = [int]$r.Latency }
    } catch { }

    $gpuName = $null
    $gpuDriver = $null
    $gpuTemp = $null
    if ($gpu.Count -gt 0) {
        $gpuName = $gpu[0].Name
        $gpuDriver = $gpu[0].DriverVersion
    }
    $smi = Get-Command "nvidia-smi.exe" -ErrorAction SilentlyContinue
    if ($smi) {
        try {
            $line = (& $smi.Source --query-gpu=name,driver_version,temperature.gpu --format=csv,noheader,nounits 2>$null | Select-Object -First 1)
            if ($line) {
                $p = @($line -split ",")
                if ($p.Count -ge 1 -and $p[0].Trim()) { $gpuName = $p[0].Trim() }
                if ($p.Count -ge 2 -and $p[1].Trim()) { $gpuDriver = $p[1].Trim() }
                if ($p.Count -ge 3) {
                    $t = 0
                    if ([int]::TryParse($p[2].Trim(), [ref]$t)) { $gpuTemp = $t }
                }
            }
        } catch { }
    }

    $cpuTemp = $null
    try {
        $tz = Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop | Select-Object -First 1
        if ($tz) { $cpuTemp = [int](($tz.CurrentTemperature / 10.0) - 273.15) }
    } catch { }

    $win = "Windows"
    try {
        $win = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion").ProductName
    } catch { }

    $cs2cpu = $null
    $cs2 = Get-Cs2Process | Select-Object -First 1
    if ($cs2) {
        try { $cs2cpu = [int]$cs2.CPU } catch { }
    }

    return [pscustomobject]@{
        CpuName   = $(if ($cpu) { $cpu.Name.Trim() } else { "CPU" })
        CpuPct    = $cpuPct
        CpuTemp   = $cpuTemp
        RamPct    = $ramPct
        RamGb     = $ramGb
        GpuName   = $gpuName
        GpuDriver = $gpuDriver
        GpuTemp   = $gpuTemp
        PingMs    = $ping
        Windows   = $win
        User      = $env:USERNAME
        Cs2Cpu    = $cs2cpu
    }
}

function Get-OptimizationScore {
    param($Status)
    if (-not $Status) { $Status = Get-BoostStatus }
    $hags = 0
    try { $hags = [int](Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -ErrorAction Stop).HwSchMode } catch { }
    $bits = @(
        [bool]$Status.Ifeo,
        ($Status.NduStart -eq 4),
        ($Status.Win32Prio -eq 26 -or $Status.Win32Prio -eq 38),
        [bool]$Status.Helper,
        ($Status.GameMode -eq 1),
        ($Status.GameDvr -eq 0),
        ($hags -eq 2)
    )
    $on = @($bits | Where-Object { $_ }).Count
    $pct = [int][Math]::Round(100.0 * $on / $bits.Count)
    return [pscustomobject]@{
        Percent = $pct
        On      = $on
        Total   = $bits.Count
        Ifeo    = [bool]$Status.Ifeo
        Ndu     = ($Status.NduStart -eq 4)
        Prio    = ($Status.Win32Prio -eq 26 -or $Status.Win32Prio -eq 38)
        Helper  = [bool]$Status.Helper
        GameMode= ($Status.GameMode -eq 1)
        DvrOff  = ($Status.GameDvr -eq 0)
        Hags    = ($hags -eq 2)
    }
}

function Get-BoostStatus {
    $plan = Get-ActivePowerPlan
    $cs2 = @(Get-Cs2Process)
    $cs2Path = Get-Cs2ExecutablePath
    $prio = $null
    try { $prio = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl" -ErrorAction Stop).Win32PrioritySeparation } catch { }
    $ndu = $null
    try { $ndu = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\Ndu" -ErrorAction Stop).Start } catch { }
    $ifeo = Test-Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\cs2.exe\PerfOptions"
    return [pscustomobject]@{
        Admin      = Test-IsAdmin
        PowerPlan  = $plan.Name
        Cs2Running = ($cs2.Count -gt 0)
        Cs2Pid     = if ($cs2.Count -gt 0) { $cs2[0].Id } else { $null }
        Cs2Path    = $cs2Path
        GameMode   = (Get-ItemProperty "HKCU:\Software\Microsoft\GameBar" -ErrorAction SilentlyContinue).AutoGameModeEnabled
        GameDvr    = (Get-ItemProperty "HKCU:\System\GameConfigStore" -ErrorAction SilentlyContinue).GameDVR_Enabled
        Win32Prio  = $prio
        NduStart   = $ndu
        Ifeo       = $ifeo
        Helper     = Test-BrasszHelperRunning
    }
}
