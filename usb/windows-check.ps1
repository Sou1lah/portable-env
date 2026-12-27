# PORTABLE on Windows: a check that only looks. It changes nothing on this PC, installs nothing and
# uses no network. Start it with windows-check.cmd on the USB.
# It says what would work here and saves the result in reports\ on the USB, without your user name.
$ErrorActionPreference = 'SilentlyContinue'
$usb = Split-Path -Parent $MyInvocation.MyCommand.Path
$lines = New-Object System.Collections.Generic.List[string]
function Say($text) { $lines.Add($text); Write-Host $text }
function Row($name, $state, $value) { Say ('  {0,-22} {1,-12} {2}' -f $name, $state, $value) }

Say 'PORTABLE - WINDOWS CHECK'
Say ''
Say '1. This PC'
$os = Get-CimInstance Win32_OperatingSystem
if ($os) { Row 'Windows' 'READY' "$($os.Caption) $($os.Version)" } else { Row 'Windows' 'UNKNOWN' ([Environment]::OSVersion.VersionString) }
$arch = $env:PROCESSOR_ARCHITECTURE
if ($arch -eq 'AMD64') { Row 'Processor' 'READY' 'x86_64' } else { Row 'Processor' 'UNAVAILABLE' "$arch, the tools on this USB are for x86_64" }
if ($os) {
  $free = [math]::Round($os.FreePhysicalMemory / 1MB, 1); $total = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
  $state = 'READY'; if ($total -lt 7.5) { $state = 'DEGRADED' }
  Row 'Memory' $state "$free GB free of $total GB (WSL gets about half of the total)"
}
$sys = Get-PSDrive -Name C
if ($sys) { Row 'Disk C:' 'READY' ("{0:N1} GB free" -f ($sys.Free / 1GB)) }
Row 'PowerShell' 'READY' $PSVersionTable.PSVersion.ToString()

Say ''
Say '2. The USB'
$letter = (Split-Path -Qualifier $usb).TrimEnd(':')
$vol = Get-Volume -DriveLetter $letter
if ($vol) {
  $state = 'READY'; if ($vol.FileSystem -ne 'exFAT') { $state = 'DEGRADED' }
  Row 'File system' $state ("{0}, {1:N1} GB free of {2:N1} GB" -f $vol.FileSystem, ($vol.SizeRemaining / 1GB), ($vol.Size / 1GB))
  $part = Get-Partition -DriveLetter $letter
  if ($part) { $disk = Get-Disk -Number $part.DiskNumber; Row 'Partitions' 'READY' "$($disk.PartitionStyle), $(@(Get-Partition -DiskNumber $part.DiskNumber).Count) partition(s)" }
} else { Row 'File system' 'UNKNOWN' 'could not read the drive' }
$vault = Join-Path $usb 'auth/vault.age'
if (Test-Path -LiteralPath $vault) {
  $head = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($vault)[0..20])
  if ($head -eq 'age-encryption.org/v1') { Row 'Vault' 'READY' 'present and encrypted' } else { Row 'Vault' 'FAILED' 'present, but not an encrypted vault' }
} else { Row 'Vault' 'UNKNOWN' 'none yet' }

$list = Join-Path $usb 'manifest.sha256'
if (Test-Path -LiteralPath $list) {
  Write-Host '  Comparing the tools on the USB with their checksums, about a minute...'
  $map = @{ 'bin/' = 'bin/linux-x86_64/'; 'config/' = 'config/xdg/'; 'zsh/' = 'config/zsh/'; 'helpers/' = 'helpers/'; 'security/' = 'security/' }
  $bad = @(); $n = 0
  foreach ($l in [IO.File]::ReadLines($list)) {
    $hash = $l.Substring(0, 64); $name = $l.Substring(66)
    if ($name -like 'config/*') { continue }  # thousands of small files; start.sh checks those
    $key = $name.Substring(0, $name.IndexOf('/') + 1)
    $file = Join-Path $usb ($map[$key] + $name.Substring($key.Length)); $n++
    $real = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    if ($real -ne $hash) { $bad += $name }
  }
  if ($bad.Count -eq 0) { Row 'Integrity' 'READY' "$n files match" } else { Row 'Integrity' 'FAILED' ("$($bad.Count) of $n differ: " + (($bad | Select-Object -First 5) -join ', ')) }
} else { Row 'Integrity' 'UNKNOWN' 'no checksum list on the USB' }

Say ''
Say '3. WSL (Linux inside Windows)'
$wsl = Get-Command wsl.exe
$distros = @()
if ($wsl) {
  $env:WSL_UTF8 = '1'
  $distros = @(& wsl.exe --list --verbose 2>$null | Select-Object -Skip 1 | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
}
$wsl2 = @($distros | Where-Object { $_ -match '\s2$' -and $_ -notmatch 'docker-desktop' })
if ($wsl2.Count) { Row 'WSL 2' 'READY' ($wsl2 -join '; ') }
elseif ($distros.Count) { Row 'WSL 2' 'DEGRADED' ('only: ' + ($distros -join '; ')) }
elseif ($wsl) { Row 'WSL 2' 'UNAVAILABLE' 'no Linux system installed (an administrator can run: wsl --install)' }
else { Row 'WSL 2' 'UNAVAILABLE' 'not on this PC' }

Say ''
Say '4. Protection of Windows itself (read only)'
$mp = Get-MpComputerStatus
if ($mp) { $state = 'OFF'; if ($mp.RealTimeProtectionEnabled) { $state = 'ON' }; Row 'Defender' $state "signatures from $($mp.AntivirusSignatureLastUpdated)" } else { Row 'Defender' 'UNKNOWN' 'could not be read' }
foreach ($p in Get-NetFirewallProfile) { $state = 'OFF'; if ($p.Enabled -eq 'True') { $state = 'ON' }; Row "Firewall $($p.Name)" $state '' }
$uac = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System').EnableLUA
if ($null -ne $uac) { $state = 'OFF'; if ($uac -eq 1) { $state = 'ON' }; Row 'UAC questions' $state '' }
$bl = (New-Object -ComObject Shell.Application).NameSpace('C:').Self.ExtendedProperty('System.Volume.BitLockerProtection')
switch ($bl) { 1 { Row 'BitLocker C:' 'ON' '' } 3 { Row 'BitLocker C:' 'ON' 'still encrypting' } 2 { Row 'BitLocker C:' 'OFF' 'the disk is not encrypted' } default { Row 'BitLocker C:' 'UNKNOWN' '' } }

Say ''
Say '5. What PORTABLE can do here'
$linux = 'UNAVAILABLE'; $why = 'needs WSL 2'
if ($wsl2.Count -and $arch -eq 'AMD64') { $linux = 'UNTESTED'; $why = 'through WSL 2, see below' }
Row 'Unlock the vault' $linux $why
Row 'Shell, editor, tools' $linux $why
Row 'Secrets and AI agents' $linux "$why; sees the files of the Linux system, not of Windows"
Row 'Linux audit' $linux "$why; says nothing about Windows"
Row 'Windows security scan' 'UNAVAILABLE' 'only the few lines above exist so far'
if ($linux -eq 'UNTESTED') {
  $mount = '/mnt/' + $letter.ToLower()
  Say ''
  Say 'To try it, open the Linux system and type (drvfs shows the USB to Linux; needs sudo there):'
  Say "  sudo mkdir -p $mount; sudo mount -t drvfs ${letter}: $mount"
  Say "  bash $mount/start.sh --check"
}

$dir = Join-Path $usb 'reports'
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
$out = Join-Path $dir ('windows-check-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
[IO.File]::WriteAllLines($out, $lines)
Write-Host ''
if (Test-Path -LiteralPath $out) { Write-Host "Saved on the USB: $out" } else { Write-Host 'Could not save the result on the USB.' }
