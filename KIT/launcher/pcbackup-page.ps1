# The main page of PC backup: quick choices, the space on the drive, and one row for everything that can be saved. pcbackup.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PcbSmall   = 100MB      # app data up to this size is an essential
$PcbQuick   = 300        # Quickest = the rows that fit in this many seconds
$PcbChoices = @(
    @{ id = 'essentials'; name = 'Essentials'; info = 'App list, settings, study notes, and app data up to 100 MB each. NOT your documents.' }
    @{ id = 'quickest'; name = 'Quickest'; info = 'As many rows as fit in about 5 minutes, the fastest first.' }
    @{ id = 'everything'; name = 'Everything'; info = 'All your files, app data and the app list. Not Windows, programs or caches.' }
    @{ id = 'mine'; name = 'My choice'; info = 'Your own ticks, remembered. Change a row anywhere and it is kept here.' }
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

# ---------------------------------------------------------------- drawing
function Get-PcbWide { [Math]::Max(40, [Math]::Min(150, [Console]::WindowWidth - 4)) }
function Get-PcbPad($text, $wide) { $n = ($text -replace "$E\[[0-9;]*m", '').Length; "$text$(' ' * [Math]::Max(0, $wide - $n))$($C.black)" }
function Show-PcbLines($page, $lines, $wide) {
    # Prints only the lines that changed. $lines start on row 6.
    $new = ''; for ($i = 0; $i -lt $lines.Count; $i++) { $l = Get-PcbPad $lines[$i] $wide; if ($page.shown[$i] -cne $l) { $page.shown[$i] = $l; $new += "$(At (6 + $i) 3)$l" } }
    foreach ($i in @($page.shown.Keys | Where-Object { $_ -ge $lines.Count })) { $new += "$(At (6 + $i) 3)$(' ' * $wide)"; $page.shown.Remove($i) }
    if ($new) { Out-Raw "$E[?2026h$E[?25l$new$($C.text)$E[?2026l" }
}
function Start-PcbFrame($page) {
    # A new page when the window changed or another page was on the screen.
    $size = Get-Size; if ($page.size -ne $size) { $page.size = $size; $page.shown = $null }
    if ($null -eq $page.shown) { Show-Page $page.title; $page.shown = @{} }
    $size
}
function Format-PcbTime($s) { if ($s -lt 50) { "$([Math]::Max(1, [Math]::Ceiling($s))) s" } elseif ($s -lt 5400) { "$([Math]::Max(1, [Math]::Round($s / 60))) min" } else { "$([Math]::Round($s / 3600, 1)) h" } }
function Get-PcbBar($wide, $total, $free, $add) {
    # What is used now, what this backup adds, and what stays free.
    if ($free -lt 0 -or $total -le 0) { return "$($C.bar)$(' ' * $wide)$($C.black)" }
    $used = [Math]::Max([long]0, $total - $free); $u = [int][Math]::Round($wide * $used / $total); $fits = $add -le $free - $PcbSpare
    $a = if (-not $add) { 0 } elseif ($add -gt $free) { $wide - $u } else { [Math]::Max(1, [int][Math]::Round($wide * $add / $total)) }
    if ($u + $a -gt $wide) { if ($a -gt $wide / 2) { $a = $wide - $u } else { $u = $wide - $a } }; if ($add -and $a -lt 1) { $a = 1; $u = $wide - 1 }
    "$($C.dim)$($Block * $u)$(if ($fits) { $C.highlight } else { $C.red })$($Block * $a)$($C.bar)$(' ' * ($wide - $u - $a))$($C.black)"
}
function Get-PcbState($p, $speed) {
    # Size and time of a row, in a few letters.
    $s = $p.scan; if ($p.id -eq 'apps') { return 'a list', '30 s' }
    if (-not $s.Done) { return $(if ($s.Count) { "$(Format-Size $s.Bytes)..." } else { '...' }), 'looking' }
    if ($s.Error) { return '', 'problem' }
    if (-not $s.Count) { return $(if (@($s.Notes | Where-Object { $_.Kind -eq 'secret' }).Count) { 'left out' } elseif (@($s.Notes | Where-Object { $_.Kind -eq 'cloud' }).Count) { 'online' } else { 'empty' }), '' }
    (Format-Size $s.Bytes), $(if ($s.Inside) { "in $($s.Inside)" } elseif ($s.Planned -and -not $s.NeedFiles) { 'saved' } else { Format-PcbTime (Get-PcbSeconds $s $speed -Need) })
}
function Get-PcbSum($all, $speed) {
    # Everything that is ticked, added up. need = what still has to go to the drive.
    $r = @{ need = [long]0; files = [long]0; time = 0.0; size = [long]0; wait = $false; n = 0 }
    foreach ($p in $all) { if ($p.on) { $r.n++; if ($p.id -eq 'apps') { $r.time += 30; continue }; $r.need += $p.scan.NeedBytes; $r.files += $p.scan.NeedFiles; $r.size += $p.scan.GoBytes; $r.time += Get-PcbSeconds $p.scan $speed -Need; if (-not $p.scan.Done) { $r.wait = $true } } }
    $r
}
function Get-PcbDetail($p, $sum, $speed) {
    # What the chosen row is, and what it costs.
    $s = $p.scan; $out = @($p.info)
    if ($s.Error) { return "This could not be looked through: $($s.Error)" }
    if ($p.id -ne 'apps' -and $s.Done) {
        $t = Get-PcbSeconds $s $speed -Need
        if ($s.Inside) { $out = @("Saved together with $($s.Inside), so it adds nothing.") + $out }
        elseif (-not $s.Count -and $s.Notes.Count) { $out = @("Nothing of it is saved: $($s.Notes[0].Why).") + $out }
        elseif ($s.NeedFiles) {
            $cost = "$(Format-Many $s.NeedFiles)$(if ($s.Planned -and $s.NeedFiles -lt $s.GoCount) { ' new or changed' }), $(Format-Size $s.NeedBytes), $(Format-Span $t)."
            if ($p.on -and ($s.NeedBytes -ge 1GB -or ($s.NeedBytes -ge 50MB -and $s.NeedBytes * 4 -ge $sum.need))) { $cost = "HEAVY: $cost Leave it out and the backup is $(Format-Size ($sum.need - $s.NeedBytes)), $(Format-Span ([Math]::Max(0, $sum.time - $t)))." } elseif (-not $p.on) { $cost = "Ticking it adds $cost" }
            $out = @($cost) + $out
        } elseif ($s.Planned -and $s.Count) { $out = @("In the backup already: $(Format-Many $s.Count).") + $out }
        if ($s.TooBig) { $out += "$(Format-Many $s.TooBig) over 4 GB cannot go on this drive (FAT32)." }
    }
    if ($p.app -and $p.open) { $out = @("$($p.name) is open: close it before you start, for a clean copy.") + $out }
    $out -join ' '
}
function Get-PcbFrame($st, $page) {
    # All lines of the main page for this window.
    $cfg = $st.cfg; $all = $st.all; $wide = Get-PcbWide; $high = [Console]::WindowHeight; $speed = $st.speed; $big = $wide -ge 108
    $sum = Get-PcbSum $all $speed; $listed = [long]0; foreach ($p in $all) { if (-not $p.scan.Inside) { $listed += $p.scan.Bytes } }
    $out = New-Object Collections.Generic.List[string]
    $n = 0; $out.Add((-join ($PcbChoices | ForEach-Object { $n++; if ($_.id -eq $cfg.choice) { "$($C.bar)$($C.highlight)$Arrow$n $($_.name) $($C.black)  " } else { "$($C.dim) $n $($C.text)$($_.name)   " } })))
    $out.Add("$($C.dim)$(Get-Cut ($PcbChoices | Where-Object { $_.id -eq $cfg.choice }).info $wide)")
    $free = $st.free; $total = $st.total; $gone = $free -lt 0
    $warn = if ($gone) { 'NOT CONNECTED: connect it, or D = another drive' } elseif ($st.reset) { 'CAREFUL: a reset erases this drive' } else { '' }
    $old = if ($st.old) { ', on top of the backup there' } else { '' }
    $out.Add("$($C.text)To $(Get-Cut "$($st.base)$old" ($wide - 5 - $warn.Length))$(if ($warn) { "  $($C.red)$warn" })")
    $out.Add((Get-PcbBar $wide $total $free $sum.need))
    $short = $sum.need + $PcbSpare - $free
    $out.Add($(if ($gone) { '' } else { "$($C.text)$(Format-Size ($total - $free)) used   $(if ($short -gt 0) { "$($C.red)+ $(Format-Size $sum.need) for this backup   TOO BIG: $(Format-Size $short) short" } else { "$($C.highlight)+ $(Format-Size $sum.need) for this backup   $($C.dim)$(Format-Size ($free - $sum.need)) stays free" })" }))
    $out.Add("$($C.white)Ticked: $($sum.n) of $($all.Count)   $(Format-Size $sum.need)   $(Format-Many $sum.files)   $(Format-Span $sum.time)$(if ($sum.wait) { ', still looking' })$(if ($st.old -and $sum.size -gt $sum.need -and $wide -ge 90) { "$($C.dim)   (the rest is saved already)" })")
    if ($high -ge 27) { $out.Add('') }
    $foot = @(Get-FootLines @('Enter = tick', 'S = start'; if ($st.last) { 'U = update last backup' }; 'F = find a file', 'O = order', 'A = add folder', 'D = drive', 'R = restore'; if ($st.rows[$page.at].own) { 'X = take off' }; 'Esc = back') $wide)
    $tall = if ($high -ge 34) { 5 } elseif ($high -ge 28) { 4 } else { 3 }
    $rows = $st.rows; $room = [Math]::Max(3, [Math]::Min($rows.Count, $high - 6 - $out.Count - 1 - $tall - $foot.Count - $(if ($high -ge 27) { 1 } else { 0 }))); $page.room = $room
    $first = [Math]::Max(0, [Math]::Min($page.at - [int][Math]::Floor($room / 2), $rows.Count - $room))
    $nameWide = if ($big) { 36 } else { [Math]::Max(16, [Math]::Min(26, $wide - 48)) }; $bar = [Math]::Max(4, [Math]::Min(48, $wide - 6 - $nameWide - 10 - 15 - 6 - $(if ($big) { 16 } else { 0 })))
    for ($i = $first; $i -lt $first + $room; $i++) {
        $p = $rows[$i]; $size, $time = Get-PcbState $p $speed; $part = if ($listed -and -not $p.scan.Inside) { [Math]::Min(1.0, $p.scan.Bytes / $listed) } else { 0 }; $on = $i -eq $page.at
        $b = if ($part -ge 0.005) { [Math]::Max(1, [int][Math]::Round($bar * $part)) } else { 0 }
        $out.Add("$(if ($on) { "$($C.bar)$($C.highlight)$Arrow " } else { '  ' })$($C.accent)$(if ($p.on) { '[x]' } else { '[ ]' }) $($C.white)$((Get-Cut $p.name $nameWide).PadRight($nameWide))$($C.text)$($size.PadLeft(9))  $((Get-Cut $time 14).PadRight(14))$(if ($big) { $(if ($p.scan.Count) { Format-Many $p.scan.Count } else { '' }).PadLeft(14) + '  ' })$(if ($p.on) { $C.highlight } else { $C.dim })$($Block * $b)$(' ' * ($bar - $b))$($C.text)$(if ($part -ge 0.005) { "$([Math]::Round($part * 100))%".PadLeft(5) } else { '     ' })")
    }
    $out.Add("$($C.dim)$($page.at + 1) of $($rows.Count), $($PcbOrders[$cfg.order]). The small bars show what takes the space.")
    $more = @(Get-Wrapped (Get-PcbDetail $rows[$page.at] $sum $speed) $wide)
    for ($i = 0; $i -lt $tall; $i++) { $l = if ($i -lt $more.Count) { $more[$i] } else { '' }; if ($i -eq $tall - 1 -and $more.Count -gt $tall) { $l = Get-Cut "$l ..." $wide }; $out.Add("$($C.text)$l") }
    if ($high -ge 27) { $out.Add('') }
    foreach ($l in $foot) { $out.Add("$($C.highlight)$(Get-Cut $l $wide)") }
    if ($out.Count -gt $high - 6) { $out.RemoveRange($high - 6, $out.Count - $high + 6) }
    $out
}
function Get-PcbMark($st) { "$($script:PcbNotes.Done)$(-join ($st.all | ForEach-Object { "$($_.scan.Count)$($_.scan.Done)$($_.scan.Planned)" }))" }
function Read-PcbPage($st, $page) {
    # Draws the page and returns the key that asks for something.
    $keep = $true
    while ($true) {
        $size = Start-PcbFrame $page
        if ($keep) { $was = if ($st.rows -and $page.at -lt $st.rows.Count) { $st.rows[$page.at].id }; Set-PcbTicks $st.cfg $st.all $st.speed; $st.rows = @(Get-PcbSorted $st.all $st.cfg.order $st.speed); if ($page.want) { $was = $page.want; $page.want = $null; $page.first = $false }; if ($was -and -not $page.first) { for ($i = 0; $i -lt $st.rows.Count; $i++) { if ($st.rows[$i].id -eq $was) { $page.at = $i } } }; $page.first = $false; $keep = $false; $mark = Get-PcbMark $st; $clock = [Diagnostics.Stopwatch]::StartNew() }
        $page.at = [Math]::Max(0, [Math]::Min($page.at, $st.rows.Count - 1))
        Show-PcbLines $page (Get-PcbFrame $st $page) (Get-PcbWide)
        Exit-Jump
        while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) {
            if ($clock.ElapsedMilliseconds -gt 400) { $clock.Restart(); if ($script:PcbNotes.Done -and -not $st.noted) { return 'Notes' }; if ($mark -ne (Get-PcbMark $st)) { $keep = $true; break } }
            Start-Sleep -Milliseconds 20
        }
        while ([Console]::KeyAvailable) {      # everything that was typed, then one drawing
            $k = [Console]::ReadKey($true); if (Test-PaletteKey $k -Slash) { Open-Palette; continue }; $n = $st.rows.Count; $l = "$($k.KeyChar)".ToUpperInvariant()
            switch ($k.Key) {
                'Escape' { return 'Esc' } 'UpArrow' { $page.at = ($page.at + $n - 1) % $n } 'DownArrow' { $page.at = ($page.at + 1) % $n }
                'PageUp' { $page.at = [Math]::Max(0, $page.at - $page.room) } 'PageDown' { $page.at = [Math]::Min($n - 1, $page.at + $page.room) } 'Home' { $page.at = 0 } 'End' { $page.at = $n - 1 }
                { $_ -in 'Enter', 'Spacebar' } { return 'Enter' }
                default { if ($l -eq '0') { return 'Esc' }; if ($l -match '^[1-4SUFOADRX]$') { return $l } }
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
        $mine = @(Find-PcbBackups $cfg | Where-Object { $_.info.pc -eq $env:COMPUTERNAME -and $_.info.user -eq $env:USERNAME }); $st.last = $mine[0]; $st.old = @($mine | Where-Object { (Split-Path $_.dir) -eq $st.base })[0]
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
function Start-PcbUpdate($st) {
    # U: the last backup of this PC again, with what was chosen then. Your ticks on the page stay as they are.
    $last = $st.last; if (-not $last) { Show-Page 'Update the last backup'; Out-Wrapped 'There is no backup of this PC on a connected drive yet. Press S on the page before to make the first one.'; Wait-Key; return }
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
                    '^Enter$' { Use-PcbMine $cfg $st.all; $cfg.on[$p.id] = -not $p.on; Write-Json $PcbFile $cfg }
                    '^[1-4]$' { $cfg.choice = $PcbChoices[[int]$now - 1].id; Write-Json $PcbFile $cfg }
                    '^O$' { $o = @($PcbOrders.Keys); $cfg.order = $o[([array]::IndexOf($o, $cfg.order) + 1) % $o.Count]; $page.at = 0; $page.first = $true; Write-Json $PcbFile $cfg }
                    '^A$' { $page.shown = $null; $n = @($cfg.folders).Count; Add-PcbFolder $cfg $st.all; if (@($cfg.folders).Count -gt $n) { $page.want = $cfg.folders[-1].id }; Read-PcbState $st }
                    '^F$' { $page.shown = $null; $n = @($cfg.folders).Count; Show-PcbFind $cfg $st.all $st.base; if (@($cfg.folders).Count -gt $n) { $page.want = $cfg.folders[-1].id }; Read-PcbState $st }
                    '^X$' { if ($p.own) { Remove-PcbPick $cfg $p.id; Read-PcbState $st } }
                    '^D$' { $page.shown = $null; Select-PcbDrive $cfg; Read-PcbState $st -Fresh }
                    '^R$' { $page.shown = $null; Show-PcRestore $cfg }
                    '^[SU]$' { $page.shown = $null; try { if ($now -eq 'S') { Start-PcbNow $st } else { Start-PcbUpdate $st } } finally { if ($script:PcbRan) { $script:PcbRan = $false; Read-PcbState $st -Fresh } } }
                }
            } catch [KitBack] { $page.shown = $null } catch [KitJump] { throw } catch { $page.shown = $null; Show-Page 'PC backup'; Out-Wrapped $_.Exception.Message $C.red; Wait-Key }
        }
    } finally { foreach ($p in $st.all) { if ($p.scan) { $p.scan.Cancel = $true } }; if ($script:PcbSearch) { $script:PcbSearch.Quit(); $script:PcbSearch = $null } }
}
