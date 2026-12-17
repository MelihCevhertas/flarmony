# setup-admin.ps1 -Out <file> [-Lang tr|en] [-Mode install|repair]: the one part of Flarmony's Windows setup that
# needs an administrator (setup-work.ps1 starts it elevated and hidden, one UAC prompt, and shows <file> line by line):
# the Windows features WSL 2 needs and the WSL package itself. -Mode repair first runs Windows' own repair (DISM
# RestoreHealth, sfc), then the same. Writes REBOOT=1|0 and, when the features could not be turned on, FEATURES=fail.
param([string]$Out, [string]$Lang = 'tr', [string]$Mode = 'install')
# -Mode fix: first undo what Find-193 found (a stray C:\Program file renamed; Image File Execution Options "Debugger"
# values removed after a reg export to %LOCALAPPDATA%\Flarmony), then the same as install.
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
$env:WSL_UTF8 = '1'
$reboot = $false
$featFail = $false
$Dism = Join-Path $env:WINDIR 'System32\dism.exe'
function T([string]$tr, [string]$en) { if ($Lang -eq 'en') { return $en } else { return $tr } }
function Say([string]$m) { Add-Content -Path $Out -Value $m -Encoding UTF8 }
function Run-Logged([string]$exe, [string[]]$a) {   # a program, its output into <file> line by line; returns its exit code
  Say ('$ ' + $exe + ' ' + ($a -join ' '))
  & $exe @a 2>&1 | ForEach-Object {
    foreach ($part in (("$_" -replace "`0", '') -split "`r")) { if ($part.Trim() -ne '') { Say ('      ' + $part.TrimEnd()) } }
  }
  $rc = $LASTEXITCODE
  Say "      (exit $rc)"
  return $rc
}
function Test-WslPackage { & wsl.exe --version *> $null; return ($LASTEXITCODE -eq 0) }
$IfeoKeys = @('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options',
              'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows NT\CurrentVersion\Image File Execution Options')
function Get-Stray {   # files that shadow "C:\Program Files\..." for a program started with an unquoted path (error 193)
  $d = $env:SystemDrive + '\'
  return @(@('Program', 'Program.exe', 'Program Files\Common', 'Program Files\Common.exe') | ForEach-Object { $d + $_ } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
}
function Get-Ifeo {    # Image File Execution Options with a Debugger: that program starts something else, or nothing
  $found = @()
  foreach ($k in $IfeoKeys) {
    Get-ChildItem -Path $k -ErrorAction SilentlyContinue | ForEach-Object {
      $dbg = (Get-ItemProperty -Path $_.PSPath -Name Debugger -ErrorAction SilentlyContinue).Debugger
      if ($dbg) { $found += , @($_.PSPath, $_.PSChildName, "$dbg") }
    }
  }
  return , $found   # the leading comma: one entry stays a list of one triple, not three strings
}
function Read-Tail([string]$f, [int]$bytes) {   # the end of a log Windows keeps open (CBS.log): read with sharing
  try {
    $fs = [IO.File]::Open($f, 'Open', 'Read', 'ReadWrite')
    try {
      if ($fs.Length -gt $bytes) { [void]$fs.Seek(-$bytes, 'End') }
      $sr = New-Object IO.StreamReader($fs)
      return @($sr.ReadToEnd() -split "`r?`n")
    } finally { $fs.Dispose() }
  } catch { return @("(" + $f + ": " + $_.Exception.Message + ")") }
}
function Find-193 {    # where Windows' error 193 comes from, into <file>; STRAY= and IFEO= lines for setup-work.ps1
  Say (T '... 193''ün kaynağı aranıyor' '... looking for where the 193 comes from')
  foreach ($f in (Get-Stray)) { Say ('ERROR ' + (T 'kök dizinde program yolunu gölgeleyen dosya: ' 'a file in the root shadows the program path: ') + $f); Say ('STRAY=' + $f) }
  foreach ($e in (Get-Ifeo)) { Say ('WARN  Image File Execution Options: ' + $e[1] + ' -> ' + $e[2]); Say ('IFEO=' + $e[1]) }
  foreach ($log in @((Join-Path $env:WINDIR 'Logs\CBS\CBS.log'), (Join-Path $env:WINDIR 'Logs\DISM\dism.log'))) {
    $hits = @(Read-Tail $log 3000000 | Where-Object { $_ -match '0x800700c1|Error\s*193|\b193\b|not a valid Win32|geçerli bir Win32' } | Select-Object -Last 15)
    Say ('      ' + (Split-Path -Leaf $log) + ': ' + $hits.Count + (T ' satır' ' lines'))
    foreach ($h in $hits) { Say ('      | ' + ($h.Trim() -replace '\s+', ' ')) }
    # 17 Dec, the ASUS: the component store's own commit fails (CSI InternalTransact, 193): no setup can mend that
    if (@($hits | Where-Object { $_ -match 'CComponentStore::InternalTransact|ICSITransaction_Commit' }).Count -gt 0) { Say 'STORE=broken' }
  }
}
function Fix-193 {
  foreach ($f in (Get-Stray)) {
    $to = $f + '.flarmony-' + (Get-Date -Format 'yyyyMMddHHmmss')
    try { Rename-Item -LiteralPath $f -NewName (Split-Path -Leaf $to) -ErrorAction Stop; Say ("OK    $f -> $to") } catch { Say "ERROR rename ${f}: $($_.Exception.Message)" }
  }
  $ifeo = Get-Ifeo   # not @(): that would wrap an empty list into a list of one
  if ($ifeo.Count -gt 0) {
    $bak = Join-Path (Join-Path $env:LOCALAPPDATA 'Flarmony') ('ifeo-backup-' + (Get-Date -Format 'yyyyMMddHHmmss') + '.reg')
    [void](Run-Logged 'reg.exe' @('export', 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options', $bak, '/y'))
    foreach ($e in $ifeo) {
      try { Remove-ItemProperty -Path $e[0] -Name Debugger -ErrorAction Stop; Say ('OK    Image File Execution Options: ' + $e[1] + (T ' Debugger kaldırıldı' ' Debugger removed')) }
      catch { Say ('ERROR ' + $e[1] + ': ' + $_.Exception.Message) }
    }
    Say ((T '      yedek (geri yüklemek için çift tıkla): ' '      backup (double-click to restore): ') + $bak)
  }
}

Set-Content -Path $Out -Value @() -Encoding UTF8
try {
  $os = Get-CimInstance Win32_OperatingSystem
  $cpu = @(Get-CimInstance Win32_Processor)[0]
  Say ("...   Windows: $($os.Caption) $($os.Version) $($os.OSArchitecture); CPU: $($cpu.Name.Trim())")
  Say ("      virtualization in firmware: $($cpu.VirtualizationFirmwareEnabled); hypervisor present: $((Get-CimInstance Win32_ComputerSystem).HypervisorPresent)")
} catch { Say "WARN  system info: $($_.Exception.Message)" }

# Windows' component service: DISM, sfc and the Windows Features window all start it. 17 Dec, the ASUS: error 193 on
# every feature and sfc "could not start the repair service": that service could not start. A disabled one is set
# back to Manual (Windows' default); one that still cannot start is reported (SERVICING=broken): only an in-place
# repair of Windows mends it.
$svcBroken = $false
try {
  $ti = Get-CimInstance Win32_Service -Filter "Name='TrustedInstaller'"
  Say ("...   TrustedInstaller: start=$($ti.StartMode) state=$($ti.State) path=$($ti.PathName)")
  $tiExe = Join-Path $env:WINDIR 'servicing\TrustedInstaller.exe'
  if (Test-Path $tiExe) {
    $fi = Get-Item $tiExe
    $sig = (Get-AuthenticodeSignature $tiExe).Status
    Say ("      $($tiExe): $($fi.Length) B, $($fi.VersionInfo.FileVersion), signature $sig")
  } else { Say ("ERROR $tiExe " + (T 'yok' 'is missing')); $svcBroken = $true }
  if ("$($ti.PathName)" -notmatch 'servicing\\TrustedInstaller\.exe') { Say ('WARN  ' + (T 'TrustedInstaller başka bir dosyayı gösteriyor' 'TrustedInstaller points at another file')) }
  if ("$($ti.StartMode)" -eq 'Disabled') {
    try { Set-Service -Name TrustedInstaller -StartupType Manual -ErrorAction Stop; Say ('OK    TrustedInstaller: ' + (T 'kapalıydı, Windows''un varsayılanına (Elle) alındı' 'was disabled, set back to Manual (Windows'' default)')) }
    catch { Say "ERROR TrustedInstaller start type: $($_.Exception.Message)" }
  }
  try { Start-Service -Name TrustedInstaller -ErrorAction Stop; Say ('OK    TrustedInstaller ' + (T 'çalışıyor' 'runs')) }
  catch { Say ('ERROR TrustedInstaller ' + (T 'başlamadı: ' 'did not start: ') + $_.Exception.Message); $svcBroken = $true }
  $wu = Get-CimInstance Win32_Service -Filter "Name='wuauserv'"
  Say ("      Windows Update (wuauserv): start=$($wu.StartMode) state=$($wu.State)")
} catch { Say "WARN  servicing check: $($_.Exception.Message)" }

if ($Mode -eq 'fix') { Fix-193 }

if ($Mode -eq 'repair') {
  Say (T '... Windows onarımı: DISM RestoreHealth (Windows Update''den; 10-20 dk)' '... Windows repair: DISM RestoreHealth (from Windows Update; 10-20 min)')
  $rh = Run-Logged $Dism @('/Online', '/Cleanup-Image', '/RestoreHealth')
  if ($rh -eq -2146498529) { Say 'RESTORE=nosource' }   # 0x800f081f: Windows Update gave no repair files
  Say (T '... Windows onarımı: sfc /scannow (5-15 dk)' '... Windows repair: sfc /scannow (5-15 min)')
  [void](Run-Logged (Join-Path $env:WINDIR 'System32\sfc.exe') @('/scannow'))
}

$names = @{ 'VirtualMachinePlatform' = (T 'Sanal Makine Platformu' 'Virtual Machine Platform'); 'Microsoft-Windows-Subsystem-Linux' = (T 'Linux için Windows Alt Sistemi' 'Windows Subsystem for Linux') }
foreach ($f in @('VirtualMachinePlatform', 'Microsoft-Windows-Subsystem-Linux')) {
  Say ((T '... Windows özelliği: ' '... Windows feature: ') + $names[$f])
  $done = $false
  try {
    $st = (Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction Stop).State
    if ("$st" -eq 'Enabled') {
      Say ("OK    $f " + (T 'zaten açık' 'is on already')); $done = $true
    } else {
      $r = Enable-WindowsOptionalFeature -Online -FeatureName $f -All -NoRestart -WarningAction SilentlyContinue -ErrorAction Stop
      if ($r.RestartNeeded) { $reboot = $true }
      Say ("OK    $f " + (T 'açıldı' 'turned on') + " (restart: $($r.RestartNeeded))"); $done = $true
    }
  } catch {
    Say "WARN  Enable-WindowsOptionalFeature ${f}: $($_.Exception.Message)"
  }
  if (-not $done) {
    # the same through dism.exe, a process of its own (16-17 Dec: the cmdlet failed with error 193 on one machine)
    $rc = Run-Logged $Dism @('/Online', '/Enable-Feature', "/FeatureName:$f", '/All', '/NoRestart')
    if ($rc -eq 0) { Say ("OK    $f " + (T 'açıldı (dism.exe)' 'turned on (dism.exe)')) }
    elseif ($rc -eq 3010) { $reboot = $true; Say ("OK    $f " + (T 'açıldı (dism.exe), yeniden başlatma gerekiyor' 'turned on (dism.exe), restart needed')) }
    else { $featFail = $true; Say ("ERROR $f " + (T 'açılamadı' 'could not be turned on')) }
  }
}

if ($featFail) { Find-193 }

Say (T '... WSL paketi' '... the WSL package')
if (Test-WslPackage) {
  Say ('OK    ' + (T 'WSL paketi kurulu' 'the WSL package is installed'))
} else {
  [void](Run-Logged 'wsl.exe' @('--install', '--no-distribution'))
  if (-not (Test-WslPackage)) { [void](Run-Logged 'wsl.exe' @('--update')) }
  if (-not (Test-WslPackage)) {
    # an older Windows 10 wsl.exe knows neither: the WSL package from its own GitHub releases
    Say (T '... WSL paketi GitHub''dan indiriliyor (Microsoft''un sürümü)' '... downloading the WSL package from GitHub (Microsoft''s release)')
    try {
      [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
      $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/microsoft/WSL/releases/latest' -UseBasicParsing -Headers @{ 'User-Agent' = 'flarmony-setup' }
      $asset = @($rel.assets | Where-Object { $_.name -match '\.x64\.msi$' })[0]
      if (-not $asset) { throw 'no x64 msi in the latest release' }
      $msi = Join-Path $env:TEMP $asset.name
      Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $msi -UseBasicParsing
      # 1618: another installation is running (Windows Update, or a feature still being turned on): wait, then again
      for ($try = 1; $try -le 8; $try++) {
        Say ("...   msiexec $($asset.name) ($try/8)")
        $p = Start-Process -FilePath 'msiexec.exe' -ArgumentList ('/i "' + $msi + '" /qn /norestart /l*v "' + $msi + '.log"') -Wait -PassThru
        Say "      (exit $($p.ExitCode))"
        if ($p.ExitCode -eq 3010) { $reboot = $true }
        if ($p.ExitCode -ne 1618) { break }
        Say (T '      başka bir kurulum sürüyor (Windows Update olabilir); 45 sn sonra yeniden' '      another installation is running (maybe Windows Update); again in 45 s')
        Start-Sleep -Seconds 45
      }
      if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { Say "      msiexec log: $msi.log" }
    } catch {
      Say "ERROR WSL package: $($_.Exception.Message)"
    }
  }
  if (Test-WslPackage) { Say ('OK    ' + (T 'WSL paketi kuruldu' 'the WSL package is installed')) }
  else { Say ('ERROR ' + (T 'WSL paketi kurulamadı' 'the WSL package could not be installed')) }
}

if ($featFail) { Say 'FEATURES=fail' }
if ($featFail -and $svcBroken) { Say 'SERVICING=broken' }
if ($reboot) { Say 'REBOOT=1' } else { Say 'REBOOT=0' }
