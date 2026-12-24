# PC backup (main menu, 6): saves what matters before Windows is reset, and puts it back afterwards. menu.ps1 loads this file.
# Not the same as Backup (key U), which is an encrypted copy of the kit's own files. This one has no password, by the owner's choice.
# A backup is a plain folder: Summary.txt, backup.json (what and where), files.tsv (each file with its SHA-256), files\ and apps\.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.
. (Join-Path $PSScriptRoot 'pcbackup-engine.ps1')      # looks, copies, checks
. (Join-Path $PSScriptRoot 'pcbackup-apps.ps1')        # the table of apps, and what can be saved
. (Join-Path $PSScriptRoot 'pcbackup-page.ps1')        # the main page
. (Join-Path $PSScriptRoot 'pcbackup-find.ps1')        # finding a file by name

$PcbFile   = Join-Path $Data 'pcbackup.json'      # your choices, for next time
$PcbFolder = 'PC backups'                         # next to Start.bat, or at the top of another drive
$PcbSpare  = 100MB                                # always left free on a drive

# ---------------------------------------------------------------- places on this PC
function Get-PcbPlaces {
    # The names under which files are remembered, so they find their way back under another user name. Tests set $PcbPlaces.
    if ($script:PcbPlaces) { return $script:PcbPlaces }
    $script:PcbPlaces = [ordered]@{
        Documents = [KitPc]::KnownFolder('FDD39AD0-238F-46AF-ADB4-6C85480369C7'); Desktop = [KitPc]::KnownFolder('B4BFCC3A-DB2C-424C-B029-7FE99A87C641')
        Downloads = [KitPc]::KnownFolder('374DE290-123F-4565-9164-39C4925E467B'); Pictures = [KitPc]::KnownFolder('33E28130-4E1E-4676-835A-98395C3BC3BB')
        Music = [KitPc]::KnownFolder('4BD8D571-6D19-48D3-BE97-422220080E43'); Videos = [KitPc]::KnownFolder('18989B1D-99B5-455B-841C-AB7C74E4DDFC')
        Roaming = [KitPc]::KnownFolder('3EB685DB-65F9-4CF6-A03A-E3EF65729F3D'); Local = [KitPc]::KnownFolder('F1B32785-6FBA-4FCF-9D55-7B8E7F157091')
        OneDrive = $(if ($env:OneDrive) { $env:OneDrive } else { Join-Path $env:USERPROFILE 'OneDrive' }); Profile = $env:USERPROFILE
    }
    $script:PcbPlaces
}
function ConvertTo-PcbPlace($path) {
    $places = Get-PcbPlaces; $path = "$path".TrimEnd('\'); if ($path -match '^[A-Za-z]:$') { $path += '\' }
    foreach ($k in $places.Keys) {
        $p = "$($places[$k])".TrimEnd('\'); if (-not $p) { continue }
        if ($path -eq $p) { return @{ token = $k; rel = '' } }
        if ($path.StartsWith("$p\", [StringComparison]::OrdinalIgnoreCase)) { return @{ token = $k; rel = $path.Substring($p.Length + 1) } }
    }
    @{ token = ''; rel = $path }
}
function Get-PcbTarget($root) {
    # Where a saved folder goes on this PC. A drive that is not here any more becomes a folder in Documents.
    $places = Get-PcbPlaces; $rel = "$($root.rel)"
    if ($root.token) {
        if (-not $places[$root.token] -or $rel -match '(^|\\)\.\.?(\\|$)|[:/]') { throw "The list in this backup is damaged: $($root.id)" }
        if ($rel) { return (Join-Path $places[$root.token] $rel) } else { return $places[$root.token] }
    }
    if ($rel -match '^([A-Za-z]:)\\' -and $rel -notmatch '(^|\\)\.\.?(\\|$)' -and [IO.Directory]::Exists("$($Matches[1])\")) { return $rel }
    Join-Path $places.Documents "From backup\$(Get-TaskName $root.id)"
}

# ---------------------------------------------------------------- where it goes
function Get-PcbBase($cfg) { if ($cfg.dest) { "$($cfg.dest)" } else { Join-Path $Top $PcbFolder } }
function Test-PcbReset($path) { [KitPc]::Volume($path) -eq [KitPc]::Volume("$env:SystemDrive\") }      # Windows is on this drive
function Get-PcbDisk($path) {
    # The number of the disk a drive letter is on, or nothing.
    try { (Get-Partition -DriveLetter ([KitPc]::Volume($path).Substring(0, 1)) -ErrorAction Stop).DiskNumber } catch { }
}
function Find-PcbBackups($cfg, $extra) {
    # Every backup on this stick, in the chosen place, and at the top of other drives. Newest first.
    $where = @(Get-PcbBase $cfg; Join-Path $Top $PcbFolder; $extra; [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -ne 'CDRom' -and $_.IsReady } | ForEach-Object { Join-Path $_.RootDirectory.FullName $PcbFolder }) | Where-Object { $_ } | Select-Object -Unique
    @(foreach ($d in $where) { foreach ($f in @($d; Get-ChildItem -LiteralPath $d -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })) {
        $j = Join-Path $f 'backup.json'
        if ([IO.File]::Exists($j)) { try { $b = [IO.File]::ReadAllText($j) | ConvertFrom-Json; if ($b.kind -eq 'pc-backup') { @{ dir = $f; info = $b } } } catch { } }
    } }) | Sort-Object { "$($_.info.changed)" } -Descending
}
function Select-PcbDrive($cfg) {
    $page = New-ListPage 'Where to save it'
    while ($true) {
        $drives = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -in 'Fixed', 'Removable', 'Network' -and $_.IsReady })
        $rows = @($drives | ForEach-Object {
            $r = $_.RootDirectory.FullName; $stick = $r.TrimEnd('\') -eq $Drive; $bad = Test-PcbReset $r
            $what = if ($bad) { 'Windows is on this drive. A reset erases it, and the backup with it.' } elseif ($stick) { 'This stick.' } else { "$(if ($_.DriveType -eq 'Fixed') { 'A drive in or on this PC.' } else { 'Another drive.' })" }
            if ($_.DriveFormat -eq 'FAT32') { $what += ' It is FAT32: files over 4 GB do not fit on it.' }
            @{ name = "$r  $(Get-Cut $_.VolumeLabel 20)"; text = "$(Format-Size $_.AvailableFreeSpace) free of $(Format-Size $_.TotalSize)$(if ($bad) { ', NOT SAFE' })"; mark = $(if ($stick) { '*' } else { ' ' }); paint = $C.accent; more = $what }
        })
        $key = Read-ListPage $page $rows @('Enter = use this drive', 'T = type a folder', 'Esc = back') 'T' 3 "Now: $(Get-PcbBase $cfg)"
        if ($key -eq 'Esc') { return }
        $page.shown = $null
        if ($key -eq 'T') { Show-Page 'Where to save it'; try { $to = Select-Folder } catch [KitBack] { continue }; if (-not $to) { continue }; if ((Split-Path -Leaf $to) -ne $PcbFolder) { $to = Join-Path $to $PcbFolder } }
        else { $r = $drives[$page.at].RootDirectory.FullName; $to = if ($r.TrimEnd('\') -eq $Drive) { '' } else { Join-Path $r $PcbFolder } }
        $full = if ($to) { $to } else { Join-Path $Top $PcbFolder }
        if (-not (Confirm-PcbDrive $full)) { continue }
        $cfg.dest = $to; Write-Json $PcbFile $cfg; return
    }
}
function Confirm-PcbDrive($full) {
    # True when it is safe, or when you say yes to the warning.
    if (Test-PcbReset $full) {
        Show-Page 'This drive will be erased'
        Out-Wrapped "Windows is on this drive ($([KitPc]::Volume($full))). When Windows is reset, everything on it can be erased, and this backup too." $C.red
        Out-Wrapped 'Only use it if you copy the backup to another place before the reset.'
        try { return ((Ask 'Type yes to use this drive anyway. Esc = choose another one') -eq 'yes') } catch [KitBack] { return $false }
    }
    $a = Get-PcbDisk $full; $b = Get-PcbDisk "$env:SystemDrive\"
    if ($null -ne $a -and $a -eq $b) {
        Show-Page 'Same disk as Windows'
        Out-Wrapped 'This drive is a part of the same disk that Windows is on. A reset that clears all drives erases it too.' $C.highlight
        Out-Wrapped 'If you go on: choose "Only the drive where Windows is installed" when you reset. Another stick or disk is safer.'
        try { return ((Ask 'Type yes to use it. Esc = choose another one') -eq 'yes') } catch [KitBack] { return $false }
    }
    $true
}

# ---------------------------------------------------------------- the list of apps
function Get-PcbApps {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    @(foreach ($k in $keys) { foreach ($i in @(Get-ChildItem -LiteralPath $k -ErrorAction SilentlyContinue)) {
        if ($i.GetValue('DisplayName') -and $i.GetValue('SystemComponent') -ne 1 -and -not $i.GetValue('ParentKeyName')) { "$($i.GetValue('DisplayName'))   $($i.GetValue('DisplayVersion'))".Trim() }
    } }) | Sort-Object -Unique
}
function Get-PcbWinget { if ($script:PcbWinget) { return $script:PcbWinget }; (Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
function Get-PcbPackages($file) { @(([IO.File]::ReadAllText($file) | ConvertFrom-Json).Sources | ForEach-Object { $_.Packages } | Where-Object { $_.PackageIdentifier } | ForEach-Object { "$($_.PackageIdentifier)" }) }
function Save-PcbApps($dir, [scriptblock]$Tick) {
    # Returns @{ list; winget; note }. The plain list is always made, so there is one without winget too.
    $to = Join-Path $dir 'apps'; [void][IO.Directory]::CreateDirectory($to); $out = @{ list = 0; winget = 0; note = '' }
    $apps = @(Get-PcbApps); $store = @(try { Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and $_.SignatureKind -eq 'Store' } | ForEach-Object { $_.Name } | Sort-Object -Unique } catch { })
    $code = @(foreach ($e in '.vscode', '.cursor') { try { ([IO.File]::ReadAllText((Join-Path (Get-PcbPlaces).Profile "$e\extensions\extensions.json")) | ConvertFrom-Json) | ForEach-Object { $_.identifier.id } } catch { } }) | Sort-Object -Unique
    $text = @("Apps on $env:COMPUTERNAME, $([DateTime]::Now.ToString('d MMM yyyy HH:mm'))", ''; $apps; if ($store) { '', 'From the Microsoft Store:'; $store }; if ($code) { '', 'Extensions of VS Code or Cursor:'; $code })
    $file = Join-Path $to 'installed apps.txt'; [IO.File]::WriteAllLines($file, [string[]]$text, $Utf8)
    if ([IO.File]::ReadAllLines($file).Count -ne $text.Count) { throw 'The list of apps could not be read back from that drive.' }
    $out.list = $apps.Count + $store.Count
    $exe = Get-PcbWinget
    if (-not $exe) { $out.note = 'winget is not on this PC, so there is only the plain list. Install from that by hand.'; return $out }
    $new = Join-Path $to 'winget.new'; $json = Join-Path $to 'winget.json'; Remove-Item -LiteralPath $new -ErrorAction SilentlyContinue
    try {
        # Only the source "winget": the Store one wants you to accept terms first.
        $info = New-Object Diagnostics.ProcessStartInfo $exe, "export -o `"$new`" -s winget --include-versions --disable-interactivity" -Property @{ UseShellExecute = $false; CreateNoWindow = $true; RedirectStandardOutput = $true }
        $p = [Diagnostics.Process]::Start($info); $read = $p.StandardOutput.ReadToEndAsync(); $clock = [Diagnostics.Stopwatch]::StartNew()
        while (-not $p.WaitForExit(100)) { if ($Tick) { & $Tick }; if ($clock.Elapsed.TotalSeconds -gt 180) { $p.Kill(); throw 'it took too long' } }
        [void]$read.Wait(2000); $n = @(Get-PcbPackages $new).Count; if (-not $n) { throw 'it found nothing' }
        Move-Item -LiteralPath $new -Destination $json -Force; $out.winget = $n
    } catch { Remove-Item -LiteralPath $new -ErrorAction SilentlyContinue; $out.note = "winget could not make its list ($($_.Exception.Message)), so there is only the plain list." }
    $out
}

# ---------------------------------------------------------------- the pages of a backup
function Format-Span($s) { if ($s -lt 50) { 'under a minute' } elseif ($s -lt 5400) { "about $([Math]::Max(1, [Math]::Round($s / 60))) min" } else { "about $([Math]::Round($s / 3600, 1)) hours" } }
function Format-Many($n, $word = 'file') { "$('{0:N0}' -f $n) $word$(if ($n -ne 1) { 's' })" }
function Get-PcbSeconds($scan, $speed, [switch]$Need) { if ($Need) { $scan.NeedBytes / $speed[0] + $scan.NeedFiles * $speed[1] } else { $scan.Bytes / $speed[0] + $scan.Count * $speed[1] } }
function Write-PcbInfo($dir, $info) {
    $info.changed = [DateTime]::Now.ToString('s'); $file = Join-Path $dir 'backup.json'
    [IO.File]::WriteAllText("$file.new", ($info | ConvertTo-Json -Depth 8), $Utf8)
    if ([IO.File]::Exists($file)) { [IO.File]::Replace("$file.new", $file, [NullString]::Value) } else { [IO.File]::Move("$file.new", $file) }
}
function Show-PcbRun($run, $title, $speed) {
    # The page while files are being copied. Esc stops after the block of the moment.
    Show-Page $title; $shown = @{}; $size = Get-Size; $clock = [Diagnostics.Stopwatch]::StartNew(); $stop = $false; $ask = $false
    while (-not $run.Finished) {
        if ($size -ne (Get-Size)) { $size = Get-Size; Show-Page $title; $shown = @{} }
        $wide = [Math]::Max(30, [Math]::Min(96, [Console]::WindowWidth - 4)); $share = if ($run.Total) { [Math]::Min(1, $run.Bytes / $run.Total) } elseif ($run.TotalFiles) { $run.Files / $run.TotalFiles } else { 0 }
        $left = ''; $t = $clock.Elapsed.TotalSeconds
        if ($speed -and $t -gt 4) {      # what the drive really does, compared with what was expected of it
            $guess = { param($b, $f) $b / $speed[0] + $f * $speed[1] }; $did = & $guess $run.CopiedBytes $run.Copied
            $factor = if ($did -gt 2) { [Math]::Max(0.1, $t / $did) } else { 1 }
            $left = "$(Format-Span ((& $guess ($run.Total - $run.Bytes) ($run.TotalFiles - $run.Files)) * $factor)) left"
        }
        $bar = [int]($share * 40); $bad = $run.Notes.Count
        $lines = @("$($C.white)$(Get-Cut $run.PartNow $wide)", '', "$($C.accent)$($Block * $bar)$($C.dim)$($Shade * (40 - $bar))$($C.white)  $([Math]::Floor($share * 100))%",
            "$($C.text)$('{0:N0}' -f $run.Files) of $(Format-Many $run.TotalFiles)     $(Format-Size $run.Bytes) of $(Format-Size $run.Total)     $left", '',
            "$($C.dim)$(Get-Cut $run.Now $wide)", $(if ($bad) { "$($C.highlight)$(Format-Many $bad) with a note so far. The list comes at the end." } else { '' }), '',
            "$($C.text)You can walk away. Keep the lid open, the charger in and the drive connected.",
            $(if ($ask) { "$($C.highlight)Stop now? Y = stop. What is done stays, and you can go on later. Any other key = go on" } elseif ($stop) { "$($C.highlight)Stopping..." } else { "$($C.dim)Esc = stop. You can go on later from where it was." }))
        $new = ''; for ($i = 0; $i -lt $lines.Count; $i++) { if ($shown[$i] -cne $lines[$i]) { $shown[$i] = $lines[$i]; $new += "$(At (6 + $i) 3)$($lines[$i])$E[K" } }
        if ($new) { Out-Raw "$E[?25l$new$($C.text)" }
        while ([Console]::KeyAvailable) { $k = [Console]::ReadKey($true); if ($ask) { if ($k.Key -eq 'Y') { $run.Stop = $true; $stop = $true }; $ask = $false } elseif ($k.Key -eq 'Escape' -and -not $stop) { $ask = $true } }
        Start-Sleep -Milliseconds 120
    }
}
function Get-PcbNotes($notes, $max = 300) {
    # Grouped by reason, for the summary.
    foreach ($g in @($notes | Group-Object { $_.Why } | Sort-Object Count -Descending)) {
        "  $($g.Name): $($g.Count)"; foreach ($n in @($g.Group | Select-Object -First $max)) { "    $($n.Path)" }; if ($g.Count -gt $max) { "    ... and $($g.Count - $max) more" }
    }
}
function Write-PcbSummary($dir, $info, $parts, $all, $run, $apps, $bad, $speedNote) {
    # Counts come from files.tsv on the drive, not from memory.
    $list = [KitPc]::Load((Join-Path $dir 'files.tsv')); $per = @{}; foreach ($i in $list.Values) { if (-not $i.Folder) { if (-not $per[$i.Root]) { $per[$i.Root] = @(0, [long]0) }; $per[$i.Root][0]++; $per[$i.Root][1] += $i.Size } }
    $notes = @($parts | ForEach-Object { $_.scan.Notes } | ForEach-Object { $_ }) + @($run.Notes); $n = 0; $b = [long]0; foreach ($v in $per.Values) { $n += $v[0]; $b += $v[1] }
    $short = @($all | Where-Object { $_.room } | ForEach-Object { $_.name }) -join ', '
    $head = switch ($run.State) { 'done' { if ($bad.Count) { "FINISHED, BUT NOT EVERYTHING IS SAVED ($($bad.Count)). What is missing is listed first." } elseif ($short) { "NOT EVERYTHING IS SAVED. There was no room for: $short. The rest is saved and checked." } else { 'COMPLETE. Everything you chose is saved, and every copy was read back and compared.' } } default { 'NOT COMPLETE. It was stopped before the end. Start PC backup again to go on.' } }
    $text = @("Backup of $($info.pc), user $($info.user)", "Started $($info.made), last changed $([DateTime]::Now.ToString('s'))", '', $head, "In this backup: $(Format-Many $n), $(Format-Size $b)", '',
        'There is no password on this backup. Anyone who finds this drive can read it.', ''
        if ($bad.Count) { "NOT SAVED ($($bad.Count))"; Get-PcbNotes $bad 5000; '' }
        'SAVED'
        if ($apps) { "  Apps: $($apps.list) names$(if ($apps.winget) { ", $($apps.winget) of them can be installed again by winget" })"; if ($apps.note) { "    $($apps.note)" } }
        foreach ($p in $parts) { if ($p.id -eq 'apps') { continue }; $c = 0; $s = [long]0; foreach ($r in $p.roots) { if ($per[$r.id]) { $c += $per[$r.id][0]; $s += $per[$r.id][1] } }; "  $($p.name): $(if ($p.scan.Inside) { "saved with $($p.scan.Inside)" } else { "$(Format-Many $c), $(Format-Size $s)" })" }
        ''
        'NOT CHOSEN'
        foreach ($p in $all) { if ($p.id -notin @($parts | ForEach-Object { $_.id })) { "  $($p.name)$(if ($p.scan -and $p.scan.Done -and $p.id -ne 'apps') { ": $(Format-Many $p.scan.Count), $(Format-Size $p.scan.Bytes)" })$(if ($p.room) { ' (there was not enough room)' })" } }
        ''
        'LEFT OUT ON PURPOSE: passwords, keys and sign-ins. Save these another way.'
        Get-PcbSecrets | ForEach-Object { "  $_" }
        Get-PcbNotes @($notes | Where-Object { $_.Kind -eq 'secret' })
        '  A file in which you typed passwords yourself is NOT recognised: it is copied like any other.'
        ''
        'SKIPPED'
        Get-PcbNotes @($notes | Where-Object { $_.Kind -in 'cloud', 'again', 'link' })
        ''
        'PUTTING IT BACK'
        '  Start the kit, 6 Backup, R. Or copy files by hand from the folder "files".'
        '  Firefox: Bookmarks, Manage bookmarks, Import and Backup, Restore, and choose the newest file from "files\Bookmarks Firefox ...".')
    $file = Join-Path $dir 'Summary.txt'; [IO.File]::WriteAllLines($file, [string[]]$text, (New-Object Text.UTF8Encoding $true)); $file
}
function Show-PcbNotes($title, $intro, $notes, $dir, $paint) {
    $page = New-ListPage $title
    $rows = @($notes | Select-Object -First 500 | ForEach-Object { @{ name = (Get-Cut (Split-Path -Leaf $_.Path) 40); text = $_.Why; more = "$($_.Path)`n$($_.Why)" } })
    while ($true) {
        $key = Read-ListPage $page $rows @('T = the whole summary', 'O = open the folder', 'Esc = back') 'TO' 4 $intro
        if ($key -eq 'Esc') { return }
        if ($key -eq 'O') { Invoke-Item -LiteralPath $dir } elseif ($key -eq 'T') { $s = @(Get-ChildItem -LiteralPath $dir -Filter '*.txt' -File | Sort-Object LastWriteTime -Descending)[0]; if ($s) { Invoke-Item -LiteralPath $s.FullName } }
    }
}
function Invoke-PcBackup($all, $parts, $cfg, $last) {
    # The plan, then the copying, then the summary. With $last that backup is brought up to date, and the plan is the only question.
    $base = if ($last) { Split-Path $last.dir } else { Get-PcbBase $cfg }; if (-not $last -and -not (Confirm-PcbDrive $base)) { return }
    Show-Page 'Before it starts'; Say-Line 'Trying out how fast that drive is...' $C.dim
    [void][IO.Directory]::CreateDirectory($base); $speed = [KitPc]::Measure($base); $fat = [KitPc]::Format($base) -like 'FAT*'; $cfg.speed[[KitPc]::Volume($base)] = $speed; Write-Json $PcbFile $cfg
    # Going on with an earlier one of this PC copies only what is new or changed.
    $dir = $null; $info = $null; $old = if ($last) { $last } else { @(Find-PcbBackups $cfg | Where-Object { (Split-Path $_.dir) -eq $base -and $_.info.pc -eq $env:COMPUTERNAME -and $_.info.user -eq $env:USERNAME })[0] }
    if ($last) { $dir = $last.dir } elseif ($old) {
        Show-Page 'There is a backup already'
        $done = $old.info.state -eq 'done'
        Out-Wrapped "$(if ($done) { 'Finished' } else { 'Not finished' }): $($old.dir)" $(if ($done) { $C.green } else { $C.highlight })
        Out-Wrapped $(if ($done) { 'You can bring it up to date: only new and changed files are copied, and a changed file takes the place of its older copy.' } else { 'You can go on with it: files that are already there are not copied again.' })
        $pick = Ask "Enter = $(if ($done) { 'bring it up to date' } else { 'go on with it' })     N = make a new one     Esc = back"
        if ($pick -eq '0') { return }; if ($pick -ne 'n') { $dir = $old.dir }
    }
    if (-not $dir) { $name = "$(Get-TaskName $env:COMPUTERNAME) $([DateTime]::Now.ToString('yyyy-MM-dd HHmm'))"; $dir = Join-Path $base $name; $k = 2; while (Test-Path -LiteralPath $dir) { $dir = Join-Path $base "$name ($k)"; $k++ } }
    $cover = { $scans = [KitPcPart[]]@($parts | ForEach-Object { $_.scan }); [KitPc]::Cover($scans, [bool[]]@($parts | ForEach-Object { $true })) }
    [KitPc]::Plan([KitPcPart[]]@($parts | ForEach-Object { $_.scan }), $dir, $fat); . $cover
    $page = New-ListPage $(if ($last) { 'Update the last backup' } else { 'The plan' }); $open = @(Get-PcbOpenApps @($parts | ForEach-Object { $_.id }))
    while ($true) {
        $free = [KitPc]::Free($base); $need = [long]0; $time = 0; $big = 0; $count = 0
        foreach ($p in $parts) { $need += $p.scan.NeedBytes; $count += $p.scan.NeedFiles; $time += Get-PcbSeconds $p.scan $speed -Need; $big += $p.scan.TooBig }
        $fits = $need + $PcbSpare -le $free
        $rows = @($parts | ForEach-Object { $s = $_.scan; @{ name = $_.name; text = $(if ($_.id -eq 'apps') { 'a list' } elseif ($s.Inside) { "saved with $($s.Inside)" } elseif (-not $s.NeedFiles) { if ($s.Count) { 'already saved' } else { 'nothing in it' } } else { "$(Format-Many $s.NeedFiles), $(Format-Size $s.NeedBytes), $(Format-Span (Get-PcbSeconds $s $speed -Need))" })
            more = "$($_.info)$(if ($s.TooBig) { "`n$(Format-Many $s.TooBig) over 4 GB cannot go on this drive (FAT32) and will be listed as not saved." })" } })
        $not = @($all | Where-Object { $_.id -notin @($parts | ForEach-Object { $_.id }) -and $_.scan.Count } | ForEach-Object { $_.name })
        $intro = "To: $dir`n$(Format-Many $count 'new or changed file'). Needs $(Format-Size $need) of the $(Format-Size $free) that is free, $(Format-Span $time). $(if ($fits) { 'It fits.' } else { "TOO BIG: $(Format-Size ($need + $PcbSpare - $free)) short." })`nThere is no password on it: anyone who finds the drive can read this backup.$(if ($not) { "`nNOT in it: $(Get-Cut ($not -join ', ') 220)" })$(if ($last -and (Test-PcbReset $base)) { "`nCAREFUL: Windows is on this drive, so a reset erases this backup too." })$(if ($open) { "`nOpen now: $($open -join ', '). Close first, for a clean copy." })"
        $key = Read-ListPage $page $rows @($(if ($fits) { 'S = start' } else { 'F = only the parts that fit' }), 'Esc = back, to choose again') 'SF' 3 $intro
        if ($key -eq 'Esc') { return }
        if ($key -eq 'S' -and $fits) { break }
        if ($key -eq 'F' -and -not $fits) {
            $room = $free - $PcbSpare; $keep = @(foreach ($p in $parts) { if ($p.scan.NeedBytes -le $room) { $room -= $p.scan.NeedBytes; $p } else { $p.room = $true } })
            if ($keep.Count) { $parts = $keep; . $cover }
        }
    }
    [void][IO.Directory]::CreateDirectory($dir)
    # Parts of an earlier run stay in the list, because their files are still in the backup.
    $mine = @($parts | ForEach-Object { @{ id = $_.id; name = $_.name; roots = @($_.roots | ForEach-Object { @{ id = $_.id; token = $_.token; rel = $_.rel } }) } })
    $have = @($mine | ForEach-Object { $_.roots } | ForEach-Object { $_.id }); $keep = @()
    if ($old -and $old.dir -eq $dir) { foreach ($p in $old.info.parts) {      # also folders of a chosen part that are not on this PC now
        $more = @($p.roots | Where-Object { $_.id -and $_.id -notin $have }); $same = @($mine | Where-Object { $_.id -eq $p.id })[0]
        if ($same) { $same.roots = @($same.roots) + $more } elseif ($more.Count -or $p.id -eq 'apps') { $keep += @{ id = $p.id; name = $p.name; roots = $more } }
    } }
    $info = @{ kind = 'pc-backup'; version = 1; pc = $env:COMPUTERNAME; user = $env:USERNAME; made = $(if (($old -and $old.dir -eq $dir)) { "$($old.info.made)" } else { [DateTime]::Now.ToString('s') }); state = 'running'; chosen = @($parts | ForEach-Object { $_.id }); parts = @($mine) + $keep }
    Write-PcbInfo $dir $info; $script:PcbRan = $true      # the page counts again afterwards
    $apps = $null
    if ('apps' -in @($parts | ForEach-Object { $_.id })) {
        Show-Page 'PC backup'; Say-Line 'Making the list of your apps. This can take a minute...' $C.dim
        try { $apps = Save-PcbApps $dir } catch { $apps = @{ list = 0; winget = 0; note = "The list could not be made: $($_.Exception.Message)" } }
    }
    $scans = [KitPcPart[]]@($parts | Where-Object { $_.roots.Count } | ForEach-Object { $_.scan })
    $run = [KitPc]::Backup($scans, $dir, $fat, 20MB)
    try { Show-PcbRun $run 'PC backup' $speed } finally { $run.Stop = $true; while (-not $run.Finished) { Start-Sleep -Milliseconds 50 } }
    $gone = $run.State -eq 'gone' -or -not [IO.Directory]::Exists($dir)
    if ($gone) { Show-Page 'The drive went away'; Out-Wrapped 'The backup drive is not there any more, so the backup is NOT complete. Connect it again and start PC backup again: it goes on from where it was.' $C.red; Wait-Key; return }
    # Things that were looked at but could not even be listed count too, and so does a list of apps that failed.
    $bad = @(@($scans | ForEach-Object { $_.Notes } | ForEach-Object { $_ }) + @($run.Notes) | Where-Object { $_.Kind -eq 'fail' })
    foreach ($s in $scans) { if ($s.Error) { $bad += New-Object KitPcNote -Property @{ Part = $s.Name; Path = $s.Name; Why = "could not be looked through: $($s.Error)"; Kind = 'fail' } } }
    if ($apps -and -not $apps.list) { $bad += New-Object KitPcNote -Property @{ Part = 'Apps'; Path = 'List of your apps'; Why = $apps.note; Kind = 'fail' } }
    if ($run.State -eq 'error') { $bad += New-Object KitPcNote -Property @{ Part = ''; Path = 'The backup'; Why = "stopped early: $($run.Error)"; Kind = 'fail' } }
    $info.state = if ($run.State -eq 'done') { 'done' } else { 'stopped' }; $short = @($all | Where-Object { $_.room } | ForEach-Object { $_.name }); $info.bad = $bad.Count + $short.Count
    [void](Write-PcbSummary $dir $info $parts $all $run $apps $bad); Write-PcbInfo $dir $info
    if ($run.State -eq 'done' -and -not $info.bad) { Say 'Your backup is complete.' } elseif ($run.State -eq 'done') { Say 'The backup is finished, but not everything is saved.' }
    if ($bad.Count) {
        $extra = if ($run.State -eq 'done') { 'Finished' } else { 'Stopped' }
        Show-PcbNotes "$($bad.Count) not saved" "$extra. Saved now: $(Format-Many $run.Copied), $(Format-Size $run.CopiedBytes). Already there: $('{0:N0}' -f $run.Old).$(if ($short.Count) { " No room for: $($short -join ', ')." })`nThese are NOT in the backup. Fix what you can and start again: only these are tried again." $bad $dir; return
    }
    Show-Page $(if ($run.State -ne 'done') { 'Stopped' } elseif ($short.Count) { 'Finished, not everything fits' } else { 'Backup complete' })
    if ($short.Count) { Out-Wrapped "NOT saved, because there was no room: $($short -join ', '). Use a bigger drive for these." $C.red }
    if ($run.State -eq 'done') { Out-Wrapped "$(if ($short.Count) { 'The other parts are' } else { 'Everything you chose is' }) saved. Every new copy was read back from the drive and compared with the original." $C.green } else { Out-Wrapped 'NOT complete. Start PC backup again to go on from here.' $C.highlight }
    Say-Line; Say-Line "Saved now: $(Format-Many $run.Copied), $(Format-Size $run.CopiedBytes)     Already there: $('{0:N0}' -f $run.Old)"
    if ($apps) { Out-Wrapped "Apps: $($apps.list) names, $($apps.winget) for winget. $($apps.note)" }
    Out-Wrapped $dir $C.dim
    Say-Line; Out-Wrapped 'Passwords, keys and sign-ins are left out on purpose. Read Summary.txt before you reset: it lists them, and all that was skipped.' $C.highlight
    if ((Ask 'T = open the summary     Enter = back') -eq 't') { Invoke-Item -LiteralPath (Join-Path $dir 'Summary.txt') }
}

# ---------------------------------------------------------------- the restore
function Get-PcbItems($dir, $parts) {
    # The files of the chosen parts, each with its place on this PC. When two parts hold the same file, only the newest copy counts.
    $where = @{}; $want = @{}; $best = @{}; $info = [IO.File]::ReadAllText((Join-Path $dir 'backup.json')) | ConvertFrom-Json
    foreach ($p in @($info.parts) + @($parts)) { foreach ($r in $p.roots) { $where["$($r.id)"] = try { Get-PcbTarget $r } catch { if ($p.id -in @($parts | ForEach-Object { $_.id })) { throw } } } }
    foreach ($p in $parts) { foreach ($r in $p.roots) { $want["$($r.id)"] = $true } }
    $all = @([KitPc]::Load((Join-Path $dir 'files.tsv')).Values | Where-Object { $where[$_.Root] })
    foreach ($i in $all) { $i.Target = Join-PcbPath $where[$i.Root] $i.Rel; $k = $i.Target.ToUpperInvariant(); if (-not $best[$k] -or $best[$k].Line -lt $i.Line) { $best[$k] = $i } }
    $done = @{}; foreach ($i in $all) { $k = $i.Target.ToUpperInvariant(); if ($want[$i.Root] -and -not $done[$k]) { $done[$k] = $true; $best[$k] } }
}
function Join-PcbPath($a, $b) { "$($a.TrimEnd('\'))\$b" }
function Restore-PcbApps($dir) {
    $file = Join-Path $dir 'apps\winget.json'; $text = Join-Path $dir 'apps\installed apps.txt'
    if (-not [IO.File]::Exists($file)) {
        Show-Page 'Apps'; Out-Wrapped 'This backup has no list for winget, only a plain list of names. Install those by hand.'
        if ([IO.File]::Exists($text) -and (Ask 'O = open the list     Esc = back') -eq 'o') { Invoke-Item -LiteralPath $text }; return
    }
    $ids = @(Get-PcbPackages $file | Sort-Object); $off = @{}; $page = New-ListPage 'Install apps again'
    while ($true) {
        $rows = @($ids | ForEach-Object { @{ mark = $(if ($off[$_]) { '[ ]' } else { '[x]' }); paint = $C.accent; name = $_; text = '' } })
        $key = Read-ListPage $page $rows @('Enter = tick', 'S = install the ticked ones', 'N = none, or all', 'O = the full list', 'Esc = back') 'SNO' 2 "This downloads the ticked apps from the internet and installs them. Nothing happens before you say yes."
        if ($key -eq 'Esc') { return }
        if ($key -eq 'Enter' -and $ids.Count) { $id = $ids[$page.at]; $off[$id] = -not $off[$id]; $page.at++ }
        if ($key -eq 'N') { $all = @($ids | Where-Object { $off[$_] }).Count -eq 0; foreach ($i in $ids) { $off[$i] = $all } }
        if ($key -eq 'O' -and [IO.File]::Exists($text)) { Invoke-Item -LiteralPath $text }
        if ($key -ne 'S') { continue }
        $want = @($ids | Where-Object { -not $off[$_] }); if (-not $want.Count) { continue }
        $page.shown = $null; Show-Page 'Install apps again'; $exe = Get-PcbWinget
        if (-not $exe) { Out-Wrapped 'winget is not on this PC yet. Open the Microsoft Store once and update "App Installer", then try again.' $C.red; Wait-Key; continue }
        Out-Wrapped ($want -join ', ') $C.dim; Say-Line
        Out-Wrapped "$(Format-Many $want.Count 'app') will be downloaded from the internet and installed. Windows may ask for permission, and winget may ask you to agree to terms." $C.highlight
        try { $go = (Ask 'Type yes to download and install them. Esc = back') -eq 'yes' } catch [KitBack] { $go = $false }
        if (-not $go) { continue }
        $j = [IO.File]::ReadAllText($file) | ConvertFrom-Json
        foreach ($s in $j.Sources) { $s.Packages = @($s.Packages | Where-Object { $want -contains $_.PackageIdentifier } | Select-Object PackageIdentifier) }
        New-Item -ItemType Directory -Force $Tmp | Out-Null; $pick = Join-Path $Tmp 'winget-pick.json'; [IO.File]::WriteAllText($pick, ($j | ConvertTo-Json -Depth 10), $Utf8)
        Clear-All; Out-Raw "$E[?25h"
        try { & $exe import -i $pick --ignore-unavailable; Say-Line; Say-Line $(if ($LASTEXITCODE) { 'winget says that not everything was installed. See the lines above.' } else { 'winget is done.' }) $(if ($LASTEXITCODE) { $C.highlight } else { $C.green }) } finally { Remove-Item -LiteralPath $pick -ErrorAction SilentlyContinue }
        Wait-Key
    }
}
function Wait-PcbAppsClosed($apps) {
    # An app that is open writes its own files over the restored ones, or damages them. True = go on.
    while ($true) {
        $open = @(Get-PcbOpenApps @($apps | ForEach-Object { $_.id })); if (-not $open.Count) { return $true }
        Show-Page 'Close these apps first'
        Out-Wrapped "Open now: $($open -join ', ')" $C.red
        Out-Wrapped 'Close them, also next to the clock. An app that is open can write over the files that are put back, or damage them.'
        try { if ((Ask 'Enter = look again     Type yes to go on anyway     Esc = back') -eq 'yes') { return $true } } catch [KitBack] { return $false }
    }
}
function Invoke-PcRestore($dir, $parts) {
    $items = [KitPcItem[]]@(Get-PcbItems $dir $parts)
    if (-not $items.Count) { Show-Page 'Restore'; Say-Line 'There are no files in the parts you chose.'; Wait-Key; return }
    $run = [KitPc]::Compare($items, $dir)
    try { Show-PcbRun $run 'Comparing with this PC' } finally { $run.Stop = $true; while (-not $run.Finished) { Start-Sleep -Milliseconds 50 } }
    if ($run.State -eq 'stopped') { return }; if ($run.State -ne 'done') { throw "The comparing stopped: $($run.Error)" }
    $by = @(0, 0, 0, 0); $size = [long]0; foreach ($i in $items) { if (-not $i.Folder) { $by[$i.State]++; if ($i.State -in 0, 2) { $size += $i.Size } } }
    $clash = @($items | Where-Object { $_.State -eq 2 }); $words = @{ B = 'keep both'; S = 'skip: keep the one on this PC'; R = 'REPLACE it with the one from the backup' }
    # Two copies side by side are of no use to an app, so its own files are replaced, after a yes. Everything else is kept twice.
    $apps = @($parts | Where-Object { $_.id -in @($PcbAppTable | ForEach-Object { $_.id }) }); $ofApp = @($apps | ForEach-Object { $_.roots } | ForEach-Object { "$($_.id)" })
    foreach ($i in $clash) { $i.Choice = [char]$(if ($i.Root -in $ofApp) { 'R' } else { 'B' }) }
    $page = New-ListPage 'Restore'
    while ($true) {
        $rows = @($clash | ForEach-Object {
            $now = Get-Item -LiteralPath $_.Target -Force -ErrorAction SilentlyContinue; $then = [DateTime]::FromFileTimeUtc($_.Time).ToLocalTime()
            @{ name = (Get-Cut (Split-Path -Leaf $_.Target) 36); text = $words["$($_.Choice)"]; paint = $C.text; more = "$($_.Target)`nOn this PC: $(if ($now) { "$($now.LastWriteTime.ToString('d MMM yyyy HH:mm')), $(Format-Size $now.Length)" })     In the backup: $($then.ToString('d MMM yyyy HH:mm')), $(Format-Size $_.Size)" }
        })
        $intro = "$(Format-Many $by[0]) will be put back. $(Format-Many $by[1]) $(if ($by[1] -eq 1) { 'is' } else { 'are' }) here already and the same.$(if ($by[3]) { " $(Format-Many $by[3]) cannot be restored: the list comes at the end." })"
        if ($clash.Count) { $intro += "`n$(Format-Many $clash.Count) $(if ($clash.Count -eq 1) { 'is' } else { 'are' }) on this PC in a different version. Choose what happens. Keep both adds `"(from backup)`" to the name.$(if ($apps) { ' Files of apps are set to replace.' })" }
        $foot = @('S = start'; if ($clash.Count) { 'Enter = change this one', 'B = all: keep both', 'K = all: skip', 'R = all: replace' }; 'Esc = back')
        $key = Read-ListPage $page $rows $foot 'SBKR' 4 $intro
        if ($key -eq 'Esc') { return }
        if ($key -eq 'Enter' -and $clash.Count) { $i = $clash[$page.at]; $i.Choice = [char]$(switch ("$($i.Choice)") { 'B' { 'S' } 'S' { 'R' } default { 'B' } }) }
        if ($clash.Count -and $key -in 'B', 'K', 'R') { foreach ($i in $clash) { $i.Choice = [char]$(if ($key -eq 'K') { 'S' } else { $key }) } }
        if ($key -ne 'S') { continue }
        $gone = @($clash | Where-Object { "$($_.Choice)" -eq 'R' }).Count
        if ($gone) {
            $page.shown = $null; Show-Page 'Replace files'
            Out-Wrapped "$(Format-Many $gone) on this PC will be replaced by the version from the backup. The version that is here now is then gone." $C.red
            try { if ((Ask 'Type yes to go on. Esc = back') -ne 'yes') { continue } } catch [KitBack] { continue }
        }
        if (-not (Wait-PcbAppsClosed $apps)) { $page.shown = $null; continue }
        break
    }
    $run = [KitPc]::Restore($items, $dir, $PcbSpare)
    try { Show-PcbRun $run 'Putting it back' } finally { $run.Stop = $true; while (-not $run.Finished) { Start-Sleep -Milliseconds 50 } }
    $bad = @($run.Notes | Where-Object { $_.Kind -eq 'fail' }); $kept = @($run.Notes | Where-Object { $_.Kind -eq 'kept' })
    $how = switch ($run.State) { 'done' { 'Done' } 'stopped' { 'Stopped: restore again to go on, files that are back are skipped' } 'gone' { 'The backup drive went away: connect it and restore again' } default { "Stopped early: $($run.Error)" } }
    $sum = "$how. Put back and checked: $(Format-Many $run.Copied) ($($run.Both) next to yours, $($run.Replaced) replaced). The same already: $('{0:N0}' -f $run.Same). Skipped: $('{0:N0}' -f $run.Left)."
    try { [IO.File]::WriteAllLines((Join-Path $dir "Restore $([DateTime]::Now.ToString('yyyy-MM-dd HHmmss')).txt"), [string[]]@("Restore on $env:COMPUTERNAME, user $env:USERNAME", $sum, ''; if ($bad) { "NOT RESTORED ($($bad.Count))"; Get-PcbNotes $bad 5000 }; if ($kept) { 'SKIPPED'; Get-PcbNotes $kept 5000 }), (New-Object Text.UTF8Encoding $true)) } catch { }
    if ($bad.Count) { Show-PcbNotes "$($bad.Count) not restored" "$sum`nThese are NOT back:" $bad $dir; return }
    Show-Page 'Restore'; Out-Wrapped $sum $(if ($run.State -eq 'done') { $C.green } else { $C.highlight }); Say-Line
    Out-Wrapped 'Start each app once to see that its data is back. Bookmarks: close the browser before you restore them. Firefox needs one more step, see the end of Summary.txt.' $C.dim; Wait-Key
}
function Show-PcRestore($cfg) {
    $page = New-ListPage 'Choose a backup'; $extra = $null
    while ($true) {
        $list = @(Find-PcbBackups $cfg $extra)
        $rows = @($list | ForEach-Object { $i = $_.info; @{ name = (Get-Cut "$($i.pc), $($i.user)" 34); text = "$("$($i.changed)" -replace 'T', ' ')   $(if ($i.state -ne 'done') { 'NOT COMPLETE' } elseif ($i.bad) { "$($i.bad) not saved" } else { 'complete' })"; paint = $C.text; more = "$($_.dir)`n$(($i.parts | ForEach-Object { $_.name }) -join ', ')" } })
        $key = Read-ListPage $page $rows @(if ($list.Count) { 'Enter = look inside' }; 'T = it is somewhere else'; 'Esc = back') 'T' 4 $(if ($list.Count) { 'Newest first.' } else { "No backup found. I looked for a folder called `"$PcbFolder`" on every drive." })
        if ($key -eq 'Esc') { return }
        $page.shown = $null
        if ($key -eq 'T') { Show-Page 'Choose a backup'; try { $extra = Select-Folder } catch [KitBack] { }; continue }
        if ($list.Count) { Show-PcbInside $list[$page.at] }
    }
}
function Show-PcbInside($b) {
    # What is in one backup, and which parts to put back.
    $count = @{}; foreach ($i in [KitPc]::Load((Join-Path $b.dir 'files.tsv')).Values) { if (-not $i.Folder) { if (-not $count[$i.Root]) { $count[$i.Root] = @(0, [long]0) }; $count[$i.Root][0]++; $count[$i.Root][1] += $i.Size } }
    $parts = @($b.info.parts | Where-Object { $_.id -ne 'apps' -and @($_.roots | Where-Object { $count["$($_.id)"] }).Count }); $off = @{}; $page = New-ListPage 'What to put back'; $apps = Test-Path -LiteralPath (Join-Path $b.dir 'apps')
    while ($true) {
        $rows = @($parts | ForEach-Object { $n = 0; $s = [long]0; $to = @()
            foreach ($r in $_.roots) { if ($count["$($r.id)"]) { $n += $count["$($r.id)"][0]; $s += $count["$($r.id)"][1]; $to += $(try { Get-PcbTarget $r } catch { $_.Exception.Message }) } }
            @{ mark = $(if ($off[$_.id]) { '[ ]' } else { '[x]' }); paint = $C.accent; name = (Get-Cut $_.name 40); text = $(if ($n) { "$(Format-Many $n), $(Format-Size $s)" } else { 'nothing in it' }); more = $(if ($to) { "Goes to: $($to -join '; ')" }) } })
        $key = Read-ListPage $page $rows @('Enter = tick', 'S = go on'; if ($apps) { 'A = apps' }; 'O = open the folder', 'Esc = back') 'SAO' 4 'Nothing is written yet. First every file is compared with what is on this PC, and nothing is replaced without asking.'
        if ($key -eq 'Esc') { return }
        try {
            if ($key -eq 'Enter' -and $parts.Count) { $id = $parts[$page.at].id; $off[$id] = -not $off[$id] }
            elseif ($key -eq 'O') { Invoke-Item -LiteralPath $b.dir }
            elseif ($key -eq 'A' -and $apps) { $page.shown = $null; Restore-PcbApps $b.dir }
            elseif ($key -eq 'S') { $want = @($parts | Where-Object { -not $off[$_.id] }); if ($want.Count) { $page.shown = $null; Invoke-PcRestore $b.dir $want } }
        } catch [KitBack] { $page.shown = $null } catch [KitJump] { throw } catch { $page.shown = $null; Show-Page 'Restore'; Out-Wrapped $_.Exception.Message $C.red; Wait-Key }
    }
}

# ---------------------------------------------------------------- a folder of your own
function Add-PcbFolder($cfg, $all) {
    Show-Page 'Add a folder'; Out-Wrapped 'It is saved with everything in it, except caches, passwords and sign-ins. To look for a file or folder by name, press F on the page before.' $C.dim
    $path = Select-Folder; if (-not $path) { return }
    $path = $path.TrimEnd('\'); if ($path -match ':$') { $path += '\' }
    if ("$path\" -like "$($env:SystemRoot)\*") { Say-Line 'That is Windows itself. A reset makes it new again, so it is not worth saving.' $C.highlight; Wait-Key; return }
    $in = Get-PcbInside $all $path; if ($in) { Say-Line "That is already in the list, under $in." $C.highlight; Wait-Key; return }
    Add-PcbPick $cfg $all $path
}
