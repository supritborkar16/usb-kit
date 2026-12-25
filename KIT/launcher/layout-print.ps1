# The whole themes that look printed: Tiles, Case file, Morning paper, Two panes, Metro map, and Conversation. layouts.ps1 loads this file.
# Same rules as layout-more.ps1, which also holds what they share.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$BoxThin = "$([char]0x250C)$HLine$([char]0x2510)$([char]0x2502)$([char]0x2514)$([char]0x2518)"
$BoxTwo = "$([char]0x2554)$([char]0x2550)$([char]0x2557)$([char]0x2551)$([char]0x255A)$([char]0x255D)"
$Heavy = [string][char]0x2501

function Get-TaskLine($m) { $due = "$(Format-Due $m.due)"; $n = Get-Days $m.due; @{ text = $m.text; due = $due; hot = ($null -ne $n -and $n -le 1); late = ($null -ne $n -and $n -lt 0) } }

# ---------------------------------------------------------------- Tiles
$TileInks = '#ff7a59', '#3bb3ff', '#ffd166', '#54d69a', '#c49bff', '#ff8fb3', '#7ad7e0', '#b8c4cc', '#ffa94d', '#8ce99a', '#6ea8fe', '#e0a0ff'
function Show-TilesLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back)
    $tiles = @((Get-LookRows $d) + $d.letters | Select-Object -First 12); $n = $tiles.Count
    $across = if ($W -ge 104) { 6 } else { 4 }; $down = [int][Math]::Ceiling($n / $across)
    if ($d.nav.Count -ne $down) { Set-LookNav $d @(for ($i = 0; $i -lt $down; $i++) { , @($tiles[($i * $across)..([Math]::Min($n, ($i + 1) * $across) - 1)]) }) }
    $panel = if ($H -ge 26) { 7 } elseif ($H -ge 23 -and $down -lt 3) { 5 } else { 0 }; $gapX = 1; $gapY = if ($H -ge 26) { 1 } else { 0 }
    $wide = [int][Math]::Floor(($W - 6 - ($across - 1) * $gapX) / $across); $high = [int][Math]::Floor(($H - 4 - $panel - ($down - 1) * $gapY) / $down); $own = (Get-Colour $script:T.id) -ne 'theme'
    $g.Text(0, 3, ($d.name.ToCharArray() -join ' '), $c.white); $g.End(0, $W - 3, (Get-LookTime $d), $c.soft)
    for ($i = 0; $i -lt $n; $i++) {
        $m = $tiles[$i]; $r = 2 + [int][Math]::Floor($i / $across) * ($high + $gapY); $q = 3 + ($i % $across) * ($wide + $gapX); $on = $m.pick -eq $d.sel
        $x = if ($own) { [KitGrid]::Mix($c.main, $c.white, 0.07 * ($i % 5)) } else { Get-Ink $TileInks[$i % 12] }
        $fill = if ($on) { if ($d.flash) { $c.white } else { [KitGrid]::Mix($c.back, $x, 0.9) } } else { [KitGrid]::Mix($c.back, $x, 0.17) }
        $edge = if ($gapY) { $high } else { $high - 1 }; $broad = if ($i % $across -eq $across - 1) { $W - 3 - $q } else { $wide }
        $g.Fill($r, $q, $edge, $broad, $fill); $low = $r + $edge - 1
        $g.Text($r + [int]($edge -ge 5), $q + 2, $m.key, $(if ($on) { $c.back } else { $x }))
        $info = @(if ($edge -ge 7) { Get-Wrapped $m.info ($wide - 4) | Select-Object -First 2 } elseif ($edge -ge 4) { Get-Short $m.info ($wide - 4) })
        $y = $low - $info.Count - [int]($edge -ge 5); if ($edge -lt 4) { $y = $r + 1 }
        $g.Text($y, $q + 2, (Get-Short $m.name ($wide - 4)), $(if ($on) { $c.back } else { $c.white })); foreach ($l in $info) { $y++; $g.Text($y, $q + 2, $l, $(if ($on) { $c.back } else { $x })) }
    }
    if ($panel) {
        $r = 2 + $down * ($high + $gapY); $a = [int]($W * 0.58) - 3; $b = 3 + $a + 1; $k = $W - 3 - $b; $tall = $panel - 1
        $g.Fill($r, 3, $tall, $a, $c.panel); $g.Fill($r, $b, $tall, $k, $c.panel); $g.Text($r + 1, 5, 'Today', $c.soft); $g.Text($r + 1, $b + 2, 'This PC', $c.soft)
        $most = $tall - 2; $y = $r + 2
        foreach ($m in @($d.todo | Select-Object -First $most)) { if (-not $m) { continue }; $l = Get-TaskLine $m; $g.Text($y, 5, "$([char]0x25A1) $(Get-Short $l.text ($a - 22))", $c.ink); $g.End($y, 3 + $a - 2, $l.due, $(if ($l.hot) { $c.warn } else { $c.soft })); $y++ }
        if ($d.loaded -and -not $d.todo) { $g.Text($y, 5, 'No tasks. Press T, then M, to add one.', $c.ink) }
        $y = $r + 2; foreach ($p in @(@(, @('CPU', $d.cpu)) + @(, @('Memory', $d.mem)) + @(, $(if ($null -ne $d.power) { @('Battery', $d.power) } else { @('Stick', $d.usb) })) | Select-Object -First $most)) { $g.Text($y, $b + 2, $p[0], $c.ink); Show-LookBar $g $y ($b + 11) ($k - 18) $p[1] $(if ($p[0] -eq 'Battery') { $c.good } else { $c.main }) $c.line; $g.End($y, $b + $k - 1, (Get-Percent $p[1]), $c.soft); $y++ }
    }
    if ($W -ge 100) { $g.Text($H - 1, 3, (Get-Short $d.status ($W - 72)), (Get-LevelInk $d $c.good)); $g.End($H - 1, $W - 3, 'Ctrl+Space Search   O Options   0 Shut down', $c.soft) }
    else { $g.Text($H - 1, 3, $(if ($d.level -ne 'calm') { Get-Short $d.status ($W - 6) } else { 'Ctrl+Space Search   O Options   0 Shut down' }), (Get-LevelInk $d $c.soft)) }
}

# ---------------------------------------------------------------- Case file
function Get-CaseState($m) {
    # What is really there, not a decoration.
    try { switch ($m.key) {
        '1' { if (Test-Agent (Get-Agent)) { 'Ready' } else { 'Not on this stick' } }
        '2' { if (-not (Test-Path -LiteralPath $Apps['KeePassXC'])) { 'Not on this stick' } elseif (Test-Path -LiteralPath $Vault) { 'LOCKED' } else { 'No vault yet' } }
        default { 'Ready' }
    } } catch { 'Ready' }
}
function Show-CaseLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne $rows.Count) { Set-LookNav $d $rows }
    $n = $rows.Count; $side = $W -ge 108; $in = if ($side) { $W - 40 } else { $W - 6 }; $flat = $H -lt 26; $lf = 3
    $g.Text(0, $lf, "CASE FILE   $env:COMPUTERNAME", $c.soft); $g.End(0, $W - 3, (Get-LookTime $d), $c.soft); $g.Text(1, $lf, $HLine * [int](($W - 6) * $d.p), $c.line)
    $r = 3 + (Show-LookName $g $d 3 $lf ($W - 6) $c.white $c.fade -Flat:$flat) + 1
    $foot = $H - 4; $gap = [Math]::Max(1, [Math]::Min(3, [int][Math]::Floor(($foot - $r - 2) / $n))); $a = $lf + 6; $b = $lf + 27; $z = $lf + $in - 18
    $g.Text($r, $lf, 'No', $c.soft); $g.Text($r, $a, 'Subject', $c.soft); $g.Text($r, $b, 'Notes', $c.soft); $g.Text($r, $z, 'Status', $c.soft); $g.Text($r + 1, $lf, $HLine * [int]($in * $d.p), $c.line)
    $seen = [int][Math]::Ceiling($n * $d.p)
    for ($i = 0; $i -lt $seen; $i++) {
        $m = $rows[$i]; $q = $r + 2 + $i * $gap; $on = $m.pick -eq $d.sel; if (-not $d.cache["s$i"]) { $d.cache["s$i"] = Get-CaseState $m }; $state = $d.cache["s$i"]
        $mark = if ($on) { $c.main } else { $c.mid }; if ($on) { $g.Fill($q, 1, 1, $in + 3, $(if ($d.flash) { $c.main } else { $c.bar })); $g.Text($q, 1, $Arrow, $c.main); if ($d.flash) { $mark = $c.white } }
        $g.Text($q, $lf, $m.key, $mark); $g.Text($q, $a, $m.name, $(if ($on) { $c.white } else { $c.ink })); $g.Text($q, $b, (Get-Short $m.long ($z - $b - 2)), $(if ($on) { $c.mid } else { $c.soft })); $g.Text($q, $z, $state, $(if ($state -ne 'Ready') { $c.main } elseif ($on) { $c.mid } else { $c.soft }))
    }
    if ($side) {
        $x = $W - 32; $g.Box($r, $x, 9, 29, $c.line, $BoxThin); $g.Text($r, $x + 2, ' This PC ', $c.soft); $q = $r + 2
        $backup = if ($null -eq $d.backup) { 'never' } elseif ($d.backup -lt 1) { 'today' } else { "$($d.backup) days ago" }
        foreach ($p in @('Processor', (Get-Percent $d.cpu), ($d.cpu -ge 88)), @('Memory', (Get-Percent $d.mem), ($d.mem -ge 93)), @('Stick used', (Get-Percent $d.usb), ($d.usb -ge 97)), @('Battery', $(if ($null -eq $d.power) { 'none' } else { "$($d.power)%" }), ($null -ne $d.power -and $d.power -le 20)), @('Kit backup', $backup, ($null -eq $d.backup -or $d.backup -gt 7))) {
            $g.Text($q, $x + 2, $p[0], $c.soft); $g.Text($q, $x + 15, $p[1], $(if ($p[2]) { $c.main } else { $c.ink })); $q++
        }
        $q = $r + 10; $tall = $foot - $q
        if ($tall -ge 5) {
            $g.Box($q, $x, $tall, 29, $c.line, $BoxThin); $g.Text($q, $x + 2, ' Open cases ', $c.soft); $most = [int][Math]::Floor(($tall - 2) / 2); $y = $q + 1
            foreach ($m in @($d.todo | Select-Object -First $most)) { if (-not $m) { continue }; $l = Get-TaskLine $m; $g.Text($y, $x + 2, (Get-Short $l.text 25), $c.ink); $g.Text($y + 1, $x + 2, $(if ($l.due) { $l.due } else { 'no date' }), $(if ($l.hot) { $c.main } else { $c.soft })); $y += 2 }
            if ($d.loaded -and -not $d.todo) { $g.Text($y, $x + 2, 'None', $c.soft) }
        }
    }
    $g.Text($foot, $lf, $HLine * [int](($W - 6) * $d.p), $c.line); $g.Text($H - 3, $lf, (Get-Short $(if ($d.level -ne 'calm') { "Look at this: $($d.status)" } else { $d.status }) ($W - 6)), $(if ($d.level -ne 'calm') { $c.main } else { $c.mid }))
    Show-InkKeys $g $d ($H - 1) $lf ($W - 6) 1 $c.ink $c.soft
}

# ---------------------------------------------------------------- Morning paper
function Show-PaperLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne $rows.Count) { Set-LookNav $d $rows }
    $n = $rows.Count; $lf = 3; $in = $W - 6; $flat = $H -lt 26; $half = if ($W -ge 100) { [int]($W * 0.53) } else { [int]($W * 0.47) }; $left = $half - $lf - 3; $x = $half + 3; $right = $W - 3 - $x
    $head = "THE $($d.name) TIMES"; $wide = "T H E   $($d.name.ToCharArray() -join ' ')   T I M E S"; $g.Mid(0, 0, $W, $(if ($wide.Length -le $in) { $wide } else { $head }), $c.ink)
    $g.Text(1, $lf, ([string][char]0x2550) * $in, $c.ink); $g.Text(2, $lf, $d.day, $c.soft); $g.Mid(2, 0, $W, $(if ($d.timer) { $d.timer } else { $d.clock }), $(if ($d.timer) { $c.main } else { $c.ink })); $g.End(2, $W - 3, $(if ($null -ne $d.power) { "Battery $($d.power) percent" } else { 'Free, on every stick' }), $c.soft); $g.Text(3, $lf, $HLine * $in, $c.soft)
    $count = $d.todo.Count; $late = $d.late
    $title = switch (Get-Option 'headline') { 'clock' { $d.clock.Replace(':', '.') } 'name' { $d.name } default { if ($late) { "$late LATE" } elseif ($count) { "$count TASK$(if ($count -ne 1) { 'S' })" } else { 'ALL CLEAR' } } }
    $r = 5; $r += Show-LookName $g $d $r $lf $left $(if ($late) { $c.main } else { $c.ink }) $(if ($late) { $c.main } else { $c.ink }) $title -Flat:$flat; $r++
    $end = $H - 4; $spare = $end - $r
    $put = { param($name, $text, $most, $ink) if ($r -ge $end) { return }; if ($name) { $g.Text($r, $lf, $name, $c.soft); Set-Variable r ($r + 1) -Scope 1 }; foreach ($l in @(Get-Wrapped $text $left | Select-Object -First $most)) { if ($r -ge $end) { break }; $g.Text($r, $lf, $l, $ink); Set-Variable r ($r + 1) -Scope 1 }; Set-Variable r ($r + 1) -Scope 1 }
    if ($d.loaded) {
        $story = if ($count) { (@($d.todo | Select-Object -First 4) | ForEach-Object { $l = Get-TaskLine $_; "$($l.text)$(if ($l.late) { " is late: $($l.due)." } elseif ($l.due) { " is due $($l.due)." } else { ' can wait.' })" }) -join ' ' } else { 'Nothing is waiting for you. Press T, then M, to add a task.' }
        & $put '' "$story$(if ($count -gt 4) { " And $($count - 4) more inside." })" $(if ($spare -ge 20) { 6 } elseif ($spare -ge 12) { 4 } else { 2 }) $c.ink
        if ($spare -ge 12) { & $put 'Your agent' (Get-InkLine $d 'agent') 2 $c.ink }
        & $put 'This PC' "$($d.status)$(if ($d.status -notmatch '[.!?]$') { '.' })" 2 (Get-LevelInk $d $c.ink)
        if ($spare -ge 16) { & $put 'The stick' "$(Get-BackupLine $d). $($d.free)." 2 $c.ink }
        if ($spare -ge 20 -and $d.did) { & $put 'Yesterday and today' ((@($d.did | Select-Object -First 4) | ForEach-Object { "$($_.text)." }) -join ' ') 4 $c.ink }
    }
    for ($i = 4; $i -lt $H - 3; $i++) { $g.Text($i, $half, [string][char]0x2502, $c.soft) }
    $g.Text(5, $x, 'Inside today', $c.soft); $gap = [Math]::Max(1, [Math]::Min(4, [int][Math]::Floor(($H - 11) / $n)))
    for ($i = 0; $i -lt $n; $i++) {
        $m = $rows[$i]; $q = 7 + $i * $gap; $on = $m.pick -eq $d.sel; $lit = $on -and $d.flash; if ($on) { $g.Fill($q, $x - 1, 1, $right + 2, $(if ($lit) { $c.main } else { $c.bar })) }
        $g.Text($q, $x, $m.name, $(if ($lit) { $c.back } else { $c.ink })); if ($right -ge 34) { $g.Text($q, $x + 16, (Get-Short $m.info ($right - 19)), $(if ($lit) { $c.back } else { $c.soft })) }; $g.End($q, $W - 3, $m.key, $(if ($lit) { $c.back } else { $c.main }))
    }
    $g.Text($H - 3, $lf, $HLine * $in, $c.soft); Show-InkKeys $g $d ($H - 2) $lf $in 1 $c.main $c.soft
}

# ---------------------------------------------------------------- Two panes
function Get-PaneRows($d, $kind) {
    switch ($kind) {
        'tasks' { foreach ($m in @($d.todo)) { if ($m) { $l = Get-TaskLine $m; , @($l.text, $l.due) } } }
        'did' { foreach ($x in @($d.did)) { if ($x) { , @($x.text, (Format-InkTime $x.at)) } } }
        default { if (-not $d.cache.ideas) { $d.cache.ideas = @(try { Get-Ideas | Select-Object -First 60 } catch { }) }; foreach ($x in $d.cache.ideas) { , @($x.text, $x.when) } }
    }
}
function Show-PanesLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne $rows.Count) { Set-LookNav $d $rows }
    $half = [int][Math]::Floor($W / 2); $high = $H - 3; $kind = Get-Option 'right'
    $g.Box(0, 0, $high, $half, $c.soft, $BoxTwo); $g.Text(0, 2, " $($d.name) ", $c.ink); $g.Box(0, $half, $high, $W - $half, $c.soft, $BoxTwo); $g.Text(0, $half + 2, " $(Get-OptionName 'right') ", $c.ink); $g.End(0, $W - 2, " $(Get-LookTime $d) ", $c.ink)
    $all = @($rows) + @($d.letters); $gap = if ($high - 4 -ge 3 * $rows.Count) { 2 } else { 1 }
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $m = $rows[$i]; $r = 2 + $i * $gap; $on = $m.pick -eq $d.sel; if ($on) { $g.Fill($r, 1, 1, $half - 2, $(if ($d.flash) { $c.main } else { $c.pick })) }
        $g.Text($r, 3, $m.key, $(if ($on) { $c.dark } else { $c.ink })); $g.Text($r, 6, $m.name, $(if ($on) { $c.dark } else { $c.main })); $g.Text($r, 23, (Get-Short $m.info ($half - 25)), $(if ($on) { $c.dark } else { $c.ink }))
    }
    $r = 2 + $rows.Count * $gap + 1; foreach ($m in $d.letters) { if ($r -ge $high - 3) { break }; $g.Text($r, 3, $m.key, $c.soft); $g.Text($r, 6, $m.name, $c.soft); $g.Text($r, 23, (Get-Short $m.info ($half - 25)), $c.soft); $r++ }
    $g.Text($high - 3, 1, $HLine * ($half - 2), $c.soft); $g.Text($high - 2, 3, (Get-Short $d.status ($half - 6)), (Get-LevelInk $d $c.ink))
    $wide = $W - $half; if ($d.loaded) {
        $list = @(Get-PaneRows $d $kind); $most = $high - 6; $r = 2
        foreach ($p in @($list | Select-Object -First $most)) { $g.Text($r, $half + 3, (Get-Short $p[0] ($wide - 8 - "$($p[1])".Length)), $c.main); $g.End($r, $W - 3, "$($p[1])", $c.ink); $r++ }
        if (-not $list) { $g.Text(2, $half + 3, (Get-Short $(switch ($kind) { 'tasks' { 'No tasks. Press T, then M, to add one.' } 'did' { 'Nothing yet. This fills up by itself.' } default { 'No ideas yet.' } }) ($wide - 6)), $c.ink) }
        $g.Text($high - 2, $half + 3, (Get-Short "$($list.Count) in this list     $($d.free)" ($wide - 6)), $c.ink)
    }
    $g.Text($high - 3, $half + 1, $HLine * ($wide - 2), $c.soft)
    # The key bar at the bottom, like it always was.
    $short = @{ '1' = 'Agent'; '3' = 'Check'; '4' = 'Set'; '5' = 'Theme'; '6' = 'Save'; 'T' = 'Tools' }
    $names = @($rows | ForEach-Object { , @($_.key, $(if ($short[$_.key]) { $short[$_.key] } else { $_.name })) }) + @(, @('J', 'Ask')) + @(, @('C', 'Right')) + @(, @('O', 'Look')) + @(, @('0', 'Quit')); if ($W -lt 100) { $names = @($names | Where-Object { $_[0] -notin 'J', '0' }) }; $each = [int][Math]::Floor($W / $names.Count)
    $g.Fill($H - 2, 0, 1, $W, $c.back); $g.Fill($H - 1, 0, 1, $W, $c.dark); for ($i = 0; $i -lt $names.Count; $i++) { $q = $i * $each; $g.Text($H - 1, $q, $names[$i][0], $c.ink, $c.dark); $s = $names[$i][1]; $s = $s.Substring(0, [Math]::Min($s.Length, $each - 3)); $g.Text($H - 1, $q + 1, $s.PadRight($each - 2), $c.dark, $c.pick) }
    if ($W -ge 90) { $g.Text($H - 2, 1, 'Up/Down and Enter, or press a key from the bar below', $c.soft) }
}

# ---------------------------------------------------------------- Metro map
# m = the main menu by its key, x = a letter tool, t = a Toolbox tool. A Toolbox letter that the menu already uses would open something else, so those are left out.
$MetroLines = @(
    @{ name = 'Agent line'; ink = 'one'; stops = 'm1 xJ tW tG tV tP' }
    @{ name = 'Everyday line'; ink = 'two'; stops = 'm6 m5 tM tS xB tY' }
    @{ name = 'Safe line'; ink = 'three'; stops = 'm2 m3 tK tH xL xD' }
)
function Show-MetroLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back)
    if (-not $d.stops) {
        $fit = [Math]::Max(3, [Math]::Min(6, [int][Math]::Floor(($W - 10) / 16)))
        $find = { param($s) $k = $s.Substring(1); $lo, $hi = switch ($s[0]) { 'm' { 0, 99 } 'x' { 100, 199 } default { 300, 398 } }; $d.by.Values | Where-Object { $_.key -eq $k -and $_.pick -ge $lo -and $_.pick -le $hi } | Select-Object -First 1 }
        $d.stops = @(foreach ($l in $MetroLines) { , @($l.stops.Split(' ') | ForEach-Object { & $find $_ } | Where-Object { $_ } | Select-Object -First $fit) }); $d.last = @((& $find 'm4'), (& $find 'xT'), (& $find 'm0'))
        Set-LookNav $d (@($d.stops) + @(, $d.last))
    }
    $pitch = [Math]::Max(5, [int][Math]::Floor(($H - 7) / 3)); $lf = 3; $on = 3
    $g.Text(0, $lf, ($d.name.ToCharArray() -join ' '), $c.ink); if ($W -ge 100) { $g.Mid(0, 0, $W, 'Choose a stop by its number or letter', $c.soft) }; $g.End(0, $W - 3, (Get-LookTime $d), $c.soft)
    for ($n = 0; $n -lt 3; $n++) {
        $line = $MetroLines[$n]; $ink = if ($n -eq 0) { $c.main } else { $c[$line.ink] }; $r = 2 + $pitch * $n + [int][Math]::Floor(($pitch - 5) / 3); $stops = $d.stops[$n]; $step = [int][Math]::Floor(($W - 24) / [Math]::Max(1, $stops.Count - 1))
        $g.Text($r, $lf, $line.name, $ink); $g.Text($r + 2, $lf, $Heavy * [int](($W - 6) * $d.p), $ink)
        for ($i = 0; $i -lt $stops.Count; $i++) {
            $m = $stops[$i]; $q = 9 + $step * $i; $name = [Math]::Max($lf, $q - [int][Math]::Floor($m.name.Length / 2)); if ($q -ge 3 + ($W - 6) * $d.p) { break }
            if ($m.pick -eq $d.sel) { $on = $n; $box = if ($d.flash) { $c.ink } else { $ink }; $g.Text($r + 1, $q - 1, ([string][char]0x2584) * 3, $box); $g.Text($r + 2, $q - 1, " $($m.key) ", $c.back, $box); if ($pitch -ge 6) { $g.Text($r + 3, $q - 1, ([string][char]0x2580) * 3, $box) }; $g.Text($r + $(if ($pitch -ge 6) { 4 } else { 3 }), $name, $m.name, $c.ink) }
            else { $g.Text($r + 1, $q, $m.key, $ink); $g.Text($r + 2, $q, $DotMark, $ink); $g.Text($r + 3, $name, $m.name, $c.mid) }
        }
        if ($on -eq $n) { $d.track = @(($r + 2), $ink) }
    }
    if ($on -eq 3) { $d.track = $null }
    $d.box = @(0, 0, $H, $W); $q = $lf; $r = $H - 4
    foreach ($m in $d.last) { $s = " $($m.key)  $($m.name) "; if ($m.pick -eq $d.sel) { $g.Text($r, $q, $s, $c.back, $c.mid) } else { $g.Text($r, $q + 1, $m.key, $c.mid); $g.Text($r, $q + 4, $m.name, $c.mid) }; $q += $s.Length + 3 }
    $g.End($r, $W - 3, (Get-Short $d.by[$d.sel].long ($W - $q - 5)), $c.soft); $g.Text($H - 3, $lf, $HLine * ($W - 6), $c.line)
    $g.Text($H - 2, $lf, (Get-Short "Service     $(if ($d.level -eq 'calm') { 'Good service on all lines' } else { $d.status })" ([int]($W * 0.5))), (Get-LevelInk $d $c.three)); $g.End($H - 2, $W - 3, (Get-Short (Get-InkLine $d 'tasks') ([int]($W * 0.42))), $c.soft)
    $g.Text($H - 1, $lf, 'Arrow keys = walk the map     Enter = get off here     O = options', $c.soft)
}
function Show-MetroArt($g, $row, $col, $rows, $cols, $t, $p) { $x = $g.Tag.track; if ($x -and $Set.animations -and $p -ge 1) { $g.Train($x[0], 3, $g.W - 4, $t, $x[1], $script:T.ink.back) } }

# ---------------------------------------------------------------- Conversation: every tool is a reply you can pick
$TalkColours = @{
    warm      = @{ back = '#17130f'; ink = '#f3e9dc'; main = '#e08a5b'; bubble = '#2a221b'; soft = '#9c8a78' }
    ink       = @{ back = '#faf8f3'; ink = '#16130f'; main = '#c1121f'; bubble = '#eee7da'; soft = '#756c60'; warn = '#a34700'; bad = '#b00020'; good = '#1f7a3d' }
    reactor   = @{ back = '#03070f'; ink = '#bee1f0'; main = '#00d2ff'; bubble = '#0a2233'; soft = '#5b8aa6' }
    astrolabe = @{ back = '#14120b'; ink = '#d2c9ae'; main = '#ffe9a0'; bubble = '#26221a'; soft = '#8f8468' }
    prism     = @{ back = '#04130f'; ink = '#e6ebd2'; main = '#22cfa4'; bubble = '#0c2a23'; soft = '#5f9d90' }
    sigil     = @{ back = '#140b04'; ink = '#f2e2c8'; main = '#ff9a1f'; bubble = '#2b1a0c'; soft = '#a8753f' }
}
function Get-TalkColours { $x = $TalkColours[(Get-Option 'colours' 'talk')].Clone(); $x.mid = $x.ink; $x.bar = $x.bubble; $x.line = $x.bubble; $x.panel = $x.back; $x }
$TalkAsks = @{ '1' = 'I want to ask you something'; '2' = 'open my passwords'; '3' = 'does everything work on this PC?'; '4' = 'show me the settings'; '5' = 'I want another look'; '6' = 'save this PC before a reset'; 'T' = 'show me all the tools' }
function Show-TalkLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; $n = $rows.Count
    $down = [int][Math]::Ceiling($n / 2); if ($d.nav.Count -ne $down) { Set-LookNav $d @(for ($i = 0; $i -lt $down; $i++) { , @($rows[$i], $rows[$i + $down] | Where-Object { $_ }) }) }
    $air = if ($H -ge 29) { 1 } else { 0 }; $wide = [Math]::Min(80, [int]($W * 0.62)); $m = $d.by[$d.sel]; $need = 13 + 4 * $air + $down * (1 + $air); $y = 1 + [Math]::Max(0, [int][Math]::Floor(($H - 5 - $need) / 3)); if ($H -lt 32) { $y = if ($H -ge 30) { 2 } else { 1 } }
    $g.Text(0, 3, "$DotMark $($d.name)", $c.main); $g.End(0, $W - 3, (Get-LookTime $d), $c.soft)
    $say = { param($r, $lines) $g.Fill($r, 3, $lines.Count + 2 * $air, $wide, $c.bubble); $k = 0; foreach ($l in $lines) { $g.Text($r + $air + $k, 5, (Get-Short $l ($wide - 4)), $c.ink); $k++ } }
    $tasks = if (-not $d.loaded) { '' } elseif ($d.todo) { $l = Get-TaskLine $d.todo[0]; "You have $($d.todo.Count) open task$(if ($d.todo.Count -ne 1) { 's' }). $(if ($l.due) { "$($l.text) is due $($l.due)." } else { "First: $($l.text)." })" } else { 'You have no open tasks. Enjoy the quiet.' }
    $now = if ($d.level -ne 'calm') { "$($d.status)." -replace '\.\.$', '.' } elseif ($null -ne $d.power) { "Battery is at $($d.power) percent." } else { 'This PC is fine.' }
    if ($d.p -lt 0.3) { & $say $y @("$DotMark $DotMark $DotMark", '') } else { & $say $y @((Add-Greeting $now), $tasks) }
    $r = $y + 3 + 2 * $air
    if ($d.p -ge 0.5) { $ask = if ($d.text -or $d.hold) { '...' } else { $TalkAsks[$m.key] }; if (-not $ask) { $ask = "open $($m.name)" }; $k = $ask.Length + 4; $tall = 1 + 2 * $air; $g.Fill($r, $W - 3 - $k, $tall, $k, $(if ($d.flash) { $c.ink } else { $c.main })); $g.Text($r + $air, $W - 1 - $k, $ask, $c.back) }
    $r += 2 + 2 * $air
    if ($d.p -ge 0.75) {
        & $say $r @("$($m.name): $($m.long.Substring(0, 1).ToLower())$($m.long.Substring(1)). Shall I?"); $r += 2 + 2 * $air
        for ($i = 0; $i -lt $n; $i++) { $x = $rows[$i]; $q = $r + ($i % $down) * (1 + $air); $k = 5 + [int][Math]::Floor($i / $down) * 32; $on = $x.pick -eq $d.sel; if ($on) { $g.Fill($q, $k - 1, 1, 26, $c.bubble) }; $g.Text($q, $k, $x.key, $c.main); $g.Text($q, $k + 2, $x.name, $(if ($on) { $c.ink } else { $c.main })) }
    }
    Show-TypeBox $g $d ($H - 5) 3 ($W - 6) $c.soft "Reply to $($d.agent), or type / to search"
    $g.Text($H - 1, 3, $(if ($d.text) { "Enter = send it to $($d.agent)     Esc = clear" } else { 'Arrows and Enter = pick a reply     Tab = other colours     O = options' }), $c.soft)
}
