# My backups: every PC backup on the drives that are connected, what is in them, and what you can do with one. pcbackup.ps1 loads this file.
# It only looks. Restoring and bringing up to date are done by pcbackup.ps1, with their own questions. Nothing here deletes a backup.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# ---------------------------------------------------------------- drives and backups
function Get-PcbDrives {
    # The drives that are connected: @{ root; name; label }. Tests put their own function in place of this one.
    foreach ($d in [IO.DriveInfo]::GetDrives()) { if ($d.DriveType -ne 'CDRom' -and $d.IsReady) { @{ root = $d.RootDirectory.FullName; name = $d.RootDirectory.FullName.TrimEnd('\'); label = "$($d.VolumeLabel)" } } }
}
function Get-PcbDriveOf($st, $path) { @($st.drives | Where-Object { "$path\".StartsWith($_.root, [StringComparison]::OrdinalIgnoreCase) } | Sort-Object { -$_.root.Length })[0] }
function Get-PcbDriveName($st, $path) {
    # "E: KINGSTON", or only the letter when the drive has no name.
    $d = Get-PcbDriveOf $st $path; $r = if ($d) { $d.name } else { try { [KitPc]::Volume($path).TrimEnd('\') } catch { 'the drive' } }
    "$r$(if ($d.label) { " $($d.label)" })$(if ($r -eq $Drive -and $r -ne $env:SystemDrive) { ' (this stick)' })"
}
function Update-PcbFound($st) {
    # Looks for backups again, and lets their files be counted on another thread.
    $st.drives = @(Get-PcbDrives); $st.found = @(Find-PcbBackups $st.cfg $st.extra); $st.counts = New-Object KitPcCounts (, [string[]]@($st.found | ForEach-Object { $_.dir }))
}
function Test-PcbMine($b) { $b.info.pc -eq $env:COMPUTERNAME -and $b.info.user -eq $env:USERNAME }
function Get-PcbAge($text) {
    $d = [DateTime]::MinValue; if (-not [DateTime]::TryParse("$text", [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return '' }
    $m = ([DateTime]::Now - $d).TotalMinutes; if ($m -lt 2) { 'just now' } elseif ($m -lt 100) { "$([int]$m) minutes ago" } elseif ($m -lt 36 * 60) { "$([int]($m / 60)) hours ago" } elseif ($m -lt 60 * 1440) { "$([int]($m / 1440)) days ago" } else { "$([int]($m / 43200)) months ago" }
}
function Get-PcbAbout($b, $st) {
    # One backup in plain words.
    $i = $b.info; $n = if ($st.counts -and $st.counts.Has($b.dir)) { $st.counts.Sum($b.dir) }
    $kind, $say = if ($i.state -ne 'done') { 'changed', 'stopped halfway' } elseif ($i.bad) { 'changed', "finished, $($i.bad) not saved" } else { 'saved', 'finished' }
    @{ when = Format-PcbWhen $i.changed; ago = Get-PcbAge $i.changed; who = "$($i.pc)$(if (Test-PcbMine $b) { ' (this PC)' } else { ", $($i.user)" })"; kind = $kind; state = $say; files = $(if ($n) { Format-Many $n[0] } else { 'counting...' }); size = $(if ($n) { Format-Size $n[1] } else { '' }); drive = Get-PcbDriveName $st $b.dir }
}
function Get-PcbMineLine($st, $wide) {
    # My backups on one line, for a small window.
    $b = $st.old; if (-not $b) { $b = $st.found[0] }
    if (-not $b) { return "$($C.dim)My backups   $($C.text)$(Get-Cut 'None yet. Press S and your first one appears here.' ($wide - 13))" }
    $a = Get-PcbAbout $b $st; $n = $st.found.Count; $paint = if ($a.kind -eq 'saved') { $C.green } else { $PcbInk.warn }
    $l = "$(if ($n -gt 1) { "$n in all, the newest $(if ($st.old) { 'on this drive' } else { 'is' }): " })$($a.when), $($a.state)$(if ($wide -ge 100) { ", $($a.files), $($a.size), on $($a.drive)" })"
    "$($C.dim)My backups   $paint$($PcbSigns[$a.kind]) $($C.text)$(Get-Cut $l ($wide - 15))"
}
function Get-PcbMineLines($st, $wide, $room) {
    # My backups as a panel: two lines for each, as many as fit.
    Get-PcbLine 'MY BACKUPS' $wide
    if (-not $st.found.Count) { "$($C.text)$(Get-Cut 'None yet. Press S and your first one appears here.' $wide)"; return }
    $n = [Math]::Max(0, [Math]::Min($st.found.Count, [int][Math]::Floor(($room - 2) / 2)))
    for ($i = 0; $i -lt $n; $i++) {
        $a = Get-PcbAbout $st.found[$i] $st; $w = [Math]::Max(8, $wide - $a.when.Length - 5)
        "$(if ($a.kind -eq 'saved') { $C.green } else { $PcbInk.warn })$($PcbSigns[$a.kind]) $($C.white)$($a.when)$($C.text)   $(Get-Cut $a.state $w)"
        "  $($C.dim)$(Get-Cut "$($a.drive)   $($a.who)   $($a.files) $($a.size)" ($wide - 2))"
    }
    $left = $st.found.Count - $n; "$($PcbInk.off)$($C.highlight) M $($C.black)$($C.text) see $(if ($left) { "all $($st.found.Count)" } else { 'what is in them' }), restore, update"
}

# ---------------------------------------------------------------- a list that fills the window
function Read-PcbList($page, $rows, $keys, $letters, [scriptblock]$Draw, [scriptblock]$Side, [scriptblock]$Mark, $intro) {
    # rows: @{ head = 'a heading' } or a row that $Draw turns into lines: & $Draw row width. $Side makes the panel for the chosen row: & $Side row width lines.
    # keys as in Get-PcbKeys. Returns Enter, Esc or one of the letters, and Again when $Mark gives another answer than before.
    $can = @(for ($i = 0; $i -lt $rows.Count; $i++) { if (-not $rows[$i].head) { $i } }); $was = if ($Mark) { & $Mark }
    while ($true) {
        $size = Start-PcbFrame $page; $wide = Get-PcbWide; $high = [Math]::Max(12, [Console]::WindowHeight - 6); $two = $wide -ge 116
        $page.at = [Math]::Max(0, [Math]::Min($page.at, $can.Count - 1)); $now = if ($can.Count) { $can[$page.at] } else { -1 }; $row = if ($now -ge 0) { $rows[$now] }
        $foot = @(Get-PcbKeys $keys $wide); $lead = @(if ($intro) { Get-Wrapped $intro $wide | ForEach-Object { "$($C.text)$_" }; '' }); $body = [Math]::Max(3, $high - $lead.Count - $foot.Count - 1)
        $right = if ($two) { [int]($wide * 0.42) } else { $wide }; $left = if ($two) { $wide - $right - 4 } else { $wide }; $under = if ($two -or -not $row) { 0 } else { [Math]::Max(3, [int]($body * 0.4)) }; $room = $body - $under - $(if ($under) { 1 } else { 0 })
        $all = New-Object Collections.Generic.List[string]; $from = 0; $to = 0
        for ($i = 0; $i -lt $rows.Count; $i++) {
            if ($rows[$i].head) { if ($i) { $all.Add('') }; $all.Add((Get-PcbLine (Get-Cut $rows[$i].head ($left - 2)) $left)); continue }
            $on = $i -eq $now; $back = if ($on) { $C.bar } else { $C.black }; if ($on) { $from = $all.Count }; $k = 0
            foreach ($l in @(& $Draw $rows[$i] ($left - 2) $back)) { $all.Add("$back$(if ($on -and -not $k) { "$($C.highlight)$Arrow " } else { '  ' })$l"); $k++ }; if ($on) { $to = $all.Count }
        }
        $first = [Math]::Max(0, [Math]::Min([int](($from + $to) / 2 - $room / 2), $all.Count - $room)); $page.room = [Math]::Max(1, [int]($room / 3))
        $list = @(for ($i = $first; $i -lt [Math]::Min($all.Count, $first + $room); $i++) { $all[$i] }); $say = @(if ($row -and $Side) { & $Side $row $right $(if ($two) { $body } else { $under }) })
        $out = New-Object Collections.Generic.List[string]; foreach ($l in $lead) { $out.Add($l) }
        if ($two) { for ($i = 0; $i -lt $body; $i++) { $out.Add("$(Get-PcbPad $(if ($i -lt $list.Count) { $list[$i] } else { '' }) $left)    $(if ($i -lt $say.Count) { $say[$i] })") } }
        else { for ($i = 0; $i -lt $room; $i++) { $out.Add($(if ($i -lt $list.Count) { $list[$i] } else { '' })) }; if ($under) { $out.Add('') }; for ($i = 0; $i -lt $under; $i++) { $out.Add($(if ($i -lt $say.Count) { $say[$i] } else { '' })) } }
        $out.Add(''); foreach ($l in $foot) { $out.Add($l) }; if ($out.Count -gt $high) { $out.RemoveRange($high, $out.Count - $high) }
        Show-PcbLines $page $out $wide; Exit-Jump; $clock = [Diagnostics.Stopwatch]::StartNew()
        while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) { if ($Mark -and $clock.ElapsedMilliseconds -gt 300) { $clock.Restart(); if ("$was" -ne "$(& $Mark)") { return 'Again' } }; Start-Sleep -Milliseconds 20 }
        while ([Console]::KeyAvailable) {
            $k = [Console]::ReadKey($true); if (Test-PaletteKey $k -Slash) { Open-Palette; continue }; $n = [Math]::Max(1, $can.Count); $c1 = "$($k.KeyChar)".ToUpperInvariant()
            switch ($k.Key) {
                'Escape' { return 'Esc' } 'Enter' { if ($can.Count) { return 'Enter' } } 'UpArrow' { $page.at = ($page.at + $n - 1) % $n } 'DownArrow' { $page.at = ($page.at + 1) % $n }
                'PageUp' { $page.at = [Math]::Max(0, $page.at - $page.room) } 'PageDown' { $page.at = [Math]::Min($n - 1, $page.at + $page.room) } 'Home' { $page.at = 0 } 'End' { $page.at = $n - 1 }
                default { if ($c1 -eq '0') { return 'Esc' }; if ($c1 -match '^[A-Z]$' -and $letters.Contains($c1)) { return $c1 } }
            }
        }
    }
}

function Read-PcbPlain($page, $rows, $keys, $letters, $intro) {
    # The same list for simple rows: @{ on; name; text; more }. on = a switch in front, leave it out for none.
    $draw = { param($r, $w, $back) $sw = if ($null -eq $r.on) { '' } else { "$(Get-PcbSwitch ([int]$r.on) ($w -ge 70) $back)" }; $x = $w - (Get-PcbLong $sw) - 2; $n = [Math]::Max(8, [Math]::Min(46, [int]($x * 0.42)))
        "$(if ($sw) { "$sw  " })$($C.white)$(Get-PcbFit $r.name $n)  $(if ($r.paint) { $r.paint } else { $C.text })$(Get-Cut $r.text ([Math]::Max(4, $x - $n - 2)))" }
    $side = { param($r, $w, $n) Get-PcbLine (Get-Cut $r.name.ToUpper() ($w - 4)) $w; foreach ($l in @(Get-Wrapped $r.more $w | Select-Object -First ([Math]::Max(1, $n - 1)))) { "$($C.text)$l" } }
    Read-PcbList $page $rows $keys $letters $draw $side $null $intro
}

# ---------------------------------------------------------------- the pages
function Get-PcbInParts($b, $st) {
    # The parts of a backup with their files, size and places. Everything comes from its own list.
    foreach ($p in $b.info.parts) {
        $n = [long]0; $s = [long]0; $to = @(); foreach ($r in $p.roots) { $c1 = $st.counts.Of($b.dir, "$($r.id)"); if ($c1[0]) { $n += $c1[0]; $s += $c1[1]; $to += $(try { Get-PcbTarget $r } catch { $_.Exception.Message }) } }
        @{ id = "$($p.id)"; name = "$($p.name)"; files = $n; size = $s; to = $to }
    }
}
function Get-PcbInText($p) { if ($p.id -eq 'apps') { 'a list of names' } elseif ($p.files) { "$(Format-Many $p.files), $(Format-Size $p.size)" } else { 'no files of its own' } }
function Show-PcbMine($st, [switch]$Restore) {
    # Every backup, the chosen drive first. -Restore: Enter goes straight to choosing what to put back.
    $page = New-ListPage $(if ($Restore) { 'Choose a backup to restore' } else { 'My backups' }); $page.mine = $true
    $draw = { param($r, $w) $a = Get-PcbAbout $r.b $st; $paint = if ($a.kind -eq 'saved') { $C.green } else { $PcbInk.warn }; $l = "$($a.when)   $($a.ago)"
        "$($C.white)$(Get-PcbFit $l ([Math]::Max(10, $w - 28)))$paint$($PcbSigns[$a.kind]) $(Get-Cut $a.state 26)"
        "$($C.text)$(Get-Cut "$($a.who)   $($a.files)   $($a.size)" $w)" }
    $side = { param($r, $w, $n) $b = $r.b; $a = Get-PcbAbout $b $st
        "$($C.dim)$(Get-Cut $b.dir $w)"; "$($C.text)First made $(Format-PcbWhen $b.info.made), last changed $(Format-PcbWhen $b.info.changed)"
        if ($b.info.state -ne 'done') { "$($C.highlight)$(Get-Cut 'It was stopped before the end. U goes on from there.' $w)" }
        if ($n -ge 8) { ''; Get-PcbLine 'IN IT' $w }; $parts = @(Get-PcbInParts $b $st | Where-Object { $_.files -or $_.id -eq 'apps' }); $k = [Math]::Max(1, $n - $(if ($n -ge 8) { 6 } else { 4 }))
        foreach ($p in @($parts | Select-Object -First $k)) { "$($C.white)$(Get-PcbFit $p.name ([Math]::Max(8, $w - 26)))$($C.text)$((Get-Cut (Get-PcbInText $p) 26).PadLeft(26))" }; if ($parts.Count -gt $k) { "$($C.dim)and $($parts.Count - $k) more: Enter shows them all" } }
    while ($true) {
        $here = @($st.found | Where-Object { (Split-Path $_.dir) -eq $st.base }); $rest = @($st.found | Where-Object { $_ -notin $here }); $rows = @()
        $rows = @(@{ head = "ON THE DRIVE YOU SAVE TO: $(Get-PcbDriveName $st $st.base)" }; $here | ForEach-Object { @{ b = $_ } }) + @(foreach ($g in @($rest | Group-Object { Get-PcbDriveName $st $_.dir })) { @{ head = "ALSO ON $($g.Name)" }; $g.Group | ForEach-Object { @{ b = $_ } } })
        $pick = @($rows | Where-Object { $_.b })
        $intro = if (-not $pick.Count) { "No backup yet. Go back and press S, and your first one appears here.`nI looked for a folder called `"$PcbFolder`" on every drive that is connected." } elseif (-not $here.Count) { 'The drive you save to has no backup yet. These are on other drives.' } else { '' }
        if (-not $pick.Count) { $rows = @() }
        $keys = @(if ($pick.Count) { 'Enter', $(if ($Restore) { 'choose this one' } else { 'look inside' }); if (-not $Restore) { 'R', 'restore' }; 'U', 'bring up to date'; 'O', 'open the folder' }; 'T', 'it is somewhere else'; 'Esc', 'back')
        $key = Read-PcbList $page $rows $keys 'RUOT' $draw $side { "$($st.counts.Done)" } $intro; $b = if ($pick.Count) { $pick[[Math]::Min($page.at, $pick.Count - 1)].b }
        if ($key -eq 'Esc') { return }; if ($key -eq 'Again' -or (-not $b -and $key -ne 'T')) { continue }
        try {
            switch ($key) {
                'T' { $page.shown = $null; Show-Page 'Where is it?'; $x = Select-Folder; if ($x) { $st.extra = $x; Update-PcbFound $st } }
                'O' { Invoke-Item -LiteralPath $b.dir }
                'R' { $page.shown = $null; Show-PcbInside $b }
                'U' { $page.shown = $null; if (Update-PcbOne $st $b) { return } }
                'Enter' { $page.shown = $null; if ($Restore) { Show-PcbInside $b } elseif (Show-PcbLook $st $b) { return } }
            }
        } catch [KitBack] { $page.shown = $null }
    }
}
function Update-PcbOne($st, $b) {
    # Brings one backup up to date. Only a backup of this PC and this user can be: files of another PC would get mixed. True = it ran.
    if (-not (Test-PcbMine $b)) { Show-Page 'Bring up to date'; Out-Wrapped "This backup is of $($b.info.pc), user $($b.info.user). Only a backup of this PC and this user can be brought up to date. You can restore it here." $C.highlight; Wait-Key; return $false }
    Start-PcbUpdate $st $b; [bool]$script:PcbRan
}
function Show-PcbLook($st, $b) {
    # What is inside one backup, by part. True = it was brought up to date, so the list is old.
    $page = New-ListPage 'Inside this backup'
    $draw = { param($p, $w) if ($p.id -eq 'apps' -or $p.files) { $ink = $C.white } else { $ink = $C.dim }; "$ink$(Get-PcbFit $p.name ([Math]::Max(8, $w - 30)))$($C.text)$((Get-PcbInText $p).PadLeft(30))" }
    $side = { param($p, $w, $n) Get-PcbLine (Get-Cut $p.name.ToUpper() ($w - 4)) $w
        $t = if ($p.id -eq 'apps') { 'The names of the apps that were on that PC. With restore, A, most of them can be installed again.' } elseif ($p.files) { "Goes back to:`n$($p.to -join "`n")" } else { 'Nothing was saved under this name: it was empty, only in the cloud, or saved together with a bigger folder.' }
        $l = @(Get-Wrapped $t $w); foreach ($x in @($l | Select-Object -First ([Math]::Max(1, $n - 2)))) { "$($C.text)$x" } }
    while ($true) {
        $a = Get-PcbAbout $b $st; $parts = @(Get-PcbInParts $b $st | Sort-Object { -$_.size }); $rows = @(@{ head = 'WHAT IS SAVED' }) + $parts
        $key = Read-PcbList $page $rows @('R', 'restore'; 'U', 'bring up to date'; 'O', 'open the folder'; 'Esc', 'back') 'RUO' $draw $side { "$($st.counts.Has($b.dir))" } "$($a.who)   $($a.when), $($a.ago)   $($a.state)   $($a.files)   $($a.size)`n$($b.dir)"
        if ($key -eq 'Esc') { return $false }; if ($key -in 'Again', 'Enter') { continue }
        try { switch ($key) { 'O' { Invoke-Item -LiteralPath $b.dir } 'R' { $page.shown = $null; Show-PcbInside $b } 'U' { $page.shown = $null; if (Update-PcbOne $st $b) { return $true } } } } catch [KitBack] { $page.shown = $null }
    }
}
