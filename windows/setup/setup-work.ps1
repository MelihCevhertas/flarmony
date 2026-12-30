# setup-work.ps1: the work of Flarmony's Windows setup, without a window of its own. setup.ps1 runs it in a background
# runspace (its window shows the steps, the codes and the questions from $Sync) or, with -Console, in its own console.
# Each step checks first: a second run changes nothing that is already right. Windows PowerShell 5.1; UTF-8 with a BOM.
param($Sync)
$ErrorActionPreference = 'Continue'
$env:WSL_UTF8 = '1'

$Lang = $Sync.Lang; $Owner = $Sync.Owner; $Tools = $Sync.Tools; $UseGitHub = [bool]$Sync.GitHub
$Here = $Sync.Here; $Data = $Sync.Data; $LogFile = $Sync.Log
$Base = Split-Path -Parent $Here
$Distro = 'Ubuntu'
$RunOnce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
$AppDir = Join-Path $Base 'app'
$AppExe = Join-Path $AppDir 'flarmony_desktop.exe'
$PsExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'

function T([string]$tr, [string]$en) { if ($Lang -eq 'en') { return $en } else { return $tr } }
function Log([string]$m) {
  $t = (Get-Date -Format 'HH:mm:ss') + '  ' + $m                  # every line timed: a wait shows in the log
  $Sync.LogQ.Enqueue($t)
  try { Add-Content -Path $LogFile -Value $t -Encoding UTF8 -ErrorAction Stop } catch { }
  if ($Sync.Console) { Write-Host $m }
}
function Detail([string]$m, [switch]$NoEcho) {   # the step's one-line "what now"
  $i = $Sync.Current
  if ($i -ge 0) { $Sync.Steps[$i].Detail = $m }
  if ($Sync.Console -and -not $NoEcho) { Write-Host ('   ' + $m) -ForegroundColor DarkCyan }
}
function Doing([string]$what) {                   # what the setup does or waits for now (the window shows it, with the time)
  $Sync.What = $what
  $Sync.WhatSince = [DateTime]::UtcNow.Ticks
  Log ('-> ' + $what)
}
function Step([int]$i) {                          # step i (0-based) starts; the steps before it are done
  for ($k = 0; $k -lt $i; $k++) { if ($Sync.Steps[$k].State -eq 'running') { $Sync.Steps[$k].State = 'done' } }
  $Sync.Current = $i
  $Sync.Steps[$i].State = 'running'
  $Sync.Steps[$i].Detail = ''
  $Sync.Steps[$i].Start = [DateTime]::UtcNow.Ticks
  $Sync.What = ''; $Sync.LastLine = ''; $Sync.LastOut = 0
  Log ''
  Log ('== ' + ($i + 1) + '/' + $Sync.Steps.Count + ' ' + $Sync.Steps[$i].Title)
  if ($Sync.Console) { Write-Host ('== ' + $Sync.Steps[$i].Title) -ForegroundColor Cyan }
}
function Step-Done([string]$m) {
  $i = $Sync.Current
  $Sync.Steps[$i].State = 'done'; $Sync.Steps[$i].End = [DateTime]::UtcNow.Ticks
  if ($m) { $Sync.Steps[$i].Detail = $m }
  $Sync.What = ''
}
function Fail([string]$m) {
  $i = $Sync.Current
  if ($i -ge 0) { $Sync.Steps[$i].State = 'failed'; $Sync.Steps[$i].End = [DateTime]::UtcNow.Ticks }
  $Sync.Failed = $m
  Log ''
  Log ((T 'KURULUM DURDU: ' 'SETUP STOPPED: ') + $m)
  throw 'FLARMONY-STOP'
}
function Ask-Owner([string]$title, [string]$text, [object[]]$choices) {   # choices: @(@('id','label'), ...); the first is the main one
  Log ('? ' + $title + ' — ' + $text)
  if ($Sync.Console) {
    Write-Host ''
    Write-Host $title -ForegroundColor Yellow
    Write-Host $text
    for ($k = 0; $k -lt $choices.Count; $k++) { Write-Host ('  ' + ($k + 1) + ') ' + $choices[$k][1]) }
    $a = Read-Host (T 'Seçimin (numara)' 'Your choice (number)')
    $n = 0; [void][int]::TryParse("$a", [ref]$n)
    if ($n -lt 1 -or $n -gt $choices.Count) { $n = 1 }
    Log ('  -> ' + $choices[$n - 1][0])
    return $choices[$n - 1][0]
  }
  $Sync.Answer = $null
  $Sync.Ask = @{ Title = $title; Text = $text; Choices = $choices }
  while (-not $Sync.Answer -and -not $Sync.Cancel) { Start-Sleep -Milliseconds 200 }
  $Sync.Ask = $null
  if ($Sync.Cancel) { Fail (T 'kurulum kapatıldı' 'the setup was closed') }
  Log ('  -> ' + $Sync.Answer)
  return $Sync.Answer
}

function Quote-Arg([string]$a) {                  # one argument for a Windows command line (CommandLineToArgvW rules)
  if ($a -ne '' -and $a -notmatch '[\s"]') { return $a }
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.Append('"')
  $bs = 0
  foreach ($ch in $a.ToCharArray()) {
    if ($ch -eq [char]'\') { $bs++; continue }
    if ($ch -eq [char]'"') { [void]$sb.Append(('\' * ($bs * 2 + 1)) + '"'); $bs = 0; continue }
    if ($bs) { [void]$sb.Append('\' * $bs); $bs = 0 }
    [void]$sb.Append($ch)
  }
  [void]$sb.Append(('\' * ($bs * 2)) + '"')
  return $sb.ToString()
}
function Join-Args([string[]]$argv) { return (($argv | ForEach-Object { Quote-Arg $_ }) -join ' ') }

# A program with its output read here line by line (all three handles are pipes: wsl.exe then gives the Linux side
# no terminal, so nothing stops to ask on /dev/tty, and the output is not written past the window). -Quiet: not
# logged. -OnLine: called for each line. Returns @{ Code; Lines }.
function Run-Proc([string]$exe, [string[]]$argv, [scriptblock]$OnLine, [switch]$Quiet) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe
  $psi.Arguments = Join-Args $argv
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.RedirectStandardInput = $true
  $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding $false
  $psi.StandardErrorEncoding = New-Object System.Text.UTF8Encoding $false
  $psi.EnvironmentVariables['WSL_UTF8'] = '1'
  if (-not $Quiet) { Log ('$ ' + $exe + ' ' + $psi.Arguments) }
  try { $p = [System.Diagnostics.Process]::Start($psi) } catch { Log ('ERROR ' + $exe + ': ' + $_.Exception.Message); return @{ Code = -1; Lines = @() } }
  $Sync.Proc = $p
  if (-not $Quiet) { $Sync.LastOut = [DateTime]::UtcNow.Ticks }
  $p.StandardInput.Close()
  $errTask = $p.StandardError.ReadToEndAsync()
  $lines = New-Object System.Collections.Generic.List[string]
  while ($null -ne ($raw = $p.StandardOutput.ReadLine())) {
    $l = ($raw -replace "`0", '')
    $parts = @($l -split "`r" | Where-Object { $_.Trim() -ne '' })
    if ($parts.Count -eq 0) { continue }
    $l = $parts[$parts.Count - 1].TrimEnd()
    $lines.Add($l)
    $Sync.LastLine = $l; $Sync.LastOut = [DateTime]::UtcNow.Ticks
    if (-not $Quiet) {
      Log $l
      if ($l -match '^(\.\.\.|OK|WARN|ERROR)\s+(.*)$') { Detail $Matches[2] -NoEcho }
    }
    if ($OnLine) { & $OnLine $l }
    if ($Sync.Cancel) { try { $p.Kill() } catch { } }
  }
  $p.WaitForExit()
  foreach ($e in (($errTask.Result -replace "`0", '') -split "`r?`n")) {
    if ($e.Trim() -ne '') { $lines.Add($e.TrimEnd()); if (-not $Quiet) { Log $e.TrimEnd() } }
  }
  $Sync.Proc = $null
  if (-not $Quiet) { Log ('(exit ' + $p.ExitCode + ')') }
  return @{ Code = $p.ExitCode; Lines = $lines.ToArray() }
}
function Wsl([string[]]$argv, [scriptblock]$OnLine) { return (Run-Proc 'wsl.exe' $argv $OnLine) }
function Wsl-Quiet([string[]]$argv) { return (Run-Proc 'wsl.exe' $argv $null -Quiet) }
function Get-Distros {
  $r = Wsl-Quiet @('--list', '--quiet')
  if ($r.Code -ne 0) { return @() }
  return @($r.Lines | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
}
function Test-Distro { return ((Get-Distros) -contains $Distro) }
function Test-WslPackage { return ((Wsl-Quiet @('--version')).Code -eq 0) }
function Default-User { $r = Wsl-Quiet @('-d', $Distro, '-e', 'id', '-un'); if ($r.Code -ne 0) { return '' }; return ((@($r.Lines) -join '').Trim()) }
function Linux-Name([string]$n) {     # a Linux user name from the Windows one: lowercase ASCII, starts with a letter
  $n = $n.ToLowerInvariant()
  $map = @{ 'ı' = 'i'; 'ş' = 's'; 'ğ' = 'g'; 'ü' = 'u'; 'ö' = 'o'; 'ç' = 'c'; 'â' = 'a'; 'î' = 'i'; 'û' = 'u' }
  foreach ($k in $map.Keys) { $n = $n.Replace($k, $map[$k]) }
  $n = ($n -replace '[^a-z0-9_-]', '')
  if ($n -notmatch '^[a-z]') { $n = 'flarmony' + $n }
  if ($n.Length -gt 30) { $n = $n.Substring(0, 30) }
  return $n
}
function Tail-File([string]$f, [int]$seen) {      # new lines of a file another process writes; returns the count
  $all = @()
  try { $all = @(Get-Content -Path $f -Encoding UTF8 -ErrorAction Stop) } catch { return $seen }
  for ($k = $seen; $k -lt $all.Count; $k++) {
    $l = "$($all[$k])".TrimEnd()
    $Sync.LastLine = $l; $Sync.LastOut = [DateTime]::UtcNow.Ticks
    Log $l
    if ($l -match '^(\.\.\.|OK|ERROR)\s+(.*)$') { Detail $Matches[2] -NoEcho }
  }
  return $all.Count
}

# ---- the logins: the code and the link go to the window ($Sync.Login), which copies the code and opens the page
function Login-Line([string]$line) {
  $lg = $Sync.Login                                # not $L: PowerShell names ignore case ($L is $l)
  if (-not $lg) { return }
  if (-not $lg.Url -and $line -match '(https://\S+)') {
    $lg.Url = $Matches[1]
    if ($lg.OpenUrl -and $lg.Url -match '/device') {
      try { Start-Process $lg.Url } catch { }
      $lg.Opened = $true
    }
  }
  if (-not $lg.Code -and $line -notmatch 'https?://' -and $line -match '\b([A-Z0-9]{4}-[A-Z0-9]{4,6})\b') {
    $lg.Code = $Matches[1]
    if ($Sync.Console) { Write-Host ((T '   KOD: ' '   CODE: ') + $lg.Code) -ForegroundColor Yellow }
  }
}
function Login-One([string]$t, [string[]]$userArgs) {
  $mode = $t
  while ($true) {
    if ($t -eq 'claude') {
      $Sync.Login = @{ Kind = 'claude'; Url = $null; Code = $null }
      Detail (T 'Claude Code girişi: açılan pencerede' 'Claude Code login: in the window that opened')
      Doing (T 'açılan küçük penceredeki Claude girişin bekleniyor' 'waiting for your Claude login in the small window')
      Log ('$ wsl.exe ' + (Join-Args ($userArgs + @('login', 'claude'))) + '   (a console window of its own)')
      # not -Wait: Windows PowerShell's -Wait waits for every program the process started, the browser the login
      # opened too (0.1.0 stood still after "GitHub girişi tamam" until the browser closed)
      $p = Start-Process -FilePath 'wsl.exe' -ArgumentList (Join-Args ($userArgs + @('login', 'claude'))) -PassThru
      $p.WaitForExit()
      $code = $p.ExitCode
      Log ('(exit ' + $code + ')')
    } else {
      $Sync.Login = @{ Kind = $mode; Url = $null; Code = $null; OpenUrl = ($mode -ne 'codex') }
      if ($mode -eq 'github') { Detail (T 'GitHub girişi bekleniyor' 'waiting for the GitHub login') }
      else { Detail (T 'Codex girişi bekleniyor' 'waiting for the Codex login') }
      Doing ((T 'tarayıcıdaki girişin bekleniyor: ' 'waiting for your login in the browser: ') + @{ codex = 'Codex'; 'codex-device' = 'Codex'; github = 'GitHub' }[$mode])
      $code = (Wsl ($userArgs + @('login', $mode)) { param($l) Login-Line $l }).Code
    }
    $Sync.Login = $null
    if ($code -eq 0) { return }
    $choices = @(, @('retry', (T 'Tekrar dene' 'Try again')))   # the leading comma: one choice stays a pair
    if ($t -eq 'codex') { $choices += , @('device', (T 'Kodla giriş yap' 'Log in with a code')) }
    $choices += , @('stop', (T 'Kurulumu durdur' 'Stop the setup'))
    $name = @{ claude = 'Claude Code'; codex = 'Codex'; github = 'GitHub' }[$t]
    $a = Ask-Owner ((T 'Giriş olmadı: ' 'Not logged in: ') + $name) (T 'Tarayıcıdaki giriş tamamlanmadı ya da bağlantı koptu.' 'The login in the browser did not finish, or the connection dropped.') $choices
    if ($a -eq 'stop') { Fail ((T 'giriş yapılmadı: ' 'not logged in: ') + $name) }
    if ($a -eq 'device') { $mode = 'codex-device' }
  }
}

function Admin-Run([string]$mode) {            # setup-admin.ps1 elevated (one UAC prompt), its lines shown as they come
  $out = Join-Path $Data 'setup-admin.txt'
  Remove-Item -Path $out -ErrorAction SilentlyContinue
  Detail (T 'Windows yönetici onayı istiyor: Evet de' 'Windows asks for administrator approval: choose Yes')
  $adminArgs = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'setup-admin.ps1') + '" -Out "' + $out + '" -Lang ' + $Lang + ' -Mode ' + $mode
  try {
    $p = Start-Process -FilePath $PsExe -ArgumentList $adminArgs -Verb RunAs -WindowStyle Hidden -PassThru -ErrorAction Stop
  } catch {
    Fail (T 'yönetici onayı verilmedi; WSL kurulamadı' 'administrator approval was not given; WSL could not be installed')
  }
  if ($mode -eq 'repair') { Doing (T 'yönetici adımı: Windows onarımı (DISM, sfc; 15-30 dk), sonra Windows özellikleri ve WSL paketi' 'administrator step: Windows repair (DISM, sfc; 15-30 min), then the Windows features and the WSL package') }
  else { Doing (T 'yönetici adımı: Windows özellikleri ve WSL paketi (5-15 dk sürebilir)' 'administrator step: Windows features and the WSL package (can take 5-15 min)') }
  $seen = 0
  while (-not $p.HasExited) { Start-Sleep -Milliseconds 700; $seen = Tail-File $out $seen }
  $seen = Tail-File $out $seen
  $res = @(); try { $res = @(Get-Content -Path $out -Encoding UTF8 -ErrorAction Stop) } catch { }
  if ($res.Count -eq 0) { Fail (T 'yönetici adımı sonuç yazmadı' 'the administrator step wrote no result') }
  return $res
}

function Start-WindowsRepair {                  # Windows' own in-place reinstall (files, apps, settings stay); the setup resumes after
  Set-Content -Path (Join-Path $Data 'windows-repair-started') -Value (Get-Date -Format 's') -Encoding UTF8
  Set-ItemProperty -Path $RunOnce -Name 'FlarmonySetup' -Value ('"' + $PsExe + '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'setup.ps1') + '" -Resume')
  if ([Environment]::OSVersion.Version.Build -ge 22000) {
    # Windows 11: Settings > System > Recovery > "Fix problems using Windows Update" > Reinstall now (no API starts it)
    Log (T 'Windows 11: Kurtarma sayfası açılıyor' 'Windows 11: opening the Recovery page')
    try { Start-Process 'ms-settings:recovery' } catch { Log ('WARN ' + $_.Exception.Message) }
    $a = Ask-Owner (T 'Windows''u yeniden yükle (dosyaların kalır)' 'Reinstall Windows (your files stay)') `
      (T 'Açılan Kurtarma sayfasında "Windows Update kullanarak sorunları düzelt" altındaki "Şimdi yeniden yükle"ye bas, sonra Tamam. Windows aynı sürümünü yeniden kurar; dosyaların, uygulamaların ve ayarların kalır. Bilgisayar prize takılı ve internete bağlı kalsın; yaklaşık 1 saat sürer ve Windows birkaç kez yeniden başlar. Bitince Flarmony kurulumu kendiliğinden açılır.' `
         'On the Recovery page that opened, press "Reinstall now" under "Fix problems using Windows Update", then OK. Windows reinstalls the same version; your files, apps and settings stay. Keep the PC plugged in and online; it takes about an hour and Windows restarts a few times. Then the Flarmony setup opens by itself.') `
      @(@('started', (T 'Başlattım' 'Started it')), @('missing', (T 'Bu seçenek yok' 'That option is not there')))
    if ($a -eq 'missing') {
      try { Start-Process 'https://www.microsoft.com/software-download/windows11' } catch { }
      [void](Ask-Owner (T 'Microsoft''un Windows 11 sayfası açıldı' 'Microsoft''s Windows 11 page opened') `
        (T '"Windows 11 Yükleme Yardımcısı"nı indir ve çalıştır; dosyaların ve uygulamaların kalır. Bitince Flarmony kurulumu kendiliğinden açılır.' 'Download and run the "Windows 11 Installation Assistant"; your files and apps stay. Then the Flarmony setup opens by itself.') `
        @(, @('ok', (T 'Tamam' 'OK'))))
    }
    $Sync.Paused = 'repair'
    return
  }
  # Windows 10: Microsoft's Media Creation Tool, "Upgrade this PC now" (the tool asks for administrator approval itself)
  Doing (T 'Microsoft''un Windows 10 aracı indiriliyor (yaklaşık 20 MB)' 'downloading Microsoft''s Windows 10 tool (about 20 MB)')
  $mct = Join-Path $Data 'MediaCreationTool.exe'
  $ok = $false
  $ProgressPreference = 'SilentlyContinue'
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  foreach ($u in @('https://go.microsoft.com/fwlink/?LinkId=2265055', 'https://go.microsoft.com/fwlink/?LinkId=691209')) {
    try {
      Remove-Item -Path $mct -ErrorAction SilentlyContinue
      Invoke-WebRequest -Uri $u -OutFile $mct -UseBasicParsing -ErrorAction Stop
      $sig = Get-AuthenticodeSignature -FilePath $mct
      $who = "$($sig.SignerCertificate.Subject)"
      Log ("      $u -> $((Get-Item $mct).Length) B, signature $($sig.Status), $who")
      if ("$($sig.Status)" -eq 'Valid' -and $who -match 'O=Microsoft Corporation') { $ok = $true; break }
    } catch { Log ("WARN  $($u): $($_.Exception.Message)") }
  }
  if (-not $ok) {
    # not downloaded or not Microsoft's: never run it; the page instead
    Remove-Item -Path $mct -ErrorAction SilentlyContinue
    try { Start-Process 'https://www.microsoft.com/software-download/windows10' } catch { }
    [void](Ask-Owner (T 'Microsoft''un Windows 10 sayfası açıldı' 'Microsoft''s Windows 10 page opened') `
      (T 'Araç indirilemedi; sayfadan "Aracı şimdi indir"e bas, aracı çalıştır, "Bu bilgisayarı şimdi yükselt"i seç ve "Kişisel dosyaları ve uygulamaları sakla" seçili kalsın. Bitince Flarmony kurulumu kendiliğinden açılır.' `
         'The tool could not be downloaded; on the page press "Download tool now", run it, choose "Upgrade this PC now" and keep "Keep personal files and apps". Then the Flarmony setup opens by itself.') `
      @(, @('ok', (T 'Tamam' 'OK'))))
    $Sync.Paused = 'repair'
    return
  }
  try { Start-Process -FilePath $mct } catch { Fail ((T 'Microsoft''un aracı başlamadı: ' 'Microsoft''s tool did not start: ') + $_.Exception.Message) }
  [void](Ask-Owner (T 'Microsoft''un Windows 10 aracı açıldı' 'Microsoft''s Windows 10 tool opened') `
    (T 'Windows yönetici onayı isterse Evet de. Sonra aracın içinde: 1) "Kabul et"; 2) "Bu bilgisayarı şimdi yükselt" → İleri; 3) en sonda "Kişisel dosyaları ve uygulamaları sakla" seçili olsun → Yükle. Araç Windows''u indirir (yaklaşık 4 GB) ve aynı sürümü yeniden kurar; dosyaların ve uygulamaların kalır. Bilgisayar prize takılı kalsın; yaklaşık 1 saat sürer, Windows birkaç kez yeniden başlar. Bitince Flarmony kurulumu kendiliğinden açılır.' `
       'If Windows asks for administrator approval, choose Yes. Then in the tool: 1) "Accept"; 2) "Upgrade this PC now" > Next; 3) at the end keep "Keep personal files and apps" > Install. The tool downloads Windows (about 4 GB) and reinstalls the same version; your files and apps stay. Keep the PC plugged in; it takes about an hour and Windows restarts a few times. Then the Flarmony setup opens by itself.') `
    @(, @('ok', (T 'Anladım' 'Got it'))))
  $Sync.Paused = 'repair'
}

function Ask-Reboot([string]$why) {           # RunOnce brings the setup back after the restart
  Set-ItemProperty -Path $RunOnce -Name 'FlarmonySetup' -Value ('"' + $PsExe + '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'setup.ps1') + '" -Resume')
  $a = Ask-Owner (T 'Yeniden başlatma gerekiyor' 'A restart is needed') `
    ($why + (T ' Açıldığında kurulum kendiliğinden kaldığı yerden sürer.' ' When it is back, the setup goes on by itself.')) `
    @(@('now', (T 'Şimdi yeniden başlat' 'Restart now')), @('later', (T 'Sonra' 'Later')))
  if ($a -eq 'now') { $Sync.Paused = 'reboot'; Restart-Computer -Force; return }
  $Sync.Paused = 'later'
}

function Need-Reboot($r) {                     # wsl --install turned the features on but they work only after a restart
  if ($r.Code -ne 0) { return $false }
  if (($r.Lines -join "`n") -match 'önyükle|yeniden başlat|reboot|restart') { return $true }
  # other languages: Windows' own pending-restart mark (readable without administrator rights)
  return (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
}

function Install-AppBundle([string]$src) {     # Setup.exe's own copy of the app into ...\Flarmony\app, swapped whole
  $new = "$AppDir.new"; $old = "$AppDir.old"
  Remove-Item -Recurse -Force -Path $new, $old -ErrorAction SilentlyContinue
  try { Copy-Item -Recurse -Path $src -Destination $new -ErrorAction Stop }
  catch { Fail ((T 'uygulama kopyalanamadı: ' 'the app could not be copied: ') + $_.Exception.Message) }
  while (Test-Path $AppDir) {
    try { Rename-Item -Path $AppDir -NewName (Split-Path -Leaf $old) -ErrorAction Stop }
    catch {
      $a = Ask-Owner (T 'Flarmony uygulaması açık' 'The Flarmony app is open') `
        (T 'Yeni sürümü koyabilmek için uygulamayı kapat (saatin yanındaki simgesinden de Çık), sonra Tekrar dene.' 'Close the app so that the new version can go in (also Quit from its icon by the clock), then Try again.') `
        @(@('retry', (T 'Tekrar dene' 'Try again')), @('stop', (T 'Durdur' 'Stop')))
      if ($a -ne 'retry') { Remove-Item -Recurse -Force -Path $new -ErrorAction SilentlyContinue; Fail (T 'uygulama açık olduğu için yenilenemedi' 'the app is open, so it could not be renewed') }
    }
  }
  Rename-Item -Path $new -NewName (Split-Path -Leaf $AppDir)
  Remove-Item -Recurse -Force -Path $old -ErrorAction SilentlyContinue
  $v = ''; try { $v = (Get-Content -Path (Join-Path $AppDir 'flarmony-version.txt') -ErrorAction Stop | Select-Object -First 1) } catch { }
  Log ('OK    ' + (T 'uygulama: ' 'the app: ') + $v + (T ' (kurulumun içinden)' ' (from the setup itself)'))
}

function Ensure-Wsl {                          # the Windows features and the WSL package; $false: paused for a restart
  $mode = 'install'
  while ($true) {
    $res = @(Admin-Run $mode)
    if ($res -contains 'REBOOT=1') {
      Ask-Reboot (T 'WSL için Windows''un yeniden başlaması gerekiyor.' 'Windows has to restart for WSL.')
      return $false
    }
    if (($res -notcontains 'FEATURES=fail') -and (Test-WslPackage)) { return $true }
    if ($res -notcontains 'FEATURES=fail') { Fail (T 'WSL kurulamadı (Ayrıntılar''a bak)' 'WSL could not be installed (see Details)') }
    if ($res -contains 'SERVICING=broken') {
      # Windows' component service (TrustedInstaller) does not run: DISM, sfc and the Windows Features window all need
      # it (17 Dec, the ASUS: error 193 everywhere, sfc "could not start the repair service"). Only Windows' own
      # in-place repair mends that; the setup cannot.
      $url = 'https://www.microsoft.com/software-download/windows10'
      if ([Environment]::OSVersion.Version.Build -ge 22000) { $url = 'https://www.microsoft.com/software-download/windows11' }
      $a = Ask-Owner (T 'Windows''un bileşen hizmeti çalışmıyor' 'Windows'' component service does not run') `
        (T 'WSL''in özelliklerini açan Windows hizmeti ("Windows Modülleri Yükleyicisi", TrustedInstaller) bu bilgisayarda başlamıyor; DISM, sfc ve Windows Özellikleri penceresi de onu kullanır. Kurulum bunu onaramaz. Çözüm Windows''u yerinde onarmak: Microsoft''un sayfasında "Aracı şimdi indir", sonra "Bu bilgisayarı şimdi yükselt" (dosyaların ve programların kalır; yaklaşık 1 saat). Bitince Flarmony kurulumunu yeniden çalıştır.' `
           'The Windows service that turns WSL''s features on ("Windows Modules Installer", TrustedInstaller) does not start on this computer; DISM, sfc and the Windows Features window need it too. The setup cannot mend it. The fix is Windows'' own in-place repair: on Microsoft''s page "Download tool now", then "Upgrade this PC now" (files and apps stay; about an hour). Then run the Flarmony setup again.') `
        @(@('page', (T 'Microsoft sayfasını aç' 'Open Microsoft''s page')), @('stop', (T 'Kapat' 'Close')))
      if ($a -eq 'page') { try { Start-Process $url } catch { } }
      Fail (T 'Windows''un bileşen hizmeti (TrustedInstaller) çalışmıyor; Windows yerinde onarılmalı' 'Windows'' component service (TrustedInstaller) does not run; Windows needs an in-place repair')
    }
    $stray = @($res | Where-Object { $_ -like 'STRAY=*' } | ForEach-Object { $_.Substring(6) })
    $ifeo = @($res | Where-Object { $_ -like 'IFEO=*' } | ForEach-Object { $_.Substring(5) })
    if (($stray.Count + $ifeo.Count) -gt 0 -and $mode -ne 'fix') {
      # 17 Dec, the ASUS: 193 on every feature with the service sound; these two are the common causes of a 193
      $what = @()
      if ($stray.Count) { $what += (T 'C:\ kökünde "Program Files" yolunu gölgeleyen dosya: ' 'a file in C:\ that shadows "Program Files": ') + ($stray -join ', ') + (T ' (adı değiştirilir, silinmez)' ' (renamed, not deleted)') }
      if ($ifeo.Count) { $what += (T 'Şu Windows programlarının açılmasını başka bir şeye yönlendiren ayar (Image File Execution Options; çoğu zaman Windows Update engelleyici araçlardan kalır): ' 'a setting that redirects these Windows programs (Image File Execution Options; usually left by Windows Update blockers): ') + ($ifeo -join ', ') + (T ' (önce yedeği alınır; yedeğe çift tıklayınca geri gelir)' ' (backed up first; double-click the backup to restore)') }
      $a = Ask-Owner (T '193''ün olası sebebi bulundu' 'A likely cause of the 193 was found') `
        ((T 'Windows özellikleri açarken bunlara takılıyor olabilir:' 'Windows may trip over these while turning the features on:') + "`n`n- " + ($what -join "`n- ") + "`n`n" + (T 'Düzeltip yeniden deneyeyim mi?' 'Fix them and try again?')) `
        @(@('fix', (T 'Düzelt ve yeniden dene' 'Fix and try again')), @('other', (T 'Başka yol göster' 'Show me other ways')), @('stop', (T 'Durdur' 'Stop')))
      if ($a -eq 'stop') { Fail (T 'Windows özellikleri açılamadı' 'the Windows features could not be turned on') }
      if ($a -eq 'fix') { $mode = 'fix'; continue }
    }
    if (($res -contains 'STORE=broken') -or ($res -contains 'RESTORE=nosource')) {
      # Windows' component store cannot commit, or Windows' repair found no files (17 Dec, the ASUS): DISM, sfc and
      # the Windows Features window cannot help; a restart clears a half-done update, else an in-place repair
      $tried = Join-Path $Data 'store-restart-tried'
      $choices = @()
      if (-not (Test-Path $tried)) { $choices += , @('restart', (T 'Yeniden başlat ve yeniden dene' 'Restart and try again')) }
      $choices += , @('repair', (T 'Windows''u onar: yerinde yeniden kur (dosyalar kalır, ~1 saat)' 'Repair Windows: reinstall in place (files stay, ~1 hour)'))
      $choices += , @('stop', (T 'Kapat' 'Close'))
      $a = Ask-Owner (T 'Windows''un bileşen deposu değişiklik kaydedemiyor' 'Windows'' component store cannot save changes') `
        (T 'Windows özellikleri açarken kendi bileşen deposunda (WinSxS) düşüyor (CBS.log: CComponentStore, hata 193); DISM, sfc ve Windows Özellikleri penceresi bunu onaramaz. Önce bir kez yeniden başlat: yarım kalmış bir Windows güncellemesi engelliyorsa bu yeter. Olmazsa kurulum Windows''u Microsoft''un kendi yoluyla yerinde yeniden kurdurur: aynı sürüm, dosyaların, uygulamaların ve ayarların kalır; yaklaşık 1 saat. Bitince bu kurulum kendiliğinden sürer.' `
           'Windows fails inside its own component store (WinSxS) while turning the features on (CBS.log: CComponentStore, error 193); DISM, sfc and the Windows Features window cannot mend that. Restart once first: that is enough when a half-done Windows update is in the way. If not, the setup has Windows reinstall itself in place, Microsoft''s own way: same version, your files, apps and settings stay; about an hour. Then this setup goes on by itself.') `
        $choices
      if ($a -eq 'restart') {
        Set-Content -Path $tried -Value (Get-Date -Format 's') -Encoding UTF8
        Set-ItemProperty -Path $RunOnce -Name 'FlarmonySetup' -Value ('"' + $PsExe + '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'setup.ps1') + '" -Resume')
        $Sync.Paused = 'reboot'; Restart-Computer -Force; return $false
      }
      if ($a -eq 'repair') { Start-WindowsRepair; return $false }
      Fail (T 'Windows''un bileşen deposu bozuk; Windows yerinde onarılmalı' 'Windows'' component store is broken; Windows needs an in-place repair')
    }
    $a = Ask-Owner (T 'Windows, WSL için gereken özellikleri açamadı' 'Windows could not turn on the features WSL needs') `
      (T 'Windows''un özellik açma aracı (DISM) hata verdi; Windows''un kendi wsl --install komutu da aynı yerde düşüyor. Windows''un kendi onarımı (DISM ve sfc) bu hatayı çoğu zaman giderir. İstersen özellikleri Windows Özellikleri penceresinden elle de açabilirsin.' `
         'Windows'' feature tool (DISM) failed; Windows'' own wsl --install fails at the same place. Windows'' own repair (DISM and sfc) often fixes it. You can also turn the features on by hand in the Windows Features window.') `
      @(@('repair', (T 'Windows''u onar ve yeniden dene (15-30 dk)' 'Repair Windows and try again (15-30 min)')), @('manual', (T 'Özellikleri elle aç' 'Turn them on by hand')), @('stop', (T 'Durdur' 'Stop')))
    if ($a -eq 'stop') { Fail (T 'Windows özellikleri açılamadı' 'the Windows features could not be turned on') }
    if ($a -eq 'repair') { $mode = 'repair'; continue }
    try { Start-Process -FilePath (Join-Path $env:WINDIR 'System32\OptionalFeatures.exe') } catch { Log ('WARN ' + $_.Exception.Message) }
    Set-ItemProperty -Path $RunOnce -Name 'FlarmonySetup' -Value ('"' + $PsExe + '" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'setup.ps1') + '" -Resume')
    $b = Ask-Owner (T 'Windows Özellikleri penceresi açıldı' 'The Windows Features window opened') `
      (T 'Listede "Sanal Makine Platformu" ve "Linux için Windows Alt Sistemi"ni işaretle, Tamam''a bas. Windows yeniden başlatmak isterse başlat: kurulum açılışta kendiliğinden sürer.' `
         'Tick "Virtual Machine Platform" and "Windows Subsystem for Linux", then OK. If Windows asks to restart, do it: the setup goes on by itself afterwards.') `
      @(@('again', (T 'İşaretledim, yeniden dene' 'Done, try again')), @('later', (T 'Kapat; yeniden başlatınca sürsün' 'Close; go on after the restart')))
    if ($b -eq 'later') { $Sync.Paused = 'later'; return $false }
    $mode = 'install'
  }
}

function Main {
  Log ''
  Log ('==== Flarmony setup ' + $Sync.Version + ' ' + (Get-Date -Format 's') + "  lang=$Lang owner=$Owner tools=$Tools github=$([int]$UseGitHub)")
  $toolList = @(("$Tools" -split ',') | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -eq 'claude' -or $_ -eq 'codex' })
  $Sync.Current = 0
  if ($toolList.Count -eq 0) { Fail (T 'hiç yapay zekâ aracı seçilmedi (Claude Code ya da Codex)' 'no AI tool was chosen (Claude Code or Codex)') }
  $ToolsCsv = ($toolList -join ',')
  $AskLang = 'English'; if ($Lang -eq 'tr') { $AskLang = 'Turkish' }
  $Quota = 'off'; if ($toolList -contains 'claude') { $Quota = 'on' }

  # ---- 1. Windows and WSL
  Step 0
  $build = [Environment]::OSVersion.Version.Build
  if ($env:FL_SETUP_TEST_BUILD) { $build = [int]$env:FL_SETUP_TEST_BUILD }   # the Linux test harness (a fake wsl.exe)
  if ($build -lt 19041) { Fail ((T 'WSL 2 için Windows 10 2004 (derleme 19041) ya da daha yenisi gerekir; bu makinede ' 'WSL 2 needs Windows 10 2004 (build 19041) or newer; this machine has ') + $build) }
  if (Test-WslPackage) {
    Step-Done (T 'WSL kurulu' 'WSL is installed')
  } else {
    if (-not (Ensure-Wsl)) { return }
    Step-Done (T 'WSL kuruldu' 'WSL installed')
  }

  # ---- 2. Ubuntu
  Step 1
  if (Test-Distro) {
    Detail (T 'Ubuntu kurulu' 'Ubuntu is installed')
  } else {
    Detail (T 'Ubuntu indiriliyor ve kuruluyor (birkaç dakika)' 'downloading and installing Ubuntu (a few minutes)')
    Doing (T 'Ubuntu indiriliyor ve kuruluyor (yaklaşık 500 MB; 3-10 dk)' 'downloading and installing Ubuntu (about 500 MB; 3-10 min)')
    [void](Wsl @('--set-default-version', '2'))
    $r = Wsl @('--install', '-d', $Distro, '--no-launch')
    if (($r.Lines -join "`n") -match 'INSTALL_COMPONENT_FAILED') {
      # the WSL package is there but its Windows features are off (17 Dec, the ASUS): those first, then again
      Log (T 'WSL''in Windows özellikleri kapalı; önce onlar' 'WSL''s Windows features are off; those first')
      if (-not (Ensure-Wsl)) { return }
      Doing (T 'Ubuntu indiriliyor ve kuruluyor (yaklaşık 500 MB; 3-10 dk)' 'downloading and installing Ubuntu (about 500 MB; 3-10 min)')
      $r = Wsl @('--install', '-d', $Distro, '--no-launch')
    }
    # wsl --install may turn the features on itself; Ubuntu comes only after a restart (17 Dec 15:41, the ASUS after its repair)
    if ((-not (Test-Distro)) -and (Need-Reboot $r)) {
      Log (T 'WSL''in Windows özellikleri açıldı; Ubuntu Windows yeniden başladıktan sonra kurulacak' 'WSL''s Windows features are on; Ubuntu comes after Windows restarts')
      Ask-Reboot (T 'WSL''in Windows özellikleri açıldı; Ubuntu''nun kurulabilmesi için Windows''un yeniden başlaması gerekiyor.' 'WSL''s Windows features are on; Windows has to restart before Ubuntu can be installed.')
      return
    }
    if (-not (Test-Distro)) { [void](Wsl @('--install', '-d', $Distro, '--no-launch', '--web-download')) }
    if (-not (Test-Distro)) {
      $l = Get-Item -Path (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\ubuntu.exe') -ErrorAction SilentlyContinue
      if ($l) { [void](Run-Proc $l.FullName @('install', '--root')) }
    }
    if (-not (Test-Distro)) { Fail (T 'Ubuntu kurulamadı (Ayrıntılar''a bak)' 'Ubuntu could not be installed (see Details)') }
  }
  $vl = @((Wsl-Quiet @('--list', '--verbose')).Lines | Where-Object { $_ -match ('^\s*\*?\s*' + $Distro + '\s') })
  if ("$vl" -match '\s1\s*$') { Detail (T 'WSL 2''ye geçiriliyor' 'moving to WSL 2'); [void](Wsl @('--set-version', $Distro, '2')) }
  Doing (T 'Ubuntu başlatılıyor' 'starting Ubuntu')
  if ((Wsl @('-d', $Distro, '-u', 'root', '-e', 'true')).Code -ne 0) {
    Fail (T 'Ubuntu başlamadı. Çoğu zaman sebep BIOS''ta sanallaştırmanın (Intel VT-x) kapalı olmasıdır.' 'Ubuntu did not start. Most often virtualization (Intel VT-x) is off in the BIOS.')
  }
  # the scripts into the distribution, where their path has no spaces (--cd: no Windows path inside the command)
  Doing (T 'kurulum dosyaları Ubuntu''ya kopyalanıyor' 'copying the setup files into Ubuntu')
  $r = Wsl @('-d', $Distro, '-u', 'root', '--cd', $Here, '-e', 'bash', '-c',
    'set -e; mkdir -p /opt/flarmony-setup; for f in setup-root.sh setup-user.sh; do tr -d ''\r'' < $f > /opt/flarmony-setup/$f; done; chmod 755 /opt/flarmony-setup/*.sh')
  if ($r.Code -ne 0) { Fail (T 'kurulum dosyaları Ubuntu''ya kopyalanamadı' 'the setup files could not be copied into Ubuntu') }
  Step-Done (T 'Ubuntu hazır' 'Ubuntu is ready')

  # ---- 3. the Linux user and the packages
  Step 2
  $cur = Default-User
  if ($cur -and $cur -ne 'root') { $User = $cur; $kind = 'old' } else { $User = Linux-Name $env:USERNAME; $kind = 'new' }
  Detail ((T 'kullanıcı: ' 'user: ') + $User + (T '; paketler kuruluyor' '; installing the packages'))
  Doing (T 'Ubuntu kullanıcısı ve Linux paketleri (git, curl, bubblewrap, socat, gh; 1-5 dk)' 'the Ubuntu user and the Linux packages (git, curl, bubblewrap, socat, gh; 1-5 min)')
  $r = Wsl @('-d', $Distro, '-u', 'root', '-e', 'bash', '/opt/flarmony-setup/setup-root.sh', $User, $kind)
  if ($r.Code -ne 0) { Fail (T 'Ubuntu hazırlanamadı (Ayrıntılar''a bak)' 'Ubuntu could not be prepared (see Details)') }
  Doing (T 'Ubuntu yeni ayarlarla yeniden başlatılıyor' 'restarting Ubuntu with the new settings')
  [void](Wsl @('--terminate', $Distro))
  $cur = Default-User
  if ($cur -ne $User) {
    [void](Wsl @('--manage', $Distro, '--set-default-user', $User))   # /etc/wsl.conf [user] did not take: WSL 2.4+
    [void](Wsl @('--terminate', $Distro))
    $cur = Default-User
  }
  if ($cur -ne $User) { Fail ((T 'Ubuntu''nun varsayılan kullanıcısı olmadı: ' 'the default Ubuntu user did not change: ') + $cur) }
  $Sync.User = $User
  Step-Done ((T 'kullanıcı ' 'user ') + $User + (T ', paketler tamam' ', packages done'))
  $UserArgs = @('-d', $Distro, '-u', $User, '-e', 'env', "FL_LANG=$Lang", 'bash', '/opt/flarmony-setup/setup-user.sh')

  # ---- 4. the AI tools
  Step 3
  Doing ((T 'indiriliyor ve kuruluyor: ' 'downloading and installing: ') + ($ToolsCsv -replace 'claude', 'Claude Code' -replace 'codex', 'Codex' -replace ',', ', '))
  if ((Wsl ($UserArgs + @('tools', $ToolsCsv))).Code -ne 0) { Fail (T 'yapay zekâ aracı kurulamadı' 'an AI tool could not be installed') }
  Step-Done ($ToolsCsv -replace 'claude', 'Claude Code' -replace 'codex', 'Codex' -replace ',', ', ')

  # ---- 5. logins
  Step 4
  $logins = @($toolList)
  if ($UseGitHub) { $logins += 'github' }   # optional (the owner, 17 Dec: "maybe people will not git push")
  foreach ($t in $logins) { Login-One $t $UserArgs }
  Step-Done (T 'hepsi tamam' 'all done')

  # ---- 6. Flarmony
  Step 5
  Doing (T 'Flarmony GitHub''dan indiriliyor, ayarları yazılıyor, flarmony init (zamanlanmış görev, kontroller)' 'downloading Flarmony from GitHub, writing its settings, flarmony init (scheduled task, checks)')
  $r = Wsl ($UserArgs + @('core', $Owner, $AskLang, $Quota, $ToolsCsv))
  if ($r.Code -eq 3) {
    # GitHub's download stalls inside WSL (16 Dec, the first machine): a smaller MTU is the usual WSL 2 remedy
    Doing (T 'GitHub indirmesi takılıyor: WSL''in ağ paket boyutu (MTU) 1350 yapılıp yeniden deneniyor' 'the GitHub download stalls: setting WSL''s packet size (MTU) to 1350 and trying again')
    [void](Wsl @('-d', $Distro, '-u', 'root', '-e', 'bash', '/opt/flarmony-setup/setup-root.sh', '--mtu', '1350'))
    $r = Wsl ($UserArgs + @('core', $Owner, $AskLang, $Quota, $ToolsCsv))
  }
  # 0.2.2 went on when Flarmony was not there: the app then opened with "~/flarmony/bin/flarmony: No such file"
  if ($r.Code -ne 0) { Fail (T 'Flarmony kurulamadı (Ayrıntılar''daki son satırlar sebebini söyler)' 'Flarmony could not be installed (the last lines in Details say why)') }
  $tag = ''
  foreach ($l in $r.Lines) { if ($l -match '^OK\s+repo:.*\((v[0-9.]+)\)' -or $l -match '~/flarmony.*\((v[0-9.]+)\)') { $tag = $Matches[1] } }
  Step-Done ((T 'Flarmony ' 'Flarmony ') + $tag)

  # ---- 7. the app
  Step 6
  $bundle = Join-Path $Here 'app'
  if (Test-Path (Join-Path $bundle 'flarmony_desktop.exe')) {
    # the app that came inside Setup.exe: no GitHub login needed (0.4.0)
    Doing (T 'uygulama kuruluyor' 'installing the app')
    Install-AppBundle $bundle
  } elseif ($UseGitHub) {
    Doing (T 'uygulamanın son sürümü GitHub''dan indiriliyor (yaklaşık 12 MB)' 'downloading the latest app from GitHub (about 12 MB)')
    $r = Wsl ($UserArgs + @('app', $AppDir))
    if ($r.Code -ne 0) { Fail (T 'uygulama indirilemedi' 'the app could not be downloaded') }
  } else {
    Fail (T 'bu kurulum dosyasında uygulama yok; GitHub da bağlanmadı (uygulama oradan iner)' 'this setup file carries no app, and GitHub is not connected (the app would come from there)')
  }
  if (-not (Test-Path $AppExe)) { Fail (T 'uygulama kurulamadı' 'the app could not be installed') }
  $settings = Join-Path $env:APPDATA 'Flarmony\desktop.json'
  if (-not (Test-Path $settings)) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $settings) | Out-Null
    [IO.File]::WriteAllText($settings, '{"lang":"owner","distro":"Ubuntu","startAtLogin":false,"notify":true}', (New-Object System.Text.UTF8Encoding $false))
  }
  try {
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Programs')) 'Flarmony.lnk'))
    $lnk.TargetPath = $AppExe
    $lnk.WorkingDirectory = $AppDir
    $lnk.IconLocation = "$AppExe,0"
    $lnk.Save()
  } catch { Log ('WARN shortcut: ' + $_.Exception.Message) }
  $ver = ''; try { $ver = (Get-Content -Path (Join-Path $AppDir 'flarmony-version.txt') -ErrorAction Stop | Select-Object -First 1) } catch { }
  Step-Done ((T 'uygulama ' 'app ') + $ver + (T ', Başlat menüsünde' ', in the Start menu'))

  # ---- 8. the check
  Step 7
  Doing (T 'flarmony doctor her şeyi denetliyor' 'flarmony doctor checks everything')
  $r = Wsl ($UserArgs + @('doctor'))
  $Sync.Summary = @($r.Lines | Where-Object { $_ -match '^(ERROR|WARN)\s' })
  $errs = @($Sync.Summary | Where-Object { $_ -match '^ERROR' }).Count
  # "no problems" only when doctor ran to its last line and said so itself: one that did not start or stopped half way
  # prints no ERROR line either (0.4.3)
  $ran = @($r.Lines | Where-Object { $_ -match '^doctor: \d+ error' }).Count -gt 0
  if (-not $ran) {
    $last = @($r.Lines | Where-Object { "$_".Trim() -ne '' } | Select-Object -Last 1)
    $Sync.Summary = @((T 'WARN denetim tamamlanamadı (çıkış ' 'WARN the check did not finish (exit ') + $r.Code + '): ' + "$last")
    Step-Done (T 'denetim tamamlanamadı' 'the check did not finish')
  } elseif ($r.Code -eq 0 -and $errs -eq 0) { Step-Done (T 'sorun yok' 'no problems') }
  else { Step-Done ((T 'notlar: ' 'notes: ') + $errs + (T ' hata' ' error(s)')) }
  Remove-ItemProperty -Path $RunOnce -Name 'FlarmonySetup' -ErrorAction SilentlyContinue
  try { Start-Process -FilePath $AppExe -WorkingDirectory $AppDir -ErrorAction Stop } catch { Log ('WARN ' + $_.Exception.Message) }
  $Sync.Finished = $true
  Log ''
  Log (T 'Kurulum bitti.' 'Setup finished.')
}

try { Main }
catch {
  if ("$($_.Exception.Message)" -ne 'FLARMONY-STOP') {
    $Sync.Failed = (T 'beklenmeyen hata: ' 'unexpected error: ') + $_.Exception.Message
    Log ('ERROR ' + $_.Exception.Message + ' ' + $_.InvocationInfo.PositionMessage)
    if ($Sync.Current -ge 0) { $Sync.Steps[$Sync.Current].State = 'failed' }
  }
}
finally { $Sync.Done = $true }
