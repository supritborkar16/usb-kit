# The main page of PC backup: the choices, the rows in their groups, and the keys. pcbackup-draw.ps1 draws it. pcbackup.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PcbSmall   = 100MB      # app data up to this size is an essential
$PcbQuick   = 300        # Quickest = the rows that fit in this many seconds
$PcbChoices = @(
    @{ id = 'essentials'; name = 'Essentials'; short = 'apps, settings, notes'; info = 'App list, settings, study notes, and app data up to 100 MB each. NOT your documents.' }
    @{ id = 'quickest'; name = 'Quickest'; short = 'about 5 minutes'; info = 'As many rows as fit in about 5 minutes, the fastest first.' }
    @{ id = 'everything'; name = 'Everything'; short = 'all files and apps'; info = 'All your files, app data and the app list. Not Windows, programs or caches.' }
    @{ id = 'mine'; name = 'My choice'; short = 'your own switches'; info = 'Your own switches, remembered. Change a row anywhere and it is kept here.' }
)
$PcbOrders = [ordered]@{ essentials = 'essentials first'; quickest = 'quickest first'; biggest = 'biggest first'; name = 'by name' }

# ---------------------------------------------------------------- your choices
function Get-PcbChoice {
    $j = @(Read-Json $PcbFile)[0]; $cfg = @{ dest = "$($j.dest)"; choice = "$($j.choice)"; order = "$($j.order)"; on = @{}; speed = @{}; folders = @() }
    foreach ($k in 'on', 'speed') { if ($j.$k) { foreach ($p in $j.$k.PSObject.Properties) { $cfg.$k[$p.Name] = if ($k -eq 'on') { [bool]$p.Value } else { @($p.Value | ForEach-Object { [double]$_ }) } } } }
    if ($cfg.choice -notin @($PcbChoices | ForEach-Object { $_.id })) { $cfg.choice = if ($cfg.on.Count) { 'mine' } else { 'everything' } }      # without a choice nothing is left behind by accident
    if (-not $PcbOrders.Contains($cfg.order)) { $cfg.order = 'essentials' }
    $cfg.folders = @($j.folders | Where-Object { $_.path } | ForEach-Object { @{ id = "$($_.id)"; path = "$($_.path)"; name = "$($_.name)"; file = [bool]$_.file } }); $cfg
}
function Test-PcbEssential($p) { $p.id -in 'apps', 'settings' -or $p.notes -or (($p.app -or $p.own) -and $p.scan.Bytes -le $PcbSmall) }
function Get-PcbSpeed($cfg, $base) { $s = $cfg.speed[[KitPc]::Volume($base)]; if (@($s).Count -eq 2 -and $s[0] -gt 0) { $s } else { 25e6, 0.03 } }      # measured the last time, or a usual stick
function Set-PcbTicks($cfg, $all, $speed) {
    # Which rows the choice of the moment ticks, and what every row then really adds.
    $scans = [KitPcPart[]]@($all | ForEach-Object { $_.scan })
    switch ($cfg.choice) {
        'essentials' { foreach ($p in $all) { $p.on = [bool](Test-PcbEssential $p) } }
        'everything' { foreach ($p in $all) { $p.on = $true } }
        'mine' { foreach ($p in $all) { $p.on = if ($cfg.on.ContainsKey($p.id)) { $cfg.on[$p.id] } else { $p.usual } } }
        'quickest' {
            [KitPc]::Cover($scans, [bool[]]@($all | ForEach-Object { $false })); $left = $PcbQuick
            foreach ($p in $all) { $p.on = $p.id -eq 'apps' }
            foreach ($p in @($all | Where-Object { $_.id -ne 'apps' -and $_.scan.Done -and $_.scan.Count } | Sort-Object { Get-PcbSeconds $_.scan $speed -Need })) { $s = Get-PcbSeconds $p.scan $speed -Need; if ($s -gt $left) { break }; $left -= $s; $p.on = $true }
        }
    }
    [KitPc]::Cover($scans, [bool[]]@($all | ForEach-Object { [bool]$_.on }))
}
function Use-PcbMine($cfg, $all) { if ($cfg.choice -ne 'mine') { $cfg.on = @{}; foreach ($p in $all) { $cfg.on[$p.id] = [bool]$p.on }; $cfg.choice = 'mine' } }
function Get-PcbSorted($all, $order, $speed) {
    $n = 0; foreach ($p in $all) { $p.nr = $n++ }
    $by = switch ($order) {
        'quickest' { { if (-not $_.scan.Done) { [double]::MaxValue } else { Get-PcbSeconds $_.scan $speed -Need } } }
        'biggest' { { -$_.scan.Bytes } }
        'name' { { $_.name } }
        default { { if (Test-PcbEssential $_) { 0 } else { 1 + $_.rank } } }
    }
    @($all | Sort-Object $by, { $_.nr })
}
function Add-PcbPick($cfg, $all, $path, [switch]$File) {
    # A folder or file you chose yourself gets a row of its own.
    $place = ConvertTo-PcbPlace $path; $id = Get-PcbId "Added $(if ($path -match '^([A-Za-z]):\\$') { "drive $($Matches[1])" } else { Split-Path -Leaf $path })" $place
    $name = if ($path -match ':\\$') { $path } else { Split-Path -Leaf $path }
    if ($cfg.choice -ne 'everything') { Use-PcbMine $cfg $all }
    if ($id -notin @($cfg.folders | ForEach-Object { $_.id })) { $cfg.folders = @($cfg.folders) + @{ id = $id; path = $path; name = $name; file = [bool]$File } }
    $cfg.on[$id] = $true; Write-Json $PcbFile $cfg
}
function Remove-PcbPick($cfg, $id) { $cfg.folders = @($cfg.folders | Where-Object { $_.id -ne $id }); $cfg.on.Remove($id); Write-Json $PcbFile $cfg }

# ---------------------------------------------------------------- the rows in groups
$PcbGroups = [ordered]@{ apps = 'Apps and settings'; study = 'Study and notes'; own = 'Added by you'; folders = 'Your folders'; big = 'Often big' }
$PcbGroupInfo = @{ apps = 'So your apps feel the same on the new Windows.'; study = 'What you learned and wrote down. Small, and hard to make again.'; own = 'Folders and files you put on this list yourself.'; folders = 'The files you made and keep on this PC.'; big = 'These can take most of the space and time. Look at the sizes first.' }
$PcbGroupOf = @{ learnharness = 'study'; anki = 'study'; zotero = 'study'; sticky = 'study'; notepad = 'study'; notes = 'study'; desktop = 'folders'; documents = 'folders'; other = 'folders'; claudechats = 'big'; pictures = 'big'; downloads = 'big'; music = 'big'; videos = 'big'; onedrive = 'big'; otherapps = 'big' }
function Get-PcbGroup($p) { if ($p.own) { 'own' } elseif ($PcbGroupOf[$p.id]) { $PcbGroupOf[$p.id] } else { 'apps' } }
function Get-PcbRows($all, $order, $speed) {
    # The sorted rows under their headings. Biggest and quickest first count for the headings too.
    $by = @{}; foreach ($p in Get-PcbSorted $all $order $speed) { $g = Get-PcbGroup $p; if (-not $by[$g]) { $by[$g] = New-Object Collections.ArrayList }; [void]$by[$g].Add($p) }
    $n = 0; $heads = @(foreach ($g in $PcbGroups.Keys) { if ($by[$g]) { $v = 0.0; if ($order -eq 'biggest') { foreach ($p in $by[$g]) { $v -= $p.scan.Bytes } } elseif ($order -eq 'quickest') { foreach ($p in $by[$g]) { $v += Get-PcbSeconds $p.scan $speed -Need } }; @{ head = $true; id = "group $g"; name = $PcbGroups[$g]; info = $PcbGroupInfo[$g]; parts = @($by[$g]); by = $v; nr = $n++ } } })
    @(foreach ($h in @($heads | Sort-Object { $_.by }, { $_.nr })) { $h; $h.parts })
}
function Get-PcbSum($all, $speed) {
    # Everything that is switched on, added up. need = what still has to go to the drive.
    $r = @{ need = [long]0; files = [long]0; time = 0.0; size = [long]0; wait = $false; n = 0 }
    foreach ($p in $all) { if ($p.on) { $r.n++; if ($p.id -eq 'apps') { $r.time += 30; continue }; $r.need += $p.scan.NeedBytes; $r.files += $p.scan.NeedFiles; $r.size += $p.scan.GoBytes; $r.time += Get-PcbSeconds $p.scan $speed -Need; if (-not $p.scan.Done) { $r.wait = $true } } }
    $r
}
function Switch-PcbRow($st, $page, $p) {
    # Enter: one row, or a whole group.
    $cfg = $st.cfg; Use-PcbMine $cfg $st.all; $to = if ($p.head) { @($p.parts | Where-Object { -not $_.on }).Count -gt 0 } else { -not $p.on }; $ids = @{ $p.id = $true }
    foreach ($q in $(if ($p.head) { $p.parts } else { $p })) { if ([bool]$q.on -ne $to) { $ids[$q.id] = $true }; $cfg.on[$q.id] = $to }
    if ($Set.animations) { $page.slide = @{ ids = $ids; clock = [Diagnostics.Stopwatch]::StartNew() } }; Write-Json $PcbFile $cfg
}

function Get-PcbMark($st) {
    # Another text when something new is known. Without animations the sizes do not count up, they come when a folder is done.
    $s = New-Object Text.StringBuilder "$($script:PcbNotes.Done)$($st.counts.Done)"; foreach ($p in $st.all) { $x = $p.scan; [void]$s.Append("$(if ($Set.animations -or $x.Done) { $x.Count })$($x.Done)$($x.Planned),") }; "$s"
}
function Read-PcbPage($st, $page) {
    # Draws the page and returns the key that asks for something. While numbers or a switch move, it draws again; else it only waits.
    $keep = $true; $clock = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        $size = Start-PcbFrame $page
        if ($keep) {
            $keep = $false; $mark = Get-PcbMark $st; $was = if ($st.rows -and $page.at -lt $st.rows.Count) { $st.rows[$page.at].id }; $page.turn++; $st.states = @{}
            Set-PcbTicks $st.cfg $st.all $st.speed; $st.rows = @(Get-PcbRows $st.all $st.cfg.order $st.speed)
            if ($page.want) { $was = $page.want; $page.want = $null; $page.first = $false }
            if ($page.first) { $page.at = 1; $page.first = $false } elseif ($was) { for ($i = 0; $i -lt $st.rows.Count; $i++) { if ($st.rows[$i].id -eq $was) { $page.at = $i; break } } }; $clock.Restart()
        }
        $page.at = [Math]::Max(0, [Math]::Min($page.at, $st.rows.Count - 1))
        Show-PcbLines $page (Get-PcbFrame $st $page) (Get-PcbWide)
        Exit-Jump
        while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) {
            if ($clock.ElapsedMilliseconds -gt 350) { $clock.Restart(); if ($script:PcbNotes.Done -and -not $st.noted) { return 'Notes' }; if ($mark -ne (Get-PcbMark $st)) { $keep = $true; break } }
            Start-Sleep -Milliseconds 20; if ($page.moving) { break }
        }
        while ([Console]::KeyAvailable) {      # everything that was typed, then one drawing
            $k = [Console]::ReadKey($true); if (Test-PaletteKey $k -Slash) { Open-Palette; continue }; $n = $st.rows.Count; $l = "$($k.KeyChar)".ToUpperInvariant()
            switch ($k.Key) {
                'Escape' { return 'Esc' } 'UpArrow' { $page.at = ($page.at + $n - 1) % $n } 'DownArrow' { $page.at = ($page.at + 1) % $n }
                'PageUp' { $page.at = [Math]::Max(0, $page.at - $page.room) } 'PageDown' { $page.at = [Math]::Min($n - 1, $page.at + $page.room) } 'Home' { $page.at = 0 } 'End' { $page.at = $n - 1 }
                { $_ -in 'Enter', 'Spacebar' } { return 'Enter' }
                default { if ($l -eq '0') { return 'Esc' }; if ($l -match '^[1-4SUFOADRXM]$') { return $l } }
            }
        }
    }
}

# ---------------------------------------------------------------- the page itself
function Read-PcbState($st, [switch]$Fresh) {
    # The list, the drive and the last backup. Rows that were looked through already are kept, unless -Fresh.
    $cfg = $st.cfg; $before = @{}; if (-not $Fresh) { foreach ($p in $st.all) { $before[$p.id] = $p.scan } } else { foreach ($p in $st.all) { $p.scan.Cancel = $true } }
    if ($Fresh) {
        $st.base = Get-PcbBase $cfg; $st.speed = Get-PcbSpeed $cfg $st.base; $st.free = [KitPc]::Free($st.base); $st.total = [KitPc]::Size($st.base); $st.reset = Test-PcbReset $st.base; $st.fat = [KitPc]::Format($st.base) -like 'FAT*'; $st.born = [DateTime]::Now
        Update-PcbFound $st; $st.gaps = @{}; $mine = @($st.found | Where-Object { Test-PcbMine $_ }); $st.last = $mine[0]; $st.old = @($mine | Where-Object { (Split-Path $_.dir) -eq $st.base })[0]
    }
    $st.noted = $script:PcbNotes.Done; $list = @(Get-PcbList $cfg); $open = @(Get-PcbOpenApps @($list | Where-Object { $_.app } | ForEach-Object { $_.id }))
    $avoid = @($st.base, (Join-Path $Top $PcbFolder))
    foreach ($p in $list) { $p.usual = $p.on; $p.open = $p.name -in $open; if ($before[$p.id]) { $p.scan = $before[$p.id]; $before.Remove($p.id) } else { Start-PcbScan $p $avoid $st.old.dir $st.fat } }
    foreach ($s in $before.Values) { $s.Cancel = $true }
    $st.all = $list; Set-PcbTicks $cfg $list $st.speed
}
function Wait-PcbScans($st, $which) {
    # Waits until these rows, or all, are looked through. Esc goes back.
    if (([DateTime]::Now - $st.born).TotalMinutes -gt 3) { Read-PcbState $st -Fresh }      # files may be new
    $said = $false
    while ($true) {
        if ($script:PcbNotes.Done -and -not $st.noted) { Read-PcbState $st }
        $wait = @($st.all | Where-Object { (-not $which -or $_.id -in $which) -and -not ($_.scan.Done -and ($_.scan.Planned -or $_.scan.Error)) }).Count
        if ($st.noted -and -not $wait) { break }
        if (-not $said) { $said = $true; Show-Page 'PC backup'; Say-Line 'Looking through the folders...   Esc = back' $C.dim }
        while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq 'Escape') { Exit-Back } }; Start-Sleep -Milliseconds 80
    }
    Set-PcbTicks $st.cfg $st.all $st.speed
}
function Get-PcbOrder($all, $parts) {
    # The order of copying: small things first, folders you added that are very big go to the end with the other heavy ones.
    @($parts | Sort-Object @{ Expression = { if ($_.rank -lt 2 -and $_.scan.Bytes -gt 2GB) { 2 } elseif (-not $_.rank -and $_.scan.Bytes -gt $PcbSmall) { 1 } else { $_.rank } } }, @{ Expression = { if ($_.rank) { $_.scan.Bytes } else { 0 } } }, { [array]::IndexOf($all, $_) })
}
function Start-PcbNow($st) {
    # S: the rows that are ticked.
    if (-not @($st.all | Where-Object { $_.on }).Count) { return }
    if ($st.free -lt 0) { throw 'The drive for the backup is not connected. Connect it, or press D to choose another one.' }
    Wait-PcbScans $st $(if ($st.cfg.choice -in 'mine', 'everything') { @($st.all | Where-Object { $_.on } | ForEach-Object { $_.id }) + 'notes' })
    $parts = @($st.all | Where-Object { $_.on }); if (-not $parts.Count) { return }
    foreach ($p in $st.all) { $p.room = $false }; Write-Json $PcbFile $st.cfg
    Invoke-PcBackup $st.all (Get-PcbOrder $st.all $parts) $st.cfg
}
function Start-PcbUpdate($st, $last = $st.last) {
    # U: the last backup of this PC again, or the one you chose in My backups, with what was chosen then. Your switches stay as they are.
    if (-not $last) { Show-Page 'Update the last backup'; Out-Wrapped 'There is no backup of this PC on a connected drive yet. Press S on the page before to make the first one.'; Wait-Key; return }
    $want = @(if ($last.info.chosen) { $last.info.chosen } else { $last.info.parts | ForEach-Object { $_.id } })
    # Backups from before apps had their own rows: their folders were in Settings.
    if (-not $last.info.chosen) { $has = @($last.info.parts | ForEach-Object { $_.roots } | ForEach-Object { $_.id }); $want += @($st.all | Where-Object { $_.app -and @($_.roots | Where-Object { $_.id -in $has }).Count } | ForEach-Object { $_.id }) }
    Wait-PcbScans $st (@($want) + 'notes')
    $parts = @($st.all | Where-Object { $_.id -in $want }); if (-not $parts.Count) { throw 'Nothing that was chosen for that backup is on this PC any more.' }
    foreach ($p in $st.all) { $p.on = $p.id -in $want; $p.room = $false }
    Invoke-PcBackup $st.all (Get-PcbOrder $st.all $parts) $st.cfg $last
}
function Show-PcBackup([switch]$Update) {
    # -Update goes straight to bringing the last backup up to date.
    Show-Page 'PC backup'; Say-Line 'One moment...' $C.dim; Start-PcEngine; Start-PcbNotes
    $st = @{ cfg = Get-PcbChoice; all = @(); rows = @() }; $page = New-ListPage 'PC backup'; $page.first = $true; $page.room = 5
    try {
        Read-PcbState $st -Fresh; $key = if ($Update) { 'U' } else { '' }
        while ($true) {
            $cfg = $st.cfg
            if (-not $key) { $key = Read-PcbPage $st $page }
            $p = $st.rows[$page.at]; $now = $key; $key = ''
            try {
                switch -Regex ($now) {
                    '^Esc$' { return }
                    '^Notes$' { Read-PcbState $st }
                    '^Enter$' { Switch-PcbRow $st $page $p }
                    '^[1-4]$' { $cfg.choice = $PcbChoices[[int]$now - 1].id; Write-Json $PcbFile $cfg }
                    '^O$' { $o = @($PcbOrders.Keys); $cfg.order = $o[([array]::IndexOf($o, $cfg.order) + 1) % $o.Count]; $page.first = $true; Write-Json $PcbFile $cfg }
                    '^A$' { $page.shown = $null; $n = @($cfg.folders).Count; Add-PcbFolder $cfg $st.all; if (@($cfg.folders).Count -gt $n) { $page.want = $cfg.folders[-1].id }; Read-PcbState $st }
                    '^F$' { $page.shown = $null; $n = @($cfg.folders).Count; Show-PcbFind $cfg $st.all $st.base; if (@($cfg.folders).Count -gt $n) { $page.want = $cfg.folders[-1].id }; Read-PcbState $st }
                    '^X$' { if ($p.own) { Remove-PcbPick $cfg $p.id; Read-PcbState $st } }
                    '^D$' { $page.shown = $null; Select-PcbDrive $cfg; Read-PcbState $st -Fresh }
                    '^[RM]$' { $page.shown = $null; try { Show-PcbMine $st -Restore:($now -eq 'R') } finally { if ($script:PcbRan) { $script:PcbRan = $false; Read-PcbState $st -Fresh } } }
                    '^[SU]$' { $page.shown = $null; try { if ($now -eq 'S') { Start-PcbNow $st } else { Start-PcbUpdate $st } } finally { if ($script:PcbRan) { $script:PcbRan = $false; Read-PcbState $st -Fresh } } }
                }
            } catch [KitBack] { $page.shown = $null } catch [KitJump] { throw } catch { $page.shown = $null; Show-Page 'PC backup'; Out-Wrapped $_.Exception.Message $C.red; Wait-Key }
        }
    } finally { foreach ($p in $st.all) { if ($p.scan) { $p.scan.Cancel = $true } }; if ($script:PcbSearch) { $script:PcbSearch.Quit(); $script:PcbSearch = $null } }
}
