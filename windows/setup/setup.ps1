# setup.ps1: Flarmony's Windows setup window. Setup.exe (installer.nsi) starts it hidden, with the owner's choices;
# after a restart Windows starts it again (-Resume), and the Start menu's "Flarmony setup" does the same.
# The work is setup-work.ps1, in a background runspace; this window shows its steps, the login codes and its
# questions from $Sync, and nothing of the console (0.1: a terminal the owner had to read and answer).
# -Console: the same work in a console, no window (the Linux test harness; the fallback when WPF cannot start).
# Windows PowerShell 5.1: no ?? or ternaries. Saved as UTF-8 with a BOM (5.1 reads a file without one as ANSI).
param(
  [string]$Lang = 'tr',
  [string]$Owner = '',
  [string]$Tools = 'claude',
  [string]$GitHub = '0',
  [switch]$Resume,
  [switch]$Console
)
$ErrorActionPreference = 'Continue'
$Version = '0.4.2'

# A 32-bit PowerShell sees no wsl.exe (System32 is redirected): start the 64-bit one instead.
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
  $ps = Join-Path $env:WINDIR 'Sysnative\WindowsPowerShell\v1.0\powershell.exe'
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$($MyInvocation.MyCommand.Path)`"", '-Lang', $Lang, '-Owner', "`"$Owner`"", '-Tools', $Tools, '-GitHub', $GitHub)
  if ($Resume) { $a += '-Resume' }
  Start-Process -FilePath $ps -ArgumentList ($a -join ' ')
  exit 0
}

$utf8 = New-Object System.Text.UTF8Encoding $false
try { [Console]::OutputEncoding = $utf8 } catch { }
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path      # ...\Programs\Flarmony\setup
$Data = Join-Path $env:LOCALAPPDATA 'Flarmony'
New-Item -ItemType Directory -Force -Path $Data | Out-Null
$StateFile = Join-Path $Data 'setup-choices.json'
if ($Resume -and (Test-Path $StateFile)) {
  $s = Get-Content -Path $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
  $Lang = "$($s.Lang)"; $Owner = "$($s.Owner)"; $Tools = "$($s.Tools)"; $GitHub = "$($s.GitHub)"
} else {
  (@{ Lang = $Lang; Owner = $Owner; Tools = $Tools; GitHub = $GitHub } | ConvertTo-Json) | Set-Content -Path $StateFile -Encoding UTF8
}
if ($GitHub -ne '1') { $GitHub = '0' }   # a choice file from before 0.4.0 has none: GitHub is not asked
if ($Lang -ne 'en') { $Lang = 'tr' }
$Owner = (("$Owner" -split '\s+') | Where-Object { $_ -ne '' } | Select-Object -First 1)
if (-not $Owner) { $Owner = $env:USERNAME }
$Owner = ($Owner -replace '["/%\\]', '')
function T([string]$tr, [string]$en) { if ($Lang -eq 'en') { return $en } else { return $tr } }

$StepTitles = @(
  (T 'Windows ve WSL 2' 'Windows and WSL 2'),
  (T 'Ubuntu (Windows içindeki Linux)' 'Ubuntu (the Linux inside Windows)'),
  (T 'Ubuntu kullanıcısı ve paketler' 'Ubuntu user and packages'),
  (T 'Yapay zekâ araçları' 'AI tools'),
  (T 'Girişler' 'Logins'),
  (T 'Flarmony' 'Flarmony'),
  (T 'Flarmony uygulaması' 'The Flarmony app'),
  (T 'Kontrol' 'Check')
)
function New-Sync {
  $y = [hashtable]::Synchronized(@{})
  $y.Version = $Version; $y.Lang = $Lang; $y.Owner = $Owner; $y.Tools = $Tools; $y.GitHub = ($GitHub -eq '1')
  $y.Here = $Here; $y.Data = $Data; $y.Log = (Join-Path $Data 'setup-log.txt')
  $y.LogQ = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
  $y.Steps = @($StepTitles | ForEach-Object { [hashtable]::Synchronized(@{ Title = $_; State = 'pending'; Detail = ''; Start = 0; End = 0 }) })
  $y.What = ''; $y.WhatSince = 0; $y.LastLine = ''; $y.LastOut = 0; $y.Begin = [DateTime]::UtcNow.Ticks
  $y.Current = -1; $y.Console = [bool]$Console; $y.Cancel = $false; $y.Done = $false; $y.Finished = $false
  $y.Failed = $null; $y.Paused = $null; $y.Ask = $null; $y.Answer = $null; $y.Login = $null; $y.Summary = @(); $y.User = ''
  $y.Proc = $null
  return $y
}
$WorkFile = Join-Path $Here 'setup-work.ps1'

function Run-Console {
  $Sync = New-Sync
  $Sync.Console = $true
  Write-Host (T 'Flarmony kurulumu' 'Flarmony setup') -ForegroundColor Cyan
  & ([scriptblock]::Create([IO.File]::ReadAllText($WorkFile))) $Sync
  Write-Host ''
  if ($Sync.Failed) { Write-Host ((T 'Kayıt dosyası: ' 'Log file: ') + $Sync.Log) }
  if (-not $Sync.Paused) { [void](Read-Host (T 'Pencereyi kapatmak için Enter' 'Press Enter to close this window')) }
}
if ($Console) { Run-Console; exit 0 }

# ---- the window
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Flarmony" Width="780" Height="660" MinWidth="680" MinHeight="580"
        WindowStartupLocation="CenterScreen" Background="#F6F7F9"
        FontFamily="Segoe UI" FontSize="13" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Background" Value="#FFFFFF"/>
      <Setter Property="Foreground" Value="#111827"/>
      <Setter Property="BorderBrush" Value="#D1D5DB"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="14,7"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="#2563EB"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="BorderBrush" Value="#2563EB"/>
    </Style>
  </Window.Resources>
  <Grid Margin="28,22,28,18">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>
    <StackPanel Grid.Row="0">
      <TextBlock x:Name="Head" FontSize="22" FontWeight="SemiBold" Foreground="#111827"/>
      <TextBlock x:Name="Sub" Margin="0,4,0,0" Foreground="#6B7280" TextWrapping="Wrap"/>
    </StackPanel>
    <StackPanel Grid.Row="1" Margin="0,16,0,0">
      <ProgressBar x:Name="Bar" Height="6" Minimum="0" Maximum="8" Foreground="#2563EB" Background="#E5E7EB" BorderThickness="0"/>
      <TextBlock x:Name="Now" Margin="0,10,0,0" Foreground="#111827" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
      <TextBlock x:Name="NowWhat" Margin="0,3,0,0" Foreground="#374151" TextWrapping="Wrap"/>
      <TextBlock x:Name="NowLast" Margin="0,3,0,0" Foreground="#6B7280" FontFamily="Consolas" FontSize="11.5" TextTrimming="CharacterEllipsis"/>
    </StackPanel>
    <Grid Grid.Row="2" Margin="0,14,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="270"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <Border Background="#FFFFFF" CornerRadius="10" BorderBrush="#E5E7EB" BorderThickness="1" Padding="14,10">
        <StackPanel x:Name="StepList"/>
      </Border>
      <Border Grid.Column="1" Margin="14,0,0,0" Background="#FFFFFF" CornerRadius="10" BorderBrush="#E5E7EB" BorderThickness="1" Padding="20,16">
        <ScrollViewer VerticalScrollBarVisibility="Auto">
          <StackPanel>
            <TextBlock x:Name="CardTitle" FontSize="17" FontWeight="SemiBold" Foreground="#111827" TextWrapping="Wrap"/>
            <TextBlock x:Name="CardText" Margin="0,8,0,0" Foreground="#374151" TextWrapping="Wrap" LineHeight="19"/>
            <TextBox x:Name="CardCode" Margin="0,14,0,0" FontFamily="Consolas" FontSize="32" FontWeight="SemiBold" IsReadOnly="True"
                     BorderThickness="0" Background="Transparent" Foreground="#111827" Visibility="Collapsed"/>
            <WrapPanel x:Name="CardButtons" Margin="0,14,0,0"/>
            <TextBlock x:Name="CardNote" Margin="0,6,0,0" Foreground="#6B7280" TextWrapping="Wrap" FontSize="12"/>
            <TextBlock x:Name="CardList" Margin="0,10,0,0" Foreground="#92400E" TextWrapping="Wrap" FontSize="12" Visibility="Collapsed"/>
          </StackPanel>
        </ScrollViewer>
      </Border>
    </Grid>
    <Expander Grid.Row="3" x:Name="More" Margin="0,12,0,0">
      <TextBox x:Name="LogBox" Height="170" Margin="0,8,0,0" FontFamily="Consolas" FontSize="11" IsReadOnly="True"
               VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" TextWrapping="NoWrap"
               Background="#0F172A" Foreground="#E5E7EB" BorderThickness="0" Padding="8"/>
    </Expander>
    <DockPanel Grid.Row="4" Margin="0,12,0,0" LastChildFill="False">
      <Button x:Name="LogBtn" DockPanel.Dock="Left" Margin="0"/>
      <Button x:Name="CloseBtn" DockPanel.Dock="Right" Margin="0"/>
    </DockPanel>
  </Grid>
</Window>
'@

function Show-ConsoleWindow {
  try {
    Add-Type -Namespace FlarmonySetup -Name Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr h, int n);'
    [void][FlarmonySetup.Win]::ShowWindow([FlarmonySetup.Win]::GetConsoleWindow(), 5)
  } catch { }
}

try {
  Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
  $win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$xaml)))
} catch {
  Show-ConsoleWindow
  Write-Host ('WPF: ' + $_.Exception.Message)
  Run-Console
  exit 0
}
$ui = @{}
foreach ($n in @('Head', 'Sub', 'Bar', 'Now', 'NowWhat', 'NowLast', 'StepList', 'CardTitle', 'CardText', 'CardCode', 'CardButtons', 'CardNote', 'CardList', 'More', 'LogBox', 'LogBtn', 'CloseBtn')) { $ui[$n] = $win.FindName($n) }
$win.Title = T 'Flarmony kurulumu' 'Flarmony setup'
$ui.Head.Text = T 'Flarmony kurulumu' 'Flarmony setup'
$ui.Sub.Text = T 'WSL 2, Ubuntu, seçtiğin yapay zekâ araçları, Flarmony ve uygulaması bu bilgisayara kuruluyor. Senden bir şey gerektiğinde sağdaki kartta sorulur.' `
                 'WSL 2, Ubuntu, the AI tools you chose, Flarmony and its app are being set up. Anything it needs from you is asked in the card on the right.'
$ui.More.Header = T 'Ayrıntılar' 'Details'
$ui.LogBtn.Content = T 'Kayıt dosyasını aç' 'Open the log file'
$ui.CloseBtn.Content = T 'Kapat' 'Close'

$brush = @{}
foreach ($k in @{ accent = '#2563EB'; ok = '#16A34A'; bad = '#DC2626'; muted = '#9CA3AF'; text = '#111827'; sub = '#6B7280'; warn = '#B45309' }.GetEnumerator()) {
  $brush[$k.Key] = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.ColorConverter]::ConvertFromString($k.Value))
}
$rows = @()
foreach ($t in $StepTitles) {
  $g = New-Object System.Windows.Controls.Grid
  $g.Margin = '0,5,0,5'
  $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = '26'
  $c1 = New-Object System.Windows.Controls.ColumnDefinition
  $g.ColumnDefinitions.Add($c0); $g.ColumnDefinitions.Add($c1)
  $icon = New-Object System.Windows.Controls.TextBlock
  $icon.FontSize = 15; $icon.Text = [string][char]0x25CB; $icon.Foreground = $brush.muted
  $sp = New-Object System.Windows.Controls.StackPanel
  [System.Windows.Controls.Grid]::SetColumn($sp, 1)
  $tt = New-Object System.Windows.Controls.TextBlock
  $tt.Text = $t; $tt.Foreground = $brush.sub; $tt.TextWrapping = 'Wrap'
  $dd = New-Object System.Windows.Controls.TextBlock
  $dd.FontSize = 11.5; $dd.Foreground = $brush.sub; $dd.TextTrimming = 'CharacterEllipsis'; $dd.Visibility = 'Collapsed'
  [void]$sp.Children.Add($tt); [void]$sp.Children.Add($dd)
  [void]$g.Children.Add($icon); [void]$g.Children.Add($sp)
  [void]$ui.StepList.Children.Add($g)
  $rows += , @{ Icon = $icon; Title = $tt; Detail = $dd }
}

$script:Sync = $null
$script:Job = $null
$script:CardKey = ''
function Start-Work {
  $script:Sync = New-Sync
  $rs = [runspacefactory]::CreateRunspace()
  $rs.ApartmentState = 'STA'
  $rs.Open()
  $ps = [powershell]::Create()
  $ps.Runspace = $rs
  [void]$ps.AddScript([IO.File]::ReadAllText($WorkFile)).AddArgument($script:Sync)
  $script:Job = @{ PS = $ps; Handle = $ps.BeginInvoke() }
  $script:CardKey = ''
}
function Add-Button([string]$label, [scriptblock]$onClick, [switch]$Primary) {
  $b = New-Object System.Windows.Controls.Button
  $b.Content = $label
  if ($Primary) { $b.Style = $win.FindResource('Primary') }
  $b.Add_Click($onClick)
  [void]$ui.CardButtons.Children.Add($b)
  return $b
}
function Open-Url([string]$u) { try { Start-Process $u } catch { } }
function Set-Card([string]$key, [string]$title, [string]$text, [string]$code, [string]$note) {
  if ($key -eq $script:CardKey) { return $false }
  $script:CardKey = $key
  $ui.CardTitle.Text = $title
  $ui.CardText.Text = $text
  if ($code) { $ui.CardCode.Text = $code; $ui.CardCode.Visibility = 'Visible' } else { $ui.CardCode.Visibility = 'Collapsed' }
  $ui.CardNote.Text = "$note"
  $ui.CardList.Visibility = 'Collapsed'
  $ui.CardButtons.Children.Clear()
  return $true
}
function Fmt-Span([double]$sec) {               # 45 sn / 2 dk 05 sn
  $n = [int][math]::Max(0, $sec)
  if ($n -lt 60) { return ('' + $n + ' ' + (T 'sn' 's')) }
  return ('{0} {1} {2:00} {3}' -f [math]::Floor($n / 60), (T 'dk' 'min'), ($n % 60), (T 'sn' 's'))
}
function Since([object]$ticks) { if (-not $ticks) { return -1 }; return (([DateTime]::UtcNow.Ticks - [long]$ticks) / 10000000) }
function Copy-Code([string]$c) { try { [System.Windows.Clipboard]::SetText($c); return $true } catch { return $false } }

function Update-Card {
  $S = $script:Sync
  if ($S.Ask) {
    $A = $S.Ask
    if (Set-Card ('ask|' + $A.Title) $A.Title $A.Text '' '') {
      $first = $true
      foreach ($ch in $A.Choices) {
        $id = $ch[0]
        $b = Add-Button $ch[1] { param($s, $e) $script:Sync.Answer = $s.Tag; $script:CardKey = '' } -Primary:$first
        $b.Tag = $id
        $first = $false
      }
    }
    return
  }
  if ($S.Login) {
    $L = $S.Login
    $kind = "$($L.Kind)"
    $code = "$($L.Code)"
    $key = 'login|' + $kind + '|' + $code + '|' + [bool]$L.Url
    if ($kind -eq 'github') {
      $title = T 'GitHub girişi' 'GitHub login'
      if ($code) { $text = T 'Kod panoya kopyalandı. Tarayıcıda açılan GitHub sayfasına yapıştır (Ctrl+V), Continue ve Authorize de. Bitince burası kendiliğinden ilerler.' 'The code is on the clipboard. Paste it into the GitHub page that opened (Ctrl+V), then Continue and Authorize. This goes on by itself afterwards.' }
      else { $text = T 'GitHub kodu hazırlanıyor…' 'Getting the GitHub code…' }
      $note = T 'Neden: Flarmony uygulamasını indirmek ve projelerin gece GitHub''a gönderilmesi için.' 'Why: to download the Flarmony app and for the nightly push of your projects.'
    } elseif ($kind -eq 'codex-device') {
      $title = T 'Codex girişi (kodla)' 'Codex login (with a code)'
      $text = T 'Kod panoya kopyalandı. Açılan OpenAI sayfasında ChatGPT hesabınla giriş yap ve kodu yapıştır.' 'The code is on the clipboard. Log in with your ChatGPT account in the OpenAI page that opened and paste it.'
      $note = ''
    } elseif ($kind -eq 'codex') {
      $title = T 'Codex girişi (ChatGPT hesabı)' 'Codex login (ChatGPT account)'
      $text = T 'Tarayıcıda OpenAI sayfası açıldı: ChatGPT hesabınla giriş yap ve izin ver. Bitince burası kendiliğinden ilerler.' 'An OpenAI page opened in your browser: log in with your ChatGPT account and allow it. This goes on by itself afterwards.'
      $note = T 'Sayfa açılmadıysa aşağıdaki düğmeye bas.' 'If no page opened, press the button below.'
    } else {
      $title = T 'Claude Code girişi' 'Claude Code login'
      $text = T 'Açılan küçük pencerede Claude hesabınla giriş yap. Kod isterse tarayıcıdaki kodu o pencereye yapıştır; bitince pencere kapanır ve burası ilerler.' 'Log in with your Claude account in the small window that opened. If it asks for a code, paste the one from the browser there; it closes when done and this goes on.'
      $note = ''
    }
    if ($code -and -not $L.Copied) { $L.Copied = Copy-Code $code }
    if (Set-Card $key $title $text $code $note) {
      if ($code) { [void](Add-Button (T 'Kodu kopyala' 'Copy the code') { [void](Copy-Code $ui.CardCode.Text) } -Primary) }
      if ($L.Url) {
        $u = "$($L.Url)"
        $b = Add-Button (T 'Sayfayı aç' 'Open the page') { param($s, $e) Open-Url $s.Tag }
        $b.Tag = $u
      }
    }
    return
  }
  if ($S.Done) {
    if ($S.Failed) {
      if (Set-Card ('failed|' + $S.Failed) (T 'Kurulum durdu' 'The setup stopped') ("$($S.Failed)") '' (T 'Kayıt dosyasını Claude''a gönder; düzeltip yeni sürüm verir. "Yeniden dene" kaldığı yerden sürer.' 'Send the log file to Claude. "Try again" goes on from where it stopped.')) {
        [void](Add-Button (T 'Yeniden dene' 'Try again') { Start-Work } -Primary)
        [void](Add-Button (T 'Kayıt dosyasını aç' 'Open the log file') { Start-Process notepad.exe $script:Sync.Log })
      }
    } elseif ($S.Paused -eq 'later') {
      [void](Set-Card 'paused' (T 'Yeniden başlatma bekleniyor' 'Waiting for a restart') (T 'Bilgisayarı yeniden başlattığında kurulum kendiliğinden kaldığı yerden sürer.' 'When you restart the computer, the setup goes on by itself.') '' '')
    } elseif ($S.Paused -eq 'repair') {
      [void](Set-Card 'repair' (T 'Windows onarılıyor' 'Windows is being repaired') (T 'Windows kendini yeniden kurarken bilgisayar birkaç kez yeniden başlar; yaklaşık 1 saat. Bitince Flarmony kurulumu kendiliğinden açılır. Açılmazsa Başlat menüsünden "Flarmony kurulumu".' 'While Windows reinstalls itself the PC restarts a few times; about an hour. Then the Flarmony setup opens by itself. If it does not, use "Flarmony setup" in the Start menu.') '' (T 'Bu pencereyi kapatabilirsin.' 'You can close this window.'))
    } elseif ($S.Paused -eq 'reboot') {
      [void](Set-Card 'rebooting' (T 'Yeniden başlatılıyor…' 'Restarting…') (T 'Açıldığında kurulum kendiliğinden sürer.' 'The setup goes on by itself when Windows is back.') '' '')
    } elseif ($S.Finished) {
      $sum = @($S.Summary)
      $note = ''
      if ($S.User) { $note = (T 'Projelerin Ubuntu''daki klasörü: ' 'Your projects'' folder in Ubuntu: ') + "\\wsl.localhost\Ubuntu\home\$($S.User)" }
      if (Set-Card 'finished' ((T 'Kurulum bitti ' 'Setup finished ') + [char]0x2713) (T 'Flarmony açıldı; sağ alttaki simgeden ve Başlat menüsünden de açılır. Proje eklemek için Flarmony''de kenar çubuğundaki "Ekle".' 'Flarmony is open; the tray icon and the Start menu open it too. To add a project: "Add" in Flarmony''s sidebar.') '' $note) {
        [void](Add-Button (T 'Flarmony''yi aç' 'Open Flarmony') { try { Start-Process (Join-Path (Split-Path -Parent $Here) 'app\flarmony_desktop.exe') } catch { } } -Primary)
        if ($S.User) { [void](Add-Button (T 'Projeler klasörü' 'Projects folder') { Start-Process explorer.exe ("\\wsl.localhost\Ubuntu\home\" + $script:Sync.User) }) }
        if ($sum.Count -gt 0) {
          $ui.CardList.Text = (T 'Kontrolün notları (Claude''a gönder):' 'Notes from the check (send them to Claude):') + "`n" + (($sum | Select-Object -First 8) -join "`n")
          $ui.CardList.Visibility = 'Visible'
        }
      }
    }
    return
  }
  $w = "$($S.What)"
  $txt = T 'Bir şey yapman gerekmiyor. Senden bir şey gerektiğinde burada sorulur.' 'Nothing to do for now. Anything it needs from you is asked here.'
  if ($w) { $txt = (T 'Şu an: ' 'Now: ') + $w + "`n`n" + $txt }
  [void](Set-Card ('running|' + $w) (T 'Kurulum sürüyor' 'Setting up') $txt '' (T 'Pencereyi kapatma; küçültebilirsin. Her satır, zamanıyla, Ayrıntılar''da ve kayıt dosyasında.' 'Keep this window open; you can minimize it. Every line, timed, is in Details and in the log file.'))
}

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
  $S = $script:Sync
  if (-not $S) { return }
  $q = $null; $sb = New-Object System.Text.StringBuilder
  while ($S.LogQ.TryDequeue([ref]$q)) { [void]$sb.AppendLine($q) }
  if ($sb.Length -gt 0) {
    $ui.LogBox.AppendText($sb.ToString())
    if ($ui.LogBox.Text.Length -gt 200000) { $ui.LogBox.Text = $ui.LogBox.Text.Substring($ui.LogBox.Text.Length - 150000) }
    $ui.LogBox.ScrollToEnd()
  }
  $done = 0
  for ($k = 0; $k -lt $rows.Count; $k++) {
    $st = $S.Steps[$k]; $r = $rows[$k]
    switch ("$($st.State)") {
      'done'    { $r.Icon.Text = [string][char]0x2713; $r.Icon.Foreground = $brush.ok; $r.Title.Foreground = $brush.text; $done++ }
      'running' { $r.Icon.Text = [string][char]0x25CF; $r.Icon.Foreground = $brush.accent; $r.Title.Foreground = $brush.text; $r.Title.FontWeight = 'SemiBold' }
      'failed'  { $r.Icon.Text = [string][char]0x2715; $r.Icon.Foreground = $brush.bad; $r.Title.Foreground = $brush.bad }
      default   { $r.Icon.Text = [string][char]0x25CB; $r.Icon.Foreground = $brush.muted; $r.Title.Foreground = $brush.sub; $r.Title.FontWeight = 'Normal' }
    }
    if ("$($st.State)" -ne 'running') { $r.Title.FontWeight = 'Normal' }
    $dt = "$($st.Detail)"
    if ("$($st.State)" -eq 'running' -and $st.Start) { $dt = ($dt + ' · ' + (Fmt-Span (Since $st.Start))).TrimStart(' ', [char]0xB7) }
    elseif ($st.Start -and $st.End) { $dt = ($dt + ' · ' + (Fmt-Span (([long]$st.End - [long]$st.Start) / 10000000))).TrimStart(' ', [char]0xB7) }
    if ($dt.Trim()) { $r.Detail.Text = $dt.Trim(); $r.Detail.Visibility = 'Visible' } else { $r.Detail.Visibility = 'Collapsed' }
  }
  $ui.Bar.Value = $done
  $i = $S.Current
  $ui.NowLast.Foreground = $brush.sub
  if ($S.Done -and $S.Finished) {
    $ui.Now.Text = (T 'Bitti · toplam ' 'Done · total ') + (Fmt-Span (Since $S.Begin)); $ui.Bar.Value = $rows.Count
    $ui.NowWhat.Text = ''; $ui.NowLast.Text = ''
  } elseif ($S.Done -and $S.Failed) {
    $ui.Now.Text = (T 'Durdu: adım ' 'Stopped: step ') + ($i + 1) + '/' + $rows.Count + ' · ' + $S.Steps[$i].Title
    $ui.NowWhat.Text = "$($S.Failed)"; $ui.NowLast.Text = (T 'Son çıktı: ' 'Last output: ') + "$($S.LastLine)"
  } elseif ($S.Done) {
    $ui.NowWhat.Text = ''; $ui.NowLast.Text = ''
  } elseif ($i -ge 0) {
    $st = $S.Steps[$i]
    $ui.Now.Text = (T 'Adım ' 'Step ') + ($i + 1) + '/' + $rows.Count + ' · ' + $st.Title + ' · ' + (Fmt-Span (Since $st.Start))
    $w = "$($S.What)"
    if ($w) { $ui.NowWhat.Text = (T 'Şu an: ' 'Now: ') + $w + ' · ' + (Fmt-Span (Since $S.WhatSince)) }
    elseif ("$($st.Detail)") { $ui.NowWhat.Text = (T 'Şu an: ' 'Now: ') + $st.Detail } else { $ui.NowWhat.Text = '' }
    $q2 = Since $S.LastOut
    if ($S.Login -or $S.Ask) { $ui.NowLast.Text = T 'Senin cevabın bekleniyor (sağdaki kart).' 'Waiting for you (the card on the right).' }
    elseif ($q2 -lt 0) { $ui.NowLast.Text = '' }
    elseif ($q2 -lt 45) { $ui.NowLast.Text = (T 'Son çıktı (' 'Last output (') + (Fmt-Span $q2) + (T ' önce): ' ' ago): ') + "$($S.LastLine)" }
    else {
      $ui.NowLast.Text = (T 'Son çıktı ' 'Last output ') + (Fmt-Span $q2) + (T ' önce. Program çalışıyor ama bir şey yazmıyor; indirme ve kurulumda bu olabilir. Son satır: ' ' ago. The program runs but prints nothing; downloads and installs do that. Last line: ') + "$($S.LastLine)"
      if ($q2 -gt 600) { $ui.NowLast.Foreground = $brush.warn }
    }
  }
  if ($S.Done) { $ui.CloseBtn.Content = T 'Kapat' 'Close' }
  Update-Card
})

$ui.LogBtn.Add_Click({ if ($script:Sync) { Start-Process notepad.exe $script:Sync.Log } })
$ui.CloseBtn.Add_Click({ $win.Close() })
$win.Add_Closing({
  param($sender, $e)
  $sy = $script:Sync
  if ($sy -and -not $sy.Done) {
    $r = [System.Windows.MessageBox]::Show((T 'Kurulum sürüyor. Kapatırsan yarıda kalır; sonra Başlat menüsündeki "Flarmony kurulumu" kaldığı yerden sürdürür. Kapatılsın mı?' 'The setup is running. If you close it, it stops; "Flarmony setup" in the Start menu goes on later. Close it?'), 'Flarmony', 'YesNo', 'Warning')
    if ($r -ne 'Yes') { $e.Cancel = $true; return }
    $sy.Cancel = $true
    try { if ($sy.Proc) { $sy.Proc.Kill() } } catch { }
  }
  $timer.Stop()
})

Start-Work
$timer.Start()
[void]$win.ShowDialog()
exit 0
