# Login Brassz Boost via Supabase (Auth + tabela public.logins se existir).
$script:SbModDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:SbRoot = Split-Path -Parent $script:SbModDir
$script:SbLocalDir = Join-Path $env:LOCALAPPDATA "BrasszBoost"
$script:SbSession = Join-Path $script:SbLocalDir "session.json"

$script:SbUrl = "https://sapxtqkgpdjxravcbtio.supabase.co"
$script:SbKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNhcHh0cWtncGRqeHJhdmNidGlvIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc4NzYyMDQxOCwiZXhwIjoyMTAzMTk2NDE4fQ.Od0dANc-TciLmmfP0IE3qlGPWBvEcVkLpVNUjQ783oo"

function Initialize-SupabaseConfig {
    if ($env:SUPABASE_URL) { $script:SbUrl = $env:SUPABASE_URL.TrimEnd("/") }
    if ($env:SUPABASE_SERVICE_ROLE_KEY) { $script:SbKey = $env:SUPABASE_SERVICE_ROLE_KEY.Trim() }
    foreach ($p in @(
            (Join-Path $script:SbModDir "supabase.secret.json"),
            (Join-Path $script:SbRoot "Tools\supabase.secret.json")
        )) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try {
            $j = Get-Content -Raw $p | ConvertFrom-Json
            if ($j.url) { $script:SbUrl = [string]$j.url.TrimEnd("/") }
            if ($j.serviceRoleKey) { $script:SbKey = [string]$j.serviceRoleKey }
            if ($j.key) { $script:SbKey = [string]$j.key }
        } catch { }
    }
    $script:SbUrl = $script:SbUrl.TrimEnd("/")
}

Initialize-SupabaseConfig

function Get-SupabaseErrorText {
    param($ErrorRecord)
    $raw = $null
    if ($ErrorRecord.ErrorDetails -and $ErrorRecord.ErrorDetails.Message) {
        $raw = [string]$ErrorRecord.ErrorDetails.Message
    }
    if (-not $raw) {
        try {
            $resp = $ErrorRecord.Exception.Response
            if ($resp) {
                $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
                $raw = $sr.ReadToEnd()
            }
        } catch { }
    }
    if ($raw) {
        try {
            $obj = $raw | ConvertFrom-Json
            $t = $null
            if ($obj.error_description) { $t = [string]$obj.error_description }
            elseif ($obj.msg) { $t = [string]$obj.msg }
            elseif ($obj.message) { $t = [string]$obj.message }
            if ($t) {
                if ($t -match "Invalid login" -or $t -match "invalid_grant") {
                    return "Usuario ou senha incorretos."
                }
                return $t
            }
        } catch { }
        if ($raw -match "Invalid login" -or $raw -match "invalid_grant") {
            return "Usuario ou senha incorretos."
        }
        return $raw
    }
    return $ErrorRecord.Exception.Message
}

function Invoke-Supabase {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        $Body = $null,
        [string]$AccessToken = "",
        [hashtable]$ExtraHeaders = $null
    )
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $token = if ($AccessToken) { $AccessToken } else { $script:SbKey }
    $headers = @{
        apikey        = $script:SbKey
        Authorization = "Bearer $token"
        Accept        = "application/json"
    }
    if ($ExtraHeaders) {
        foreach ($k in $ExtraHeaders.Keys) { $headers[$k] = $ExtraHeaders[$k] }
    }
    $uri = $script:SbUrl.TrimEnd("/") + $Path
    try {
        if ($null -ne $Body) {
            $headers["Content-Type"] = "application/json"
            $json = $Body | ConvertTo-Json -Compress -Depth 8
            return Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -Body $json -TimeoutSec 25
        }
        return Invoke-RestMethod -Uri $uri -Method $Method -Headers $headers -TimeoutSec 25
    } catch {
        throw (Get-SupabaseErrorText $_)
    }
}

function ConvertFrom-JwtPayload {
    param([string]$Token)
    if (-not $Token) { return $null }
    $parts = $Token.Split(".")
    if ($parts.Count -lt 2) { return $null }
    $p = $parts[1].Replace("-", "+").Replace("_", "/")
    switch ($p.Length % 4) {
        2 { $p += "==" }
        3 { $p += "=" }
    }
    try {
        $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p))
        return ($json | ConvertFrom-Json)
    } catch {
        return $null
    }
}

function Read-BrasszSession {
    if (-not (Test-Path -LiteralPath $script:SbSession)) { return $null }
    try {
        return (Get-Content -Raw $script:SbSession | ConvertFrom-Json)
    } catch {
        return $null
    }
}

function Save-BrasszSession {
    param($Session)
    if (-not (Test-Path -LiteralPath $script:SbLocalDir)) {
        New-Item -ItemType Directory -Path $script:SbLocalDir -Force | Out-Null
    }
    ($Session | ConvertTo-Json -Depth 6) | Set-Content -Path $script:SbSession -Encoding UTF8
}

function Clear-BrasszSession {
    if (Test-Path -LiteralPath $script:SbSession) {
        Remove-Item -LiteralPath $script:SbSession -Force -ErrorAction SilentlyContinue
    }
}

function New-LoginStatus {
    param(
        [bool]$Valid,
        [string]$Reason = "",
        [string]$Source = "",
        [string]$Email = "",
        [string]$Name = "",
        [string]$UserId = "",
        $ExpiresAt = $null,
        [bool]$Issuer = $false
    )
    $days = 0
    if ($ExpiresAt) {
        try { $days = [Math]::Max(0, [int][Math]::Ceiling(([DateTime]$ExpiresAt - [DateTime]::UtcNow).TotalDays)) } catch { $days = 0 }
    }
    return [pscustomobject]@{
        Valid     = $Valid
        Reason    = $Reason
        Source    = $Source
        Email     = $Email
        Name      = $Name
        UserId    = $UserId
        ExpUtc    = $ExpiresAt
        DaysLeft  = $days
        Issuer    = $Issuer
    }
}

function Get-RowProperty($Row, [string[]]$Names) {
    foreach ($n in $Names) {
        $p = $Row.PSObject.Properties[$n]
        if ($p -and $null -ne $p.Value -and [string]$p.Value -ne "") {
            return $p.Value
        }
    }
    return $null
}

function Test-LoginRowActive($Row) {
    $v = Get-RowProperty $Row @("active", "ativo", "enabled", "is_active")
    if ($null -eq $v) { return $true }
    $s = ([string]$v).ToLowerInvariant()
    if ($s -eq "false" -or $s -eq "0" -or $s -eq "nao" -or $s -eq "no") { return $false }
    return [bool]$v
}

function Get-LoginRowExpiry($Row) {
    $v = Get-RowProperty $Row @("expires_at", "validade", "expira", "valid_until", "expires", "exp")
    if ($null -eq $v) { return $null }
    try { return [DateTime]::SpecifyKind([DateTime]$v, "Utc") } catch { return $null }
}

function Connect-BrasszTableLogin {
    param([string]$Login, [string]$Password)
    $enc = [Uri]::EscapeDataString($Login)
    $tables = @("logins", "usuarios", "users", "accounts", "profiles")
    foreach ($table in $tables) {
        $candidates = @()
        foreach ($col in @("email", "username", "login", "user", "usuario")) {
            try {
                $rows = Invoke-Supabase -Method GET -Path "/rest/v1/${table}?select=*&${col}=eq.${enc}&limit=5"
                if ($rows) { $candidates += @($rows) }
            } catch {
                $m = $_.Exception.Message
                if ($m -match "PGRST205" -or $m -match "Could not find the table") { break }
            }
        }
        if ($candidates.Count -eq 0) { continue }
        foreach ($row in $candidates) {
            $pass = Get-RowProperty $row @("password", "senha", "pass", "password_hash")
            if ($null -eq $pass) { continue }
            $passText = [string]$pass
            if ($passText.StartsWith('$2')) {
                throw "A senha em $table esta com hash. Use o Auth do Supabase (email/senha) ou texto puro."
            }
            if ($passText -ne $Password) { continue }
            if (-not (Test-LoginRowActive $row)) { throw "Este login esta desativado." }
            $exp = Get-LoginRowExpiry $row
            if ($exp -and $exp -le [DateTime]::UtcNow) { throw "Este login expirou." }
            $email = [string](Get-RowProperty $row @("email", "username", "login", "user"))
            $name = [string](Get-RowProperty $row @("display_name", "nome", "name", "full_name"))
            $id = [string](Get-RowProperty $row @("id", "uuid", "user_id"))
            $session = [ordered]@{
                source        = "table"
                table         = $table
                email         = $email
                name          = $name
                user_id       = $id
                expires_at    = if ($exp) { $exp.ToString("o") } else { [DateTime]::UtcNow.AddYears(2).ToString("o") }
                access_token  = ""
                refresh_token = ""
            }
            Save-BrasszSession $session
            return (Get-BrasszLoginStatus)
        }
        throw "Usuario ou senha incorretos."
    }
    return $null
}

function Connect-BrasszAuthLogin {
    param([string]$Email, [string]$Password)
    $body = @{ email = $Email; password = $Password }
    $tok = Invoke-Supabase -Method POST -Path "/auth/v1/token?grant_type=password" -Body $body
    if (-not $tok.access_token) { throw "Resposta de login sem token." }
    $user = $tok.user
    $metaName = ""
    try {
        if ($user.user_metadata.name) { $metaName = [string]$user.user_metadata.name }
        elseif ($user.user_metadata.full_name) { $metaName = [string]$user.user_metadata.full_name }
        elseif ($user.user_metadata.nome) { $metaName = [string]$user.user_metadata.nome }
    } catch { }
    $expMeta = $null
    try {
        $rawExp = $user.user_metadata.expires_at
        if (-not $rawExp) { $rawExp = $user.app_metadata.expires_at }
        if ($rawExp) { $expMeta = [DateTime]::SpecifyKind([DateTime]$rawExp, "Utc") }
    } catch { }
    $jwt = ConvertFrom-JwtPayload $tok.access_token
    $jwtExp = $null
    if ($jwt -and $jwt.exp) {
        $jwtExp = [DateTimeOffset]::FromUnixTimeSeconds([int64]$jwt.exp).UtcDateTime
    }
    $exp = if ($expMeta) { $expMeta } else { [DateTime]::UtcNow.AddYears(2) }
    if ($expMeta -and $expMeta -le [DateTime]::UtcNow) { throw "Este login expirou." }
    $session = [ordered]@{
        source        = "auth"
        email         = [string]$user.email
        name          = $metaName
        user_id       = [string]$user.id
        expires_at    = $exp.ToString("o")
        token_exp     = if ($jwtExp) { $jwtExp.ToString("o") } else { $null }
        access_token  = [string]$tok.access_token
        refresh_token = [string]$tok.refresh_token
    }
    Save-BrasszSession $session
    return (Get-BrasszLoginStatus)
}

function Connect-BrasszLogin {
    param(
        [Parameter(Mandatory = $true)][string]$Login,
        [Parameter(Mandatory = $true)][string]$Password
    )
    $user = $Login.Trim()
    $pass = $Password
    if (-not $user -or -not $pass) { throw "Preencha login e senha." }

    $authErr = $null
    if ($user -match "@") {
        try { return (Connect-BrasszAuthLogin -Email $user -Password $pass) } catch { $authErr = $_.Exception.Message }
    }

    try {
        $table = Connect-BrasszTableLogin -Login $user -Password $pass
        if ($table) { return $table }
    } catch {
        if ($_.Exception.Message -match "Usuario ou senha") { throw }
        if ($_.Exception.Message -match "expirou" -or $_.Exception.Message -match "desativado" -or $_.Exception.Message -match "hash") { throw }
    }

    if ($user -notmatch "@") {
        try { return (Connect-BrasszAuthLogin -Email $user -Password $pass) } catch { $authErr = $_.Exception.Message }
    }

    if ($authErr -match "Invalid login" -or $authErr -match "invalid_grant") {
        throw "Usuario ou senha incorretos."
    }
    if ($authErr) { throw $authErr }
    throw "Usuario nao encontrado no Supabase. Cadastre em Authentication > Users ou na tabela public.logins."
}

function Update-BrasszAuthSession {
    $sess = Read-BrasszSession
    if (-not $sess -or $sess.source -ne "auth" -or -not $sess.refresh_token) { return $false }
    try {
        $tok = Invoke-Supabase -Method POST -Path "/auth/v1/token?grant_type=refresh_token" -Body @{ refresh_token = [string]$sess.refresh_token }
        if (-not $tok.access_token) { return $false }
        $sess.access_token = [string]$tok.access_token
        if ($tok.refresh_token) { $sess.refresh_token = [string]$tok.refresh_token }
        $jwt = ConvertFrom-JwtPayload $tok.access_token
        if ($jwt -and $jwt.exp) {
            $sess.token_exp = [DateTimeOffset]::FromUnixTimeSeconds([int64]$jwt.exp).UtcDateTime.ToString("o")
        }
        Save-BrasszSession $sess
        return $true
    } catch {
        return $false
    }
}

function Get-BrasszLoginStatus {
    if (Get-Command Test-IsLicenseIssuer -ErrorAction SilentlyContinue) {
        if (Test-IsLicenseIssuer) {
            $sess = Read-BrasszSession
            $email = if ($sess -and $sess.email) { [string]$sess.email } else { "emissor" }
            $name = if ($sess -and $sess.name) { [string]$sess.name } else { "Emissor" }
            return New-LoginStatus -Valid $true -Reason "issuer" -Source "issuer" -Email $email -Name $name -UserId "OWNER" -Issuer $true
        }
    }
    $sess = Read-BrasszSession
    if (-not $sess) {
        return New-LoginStatus -Valid $false -Reason "sem-sessao"
    }
    $exp = $null
    if ($sess.expires_at) {
        try { $exp = [DateTime]::SpecifyKind([DateTime]$sess.expires_at, "Utc") } catch { }
    }
    if ($exp -and $exp -le [DateTime]::UtcNow) {
        return New-LoginStatus -Valid $false -Reason "expirada" -Email ([string]$sess.email) -Name ([string]$sess.name) -UserId ([string]$sess.user_id) -ExpiresAt $exp
    }
    if ($sess.source -eq "auth") {
        $tokenExp = $null
        if ($sess.token_exp) {
            try { $tokenExp = [DateTime]::SpecifyKind([DateTime]$sess.token_exp, "Utc") } catch { }
        }
        if ($tokenExp -and $tokenExp -le [DateTime]::UtcNow.AddMinutes(2)) {
            [void](Update-BrasszAuthSession)
        }
    }
    $name = if ($sess.name) { [string]$sess.name } else { [string]$sess.email }
    return New-LoginStatus -Valid $true -Reason "ok" -Source ([string]$sess.source) -Email ([string]$sess.email) -Name $name -UserId ([string]$sess.user_id) -ExpiresAt $exp
}

function New-BrasszAuthUser {
    param(
        [Parameter(Mandatory = $true)][string]$Email,
        [Parameter(Mandatory = $true)][string]$Password,
        [string]$Name = "",
        [int]$Days = 0
    )
    $meta = @{ name = $Name }
    if ($Days -gt 0) {
        $meta.expires_at = [DateTime]::UtcNow.AddDays($Days).ToString("o")
    }
    $body = @{
        email         = $Email.Trim()
        password      = $Password
        email_confirm = $true
        user_metadata = $meta
    }
    return Invoke-Supabase -Method POST -Path "/auth/v1/admin/users" -Body $body
}

function Get-BrasszAuthUsers {
    $r = Invoke-Supabase -Method GET -Path "/auth/v1/admin/users?page=1&per_page=50"
    if ($r.users) { return @($r.users) }
    if ($r -is [array]) { return @($r) }
    return @()
}

function Show-LoginWindow {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase | Out-Null
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Brassz Boost - Login"
        Width="520" Height="420"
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
      <TextBlock Text="Entrar" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold"/>
      <TextBlock x:Name="Hint" TextWrapping="Wrap" Foreground="#858784" FontSize="13" Margin="0,8,0,14"
                 Text="Use o email e a senha cadastrados no Supabase."/>
      <TextBlock Text="EMAIL / USUARIO" Foreground="#858784" FontSize="10" FontWeight="Bold" Margin="0,0,0,4"/>
      <TextBox x:Name="UserBox" Height="36" Background="#111410" Foreground="#F2F2F0" BorderBrush="#858784"
               FontSize="13" Padding="8,8" CaretBrush="#C8FF00" Margin="0,0,0,10"/>
      <TextBlock Text="SENHA" Foreground="#858784" FontSize="10" FontWeight="Bold" Margin="0,0,0,4"/>
      <PasswordBox x:Name="PassBox" Height="36" Background="#111410" Foreground="#F2F2F0" BorderBrush="#858784"
                   FontSize="13" Padding="8,8" Margin="0,0,0,8"/>
      <TextBlock x:Name="Err" Foreground="#E06C6C" FontSize="12" Height="36" Margin="0,4,0,8" TextWrapping="Wrap"/>
      <DockPanel LastChildFill="False">
        <Button x:Name="BtnOk" Content="ENTRAR" Width="140" Height="36" DockPanel.Dock="Right"
                Background="#C8FF00" Foreground="#050505" FontWeight="SemiBold" BorderThickness="0"/>
        <Button x:Name="BtnCancel" Content="Sair" Width="90" Height="36" Margin="0,0,10,0" DockPanel.Dock="Right"
                Background="#111410" Foreground="#F2F2F0" BorderBrush="#858784"/>
      </DockPanel>
    </StackPanel>
  </Border>
</Window>
"@
    $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    if (Get-Command Set-WpfLogo -ErrorAction SilentlyContinue) {
        Set-WpfLogo -ImageControl ($w.FindName("AppLogo")) -FallbackControl ($w.FindName("LogoFallback")) -Window $w
    }
    $userBox = $w.FindName("UserBox")
    $passBox = $w.FindName("PassBox")
    $err = $w.FindName("Err")
    $script:LoginAccepted = $false
    $w.FindName("BtnCancel").Add_Click({ $w.Close() })
    $doLogin = {
        $err.Text = ""
        try {
            $null = Connect-BrasszLogin -Login $userBox.Text -Password $passBox.Password
            $script:LoginAccepted = $true
            $w.Close()
        } catch {
            $err.Text = $_.Exception.Message
        }
    }
    $w.FindName("BtnOk").Add_Click($doLogin)
    $passBox.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq "Return") { & $doLogin }
    })
    $w.Add_MouseLeftButtonDown({ try { $w.DragMove() } catch { } })
    $w.ShowDialog() | Out-Null
    return [bool]$script:LoginAccepted
}

function Assert-BrasszLogin {
    $st = Get-BrasszLoginStatus
    if ($st.Valid) { return $st }
    $ok = Show-LoginWindow
    if (-not $ok) { return $null }
    return (Get-BrasszLoginStatus)
}
