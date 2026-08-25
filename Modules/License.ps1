# Licencas temporarias do Brassz Boost.
# Quem tem Tools\private.xml e o emissor (voce). Quem so tem a pasta do app cola a key.

$script:LicModuleDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:LicRoot = Split-Path -Parent $script:LicModuleDir
$script:LicTools = Join-Path $script:LicRoot "Tools"
$script:LicPrivate = Join-Path $script:LicTools "private.xml"
$script:LicPublic = Join-Path $script:LicModuleDir "license-public.xml"
$script:LicIssued = Join-Path $script:LicTools "issued.json"
$script:LicLocalDir = Join-Path $env:LOCALAPPDATA "BrasszBoost"
$script:LicStore = Join-Path $script:LicLocalDir "license.json"

function Get-AppLogoPath {
    $roots = @()
    if ($script:LicRoot) { $roots += $script:LicRoot }
    if ($PSScriptRoot) { $roots += $PSScriptRoot }
    try { $roots += (Get-Location).Path } catch { }
    foreach ($root in ($roots | Select-Object -Unique)) {
        if (-not $root) { continue }
        foreach ($name in @("logo.png", "logo.jpg", "logo.jpeg", "icon.png", "logo.ico")) {
            $p = Join-Path $root "assets\$name"
            if (Test-Path -LiteralPath $p) { return (Resolve-Path -LiteralPath $p).Path }
        }
    }
    return $null
}

function Set-WpfLogo {
    param($ImageControl, $FallbackControl, $Window)
    $p = Get-AppLogoPath
    if (-not $p -or -not $ImageControl) { return }
    try {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.UriSource = New-Object -TypeName System.Uri -ArgumentList @($p)
        $bmp.EndInit()
        $bmp.Freeze()
        $ImageControl.Source = $bmp
        $ImageControl.Visibility = "Visible"
        if ($FallbackControl) { $FallbackControl.Visibility = "Collapsed" }
        if ($Window) { $Window.Icon = $bmp }
    } catch { }
}

function Get-LicenseSidecarPath {
    return (Join-Path $script:LicRoot "license.key")
}

function Test-IsLicenseIssuer {
    return (Test-Path -LiteralPath $script:LicPrivate)
}

function ConvertTo-Base64Url {
    param([byte[]]$Bytes)
    return ([Convert]::ToBase64String($Bytes).TrimEnd("=") -replace "\+", "-" -replace "/", "_")
}

function ConvertFrom-Base64Url {
    param([string]$Text)
    $s = $Text.Trim() -replace "-", "+" -replace "_", "/"
    switch ($s.Length % 4) {
        2 { $s += "==" }
        3 { $s += "=" }
    }
    return [Convert]::FromBase64String($s)
}

function Get-LicenseRsa {
    param([switch]$Private)
    $path = if ($Private) { $script:LicPrivate } else { $script:LicPublic }
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Arquivo de licenca ausente: $path"
    }
    $xml = [System.IO.File]::ReadAllText($path)
    $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
    $rsa.PersistKeyInCsp = $false
    $rsa.FromXmlString($xml)
    return $rsa
}

function Initialize-LicenseIssuer {
    if (Test-Path -LiteralPath $script:LicPrivate) { return $false }
    if (-not (Test-Path -LiteralPath $script:LicTools)) {
        New-Item -ItemType Directory -Path $script:LicTools -Force | Out-Null
    }
    $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider 2048
    $rsa.PersistKeyInCsp = $false
    [System.IO.File]::WriteAllText($script:LicPrivate, $rsa.ToXmlString($true))
    [System.IO.File]::WriteAllText($script:LicPublic, $rsa.ToXmlString($false))
    if (-not (Test-Path -LiteralPath $script:LicIssued)) {
        [System.IO.File]::WriteAllText($script:LicIssued, "[]")
    }
    $rsa.Clear()
    return $true
}

function New-BrasszLicense {
    param(
        [Parameter(Mandatory = $true)][ValidateRange(1, 3650)][int]$Days,
        [string]$Name = ""
    )
    if (-not (Test-IsLicenseIssuer)) {
        throw "So o emissor pode gerar keys. Tools\private.xml nao encontrado."
    }
    $exp = [DateTimeOffset]::UtcNow.AddDays($Days)
    $id = ([Guid]::NewGuid().ToString("N").Substring(0, 8)).ToUpperInvariant()
    $payloadObj = [ordered]@{
        v   = 1
        id  = $id
        exp = $exp.ToUnixTimeSeconds()
        d   = $Days
        n   = $Name
    }
    $payloadJson = ($payloadObj | ConvertTo-Json -Compress)
    $payloadBytes = [Text.Encoding]::UTF8.GetBytes($payloadJson)
    $rsa = Get-LicenseRsa -Private
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hash = $sha.ComputeHash($payloadBytes)
    $oid = [System.Security.Cryptography.CryptoConfig]::MapNameToOID("SHA256")
    $sig = $rsa.SignHash($hash, $oid)
    $rsa.Clear()
    $key = "BRZ1." + (ConvertTo-Base64Url $payloadBytes) + "." + (ConvertTo-Base64Url $sig)

    $record = [ordered]@{
        id      = $id
        name    = $Name
        days    = $Days
        expUtc  = $exp.UtcDateTime.ToString("o")
        created = [DateTime]::UtcNow.ToString("o")
        key     = $key
    }
    $list = @()
    if (Test-Path -LiteralPath $script:LicIssued) {
        try { $list = @(Get-Content -Raw $script:LicIssued | ConvertFrom-Json) } catch { $list = @() }
    }
    $list = @($list) + @($record)
    $json = $list | ConvertTo-Json -Depth 4
    if (-not $json.StartsWith("[")) { $json = "[$json]" }
    [System.IO.File]::WriteAllText($script:LicIssued, $json)

    return [pscustomobject]@{
        Key    = $key
        Id     = $id
        Name   = $Name
        Days   = $Days
        ExpUtc = $exp.UtcDateTime
    }
}

function Read-BrasszLicenseKey {
    param([string]$Key)
    $raw = ($Key -replace "\s", "").Trim()
    if ($raw -match "BRZ1\.") {
        $raw = $raw.Substring($raw.IndexOf("BRZ1."))
    }
    $parts = $raw.Split(".")
    if ($parts.Count -ne 3 -or $parts[0] -ne "BRZ1") {
        throw "Key invalida. Tem que comecar com BRZ1."
    }
    $payloadBytes = ConvertFrom-Base64Url $parts[1]
    $sig = ConvertFrom-Base64Url $parts[2]
    $payloadJson = [Text.Encoding]::UTF8.GetString($payloadBytes)
    $obj = $payloadJson | ConvertFrom-Json
    $rsa = Get-LicenseRsa
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hash = $sha.ComputeHash($payloadBytes)
    $oid = [System.Security.Cryptography.CryptoConfig]::MapNameToOID("SHA256")
    $ok = $rsa.VerifyHash($hash, $oid, $sig)
    $rsa.Clear()
    if (-not $ok) { throw "Assinatura invalida. Essa key nao foi gerada por este Brassz Boost." }
    $exp = [DateTimeOffset]::FromUnixTimeSeconds([int64]$obj.exp).UtcDateTime
    return [pscustomobject]@{
        Id     = [string]$obj.id
        Name   = [string]$obj.n
        Days   = [int]$obj.d
        ExpUtc = $exp
        Key    = $raw
        ValidSig = $true
    }
}

function Get-StoredLicenseKey {
    $side = Get-LicenseSidecarPath
    if (Test-Path -LiteralPath $side) {
        $t = (Get-Content -Raw $side).Trim()
        if ($t) { return $t }
    }
    if (Test-Path -LiteralPath $script:LicStore) {
        try {
            $j = Get-Content -Raw $script:LicStore | ConvertFrom-Json
            if ($j.key) { return [string]$j.key }
        } catch { }
    }
    return $null
}

function Save-BrasszLicense {
    param([string]$Key)
    $info = Read-BrasszLicenseKey -Key $Key
    if ($info.ExpUtc -le [DateTime]::UtcNow) {
        throw "Key expirada em $($info.ExpUtc.ToString('yyyy-MM-dd HH:mm')) UTC."
    }
    if (-not (Test-Path -LiteralPath $script:LicLocalDir)) {
        New-Item -ItemType Directory -Path $script:LicLocalDir -Force | Out-Null
    }
    $store = [ordered]@{
        key       = $info.Key
        id        = $info.Id
        name      = $info.Name
        expUtc    = $info.ExpUtc.ToString("o")
        activated = [DateTime]::UtcNow.ToString("o")
    }
    ($store | ConvertTo-Json) | Set-Content -Path $script:LicStore -Encoding UTF8
    [System.IO.File]::WriteAllText((Get-LicenseSidecarPath), $info.Key)
    return $info
}

function Clear-BrasszLicense {
    foreach ($p in @($script:LicStore, (Get-LicenseSidecarPath))) {
        if ($p -and (Test-Path -LiteralPath $p)) {
            Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-BrasszLicenseStatus {
    if (Test-IsLicenseIssuer) {
        return [pscustomobject]@{
            Valid   = $true
            Issuer  = $true
            Reason  = "dono"
            Id      = "OWNER"
            Name    = "Emissor"
            ExpUtc  = [DateTime]::UtcNow.AddYears(50)
            DaysLeft = 9999
        }
    }
    $key = Get-StoredLicenseKey
    if (-not $key) {
        return [pscustomobject]@{
            Valid = $false; Issuer = $false; Reason = "sem-key"; Id = $null; Name = $null; ExpUtc = $null; DaysLeft = 0
        }
    }
    try {
        $info = Read-BrasszLicenseKey -Key $key
    } catch {
        return [pscustomobject]@{
            Valid = $false; Issuer = $false; Reason = "invalida"; Id = $null; Name = $null; ExpUtc = $null; DaysLeft = 0
        }
    }
    $now = [DateTime]::UtcNow
    if ($info.ExpUtc -le $now) {
        return [pscustomobject]@{
            Valid = $false; Issuer = $false; Reason = "expirada"; Id = $info.Id; Name = $info.Name; ExpUtc = $info.ExpUtc; DaysLeft = 0
        }
    }
    $left = [Math]::Ceiling(($info.ExpUtc - $now).TotalDays)
    return [pscustomobject]@{
        Valid    = $true
        Issuer   = $false
        Reason   = "ok"
        Id       = $info.Id
        Name     = $info.Name
        ExpUtc   = $info.ExpUtc
        DaysLeft = [int]$left
    }
}

function Show-LicenseWindow {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase | Out-Null
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Brassz Boost - Key"
        Width="560" Height="360"
        WindowStartupLocation="CenterScreen"
        Background="#050505"
        WindowStyle="None"
        ResizeMode="NoResize"
        FontFamily="Segoe UI">
  <Border BorderBrush="#858784" BorderThickness="1" Background="#050505" Padding="22">
    <StackPanel>
      <StackPanel Orientation="Horizontal" Margin="0,0,0,10">
        <Image x:Name="AppLogo" Width="32" Height="32" Margin="0,0,10,0" Stretch="Uniform" Visibility="Collapsed"/>
        <Border x:Name="LogoFallback" Width="32" Height="32" CornerRadius="6" Background="#C8FF00" Margin="0,0,10,0"/>
        <StackPanel VerticalAlignment="Center">
          <TextBlock Text="BRASSZ BOOST" Foreground="#C8FF00" FontWeight="Bold" FontSize="12"/>
        </StackPanel>
      </StackPanel>
      <TextBlock Text="Cole a key de acesso" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold"/>
      <TextBlock x:Name="Hint" TextWrapping="Wrap" Foreground="#858784" FontSize="13" Margin="0,8,0,14"
                 Text="Sem key o painel nao abre. Keys temporarias expiram sozinhas na data."/>
      <TextBox x:Name="KeyBox" Height="72" TextWrapping="Wrap" AcceptsReturn="True"
               Background="#111410" Foreground="#F2F2F0" BorderBrush="#858784" FontFamily="Consolas" FontSize="12"
               Padding="8" CaretBrush="#C8FF00"/>
      <TextBlock x:Name="Err" Foreground="#E06C6C" FontSize="12" Height="36" Margin="0,10,0,8" TextWrapping="Wrap"/>
      <DockPanel LastChildFill="False">
        <Button x:Name="BtnOk" Content="ATIVAR" Width="140" Height="36" DockPanel.Dock="Right"
                Background="#C8FF00" Foreground="#050505" FontWeight="SemiBold" BorderThickness="0"/>
        <Button x:Name="BtnCancel" Content="Sair" Width="90" Height="36" Margin="0,0,10,0" DockPanel.Dock="Right"
                Background="#111410" Foreground="#F2F2F0" BorderBrush="#858784"/>
      </DockPanel>
    </StackPanel>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    Set-WpfLogo -ImageControl ($w.FindName("AppLogo")) -FallbackControl ($w.FindName("LogoFallback")) -Window $w
    $box = $w.FindName("KeyBox")
    $err = $w.FindName("Err")
    $hint = $w.FindName("Hint")
    $st = Get-BrasszLicenseStatus
    if ($st.Reason -eq "expirada") {
        $hint.Text = "Sua key expirou em $($st.ExpUtc.ToString('yyyy-MM-dd')) UTC. Peca outra."
    }
    $script:LicenseAccepted = $false
    $w.FindName("BtnCancel").Add_Click({ $w.Close() })
    $w.FindName("BtnOk").Add_Click({
        try {
            $null = Save-BrasszLicense -Key $box.Text
            $script:LicenseAccepted = $true
            $w.Close()
        } catch {
            $err.Text = $_.Exception.Message
        }
    })
    $w.Add_MouseLeftButtonDown({ try { $w.DragMove() } catch { } })
    $w.ShowDialog() | Out-Null
    return [bool]$script:LicenseAccepted
}

function Assert-BrasszLicense {
    $st = Get-BrasszLicenseStatus
    if ($st.Valid) { return $st }
    $ok = Show-LicenseWindow
    if (-not $ok) { return $null }
    return (Get-BrasszLicenseStatus)
}
