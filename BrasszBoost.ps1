#Requires -Version 5.1
Set-Location -Path $PSScriptRoot

if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne "STA") {
    Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`""
    )
    exit
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

. (Join-Path $PSScriptRoot "Modules\Tweaks.ps1")
. (Join-Path $PSScriptRoot "Modules\License.ps1")
. (Join-Path $PSScriptRoot "Modules\Supabase.ps1")

if (-not (Test-IsAdmin)) {
    $r = [Windows.MessageBox]::Show(
        "O Brassz Boost precisa de administrador para alterar energia, prioridade do CS2 e o registro.`n`nAbrir de novo como admin?",
        "Brassz Boost",
        "YesNo",
        "Warning"
    )
    if ($r -eq "Yes") {
        Start-Process -FilePath "powershell.exe" -Verb RunAs -ArgumentList @(
            "-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`""
        )
    }
    exit
}

$login = Assert-BrasszLogin
if (-not $login -or -not $login.Valid) { exit }

$script:LastBoostFile = Join-Path $env:LOCALAPPDATA "BrasszBoost\lastboost.txt"
$script:CpuHist = New-Object System.Collections.Generic.List[double]
$script:TickN = 0
$script:LastSnap = $null

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        x:Name="Root" Title="Brassz Boost" Width="1320" Height="860"
        MinWidth="1100" MinHeight="740" WindowStartupLocation="CenterScreen"
        Background="#050505" WindowStyle="None" ResizeMode="CanResize" FontFamily="Segoe UI">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="0" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>
    <Style x:Key="BtnBrass" TargetType="Button">
      <Setter Property="Background" Value="#C8FF00"/>
      <Setter Property="Foreground" Value="#050505"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="16,10"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" CornerRadius="10" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#E0FF19"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="BtnGhost" TargetType="Button">
      <Setter Property="Background" Value="#111410"/>
      <Setter Property="Foreground" Value="#F2F2F0"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Padding" Value="12,8"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" BorderBrush="#2A2E2A" BorderThickness="1" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#050505"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="BtnOutline" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#C8FF00"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Padding" Value="18,14"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}" BorderBrush="#C8FF00" BorderThickness="1.5" CornerRadius="10" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#111410"/></Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="NavBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#858784"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="HorizontalContentAlignment" Value="Left"/>
      <Setter Property="Padding" Value="14,10"/>
      <Setter Property="Margin" Value="12,2"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Left" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="bd" Property="Background" Value="#111410"/>
                <Setter Property="Foreground" Value="#F2F2F0"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="WinBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#858784"/>
      <Setter Property="Width" Value="40" />
      <Setter Property="Height" Value="36"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="{TemplateBinding Background}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Style.Triggers>
        <Trigger Property="IsMouseOver" Value="True">
          <Setter Property="Background" Value="#111410"/>
          <Setter Property="Foreground" Value="#F2F2F0"/>
        </Trigger>
      </Style.Triggers>
    </Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#111410"/>
      <Setter Property="BorderBrush" Value="#2A2E2A"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="12"/>
      <Setter Property="Padding" Value="16"/>
    </Style>
    <Style x:Key="Kicker" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#858784"/>
      <Setter Property="FontSize" Value="10"/>
      <Setter Property="FontWeight" Value="Bold"/>
    </Style>
    <Style x:Key="Hint" TargetType="TextBlock">
      <Setter Property="Foreground" Value="#858784"/>
      <Setter Property="FontSize" Value="11"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="28,2,0,10"/>
    </Style>
    <Style x:Key="OptCheck" TargetType="CheckBox">
      <Setter Property="Foreground" Value="#F2F2F0"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <DockPanel LastChildFill="True">
              <Border x:Name="box" Width="18" Height="18" CornerRadius="4" BorderBrush="#858784" BorderThickness="1.5" Background="#050505" Margin="0,1,10,0" DockPanel.Dock="Left" VerticalAlignment="Top">
                <Path x:Name="chk" Data="M3,9 L7,13 L15,4" Stroke="#C8FF00" StrokeThickness="2.2" Visibility="Collapsed"/>
              </Border>
              <ContentPresenter VerticalAlignment="Center"/>
            </DockPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="box" Property="BorderBrush" Value="#C8FF00"/>
                <Setter TargetName="chk" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border BorderBrush="#2A2E2A" BorderThickness="1" Background="#050505">
    <Grid>
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="210"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <Grid.RowDefinitions>
        <RowDefinition Height="*"/>
        <RowDefinition Height="46"/>
      </Grid.RowDefinitions>

      <Border Grid.RowSpan="2" Background="#0A0C0A" BorderBrush="#2A2E2A" BorderThickness="0,0,1,0">
        <Grid>
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
          </Grid.RowDefinitions>
          <StackPanel x:Name="SideBrand" Margin="0,18,0,12" HorizontalAlignment="Center">
            <Image x:Name="AppLogo" Width="72" Height="72" Stretch="Uniform" HorizontalAlignment="Center" Visibility="Collapsed"/>
            <Border x:Name="LogoFallback" Width="56" Height="56" CornerRadius="28" Background="#C8FF00" HorizontalAlignment="Center"/>
            <TextBlock Text="BRASSZ BOOST" Foreground="#F2F2F0" FontWeight="Bold" FontSize="12" HorizontalAlignment="Center" Margin="0,10,0,0"/>
          </StackPanel>
          <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <Button x:Name="NavDash" Content="  Dashboard" Style="{StaticResource NavBtn}" Tag="dash"/>
              <Button x:Name="NavBoost" Content="  Boost" Style="{StaticResource NavBtn}" Tag="boost"/>
              <Button x:Name="NavSys" Content="  Sistema" Style="{StaticResource NavBtn}" Tag="sys"/>
              <Button x:Name="NavProfile" Content="  Perfil de Jogo" Style="{StaticResource NavBtn}" Tag="profile"/>
              <Button x:Name="NavTools" Content="  Ferramentas" Style="{StaticResource NavBtn}" Tag="tools"/>
              <Button x:Name="NavHist" Content="  Historico" Style="{StaticResource NavBtn}" Tag="hist"/>
              <Button x:Name="NavCfg" Content="  Configuracoes" Style="{StaticResource NavBtn}" Tag="cfg"/>
              <Button x:Name="NavLogin" Content="  Login" Style="{StaticResource NavBtn}" Tag="login"/>
            </StackPanel>
          </ScrollViewer>
          <Border Grid.Row="2" Style="{StaticResource Card}" Margin="12,8,12,16" Padding="12">
            <StackPanel>
              <TextBlock Text="STATUS DA CONTA" Style="{StaticResource Kicker}" Margin="0,0,0,6"/>
              <TextBlock x:Name="LicState" Text="ATIVA" Foreground="#C8FF00" FontSize="22" FontWeight="Bold"/>
              <TextBlock x:Name="LicUntil" Text="-" Foreground="#858784" FontSize="11" Margin="0,4,0,0"/>
            </StackPanel>
          </Border>
        </Grid>
      </Border>

      <Grid Grid.Column="1">
        <Grid.RowDefinitions>
          <RowDefinition Height="64"/>
          <RowDefinition Height="*"/>
        </Grid.RowDefinitions>
        <Grid x:Name="TitleBar" Background="#050505">
          <StackPanel VerticalAlignment="Center" Margin="22,0,0,0">
            <TextBlock FontSize="18" FontWeight="SemiBold">
              <Run Text="Bem-vindo, " Foreground="#F2F2F0"/>
              <Run x:Name="RunUser" Text="brassz" Foreground="#C8FF00"/>
            </TextBlock>
            <TextBlock Text="Seu PC otimizado para o maximo desempenho." Foreground="#858784" FontSize="12"/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,8,0">
            <Border x:Name="PillOpt" CornerRadius="14" Padding="12,6" Margin="0,0,10,0" Background="#111410" BorderBrush="#C8FF00" BorderThickness="1">
              <TextBlock x:Name="TxtPill" Text="PC OTIMIZADO" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
            </Border>
            <Button x:Name="BtnMin" Content="-" Style="{StaticResource WinBtn}"/>
            <Button x:Name="BtnClose" Content="x" Style="{StaticResource WinBtn}"/>
          </StackPanel>
        </Grid>

        <Grid Grid.Row="1">
          <!-- DASHBOARD -->
          <ScrollViewer x:Name="PageDash" VerticalScrollBarVisibility="Auto" Padding="18,4,18,12">
            <StackPanel>
              <UniformGrid Columns="4" Margin="0,0,0,10">
                <Border Style="{StaticResource Card}" Margin="0,0,8,0">
                  <StackPanel>
                    <TextBlock Text="CS2 / CARGA" Style="{StaticResource Kicker}"/>
                    <TextBlock x:Name="TxtFps" Text="-" Foreground="#F2F2F0" FontSize="26" FontWeight="Bold" Margin="0,8,0,2"/>
                    <TextBlock x:Name="TxtFpsHint" Text="Abra o CS2 para ver o processo" Foreground="#8DAF00" FontSize="11"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}" Margin="0,0,8,0">
                  <StackPanel>
                    <TextBlock Text="TEMPO DE RESPOSTA" Style="{StaticResource Kicker}"/>
                    <TextBlock x:Name="TxtPing" Text="-" Foreground="#F2F2F0" FontSize="26" FontWeight="Bold" Margin="0,8,0,2"/>
                    <TextBlock x:Name="TxtPingHint" Text="Ping 1.1.1.1" Foreground="#858784" FontSize="11"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}" Margin="0,0,8,0">
                  <StackPanel>
                    <TextBlock Text="USO DE CPU" Style="{StaticResource Kicker}"/>
                    <TextBlock x:Name="TxtCpu" Text="-" Foreground="#F2F2F0" FontSize="26" FontWeight="Bold" Margin="0,8,0,2"/>
                    <TextBlock x:Name="TxtCpuHint" Text="Ao vivo" Foreground="#C8FF00" FontSize="11"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock Text="USO DE RAM" Style="{StaticResource Kicker}"/>
                    <TextBlock x:Name="TxtRam" Text="-" Foreground="#F2F2F0" FontSize="26" FontWeight="Bold" Margin="0,8,0,2"/>
                    <TextBlock x:Name="TxtRamHint" Text="Ao vivo" Foreground="#C8FF00" FontSize="11"/>
                  </StackPanel>
                </Border>
              </UniformGrid>

              <Grid Margin="0,0,0,10">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="1.4*"/>
                  <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Border Style="{StaticResource Card}" Margin="0,0,8,0" Padding="16">
                  <Grid>
                    <Grid.RowDefinitions>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="*"/>
                      <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>
                    <DockPanel>
                      <TextBlock Text="Desempenho em tempo real" Foreground="#F2F2F0" FontWeight="SemiBold" FontSize="14"/>
                      <TextBlock x:Name="TxtChartNow" Text="CPU -" Foreground="#C8FF00" FontSize="12" HorizontalAlignment="Right"/>
                    </DockPanel>
                    <Border Grid.Row="1" Background="#050505" CornerRadius="8" Margin="0,12,0,12" Height="160" ClipToBounds="True">
                      <Canvas x:Name="ChartCpu" ClipToBounds="True">
                        <Polygon x:Name="ChartFill" Fill="#C8FF00" Opacity="0.14"/>
                        <Polyline x:Name="ChartLine" Stroke="#C8FF00" StrokeThickness="2"/>
                      </Canvas>
                    </Border>
                    <UniformGrid Grid.Row="2" Columns="4">
                      <StackPanel>
                        <TextBlock Text="MIN CPU" Style="{StaticResource Kicker}"/>
                        <TextBlock x:Name="TxtMinCpu" Text="-" Foreground="#F2F2F0" FontWeight="SemiBold" FontSize="14"/>
                      </StackPanel>
                      <StackPanel>
                        <TextBlock Text="MAX CPU" Style="{StaticResource Kicker}"/>
                        <TextBlock x:Name="TxtMaxCpu" Text="-" Foreground="#F2F2F0" FontWeight="SemiBold" FontSize="14"/>
                      </StackPanel>
                      <StackPanel>
                        <TextBlock Text="RAM" Style="{StaticResource Kicker}"/>
                        <TextBlock x:Name="TxtChartRam" Text="-" Foreground="#F2F2F0" FontWeight="SemiBold" FontSize="14"/>
                      </StackPanel>
                      <StackPanel>
                        <TextBlock Text="PING" Style="{StaticResource Kicker}"/>
                        <TextBlock x:Name="TxtChartPing" Text="-" Foreground="#F2F2F0" FontWeight="SemiBold" FontSize="14"/>
                      </StackPanel>
                    </UniformGrid>
                  </Grid>
                </Border>
                <Border Style="{StaticResource Card}" Padding="16">
                  <Grid>
                    <Grid.RowDefinitions>
                      <RowDefinition Height="Auto"/>
                      <RowDefinition Height="*"/>
                      <RowDefinition Height="Auto"/>
                    </Grid.RowDefinitions>
                    <TextBlock Text="Status da otimizacao" Foreground="#F2F2F0" FontWeight="SemiBold" FontSize="14"/>
                    <Grid Grid.Row="1" Margin="0,10,0,10">
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                      </Grid.ColumnDefinitions>
                      <Grid Width="132" Height="132" Margin="0,0,14,0">
                        <Ellipse Stroke="#2A2E2A" StrokeThickness="10"/>
                        <Ellipse x:Name="OptRing" Stroke="#C8FF00" StrokeThickness="10" StrokeStartLineCap="Round" StrokeEndLineCap="Round" RenderTransformOrigin="0.5,0.5">
                          <Ellipse.RenderTransform>
                            <RotateTransform Angle="-90"/>
                          </Ellipse.RenderTransform>
                        </Ellipse>
                        <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center">
                          <TextBlock x:Name="TxtOptPct" Text="0%" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold" HorizontalAlignment="Center"/>
                          <TextBlock Text="OTIMIZADO" Foreground="#858784" FontSize="9" FontWeight="Bold" HorizontalAlignment="Center"/>
                        </StackPanel>
                      </Grid>
                      <StackPanel Grid.Column="1" VerticalAlignment="Center">
                        <TextBlock x:Name="StIfeo" Text="CS2 IFEO     -" Foreground="#C5C6C3" FontSize="12" Margin="0,0,0,6"/>
                        <TextBlock x:Name="StNet" Text="Rede         -" Foreground="#C5C6C3" FontSize="12" Margin="0,0,0,6"/>
                        <TextBlock x:Name="StMem" Text="NDU / prio   -" Foreground="#C5C6C3" FontSize="12" Margin="0,0,0,6"/>
                        <TextBlock x:Name="StBg" Text="Helper       -" Foreground="#C5C6C3" FontSize="12" Margin="0,0,0,6"/>
                        <TextBlock x:Name="StSys" Text="Modo Jogo    -" Foreground="#C5C6C3" FontSize="12"/>
                      </StackPanel>
                    </Grid>
                    <Button x:Name="BtnReapply" Grid.Row="2" Content="REAPLICAR BOOST" Style="{StaticResource BtnBrass}" HorizontalAlignment="Stretch"/>
                  </Grid>
                </Border>
              </Grid>

              <UniformGrid Columns="3">
                <Border Style="{StaticResource Card}" Margin="0,0,8,0">
                  <StackPanel>
                    <TextBlock Text="PERFIL ATIVO" Style="{StaticResource Kicker}"/>
                    <Border Background="#050505" CornerRadius="8" Height="72" Margin="0,10,0,10">
                      <TextBlock Text="CS2" Foreground="#C8FF00" FontSize="22" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <TextBlock Text="CS2 COMPETITIVO" Foreground="#F2F2F0" FontWeight="Bold" FontSize="14"/>
                    <Button x:Name="BtnGoBoost" Content="ALTERAR PERFIL  &gt;" Style="{StaticResource BtnGhost}" Margin="0,10,0,0" HorizontalAlignment="Left"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}" Margin="0,0,8,0">
                  <StackPanel>
                    <TextBlock Text="BOOST RAPIDO" Style="{StaticResource Kicker}"/>
                    <TextBlock Text="Aplica o preset recomendado CS2." Foreground="#858784" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,12"/>
                    <Button x:Name="BtnQuickBoost" Content="INICIAR BOOST" Style="{StaticResource BtnOutline}" HorizontalAlignment="Stretch"/>
                    <TextBlock x:Name="TxtLastBoost" Text="Nenhum boost ainda" Foreground="#858784" FontSize="11" Margin="0,10,0,0" HorizontalAlignment="Center"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock Text="ATALHOS RAPIDOS" Style="{StaticResource Kicker}" Margin="0,0,0,10"/>
                    <Button x:Name="BtnQuickRam" Content="Liberar memoria" Style="{StaticResource BtnGhost}" HorizontalAlignment="Stretch" Margin="0,0,0,6"/>
                    <Button x:Name="BtnQuickNet" Content="Otimizar rede" Style="{StaticResource BtnGhost}" HorizontalAlignment="Stretch" Margin="0,0,0,6"/>
                    <Button x:Name="BtnQuickClean" Content="Limpeza rapida" Style="{StaticResource BtnGhost}" HorizontalAlignment="Stretch" Margin="0,0,0,6"/>
                    <Button x:Name="BtnQuickRestore" Content="Restaurar padrao" Style="{StaticResource BtnGhost}" HorizontalAlignment="Stretch" Margin="0"/>
                  </StackPanel>
                </Border>
              </UniformGrid>
            </StackPanel>
          </ScrollViewer>

          <!-- BOOST -->
          <ScrollViewer x:Name="PageBoost" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" Padding="18,4,18,12">
            <StackPanel>
              <DockPanel Margin="0,0,0,10">
                <StackPanel>
                  <TextBlock Text="BOOST" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                  <TextBlock Text="Marque as caixas e aplique" Foreground="#F2F2F0" FontSize="20" FontWeight="Bold"/>
                </StackPanel>
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                  <TextBlock x:Name="TxtSelCount" Text="0 opcoes" Foreground="#C8FF00" FontWeight="Bold" VerticalAlignment="Center" Margin="0,0,12,0"/>
                  <Button x:Name="BtnPresetRec" Content="Recomendado" Style="{StaticResource BtnGhost}" Margin="0,0,8,0"/>
                  <Button x:Name="BtnPresetAll" Content="Tudo" Style="{StaticResource BtnGhost}" Margin="0,0,8,0"/>
                  <Button x:Name="BtnPresetNone" Content="Limpar" Style="{StaticResource BtnGhost}" Margin="0,0,8,0"/>
                  <Button x:Name="BtnApply" Content="APLICAR SELECIONADOS" Style="{StaticResource BtnBrass}" Margin="0"/>
                </StackPanel>
              </DockPanel>
              <UniformGrid Columns="2">
                <Border Style="{StaticResource Card}" Margin="0,0,8,8">
                  <StackPanel>
                    <TextBlock Text="CS2" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                    <TextBlock Text="Prioridade, GPU e tela cheia" Foreground="#F2F2F0" FontSize="15" FontWeight="SemiBold" Margin="0,0,0,10"/>
                    <CheckBox x:Name="ChkIfeo" Style="{StaticResource OptCheck}" IsChecked="True" Content="Prioridade High permanente"/>
                    <TextBlock Style="{StaticResource Hint}" Text="IFEO: o Windows ja abre o cs2.exe em High, mesmo com o painel fechado."/>
                    <CheckBox x:Name="ChkGpu" Style="{StaticResource OptCheck}" IsChecked="True" Content="GPU dedicada no CS2"/>
                    <TextBlock Style="{StaticResource Hint}" Text="GpuPreference=2. Em notebook usa a placa forte."/>
                    <CheckBox x:Name="ChkFso" Style="{StaticResource OptCheck}" IsChecked="True" Content="Desligar otimizacao de tela cheia"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Menos input lag em fullscreen."/>
                    <CheckBox x:Name="ChkHelper" Style="{StaticResource OptCheck}" IsChecked="True" Content="Helper oculto no logon"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Timer 1ms e reforco de prioridade. Pode fechar o app."/>
                    <CheckBox x:Name="ChkCs2Now" Style="{StaticResource OptCheck}" Content="High agora (CS2 aberto)"/>
                    <TextBlock Style="{StaticResource Hint}" Text="So vale se o jogo ja estiver rodando."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}" Margin="0,0,0,8">
                  <StackPanel>
                    <TextBlock Text="ENERGIA" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                    <TextBlock Text="Plano do Windows para jogo" Foreground="#F2F2F0" FontSize="15" FontWeight="SemiBold" Margin="0,0,0,10"/>
                    <CheckBox x:Name="ChkUlt" Style="{StaticResource OptCheck}" IsChecked="True" Content="Desempenho Maximo (Ultimate)"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Plano mais agressivo. Nao usa o da ExitLag."/>
                    <CheckBox x:Name="ChkHigh" Style="{StaticResource OptCheck}" Content="Alto desempenho (alternativa)"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Se os dois estiverem marcados, vale o Ultimate."/>
                    <CheckBox x:Name="ChkTune" Style="{StaticResource OptCheck}" IsChecked="True" Content="CPU 100%, USB e PCIe off"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Menos economia de energia no plano ativo."/>
                    <CheckBox x:Name="ChkEco" Style="{StaticResource OptCheck}" IsChecked="True" Content="Desligar Power Throttling"/>
                    <TextBlock Style="{StaticResource Hint}" Text="O CS2 nao e limitado em segundo plano."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}" Margin="0,0,8,8">
                  <StackPanel>
                    <TextBlock Text="WINDOWS / FPS" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                    <TextBlock Text="Overlay, visual e mouse" Foreground="#F2F2F0" FontSize="15" FontWeight="SemiBold" Margin="0,0,0,10"/>
                    <CheckBox x:Name="ChkGameMode" Style="{StaticResource OptCheck}" IsChecked="True" Content="Modo Jogo"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Windows prioriza o jogo."/>
                    <CheckBox x:Name="ChkDvr" Style="{StaticResource OptCheck}" IsChecked="True" Content="Desligar Game Bar / DVR"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Overlay come FPS."/>
                    <CheckBox x:Name="ChkHags" Style="{StaticResource OptCheck}" IsChecked="True" Content="Agendamento de GPU (HAGS)"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Reinicie o PC depois."/>
                    <CheckBox x:Name="ChkFx" Style="{StaticResource OptCheck}" IsChecked="True" Content="Efeitos visuais no minimo"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Menos animacao do Windows."/>
                    <CheckBox x:Name="ChkMouse" Style="{StaticResource OptCheck}" IsChecked="True" Content="Mouse sem aceleracao"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Pointer Precision off."/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}" Margin="0,0,0,8">
                  <StackPanel>
                    <TextBlock Text="REGISTRO / REDE" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                    <TextBlock Text="Grava e continua depois" Foreground="#F2F2F0" FontSize="15" FontWeight="SemiBold" Margin="0,0,0,10"/>
                    <CheckBox x:Name="ChkPrio" Style="{StaticResource OptCheck}" IsChecked="True" Content="Win32PrioritySeparation = 26"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Mais CPU para o jogo. Reinicie."/>
                    <CheckBox x:Name="ChkNdu" Style="{StaticResource OptCheck}" IsChecked="True" Content="Desativar NDU"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Menos stutter de RAM de rede. Reinicie."/>
                    <CheckBox x:Name="ChkNet" Style="{StaticResource OptCheck}" IsChecked="True" Content="Nagle off + sem throttle"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Pacotes saem mais rapido."/>
                    <CheckBox x:Name="ChkMmCss" Style="{StaticResource OptCheck}" IsChecked="True" Content="Perfil MMCSS Games"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Prioridade de GPU/disco para jogos."/>
                    <CheckBox x:Name="ChkSysMain" Style="{StaticResource OptCheck}" Content="Parar SysMain (opcional)"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Menos I/O em idle."/>
                    <CheckBox x:Name="ChkRam" Style="{StaticResource OptCheck}" Content="Limpar RAM agora"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Nao e permanente."/>
                    <CheckBox x:Name="ChkDebloatGame" Style="{StaticResource OptCheck}" Content="Debloat gamer (Win11Debloat)"/>
                    <TextBlock Style="{StaticResource Hint}" Text="Script oficial. Nao remove apps."/>
                  </StackPanel>
                </Border>
              </UniformGrid>
            </StackPanel>
          </ScrollViewer>

          <ScrollViewer x:Name="PageSys" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" Padding="22">
            <StackPanel>
              <TextBlock Text="SISTEMA" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
              <TextBlock Text="Hardware detectado" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold" Margin="0,0,0,16"/>
              <TextBlock x:Name="TxtSysBody" Text="-" Foreground="#C5C6C3" FontSize="13" TextWrapping="Wrap" LineHeight="22"/>
            </StackPanel>
          </ScrollViewer>

          <ScrollViewer x:Name="PageProfile" Visibility="Collapsed" Padding="22">
            <Border Style="{StaticResource Card}" MaxWidth="480" HorizontalAlignment="Left">
              <StackPanel>
                <TextBlock Text="PERFIL DE JOGO" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                <TextBlock Text="CS2 Competitivo" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold" Margin="0,6,0,10"/>
                <TextBlock Text="Prioridade High, GPU dedicada, FSO off, plano Ultimate, DVR off, mouse raw." Foreground="#858784" TextWrapping="Wrap" Margin="0,0,0,16"/>
                <Button x:Name="BtnProfileApply" Content="APLICAR PERFIL CS2" Style="{StaticResource BtnBrass}" HorizontalAlignment="Left"/>
              </StackPanel>
            </Border>
          </ScrollViewer>

          <ScrollViewer x:Name="PageTools" Visibility="Collapsed" Padding="22">
            <StackPanel>
              <TextBlock Text="FERRAMENTAS" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
              <TextBlock Text="Atalhos e Debloat" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold" Margin="0,0,0,16"/>
              <WrapPanel>
                <Button x:Name="BtnToolsRam" Content="Liberar memoria" Style="{StaticResource BtnGhost}"/>
                <Button x:Name="BtnToolsNet" Content="Otimizar rede" Style="{StaticResource BtnGhost}"/>
                <Button x:Name="BtnToolsRestore" Content="Restaurar padrao" Style="{StaticResource BtnGhost}"/>
                <Button x:Name="BtnDebloat" Content="Abrir Win11Debloat" Style="{StaticResource BtnGhost}"/>
              </WrapPanel>
            </StackPanel>
          </ScrollViewer>

          <Grid x:Name="PageHist" Visibility="Collapsed" Margin="22">
            <Grid.RowDefinitions>
              <RowDefinition Height="Auto"/>
              <RowDefinition Height="*"/>
            </Grid.RowDefinitions>
            <DockPanel Margin="0,0,0,10">
              <StackPanel>
                <TextBlock Text="HISTORICO" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                <TextBlock Text="Log desta sessao" Foreground="#F2F2F0" FontSize="20" FontWeight="Bold"/>
              </StackPanel>
              <Button x:Name="BtnClearLog" Content="limpar" Style="{StaticResource BtnGhost}" HorizontalAlignment="Right" DockPanel.Dock="Right"/>
            </DockPanel>
            <TextBox x:Name="LogBox" Grid.Row="1" Background="#111410" Foreground="#C5C6C3" BorderThickness="0" FontFamily="Consolas" FontSize="12" IsReadOnly="True" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" Padding="12" CaretBrush="#C8FF00"/>
          </Grid>

          <ScrollViewer x:Name="PageCfg" Visibility="Collapsed" Padding="22">
            <StackPanel>
              <TextBlock Text="CONFIGURACOES" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
              <TextBlock Text="Conta e emissor" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold" Margin="0,0,0,12"/>
              <TextBlock x:Name="TxtCfgLic" Text="-" Foreground="#858784" FontSize="13" TextWrapping="Wrap" Margin="0,0,0,16"/>
              <Border x:Name="OwnerBox" Visibility="Collapsed" Style="{StaticResource Card}" Margin="0,0,0,12">
                <StackPanel>
                  <TextBlock Text="CRIAR LOGIN SUPABASE" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                  <TextBlock Text="Grava email/senha no Authentication do projeto. Quem recebe o app entra com isso." Foreground="#858784" FontSize="12" TextWrapping="Wrap" Margin="0,6,0,10"/>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                    <TextBlock Text="Email" Foreground="#858784" VerticalAlignment="Center" Margin="0,0,8,0" Width="48"/>
                    <TextBox x:Name="SbEmailBox" Width="240" Height="28" Background="#050505" Foreground="#F2F2F0" BorderBrush="#2A2E2A" Padding="6,4" CaretBrush="#C8FF00"/>
                  </StackPanel>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                    <TextBlock Text="Senha" Foreground="#858784" VerticalAlignment="Center" Margin="0,0,8,0" Width="48"/>
                    <PasswordBox x:Name="SbPassBox" Width="240" Height="28" Background="#050505" Foreground="#F2F2F0" BorderBrush="#2A2E2A" Padding="6,4"/>
                  </StackPanel>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                    <TextBlock Text="Nome" Foreground="#858784" VerticalAlignment="Center" Margin="0,0,8,0" Width="48"/>
                    <TextBox x:Name="SbNameBox" Width="240" Height="28" Background="#050505" Foreground="#F2F2F0" BorderBrush="#2A2E2A" Padding="6,4" CaretBrush="#C8FF00"/>
                  </StackPanel>
                  <Button x:Name="BtnCreateUser" Content="CRIAR USUARIO" Style="{StaticResource BtnBrass}" HorizontalAlignment="Left" Margin="0,0,0,10"/>
                  <TextBlock x:Name="TxtCfgUsers" Text="-" Foreground="#C5C6C3" FontSize="12" TextWrapping="Wrap"/>
                </StackPanel>
              </Border>
              <Border x:Name="OwnerKeyBox" Visibility="Collapsed" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="GERAR KEY" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
                  <TextBlock Text="Opcional. So nesta maquina (private.xml). Nao envie a pasta Tools." Foreground="#858784" FontSize="12" Margin="0,6,0,10"/>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                    <TextBlock Text="Nome" Foreground="#858784" VerticalAlignment="Center" Margin="0,0,8,0"/>
                    <TextBox x:Name="KeyNameBox" Width="180" Height="28" Background="#050505" Foreground="#F2F2F0" BorderBrush="#2A2E2A" Padding="6,4" CaretBrush="#C8FF00"/>
                  </StackPanel>
                  <WrapPanel>
                    <Button x:Name="BtnKey1" Content="1 dia" Style="{StaticResource BtnGhost}"/>
                    <Button x:Name="BtnKey7" Content="7 dias" Style="{StaticResource BtnGhost}"/>
                    <Button x:Name="BtnKey30" Content="30 dias" Style="{StaticResource BtnGhost}"/>
                    <Button x:Name="BtnKey90" Content="90 dias" Style="{StaticResource BtnGhost}"/>
                  </WrapPanel>
                  <TextBox x:Name="LastKeyBox" Height="64" Margin="0,8,0,8" TextWrapping="Wrap" IsReadOnly="True" Background="#050505" Foreground="#C8FF00" BorderBrush="#2A2E2A" FontFamily="Consolas" FontSize="11" Padding="8"/>
                  <Button x:Name="BtnCopyKey" Content="Copiar key" Style="{StaticResource BtnBrass}" HorizontalAlignment="Left"/>
                </StackPanel>
              </Border>
            </StackPanel>
          </ScrollViewer>

          <ScrollViewer x:Name="PageLogin" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" Padding="22">
            <StackPanel>
              <TextBlock Text="LOGIN" Foreground="#C8FF00" FontSize="11" FontWeight="Bold"/>
              <TextBlock Text="Sessao no Supabase" Foreground="#F2F2F0" FontSize="22" FontWeight="Bold" Margin="0,0,0,16"/>
              <Grid Margin="0,0,0,12">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Border Style="{StaticResource Card}" Margin="0,0,8,0">
                  <StackPanel>
                    <TextBlock Text="SESSAO ATUAL" Style="{StaticResource Kicker}" Margin="0,0,0,12"/>
                    <TextBlock Text="Usuario do Windows" Foreground="#858784" FontSize="11"/>
                    <TextBlock x:Name="TxtLoginUser" Text="-" Foreground="#F2F2F0" FontSize="18" FontWeight="Bold" Margin="0,2,0,12"/>
                    <TextBlock Text="Nome" Foreground="#858784" FontSize="11"/>
                    <TextBlock x:Name="TxtLoginName" Text="-" Foreground="#C8FF00" FontSize="16" FontWeight="SemiBold" Margin="0,2,0,12"/>
                    <TextBlock Text="ID da conta" Foreground="#858784" FontSize="11"/>
                    <TextBlock x:Name="TxtLoginId" Text="-" Foreground="#F2F2F0" FontSize="14" Margin="0,2,0,12"/>
                    <TextBlock Text="Validade" Foreground="#858784" FontSize="11"/>
                    <TextBlock x:Name="TxtLoginUntil" Text="-" Foreground="#F2F2F0" FontSize="14" Margin="0,2,0,12"/>
                    <Border CornerRadius="8" Padding="10,8" Background="#050505" HorizontalAlignment="Left">
                      <TextBlock x:Name="TxtLoginState" Text="ATIVA" Foreground="#C8FF00" FontWeight="Bold" FontSize="13"/>
                    </Border>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource Card}">
                  <StackPanel>
                    <TextBlock Text="ENTRAR" Style="{StaticResource Kicker}" Margin="0,0,0,8"/>
                    <TextBlock x:Name="TxtLoginHint" Text="Email e senha cadastrados no Supabase." Foreground="#858784" FontSize="12" TextWrapping="Wrap" Margin="0,0,0,12"/>
                    <TextBlock Text="EMAIL / USUARIO" Foreground="#858784" FontSize="10" FontWeight="Bold" Margin="0,0,0,4"/>
                    <TextBox x:Name="LoginEmailBox" Height="34" Background="#050505" Foreground="#F2F2F0" BorderBrush="#2A2E2A" FontSize="13" Padding="8,6" CaretBrush="#C8FF00" Margin="0,0,0,8"/>
                    <TextBlock Text="SENHA" Foreground="#858784" FontSize="10" FontWeight="Bold" Margin="0,0,0,4"/>
                    <PasswordBox x:Name="LoginPassBox" Height="34" Background="#050505" Foreground="#F2F2F0" BorderBrush="#2A2E2A" FontSize="13" Padding="8,6"/>
                    <TextBlock x:Name="TxtLoginErr" Foreground="#E06C6C" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,10" MinHeight="18"/>
                    <Button x:Name="BtnLoginEnter" Content="ENTRAR" Style="{StaticResource BtnBrass}" HorizontalAlignment="Left"/>
                  </StackPanel>
                </Border>
              </Grid>
              <Border Style="{StaticResource Card}">
                <DockPanel LastChildFill="True">
                  <Button x:Name="BtnLogout" Content="SAIR DA SESSAO" Style="{StaticResource BtnGhost}" DockPanel.Dock="Right" Margin="12,0,0,0" VerticalAlignment="Center"/>
                  <StackPanel>
                    <TextBlock Text="ENCERRAR SESSAO" Style="{StaticResource Kicker}"/>
                    <TextBlock x:Name="TxtLogoutHint" Text="Sai da conta do Supabase nesta maquina e fecha o painel." Foreground="#858784" FontSize="12" TextWrapping="Wrap" Margin="0,6,0,0"/>
                  </StackPanel>
                </DockPanel>
              </Border>
            </StackPanel>
          </ScrollViewer>
        </Grid>
      </Grid>

      <Border Grid.Row="1" Grid.Column="1" Background="#0A0C0A" BorderBrush="#2A2E2A" BorderThickness="0,1,0,0">
        <DockPanel Margin="16,0">
          <TextBlock x:Name="FootSys" Text="SISTEMA  -" Foreground="#858784" FontSize="11" VerticalAlignment="Center" Margin="0,0,18,0"/>
          <TextBlock x:Name="FootRamGpu" Text="RAM/GPU  -" Foreground="#858784" FontSize="11" VerticalAlignment="Center" Margin="0,0,18,0"/>
          <TextBlock x:Name="FootDriver" Text="DRIVER  -" Foreground="#858784" FontSize="11" VerticalAlignment="Center" Margin="0,0,18,0"/>
          <TextBlock x:Name="FootTemp" Text="TEMP  -" Foreground="#858784" FontSize="11" VerticalAlignment="Center" Margin="0,0,18,0"/>
          <TextBlock x:Name="FootNet" Text="PING  -" Foreground="#858784" FontSize="11" VerticalAlignment="Center"/>
        </DockPanel>
      </Border>
    </Grid>
  </Border>
</Window>
"@

$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
function Get-Ui([string]$Name) { $window.FindName($Name) }
$logBox = Get-Ui "LogBox"
Set-WpfLogo -ImageControl (Get-Ui "AppLogo") -FallbackControl (Get-Ui "LogoFallback") -Window $window

$script:Pages = @{
    dash    = Get-Ui "PageDash"
    boost   = Get-Ui "PageBoost"
    sys     = Get-Ui "PageSys"
    profile = Get-Ui "PageProfile"
    tools   = Get-Ui "PageTools"
    hist    = Get-Ui "PageHist"
    cfg     = Get-Ui "PageCfg"
    login   = Get-Ui "PageLogin"
}
$script:Navs = @{
    dash    = Get-Ui "NavDash"
    boost   = Get-Ui "NavBoost"
    sys     = Get-Ui "NavSys"
    profile = Get-Ui "NavProfile"
    tools   = Get-Ui "NavTools"
    hist    = Get-Ui "NavHist"
    cfg     = Get-Ui "NavCfg"
    login   = Get-Ui "NavLogin"
}

Set-BoostLogger {
    param($Message, $Level)
    $ts = Get-Date -Format "HH:mm:ss"
    $tag = switch ($Level) {
        "ok"    { "OK   " }
        "warn"  { "WARN " }
        "error" { "ERRO " }
        default { "INFO " }
    }
    $line = "[$ts] $tag $Message"
    $window.Dispatcher.Invoke([action]{
        $logBox.AppendText($line + [Environment]::NewLine)
        $logBox.ScrollToEnd()
    })
}

$script:BoostOptions = @(
    @{ Id = "ChkUlt";         Rec = $true;  Label = "Desempenho Maximo"; Act = { Enable-UltimatePerformancePlan | Out-Null } }
    @{ Id = "ChkHigh";        Rec = $false; Label = "Alto desempenho";   Act = { Enable-HighPerformancePlan | Out-Null } }
    @{ Id = "ChkTune";        Rec = $true;  Label = "Tuning energia";    Act = { Set-GamingPowerSettings } }
    @{ Id = "ChkEco";         Rec = $true;  Label = "EcoQoS off";        Act = { Disable-Cs2PowerThrottling } }
    @{ Id = "ChkGameMode";    Rec = $true;  Label = "Modo Jogo";         Act = { Enable-WindowsGameMode } }
    @{ Id = "ChkDvr";         Rec = $true;  Label = "Game DVR off";      Act = { Disable-XboxGameDvr } }
    @{ Id = "ChkHags";        Rec = $true;  Label = "HAGS";              Act = { Enable-HardwareGpuScheduling } }
    @{ Id = "ChkFx";          Rec = $true;  Label = "Efeitos visuais";   Act = { Set-VisualEffectsForPerformance } }
    @{ Id = "ChkMouse";       Rec = $true;  Label = "Mouse";             Act = { Disable-MouseAcceleration } }
    @{ Id = "ChkPrio";        Rec = $true;  Label = "Win32Priority 26";  Act = { Set-ForegroundProcessorScheduling } }
    @{ Id = "ChkNdu";         Rec = $true;  Label = "NDU off";           Act = { Disable-NduService } }
    @{ Id = "ChkNet";         Rec = $true;  Label = "Rede";              Act = { Set-NetworkGamingTweaks } }
    @{ Id = "ChkMmCss";       Rec = $true;  Label = "MMCSS";             Act = { Set-MmCssGamesProfile } }
    @{ Id = "ChkIfeo";        Rec = $true;  Label = "IFEO CS2";          Act = { Set-Cs2IfeoPriority } }
    @{ Id = "ChkGpu";         Rec = $true;  Label = "GPU CS2";           Act = { Set-Cs2HighPerformanceGpu | Out-Null } }
    @{ Id = "ChkFso";         Rec = $true;  Label = "FSO off";           Act = { Set-Cs2FullscreenOptimizationsOff | Out-Null } }
    @{ Id = "ChkHelper";      Rec = $true;  Label = "Helper";            Act = { Install-BrasszHelper } }
    @{ Id = "ChkCs2Now";      Rec = $false; Label = "CS2 High agora";    Act = { Set-Cs2ProcessPriority -Priority High | Out-Null } }
    @{ Id = "ChkSysMain";     Rec = $false; Label = "SysMain";           Act = { Disable-SysMainService } }
    @{ Id = "ChkRam";         Rec = $false; Label = "Limpar RAM";        Act = { Clear-BackgroundWorkingSets; Clear-StandbyList | Out-Null } }
    @{ Id = "ChkDebloatGame"; Rec = $false; Label = "Debloat gamer";     Act = { Start-Win11DebloatGaming } }
)

function Show-Page([string]$Key) {
    foreach ($k in $script:Pages.Keys) {
        $script:Pages[$k].Visibility = if ($k -eq $Key) { "Visible" } else { "Collapsed" }
        $btn = $script:Navs[$k]
        if ($k -eq $Key) {
            $btn.Background = [Windows.Media.BrushConverter]::new().ConvertFrom("#151A12")
            $btn.Foreground = [Windows.Media.BrushConverter]::new().ConvertFrom("#C8FF00")
        } else {
            $btn.Background = [Windows.Media.Brushes]::Transparent
            $btn.Foreground = [Windows.Media.BrushConverter]::new().ConvertFrom("#858784")
        }
    }
}

function Get-SelectedCount {
    $n = 0
    foreach ($o in $script:BoostOptions) {
        $cb = Get-Ui $o.Id
        if ($cb -and $cb.IsChecked) { $n++ }
    }
    return $n
}

function Update-SelCount {
    $el = Get-Ui "TxtSelCount"
    if ($el) { $el.Text = "$(Get-SelectedCount) opcoes marcadas" }
}

function Set-Preset([string]$Mode) {
    foreach ($o in $script:BoostOptions) {
        $cb = Get-Ui $o.Id
        if (-not $cb) { continue }
        switch ($Mode) {
            "rec"  { $cb.IsChecked = [bool]$o.Rec }
            "all"  { $cb.IsChecked = $true }
            "none" { $cb.IsChecked = $false }
        }
    }
    Update-SelCount
}

function Save-LastBoost {
    $dir = Split-Path $script:LastBoostFile
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($script:LastBoostFile, (Get-Date).ToString("yyyy-MM-dd HH:mm"))
}

function Get-LastBoostText {
    if (Test-Path $script:LastBoostFile) {
        return "Ultimo boost: " + (Get-Content $script:LastBoostFile -Raw).Trim()
    }
    return "Nenhum boost ainda"
}

function Set-FlagText($ctrl, [string]$okLabel, [string]$offLabel, [bool]$ok) {
    if (-not $ctrl) { return }
    $ctrl.Text = if ($ok) { $okLabel } else { $offLabel }
    $ctrl.Foreground = if ($ok) {
        [Windows.Media.BrushConverter]::new().ConvertFrom("#C8FF00")
    } else {
        [Windows.Media.BrushConverter]::new().ConvertFrom("#858784")
    }
}

function Update-Chart([System.Collections.Generic.List[double]]$vals, $canvas, $line, $fill) {
    if (-not $canvas -or $vals.Count -lt 2) { return }
    $w = $canvas.ActualWidth; if ($w -lt 20) { $w = 520 }
    $h = $canvas.ActualHeight; if ($h -lt 20) { $h = 150 }
    $pts = New-Object Windows.Media.PointCollection
    $fillPts = New-Object Windows.Media.PointCollection
    $n = $vals.Count
    $fillPts.Add([Windows.Point]::new(0, $h))
    for ($i = 0; $i -lt $n; $i++) {
        $x = $i * ($w / [Math]::Max($n - 1, 1))
        $v = [Math]::Max(0, [Math]::Min(100, $vals[$i]))
        $y = $h - ($v / 100.0) * $h
        $p = [Windows.Point]::new($x, $y)
        [void]$pts.Add($p)
        [void]$fillPts.Add($p)
    }
    [void]$fillPts.Add([Windows.Point]::new($w, $h))
    $line.Points = $pts
    if ($fill) { $fill.Points = $fillPts }
}

function Update-OptRing([int]$Pct) {
    $ring = Get-Ui "OptRing"
    if (-not $ring) { return }
    $r = 61.0
    $circ = 2 * [Math]::PI * $r
    $dash = ($Pct / 100.0) * $circ
    $gap = [Math]::Max(0.1, $circ - $dash)
    $col = New-Object Windows.Media.DoubleCollection
    [void]$col.Add($dash)
    [void]$col.Add($gap)
    $ring.StrokeDashArray = $col
}

function Update-Dashboard {
    $st = Get-BoostStatus
    $login = Get-BrasszLoginStatus
    if (-not $login.Valid) {
        [Windows.MessageBox]::Show("A sessao expirou. O painel vai fechar.", "Brassz Boost", "OK", "Warning") | Out-Null
        $window.Close()
        return
    }
    $score = Get-OptimizationScore -Status $st
    (Get-Ui "TxtOptPct").Text = "$($score.Percent)%"
    Update-OptRing $score.Percent
    if ($score.Percent -ge 80) {
        (Get-Ui "TxtPill").Text = "PC OTIMIZADO"
    } else {
        (Get-Ui "TxtPill").Text = "PC PARCIAL"
    }
    $netOk = $false
    try {
        $v = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile" -ErrorAction Stop).NetworkThrottlingIndex
        $netOk = ($v -eq -1)
    } catch { }
    Set-FlagText (Get-Ui "StIfeo") "CS2 IFEO      ATIVADO" "CS2 IFEO      PENDENTE" $score.Ifeo
    Set-FlagText (Get-Ui "StNet")  "Rede          OTIMIZADA" "Rede          PENDENTE" $netOk
    Set-FlagText (Get-Ui "StMem")  "NDU / prio    ATIVADO" "NDU / prio    PENDENTE" ($score.Ndu -and $score.Prio)
    Set-FlagText (Get-Ui "StBg")   "Helper        ATIVO" "Helper        OFF" $score.Helper
    Set-FlagText (Get-Ui "StSys")  "Modo Jogo     ATIVO" "Modo Jogo     PENDENTE" $score.GameMode

    $nome = if ($login.Name) { $login.Name } else { $login.Email }
    if (-not $nome) { $nome = "brassz" }
    (Get-Ui "LicState").Text = "ATIVA"
    (Get-Ui "TxtLoginName").Text = $nome
    (Get-Ui "TxtLoginId").Text = if ($login.UserId) { $login.UserId } else { "-" }
    (Get-Ui "BtnLoginEnter").IsEnabled = $true

    if ($login.Issuer) {
        (Get-Ui "LicUntil").Text = if ($login.Email -and $login.Email -ne "emissor") { $login.Email } else { "Emissor nesta maquina" }
        (Get-Ui "TxtCfgLic").Text = "Emissor local + Supabase. Crie usuarios na caixa acima para quem for usar o app."
        (Get-Ui "TxtLoginUntil").Text = "Acesso de emissor (private.xml)"
        (Get-Ui "TxtLoginState").Text = "EMISSOR"
        (Get-Ui "TxtLoginHint").Text = "Pode entrar com uma conta Supabase para testar. Nao envie Tools\private.xml."
        (Get-Ui "TxtLogoutHint").Text = "O emissor local continua com acesso. Sair so apaga a conta Supabase salva nesta maquina."
        (Get-Ui "BtnLogout").IsEnabled = [bool](Read-BrasszSession)
    } else {
        $exp = if ($login.ExpUtc) { ([DateTime]$login.ExpUtc).ToLocalTime().ToString("dd/MM/yyyy") } else { "sem data" }
        (Get-Ui "LicUntil").Text = $login.Email
        (Get-Ui "TxtCfgLic").Text = "$($login.Email)  |  $($login.Source)  |  $exp"
        (Get-Ui "TxtLoginUntil").Text = "Valido ate $exp"
        (Get-Ui "TxtLoginState").Text = "SESSAO ATIVA"
        (Get-Ui "TxtLoginHint").Text = "Entre com outro email/senha para trocar a conta nesta maquina."
        (Get-Ui "TxtLogoutHint").Text = "Sai da conta do Supabase nesta maquina e fecha o painel."
        (Get-Ui "BtnLogout").IsEnabled = $true
    }
    (Get-Ui "TxtLastBoost").Text = Get-LastBoostText
    Update-SelCount
}

function Update-Live {
    $script:TickN++
    $doPing = (($script:TickN % 3) -eq 1)
    $snap = $script:LastSnap
    if ($doPing -or -not $snap) {
        $snap = Get-SystemSnapshot
        $script:LastSnap = $snap
    } else {
        $fast = Get-SystemSnapshot
        $fast.PingMs = $snap.PingMs
        $snap = $fast
        $script:LastSnap = $snap
    }

    $script:CpuHist.Add([double]$snap.CpuPct)
    while ($script:CpuHist.Count -gt 40) { $script:CpuHist.RemoveAt(0) }

    $st = Get-BoostStatus
    if ($st.Cs2Running) {
        (Get-Ui "TxtFps").Text = "ONLINE"
        (Get-Ui "TxtFpsHint").Text = "cs2.exe PID $($st.Cs2Pid)  (FPS so no jogo)"
    } else {
        (Get-Ui "TxtFps").Text = "OFF"
        (Get-Ui "TxtFpsHint").Text = "Abra o CS2 para ver o processo"
    }
    if ($snap.PingMs -ne $null) {
        (Get-Ui "TxtPing").Text = "$($snap.PingMs) ms"
        (Get-Ui "TxtPingHint").Text = if ($snap.PingMs -le 30) { "Excelente" } else { "Ping 1.1.1.1" }
        (Get-Ui "TxtChartPing").Text = "$($snap.PingMs) ms"
        (Get-Ui "FootNet").Text = "PING  $($snap.PingMs) ms"
    } else {
        (Get-Ui "TxtPing").Text = "-"
        (Get-Ui "FootNet").Text = "PING  n/d"
    }
    (Get-Ui "TxtCpu").Text = "$($snap.CpuPct)%"
    (Get-Ui "TxtRam").Text = "$($snap.RamPct)%"
    (Get-Ui "TxtRamHint").Text = "$($snap.RamGb) GB"
    (Get-Ui "TxtChartNow").Text = "CPU $($snap.CpuPct)%"
    (Get-Ui "TxtChartRam").Text = "$($snap.RamPct)%"
    if ($script:CpuHist.Count -gt 0) {
        (Get-Ui "TxtMinCpu").Text = "$([int]($script:CpuHist | Measure-Object -Minimum).Minimum)%"
        (Get-Ui "TxtMaxCpu").Text = "$([int]($script:CpuHist | Measure-Object -Maximum).Maximum)%"
    }
    Update-Chart $script:CpuHist (Get-Ui "ChartCpu") (Get-Ui "ChartLine") (Get-Ui "ChartFill")

    $cpuShort = $snap.CpuName
    if ($cpuShort.Length -gt 36) { $cpuShort = $cpuShort.Substring(0, 36) + "..." }
    (Get-Ui "FootSys").Text = "$($snap.Windows)   $cpuShort"
    $gpu = if ($snap.GpuName) { $snap.GpuName } else { "GPU" }
    if ($gpu.Length -gt 28) { $gpu = $gpu.Substring(0, 28) + "..." }
    (Get-Ui "FootRamGpu").Text = "RAM $($snap.RamGb) GB   $gpu"
    $drv = if ($snap.GpuDriver) { $snap.GpuDriver } else { "-" }
    (Get-Ui "FootDriver").Text = "DRIVER  $drv"
    $ct = if ($snap.CpuTemp -ne $null) { "$($snap.CpuTemp) C" } else { "n/d" }
    $gt = if ($snap.GpuTemp -ne $null) { "$($snap.GpuTemp) C" } else { "n/d" }
    (Get-Ui "FootTemp").Text = "TEMP  CPU $ct   GPU $gt"

    (Get-Ui "TxtSysBody").Text = @"
Windows: $($snap.Windows)
CPU: $($snap.CpuName)
Uso CPU: $($snap.CpuPct)%
RAM: $($snap.RamGb) GB ($($snap.RamPct)%)
GPU: $($snap.GpuName)
Driver: $($snap.GpuDriver)
Ping: $($snap.PingMs) ms
Usuario: $($snap.User)
"@
    (Get-Ui "RunUser").Text = $snap.User
    (Get-Ui "TxtLoginUser").Text = $snap.User
}

function Update-StatusUi {
    Update-Dashboard
}

function Invoke-UiAction([string]$Label, [scriptblock]$Action) {
    Write-Boost ">>> $Label" "info"
    try { & $Action } catch { Write-Boost $_.Exception.Message "error" }
    Update-Dashboard
}

function Invoke-SelectedBoost {
    $picked = @()
    foreach ($o in $script:BoostOptions) {
        $cb = Get-Ui $o.Id
        if ($cb -and $cb.IsChecked) { $picked += $o }
    }
    if ($picked.Count -eq 0) {
        Write-Boost "Nenhuma caixa marcada." "warn"
        return
    }
    $ult = (Get-Ui "ChkUlt").IsChecked
    Write-Boost ("Aplicando {0} opcoes..." -f $picked.Count) "info"
    foreach ($o in $picked) {
        if ($o.Id -eq "ChkHigh" -and $ult) { continue }
        if ($o.Id -eq "ChkDebloatGame") {
            $q = [Windows.MessageBox]::Show("Rodar o preset gamer do Win11Debloat? Nao remove apps.", "Debloat", "YesNo", "Question")
            if ($q -ne "Yes") { continue }
        }
        Invoke-Safe $o.Label $o.Act | Out-Null
    }
    Save-LastBoost
    Write-Boost "Boost aplicado. Pode fechar e jogar. Reinicie se marcou HAGS/NDU/Win32Priority." "ok"
    Update-Dashboard
}

function Invoke-RecommendedBoost {
    Set-Preset "rec"
    Invoke-SelectedBoost
}

function Invoke-RestoreUi {
    $q = [Windows.MessageBox]::Show(
        "Restaurar plano Equilibrado, NDU, Win32Priority, IFEO, GPU e remover o helper?",
        "Restaurar", "YesNo", "Question")
    if ($q -ne "Yes") { return }
    Invoke-UiAction "Restaurar" { Invoke-RestoreDefaults }
}

(Get-Ui "TitleBar").Add_MouseLeftButtonDown({ try { $window.DragMove() } catch { } })
(Get-Ui "SideBrand").Add_MouseLeftButtonDown({ try { $window.DragMove() } catch { } })
(Get-Ui "BtnMin").Add_Click({ $window.WindowState = "Minimized" })
(Get-Ui "BtnClose").Add_Click({ $window.Close() })
(Get-Ui "BtnClearLog").Add_Click({ $logBox.Clear() })

foreach ($nav in $script:Navs.Values) {
    $nav.Add_Click({
        param($s, $e)
        Show-Page ([string]$s.Tag)
    })
}

(Get-Ui "BtnApply").Add_Click({ Invoke-UiAction "Aplicar selecionados" { Invoke-SelectedBoost } })
(Get-Ui "BtnReapply").Add_Click({ Invoke-UiAction "Reaplicar" { Invoke-SelectedBoost } })
(Get-Ui "BtnQuickBoost").Add_Click({ Invoke-UiAction "Iniciar boost" { Invoke-RecommendedBoost } })
(Get-Ui "BtnGoBoost").Add_Click({ Show-Page "boost" })
(Get-Ui "BtnProfileApply").Add_Click({ Show-Page "boost"; Invoke-UiAction "Perfil CS2" { Invoke-RecommendedBoost } })
(Get-Ui "BtnPresetRec").Add_Click({ Set-Preset "rec" })
(Get-Ui "BtnPresetAll").Add_Click({ Set-Preset "all" })
(Get-Ui "BtnPresetNone").Add_Click({ Set-Preset "none" })
(Get-Ui "BtnQuickRam").Add_Click({ Invoke-UiAction "RAM" { Clear-BackgroundWorkingSets; Clear-StandbyList | Out-Null } })
(Get-Ui "BtnQuickNet").Add_Click({ Invoke-UiAction "Rede" { Set-NetworkGamingTweaks } })
(Get-Ui "BtnQuickClean").Add_Click({ Invoke-UiAction "Limpeza" { Clear-BackgroundWorkingSets; Clear-StandbyList | Out-Null } })
(Get-Ui "BtnQuickRestore").Add_Click({ Invoke-RestoreUi })
(Get-Ui "BtnToolsRam").Add_Click({ Invoke-UiAction "RAM" { Clear-BackgroundWorkingSets; Clear-StandbyList | Out-Null } })
(Get-Ui "BtnToolsNet").Add_Click({ Invoke-UiAction "Rede" { Set-NetworkGamingTweaks } })
(Get-Ui "BtnToolsRestore").Add_Click({ Invoke-RestoreUi })
(Get-Ui "BtnDebloat").Add_Click({ Invoke-UiAction "Win11Debloat" { Start-Win11DebloatGui } })

function Invoke-LoginEnter {
    $err = Get-Ui "TxtLoginErr"
    $err.Text = ""
    $email = (Get-Ui "LoginEmailBox").Text
    $pass = (Get-Ui "LoginPassBox").Password
    if (-not $email -or -not $pass) {
        $err.Text = "Preencha email e senha."
        return
    }
    try {
        $info = Connect-BrasszLogin -Login $email -Password $pass
        (Get-Ui "LoginPassBox").Password = ""
        Write-Boost "Login ok: $($info.Email)" "ok"
        Update-Dashboard
        [Windows.MessageBox]::Show("Sessao pronta no Supabase.", "Brassz Boost", "OK", "Information") | Out-Null
    } catch {
        $err.Text = $_.Exception.Message
        Write-Boost $_.Exception.Message "error"
    }
}

function Invoke-Logout {
    $q = [Windows.MessageBox]::Show("Sair da conta salva nesta maquina?", "Login", "YesNo", "Question")
    if ($q -ne "Yes") { return }
    Clear-BrasszSession
    if (Test-IsLicenseIssuer) {
        Update-Dashboard
        Write-Boost "Conta Supabase desconectada. Emissor local segue ativo." "ok"
        return
    }
    $window.Close()
}

function Update-CfgUsers {
    $el = Get-Ui "TxtCfgUsers"
    if (-not $el) { return }
    try {
        $users = Get-BrasszAuthUsers
        if ($users.Count -eq 0) {
            $el.Text = "Nenhum usuario no Auth ainda."
            return
        }
        $lines = @()
        foreach ($u in $users) {
            $n = ""
            try { $n = [string]$u.user_metadata.name } catch { }
            $lines += ("- " + $u.email + $(if ($n) { "  ($n)" } else { "" }))
        }
        $el.Text = "Usuarios no Supabase:`n" + ($lines -join "`n")
    } catch {
        $el.Text = "Nao deu para listar usuarios: $($_.Exception.Message)"
    }
}

function Invoke-CreateSbUser {
    $email = (Get-Ui "SbEmailBox").Text
    $pass = (Get-Ui "SbPassBox").Password
    $nome = (Get-Ui "SbNameBox").Text
    if (-not $email -or -not $pass) {
        [Windows.MessageBox]::Show("Preencha email e senha.", "Supabase", "OK", "Warning") | Out-Null
        return
    }
    try {
        $u = New-BrasszAuthUser -Email $email -Password $pass -Name $nome
        (Get-Ui "SbPassBox").Password = ""
        Write-Boost "Usuario criado: $($u.email)" "ok"
        Update-CfgUsers
        [Windows.MessageBox]::Show("Usuario criado no Supabase. Pode enviar email e senha.", "Supabase", "OK", "Information") | Out-Null
    } catch {
        Write-Boost $_.Exception.Message "error"
        [Windows.MessageBox]::Show($_.Exception.Message, "Supabase", "OK", "Warning") | Out-Null
    }
}

(Get-Ui "BtnLoginEnter").Add_Click({ Invoke-LoginEnter })
(Get-Ui "BtnLogout").Add_Click({ Invoke-Logout })

foreach ($o in $script:BoostOptions) {
    $cb = Get-Ui $o.Id
    if ($cb) { $cb.Add_Click({ Update-SelCount }) }
}

function New-UiLicense([int]$Days) {
    try {
        $nome = (Get-Ui "KeyNameBox").Text
        $lic = New-BrasszLicense -Days $Days -Name $nome
        (Get-Ui "LastKeyBox").Text = $lic.Key
        try { Set-Clipboard -Value $lic.Key } catch { }
        Write-Boost "Key $($lic.Id) gerada ($($lic.Days)d). Copiada." "ok"
    } catch {
        Write-Boost $_.Exception.Message "error"
    }
}
if (Test-IsLicenseIssuer) {
    (Get-Ui "OwnerBox").Visibility = "Visible"
    (Get-Ui "OwnerKeyBox").Visibility = "Visible"
    (Get-Ui "BtnCreateUser").Add_Click({ Invoke-CreateSbUser })
    (Get-Ui "BtnKey1").Add_Click({ New-UiLicense 1 })
    (Get-Ui "BtnKey7").Add_Click({ New-UiLicense 7 })
    (Get-Ui "BtnKey30").Add_Click({ New-UiLicense 30 })
    (Get-Ui "BtnKey90").Add_Click({ New-UiLicense 90 })
    (Get-Ui "BtnCopyKey").Add_Click({
        $t = (Get-Ui "LastKeyBox").Text
        if ($t) { try { Set-Clipboard -Value $t } catch { } }
    })
    try { Update-CfgUsers } catch { }
}

$poll = New-Object Windows.Threading.DispatcherTimer
$poll.Interval = [TimeSpan]::FromSeconds(2)
$poll.Add_Tick({
    try { Update-Live; Update-Dashboard } catch { }
})
$poll.Start()
$window.Add_Closed({ $poll.Stop() })

Set-Preset "rec"
Show-Page "dash"
try { Update-Live } catch { }
Update-Dashboard
Write-Boost "Dashboard pronta. INICIAR BOOST aplica o preset CS2. Detalhes na aba Boost." "ok"

$window.ShowDialog() | Out-Null
