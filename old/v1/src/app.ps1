
#   WinBoot Studio - bootable USB for Windows Setup, WinPE and Windows To Go   (multilingual)
#   https://github.com/abdullah-erturk/
#   https://erturk-dev.netlify.app
#   Çalışmalarından faydalanılan kişiler / Based on the work of: @rpo, @freddie-o, @BAU & @abbodi1406, @mustafa-gotr (bensuslu11)
#   auto.cmd: AveYo / lzw29107 (MediaCreationTool.bat)
#   UEFI:NTFS boot image: (c) Pete Batard, GPLv2 or later - https://github.com/pbatard/uefi-ntfs
#                         (from https://github.com/pbatard/rufus/tree/master/res/uefi; only the FAT volume label is changed at write time)
#   NOTE: WinBoot-Studio.bat is a GENERATED file. Edit the parts in src\ and run src\build.ps1
#         (src\app.ps1, src\ui.cs, src\lang\*.ini, src\data\). It is UTF-8 (the launcher above reads it as UTF-8).

$AppName    = 'WinBoot Studio'
$AppVersion = '1.0'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch {}
try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch {}

#region ---------------------------------------------------------------- Language
# texts: src\lang\*.ini, inserted by build.ps1
$Lang = @{}
@@LANGUAGES@@
$RegPath    = 'HKCU:\Software\abdullah-erturk\WinBootStudio'
$RegPathOld = 'HKCU:\Software\abdullah-erturk\Win10SetupDisk'     # settings of the old "Win10+ Setup Disk" are still read
function Get-Setting([string]$Name, $Default) {
    foreach ($rp in $RegPath, $RegPathOld) {
        try { $v = (Get-ItemProperty -Path $rp -Name $Name -ErrorAction Stop).$Name; if ($null -ne $v) { return $v } } catch {}
    }
    return $Default
}
function Set-Setting([string]$Name, $Value) {
    try {
        if (!(Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
        Set-ItemProperty -Path $RegPath -Name $Name -Value $Value
    } catch {}
}

# default language: the Windows display language when a matching lang\<code>.ini was built in (e.g. pt-BR, then pt), else English
$defLang = 'en'
$uic = Get-UICulture
foreach ($c in $uic.Name.ToLowerInvariant(), $uic.TwoLetterISOLanguageName.ToLowerInvariant()) {
    if ($Lang.ContainsKey($c)) { $defLang = $c; break }
}
$savedLang = [string](Get-Setting 'Language' $defLang)
if (-not $Lang.ContainsKey($savedLang)) { $savedLang = $defLang }

$App = @{
    Lang       = $savedLang
    Busy       = $false
    ImagePath  = $null
    IsIso      = $false
    Scan       = $null
    Devices    = @()
    Worker     = $null
    OnDone     = $null
    JobStart   = Get-Date
    CloseAfter = $false
    DevPending = $null
    LogShown   = $false
    UX         = @{ Req = $true; MSA = $true; Local = $false; LocalName = $env:USERNAME; Regional = $false
                    Privacy = $false; BitLocker = $false; San = $false; Custom = $false; CustomPath = '' }
}

function T([string]$Key) {
    $s = $Lang[$App.Lang][$Key]
    if ($null -eq $s) { $s = $Lang.en[$Key] }
    if ($null -eq $s) { $s = $Key }
    if ($args.Count) { return ($s -f $args) }
    return $s
}
#endregion

#region ---------------------------------------------------------------- Admin check
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) {
    if ($env:WTG_ARGS -match 'UAC_ERROR') {
        [void][System.Windows.Forms.MessageBox]::Show((T 'uacFail'), $AppName, 'OK', 'Error')
        exit
    }
    try {
        if ($env:WTG_SCRIPT) {
            Start-Process -FilePath $env:WTG_SCRIPT -ArgumentList 'UAC_ERROR' -Verb RunAs
        } elseif ($PSCommandPath) {
            Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
        }
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show((T 'uacFail'), $AppName, 'OK', 'Error')
    }
    exit
}
#endregion

#region ---------------------------------------------------------------- User interface library (C#)
$UiSource = @'
@@UI_CS@@
'@

try {
    Add-Type -TypeDefinition $UiSource -ReferencedAssemblies System.Windows.Forms, System.Drawing -Language CSharp -ErrorAction Stop
} catch {
    [void][System.Windows.Forms.MessageBox]::Show(((T 'uiFail') + "`n`n" + $_.Exception.Message), $AppName, 'OK', 'Error')
    exit
}
[W10SD.Theme]::Init(800, 650)
#endregion

#region ---------------------------------------------------------------- Embedded data
# https://github.com/lzw29107/MediaCreationTool.bat/blob/main/bypass11/auto.cmd  (Base64)
$AutoCmdB64 = @"
@@AUTOCMD_BASE64@@
"@ -replace '\s', ''

# UEFI:NTFS boot partition image (FAT12, 1 MiB) - https://github.com/pbatard/uefi-ntfs (GPLv2+)
# unmodified copy of https://github.com/pbatard/rufus/raw/master/res/uefi/uefi-ntfs.img, GZip + Base64
$UefiNtfsSha256 = '@@UEFINTFS_SHA256@@'
$UefiNtfsB64 = @"
@@UEFINTFS_BASE64@@
"@
#endregion

#region ---------------------------------------------------------------- Background worker (runs in its own runspace)
$sync = [hashtable]::Synchronized(@{
    Log = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
})

$WorkerCommon = {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference    = 'SilentlyContinue'

    function T([string]$Key) {
        $s = $sync.Str[$Key]; if ($null -eq $s) { $s = $Key }
        if ($args.Count) { return ($s -f $args) }
        return $s
    }
    function Log([string]$Msg) { $sync.Log.Enqueue(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Msg)) }
    function Set-Step([string]$Text, [double]$Pct = -1) {
        $sync.Status = $Text; $sync.Detail = ''; $sync.Percent = $Pct; Log $Text
    }
    function Check-Cancel { if ($sync.Cancel) { throw 'WTG_CANCELLED' } }

    function Invoke-Native([string]$Exe, [string]$Arguments) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo $Exe, $Arguments
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $proc = [System.Diagnostics.Process]::Start($psi)
        $errTask = $proc.StandardError.ReadToEndAsync()
        $out = $proc.StandardOutput.ReadToEnd()
        $proc.WaitForExit()
        return @{ Code = $proc.ExitCode; Out = ($out + $errTask.Result) }
    }

    function Invoke-Diskpart([string[]]$Lines, [switch]$NoThrow) {
        $f = Join-Path $env:TEMP ('w10sd_dp_{0}.txt' -f [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllLines($f, $Lines)
        try { $r = Invoke-Native "$env:windir\System32\diskpart.exe" "/s `"$f`"" }
        finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
        if ($r.Code -ne 0) {
            Log $r.Out
            if (-not $NoThrow) { throw (T 'errDiskpart' $r.Code) }
        }
    }

    function Mount-Source([string]$Path, [bool]$Iso) {
        if (-not $Iso) { return @{ Root = $Path.TrimEnd('\'); Mounted = $false; Path = $Path } }
        $img = Get-DiskImage -ImagePath $Path
        $was = [bool]$img.Attached
        if (-not $was) { Mount-DiskImage -ImagePath $Path -StorageType ISO -Access ReadOnly | Out-Null }
        $letter = $null
        for ($i = 0; $i -lt 40 -and -not $letter; $i++) {
            try { $letter = (Get-DiskImage -ImagePath $Path | Get-Volume).DriveLetter } catch {}
            if (-not $letter) { Start-Sleep -Milliseconds 250 }
        }
        if (-not $letter) {
            if (-not $was) { Dismount-DiskImage -ImagePath $Path -ErrorAction SilentlyContinue | Out-Null }
            throw (T 'errMount')
        }
        return @{ Root = "$($letter):"; Mounted = (-not $was); Path = $Path }
    }

    function Dismount-Source($Src) {
        if ($Src -and $Src.Mounted) {
            try { Dismount-DiskImage -ImagePath $Src.Path -ErrorAction Stop | Out-Null } catch {}
        }
    }

    function Wait-Letter([int]$Disk, [int]$Part) {
        for ($i = 0; $i -lt 40; $i++) {
            $pp = Get-Partition -DiskNumber $Disk -PartitionNumber $Part
            if ([int]$pp.DriveLetter -ne 0) { return [string]$pp.DriveLetter }
            if ($i -eq 8) {
                try { Add-PartitionAccessPath -DiskNumber $Disk -PartitionNumber $Part -AssignDriveLetter -ErrorAction Stop } catch {}
            }
            Start-Sleep -Milliseconds 250
        }
        throw (T 'errNoLetter')
    }

    function Write-Text([string]$Path, [string]$Text) {
        $dir = [IO.Path]::GetDirectoryName($Path)
        if (!(Test-Path -LiteralPath $dir)) { [void][IO.Directory]::CreateDirectory($dir) }
        [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
    }
}

$WorkerScan = {
    $Prm = $sync.Params
    $src = $null
    try {
        Set-Step (T 'stScan')
        $src  = Mount-Source $Prm.ImagePath $Prm.IsIso
        $root = $src.Root

        $rel = $null
        foreach ($n in 'install.wim', 'install.esd', 'install.swm') {
            if (Test-Path -LiteralPath "$root\sources\$n") { $rel = "sources\$n"; break }
        }
        if ($rel -like '*.swm') { throw (T 'errSwm') }

        $files   = @(Get-ChildItem -LiteralPath "$root\" -Recurse -File -Force)
        $total   = [double]($files | Measure-Object -Property Length -Sum).Sum
        $maxFile = [double]($files | Measure-Object -Property Length -Maximum).Maximum
        $hasBootWim = Test-Path -LiteralPath "$root\sources\boot.wim"
        $hasBootmgr = Test-Path -LiteralPath "$root\bootmgr"
        $efiLoaders = @(Get-ChildItem -LiteralPath "$root\efi\boot" -Filter 'boot*.efi' -File -Force -ErrorAction SilentlyContinue)
        $bootable = $hasBootmgr -or $efiLoaders.Count -gt 0

        if ($rel -and $hasBootWim -and $bootable) { $kind = 'windows' }
        elseif ($rel) { $kind = 'wimonly' }
        elseif ($bootable) { $kind = 'winpe' }
        else { throw (T 'errNotBootable') }

        $bootMax = 0.0
        if ($kind -eq 'windows') { $bootMax = [double](Get-Item -LiteralPath "$root\sources\boot.wim").Length }

        $arch = 'amd64'; $build = 0; $version = ''; $eds = @()
        if ($rel) {
            $imgs = @(Get-WindowsImage -ImagePath "$root\$rel")
            $info = Get-WindowsImage -ImagePath "$root\$rel" -Index $imgs[0].ImageIndex
            $arch = switch ([int]$info.Architecture) { 0 { 'x86' } 9 { 'amd64' } 12 { 'arm64' } default { 'amd64' } }
            $version = [string]$info.Version
            try { $build = ([version]$info.Version).Build } catch {}
            $eds = @(foreach ($i in $imgs) {
                [pscustomobject]@{ Index = [int]$i.ImageIndex; Name = ([string]$i.ImageName).Trim(); Size = [double]$i.ImageSize }
            })
        } else {
            $names = @($efiLoaders | ForEach-Object { $_.Name.ToLower() })
            if ($names -contains 'bootx64.efi') { $arch = 'amd64' }
            elseif ($names -contains 'bootaa64.efi') { $arch = 'arm64' }
            elseif ($names -contains 'bootia32.efi') { $arch = 'x86' }
        }

        $label = ''
        if ($Prm.IsIso) { try { $label = (Get-Volume -DriveLetter $root[0]).FileSystemLabel } catch {} }
        else { $label = Split-Path $root -Leaf }

        $sync.Scan = [pscustomobject]@{
            Kind = $kind; InstallRel = $rel; Editions = $eds; Arch = $arch; Build = $build; Version = $version
            Label = $label; TotalSize = $total; MaxFile = $maxFile; BootMax = $bootMax; FileCount = $files.Count
        }
        $sync.Result = 'ok'
    } catch {
        $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
    } finally {
        Dismount-Source $src
        $sync.Done = $true
    }
}

$WorkerProcess = {
    $Prm = $sync.Params
    $src = $null
    $hwStopped = $false

    function Copy-WithProgress($Jobs) {
        $total = 0.0
        foreach ($j in $Jobs) { $total += $j.File.Length }
        if ($total -le 0) { $total = 1 }
        $done = 0.0; $last = -1000
        $buf = New-Object byte[] (4MB)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        foreach ($j in $Jobs) {
            Check-Cancel
            $dir = [IO.Path]::GetDirectoryName($j.Dest)
            if (!(Test-Path -LiteralPath $dir)) { [void][IO.Directory]::CreateDirectory($dir) }
            Log (T 'logCopy' $j.Dest)
            $in = [IO.File]::OpenRead($j.File.FullName)
            try {
                $out = [IO.File]::Create($j.Dest)
                try {
                    while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                        Check-Cancel
                        $out.Write($buf, 0, $n)
                        $done += $n
                        if ($sw.ElapsedMilliseconds - $last -ge 200) {
                            $last = $sw.ElapsedMilliseconds
                            $eta  = '--:--:--'
                            if ($done -gt 0 -and $sw.Elapsed.TotalSeconds -gt 1) {
                                $rem = ($total - $done) / ($done / $sw.Elapsed.TotalSeconds)
                                $eta = [TimeSpan]::FromSeconds([math]::Round($rem)).ToString('hh\:mm\:ss')
                            }
                            $sync.Percent = $done * 100 / $total
                            $sync.Detail  = T 'dtCopy' $j.File.Name $eta
                        }
                    }
                } finally { $out.Dispose() }
            } finally { $in.Dispose() }
        }
        $sync.Percent = 100
        $sync.Detail = ''
    }

    function Invoke-DismApply([string]$Wim, [int]$Index, [string]$Dir) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo "$env:windir\System32\Dism.exe", "/English /Apply-Image /ImageFile:`"$Wim`" /Index:$Index /ApplyDir:$Dir"
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $proc = [System.Diagnostics.Process]::Start($psi)
        $sync.Proc = $proc
        $errTask = $proc.StandardError.ReadToEndAsync()
        $line = New-Object System.Text.StringBuilder
        $all  = New-Object System.Text.StringBuilder
        $rd = $proc.StandardOutput
        while (($c = $rd.Read()) -ge 0) {
            $ch = [char]$c
            if ($ch -eq ']' -or $ch -eq "`r" -or $ch -eq "`n") {
                $l = $line.ToString(); [void]$line.Clear()
                if ($l -match '(\d{1,3}(?:\.\d)?)%') { $sync.Percent = [double]$Matches[1] }
                elseif ($l.Trim()) { [void]$all.AppendLine($l.Trim()) }
            } else { [void]$line.Append($ch) }
        }
        $proc.WaitForExit()
        $sync.Proc = $null
        if ($sync.Cancel) { throw 'WTG_CANCELLED' }
        if ($proc.ExitCode -ne 0) {
            Log ($all.ToString() + $errTask.Result)
            throw (T 'errDism' $proc.ExitCode)
        }
    }

    function Get-UefiNtfsImage {
        $raw = [Convert]::FromBase64String($Prm.UefiB64)
        $ms  = New-Object System.IO.MemoryStream(, $raw)
        $gz  = New-Object System.IO.Compression.GZipStream($ms, [System.IO.Compression.CompressionMode]::Decompress)
        $out = New-Object System.IO.MemoryStream
        $gz.CopyTo($out); $gz.Dispose()
        $img = $out.ToArray()
        $h = -join ([Security.Cryptography.SHA256]::Create().ComputeHash($img) | ForEach-Object { $_.ToString('x2') })
        if ($h -ne $Prm.UefiSha) { throw (T 'errUefiImg') }
        # rename the FAT volume label (RUFUS_BOOT -> WINBOOT_EFI): boot sector + root directory entry
        $lbl = [Text.Encoding]::ASCII.GetBytes('WINBOOT_EFI'.PadRight(11).Substring(0, 11))
        if ($img[38] -eq 0x29) { [Array]::Copy($lbl, 0, $img, 43, 11) }
        $bps  = [BitConverter]::ToUInt16($img, 11)
        $root = ([BitConverter]::ToUInt16($img, 14) + $img[16] * [BitConverter]::ToUInt16($img, 22)) * $bps
        $ents = [BitConverter]::ToUInt16($img, 17)
        for ($i = 0; $i -lt $ents; $i++) {
            $o = $root + $i * 32
            if ($img[$o] -eq 0) { break }
            if ($img[$o] -ne 0xE5 -and $img[$o + 11] -eq 0x08) { [Array]::Copy($lbl, 0, $img, $o, 11); break }
        }
        return , $img
    }

    function Format-Main([string]$Letter, [string]$Label) {
        $fv = @{ DriveLetter = $Letter; FileSystem = $Prm.FS; NewFileSystemLabel = $Label; Force = $true; Confirm = $false }
        if ($Prm.Cluster -gt 0) { $fv.AllocationUnitSize = $Prm.Cluster }
        if (-not $Prm.Quick) { $fv.Full = $true }
        Format-Volume @fv | Out-Null
    }

    # Windows 11 requirement bypass written straight into the registry of the Windows Setup image in boot.wim
    # (like Rufus). Works even when Windows Setup does not read AutoUnattend.xml; the unattend entries stay as a
    # fallback. The ISO is never touched: a copy of boot.wim in %TEMP% is changed and that copy goes to the drive.
    # Returns the changed copy (FileInfo), or $null when it could not be done (the copy then uses the original file).
    $BootWim = @{ Dir = $null; Mount = $null; Mounted = $false; Hive = $null }
    function Edit-BootWim([string]$Wim) {
        $BootWim.Dir = Join-Path $env:TEMP ('wbs_' + [guid]::NewGuid().ToString('N'))
        $BootWim.Mount = Join-Path $BootWim.Dir 'mount'
        try {
            $len = (Get-Item -LiteralPath $Wim).Length
            $free = [double](Get-PSDrive -Name $env:TEMP[0] -ErrorAction Stop).Free
            if ($free -lt ($len * 4 + 1GB)) { Log (T 'logBootWimSpace' ($env:TEMP[0] + ':')); return $null }
            [void][IO.Directory]::CreateDirectory($BootWim.Mount)
            $copy = Join-Path $BootWim.Dir 'boot.wim'
            Copy-Item -LiteralPath $Wim -Destination $copy -Force
            Set-ItemProperty -LiteralPath $copy -Name IsReadOnly -Value $false
            $imgs = @(Get-WindowsImage -ImagePath $copy)
            $idx = $imgs[-1].ImageIndex
            foreach ($i in $imgs) { if ([string]$i.ImageName -match 'Setup') { $idx = $i.ImageIndex } }
            Check-Cancel
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Mount-Image /ImageFile:`"$copy`" /Index:$idx /MountDir:`"$($BootWim.Mount)`""
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errDism' $r.Code) }
            $BootWim.Mounted = $true
            Check-Cancel
            $BootWim.Hive = 'HKLM\WBS_BOOTWIM'
            $r = Invoke-Native "$env:windir\System32\reg.exe" "load $($BootWim.Hive) `"$($BootWim.Mount)\Windows\System32\config\SYSTEM`""
            if ($r.Code -ne 0) { $BootWim.Hive = $null; throw $r.Out.Trim() }
            foreach ($v in 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck') {
                $r = Invoke-Native "$env:windir\System32\reg.exe" "add $($BootWim.Hive)\Setup\LabConfig /v $v /t REG_DWORD /d 1 /f"
                if ($r.Code -ne 0) { throw $r.Out.Trim() }
            }
            Close-BootWimHive
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Unmount-Image /MountDir:`"$($BootWim.Mount)`" /Commit"
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errDism' $r.Code) }
            $BootWim.Mounted = $false
            Log (T 'logBootWim' $idx)
            return (Get-Item -LiteralPath $copy)
        } catch {
            if ($_.Exception.Message -eq 'WTG_CANCELLED') { throw }
            Log (T 'logBootWimFail' $_.Exception.Message)
            Close-BootWim
            return $null
        }
    }
    function Close-BootWimHive {
        if (-not $BootWim.Hive) { return }
        for ($i = 0; $i -lt 10; $i++) {
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
            $r = Invoke-Native "$env:windir\System32\reg.exe" "unload $($BootWim.Hive)"
            if ($r.Code -eq 0) { $BootWim.Hive = $null; return }
            Start-Sleep -Milliseconds 500
        }
        throw $r.Out.Trim()
    }
    function Close-BootWim {
        try { Close-BootWimHive } catch { Log $_.Exception.Message }
        if ($BootWim.Mounted) {
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Unmount-Image /MountDir:`"$($BootWim.Mount)`" /Discard"
            if ($r.Code -ne 0) { Log $r.Out } else { $BootWim.Mounted = $false }
        }
        if ($BootWim.Dir -and -not $BootWim.Mounted) { Remove-Item -LiteralPath $BootWim.Dir -Recurse -Force -ErrorAction SilentlyContinue; $BootWim.Dir = $null }
    }

    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stPrepare')
        $src  = Mount-Source $Prm.ImagePath $Prm.IsIso
        $root = $src.Root
        $rootLen = $root.TrimEnd('\').Length + 1
        $diskSize = [double](Get-Disk -Number $D).Size
        $layout = $Prm.Layout            # dual | uefintfs | wtg
        $kind   = $Prm.Kind              # windows | winpe | wimonly

        # --- what goes where, and how much room it needs
        $all = @(); $fatFiles = @(); $mainFiles = @(); $fatSize = [uint64]0
        if ($layout -eq 'wtg') {
            $fatSize = [uint64]350MB
            $need = $fatSize + [double]$Prm.ImageSize + 2GB
        } else {
            $all = @(Get-ChildItem -LiteralPath "$root\" -Recurse -File -Force)
            # done before the drive is erased: if it fails, nothing on the drive has changed yet
            $bootWimOrig = Join-Path $root 'sources\boot.wim'; $bootWimNew = $null
            if ($kind -eq 'windows' -and $Prm.BootWimBypass -and (Test-Path -LiteralPath $bootWimOrig)) {
                Set-Step (T 'stBootWim')
                $bootWimNew = Edit-BootWim $bootWimOrig
                Check-Cancel
            }
            if ($layout -eq 'dual') {
                if ($kind -eq 'windows') {
                    $fatFiles = @($all | Where-Object {
                        $r = $_.FullName.Substring($rootLen)
                        ($r -match '^(boot|efi)\\') -or ($r -match '^sources\\boot\.wim$') -or ($r -match '^bootmgr(\.efi)?$')
                    })
                    $mainFiles = $all
                    $minFat = 1GB
                } else {
                    $fatFiles = $all
                    $minFat = 512MB
                }
                if (@($fatFiles | Where-Object { $_.Length -ge 4GB }).Count) { throw (T 'errFat32Big') }
                $fatBytes = [double]($fatFiles | Measure-Object -Property Length -Sum).Sum
                $fatSize  = [uint64]([math]::Max($minFat, [math]::Ceiling(($fatBytes * 1.08 + 64MB) / 1MB) * 1MB))
                if ($fatSize -gt 32GB) { throw (T 'errFat32Big') }
                $need = $fatSize + [double]($mainFiles | Measure-Object -Property Length -Sum).Sum + 256MB
            } else {
                $mainFiles = $all
                $need = [double]($all | Measure-Object -Property Length -Sum).Sum + 256MB
            }
        }
        if ($need -gt $diskSize) { throw (T 'errTooSmall' ($need / 1GB) ($diskSize / 1GB)) }

        Check-Cancel
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}

        # --- clean + convert
        Set-Step (T 'stPartition' $Prm.Scheme)
        Invoke-Diskpart @("select disk $D", 'attributes disk clear readonly noerr', 'online disk noerr', 'clean',
                          "convert $($Prm.Scheme.ToLower())", 'rescan', 'exit')
        Start-Sleep -Seconds 1
        try { Update-Disk -Number $D -ErrorAction Stop } catch {}
        Check-Cancel

        $boot = $null; $bp = $null
        if ($layout -eq 'uefintfs') {
            # --- main partition (whole disk minus 2 MB) + UEFI:NTFS partition at the end, like Rufus
            $free = [double](Get-Disk -Number $D).LargestFreeExtent
            $np = @{ DiskNumber = $D; Size = [uint64]([math]::Floor(($free - 2MB) / 1MB) * 1MB); AssignDriveLetter = $true }
            if ($Prm.Scheme -eq 'MBR') { $np.IsActive = $true }
            $mp = New-Partition @np
            $mainLetter = Wait-Letter $D $mp.PartitionNumber

            Set-Step (T 'stUefi')
            $img = Get-UefiNtfsImage
            $id = 'ef'; if ($Prm.Scheme -eq 'GPT') { $id = 'c12a7328-f81f-11d2-ba4b-00a0c93ec93b' }
            Invoke-Diskpart @("select disk $D", 'create partition primary', "set id=$id override", 'exit')
            Start-Sleep -Seconds 1
            $up = Get-Partition -DiskNumber $D | Sort-Object Offset | Select-Object -Last 1
            if (-not $up -or $up.PartitionNumber -eq $mp.PartitionNumber -or [double]$up.Size -lt $img.Length) { throw (T 'errUefiPart') }
            if ([int]$up.DriveLetter -ne 0) {
                try { Remove-PartitionAccessPath -DiskNumber $D -PartitionNumber $up.PartitionNumber -AccessPath "$($up.DriveLetter):\" -ErrorAction Stop } catch {}
            }
            [W10SD.RawDisk]::Write($D, [long]$up.Offset, $img)
            $back = [W10SD.RawDisk]::Read($D, [long]$up.Offset, $img.Length)
            $sha = [Security.Cryptography.SHA256]::Create()
            if ([BitConverter]::ToString($sha.ComputeHash($back)) -ne [BitConverter]::ToString($sha.ComputeHash($img))) { throw (T 'errUefiPart') }
            Log ('UEFI:NTFS -> partition {0}, offset {1}' -f $up.PartitionNumber, $up.Offset)

            Check-Cancel
            Set-Step (T 'stFormatMain' $Prm.FS)
            Format-Main $mainLetter $Prm.Label
            $main = "$($mainLetter):"
        } else {
            # --- FAT32 partition first, main partition after it
            Set-Step (T 'stFormatBoot')
            $np = @{ DiskNumber = $D; Size = $fatSize; AssignDriveLetter = $true }
            if ($Prm.Scheme -eq 'MBR') { $np.IsActive = $true }
            $bp = New-Partition @np
            $bootLetter = Wait-Letter $D $bp.PartitionNumber
            $fatLabel = 'BOOT'
            if ($layout -eq 'wtg') { $fatLabel = 'SYSTEM' }
            elseif ($kind -ne 'windows') { $fatLabel = ($Prm.Label -replace '[^A-Za-z0-9_\- ]', '').Trim(); if ($fatLabel.Length -gt 11) { $fatLabel = $fatLabel.Substring(0, 11) }; if (-not $fatLabel) { $fatLabel = 'WINPE' } }
            Format-Volume -DriveLetter $bootLetter -FileSystem FAT32 -NewFileSystemLabel $fatLabel -Force -Confirm:$false | Out-Null
            $boot = "$($bootLetter):"

            Check-Cancel
            Set-Step (T 'stFormatMain' $Prm.FS)
            $mp = New-Partition -DiskNumber $D -UseMaximumSize -AssignDriveLetter
            $mainLetter = Wait-Letter $D $mp.PartitionNumber
            $mainLabel = $Prm.Label
            if ($layout -eq 'dual' -and $kind -ne 'windows') { $mainLabel = 'DATA' }
            Format-Main $mainLetter $mainLabel
            $main = "$($mainLetter):"
        }
        Log "FAT32=$boot  MAIN=$main"
        Check-Cancel

        if ($layout -ne 'wtg') {
            # --- copy the image
            $jobs = New-Object System.Collections.Generic.List[object]
            foreach ($set in @(@($boot, $fatFiles), @($main, $mainFiles))) {
                foreach ($f in $set[1]) {
                    $from = $f
                    if ($bootWimNew -and $f.FullName -eq $bootWimOrig) { $from = $bootWimNew }
                    $jobs.Add([pscustomobject]@{ File = $from; Dest = (Join-Path $set[0] $f.FullName.Substring($rootLen)) })
                }
            }
            Set-Step (T 'stCopy') 0
            Copy-WithProgress $jobs

            if ($kind -eq 'windows') {
                Set-Step (T 'stBcd') 100
                $bcdRoot = $main; if ($layout -eq 'dual') { $bcdRoot = $boot }
                foreach ($bcd in "$bcdRoot\boot\bcd", "$bcdRoot\efi\microsoft\boot\bcd") {
                    if (Test-Path -LiteralPath $bcd) {
                        $r = Invoke-Native "$env:windir\System32\bcdedit.exe" "/store `"$bcd`" /set {default} bootmenupolicy Legacy"
                        if ($r.Code -ne 0) { Log $r.Out }
                    }
                }
                Remove-Item "$bcdRoot\boot\bcd.*", "$bcdRoot\efi\microsoft\boot\bcd.*" -Force -ErrorAction SilentlyContinue

                Set-Step (T 'stUnattend') 100
                $target = Join-Path $main 'AutoUnattend.xml'
                if ($Prm.CustomXml) {
                    Copy-Item -LiteralPath $Prm.CustomXml -Destination $target -Force
                    Log (T 'logWritten' $target)
                } elseif ($Prm.UnattendXml) {
                    Write-Text $target $Prm.UnattendXml
                    Log (T 'logWritten' $target)
                }
                if ($Prm.AutoCmd -and $Prm.AutoCmdB64) {
                    [IO.File]::WriteAllBytes((Join-Path $main 'auto.cmd'), [Convert]::FromBase64String($Prm.AutoCmdB64))
                    Log (T 'logWritten' (Join-Path $main 'auto.cmd'))
                }
            }
        } else {
            # --- Windows To Go
            Set-Step (T 'stApply' $Prm.Index) 0
            Invoke-DismApply (Join-Path $root $Prm.InstallRel) $Prm.Index "$main\"
            Check-Cancel

            Set-Step (T 'stBcdboot') 100
            $r = Invoke-Native "$env:windir\System32\bcdboot.exe" "`"$main\Windows`" /s $boot /f ALL"
            Log $r.Out
            if ($r.Code -ne 0) { throw (T 'errBcdboot' $r.Code) }
            if (!(Test-Path -LiteralPath "$boot\bootmgr") -and (Test-Path -LiteralPath "$root\bootmgr")) {
                Copy-Item -LiteralPath "$root\bootmgr" -Destination "$boot\bootmgr" -Force
            }

            Set-Step (T 'stUnattend') 100
            if ($Prm.OfflineXml) {
                $spx = Join-Path $main 'Windows\System32\san_policy.xml'
                Write-Text $spx $Prm.OfflineXml
                $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Image:$main\ /Apply-Unattend:`"$spx`""
                if ($r.Code -ne 0) { Log $r.Out } else { Log (T 'logWritten' $spx) }
            }
            $panther = Join-Path $main 'Windows\Panther\unattend.xml'
            if ($Prm.CustomXml) {
                [void][IO.Directory]::CreateDirectory((Split-Path $panther -Parent))
                Copy-Item -LiteralPath $Prm.CustomXml -Destination $panther -Force
                Log (T 'logWritten' $panther)
            } elseif ($Prm.UnattendXml) {
                Write-Text $panther $Prm.UnattendXml
                Log (T 'logWritten' $panther)
            }
        }

        # --- hide the FAT32 boot/system partition when the main partition holds everything
        Set-Step (T 'stFinal') 100
        if ($bp -and ($layout -eq 'wtg' -or $kind -eq 'windows')) {
            try { Remove-PartitionAccessPath -DiskNumber $D -PartitionNumber $bp.PartitionNumber -AccessPath "$boot\" -ErrorAction Stop } catch { Log $_.Exception.Message }
            if ($Prm.Scheme -eq 'GPT') {
                Invoke-Diskpart -NoThrow @("select disk $D", "select partition $($bp.PartitionNumber)",
                                           'set id=c12a7328-f81f-11d2-ba4b-00a0c93ec93b override', 'exit')
            }
        }
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($sync.Proc) { try { if (-not $sync.Proc.HasExited) { $sync.Proc.Kill() } } catch {}; $sync.Proc = $null }
        Close-BootWim
        Dismount-Source $src
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

function Start-Worker([scriptblock]$Script, [hashtable]$Params, [scriptblock]$OnDone) {
    $str = $Lang.en.Clone()
    foreach ($k in $Lang[$App.Lang].Keys) { $str[$k] = $Lang[$App.Lang][$k] }
    $sync.Str = $str; $sync.Params = $Params
    $sync.Done = $false; $sync.Cancel = $false; $sync.Result = $null; $sync.Error = $null
    $sync.Percent = -1; $sync.Status = ''; $sync.Detail = ''; $sync.Proc = $null; $sync.Scan = $null

    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript($WorkerCommon.ToString() + "`r`n" + $Script.ToString())
    $App.Worker   = @{ PS = $ps; RS = $rs; Handle = $ps.BeginInvoke() }
    $App.OnDone   = $OnDone
    $App.JobStart = Get-Date
    $JobTimer.Start()
}
#endregion

#region ---------------------------------------------------------------- Helpers (UI thread)
function P([double]$v) { return [W10SD.Theme]::Px($v) }
function Place($c, [int]$x, [int]$y, [int]$w, [int]$h) { [W10SD.Theme]::Place($c, $x, $y, $w, $h) }

function New-Text($Parent, [int]$x, [int]$y, [int]$w, [int]$h, $Font, $Color) {
    $l = New-Object System.Windows.Forms.Label
    $l.UseMnemonic = $false; $l.AutoSize = $false; $l.BackColor = [System.Drawing.Color]::Transparent
    $l.Font = $Font; $l.ForeColor = $Color
    Place $l $x $y $w $h
    $Parent.Controls.Add($l)
    return $l
}
function New-Caption($Parent, [int]$x, [int]$y, [int]$w) { return (New-Text $Parent $x $y $w 18 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)) }
function New-Ctl([string]$Type, $Parent, [int]$x, [int]$y, [int]$w, [int]$h) {
    $c = New-Object "W10SD.$Type"
    Place $c $x $y $w $h
    $Parent.Controls.Add($c)
    return $c
}

function Write-Log([string]$Msg) {
    $sync.Log.Enqueue(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Msg))
    Read-LogQueue
}
function Read-LogQueue {
    $line = $null
    $sb = New-Object System.Text.StringBuilder
    while ($sync.Log.TryDequeue([ref]$line)) { [void]$sb.Append($line).Append("`r`n") }
    if ($sb.Length -and $LogBox) { $LogBox.AppendText($sb.ToString()) }
}

# returns 'OK' / 'Yes' / 'No' / 'Cancel'
function Show-Msg([string]$Text, [string]$Kind = 'info', [string]$Buttons = 'OK', [string]$OkText = '') {
    $k = @{ info = 0; warn = 1; error = 2; question = 3 }[$Kind]
    $title = @{ info = $AppName; warn = (T 'warnTitle'); error = (T 'errTitle'); question = $AppName }[$Kind]
    switch ($Buttons) {
        'YesNo'    { $names = @((T 'btnNo'), (T 'btnYes')); $codes = @('No', 'Yes'); $prim = 1; $cancel = 0 }
        'OKCancel' { $ok = $OkText; if (-not $ok) { $ok = T 'btnOK' }; $names = @((T 'btnCancelDlg'), $ok); $codes = @('Cancel', 'OK'); $prim = 1; $cancel = 0 }
        default    { $names = @((T 'btnOK')); $codes = @('OK'); $prim = 0; $cancel = 0 }
    }
    $owner = $null; if ($Form -and $Form.Visible) { $owner = $Form }
    $i = [W10SD.Dialogs]::Msg($owner, $title, $Text, [string[]]$names, $prim, $k, $cancel)
    return $codes[$i]
}

function Format-Size([double]$Bytes) {
    if ($Bytes -ge 1TB) { return ('{0:N1} TB' -f ($Bytes / 1TB)) }
    # non-breaking space keeps "1,5 GB" on one line
    if ($Bytes -ge 1GB) { return ('{0:N1}{1}GB' -f ($Bytes / 1GB), [char]0xA0) }
    return ('{0:N0}{1}MB' -f ($Bytes / 1MB), [char]0xA0)
}

function Get-TargetDisks {
    $w32 = @{}
    try { Get-CimInstance Win32_DiskDrive -ErrorAction Stop | ForEach-Object { $w32[[int]$_.Index] = $_ } } catch {}
    $list = foreach ($d in @(Get-Disk -ErrorAction SilentlyContinue)) {
        if ($d.IsBoot -or $d.IsSystem -or -not $d.Size) { continue }
        $bus = [string]$d.BusType
        $w   = $w32[[int]$d.Number]
        $removable = [bool]($w -and ([string]$w.MediaType -match 'Removable'))
        $isUsb = $bus -in 'USB', 'SD', 'MMC'
        $isVhd = $bus -match 'Virtual|File Backed'
        if (-not (($isUsb -and ($removable -or $tgHDD.Checked)) -or ($isVhd -and $tgVHD.Checked))) { continue }

        # the whole disk is erased, so the list shows the disk, not one of its volumes
        $model = ([string]$d.FriendlyName).Trim()
        if (-not $model) { $model = '{0} {1}' -f (T 'disk'), $d.Number }
        $letters = @(); $parts = @()
        foreach ($p in @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | Sort-Object Offset)) {
            if ($p.Size -lt 16MB) { continue }
            $vol = $null
            try { $vol = $p | Get-Volume -ErrorAction Stop } catch {}
            $name = ''; $fs = ''
            if ($vol) { $name = [string]$vol.FileSystemLabel; $fs = [string]$vol.FileSystemType }
            if ($fs -match '^(Unknown|)$') { $fs = '' }
            if (-not $name) { $name = T 'noLabel' }
            if ([int]$p.DriveLetter -ne 0) { $letters += "$($p.DriveLetter):"; $name += " ($($p.DriveLetter):)" }
            $parts += (('{0} {1} {2}' -f $name, (Format-Size $p.Size), $fs).Trim())
        }
        $disp = '{2} {3}  ·  {0}  [{1}]' -f $model, (Format-Size $d.Size), (T 'disk'), $d.Number
        [pscustomobject]@{ Number = [int]$d.Number; Display = $disp; Size = [double]$d.Size; Removable = $removable
                           Bus = $bus; Model = $model; Style = [string]$d.PartitionStyle; Parts = $parts }
    }
    return @($list | Sort-Object Number)
}
#endregion

#region ---------------------------------------------------------------- Main window
$Form = New-Object W10SD.AppForm
$Form.Title = 'WinBoot Studio'
$Form.MinimizeBox = $true
$Form.SubtitleRight = 520
$Form.SetDesignSize(800, 650)

$btnLang  = New-Ctl 'FlatButton' $Form 530 24 122 34
$btnAbout = New-Ctl 'FlatButton' $Form 660 24 120 34

# --- card: source and target
$cardSrc = New-Ctl 'Card' $Form 20 84 380 392
$capImage   = New-Caption $cardSrc 18 46 344
$fldImage   = New-Ctl 'Field' $cardSrc 18 66 236 34
$fldImage.ReadOnly = $true
$btnBrowse  = New-Ctl 'FlatButton' $cardSrc 262 66 100 34
$lblInfo    = New-Text $cardSrc 18 106 344 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capDevice  = New-Caption $cardSrc 18 152 344
$dropDevice = New-Ctl 'DropField' $cardSrc 18 172 296 34
$btnRefresh = New-Ctl 'FlatButton' $cardSrc 322 172 40 34
$btnRefresh.Font = [W10SD.Theme]::Icon
$btnRefresh.Text = [string][char]0xE72C
$lblDevInfo = New-Text $cardSrc 18 210 344 38([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$tgHDD      = New-Ctl 'Toggle' $cardSrc 18 252 344 26
$tgVHD      = New-Ctl 'Toggle' $cardSrc 18 284 344 26
$tgHDD.Checked = [bool][int](Get-Setting 'ListHDD' 0)
$tgVHD.Checked = [bool][int](Get-Setting 'ListVHD' 0)
$lblSafe    = New-Text $cardSrc 18 354 344 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)

# --- card: options
$cardOpt = New-Ctl 'Card' $Form 412 84 368 392
$capMode     = New-Caption $cardOpt 18 46 332
$segMode     = New-Ctl 'Segmented' $cardOpt 18 66 332 34
$capLayout   = New-Caption $cardOpt 18 108 332
$segLayout   = New-Ctl 'Segmented' $cardOpt 18 128 332 34
$lblLayout   = New-Text $cardOpt 18 166 332 36 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capScheme   = New-Caption $cardOpt 18 206 158
$capFS       = New-Caption $cardOpt 192 206 158
$segScheme   = New-Ctl 'Segmented' $cardOpt 18 226 158 34
$segFS       = New-Ctl 'Segmented' $cardOpt 192 226 158 34
$segScheme.SetOptions([string[]]@('MBR', 'GPT'))
$segFS.SetOptions([string[]]@('NTFS', 'exFAT'))
$lblScheme   = New-Text $cardOpt 18 264 332 18 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capLabel    = New-Caption $cardOpt 18 290 158
$capCluster  = New-Caption $cardOpt 192 290 158
$fldLabel    = New-Ctl 'Field' $cardOpt 18 310 158 34
$fldLabel.MaxLength = 32
$dropCluster = New-Ctl 'DropField' $cardOpt 192 310 158 34
$tgQuick     = New-Ctl 'Toggle' $cardOpt 18 354 332 26
$tgQuick.Checked = $true

# --- card: status
$cardStat  = New-Ctl 'Card' $Form 20 488 760 94
$lblStatus = New-Text $cardStat 18 14 520 24 ([W10SD.Theme]::Bold) ([W10SD.Theme]::Text)
$lblTime   = New-Text $cardStat 540 14 202 24 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$lblTime.TextAlign = 'MiddleRight'
$bar       = New-Ctl 'GlowBar' $cardStat 18 46 724 10
$lblDetail = New-Text $cardStat 18 62 724 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)

# --- bottom buttons
$btnLog   = New-Ctl 'FlatButton' $Form 20 596 120 38
$btnClose = New-Ctl 'FlatButton' $Form 530 596 120 38
$btnStart = New-Ctl 'FlatButton' $Form 660 596 120 38
$btnStart.Primary = $true
$btnStart.Enabled = $false

$ToolTip = New-Object System.Windows.Forms.ToolTip
$ClusterVals = @(0, 4096, 8192, 16384, 32768, 65536)

# --- language menu
$LangMenu = [W10SD.DarkColors]::NewMenu()
foreach ($code in @($Lang.Keys | Sort-Object { $Lang[$_].langName })) {
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem($Lang[$code].langName)
    $mi.Tag = $code
    $mi.ForeColor = [W10SD.Theme]::Text
    $mi.Add_Click({ param($o, $e) Set-Language ([string]$o.Tag) })
    [void]$LangMenu.Items.Add($mi)
}

# --- log window
$LogForm = New-Object W10SD.AppForm
$LogForm.Header = $false
$LogForm.ShowInTaskbar = $false
$LogForm.StartPosition = 'Manual'
$LogForm.SetDesignSize(700, 460)
$LogBox = New-Object System.Windows.Forms.RichTextBox
$LogBox.ReadOnly = $true; $LogBox.BorderStyle = 'None'; $LogBox.WordWrap = $false; $LogBox.DetectUrls = $false
$LogBox.BackColor = [W10SD.Theme]::Field; $LogBox.ForeColor = [W10SD.Theme]::Text; $LogBox.Font = [W10SD.Theme]::Mono
[W10SD.Glass]::DarkScroll($LogBox)
$logCard = New-Ctl 'Card' $LogForm 16 16 668 374
Place $LogBox 12 12 644 350
$logCard.Controls.Add($LogBox)
$btnLogClear = New-Ctl 'FlatButton' $LogForm 16 404 120 38
$btnLogSave  = New-Ctl 'FlatButton' $LogForm 434 404 120 38
$btnLogClose = New-Ctl 'FlatButton' $LogForm 564 404 120 38
$LogForm.Owner = $Form
$LogForm.Add_FormClosing({ param($o, $e) if ($e.CloseReason -eq 'UserClosing') { $e.Cancel = $true; $LogForm.Hide() } })
$btnLogClose.Add_Click({ $LogForm.Hide() })
$btnLogClear.Add_Click({ $LogBox.Clear() })
$btnLogSave.Add_Click({
    $f = New-Object System.Windows.Forms.SaveFileDialog -Property @{
        Filter = 'Log (*.log)|*.log|Text (*.txt)|*.txt'; FileName = ('WinBootStudio_{0:yyyyMMdd_HHmmss}.log' -f (Get-Date))
    }
    if ($f.ShowDialog($LogForm) -eq 'OK') { [IO.File]::WriteAllText($f.FileName, ($LogBox.Text -replace "`r?`n", "`r`n"), [Text.Encoding]::UTF8) }
})
#endregion

#region ---------------------------------------------------------------- UI state
function Get-Mode { if ($segMode.SelectedIndex -eq 1) { return 'wtg' } return 'setup' }

function Test-DualPossible {
    $sc = $App.Scan
    if (-not $sc) { return $true }
    if ($sc.Kind -eq 'winpe') { return ($sc.MaxFile -lt 4GB -and $sc.TotalSize -le 30GB) }
    if ($sc.Kind -eq 'windows') { return ($sc.BootMax -lt 4GB) }
    return $true
}

# dual | uefintfs | wtg
function Get-EffectiveLayout {
    if ((Get-Mode) -eq 'wtg') { return 'wtg' }
    switch ($segLayout.SelectedIndex) {
        1 { return 'dual' }
        2 { return 'uefintfs' }
    }
    if (Test-DualPossible) { return 'dual' }
    return 'uefintfs'
}

function Update-LayoutHint {
    $eff = Get-EffectiveLayout
    $kind = $null; if ($App.Scan) { $kind = $App.Scan.Kind }
    $lblLayout.ForeColor = [W10SD.Theme]::Dim
    switch ($eff) {
        'wtg'      { $txt = T 'hintWtg' }
        'uefintfs' { $txt = T 'hintUefi' }
        default    { if ($kind -eq 'winpe') { $txt = T 'hintDualPe' } else { $txt = T 'hintDualWin' } }
    }
    if ($eff -ne 'wtg' -and $segLayout.SelectedIndex -eq 0) {
        $name = T 'layDual'; if ($eff -eq 'uefintfs') { $name = T 'layUefi' }
        $txt = (T 'hintAuto' $name) + $txt
    }
    if ($eff -eq 'dual' -and -not (Test-DualPossible)) {
        $txt = T 'hintDualBad'
        $lblLayout.ForeColor = [W10SD.Theme]::Warn
    }
    $lblLayout.Text = $txt
}

function Update-ImageInfo {
    $sc = $App.Scan
    $lblInfo.ForeColor = [W10SD.Theme]::Dim
    if (-not $sc) { $fldImage.Text = ''; $lblInfo.Text = T 'imgPlaceholder'; return }
    switch ($sc.Kind) {
        'windows' { $lblInfo.Text = T 'infoWindows' $sc.Arch $sc.Editions.Count (Format-Size $sc.TotalSize) }
        'wimonly' { $lblInfo.Text = T 'infoWim' $sc.Arch $sc.Editions.Count }
        default   { $lblInfo.Text = T 'infoPe' (Format-Size $sc.TotalSize) (Format-Size $sc.MaxFile) }
    }
}

function Update-DeviceInfo {
    $i = $dropDevice.SelectedIndex
    if ($i -lt 0 -or $i -ge $App.Devices.Count) { $lblDevInfo.Text = ''; return }
    $d = $App.Devices[$i]
    $kindTxt = T 'fixed'; if ($d.Removable) { $kindTxt = T 'removable' }
    $partTxt = T 'noParts'
    if ($d.Parts.Count) { $partTxt = $d.Parts -join '  ·  ' }
    $lblDevInfo.Text = ('{0}  |  {1}  |  {2}' -f $d.Bus, $kindTxt, $d.Style) + "`n" + (T 'lblParts') + ' ' + $partTxt
}

function Get-EraseText($Dev) {
    $t = $Dev.Display
    if ($Dev.Parts.Count) { $t += "`n" + (($Dev.Parts | ForEach-Object { '    • ' + $_ }) -join "`n") }
    return $t
}

function Update-Rules {
    $b = $App.Busy
    $kind = $null; if ($App.Scan) { $kind = $App.Scan.Kind }
    if ($kind -eq 'winpe') { $segMode.SelectedIndex = 0 }
    if ($kind -eq 'wimonly') { $segMode.SelectedIndex = 1 }
    $segMode.Enabled = (-not $b) -and ($kind -ne 'winpe') -and ($kind -ne 'wimonly')
    $wtg = (Get-Mode) -eq 'wtg'
    $segLayout.Enabled = (-not $b) -and (-not $wtg)
    if ($wtg) { $segFS.SelectedIndex = 0 }
    $segFS.Enabled = (-not $b) -and (-not $wtg)
    foreach ($c in $btnBrowse, $dropDevice, $btnRefresh, $tgHDD, $tgVHD, $segScheme, $fldLabel, $dropCluster, $tgQuick) { $c.Enabled = -not $b }
    Update-LayoutHint
    $btnStart.Enabled = (-not $b) -and ($null -ne $App.Scan) -and ($dropDevice.SelectedIndex -ge 0) -and ($App.Devices.Count -gt 0)
}

function Set-Status([string]$Text, $Color = $null) {
    if (-not $Color) { $Color = [W10SD.Theme]::Text }
    $lblStatus.ForeColor = $Color
    $lblStatus.Text = $Text
}

function Show-Idle {
    if ($App.Devices.Count) { $lblDetail.Text = T 'devFound' $App.Devices.Count } else { $lblDetail.Text = T 'devNone' }
}

function Refresh-Devices([switch]$KeepStatus) {
    $prev = $null
    if ($dropDevice.SelectedIndex -ge 0 -and $dropDevice.SelectedIndex -lt $App.Devices.Count) { $prev = $App.Devices[$dropDevice.SelectedIndex].Number }
    $Form.Cursor = 'WaitCursor'
    try { $App.Devices = @(Get-TargetDisks) } catch { $App.Devices = @(); Write-Log $_.Exception.Message }
    $Form.Cursor = 'Default'
    $sel = 0
    for ($i = 0; $i -lt $App.Devices.Count; $i++) { if ($App.Devices[$i].Number -eq $prev) { $sel = $i } }
    $dropDevice.Placeholder = T 'devNoneItem'
    $dropDevice.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), $sel)
    Update-DeviceInfo
    if (-not $KeepStatus -and -not $App.Busy) { Show-Idle }
    Update-Rules
}

function Set-Busy([bool]$Busy) {
    $App.Busy = $Busy
    if ($Busy) {
        $btnClose.Text = T 'btnCancel'
        $bar.Error = $false; $bar.Value = 0; $bar.Marquee = $true
        $lblTime.Text = '00:00:00'; $lblDetail.Text = ''
    } else {
        $btnClose.Text = T 'btnClose'
        $bar.Marquee = $false
    }
    $btnClose.Enabled = $true
    Update-Rules
}

function Request-Cancel {
    if ((Show-Msg (T 'askCancel') 'warn' 'YesNo') -ne 'Yes') { return $false }
    $sync.Cancel = $true
    $p = $sync.Proc
    if ($p) { try { if (-not $p.HasExited) { $p.Kill() } } catch {} }
    Set-Status (T 'stCancelling') ([W10SD.Theme]::Warn)
    $btnClose.Enabled = $false
    return $true
}

function Apply-Language {
    $Form.Text = "$AppName  v$AppVersion"
    $Form.Subtitle = T 'subtitle'
    $btnLang.Text = $Lang[$App.Lang].langName + '  ' + [char]0x25BE
    $btnAbout.Text = T 'btnAbout'
    $cardSrc.Title = T 'cardSource'; $cardOpt.Title = T 'cardOptions'
    $capImage.Text = T 'lblImage'; $btnBrowse.Text = T 'btnBrowse'; $capDevice.Text = T 'lblDevice'
    $tgHDD.Text = T 'tgListHDD'; $tgVHD.Text = T 'tgListVHD'; $lblSafe.Text = T 'noteSafe'
    $capMode.Text = T 'lblMode'; $capLayout.Text = T 'lblLayout'; $capScheme.Text = T 'lblScheme'; $capFS.Text = T 'lblFS'
    $lblScheme.Text = T 'hintScheme'; $capLabel.Text = T 'lblLabel'; $capCluster.Text = T 'lblCluster'; $tgQuick.Text = T 'tgQuick'
    $segMode.SetOptions([string[]]@((T 'modeBoot'), (T 'modeWTG')))
    $segLayout.SetOptions([string[]]@((T 'layAuto'), (T 'layDual'), (T 'layUefi')))
    $dropCluster.SetItems([string[]]@((T 'clDefault'), ('4096 ' + (T 'bytes')), ('8192 ' + (T 'bytes')),
        ('16 ' + (T 'kb')), ('32 ' + (T 'kb')), ('64 ' + (T 'kb'))), ([math]::Max(0, $dropCluster.SelectedIndex)))
    $btnLog.Text = T 'btnLog'; $btnStart.Text = T 'btnStart'
    if ($App.Busy) { $btnClose.Text = T 'btnCancel' } else { $btnClose.Text = T 'btnClose' }
    $ToolTip.SetToolTip($btnRefresh, (T 'ttRefresh'))
    foreach ($mi in $LangMenu.Items) { $mi.Checked = ($mi.Tag -eq $App.Lang) }
    $LogForm.Text = T 'logTitle'; $btnLogClear.Text = T 'btnClear'; $btnLogSave.Text = T 'btnSave'; $btnLogClose.Text = T 'btnCloseDlg'
    Update-ImageInfo
    if (-not $App.Busy) {
        Set-Status (T 'ready') ([W10SD.Theme]::Ok)
        if ($Form.IsHandleCreated) { Refresh-Devices } else { Show-Idle }
    }
    Update-Rules
}

function Set-Language([string]$Code) {
    if (-not $Lang.ContainsKey($Code) -or $Code -eq $App.Lang) { return }
    $App.Lang = $Code
    Set-Setting 'Language' $Code
    Apply-Language
}
#endregion

#region ---------------------------------------------------------------- Unattend files
function Get-HostRegional {
    $il = $null
    try { $il = (Get-WinUserLanguageList)[0].InputMethodTips[0] } catch {}
    if (-not $il) { $k = (Get-Culture).KeyboardLayoutId; $il = '{0:X4}:{0:X8}' -f $k }
    $sl = (Get-Culture).Name
    try { $sl = (Get-WinSystemLocale).Name } catch {}
    $tz = $null
    try { $tz = (Get-TimeZone).Id } catch {}
    return @{ Input = $il; System = $sl; User = (Get-Culture).Name; TZ = $tz }
}

function New-UnattendXml($Opt, [string]$Arch, [string]$Mode) {
    $attr = ' processorArchitecture="' + $Arch + '" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'
    $esc = { param($t) [Security.SecurityElement]::Escape([string]$t) }
    $pe = @(); $sp = @()
    if ($Mode -eq 'setup' -and $Opt.Req) {
        $pe = 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck' |
              ForEach-Object { "reg add HKLM\SYSTEM\Setup\LabConfig /v $_ /t REG_DWORD /d 1 /f" }
    }
    if ($Opt.MSA)       { $sp += 'reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f' }
    if ($Opt.BitLocker) { $sp += 'reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f' }
    # no Microsoft account: BypassNRO (setup goes on without a network) + HideOnlineAccountScreens.
    # Without a fixed local account, Windows Setup then asks for the local user name and password itself,
    # so the same USB drive can be used on many PCs with different account names.
    $askLocal = $Opt.MSA -and -not $Opt.Local
    $hasOobe = $Opt.Local -or $Opt.Regional -or $Opt.Privacy -or $askLocal
    if (-not ($pe.Count -or $sp.Count -or $hasOobe)) { return $null }

    $x = New-Object System.Collections.Generic.List[string]
    $x.Add('<?xml version="1.0" encoding="utf-8"?>')
    $x.Add('<unattend xmlns="urn:schemas-microsoft-com:unattend">')
    if ($pe.Count) {
        $x.Add('  <settings pass="windowsPE">')
        $x.Add("    <component name=`"Microsoft-Windows-Setup`"$attr>")
        $x.Add('      <RunSynchronous>')
        $n = 1
        foreach ($c in $pe) { $x.Add("        <RunSynchronousCommand wcm:action=`"add`"><Order>$n</Order><Path>$c</Path></RunSynchronousCommand>"); $n++ }
        $x.Add('      </RunSynchronous>')
        $x.Add('    </component>')
        $x.Add('  </settings>')
    }
    if ($sp.Count) {
        $x.Add('  <settings pass="specialize">')
        $x.Add("    <component name=`"Microsoft-Windows-Deployment`"$attr>")
        $x.Add('      <RunSynchronous>')
        $n = 1
        foreach ($c in $sp) { $x.Add("        <RunSynchronousCommand wcm:action=`"add`"><Order>$n</Order><Path>$c</Path></RunSynchronousCommand>"); $n++ }
        $x.Add('      </RunSynchronous>')
        $x.Add('    </component>')
        $x.Add('  </settings>')
    }
    if ($hasOobe) {
        $reg = $null
        if ($Opt.Regional) { $reg = Get-HostRegional }
        $x.Add('  <settings pass="oobeSystem">')
        if ($reg) {
            $x.Add("    <component name=`"Microsoft-Windows-International-Core`"$attr>")
            $x.Add('      <InputLocale>' + (& $esc $reg.Input) + '</InputLocale>')
            $x.Add('      <SystemLocale>' + (& $esc $reg.System) + '</SystemLocale>')
            $x.Add('      <UserLocale>' + (& $esc $reg.User) + '</UserLocale>')
            $x.Add('    </component>')
        }
        if ($Opt.Local -or $Opt.Privacy -or $askLocal -or ($reg -and $reg.TZ)) {
            $x.Add("    <component name=`"Microsoft-Windows-Shell-Setup`"$attr>")
            if ($Opt.Local) {
                $u = & $esc $Opt.LocalName
                $x.Add('      <FirstLogonCommands>')
                $x.Add("        <SynchronousCommand wcm:action=`"add`"><Order>1</Order><CommandLine>net user &quot;$u&quot; /logonpasswordchg:yes</CommandLine></SynchronousCommand>")
                $x.Add('        <SynchronousCommand wcm:action="add"><Order>2</Order><CommandLine>net accounts /maxpwage:unlimited</CommandLine></SynchronousCommand>')
                $x.Add('      </FirstLogonCommands>')
            }
            if ($Opt.Local -or $Opt.Privacy -or $askLocal) {
                $x.Add('      <OOBE>')
                if ($Opt.Local) { $x.Add('        <HideLocalAccountScreen>true</HideLocalAccountScreen>') }
                if ($Opt.Local -or $askLocal) { $x.Add('        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>') }
                if ($Opt.Privacy) { $x.Add('        <ProtectYourPC>3</ProtectYourPC>') }
                $x.Add('      </OOBE>')
            }
            if ($reg -and $reg.TZ) { $x.Add('      <TimeZone>' + (& $esc $reg.TZ) + '</TimeZone>') }
            if ($Opt.Local) {
                $x.Add('      <UserAccounts>')
                $x.Add('        <LocalAccounts>')
                $x.Add('          <LocalAccount wcm:action="add">')
                $x.Add("            <Name>$u</Name>")
                $x.Add("            <DisplayName>$u</DisplayName>")
                $x.Add('            <Group>Administrators</Group>')
                $x.Add('            <Password><Value></Value><PlainText>true</PlainText></Password>')
                $x.Add('          </LocalAccount>')
                $x.Add('        </LocalAccounts>')
                $x.Add('      </UserAccounts>')
            }
            $x.Add('    </component>')
        }
        $x.Add('  </settings>')
    }
    $x.Add('</unattend>')
    return ($x -join "`r`n")
}

function New-SanPolicyXml([string]$Arch) {
    return @"
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="offlineServicing">
    <component name="Microsoft-Windows-PartitionManager" processorArchitecture="$Arch" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <SanPolicy>4</SanPolicy>
    </component>
  </settings>
</unattend>
"@
}
#endregion

#region ---------------------------------------------------------------- Dialogs
function New-Dialog([string]$Title, [string]$Sub, [int]$W, [int]$H) {
    $d = New-Object W10SD.AppForm
    $d.Text = $Title; $d.Title = $Title; $d.Subtitle = $Sub
    $d.ShowInTaskbar = $false; $d.MinimizeBox = $false
    $d.StartPosition = 'CenterParent'
    $d.SetDesignSize($W, $H)
    return $d
}

function Show-EditionDialog {
    $eds = $App.Scan.Editions
    $d = New-Dialog (T 'edTitle') (T 'edLabel') 520 200
    $dd = New-Ctl 'DropField' $d 24 84 472 36
    $names = @(foreach ($e in $eds) { '{0}   [index {1}]' -f $e.Name, $e.Index })
    $sel = 0
    for ($i = 0; $i -lt $eds.Count; $i++) {
        if ($eds[$i].Name -match '\bPro\b' -and $eds[$i].Name -notmatch '\bN\b|Education|Workstation') { $sel = $i; break }
    }
    $dd.SetItems([string[]]$names, $sel)
    $ok = New-Ctl 'FlatButton' $d 376 142 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 248 142 120 38; $cn.Text = T 'btnCancelDlg'
    $ctx = @{ d = $d; r = $false }
    $ok.Add_Click({ $ctx.r = $true; $ctx.d.Close() }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Form)
    $res = $null
    if ($ctx.r -and $dd.SelectedIndex -ge 0) { $res = $eds[$dd.SelectedIndex] }
    $d.Dispose()
    return $res
}

function Show-UXDialog([string]$Mode, [int]$Build) {
    $w11 = $Build -ge 22000
    $keys = New-Object System.Collections.Generic.List[string]
    if ($Mode -eq 'setup' -and $w11) { $keys.Add('Req') }
    if ($w11) { $keys.Add('MSA') }
    foreach ($k in 'Local', 'Regional', 'Privacy', 'BitLocker') { $keys.Add($k) }
    if ($Mode -eq 'wtg') { $keys.Add('San') }
    $keys.Add('Custom')

    $d = New-Dialog (T 'uxTitle') (T 'uxHeader') 740 200
    $card = New-Object W10SD.Card
    $d.Controls.Add($card)
    $ctx = @{ cb = @{}; user = $null; xml = $null; btn = $null; d = $d; ok = $false }
    $y = 16
    foreach ($k in $keys) {
        $t = New-Ctl 'Toggle' $card 18 $y 656 28
        $t.Text = T "ux$k"
        $t.Checked = [bool]$App.UX[$k]
        $ctx.cb[$k] = $t
        $y += 34
        if ($k -eq 'Local') {
            $ctx.user = New-Ctl 'Field' $card 62 $y 240 34
            $ctx.user.MaxLength = 20
            $ctx.user.Text = $App.UX.LocalName
            $y += 44
        }
        if ($k -eq 'Custom') {
            $ctx.xml = New-Ctl 'Field' $card 62 $y 480 34
            $ctx.xml.ReadOnly = $true
            $ctx.xml.Text = $App.UX.CustomPath
            $ctx.btn = New-Ctl 'FlatButton' $card 550 $y 124 34
            $ctx.btn.Text = T 'btnBrowse'
            $y += 44
        }
    }
    Place $card 20 80 700 ($y + 6)
    $by = 80 + $y + 6 + 18
    $ok = New-Ctl 'FlatButton' $d 600 $by 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 472 $by 120 38; $cn.Text = T 'btnCancelDlg'
    $d.SetDesignSize(740, ($by + 38 + 20))

    $ctx.upd = {
        $custom = $ctx.cb['Custom'].Checked
        foreach ($k in @($ctx.cb.Keys)) { if ($k -ne 'Custom' -and $k -ne 'San') { $ctx.cb[$k].Enabled = -not $custom } }
        $ctx.user.Enabled = (-not $custom) -and $ctx.cb['Local'].Checked
        $ctx.xml.Enabled = $custom; $ctx.btn.Enabled = $custom
    }.GetNewClosure()
    $ctx.cb['Custom'].add_CheckedChanged({ & $ctx.upd }.GetNewClosure())
    $ctx.cb['Local'].add_CheckedChanged({ & $ctx.upd }.GetNewClosure())
    $ctx.btn.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Title = (T 'uxCustom'); Filter = ((T 'fltXml') + ' (*.xml)|*.xml'); Multiselect = $false }
        if ($f.ShowDialog($ctx.d) -eq 'OK') { $ctx.xml.Text = $f.FileName }
    }.GetNewClosure())
    $ok.Add_Click({
        if ($ctx.cb['Custom'].Checked) {
            if (-not $ctx.xml.Text -or -not (Test-Path -LiteralPath $ctx.xml.Text)) {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errCustom'), [string[]]@((T 'btnOK')), 0, 2, 0); return
            }
        } elseif ($ctx.cb['Local'].Checked) {
            $n = $ctx.user.Text.Trim()
            if (-not $n -or $n.Length -gt 20 -or $n -match '["/\\\[\]:;|=,+*?<>@]' -or $n -match '^\.+$') {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errUser'), [string[]]@((T 'btnOK')), 0, 2, 0); return
            }
        }
        $ctx.ok = $true; $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    & $ctx.upd

    [void]$d.ShowDialog($Form)
    $res = $null
    if ($ctx.ok) {
        $custom = $ctx.cb['Custom'].Checked
        $res = @{ LocalName = $ctx.user.Text.Trim(); CustomPath = $ctx.xml.Text; Custom = $custom }
        foreach ($k in 'Req', 'MSA', 'Local', 'Regional', 'Privacy', 'BitLocker', 'San') {
            $res[$k] = $ctx.cb.ContainsKey($k) -and $ctx.cb[$k].Checked -and ($k -eq 'San' -or -not $custom)
        }
        foreach ($k in $ctx.cb.Keys) { $App.UX[$k] = $ctx.cb[$k].Checked }
        $App.UX.LocalName = $res.LocalName; $App.UX.CustomPath = $res.CustomPath
    }
    $d.Dispose()
    return $res
}

function Show-About {
    $d = New-Dialog $AppName ("v$AppVersion") 640 600
    $card = New-Ctl 'Card' $d 20 80 600 444
    $links = @(
        @('erturk-dev.netlify.app', 'https://erturk-dev.netlify.app/'),
        @('github.com/abdullah-erturk', 'https://github.com/abdullah-erturk'),
        @('www.tnctr.com', 'https://www.tnctr.com/'),
        @('UEFI:NTFS - github.com/pbatard/uefi-ntfs (GPLv2+)', 'https://github.com/pbatard/uefi-ntfs'))
    $by = New-Text $card 18 16 564 24 ([W10SD.Theme]::Bold) ([W10SD.Theme]::Text)
    $by.Text = T 'aboutBy'
    $y = 46
    foreach ($l in $links) {
        $ll = New-Object System.Windows.Forms.LinkLabel
        $ll.Text = $l[0]; $ll.Tag = $l[1]; $ll.AutoSize = $false; $ll.UseMnemonic = $false
        $ll.BackColor = [System.Drawing.Color]::Transparent; $ll.Font = [W10SD.Theme]::Body
        $ll.LinkColor = [W10SD.Theme]::AccentHi; $ll.ActiveLinkColor = [W10SD.Theme]::Accent2; $ll.VisitedLinkColor = [W10SD.Theme]::AccentHi
        $ll.LinkBehavior = 'HoverUnderline'
        $ll.Add_LinkClicked({ param($o, $e) try { Start-Process ([string]$o.Tag) } catch {} })
        Place $ll 18 $y 560 22
        $card.Controls.Add($ll)
        $y += 24
    }
    $cr = New-Text $card 18 ($y + 4) 564 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $cr.Text = T 'credits'
    $help = New-Object System.Windows.Forms.RichTextBox
    $help.ReadOnly = $true; $help.BorderStyle = 'None'; $help.DetectUrls = $false
    $help.BackColor = [W10SD.Theme]::Field; $help.ForeColor = [W10SD.Theme]::Text; $help.Font = [W10SD.Theme]::Small
    $help.Text = T 'helpText'
    [W10SD.Glass]::DarkScroll($help)
    Place $help 18 ($y + 52) 564 (444 - $y - 52 - 16)
    $card.Controls.Add($help)
    $ok = New-Ctl 'FlatButton' $d 500 540 120 38; $ok.Text = T 'btnCloseDlg'; $ok.Primary = $true
    $ctx = @{ d = $d }
    $ok.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Form)
    $d.Dispose()
}
#endregion

#region ---------------------------------------------------------------- Actions
function Select-Image {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog -Property @{
        Title = (T 'pickTitle'); Multiselect = $false
        Filter = ('{0}|*.iso;install.wim;install.esd|{1} (*.iso)|*.iso|{2} (install.wim/esd)|install.wim;install.esd' -f (T 'fltAll'), (T 'fltIso'), (T 'fltWim'))
    }
    if ($dlg.ShowDialog($Form) -ne 'OK') { return }
    $file = $dlg.FileName
    $App.Scan = $null
    if ([IO.Path]::GetExtension($file) -ieq '.iso') {
        $App.IsIso = $true; $App.ImagePath = $file
        $fldImage.Text = [IO.Path]::GetFileName($file)
    } else {
        $App.IsIso = $false; $App.ImagePath = Split-Path (Split-Path $file -Parent) -Parent
        $fldImage.Text = $App.ImagePath
    }
    $ToolTip.SetToolTip($fldImage.Box, $file)
    $lblInfo.Text = T 'stScan'
    Set-Busy $true
    Start-Worker $WorkerScan @{ ImagePath = $App.ImagePath; IsIso = $App.IsIso } $OnScanDone
}

$OnScanDone = {
    Set-Busy $false
    $bar.Value = 0
    if ($sync.Result -eq 'ok') {
        $sc = $sync.Scan
        $App.Scan = $sc
        $lbl = ($sc.Label -replace '[^\w\-\. ]', '').Trim()
        if (-not $lbl) { $lbl = 'WINDOWS' }
        $fldLabel.Text = $lbl
        if ($sc.Arch -eq 'arm64') { $segScheme.SelectedIndex = 1 }
        Write-Log (T 'logImage' $App.ImagePath $sc.Kind $sc.Label $sc.Editions.Count $sc.Arch $sc.Version)
        foreach ($ed in $sc.Editions) { Write-Log ('  [{0}] {1} ({2})' -f $ed.Index, $ed.Name, (Format-Size $ed.Size)) }
        Update-ImageInfo
        Set-Status (T 'scanOk' ([IO.Path]::GetFileName($App.ImagePath))) ([W10SD.Theme]::Ok)
        Show-Idle
    } else {
        $App.Scan = $null; $App.ImagePath = $null
        Update-ImageInfo
        Set-Status (T 'stFailed') ([W10SD.Theme]::Danger)
        [void](Show-Msg ([string]$sync.Error) 'error')
    }
    Update-Rules
    if ($App.CloseAfter) { $Form.Close() }
}

function Start-Create {
    if ($App.Busy) { return }
    $sc = $App.Scan
    if (-not $sc) { [void](Show-Msg (T 'errNoImage') 'error'); return }
    $di = $dropDevice.SelectedIndex
    if ($di -lt 0 -or $di -ge $App.Devices.Count) { [void](Show-Msg (T 'errNoDevice') 'error'); return }
    $dev  = $App.Devices[$di]
    $mode = Get-Mode
    $layout = Get-EffectiveLayout

    # never write to the disk that holds the source image
    try {
        $q = [IO.Path]::GetPathRoot($App.ImagePath).TrimEnd('\')
        if ($q -match '^[A-Za-z]:$') {
            $pn = (Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber
            if ($pn -eq $dev.Number) { [void](Show-Msg (T 'errSameDisk') 'error'); return }
        }
    } catch {}

    if ($mode -eq 'wtg' -and $sc.Kind -eq 'winpe') { [void](Show-Msg (T 'errWtgNeedsWin') 'error'); return }
    if ($mode -eq 'setup' -and $sc.Kind -eq 'wimonly') { [void](Show-Msg (T 'errNeedsBoot') 'error'); return }
    if ($layout -eq 'dual' -and -not (Test-DualPossible)) { [void](Show-Msg (T 'errFat32Big') 'error'); return }

    $ed = $null
    if ($sc.Editions.Count) { $ed = $sc.Editions[0] }
    if ($mode -eq 'wtg') {
        if ($sc.Editions.Count -gt 1) { $ed = Show-EditionDialog; if (-not $ed) { return } }
        if ($dev.Removable -and (Show-Msg (T 'wtgRemovable') 'warn' 'YesNo') -ne 'Yes') { return }
    }

    $ux = $null
    if ($sc.Kind -ne 'winpe') {
        $ux = Show-UXDialog $mode $sc.Build
        if (-not $ux) { return }
    }

    if ((Show-Msg (T 'warnErase' (Get-EraseText $dev)) 'warn' 'OKCancel' (T 'btnContinue')) -ne 'OK') { return }

    $fs = 'NTFS'; if ($segFS.SelectedIndex -eq 1 -and $mode -ne 'wtg') { $fs = 'exFAT' }
    $label = $fldLabel.Text.Trim()
    if (-not $label) { if ($mode -eq 'wtg') { $label = 'WTG' } else { $label = 'WINSETUP' } }
    $maxLen = 32; if ($fs -eq 'exFAT') { $maxLen = 15 }
    if ($label.Length -gt $maxLen) { $label = $label.Substring(0, $maxLen) }

    $xml = $null; $off = $null; $custom = $null
    if ($ux) {
        if ($ux.Custom) { $custom = $ux.CustomPath } else { $xml = New-UnattendXml $ux $sc.Arch $mode }
        if ($mode -eq 'wtg' -and $ux.San) { $off = New-SanPolicyXml $sc.Arch }
    }

    $scheme = 'MBR'; if ($segScheme.SelectedIndex -eq 1) { $scheme = 'GPT' }
    $prm = @{
        Disk = $dev.Number; Layout = $layout; Kind = $sc.Kind; Scheme = $scheme; FS = $fs
        Cluster = $ClusterVals[[math]::Max(0, $dropCluster.SelectedIndex)]; Label = $label; Quick = $tgQuick.Checked
        ImagePath = $App.ImagePath; IsIso = $App.IsIso; InstallRel = $sc.InstallRel
        Index = 0; ImageSize = 0
        UnattendXml = $xml; OfflineXml = $off; CustomXml = $custom
        AutoCmd = [bool]($ux -and $mode -eq 'setup' -and $ux.Req); AutoCmdB64 = $AutoCmdB64
        BootWimBypass = [bool]($ux -and $mode -eq 'setup' -and $ux.Req)
        UefiB64 = $UefiNtfsB64; UefiSha = $UefiNtfsSha256
    }
    if ($ed) { $prm.Index = $ed.Index; $prm.ImageSize = $ed.Size }

    $opts = @()
    if ($ux) {
        $opts = @(foreach ($k in 'Req', 'MSA', 'Local', 'Regional', 'Privacy', 'BitLocker', 'San', 'Custom') { if ($ux[$k]) { $k } })
        if ($ux.Local) { $opts = $opts -replace '^Local$', ('Local(' + $ux.LocalName + ')') }
    }
    if (-not $opts.Count) { $opts = @(T 'logNone') }
    $layName = @{ dual = (T 'layDual'); uefintfs = (T 'layUefi'); wtg = (T 'modeWTG') }[$layout]
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logDev' $dev.Display)
    Write-Log (T 'logMode' $segMode.SelectedIndex $layName $scheme $fs $dropCluster.SelectedText $label $prm.Quick)
    if ($mode -eq 'wtg' -and $ed) { Write-Log (T 'logEdition' $ed.Name $ed.Index) }
    Write-Log (T 'logUx' ($opts -join ', '))

    Set-Busy $true
    Set-Status (T 'stPrepare')
    Start-Worker $WorkerProcess $prm $OnProcessDone
}

$OnProcessDone = {
    $elapsed = ((Get-Date) - $App.JobStart).ToString('hh\:mm\:ss')
    Set-Busy $false
    $lblDetail.Text = ''
    switch ($sync.Result) {
        'ok' {
            $bar.Value = 100
            Write-Log (T 'logDone' $elapsed)
            [System.Media.SystemSounds]::Asterisk.Play()
            Refresh-Devices -KeepStatus
            Set-Status (T 'stDone') ([W10SD.Theme]::Ok)
            $lblTime.Text = $elapsed
        }
        'cancel' {
            $bar.Value = 0
            Refresh-Devices -KeepStatus
            Set-Status (T 'stCancelled') ([W10SD.Theme]::Warn)
        }
        default {
            $bar.Error = $true
            Refresh-Devices -KeepStatus
            Set-Status (T 'stFailed') ([W10SD.Theme]::Danger)
            $lblDetail.Text = [string]$sync.Error
            [void](Show-Msg ([string]$sync.Error) 'error')
        }
    }
    if ($App.CloseAfter) { $Form.Close() }
}
#endregion

#region ---------------------------------------------------------------- Timers and events
$JobTimer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 100 }
$JobTimer.Add_Tick({
    Read-LogQueue
    $pct = [double]$sync.Percent
    if ($pct -lt 0) { $bar.Marquee = $true }
    else { $bar.Marquee = $false; $bar.Value = $pct }
    if ($sync.Status -and -not $sync.Cancel) { Set-Status $sync.Status }
    if (-not $sync.Cancel) { $lblDetail.Text = [string]$sync.Detail }
    $t = ((Get-Date) - $App.JobStart).ToString('hh\:mm\:ss')
    if ($pct -ge 0) { $t = ('{0:N1}%   {1}' -f $pct, $t) }
    $lblTime.Text = $t
    if ($sync.Done) {
        $JobTimer.Stop()
        $w = $App.Worker
        try { [void]$w.PS.EndInvoke($w.Handle) } catch { Write-Log $_.Exception.Message }
        foreach ($er in $w.PS.Streams.Error) { Write-Log ('PS: ' + $er) }
        $w.PS.Dispose(); $w.RS.Close(); $w.RS.Dispose()
        $App.Worker = $null
        Read-LogQueue
        & $App.OnDone
    }
})

$DevTimer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 700 }
$DevTimer.Add_Tick({
    $ev = @(Get-Event -SourceIdentifier 'W10SDDevChange' -ErrorAction SilentlyContinue)
    if ($ev.Count) { $ev | Remove-Event -ErrorAction SilentlyContinue; $App.DevPending = Get-Date }
    if ($App.DevPending -and -not $App.Busy -and ((Get-Date) - $App.DevPending).TotalMilliseconds -gt 1500) {
        $App.DevPending = $null
        Refresh-Devices
    }
})

$btnBrowse.Add_Click({ Select-Image })
$btnRefresh.Add_Click({ Refresh-Devices })
$dropDevice.add_Changed({ Update-DeviceInfo; Update-Rules })
$tgHDD.add_CheckedChanged({ Set-Setting 'ListHDD' ([int]$tgHDD.Checked); if ($Form.IsHandleCreated) { Refresh-Devices } })
$tgVHD.add_CheckedChanged({ Set-Setting 'ListVHD' ([int]$tgVHD.Checked); if ($Form.IsHandleCreated) { Refresh-Devices } })
$segMode.add_Changed({ Update-Rules })
$segLayout.add_Changed({ Update-Rules })
$btnStart.Add_Click({ Start-Create })
$btnClose.Add_Click({ if ($App.Busy) { [void](Request-Cancel) } else { $Form.Close() } })
$btnLang.Add_Click({ $LangMenu.Show($btnLang, (New-Object System.Drawing.Point(0, ($btnLang.Height + (P 2))))) })
$btnAbout.Add_Click({ Show-About })
$btnLog.Add_Click({
    if ($LogForm.Visible) { $LogForm.Hide(); return }
    if (-not $App.LogShown) {
        $wa = [System.Windows.Forms.Screen]::FromControl($Form).WorkingArea
        $x = [math]::Min($Form.Right + 6, $wa.Right - $LogForm.Width)
        $LogForm.Location = New-Object System.Drawing.Point($x, $Form.Top)
        $App.LogShown = $true
    }
    $LogForm.Show()
    $LogBox.SelectionStart = $LogBox.TextLength; $LogBox.ScrollToCaret()
})

$Form.Add_FormClosing({
    param($o, $e)
    if ($App.Busy) {
        $e.Cancel = $true
        if (Request-Cancel) { $App.CloseAfter = $true }
        return
    }
    $DevTimer.Stop(); $JobTimer.Stop()
    try { Unregister-Event -SourceIdentifier 'W10SDDevChange' -ErrorAction SilentlyContinue } catch {}
})
#endregion

#region ---------------------------------------------------------------- Start
Apply-Language
Refresh-Devices

try {
    Register-WmiEvent -Query 'SELECT * FROM Win32_DeviceChangeEvent WHERE EventType = 2 OR EventType = 3' -SourceIdentifier 'W10SDDevChange' -ErrorAction Stop | Out-Null
} catch {}
$DevTimer.Start()

Write-Log (T 'logStart' $AppName $AppVersion ([Environment]::OSVersion.Version))

[void]$Form.ShowDialog()
$Form.Dispose()
#endregion
