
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
$AppVersion = '2.1'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Turkish and Azerbaijani casing (I <-> ı, İ <-> i) breaks case-insensitive -match / -like with ASCII patterns:
# under tr-TR 'EFI' -match 'efi' is false. The user's number and date formats are kept, with invariant casing.
# Set before any function runs (patterns are built when a function is first called); worker runspaces inherit it.
try {
    $uc = [Threading.Thread]::CurrentThread.CurrentCulture
    if ($uc.TextInfo.ToLower('I') -ne 'i') {
        $ic = [Globalization.CultureInfo]::InvariantCulture.Clone()
        $ic.NumberFormat = $uc.NumberFormat.Clone()
        try { $ic.DateTimeFormat = $uc.DateTimeFormat.Clone() } catch {}
        [Threading.Thread]::CurrentThread.CurrentCulture = $ic
        [Globalization.CultureInfo]::DefaultThreadCurrentCulture = $ic
    }
} catch {}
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
    Extras     = @()          # extra WinPE ISOs for the boot menu (Get-XpInfo results)
    XpDefault  = $null        # path of the extra ISO that boots by default ($null: the main image)
    XpTimeout  = 30           # boot menu wait in seconds (0: no menu)
    XpMainName = $null        # boot menu name of the main image ($null: Get-XpMainDefault)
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
[W10SD.Theme]::Init(800, 682)
# light or dark colours (the sun / moon button of the main window)
if ([string](Get-Setting 'Theme' 'dark') -eq 'light') { [W10SD.Theme]::SetPalette($true) }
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

# The BCD store the BIOS bootmgr of an image reads, relative to its root ($null: none). Normally \boot\bcd; some
# WinPE builds (Sergei Strelec: \SSTR\BCD, Nasiboot: \Efi\Fonts\BCD) use a patched bootmgr that reads another one.
# Such a store sits next to a copy of the root bootmgr, which backups and other BCD files do not.
$FindBiosBcd = {
    param([string]$Root)
    $Root = $Root.TrimEnd('\')
    if (Test-Path -LiteralPath "$Root\boot\bcd" -PathType Leaf) { return 'boot\bcd' }
    $bm = Get-Item -LiteralPath "$Root\bootmgr" -Force -ErrorAction SilentlyContinue
    if (-not $bm -or $bm.PSIsContainer) { return $null }
    $rel = @(foreach ($f in @(Get-ChildItem -LiteralPath "$Root\" -Recurse -File -Force -Filter 'bcd' -ErrorAction SilentlyContinue)) {
        if ($f.Name -ine 'bcd') { continue }
        $r = $f.FullName.Substring($Root.Length + 1)
        if ($r -match '^efi\\microsoft\\boot\\' -or $r -notmatch '\\') { continue }
        $twin = Get-Item -LiteralPath (Join-Path $f.DirectoryName 'bootmgr') -Force -ErrorAction SilentlyContinue
        if ($twin -and -not $twin.PSIsContainer -and $twin.Length -eq $bm.Length) { $r }
    })
    if ($rel.Count) { return (@($rel | Sort-Object Length))[0] }
    return $null
}
${function:Find-BiosBcd} = $FindBiosBcd

$WorkerCommon = {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference    = 'SilentlyContinue'
    if ($sync.Culture) { [Threading.Thread]::CurrentThread.CurrentCulture = $sync.Culture }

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
            HasBcdBios = [bool](Find-BiosBcd $root); HasBcdUefi = (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd")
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
    $xSrc   = New-Object System.Collections.Generic.List[object]   # mounted extra WinPE ISOs
    $xPlan  = New-Object System.Collections.Generic.List[object]   # their files: File, Side (boot|main), Rel
    $xMenus = New-Object System.Collections.Generic.List[object]   # their boot menu entries
    $xTools = New-Object System.Collections.Generic.List[object]   # their BIOS boot sector tools (DOS programs)

    function Copy-WithProgress($Jobs) {
        $total = 0.0
        foreach ($j in $Jobs) { $total += $j.File.Length }
        if ($total -le 0) { $total = 1 }
        $done = 0.0; $last = -1000; $blocked = 0
        $buf = New-Object byte[] (4MB)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        foreach ($j in $Jobs) {
            Check-Cancel
            $dir = [IO.Path]::GetDirectoryName($j.Dest)
            if (!(Test-Path -LiteralPath $dir)) { [void][IO.Directory]::CreateDirectory($dir) }
            Log (T 'logCopy' $j.Dest)
            # a file the antivirus does not let us read (ERROR_VIRUS_INFECTED / ERROR_VIRUS_DELETED, e.g. a tool inside
            # a WinPE ISO seen as unwanted software) is left out and logged; the job goes on. Some antivirus programs
            # answer with ERROR_ACCESS_DENIED instead: on a mounted ISO (read-only, no permissions) that can only be
            # them, so there it counts too - elsewhere (e.g. the changed boot.wim in %TEMP%) it stays an error.
            try { $in = [IO.File]::OpenRead($j.File.FullName) }
            catch {
                $av = $false; $denied = $false; $ex = $_.Exception
                while ($ex) {
                    if ($ex.HResult -eq -2147024671 -or $ex.HResult -eq -2147024670) { $av = $true }
                    if ($ex.HResult -eq -2147024891) { $denied = $true }
                    $ex = $ex.InnerException
                }
                if ($denied -and -not $av) {
                    try { $av = ([IO.DriveInfo]([IO.Path]::GetPathRoot($j.File.FullName))).DriveType -eq [IO.DriveType]::CDRom } catch {}
                }
                if (-not $av) { throw }
                Log (T 'logCopyBlocked' $j.File.FullName)
                $blocked++; $done += $j.File.Length
                continue
            }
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
        if ($blocked) { Log (T 'logCopyBlockedSum' $blocked); $sync.DoneText = T 'stDoneBlocked' $blocked; $sync.DoneWarn = $true }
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

    # BIOS boot of an empty drive: Windows wrote the MBR boot code (diskpart convert mbr) and the NTFS/exFAT boot code that
    # loads \bootmgr (Format-Volume); the main partition is the active one. Checked here, so the log tells whether the drive
    # will start bootmgr on BIOS once the user copies it there. GPT drives start on UEFI only.
    function Test-BiosBoot([int]$Disk, $Part) {
        if ($Prm.Scheme -ne 'MBR') { Log (T 'logBiosGpt'); return }
        try {
            $mbr = [W10SD.RawDisk]::Read($Disk, 0, 512)
            $code = $false; for ($i = 0; $i -lt 440; $i++) { if ($mbr[$i] -ne 0) { $code = $true; break } }
            $off = [long](Get-Partition -DiskNumber $Disk -PartitionNumber $Part.PartitionNumber).Offset
            $active = $false
            for ($k = 0; $k -lt 4; $k++) {
                $e = 0x1BE + 16 * $k
                if ([long][BitConverter]::ToUInt32($mbr, $e + 8) * 512 -eq $off) { $active = $mbr[$e] -eq 0x80 }
            }
            $vbr = [W10SD.RawDisk]::Read($Disk, $off, 8192)
            $a = [Text.Encoding]::ASCII.GetString($vbr); $u = [Text.Encoding]::Unicode.GetString($vbr) + [Text.Encoding]::Unicode.GetString($vbr, 1, $vbr.Length - 1)
            $pbr = ($a.Contains('BOOTMGR') -or $u.Contains('BOOTMGR'))
            if ($code -and $active -and $pbr) { Log (T 'logBiosOk' $Prm.FS) }
            else {
                $miss = @(); if (-not $code) { $miss += 'MBR' }; if (-not $active) { $miss += 'active' }; if (-not $pbr) { $miss += "$($Prm.FS) boot code" }
                Log (T 'logBiosNone' ($miss -join ', '))
                $sync.DoneWarn = $true
            }
        } catch { Log (T 'logBiosNone' $_.Exception.Message) }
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
    # With $Tag (a Windows Setup ISO added as an extra): Setup is started through X:\sources\wbs_setup.cmd, which looks
    # for \sources\<Tag>\sources\<Inst> on every drive and runs the setup.exe in that folder (a copy of the ISO's sources
    # folder): so several Windows Setup ISOs can be on one drive, each one installing its own install.wim/esd.
    $BootWim = @{ Dir = $null; Mount = $null; Mounted = $false; Hive = $null; Keep = (New-Object System.Collections.Generic.List[string]) }
    function Edit-BootWim([string]$Wim, [bool]$Bypass = $true, [string]$Tag = '', [string]$Inst = '') {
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
            if ($Bypass) {
                foreach ($v in 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck') {
                    $r = Invoke-Native "$env:windir\System32\reg.exe" "add $($BootWim.Hive)\Setup\LabConfig /v $v /t REG_DWORD /d 1 /f"
                    if ($r.Code -ne 0) { throw $r.Out.Trim() }
                }
            }
            if ($Tag) {
                $setup = 'X:\sources\setup.exe'
                $r = Invoke-Native "$env:windir\System32\reg.exe" "query $($BootWim.Hive)\Setup /v CmdLine"
                if ($r.Code -eq 0 -and $r.Out -match '(?m)CmdLine\s+REG_\w+\s+(\S.*?)\s*$') { $setup = $Matches[1] }
                if ($setup -match 'wbs_setup\.cmd') { $setup = 'X:\sources\setup.exe' }
                # the ISO's whole sources folder is in \sources\<Tag>\sources\: Setup started from there takes the
                # install image next to it (as when Setup is run from a network share)
                $want = "\sources\$Tag\sources\$Inst"
                $cmd = @(
                    '@echo off'
                    'rem WinBoot Studio: runs the Setup of this image from its own folder'
                    'setlocal'
                    'set "WBSD="'
                    'for /l %%n in (1,1,20) do ('
                    "    for %%d in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do if not defined WBSD if exist `"%%d:$want`" set `"WBSD=%%d:\sources\$Tag\sources`""
                    '    if defined WBSD goto run'
                    '    ping -n 2 127.0.0.1 >nul'
                    ')'
                    "echo WinBoot Studio: $want was not found on any drive."
                    'pause'
                    $setup
                    'exit /b'
                    ':run'
                    'cd /d "%WBSD%"'
                    '"%WBSD%\setup.exe"'
                ) -join "`r`n"
                [void][IO.Directory]::CreateDirectory("$($BootWim.Mount)\sources")
                [IO.File]::WriteAllText("$($BootWim.Mount)\sources\wbs_setup.cmd", $cmd + "`r`n", [Text.Encoding]::ASCII)
                $r = Invoke-Native "$env:windir\System32\reg.exe" "add $($BootWim.Hive)\Setup /v CmdLine /t REG_SZ /d `"cmd.exe /c X:\sources\wbs_setup.cmd`" /f"
                if ($r.Code -ne 0) { throw $r.Out.Trim() }
            }
            Close-BootWimHive
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Unmount-Image /MountDir:`"$($BootWim.Mount)`" /Commit"
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errDism' $r.Code) }
            $BootWim.Mounted = $false
            if ($Bypass) { Log (T 'logBootWim' $idx) }
            if ($Tag) { Log (T 'logBootWimSetup' $idx $want) }
            # the copy stays until the job ends (it is copied to the drive later); a next call gets a folder of its own
            $BootWim.Keep.Add($BootWim.Dir); $BootWim.Dir = $null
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
    function Close-BootWim([switch]$All) {
        try { Close-BootWimHive } catch { Log $_.Exception.Message }
        if ($BootWim.Mounted) {
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Unmount-Image /MountDir:`"$($BootWim.Mount)`" /Discard"
            if ($r.Code -ne 0) { Log $r.Out } else { $BootWim.Mounted = $false }
        }
        if ($BootWim.Dir -and -not $BootWim.Mounted) { Remove-Item -LiteralPath $BootWim.Dir -Recurse -Force -ErrorAction SilentlyContinue; $BootWim.Dir = $null }
        if ($All) {
            foreach ($d in $BootWim.Keep) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
            $BootWim.Keep.Clear()
        }
    }

    # \WinBoot\WinBoot.id on the main partition: written as the very last step, so only a drive whose preparation
    # finished has it. "USB -> ISO" works only with such a drive. The CD boot images (El Torito) of the source ISO are
    # kept next to it (bios.img, uefi.img), as many WinPE ISOs have no etfsboot.com / efisys.bin among their files.
    function Write-WbsId([string]$Main, $BootPart, $MainPart, [string]$Layout, [string]$Kind) {
        try {
            $dir = Join-Path $Main 'WinBoot'
            if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
            $di = [IO.Directory]::CreateDirectory($dir)
            $dk = Get-Disk -Number ([int]$Prm.Disk)
            $did = '{0:X8}' -f [uint32]$dk.Signature
            if ([string]$dk.PartitionStyle -eq 'GPT') { $did = ([string]$dk.Guid).Trim('{}').ToUpperInvariant() }
            $mode = 'winpe'
            if ($Layout -eq 'wtg') { $mode = 'wtg' } elseif ($Kind -eq 'windows') { $mode = 'setup' }
            $bootOff = ''
            if ($Layout -eq 'dual' -and $BootPart) { $bootOff = [string](Get-Partition -DiskNumber $dk.Number -PartitionNumber $BootPart.PartitionNumber).Offset }
            $mainOff = [string](Get-Partition -DiskNumber $dk.Number -PartitionNumber $MainPart.PartitionNumber).Offset
            $extras = @(@($Prm.Extras) | Where-Object { $_ } | ForEach-Object { ([string]$_.Name).Replace(';', ',') })
            $lines = New-Object System.Collections.Generic.List[string]
            $lines.Add('[WinBoot]')
            $lines.Add("Version=$($Prm.AppVersion)")
            $lines.Add(('Created={0:yyyy-MM-dd HH:mm}' -f (Get-Date)))
            $lines.Add("Mode=$mode")
            $lines.Add("Layout=$Layout")
            $lines.Add("Disk=$did")
            $lines.Add("BootOffset=$bootOff")
            $lines.Add("MainOffset=$mainOff")
            $lines.Add("Label=$($Prm.Label)")
            $lines.Add('Image=' + [IO.Path]::GetFileName([string]$Prm.ImagePath))
            $lines.Add('Extras=' + ($extras -join '; '))
            if ($Prm.IsIso -and $mode -ne 'wtg') {
                foreach ($b in @([W10SD.Iso]::ReadBootImages([string]$Prm.ImagePath))) {
                    $n = 'bios'; if ($b.Platform -eq 0xEF) { $n = 'uefi' }
                    [IO.File]::WriteAllBytes((Join-Path $dir "$n.img"), $b.Data)
                    $lines.Add("$($n)Media=$($b.Media)")
                }
            }
            [IO.File]::WriteAllLines((Join-Path $dir 'WinBoot.id'), $lines, (New-Object System.Text.UTF8Encoding $false))
            $di.Attributes = [IO.FileAttributes]'Directory, Hidden, System'
            Log (T 'logWritten' (Join-Path $dir 'WinBoot.id'))
        } catch { Log (T 'logWbsIdFail' $_.Exception.Message) }
    }

    # Extra WinPE ISOs: one boot menu entry per WIM, added to one BCD store (\boot\bcd = BIOS, \efi\microsoft\boot\bcd = UEFI).
    # Each entry is a copy of the main image's {default} entry (so it keeps the right loader settings for that store),
    # pointed at the extra WIM through the main image's ramdisk options (\boot\boot.sdi).
    function Add-ExtraMenus([string]$Bcd, $Menus, [string]$Fw, [int]$Timeout, [string]$MainName, $Tools) {
        $exe = "$env:windir\System32\bcdedit.exe"
        $st = "/store `"$Bcd`""
        # the main image's entry gets its menu name, unless the image has a menu of its own with several entries
        # (e.g. Sergei Strelec): renaming one of them would only confuse
        $mainLabel = T 'xpDefMain'
        $MainName = ([string]$MainName).Replace('"', '').Trim()
        # the menu entries of the store
        $order = New-Object System.Collections.Generic.List[string]
        $r = Invoke-Native $exe "$st /enum {bootmgr} /v"
        $in = $false
        foreach ($l in ([string]$r.Out -split "`r?`n")) {
            if ($l -match '^displayorder\s+(\{[^}]+\})') { $in = $true; $order.Add($Matches[1]); continue }
            if ($in) { if ($l -match '^\s+(\{[^}]+\})') { $order.Add($Matches[1]) } else { break } }
        }
        # the entry new ones are copied from: {default}, or (some stores have no valid default, e.g. Nasiboot's UEFI one)
        # the first OS loader of the menu; with none, new entries are made from scratch
        $tpl = $null
        $r = Invoke-Native $exe "$st /enum {default} /v"
        if ($r.Code -eq 0 -and $r.Out -match '(?m)^osdevice\s') { $tpl = '{default}' }
        else {
            foreach ($g in $order) {
                $q = Invoke-Native $exe "$st /enum $g /v"
                if ($q.Code -eq 0 -and $q.Out -match '(?m)^osdevice\s') { $tpl = $g; $r = $q; break }
            }
        }
        $tplOut = [string]$r.Out
        if ($MainName -and $tpl) {
            if ($order.Count -gt 1) {
                Log (T 'logXpMainKept' $Fw.ToUpperInvariant() $order.Count)
                if ($tplOut -match '(?m)^description\s+(.+?)\s*$') { $mainLabel = $Matches[1] }
            }
            else {
                $r = Invoke-Native $exe "$st /set $tpl description `"$MainName`""
                if ($r.Code -eq 0) { $mainLabel = $MainName; Log (T 'logXpMainName' $Fw.ToUpperInvariant() $MainName) } else { Log $r.Out }
            }
        }
        $r = [pscustomobject]@{ Out = $tplOut }
        $opt = $null
        if ($r.Out -match 'ramdisk=\[[^\]]*\][^,\r\n]*,(\{[0-9a-fA-F-]{36}\})') { $opt = $Matches[1] }
        if (-not $opt -and @($Menus).Count) {
            [void](Invoke-Native $exe "$st /create {ramdiskoptions}")
            [void](Invoke-Native $exe "$st /set {ramdiskoptions} ramdisksdidevice boot")
            [void](Invoke-Native $exe "$st /set {ramdiskoptions} ramdisksdipath \boot\boot.sdi")
            $opt = '{ramdiskoptions}'
        }
        $defId = $null; $defName = $null
        foreach ($m in $Menus) {
            Check-Cancel
            if ($tpl) { $r = Invoke-Native $exe "$st /copy $tpl /d `"$($m.Menu)`"" }
            else { $r = Invoke-Native $exe "$st /create /d `"$($m.Menu)`" /application osloader" }
            $id = [regex]::Match($r.Out, '\{[0-9a-fA-F-]{36}\}').Value
            if ($r.Code -ne 0 -or -not $id) { Log $r.Out; throw (T 'errXpBcd' $m.Menu) }
            $dev = "ramdisk=[boot]\$($m.Wim),$opt"
            $sets = @("device $dev", "osdevice $dev", 'bootmenupolicy Legacy')
            if (-not $tpl) { $sets += 'winpe yes', 'detecthal yes' }
            if ($m.Path)    { $sets += "path $($m.Path)" }
            if ($m.SysRoot) { $sets += "systemroot $($m.SysRoot)" }
            foreach ($s in $sets) {
                $r = Invoke-Native $exe "$st /set $id $s"
                if ($r.Code -ne 0) { Log $r.Out; throw (T 'errXpBcd' $m.Menu) }
            }
            foreach ($o in @($m.Opts)) {
                if (-not $o -or $o.Name -notmatch '^\w+$') { continue }
                $v = ([string]$o.Value).Replace('"', '')
                $r = Invoke-Native $exe "$st /set $id $($o.Name) `"$v`""
                if ($r.Code -ne 0) { Log "$($m.Menu): $($o.Name) $v - $($r.Out)" }
            }
            $r = Invoke-Native $exe "$st /displayorder $id /addlast"
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errXpBcd' $m.Menu) }
            Log (T 'logXp' $m.Menu $m.Wim $Fw.ToUpperInvariant())
            if ($m.Def -and -not $defId) { $defId = $id; $defName = $m.Menu }
        }
        # boot sector tools (BIOS only): made new, their start file on the partition bootmgr runs from.
        # A tool that cannot be added is logged and left out; it never stops the job.
        foreach ($t in @($Tools)) {
            if (-not $t) { continue }
            Check-Cancel
            $nm = ([string]$t.Menu).Replace('"', '').Trim(); if (-not $nm) { $nm = [IO.Path]::GetFileNameWithoutExtension($t.Path) }
            $r = Invoke-Native $exe "$st /create /d `"$nm`" /application bootsector"
            $id = [regex]::Match($r.Out, '\{[0-9a-fA-F-]{36}\}').Value
            if ($r.Code -ne 0 -or -not $id) { Log $r.Out; continue }
            $list = '/displayorder'; if ($t.InTools) { $list = '/toolsdisplayorder' }
            $bad = $false
            foreach ($a in "/set $id device boot", "/set $id path `"\$($t.Path)`"", "$list $id /addlast") {
                $r = Invoke-Native $exe "$st $a"
                if ($r.Code -ne 0) { Log $r.Out; $bad = $true; break }
            }
            if ($bad) { [void](Invoke-Native $exe "$st /delete $id /cleanup"); continue }
            Log (T 'logXpTool' $nm $t.Path)
        }
        # text menu (works the same on BIOS and UEFI); the main entry gets it before another one may become the default.
        # A wait of 0 boots the default entry at once, without a menu.
        if ($Timeout -lt 0 -or $Timeout -gt 999) { $Timeout = 30 }
        $show = 'yes'; if ($Timeout -eq 0) { $show = 'no' }
        $acts = @()
        if ($tpl) { $acts += "/set $tpl bootmenupolicy Legacy" }
        if ($defId) { $acts += "/default $defId" }
        elseif ($tpl -and $tpl -ne '{default}') { $acts += "/default $tpl" }   # repairs a store whose default was not valid
        $acts += "/set {bootmgr} displaybootmenu $show", "/timeout $Timeout"
        foreach ($a in $acts) {
            $r = Invoke-Native $exe "$st $a"
            if ($r.Code -ne 0) { Log $r.Out; if ($a -like '/default *') { $defName = $null } }
        }
        if (-not $defName) { $defName = $mainLabel }
        Log (T 'logXpBoot' $Fw.ToUpperInvariant() $defName $Timeout)
    }

    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stPrepare')
        $layout = $Prm.Layout            # dual | uefintfs | wtg
        $kind   = $Prm.Kind              # windows | winpe | wimonly | empty
        # empty: UEFI:NTFS layout with nothing copied; the user fills the NTFS partition later
        $root = $null; $rootLen = 0
        if ($kind -ne 'empty') {
            $src  = Mount-Source $Prm.ImagePath $Prm.IsIso
            $root = $src.Root
            $rootLen = $root.TrimEnd('\').Length + 1
        }
        $diskSize = [double](Get-Disk -Number $D).Size

        # --- what goes where, and how much room it needs
        $all = @(); $fatFiles = @(); $mainFiles = @(); $fatSize = [uint64]0
        if ($kind -eq 'empty') {
            Log (T 'logEmpty')
            $need = 256MB
        } elseif ($layout -eq 'wtg') {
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

            # --- extra WinPE ISOs: WIMs keep their path (renamed to sources\wbs_peN.wim only on a clash), their other
            #     files are copied next to the main image (a file that is already there is kept), their own boot files
            #     are not needed
            if ($Prm.Extras -and @($Prm.Extras).Count) {
                Set-Step (T 'stXpPrepare')
                $wimSide = 'main'; $fileSide = 'main'
                if ($layout -eq 'dual') { $wimSide = 'boot'; if ($kind -ne 'windows') { $fileSide = 'boot' } }
                $biosRel = Find-BiosBcd $root
                if ($biosRel -and $biosRel -ne 'boot\bcd') { Log "BIOS BCD: \$biosRel" }
                $hasBcd = @{ bios = [bool]$biosRel; uefi = (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd") }
                $taken = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                foreach ($f in $all) { [void]$taken.Add($f.FullName.Substring($rootLen)) }
                $n = 0
                foreach ($x in $Prm.Extras) {
                    Check-Cancel
                    $ents = @(foreach ($e in $x.Entries) {
                        $why = $null
                        if (-not $hasBcd[$e.Fw]) { $why = T 'logXpNoMenu' }
                        elseif ($e.Fw -eq 'uefi' -and $e.Arch -ne $Prm.Arch) { $why = T 'logXpArch' $e.Arch $Prm.Arch }
                        elseif ($e.Fw -eq 'bios' -and $e.Arch -notin 'x86', 'amd64') { $why = T 'logXpArch' $e.Arch 'x86/amd64' }
                        if ($why) { Log (T 'logXpSkip' $e.Menu $e.Fw.ToUpperInvariant() $why); continue }
                        $e
                    })
                    # boot sector tools only run from the BIOS menu
                    $tls = @(@($x.Tools) | Where-Object { $_ })
                    if ($tls.Count -and -not $hasBcd.bios) { Log (T 'logXpSkip' (T 'logXpToolsName' $x.Name $tls.Count) 'BIOS' (T 'logXpNoMenu')); $tls = @() }
                    if (-not $ents.Count -and -not $tls.Count) { continue }
                    $toolRel = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                    # only the standard boot manager (\boot\bcd) surely shows a tools menu; patched ones (e.g. Nasiboot's)
                    # may hide it, so there every tool goes to the main menu
                    $toolsMenu = $biosRel -eq 'boot\bcd'
                    if ($tls.Count -and -not $toolsMenu) { Log (T 'logXpToolsMain' $x.Name "\$biosRel") }
                    foreach ($t in $tls) {
                        [void]$toolRel.Add($t.Path)
                        $inT = [bool]$t.InTools -and $toolsMenu
                        $nm = $t.Desc; if (-not $inT) { $nm = "$($x.Name) - $($t.Desc)" }
                        $xTools.Add([pscustomobject]@{ Menu = $nm; Path = $t.Path; InTools = $inT })
                    }
                    $xs = Mount-Source $x.Path $true
                    $xSrc.Add($xs)
                    $xr = $xs.Root.TrimEnd('\'); $xLen = $xr.Length + 1
                    $wimMap = @{}
                    # a Windows Setup ISO: its sources folder (with install.wim/esd) goes to a folder of its own
                    # (\sources\wbs_<id>\sources\) and its boot.wim starts the Setup in that folder (several Windows Setup ISOs, and a main one, can share the drive);
                    # the Windows 11 requirement bypass goes into the same boot.wim, like for a main Windows image
                    $xBootNew = $null; $xInstRel = $null
                    if ($x.IsWin) {
                        $instName = $null
                        foreach ($nm in 'install.wim', 'install.esd') { if (Test-Path -LiteralPath "$xr\sources\$nm") { $instName = $nm; break } }
                        $tag = 'wbs_' + [guid]::NewGuid().ToString('N').Substring(0, 8)
                        if ($instName -and (Test-Path -LiteralPath "$xr\sources\boot.wim")) {
                            Set-Step (T 'stBootWim')
                            $xBootNew = Edit-BootWim "$xr\sources\boot.wim" ([bool]$Prm.BootWimBypass) $tag $instName
                            Check-Cancel
                            Set-Step (T 'stXpPrepare')
                        }
                        if ($xBootNew) { $xInstRel = "sources\$tag\sources\$instName" }
                        elseif ($instName -and -not $taken.Contains('sources\install.wim') -and -not $taken.Contains('sources\install.esd')) {
                            # boot.wim could not be changed, but no other Setup is on the drive: the usual place still works
                            $xInstRel = "sources\$instName"
                        }
                        else { throw (T 'errXpWinSetup' $x.Name) }
                        Log (T 'logXpWinInst' $x.Name "\$xInstRel")
                    }
                    foreach ($e in $ents) {
                        $key = $e.Wim.ToLowerInvariant()
                        if (-not $wimMap.ContainsKey($key)) {
                            # a WIM keeps its own path, so the ISO's own menus (its BCD, Grub4Dos) still find it; it is
                            # renamed only when that path is already used, or has characters a bcdedit device can not take
                            $rel = $e.Wim.TrimStart('\')
                            if ($rel -cnotmatch '^[A-Za-z0-9_.\\-]+\.wim$' -or $taken.Contains($rel)) {
                                do { $n++; $rel = "sources\wbs_pe$n.wim" } while ($taken.Contains($rel))
                            }
                            [void]$taken.Add($rel)
                            $wimMap[$key] = $rel
                            $wf = Get-Item -LiteralPath "$xr\$($e.Wim)" -Force
                            if ($xBootNew -and $e.Wim.TrimStart('\') -ieq 'sources\boot.wim') { $wf = $xBootNew }
                            $xPlan.Add([pscustomobject]@{ File = $wf; Side = $wimSide; Rel = $rel })
                        }
                        $xMenus.Add([pscustomobject]@{ Fw = $e.Fw; Menu = $e.Menu; Wim = $wimMap[$key]; Path = $e.Path; SysRoot = $e.SysRoot; Def = [bool]$x.IsDefault; Opts = @($e.Opts) })
                    }
                    # WIMs of the entries that were not chosen are left out
                    $allWim = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                    foreach ($w in @($x.AllWims)) { if ($w) { [void]$allWim.Add(([string]$w).TrimStart('\')) } }
                    $skip = 0
                    foreach ($f in @(Get-ChildItem -LiteralPath "$xr\" -Recurse -File -Force)) {
                        $rel = $f.FullName.Substring($xLen)
                        if ($wimMap.ContainsKey($rel.ToLowerInvariant()) -or $allWim.Contains($rel)) { continue }
                        $side = $fileSide
                        # bootmgr reads a tool's start file from its own partition ("device boot")
                        if ($toolRel.Contains($rel)) { $side = $wimSide }
                        # install.wim/esd of a Windows Setup ISO is often over 4 GB: never on the FAT32 partition
                        if ($x.IsWin -and $rel -match '^sources\\install\.(wim|esd)$') { $side = 'main'; $rel = $xInstRel }
                        # with its own Setup folder, the whole sources folder goes there: Setup runs from it
                        elseif ($xBootNew -and $rel -match '^sources\\') { $side = 'main'; $rel = "sources\$tag\$rel" }
                        # only the ISO's own boot files are left out; other folders under efi\ (tools, drivers) are copied
                        if ($rel -match '^(boot|efi\\boot|efi\\microsoft\\boot)\\' -or $rel -match '^bootmgr(\.efi)?$') {
                            if ($rel -ne 'boot\boot.sdi' -or $taken.Contains($rel)) { continue }
                            $side = $wimSide
                        }
                        if (-not $taken.Add($rel)) { $skip++; continue }
                        $xPlan.Add([pscustomobject]@{ File = $f; Side = $side; Rel = $rel })
                    }
                    if ($skip) { Log (T 'logXpKept' $x.Name $skip) }
                }
            }
            $xBoot = @($xPlan | Where-Object { $_.Side -eq 'boot' } | ForEach-Object { $_.File })
            $xMain = [double](@($xPlan | Where-Object { $_.Side -eq 'main' } | ForEach-Object { $_.File }) | Measure-Object -Property Length -Sum).Sum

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
                if (@(@($fatFiles) + $xBoot | Where-Object { $_.Length -ge 4GB }).Count) { throw (T 'errFat32Big') }
                $fatBytes = [double](@($fatFiles) + $xBoot | Measure-Object -Property Length -Sum).Sum
                $fatSize  = [uint64]([math]::Max([double]$minFat, [math]::Ceiling(($fatBytes * 1.08 + 64MB) / 1MB) * 1MB))
                if ($fatSize -gt 32GB) { throw (T 'errFat32Big') }
                $need = $fatSize + [double]($mainFiles | Measure-Object -Property Length -Sum).Sum + $xMain + 256MB
            } else {
                $mainFiles = $all
                $need = [double]($all | Measure-Object -Property Length -Sum).Sum + $xMain + 256MB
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
            elseif ($kind -ne 'windows') { $fatLabel = ($Prm.Label -creplace '[^A-Za-z0-9_\- ]', '').Trim(); if ($fatLabel.Length -gt 11) { $fatLabel = $fatLabel.Substring(0, 11) }; if (-not $fatLabel) { $fatLabel = 'WINPE' } }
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

        if ($kind -eq 'empty') {
            Set-Step (T 'stFinal') 100
            Test-BiosBoot $D $mp
            $sync.DoneText = T 'stDoneEmpty' $main
        } elseif ($layout -ne 'wtg') {
            # --- copy the image
            $jobs = New-Object System.Collections.Generic.List[object]
            foreach ($set in @(@($boot, $fatFiles), @($main, $mainFiles))) {
                foreach ($f in $set[1]) {
                    $from = $f
                    if ($bootWimNew -and $f.FullName -eq $bootWimOrig) { $from = $bootWimNew }
                    $jobs.Add([pscustomobject]@{ File = $from; Dest = (Join-Path $set[0] $f.FullName.Substring($rootLen)) })
                }
            }
            foreach ($p in $xPlan) {
                $to = $main; if ($p.Side -eq 'boot') { $to = $boot }
                $jobs.Add([pscustomobject]@{ File = $p.File; Dest = (Join-Path $to $p.Rel) })
            }
            Set-Step (T 'stCopy') 0
            Copy-WithProgress $jobs

            if ($xMenus.Count -or $xTools.Count) {
                Set-Step (T 'stXpMenu') 100
                $menuRoot = $main; if ($layout -eq 'dual') { $menuRoot = $boot }
                foreach ($fw in 'bios', 'uefi') {
                    $bcd = "$menuRoot\$biosRel"; if ($fw -eq 'uefi') { $bcd = "$menuRoot\efi\microsoft\boot\bcd" }
                    $ms = @($xMenus | Where-Object { $_.Fw -eq $fw })
                    $ts = @(); if ($fw -eq 'bios') { $ts = $xTools.ToArray() }
                    if (($ms.Count -or $ts.Count) -and (Test-Path -LiteralPath $bcd)) {
                        Add-ExtraMenus $bcd $ms $fw ([int]$Prm.XpTimeout) ([string]$Prm.XpMainName) $ts
                    }
                    elseif (Test-Path -LiteralPath $bcd) { Log (T 'logXpNoneFw' $fw.ToUpperInvariant()) }
                }
                Remove-Item "$menuRoot\$biosRel.*", "$menuRoot\efi\microsoft\boot\bcd.*" -Force -ErrorAction SilentlyContinue
            }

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
            }
            # setup options: for a main Windows image, or a Windows Setup ISO added as an extra
            if ($kind -eq 'windows' -or @(@($Prm.Extras) | Where-Object { $_ -and $_.IsWin }).Count) {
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
        # an empty drive gets no \WinBoot\WinBoot.id: its content is the user's, USB -> ISO does not take it
        if ($kind -ne 'empty') { Write-WbsId $main $bp $mp $layout $kind }
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($sync.Proc) { try { if (-not $sync.Proc.HasExited) { $sync.Proc.Kill() } } catch {}; $sync.Proc = $null }
        Close-BootWim -All
        foreach ($xs in $xSrc) { Dismount-Source $xs }
        Dismount-Source $src
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

# USB drive prepared by WinBoot Studio -> bootable ISO (IMAPI2, UDF, BIOS + UEFI). The files of the boot partition come
# first: on a two-partition Windows Setup drive the main partition also holds the untouched boot files of the ISO.
$WorkerIso = {
    $Prm = $sync.Params
    $opened = New-Object System.Collections.Generic.List[object]   # partitions given a drive letter only for this
    $hwStopped = $false
    $out = $null; $done = $false
    $fsi = $null; $res = $null; $st = $null; $bos = $null

    function Format-Bytes([double]$B) {
        if ($B -ge 1GB) { return ('{0:N2} GB' -f ($B / 1GB)) }
        return ('{0:N0} MB' -f ($B / 1MB))
    }

    function Open-Part($P) {
        if ([int]$P.DriveLetter -ne 0) { return "$($P.DriveLetter):" }
        try { Add-PartitionAccessPath -DiskNumber $P.DiskNumber -PartitionNumber $P.PartitionNumber -AssignDriveLetter -ErrorAction Stop } catch {
            # an EFI system partition only takes a letter through diskpart
            Invoke-Diskpart -NoThrow @("select disk $($P.DiskNumber)", "select partition $($P.PartitionNumber)", 'assign', 'exit')
        }
        for ($i = 0; $i -lt 40; $i++) {
            $q = Get-Partition -DiskNumber $P.DiskNumber -PartitionNumber $P.PartitionNumber
            if ([int]$q.DriveLetter -ne 0) {
                $opened.Add($q)
                Log (T 'logIsoOpen' $q.PartitionNumber "$($q.DriveLetter):")
                return "$($q.DriveLetter):"
            }
            Start-Sleep -Milliseconds 250
        }
        throw (T 'errNoLetter')
    }

    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stIsoRead')
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}
        $parts = @(Get-Partition -DiskNumber $D)
        $roots = New-Object System.Collections.Generic.List[string]
        foreach ($off in @($Prm.BootOffset, $Prm.MainOffset)) {
            if (-not $off) { continue }
            $p = $parts | Where-Object { [string]$_.Offset -eq $off } | Select-Object -First 1
            if (-not $p) { throw (T 'errIsoChanged') }
            $roots.Add((Open-Part $p))
        }
        $mainRoot = $roots[$roots.Count - 1]

        # --- the files; the first partition wins when both have the same file
        $map = New-Object 'System.Collections.Generic.Dictionary[string,System.IO.FileInfo]' ([StringComparer]::OrdinalIgnoreCase)
        $dup = 0; $total = 0.0; $big = $false
        foreach ($r in $roots) {
            $len = $r.Length + 1
            foreach ($top in @(Get-ChildItem -LiteralPath "$r\" -Force)) {
                if ($top.Name -in 'System Volume Information', '$RECYCLE.BIN', 'WinBoot') { continue }
                $fl = @($top)
                if ($top.PSIsContainer) { $fl = @(Get-ChildItem -LiteralPath $top.FullName -Recurse -File -Force) }
                foreach ($f in $fl) {
                    Check-Cancel
                    $rel = $f.FullName.Substring($len)
                    if ($map.ContainsKey($rel)) { $dup++; continue }
                    $map[$rel] = $f; $total += $f.Length
                    if ($f.Length -ge 4GB) { $big = $true }
                }
            }
        }
        # no "Press any key to boot from CD or DVD" on BIOS: etfsboot.com asks only when \boot\bootfix.bin is on the disc
        if ($map.ContainsKey('boot\bootfix.bin')) { $total -= $map['boot\bootfix.bin'].Length; [void]$map.Remove('boot\bootfix.bin'); Log (T 'logIsoNoPrompt' 'BIOS' 'boot\bootfix.bin') }
        Log (T 'logIsoFiles' $map.Count ($total / 1GB) $dup)

        # --- CD boot images. UEFI: efisys_noprompt.bin of Windows first (no "Press any key"), else the image of the source
        #     ISO kept by WinBoot Studio, else efisys.bin. BIOS: the kept image, else etfsboot.com.
        $boot = @()
        foreach ($fw in 'bios', 'uefi') {
            $plat = 0; if ($fw -eq 'uefi') { $plat = 0xEF }
            $file = $null; $media = 0
            $kept = Join-Path $mainRoot "WinBoot\$fw.img"
            $np = 'efi\microsoft\boot\efisys_noprompt.bin'
            if ($fw -eq 'uefi' -and $map.ContainsKey($np)) {
                $file = $map[$np].FullName
                Log (T 'logIsoNoPrompt' 'UEFI' $np)
            } elseif (Test-Path -LiteralPath $kept) {
                $file = $kept
                $m = 0; if ([int]::TryParse([string]$Prm.Id["$($fw)Media"], [ref]$m)) { $media = $m }
            } else {
                $cand = @('boot\etfsboot.com'); if ($fw -eq 'uefi') { $cand = @('efi\microsoft\boot\efisys.bin') }
                foreach ($c in $cand) { if ($map.ContainsKey($c)) { $file = $map[$c].FullName; break } }
            }
            if ($file) { $boot += [pscustomobject]@{ Fw = $fw; Plat = $plat; File = $file; Media = $media }; Log (T 'logIsoBoot' $fw.ToUpperInvariant() $file) }
            else { Log (T 'logIsoNoFw' $fw.ToUpperInvariant()) }
        }
        if (-not $boot.Count) { throw (T 'errIsoNoBoot') }

        # --- room for the ISO
        $outDir = [IO.Path]::GetDirectoryName($Prm.Out)
        $need = $total * 1.02 + 64MB
        try {
            $free = [double](New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Prm.Out))).AvailableFreeSpace
            if (Test-Path -LiteralPath $Prm.Out) { $free += (Get-Item -LiteralPath $Prm.Out).Length }
            if ($free -lt $need) { throw (T 'errIsoSpace' $outDir ($need / 1GB) ($free / 1GB)) }
        } catch [System.ArgumentException] {}

        # --- file system image (UDF: files over 4 GB, like the Windows ISOs)
        Set-Step (T 'stIsoBuild')
        $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
        $fsi.FileSystemsToCreate = 4
        $fsi.UDFRevision = 0x102
        $fsi.FreeMediaBlocks = 0
        $vol = ([string]$Prm.Label -creplace '[^A-Za-z0-9_\-]', '_').Trim('_')
        if (-not $vol) { $vol = 'WINBOOT' }
        if ($vol.Length -gt 32) { $vol = $vol.Substring(0, 32) }
        $fsi.VolumeName = $vol
        $dirs = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $i = 0
        foreach ($rel in @($map.Keys | Sort-Object)) {
            Check-Cancel
            $seg = $rel.Split('\'); $acc = ''
            for ($k = 0; $k -lt $seg.Count - 1; $k++) {
                if ($acc) { $acc += '\' }
                $acc += $seg[$k]
                if ($dirs.Add($acc)) { $fsi.Root.AddDirectory($acc) }
            }
            $fsi.Root.AddFile($rel, [W10SD.Iso]::OpenStream($map[$rel].FullName))
            $i++
            if ($i % 50 -eq 0) { $sync.Percent = $i * 100.0 / $map.Count; $sync.Detail = $rel }
        }
        $bos = New-Object System.Collections.Generic.List[object]
        foreach ($b in $boot) {
            $bo = New-Object -ComObject IMAPI2FS.BootOptions
            $bo.Manufacturer = 'WinBoot'
            $bo.PlatformId = $b.Plat
            $bo.AssignBootImage([W10SD.Iso]::OpenStream($b.File))
            # set after the image: IMAPI picks a floppy emulation for 1.44 / 2.88 MB images by itself
            $bo.Emulation = $b.Media
            $bos.Add($bo)
        }
        if ($bos.Count -gt 1) { [W10SD.Iso]::SetBootOptions($fsi, $bos.ToArray()) } else { $fsi.BootImageOptions = $bos[0] }
        $sync.Detail = ''; $sync.Percent = -1
        $res = $fsi.CreateResultImage()
        $st = $res.ImageStream
        $size = [double]$res.TotalBlocks * $res.BlockSize

        # --- write it
        Set-Step (T 'stIsoWrite' ([IO.Path]::GetFileName($Prm.Out))) 0
        $out = New-Object IO.FileStream($Prm.Out, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read, 1MB)
        $buf = New-Object byte[] (4MB)
        $sw = [Diagnostics.Stopwatch]::StartNew(); $last = -1000; $w = 0.0
        while (($n = [W10SD.Iso]::Pump($st, $out, $buf)) -gt 0) {
            Check-Cancel
            $w += $n
            if ($sw.ElapsedMilliseconds - $last -ge 200) {
                $last = $sw.ElapsedMilliseconds
                $eta = '--:--:--'
                if ($sw.Elapsed.TotalSeconds -gt 1) { $eta = [TimeSpan]::FromSeconds([math]::Round(($size - $w) / ($w / $sw.Elapsed.TotalSeconds))).ToString('hh\:mm\:ss') }
                $sync.Percent = [math]::Min(100, $w * 100 / $size)
                $sync.Detail = T 'dtIsoWrite' (Format-Bytes $w) (Format-Bytes $size) $eta
            }
        }
        $out.Dispose(); $out = $null
        $sync.Percent = 100; $sync.Detail = ''
        Log (T 'logIsoDone' $Prm.Out (Format-Bytes $w))
        $sync.DoneText = T 'stIsoDone'
        $done = $true
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($out) { try { $out.Dispose() } catch {} }
        if (-not $done -and $Prm.Out -and (Test-Path -LiteralPath $Prm.Out)) { Remove-Item -LiteralPath $Prm.Out -Force -ErrorAction SilentlyContinue }
        # IMAPI keeps the files of the drive open until its objects are gone
        $st = $null; $res = $null; $bos = $null; $fsi = $null
        [GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect()
        foreach ($q in $opened) {
            $l = "$($q.DriveLetter):"
            try { Remove-PartitionAccessPath -DiskNumber $q.DiskNumber -PartitionNumber $q.PartitionNumber -AccessPath "$l\" -ErrorAction Stop }
            catch { Invoke-Diskpart -NoThrow @("select disk $($q.DiskNumber)", "select partition $($q.PartitionNumber)", "remove letter=$($l[0])", 'exit') }
        }
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

function Start-Worker([scriptblock]$Script, [hashtable]$Params, [scriptblock]$OnDone) {
    $str = $Lang.en.Clone()
    foreach ($k in $Lang[$App.Lang].Keys) { $str[$k] = $Lang[$App.Lang][$k] }
    $sync.Str = $str; $sync.Params = $Params; $sync.Culture = [Threading.Thread]::CurrentThread.CurrentCulture
    $sync.Done = $false; $sync.Cancel = $false; $sync.Result = $null; $sync.Error = $null
    $sync.Percent = -1; $sync.Status = ''; $sync.Detail = ''; $sync.Proc = $null; $sync.Scan = $null; $sync.DoneText = $null; $sync.DoneWarn = $false

    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript($WorkerCommon.ToString() + "`r`nfunction Find-BiosBcd {" + $FindBiosBcd.ToString() + "}`r`n" + $Script.ToString())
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
    if (-not ($sb.Length -and $LogBox)) { return }
    # follow new lines while the end is in view; a reader who scrolled up stays where they are
    $end = $LogBox.GetPositionFromCharIndex([math]::Max(0, $LogBox.TextLength - 1))
    $atEnd = ($LogBox.TextLength -eq 0) -or ($end.Y -le $LogBox.ClientSize.Height + 2 * $LogBox.Font.Height)
    $LogBox.AppendText($sb.ToString())
    if ($atEnd) { $LogBox.SelectionStart = $LogBox.TextLength; $LogBox.SelectionLength = 0; $LogBox.ScrollToCaret() }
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
$Form.SubtitleRight = 516
$Form.SetDesignSize(800, 682)

$btnLang  = New-Ctl 'FlatButton' $Form 526 24 104 34
$btnAbout = New-Ctl 'FlatButton' $Form 636 24 104 34
# theme switch: an icon only (sun in the dark theme, moon in the light one), so it needs no text in the language files
$btnTheme = New-Ctl 'FlatButton' $Form 746 24 34 34
$btnTheme.Font = [W10SD.Theme]::Icon
function Set-ThemeGlyph { $btnTheme.Text = if ([W10SD.Theme]::Light) { [string][char]0xE708 } else { [string][char]0xE706 } }
Set-ThemeGlyph

# --- card: source and target
$cardSrc = New-Ctl 'Card' $Form 20 84 380 424
$capImage   = New-Caption $cardSrc 18 46 344
$fldImage   = New-Ctl 'Field' $cardSrc 18 66 236 34
$fldImage.ReadOnly = $true
$btnBrowse  = New-Ctl 'FlatButton' $cardSrc 262 66 100 34
$lblInfo    = New-Text $cardSrc 18 106 344 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
# empty drive: the UEFI:NTFS layout with nothing copied, for the user's own files
$tgEmpty    = New-Ctl 'Toggle' $cardSrc 18 148 344 26
$capDevice  = New-Caption $cardSrc 18 184 344
$dropDevice = New-Ctl 'DropField' $cardSrc 18 204 296 34
$btnRefresh = New-Ctl 'FlatButton' $cardSrc 322 204 40 34
$btnRefresh.Font = [W10SD.Theme]::Icon
$btnRefresh.Text = [string][char]0xE72C
$lblDevInfo = New-Text $cardSrc 18 242 344 38 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$tgHDD      = New-Ctl 'Toggle' $cardSrc 18 284 344 26
$tgVHD      = New-Ctl 'Toggle' $cardSrc 18 316 344 26
$tgHDD.Checked = [bool][int](Get-Setting 'ListHDD' 0)
$tgVHD.Checked = [bool][int](Get-Setting 'ListVHD' 0)
$btnExtras  = New-Ctl 'FlatButton' $cardSrc 18 350 344 32
$lblSafe    = New-Text $cardSrc 18 390 344 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)

# --- card: options
$cardOpt = New-Ctl 'Card' $Form 412 84 368 424
$capMode     = New-Caption $cardOpt 18 46 332
$segMode     = New-Ctl 'Segmented' $cardOpt 18 66 332 34
$capLayout   = New-Caption $cardOpt 18 116 332
$segLayout   = New-Ctl 'Segmented' $cardOpt 18 136 332 34
$lblLayout   = New-Text $cardOpt 18 174 332 36 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capScheme   = New-Caption $cardOpt 18 222 158
$capFS       = New-Caption $cardOpt 192 222 158
$segScheme   = New-Ctl 'Segmented' $cardOpt 18 242 158 34
$segFS       = New-Ctl 'Segmented' $cardOpt 192 242 158 34
$segScheme.SetOptions([string[]]@('MBR', 'GPT'))
$segFS.SetOptions([string[]]@('NTFS', 'exFAT'))
$lblScheme   = New-Text $cardOpt 18 280 332 18 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capLabel    = New-Caption $cardOpt 18 314 158
$capCluster  = New-Caption $cardOpt 192 314 158
$fldLabel    = New-Ctl 'Field' $cardOpt 18 334 158 34
$fldLabel.MaxLength = 32
$dropCluster = New-Ctl 'DropField' $cardOpt 192 334 158 34
$tgQuick     = New-Ctl 'Toggle' $cardOpt 18 386 332 26
$tgQuick.Checked = $true

# --- card: status
$cardStat  = New-Ctl 'Card' $Form 20 520 760 94
$lblStatus = New-Text $cardStat 18 14 520 24 ([W10SD.Theme]::Bold) ([W10SD.Theme]::Text)
$lblTime   = New-Text $cardStat 540 14 202 24 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$lblTime.TextAlign = 'MiddleRight'
$bar       = New-Ctl 'GlowBar' $cardStat 18 46 724 10
$lblDetail = New-Text $cardStat 18 62 724 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)

# --- bottom buttons
$btnLog   = New-Ctl 'FlatButton' $Form 20 628 120 38
$btnIso   = New-Ctl 'FlatButton' $Form 148 628 160 38
$btnClose = New-Ctl 'FlatButton' $Form 530 628 120 38
$btnStart = New-Ctl 'FlatButton' $Form 660 628 120 38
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

# extra WinPE ISOs can be added when the main image starts with the Windows Boot Manager (it has a BCD store)
function Test-XpAllowed {
    $sc = $App.Scan
    return [bool]($sc -and -not $tgEmpty.Checked -and (Get-Mode) -eq 'setup' -and $sc.Kind -in 'windows', 'winpe' -and ($sc.HasBcdBios -or $sc.HasBcdUefi))
}
function Get-ActiveExtras { if (Test-XpAllowed) { return @($App.Extras) } return @() }

function Test-DualPossible {
    $sc = $App.Scan
    if (-not $sc) { return $true }
    $xs = @(Get-ActiveExtras)
    $xWim = 0.0; $xMax = 0.0; $xTotal = 0.0
    foreach ($x in $xs) {
        # install.wim/esd of a Windows Setup ISO goes to the NTFS partition
        $mf = [double]$x.MaxFile; $tt = [double]$x.Total
        if ($x.IsWin) { $mf = [double]$x.MaxFat; $tt -= [double]$x.InstSize }
        $xWim = [math]::Max([double]$xWim, [double]$x.WimMax); $xMax = [math]::Max([double]$xMax, $mf); $xTotal += $tt
    }
    if ($sc.Kind -eq 'winpe') { return ([math]::Max([double]$sc.MaxFile, $xMax) -lt 4GB -and ($sc.TotalSize + $xTotal) -le 30GB) }
    if ($sc.Kind -eq 'windows') { return ([math]::Max([double]$sc.BootMax, $xWim) -lt 4GB) }
    return $true
}

# dual | uefintfs | wtg
function Get-EffectiveLayout {
    if ($tgEmpty.Checked) { return 'uefintfs' }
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
    if ($tgEmpty.Checked) { $lblLayout.Text = T 'hintEmpty'; return }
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
    if ($tgEmpty.Checked) { $lblInfo.Text = T 'infoEmpty'; return }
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
    $empty = $tgEmpty.Checked
    # empty drive: no image, bootable disk mode, UEFI:NTFS layout
    if ($empty) { $kind = 'empty'; $segMode.SelectedIndex = 0; $segLayout.SelectedIndex = 2 }
    if ($kind -eq 'winpe') { $segMode.SelectedIndex = 0 }
    if ($kind -eq 'wimonly') { $segMode.SelectedIndex = 1 }
    $segMode.Enabled = (-not $b) -and ($kind -notin 'winpe', 'wimonly', 'empty')
    $wtg = (Get-Mode) -eq 'wtg'
    $segLayout.Enabled = (-not $b) -and (-not $wtg) -and (-not $empty)
    $tgEmpty.Enabled = -not $b
    $btnBrowse.Enabled = (-not $b) -and (-not $empty)
    $fldImage.Enabled = -not $empty
    if ($wtg) { $segFS.SelectedIndex = 0 }
    $segFS.Enabled = (-not $b) -and (-not $wtg)
    foreach ($c in $dropDevice, $btnRefresh, $tgHDD, $tgVHD, $segScheme, $fldLabel, $dropCluster, $tgQuick) { $c.Enabled = -not $b }
    $btnExtras.Text = T 'btnExtras' @($App.Extras).Count
    # Windows To Go has no boot menu: the list is kept, but not used
    if ((Get-Mode) -eq 'wtg') { $btnExtras.Text = T 'btnExtrasWtg' }
    $btnExtras.Enabled = (-not $b) -and (Test-XpAllowed)
    $btnIso.Enabled = -not $b
    Update-LayoutHint
    $btnStart.Enabled = (-not $b) -and ($empty -or $null -ne $App.Scan) -and ($dropDevice.SelectedIndex -ge 0) -and ($App.Devices.Count -gt 0)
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
    $tgHDD.Text = T 'tgListHDD'; $tgVHD.Text = T 'tgListVHD'; $lblSafe.Text = T 'noteSafe'; $tgEmpty.Text = T 'tgEmpty'
    $capMode.Text = T 'lblMode'; $capLayout.Text = T 'lblLayout'; $capScheme.Text = T 'lblScheme'; $capFS.Text = T 'lblFS'
    $lblScheme.Text = T 'hintScheme'; $capLabel.Text = T 'lblLabel'; $capCluster.Text = T 'lblCluster'; $tgQuick.Text = T 'tgQuick'
    $segMode.SetOptions([string[]]@((T 'modeBoot'), (T 'modeWTG')))
    $segLayout.SetOptions([string[]]@((T 'layAuto'), (T 'layDual'), (T 'layUefi')))
    $dropCluster.SetItems([string[]]@((T 'clDefault'), ('4096 ' + (T 'bytes')), ('8192 ' + (T 'bytes')),
        ('16 ' + (T 'kb')), ('32 ' + (T 'kb')), ('64 ' + (T 'kb'))), ([math]::Max(0, $dropCluster.SelectedIndex)))
    $btnLog.Text = T 'btnLog'; $btnIso.Text = T 'btnIso'; $btnStart.Text = T 'btnStart'
    if ($App.Busy) { $btnClose.Text = T 'btnCancel' } else { $btnClose.Text = T 'btnClose' }
    $ToolTip.SetToolTip($btnRefresh, (T 'ttRefresh'))
    $ToolTip.SetToolTip($btnExtras, (T 'ttExtras'))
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

# $Arch: one architecture, or several joined with '+' (Windows Setup ISOs of different architectures on one drive):
# every component is then written once for each of them, and Setup uses the one that matches
function New-UnattendXml($Opt, [string]$Arch, [string]$Mode) {
    $archs = @(([string]$Arch -split '\+') | Where-Object { $_ } | Sort-Object -Unique); if (-not $archs.Count) { $archs = @('amd64') }
    $attr = ' processorArchitecture="{WBS_ARCH}" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'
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
        # Windows 10 Setup stops with "cannot read the <ProductKey> setting" when the windowsPE pass has no UserData;
        # an empty key keeps the normal behaviour (the edition / key pages appear as usual) and Windows 11 accepts it too.
        $x.Add('      <UserData><ProductKey><Key /></ProductKey></UserData>')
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
    $out = New-Object System.Collections.Generic.List[string]
    $blk = $null
    foreach ($l in $x) {
        if ($l.StartsWith('    <component ')) { $blk = New-Object System.Collections.Generic.List[string] }
        if ($null -eq $blk) { $out.Add($l); continue }
        $blk.Add($l)
        if ($l -eq '    </component>') {
            foreach ($a in $archs) { foreach ($b in $blk) { $out.Add($b.Replace('{WBS_ARCH}', $a)) } }
            $blk = $null
        }
    }
    return ($out -join "`r`n")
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

#region ---------------------------------------------------------------- Extra WinPE ISOs
# bcdedit /enum /v output -> one hashtable per entry: element name -> values ('@id' = the entry's GUID).
# Only the first line of a block (the identifier) has a translated name; element names are always English.
function Get-BcdBlocks($Lines) {
    $blocks = New-Object System.Collections.Generic.List[object]
    $cur = $null; $last = $null
    foreach ($l in @($Lines)) {
        $l = [string]$l
        if ($l -match '^-{3,}\s*$') { $cur = @{}; $blocks.Add($cur); $last = $null; continue }
        if (-not $cur) { continue }
        if (-not $l.Trim()) { $cur = $null; continue }
        if ($l -match '^\s+(\S.*)$') { if ($last) { $cur[$last] = @($cur[$last]) + $Matches[1].Trim() }; continue }
        if ($l -match '^(\S+)\s+(.*)$') {
            $k = $Matches[1].ToLowerInvariant(); $v = $Matches[2].Trim()
            if (-not $cur.ContainsKey('@id') -and $v -match '^\{[0-9a-fA-F-]{36}\}$') { $cur['@id'] = $v; $last = $null; continue }
            $cur[$k] = @($v); $last = $k
        }
    }
    return $blocks
}

# start settings of a WinPE entry that are taken over to its copy (bcdedit /v element names)
$XpBootOpts = 'loadoptions', 'nx', 'pae', 'nointegritychecks', 'testsigning', 'detecthal', 'winpe', 'hal', 'kernel',
              'novesa', 'novga', 'graphicsmodedisabled', 'highestmode', 'quietboot', 'bootlog', 'sos', 'usefirmwarepcisettings',
              'usephysicaldestination', 'increaseuserva', 'nolowmem', 'removememory', 'truncatememory', 'onecpu', 'numproc'

# the WIM entries (ramdisk) in the boot menu of one BCD store of a WinPE ISO
function Read-PeBcd([string]$Bcd, [string]$Fw) {
    $exe = "$env:windir\System32\bcdedit.exe"
    $tmp = Join-Path $env:TEMP ('wbs_bcd_' + [guid]::NewGuid().ToString('N'))
    try {
        Copy-Item -LiteralPath $Bcd -Destination $tmp -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $tmp -Name IsReadOnly -Value $false
        # @() keeps a list: a single block (as {bootmgr} always is) would be unwrapped to the bare hashtable
        $bm = @(Get-BcdBlocks (& $exe /store $tmp /enum '{bootmgr}' /v 2>$null))
        $os = @(Get-BcdBlocks (& $exe /store $tmp /enum osloader /v 2>$null))
    } finally { Remove-Item "$tmp*" -Force -ErrorAction SilentlyContinue }
    $order = @(); if ($bm.Count -and $bm[0].ContainsKey('displayorder')) { $order = @($bm[0]['displayorder']) }
    foreach ($b in $os) {
        if ($order.Count -and $order -notcontains $b['@id']) { continue }
        $dev = [string]@($b['device'])[0]
        if ($dev -notmatch '^ramdisk=\[[^\]]*\]\\?([^,]+\.wim),') { continue }
        $wim = $Matches[1]
        # the entry's own start settings (e.g. the "Native (Old PC)" entries of Sergei Strelec), set again on the copy
        $opts = @(foreach ($k in $XpBootOpts) { if ($b.ContainsKey($k)) { [pscustomobject]@{ Name = $k; Value = [string]@($b[$k])[0] } } })
        [pscustomobject]@{ Fw = $Fw; Wim = $wim; Path = [string]@($b['path'])[0]; SysRoot = [string]@($b['systemroot'])[0]
                           Desc = [string]@($b['description'])[0]; Arch = ''; Menu = ''; Made = $false; Opts = $opts }
    }
}

# the boot sector entries of a BIOS BCD store (DOS tools such as MHDD, Victoria or Ghost, started from an .mbr
# file), with the menu they are in: the tools menu (toolsdisplayorder, opened with TAB) or the main menu.
# Block headings of bcdedit are localized, so they are told apart by their elements: a path that is not an
# .exe or .efi program (Windows loaders and the memory tester are) and no osdevice.
function Read-PeTools([string]$Bcd) {
    $exe = "$env:windir\System32\bcdedit.exe"
    $tmp = Join-Path $env:TEMP ('wbs_bcd_' + [guid]::NewGuid().ToString('N'))
    try {
        Copy-Item -LiteralPath $Bcd -Destination $tmp -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $tmp -Name IsReadOnly -Value $false
        $bl = @(Get-BcdBlocks (& $exe /store $tmp /enum all /v 2>$null))
    } finally { Remove-Item "$tmp*" -Force -ErrorAction SilentlyContinue }
    $bm = $bl | Where-Object { $_.ContainsKey('displayorder') -or $_.ContainsKey('toolsdisplayorder') } | Select-Object -First 1
    if (-not $bm) { return }
    $order = @($bm['displayorder']); $tools = @($bm['toolsdisplayorder'])
    foreach ($b in $bl) {
        $id = $b['@id']
        $inTools = $tools -contains $id
        if (-not $inTools -and $order -notcontains $id) { continue }
        $p = [string]@($b['path'])[0]; $dev = [string]@($b['device'])[0]
        if (-not $p -or $p -match '\.(exe|efi)$' -or $b.ContainsKey('osdevice') -or $dev -match '^ramdisk=') { continue }
        [pscustomobject]@{ Desc = [string]@($b['description'])[0]; Path = $p.TrimStart('\'); InTools = $inTools }
    }
}

# true when a file is inside image 1 of a WIM (DISM lists the files without mounting)
function Test-WimHasFile([string]$Wim, [string]$File) {
    try {
        $si = New-Object System.Diagnostics.ProcessStartInfo -Property @{
            FileName = "$env:windir\System32\dism.exe"; Arguments = "/English /List-Image /ImageFile:`"$Wim`" /Index:1"
            UseShellExecute = $false; RedirectStandardOutput = $true; RedirectStandardError = $true; CreateNoWindow = $true }
        $pr = [System.Diagnostics.Process]::Start($si)
        $err = $pr.StandardError.ReadToEndAsync()
        $out = $pr.StandardOutput.ReadToEnd(); $pr.WaitForExit(); [void]$err.Result
        if ($pr.ExitCode -ne 0) { return $false }
        $want = $File.Trim().TrimStart('\')
        foreach ($l in $out -split "`r?`n") { if ($l.Trim().TrimStart('\') -ieq $want) { return $true } }
    } catch {}
    return $false
}

# mounts a WinPE ISO, reads its boot menus and sizes, dismounts it again
function Get-XpInfo([string]$Path) {
    $img = Get-DiskImage -ImagePath $Path -ErrorAction Stop
    $was = [bool]$img.Attached
    if (-not $was) { Mount-DiskImage -ImagePath $Path -StorageType ISO -Access ReadOnly -ErrorAction Stop | Out-Null }
    try {
        $letter = $null
        for ($i = 0; $i -lt 40 -and -not $letter; $i++) {
            try { $letter = (Get-DiskImage -ImagePath $Path | Get-Volume).DriveLetter } catch {}
            if (-not $letter) { Start-Sleep -Milliseconds 250 }
        }
        if (-not $letter) { throw (T 'errMount') }
        $root = "$($letter):"
        $ents = @()
        $biosRel = Find-BiosBcd $root
        $tools = @()
        if ($biosRel) {
            $ents += @(Read-PeBcd "$root\$biosRel" 'bios')
            $tools = @(Read-PeTools "$root\$biosRel" | Where-Object { $_ -and (Test-Path -LiteralPath "$root\$($_.Path)" -PathType Leaf) })
        }
        if (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd") { $ents += @(Read-PeBcd "$root\efi\microsoft\boot\bcd" 'uefi') }
        $ents = @($ents | Where-Object { $_ -and (Test-Path -LiteralPath "$root\$($_.Wim)") })
        if (-not $ents.Count) { throw (T 'errXpNoBcd' ([IO.Path]::GetFileName($Path))) }
        # a menu for one firmware only (the other one may be missing or non-standard, e.g. a patched bootmgr):
        # the missing entry is made from the existing one when the WIM holds the other winload
        foreach ($fw in 'bios', 'uefi') {
            if (@($ents | Where-Object { $_.Fw -eq $fw }).Count) { continue }
            foreach ($e in @($ents)) {
                if ($fw -eq 'bios') { $p2 = $e.Path -replace '\.efi$', '.exe' } else { $p2 = $e.Path -replace '\.exe$', '.efi' }
                if ($p2 -ieq $e.Path -or -not (Test-WimHasFile "$root\$($e.Wim)" $p2)) { continue }
                $ents += [pscustomobject]@{ Fw = $fw; Wim = $e.Wim; Path = $p2; SysRoot = $e.SysRoot; Desc = $e.Desc; Arch = ''; Menu = ''; Made = $true; Opts = $e.Opts }
            }
        }
        $arch = @{}; $wimMax = 0.0
        foreach ($e in $ents) {
            $k = $e.Wim.ToLowerInvariant()
            if (-not $arch.ContainsKey($k)) {
                $a = 'amd64'
                try {
                    $wi = Get-WindowsImage -ImagePath "$root\$($e.Wim)" -Index 1
                    $a = switch ([int]$wi.Architecture) { 0 { 'x86' } 9 { 'amd64' } 12 { 'arm64' } default { 'amd64' } }
                } catch {}
                $arch[$k] = $a
                $wimMax = [math]::Max($wimMax, [double](Get-Item -LiteralPath "$root\$($e.Wim)" -Force).Length)
            }
            $e.Arch = $arch[$k]
        }
        # a Windows Setup ISO (boot.wim + install.wim/esd): its install image gets a folder of its own on the drive
        # (several Windows Setup ISOs can be added), and it gets
        # the setup options (requirement bypass, unattend) like a main Windows image
        $inst = $null; $build = 0
        foreach ($n in 'install.wim', 'install.esd', 'install.swm') {
            if (Test-Path -LiteralPath "$root\sources\$n") { $inst = "sources\$n"; break }
        }
        $isWin = [bool]($inst -and (Test-Path -LiteralPath "$root\sources\boot.wim"))
        if ($isWin) {
            if ($inst -like '*.swm') { throw (T 'errSwm') }
            try { $build = ([version](Get-WindowsImage -ImagePath "$root\$inst" -Index 1).Version).Build } catch {}
        }
        $files = @(Get-ChildItem -LiteralPath "$root\" -Recurse -File -Force)
        $label = ''
        try { $label = [string](Get-Volume -DriveLetter $letter).FileSystemLabel } catch {}
        $name = ($label -replace '_', ' ').Trim()
        if (-not $name) { $name = [IO.Path]::GetFileNameWithoutExtension($Path) }
        return [pscustomobject]@{
            Path = $Path; Name = (Get-XpCleanName $name); Entries = $ents; Tools = $tools; Off = [string[]]@(); WimMax = $wimMax
            IsWin = $isWin; Build = $build
            Total = [double]($files | Measure-Object -Property Length -Sum).Sum
            MaxFile = [double]($files | Measure-Object -Property Length -Maximum).Maximum
            # what would go to the FAT32 partition (install.wim/esd of a Windows Setup ISO goes to the NTFS one)
            InstSize = [double](@($files | Where-Object { $isWin -and $_.FullName.Substring($root.Length + 1) -match '^sources\\install\.(wim|esd)$' }) | Measure-Object -Property Length -Sum).Sum
            MaxFat = [double](@($files | Where-Object { -not ($isWin -and $_.FullName.Substring($root.Length + 1) -match '^sources\\install\.(wim|esd)$') }) | Measure-Object -Property Length -Maximum).Maximum
            Arch = (@($arch.Values | Sort-Object -Unique) -join '+')
            Fw = (@($ents | ForEach-Object { $_.Fw.ToUpperInvariant() } | Sort-Object -Unique) -join ' + ')
        }
    } finally {
        if (-not $was) { Dismount-DiskImage -ImagePath $Path -ErrorAction SilentlyContinue | Out-Null }
    }
}

# a boot menu name: no double quotes or control characters (they would break the bcdedit command line)
function Get-XpCleanName([string]$s) {
    $s = ($s -replace '["\p{C}]', '' -replace '\s+', ' ').Trim()
    if ($s.Length -gt 60) { $s = $s.Substring(0, 60).Trim() }
    return $s
}

# the entries (Prop 'Entries', key prefix 'e') or tools ('Tools', 't') of an extra ISO that are chosen for the boot menu:
# $x.Off holds the keys ("e0", "t3", ...) of those that were switched off
function Get-XpChosen($x, [string]$Prop, [string]$Pfx) {
    $off = @($x.Off); $list = @($x.$Prop)
    for ($i = 0; $i -lt $list.Count; $i++) { if ($list[$i] -and $off -notcontains "$Pfx$i") { $list[$i] } }
}

# the boot menu text of every entry: the user's name, plus the ISO's own entry name when it has several,
# and " (2)" when the same text is already used in that menu
function Set-XpMenuNames($Extras) {
    $used = @{ bios = @{}; uefi = @{} }
    foreach ($x in $Extras) {
        foreach ($e in $x.Entries) {
            $m = $x.Name
            if (@($x.Entries | Where-Object { $_.Fw -eq $e.Fw }).Count -gt 1) {
                $d = Get-XpCleanName $e.Desc; if (-not $d) { $d = [IO.Path]::GetFileNameWithoutExtension($e.Wim) }
                $m = "$m - $d"
            }
            $base = $m; $i = 1
            while ($used[$e.Fw].ContainsKey($m.ToLowerInvariant())) { $i++; $m = "$base ($i)" }
            $used[$e.Fw][$m.ToLowerInvariant()] = $true
            $e.Menu = $m
        }
    }
}

# the boot menu name the main image gets by default: Windows Setup for Windows, else the volume label of the image
function Get-XpMainDefault {
    $sc = $App.Scan
    if ($sc -and $sc.Kind -eq 'windows') { return 'Windows Setup' }
    $n = ''
    if ($sc) { $n = Get-XpCleanName (([string]$sc.Label) -replace '_', ' ') }
    if (-not $n -and $App.ImagePath) { $n = Get-XpCleanName ([IO.Path]::GetFileNameWithoutExtension($App.ImagePath)) }
    if (-not $n) { $n = 'Windows Setup' }
    return $n
}
function Get-XpMainName { $n = Get-XpCleanName ([string]$App.XpMainName); if (-not $n) { $n = Get-XpMainDefault }; return $n }

# which boot menu entries and BIOS tools of one extra ISO are added: returns the keys of those switched off
# (see Get-XpChosen), or $null on Cancel
function Show-XpPickDialog($x, $Owner) {
    $ents = @($x.Entries); $tls = @($x.Tools | Where-Object { $_ })
    $off = @($x.Off)
    $hasT = $tls.Count -gt 0
    $title = T 'xpPickTitle' $x.Name; $sub = T 'xpPickSub'
    $eTxt = @(foreach ($e in $ents) {
        $dsc = Get-XpCleanName $e.Desc; if (-not $dsc) { $dsc = [IO.Path]::GetFileName($e.Wim) }
        '{0}  ·  {1}  ·  {2}' -f $e.Fw.ToUpperInvariant(), $e.Arch, $dsc
    })
    $tTxt = @(foreach ($t in $tls) { $dsc = Get-XpCleanName $t.Desc; if (-not $dsc) { $dsc = [IO.Path]::GetFileName($t.Path) }; $dsc })
    # the size comes from the texts (in design units), so no language is cut off
    $sc = [W10SD.Theme]::Px(1000) / 1000.0
    $mw = { param($s, $f) [System.Windows.Forms.TextRenderer]::MeasureText([string]$s, $f).Width / $sc }
    $ew = 300; foreach ($s in $eTxt) { $ew = [math]::Max($ew, [int](& $mw $s ([W10SD.Theme]::Body)) + 56) }
    $tw = 0; if ($hasT) { $tw = 200; foreach ($s in $tTxt) { $tw = [math]::Max($tw, [int](& $mw $s ([W10SD.Theme]::Body)) + 56) } }
    $head = [int][math]::Max((& $mw $title ([W10SD.Theme]::Title)), (& $mw $sub ([W10SD.Theme]::Sub))) + 68 + 32
    $W = 40 + 18 + $ew + 18; if ($hasT) { $W += 20 + $tw }
    if ($W -lt $head) { $ew += $head - $W; $W = $head }
    $W = [math]::Min([math]::Max($W, 520), 1200)
    $rows = [math]::Max($ents.Count, $tls.Count)
    $ch = 40 + $rows * 30 + 14
    $d = New-Dialog $title $sub $W 200
    $card = New-Ctl 'Card' $d 20 80 ($W - 40) $ch
    $ctx = @{ d = $d; ok = $false; tg = New-Object System.Collections.Generic.List[object] }
    $c1 = New-Caption $card 18 14 $ew; $c1.Text = T 'xpPickEntries'
    for ($i = 0; $i -lt $ents.Count; $i++) {
        $t = New-Ctl 'Toggle' $card 18 (40 + $i * 30) $ew 26
        $t.Text = $eTxt[$i]; $t.Checked = $off -notcontains "e$i"; $t.Tag = "e$i"
        $ctx.tg.Add($t)
    }
    if ($hasT) {
        $tx = 18 + $ew + 20; $tw = $W - 40 - $tx - 18
        $c2 = New-Caption $card $tx 14 $tw; $c2.Text = T 'xpPickTools'
        for ($i = 0; $i -lt $tls.Count; $i++) {
            $t = New-Ctl 'Toggle' $card $tx (40 + $i * 30) $tw 26
            $t.Text = $tTxt[$i]; $t.Checked = $off -notcontains "t$i"; $t.Tag = "t$i"
            $ctx.tg.Add($t)
        }
    }
    $by = 80 + $ch + 18
    $ok = New-Ctl 'FlatButton' $d ($W - 140) $by 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d ($W - 268) $by 120 38; $cn.Text = T 'btnCancelDlg'
    $d.SetDesignSize($W, ($by + 38 + 20))
    $ctx.ents = $ents
    $ok.Add_Click({
        # an ISO with entries for both firmwares, left with entries for only one: the other menu gets nothing,
        # so a PC started that way goes straight to the main image
        $on = @(foreach ($t in $ctx.tg) { if ($t.Checked -and ([string]$t.Tag).StartsWith('e')) { $ctx.ents[[int]([string]$t.Tag).Substring(1)].Fw } })
        $had = @($ctx.ents | ForEach-Object { $_.Fw } | Sort-Object -Unique)
        foreach ($fw in $had) {
            if ($on.Count -and $on -notcontains $fw) {
                $a = [W10SD.Dialogs]::Msg($ctx.d, (T 'xpTitle'), (T 'xpPickOneFw' $fw.ToUpperInvariant()), [string[]]@((T 'btnOK'), (T 'btnCancelDlg')), 0, 1, 1)
                if ($a -ne 0) { return }
                break
            }
        }
        $ctx.ok = $true; $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Owner)
    $res = $null
    if ($ctx.ok) { $res = [string[]]@(foreach ($t in $ctx.tg) { if (-not $t.Checked) { [string]$t.Tag } }) }
    $d.Dispose()
    if ($null -eq $res) { return $null }
    return , $res    # the comma keeps an empty list from turning into $null
}

function Show-XpDialog {
    $max = 6
    $d = New-Dialog (T 'xpTitle') (T 'xpHeader') 820 200
    $top = 86                           # first ISO row, under the main image name
    $sy = $top + $max * 42 + 60         # top of the default entry / wait row
    $card = New-Ctl 'Card' $d 20 80 780 ($sy + 90)
    $ctx = @{ d = $d; items = New-Object System.Collections.Generic.List[object]; rows = @(); ok = $false; max = $max
              defPath = $App.XpDefault; timeout = [int]$App.XpTimeout }
    foreach ($x in $App.Extras) { $ctx.items.Add($x) }
    # the main image's own entry
    $capMain = New-Caption $card 18 16 280; $capMain.Text = T 'xpMainName'
    $fMain = New-Ctl 'Field' $card 18 36 280 34; $fMain.MaxLength = 60; $fMain.Text = Get-XpMainName
    $infMain = New-Text $card 306 44 454 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $infMain.Text = [IO.Path]::GetFileName([string]$App.ImagePath); $infMain.AutoEllipsis = $true
    $ctx.main = $fMain
    # one row per ISO: menu name, sizes, move up / down (= order in the boot menu), entries to add, remove
    for ($i = 0; $i -lt $max; $i++) {
        $y = $top + $i * 42
        $f = New-Ctl 'Field' $card 18 $y 280 34; $f.MaxLength = 60
        $inf = New-Text $card 306 ($y + 8) 192 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $inf.AutoEllipsis = $true
        $up = New-Ctl 'FlatButton' $card 504 $y 36 34; $up.Font = [W10SD.Theme]::IconSmall; $up.Text = [string][char]0xE70E; $up.Tag = $i
        $dn = New-Ctl 'FlatButton' $card 544 $y 36 34; $dn.Font = [W10SD.Theme]::IconSmall; $dn.Text = [string][char]0xE70D; $dn.Tag = $i
        $pk = New-Ctl 'FlatButton' $card 586 $y 122 34; $pk.Font = [W10SD.Theme]::Small; $pk.Tag = $i
        $rm = New-Ctl 'FlatButton' $card 714 $y 46 34; $rm.Font = [W10SD.Theme]::Icon; $rm.Text = [string][char]0xE711; $rm.Tag = $i
        $ctx.rows += , @{ f = $f; i = $inf; b = $rm; up = $up; dn = $dn; pk = $pk }
    }
    $empty = New-Text $card 18 ($top + 8) 742 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Dim); $empty.Text = T 'xpEmpty'
    $hint = New-Text $card 18 ($top + $max * 42 + 4) 742 48 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $hint.Text = T 'xpHint'
    # default entry and wait of the boot menu
    $capDef = New-Caption $card 18 $sy 380; $capDef.Text = T 'xpDefault'
    $capTo = New-Caption $card 408 $sy 274; $capTo.Text = T 'xpTimeout'
    $dDef = New-Ctl 'DropField' $card 18 ($sy + 20) 380 34
    $fTo = New-Ctl 'Field' $card 408 ($sy + 20) 70 34; $fTo.MaxLength = 3; $fTo.Text = [string]$ctx.timeout
    $ctx.def = $dDef; $ctx.to = $fTo
    $px = 486
    foreach ($v in 5, 10, 30, 60) {
        $pb = New-Ctl 'FlatButton' $card $px ($sy + 20) 44 34; $pb.Text = [string]$v; $pb.Tag = $v
        $pb.Add_Click({ param($o, $e) $ctx.to.Text = [string]$o.Tag }.GetNewClosure())
        $px += 50
    }
    $note = New-Text $card 18 ($sy + 62) 664 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $note.Text = T 'xpTimeoutZero'
    $by = 80 + $sy + 90 + 18
    $add = New-Ctl 'FlatButton' $d 20 $by 180 38; $add.Text = T 'xpAdd'
    $ok = New-Ctl 'FlatButton' $d 680 $by 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 552 $by 120 38; $cn.Text = T 'btnCancelDlg'
    $d.SetDesignSize(820, ($by + 38 + 20))
    $ctx.empty = $empty; $ctx.add = $add

    # the default entry list: the main image, then every ISO under the name typed for it
    $ctx.fillDef = {
        $mn = $ctx.main.Text.Trim(); if (-not $mn) { $mn = T 'xpDefMain' }
        $names = @($mn); $sel = 0
        for ($i = 0; $i -lt $ctx.items.Count; $i++) {
            $nm = $ctx.rows[$i].f.Text.Trim(); if (-not $nm) { $nm = [IO.Path]::GetFileName($ctx.items[$i].Path) }
            $names += $nm
            if ($ctx.defPath -and $ctx.items[$i].Path -ieq $ctx.defPath) { $sel = $i + 1 }
        }
        $ctx.def.SetItems([string[]]$names, $sel)
        $ctx.def.Enabled = $ctx.items.Count -gt 0
    }.GetNewClosure()
    $dDef.add_Changed({
        $ctx.defPath = $null
        if ($ctx.def.SelectedIndex -gt 0) { $ctx.defPath = $ctx.items[$ctx.def.SelectedIndex - 1].Path }
    }.GetNewClosure())

    # keeps typed names when rows move
    $ctx.save = { for ($i = 0; $i -lt $ctx.items.Count; $i++) { $ctx.items[$i].Name = $ctx.rows[$i].f.Text } }.GetNewClosure()
    $ctx.show = {
        for ($i = 0; $i -lt $ctx.max; $i++) {
            $r = $ctx.rows[$i]; $on = $i -lt $ctx.items.Count
            $r.f.Visible = $on; $r.i.Visible = $on; $r.b.Visible = $on; $r.up.Visible = $on; $r.dn.Visible = $on; $r.pk.Visible = $on
            if ($on) {
                $x = $ctx.items[$i]
                $r.f.Text = $x.Name
                $r.i.Text = '{0}  ·  {1}  ·  {2}' -f $x.Arch, (Format-Size $x.Total), $x.Fw
                $r.up.Enabled = $i -gt 0; $r.dn.Enabled = $i -lt $ctx.items.Count - 1
                $all = @($x.Entries).Count + @($x.Tools | Where-Object { $_ }).Count
                $sel = @(Get-XpChosen $x 'Entries' 'e').Count + @(Get-XpChosen $x 'Tools' 't').Count
                $r.pk.Text = T 'xpPick' $sel $all
            }
        }
        $ctx.empty.Visible = $ctx.items.Count -eq 0
        $ctx.add.Enabled = $ctx.items.Count -lt $ctx.max
        & $ctx.fillDef
    }.GetNewClosure()
    foreach ($r in $ctx.rows) {
        $r.b.Add_Click({ param($o, $e) & $ctx.save; $ctx.items.RemoveAt([int]$o.Tag); & $ctx.show }.GetNewClosure())
        # moving a row moves the ISO's entries in the boot menu
        $mv = {
            param($o, $e)
            $i = [int]$o.Tag; $j = $i - 1; if ($o.Text -eq [string][char]0xE70D) { $j = $i + 1 }
            if ($j -lt 0 -or $j -ge $ctx.items.Count) { return }
            & $ctx.save
            $t = $ctx.items[$i]; $ctx.items[$i] = $ctx.items[$j]; $ctx.items[$j] = $t
            & $ctx.show
        }.GetNewClosure()
        $r.up.Add_Click($mv); $r.dn.Add_Click($mv)
        $r.pk.Add_Click({
            param($o, $e)
            & $ctx.save
            $x = $ctx.items[[int]$o.Tag]
            $off = Show-XpPickDialog $x $ctx.d
            if ($off -is [array]) { $x | Add-Member -NotePropertyName Off -NotePropertyValue ([string[]]$off) -Force }
            & $ctx.show
        }.GetNewClosure())
        $r.f.Box.add_TextChanged({ & $ctx.fillDef }.GetNewClosure())
    }
    $fMain.Box.add_TextChanged({ & $ctx.fillDef }.GetNewClosure())
    $add.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Title = (T 'xpAdd'); Filter = ((T 'fltIso') + ' (*.iso)|*.iso'); Multiselect = $true }
        if ($f.ShowDialog($ctx.d) -ne 'OK') { return }
        & $ctx.save
        foreach ($p in $f.FileNames) {
            if ($ctx.items.Count -ge $ctx.max) { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpMax' $ctx.max), [string[]]@((T 'btnOK')), 0, 2, 0); break }
            if ($p -ieq $App.ImagePath -or @($ctx.items | Where-Object { $_.Path -ieq $p }).Count) {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpDup' ([IO.Path]::GetFileName($p))), [string[]]@((T 'btnOK')), 0, 2, 0); continue
            }
            $ctx.d.Cursor = 'WaitCursor'
            try {
                $x = Get-XpInfo $p
                $ctx.items.Add($x)
                if ($x.IsWin) { Write-Log (T 'logXpWin' $x.Name) }
                Write-Log (T 'logXpAdd' $p $x.Arch $x.Fw @($x.Entries).Count)
                if (@($x.Tools).Count) { Write-Log (T 'logXpToolsFound' @($x.Tools).Count) }
                foreach ($e in @($x.Entries | Where-Object { $_.Made })) {
                    $from = 'BIOS'; if ($e.Fw -eq 'bios') { $from = 'UEFI' }
                    Write-Log (T 'logXpMade' $e.Fw.ToUpperInvariant() $from $e.Path)
                }
            } catch {
                $ctx.d.Cursor = 'Default'
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), [string]$_.Exception.Message, [string[]]@((T 'btnOK')), 0, 2, 0)
            }
            $ctx.d.Cursor = 'Default'
            & $ctx.show
        }
    }.GetNewClosure())
    $ok.Add_Click({
        & $ctx.save
        foreach ($x in $ctx.items) {
            $x.Name = Get-XpCleanName $x.Name
            if (-not $x.Name) { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpName'), [string[]]@((T 'btnOK')), 0, 2, 0); & $ctx.show; return }
            if (-not @(Get-XpChosen $x 'Entries' 'e').Count -and -not @(Get-XpChosen $x 'Tools' 't').Count) {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpNone' $x.Name), [string[]]@((T 'btnOK')), 0, 2, 0); & $ctx.show; return
            }
        }
        $tv = -1
        if (-not [int]::TryParse($ctx.to.Text.Trim(), [ref]$tv) -or $tv -lt 0 -or $tv -gt 999) {
            [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpTimeout'), [string[]]@((T 'btnOK')), 0, 2, 0); return
        }
        $ctx.timeout = $tv
        $ctx.mainName = Get-XpCleanName $ctx.main.Text
        if (-not $ctx.mainName) { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpName'), [string[]]@((T 'btnOK')), 0, 2, 0); return }
        if ($ctx.defPath -and -not @($ctx.items | Where-Object { $_.Path -ieq $ctx.defPath }).Count) { $ctx.defPath = $null }
        $ctx.ok = $true; $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())

    # work on copies, so Cancel leaves the list as it was
    $copies = New-Object System.Collections.Generic.List[object]
    foreach ($x in $ctx.items) { $copies.Add(($x | Select-Object *)) }
    $ctx.items = $copies
    & $ctx.show
    [void]$d.ShowDialog($Form)
    # ToArray(): @() on this List[object] throws "argument types do not match" in Windows PowerShell 5.1
    if ($ctx.ok) { $App.Extras = [object[]]$ctx.items.ToArray(); $App.XpDefault = $ctx.defPath; $App.XpTimeout = $ctx.timeout; $App.XpMainName = $ctx.mainName }
    $d.Dispose()
    Update-Rules
}
#endregion

function Show-About {
    $d = New-Dialog $AppName ("v$AppVersion") 640 600
    $card = New-Ctl 'Card' $d 20 80 600 444
    $links = @(
        @('erturk-dev.netlify.app', 'https://erturk-dev.netlify.app/'),
        @('github.com/abdullah-erturk', 'https://github.com/abdullah-erturk'),
        @('www.tnctr.com', 'https://www.tnctr.com/'),
        @('UEFI:NTFS - github.com/pbatard/uefi-ntfs (GPLv2+)', 'https://github.com/pbatard/uefi-ntfs'))
    $by = New-Text $card 18 16 400 24 ([W10SD.Theme]::Bold) ([W10SD.Theme]::Text)
    $by.Text = T 'aboutBy'
    # "Buy me a coffee" button, in line with the author text (drawn at 2x, shown zoomed for sharp edges)
    $bmc = New-Object System.Windows.Forms.PictureBox
    $bmc.BackColor = [System.Drawing.Color]::Transparent; $bmc.SizeMode = 'Zoom'
    $bmc.Cursor = [System.Windows.Forms.Cursors]::Hand; $bmc.Tag = 'https://buymeacoffee.com/abdullaherturk'
    $bw = 320; $bh = 64
    $img = New-Object System.Drawing.Bitmap $bw, $bh
    $g = [System.Drawing.Graphics]::FromImage($img)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $rr = 20; $gp.AddArc(0, 0, $rr, $rr, 180, 90); $gp.AddArc($bw - $rr - 1, 0, $rr, $rr, 270, 90)
    $gp.AddArc($bw - $rr - 1, $bh - $rr - 1, $rr, $rr, 0, 90); $gp.AddArc(0, $bh - $rr - 1, $rr, $rr, 90, 90); $gp.CloseFigure()
    $yb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 221, 0))
    $g.FillPath($yb, $gp)
    $ink = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(13, 12, 34))
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(13, 12, 34)), 4
    # cup: tapered body, handle, two steam lines
    $g.FillPolygon($ink, [System.Drawing.PointF[]]@((New-Object System.Drawing.PointF 22, 24), (New-Object System.Drawing.PointF 50, 24), (New-Object System.Drawing.PointF 46, 50), (New-Object System.Drawing.PointF 26, 50)))
    $g.DrawArc($pen, 44, 28, 14, 14, 270, 180)
    $g.DrawBezier($pen, 30, 18, 27, 14, 33, 11, 30, 7); $g.DrawBezier($pen, 40, 18, 37, 14, 43, 11, 40, 7)
    $fnt = New-Object System.Drawing.Font 'Segoe UI Semibold', 22, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $sf = New-Object System.Drawing.StringFormat; $sf.LineAlignment = 'Center'
    $g.DrawString('Buy me a coffee', $fnt, $ink, (New-Object System.Drawing.RectangleF 70, 0, ($bw - 74), $bh), $sf)
    $g.Dispose(); $fnt.Dispose(); $pen.Dispose(); $ink.Dispose(); $yb.Dispose(); $gp.Dispose()
    $bmc.Image = $img
    $bmc.Add_Click({ param($o, $e) try { Start-Process ([string]$o.Tag) } catch {} })
    $ToolTip.SetToolTip($bmc, 'buymeacoffee.com/abdullaherturk')
    Place $bmc 422 10 160 32
    $card.Controls.Add($bmc)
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
    $App.Scan = $null; $App.XpMainName = $null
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

#region ---------------------------------------------------------------- USB -> ISO
# \WinBoot\WinBoot.id of a disk (written by WinBoot Studio as the last step of preparing it), checked against the disk:
# Ok = $true and Id, or Ok = $false and Err (the reason)
function Read-WbsId([int]$Disk) {
    $r = [pscustomobject]@{ Ok = $false; Err = (T 'errIsoNotWbs'); Id = $null }
    $parts = @(Get-Partition -DiskNumber $Disk -ErrorAction SilentlyContinue)
    $id = $null; $host_ = $null
    foreach ($p in $parts) {
        if ([int]$p.DriveLetter -eq 0) { continue }
        $f = "$($p.DriveLetter):\WinBoot\WinBoot.id"
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $id = @{}
        try {
            foreach ($l in [IO.File]::ReadAllLines($f, [Text.Encoding]::UTF8)) {
                $k = $l.IndexOf('='); if ($k -gt 0) { $id[$l.Substring(0, $k).Trim()] = $l.Substring($k + 1).Trim() }
            }
        } catch { $id = $null; continue }
        $host_ = $p; break
    }
    if (-not $id -or -not $id.Mode -or -not $id.MainOffset) { return $r }
    if ($id.Mode -eq 'wtg') { $r.Err = T 'errIsoWtg'; return $r }
    $dk = Get-Disk -Number $Disk
    $did = '{0:X8}' -f [uint32]$dk.Signature
    if ([string]$dk.PartitionStyle -eq 'GPT') { $did = ([string]$dk.Guid).Trim('{}').ToUpperInvariant() }
    $offs = @($parts | ForEach-Object { [string]$_.Offset })
    if ($id.Disk -ne $did -or [string]$host_.Offset -ne $id.MainOffset -or ($id.BootOffset -and $offs -notcontains $id.BootOffset)) {
        $r.Err = T 'errIsoChanged'; return $r
    }
    $r.Ok = $true; $r.Err = $null; $r.Id = $id
    return $r
}

function Show-IsoDialog {
    $d = New-Dialog (T 'isoTitle') (T 'isoSub') 640 360
    $capDev = New-Caption $d 24 80 592; $capDev.Text = T 'isoDevice'
    $dd = New-Ctl 'DropField' $d 24 100 592 34
    $info = New-Text $d 24 142 592 64 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $capOut = New-Caption $d 24 214 592; $capOut.Text = T 'isoOut'
    $fOut = New-Ctl 'Field' $d 24 234 464 34
    $br = New-Ctl 'FlatButton' $d 496 234 120 34; $br.Text = T 'btnBrowse'
    $ok = New-Ctl 'FlatButton' $d 476 298 140 38; $ok.Text = T 'btnIsoCreate'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 328 298 140 38; $cn.Text = T 'btnCancelDlg'
    $ctx = @{ d = $d; r = $null; chk = $null; auto = $true }

    $check = {
        # the save place can be chosen only for a drive an ISO can be made from
        $ctx.chk = $null; $ok.Enabled = $false; $br.Enabled = $false; $fOut.Enabled = $false
        $i = $dd.SelectedIndex
        if ($i -lt 0 -or $i -ge $App.Devices.Count) { $info.Text = ''; return }
        $d.Cursor = 'WaitCursor'
        try { $c = Read-WbsId $App.Devices[$i].Number } catch { $c = [pscustomobject]@{ Ok = $false; Err = $_.Exception.Message; Id = $null } }
        $d.Cursor = 'Default'
        if (-not $c.Ok) { $info.ForeColor = [W10SD.Theme]::Danger; $info.Text = $c.Err; return }
        $id = $c.Id
        $mode = T 'isoModeWinpe'; if ($id.Mode -eq 'setup') { $mode = T 'isoModeSetup' }
        $lay = @{ dual = (T 'layDual'); uefintfs = (T 'layUefi') }[[string]$id.Layout]; if (-not $lay) { $lay = [string]$id.Layout }
        $content = [string]$id.Image; if ($id.Extras) { $content += '  +  ' + $id.Extras }
        $info.ForeColor = [W10SD.Theme]::Dim
        $when = [string]$id.Created; $dt = [datetime]::MinValue
        if ([datetime]::TryParseExact($when, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$dt)) { $when = $dt.ToString('g') }
        $info.Text = (T 'isoInfo' $id.Version $when) + "`n" + "$mode  ·  $lay" + "`n" + $content
        $ctx.chk = $c; $ok.Enabled = $true; $br.Enabled = $true; $fOut.Enabled = $true
        if ($ctx.auto) {
            $nm = ([string]$id.Label -replace '[\\/:*?"<>|]', '').Trim(); if (-not $nm) { $nm = 'WinBoot' }
            $fOut.Text = Join-Path ([Environment]::GetFolderPath('Desktop')) "$nm.iso"
        }
    }
    $sel = [math]::Max(0, $dropDevice.SelectedIndex)
    $dd.Placeholder = T 'devNoneItem'
    $dd.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), $sel)
    $dd.add_Changed({ & $check })
    $fOut.Box.add_TextChanged({ if ($fOut.Box.Focused) { $ctx.auto = $false } })
    $br.Add_Click({
        $f = New-Object System.Windows.Forms.SaveFileDialog -Property @{ Filter = 'ISO (*.iso)|*.iso'; OverwritePrompt = $false }
        $t = $fOut.Text.Trim()
        if ($t) { try { $f.InitialDirectory = [IO.Path]::GetDirectoryName($t); $f.FileName = [IO.Path]::GetFileName($t) } catch {} }
        if ($f.ShowDialog($d) -eq 'OK') { $fOut.Text = $f.FileName; $ctx.auto = $false }
        $f.Dispose()
    })
    $ok.Add_Click({
        $c = $ctx.chk; if (-not $c) { return }
        $out = $fOut.Text.Trim().Trim('"')
        if (-not $out) { [void](Show-Msg (T 'errIsoNoOut') 'error'); return }
        if ($out -notmatch '\.iso$') { $out += '.iso' }
        try { $out = [IO.Path]::GetFullPath($out) } catch { [void](Show-Msg (T 'errIsoNoOut') 'error'); return }
        if (-not (Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($out)) -PathType Container)) { [void](Show-Msg (T 'errIsoNoOut') 'error'); return }
        $dev = $App.Devices[$dd.SelectedIndex]
        $q = [IO.Path]::GetPathRoot($out).TrimEnd('\')
        if ($q -cmatch '^[A-Za-z]:$') {
            try { if ((Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber -eq $dev.Number) { [void](Show-Msg (T 'errIsoSameDisk') 'error'); return } } catch {}
        }
        if ((Test-Path -LiteralPath $out) -and (Show-Msg (T 'isoOverwrite' $out) 'warn' 'YesNo') -ne 'Yes') { return }
        $ctx.r = @{ Disk = $dev.Number; Display = $dev.Display; BootOffset = [string]$c.Id.BootOffset; MainOffset = [string]$c.Id.MainOffset
                    Label = [string]$c.Id.Label; Id = $c.Id; Out = $out }
        $d.Close()
    })
    $cn.Add_Click({ $d.Close() })
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $d.Close() } })
    $d.Add_Shown({ & $check })
    [void]$d.ShowDialog($Form)
    $d.Dispose()
    return $ctx.r
}

function Start-IsoCreate {
    if ($App.Busy) { return }
    $r = Show-IsoDialog
    if (-not $r) { return }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logIsoStart' $r.Display $r.Out)
    Set-Busy $true
    Set-Status (T 'stIsoRead')
    Start-Worker $WorkerIso $r $OnProcessDone
}
#endregion

function Start-Create {
    if ($App.Busy) { return }
    $sc = $App.Scan
    $di = $dropDevice.SelectedIndex
    if ($tgEmpty.Checked) {
        if ($di -lt 0 -or $di -ge $App.Devices.Count) { [void](Show-Msg (T 'errNoDevice') 'error'); return }
        Start-CreateEmpty $App.Devices[$di]
        return
    }
    if (-not $sc) { [void](Show-Msg (T 'errNoImage') 'error'); return }
    if ($di -lt 0 -or $di -ge $App.Devices.Count) { [void](Show-Msg (T 'errNoDevice') 'error'); return }
    $dev  = $App.Devices[$di]
    $mode = Get-Mode
    $layout = Get-EffectiveLayout

    $extras = @(Get-ActiveExtras)

    # never write to the disk that holds the source image (or an extra WinPE ISO)
    foreach ($ip in @($App.ImagePath) + @($extras | ForEach-Object { $_.Path })) {
        try {
            $q = [IO.Path]::GetPathRoot($ip).TrimEnd('\')
            if ($q -cmatch '^[A-Za-z]:$') {
                $pn = (Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber
                if ($pn -eq $dev.Number) { [void](Show-Msg (T 'errSameDisk') 'error'); return }
            }
        } catch {}
    }
    foreach ($x in $extras) { if (-not (Test-Path -LiteralPath $x.Path)) { [void](Show-Msg (T 'errXpGone' $x.Path) 'error'); return } }

    if ($mode -eq 'wtg' -and $sc.Kind -eq 'winpe') { [void](Show-Msg (T 'errWtgNeedsWin') 'error'); return }
    if ($mode -eq 'setup' -and $sc.Kind -eq 'wimonly') { [void](Show-Msg (T 'errNeedsBoot') 'error'); return }
    if ($layout -eq 'dual' -and -not (Test-DualPossible)) { [void](Show-Msg (T 'errFat32Big') 'error'); return }

    $ed = $null
    if ($sc.Editions.Count) { $ed = $sc.Editions[0] }
    if ($mode -eq 'wtg') {
        if ($sc.Editions.Count -gt 1) { $ed = Show-EditionDialog; if (-not $ed) { return } }
        if ($dev.Removable -and (Show-Msg (T 'wtgRemovable') 'warn' 'YesNo') -ne 'Yes') { return }
    }

    # Windows Setup ISOs among the extras: they get the setup options of a main Windows image. One AutoUnattend.xml
    # serves them all: the newest build decides the options shown, and it holds a section for each architecture.
    $winX = @($extras | Where-Object { $_.IsWin })
    $uxBuild = 0; $uxArchs = @()
    if ($sc.Kind -ne 'winpe') { $uxBuild = [int]$sc.Build; $uxArchs += [string]$sc.Arch }
    foreach ($x in $winX) {
        $uxBuild = [math]::Max($uxBuild, [int]$x.Build)
        $uxArchs += @(([string]$x.Arch) -split '\+' | Where-Object { $_ })
    }
    $uxArch = (@($uxArchs | Where-Object { $_ } | Sort-Object -Unique) -join '+'); if (-not $uxArch) { $uxArch = 'amd64' }

    $ux = $null
    if ($sc.Kind -ne 'winpe' -or $winX.Count) {
        $ux = Show-UXDialog $mode $uxBuild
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
        if ($ux.Custom) { $custom = $ux.CustomPath } else { $xml = New-UnattendXml $ux $uxArch $mode }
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
        Arch = $sc.Arch; AppVersion = $AppVersion; Extras = $null; XpTimeout = [int]$App.XpTimeout; XpMainName = (Get-XpMainName)
    }
    if ($ed) { $prm.Index = $ed.Index; $prm.ImageSize = $ed.Size }
    if ($extras.Count) {
        # only the entries and tools chosen for each ISO; its other WIMs are not copied at all
        $prm.Extras = @(foreach ($x in $extras) {
            $ents = @(Get-XpChosen $x 'Entries' 'e')
            [pscustomobject]@{ Path = $x.Path; Name = $x.Name; IsWin = [bool]$x.IsWin; IsDefault = [bool]($App.XpDefault -and $x.Path -ieq $App.XpDefault)
                               Entries = @(foreach ($e in $ents) { $e | Select-Object * })
                               Tools = @(foreach ($t in @(Get-XpChosen $x 'Tools' 't')) { $t | Select-Object * })
                               AllWims = @($x.Entries | ForEach-Object { $_.Wim } | Sort-Object -Unique) }
        })
        Set-XpMenuNames $prm.Extras
    }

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
    foreach ($x in @($prm.Extras)) { if ($x) { foreach ($e in $x.Entries) { Write-Log (T 'logXpPlan' $e.Menu $e.Fw.ToUpperInvariant() $e.Arch $e.Wim $x.Path) } } }

    Set-Busy $true
    Set-Status (T 'stPrepare')
    Start-Worker $WorkerProcess $prm $OnProcessDone
}

# empty drive: the UEFI:NTFS layout (hidden UEFI:NTFS partition + empty NTFS/exFAT partition), nothing copied
function Start-CreateEmpty($Dev) {
    if ((Show-Msg (T 'warnErase' (Get-EraseText $Dev)) 'warn' 'OKCancel' (T 'btnContinue')) -ne 'OK') { return }
    $fs = 'NTFS'; if ($segFS.SelectedIndex -eq 1) { $fs = 'exFAT' }
    $label = $fldLabel.Text.Trim(); if (-not $label) { $label = 'WINBOOT' }
    $maxLen = 32; if ($fs -eq 'exFAT') { $maxLen = 15 }
    if ($label.Length -gt $maxLen) { $label = $label.Substring(0, $maxLen) }
    $scheme = 'MBR'; if ($segScheme.SelectedIndex -eq 1) { $scheme = 'GPT' }
    $prm = @{
        Disk = $Dev.Number; Layout = 'uefintfs'; Kind = 'empty'; Scheme = $scheme; FS = $fs
        Cluster = $ClusterVals[[math]::Max(0, $dropCluster.SelectedIndex)]; Label = $label; Quick = $tgQuick.Checked
        ImagePath = $null; IsIso = $false; InstallRel = $null; Index = 0; ImageSize = 0
        UnattendXml = $null; OfflineXml = $null; CustomXml = $null; AutoCmd = $false; AutoCmdB64 = $null; BootWimBypass = $false
        UefiB64 = $UefiNtfsB64; UefiSha = $UefiNtfsSha256
        Arch = $null; AppVersion = $AppVersion; Extras = $null; XpTimeout = 0; XpMainName = $null
    }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logDev' $Dev.Display)
    Write-Log (T 'logMode' (T 'tgEmpty') (T 'layUefi') $scheme $fs $dropCluster.SelectedText $label $prm.Quick)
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
            $txt = T 'stDone'; if ($sync.DoneText) { $txt = [string]$sync.DoneText }
            $col = [W10SD.Theme]::Ok; if ($sync.DoneWarn) { $col = [W10SD.Theme]::Warn }
            Set-Status $txt $col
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
$btnExtras.Add_Click({ Show-XpDialog })
$btnIso.Add_Click({ Start-IsoCreate })
$dropDevice.add_Changed({ Update-DeviceInfo; Update-Rules })
$tgHDD.add_CheckedChanged({ Set-Setting 'ListHDD' ([int]$tgHDD.Checked); if ($Form.IsHandleCreated) { Refresh-Devices } })
$tgVHD.add_CheckedChanged({ Set-Setting 'ListVHD' ([int]$tgVHD.Checked); if ($Form.IsHandleCreated) { Refresh-Devices } })
$segMode.add_Changed({ Update-Rules })
$segLayout.add_Changed({ Update-Rules })
$tgEmpty.add_CheckedChanged({
    if ($tgEmpty.Checked -and -not $fldLabel.Text.Trim()) { $fldLabel.Text = 'WINBOOT' }
    if (-not $App.Busy) {
        if ($tgEmpty.Checked -or -not $App.Scan) { Set-Status (T 'ready') ([W10SD.Theme]::Ok) }
        else { Set-Status (T 'scanOk' ([IO.Path]::GetFileName([string]$App.ImagePath))) ([W10SD.Theme]::Ok) }
    }
    Update-ImageInfo; Update-Rules
})
$btnStart.Add_Click({ Start-Create })
$btnClose.Add_Click({ if ($App.Busy) { [void](Request-Cancel) } else { $Form.Close() } })
$btnLang.Add_Click({ $LangMenu.Show($btnLang, (New-Object System.Drawing.Point(0, ($btnLang.Height + (P 2))))) })
$btnAbout.Add_Click({ Show-About })
$btnTheme.Add_Click({
    $light = -not [W10SD.Theme]::Light
    [W10SD.Theme]::Switch($light, [System.Windows.Forms.Control[]]@($Form, $LogForm, $LangMenu))
    Set-ThemeGlyph
    Set-Setting 'Theme' $(if ($light) { 'light' } else { 'dark' })
})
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
