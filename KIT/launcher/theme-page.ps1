# The Themes page: point at a theme and the whole window changes with it. Its own choices, colour, picture, background and opening are here too. layouts.ps1 loads this file.
# A large window shows cards with the theme below them, a usual one a list with the theme next to it, and a small one only the list and the choices.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$ThemeKeeps = 'theme', 'layout', 'themeBefore', 'themeOptions', 'colours', 'layoutPicture', 'inkBoxes', 'themeArt', 'opening'      # what this page changes. Esc puts it all back.

function Show-Themes([switch]$Options) {
    # -Options = start in the choices of the theme in use, which is what O on the main menu does.
    $script:InkNow = $null; $script:ArtNow = $null; $was = @{}; foreach ($k in $ThemeKeeps) { $was[$k] = $Set[$k] }
    $s = @{ was = $was; kept = $false; wrote = $false }
    try { Read-ThemePage $s ([bool]$Options) }
    finally {
        $script:TryColour = @{}
        if (-not $s.kept) {
            foreach ($k in $ThemeKeeps) { $Set[$k] = $was[$k] }
            $script:Joined = @{ theme = $Set.theme; layout = $Set.layout }; if ($s.wrote) { Save-Settings }
        }
        [void](Use-Theme $Set.theme)
    }
    if ($s.kept -and $Set.theme -ne $was.theme) { Start-Opening; if ($Set.greeting) { Say $T.hello } }
}

# ---------------------------------------------------------------- the page
function Get-PageInk($t) {
    # The colours of a theme as numbers, also of one that is only a folder.
    if ($t.whole) { return $t.ink }
    $n = { param($c) $c[0] * 65536 + $c[1] * 256 + $c[2] }
    @{ back = $(if ($Set.transparent) { -2 } else { 0 }); ink = 0xffffff; mid = (& $n $t.rgb.text); soft = (& $n $t.rgb.dim); line = (& $n $t.rgb.dim); bar = (& $n $t.rgb.selected); main = (& $n $t.rgb.accent); warn = (& $n $t.rgb.highlight); bad = 0xff5050; good = 0x3cffaa }
}
function New-ThemePage($s) {
    # Works out where everything goes in this window.
    $w = [Console]::WindowWidth; $h = [Console]::WindowHeight; $s.size = Get-Size; $s.g = New-Object KitGrid $w, $h, 0, 0
    $s.mode = if ($w -ge 150 -and $h -ge 42) { 'cards' } elseif ($w -ge 108 -and $h -ge 26) { 'side' } else { 'list' }
    $s.view = switch ($s.mode) {
        'cards' { $s.across = [int][Math]::Floor(($w - 5) / 23); $s.lines = [Math]::Min(3, [int][Math]::Ceiling($s.ids.Count / $s.across)); $s.card = if ($h -ge 48 -and $s.lines -lt 3) { 5 } else { 3 }; if ($h - $s.lines * 5 -lt 28) { $s.lines = 2 }; $top = 4 + $s.lines * ($s.card + 2); @($top, 4, ($h - $top - 2), ($w - 58)) }
        'side' { @(3, 32, ($h - 6), ($w - 34)) }
        default { $null }
    }
}
function Set-ThemeNow($s) {
    # Another theme, or a choice in it: everything is made again in its colours.
    $id = $s.ids[$s.at]; $Set.theme = $id; $s.problem = Use-Theme $id; $s.whole = $true; $s.rows = @(Get-ThemeRows); $s.row = [Math]::Min($s.row, $s.rows.Count - 1); $s.pv = $null
    $s.list[$s.at] = $script:T; Out-Raw (Get-GroundCode); $s.c = Get-PageInk $script:T
    if (-not $s.view -or $s.problem) { return }
    try { $s.pv = New-ThemeView $s } catch { $s.problem = $_.Exception.Message }
}
function New-ThemeView($s) {
    # The real main menu of the theme, in a box on this page.
    $top, $left, $high, $wide = $s.view; $g = New-Object KitGrid $wide, $high, 0, 0; $g.OutTop = $top; $g.OutLeft = $left; $g.Part = $true; $id = $script:T.id
    if (-not $script:T.whole) {
        # A theme from KIT\themes has Reactor's menu with its own core.
        $row = $script:Row0; $col = $script:Col0; $y = [Math]::Max(0, [int][Math]::Floor(($high - 20) / 2)); $script:Row0 = $top + $y - 2; $script:Col0 = $left - 1
        try { $art = Get-ThemeArt } finally { $script:Row0 = $row; $script:Col0 = $col }
        if ($art.problem) { $s.problem = $art.problem }
        return @{ g = $g; art = $art; tick = 0; fresh = $true }
    }
    $d = New-LayoutData $id; $d.preview = $true; $d.sel = 0; $look = $Layouts[$id]; [void](Update-LayoutData $d)
    if (-not $s.data) { Read-InkData $d; $s.data = @{ todo = $d.todo; folders = $d.folders; did = $d.did; free = $d.free } } else { foreach ($k in $s.data.Keys) { $d[$k] = $s.data[$k] }; $d.loaded = $true }
    $d.p = 1.0
    @{ g = $g; d = $d; look = $look; fresh = $true }
}
function Show-FolderView($s, $v) {
    $c = $s.c; $g = $v.g; $W = $g.W; $H = $g.H; $g.Clear($c.back); $x = 45; $in = $W - $x - 2; $d = @{ name = (Get-FrontName).ToUpper(); cache = @{} }; $n = { param($q) $q[0] * 65536 + $q[1] * 256 + $q[2] }
    $r = [Math]::Max(1, [int][Math]::Floor(($H - 22) / 2)); $r += 1 + (Show-LookName $g $d $r $x $in (& $n $script:T.title[0]) (& $n $script:T.title[1])); $g.Text($r, $x, (Get-Short $script:T.tagline $in), $c.warn); $g.Text($r + 1, $x, $HLine * $in, $c.soft); $r += 2
    for ($i = 0; $i -lt $Menu.Count; $i++) { $m = $Menu[$i]; if (-not $i) { $g.Fill($r, $x, 1, $in, $c.bar); $g.Text($r, $x, $Arrow, $c.warn) }; $g.Text($r, $x + 2, $m.key, $c.main); $g.Text($r, $x + 5, $m.name, $(if ($i) { $c.mid } else { $c.ink })); $g.Text($r, $x + 19, (Get-Short $m.info ($in - 20)), $c.soft); $r++ }
    $g.Text($r, $x, $HLine * $in, $c.soft); $r++; $g.Text($r, $x, (Get-Short (Get-Plain $script:T.status) $in), $c.good)
}
function Get-ThemeViewFrame($s) {
    # One step of the box.
    $v = $s.pv; if (-not $v) { return '' }
    if ($v.art) {
        $out = ''; if ($v.fresh) { Show-FolderView $s $v; $out = $v.g.Frame($true); if ($v.art.grid) { $v.art.grid.fresh = $true } }
        if ($v.fresh -or $Set.animations) { $out += Get-CoreFrame $v.art $v.tick; $v.tick++ }
        $v.fresh = $false; return $out
    }
    $page = $v.fresh -or (Update-LayoutData $v.d); if (-not $page -and -not ($v.look.art -and $Set.animations)) { return '' }
    Show-LookStep $v.look $v.g $v.d $page; $v.d.t += 0.08; $out = $v.g.Frame($v.fresh); $v.fresh = $false; $out
}
function Show-ThemeRows($s, $row, $col, $wide, $end) {
    # The choices of this theme. Two lines each: what it is, and what it is set to.
    $g = $s.g; $c = $s.c; $on = $s.part -eq 'rows'; $g.Text($row, $col, "$($script:T.name)", $c.main); $step = if (3 * $s.rows.Count -le $end - $row - 2) { 3 } else { 2 }; $r = $row + 2
    for ($i = 0; $i -lt $s.rows.Count; $i++) {
        $x = $s.rows[$i]; $here = $on -and $i -eq $s.row; if ($r + 1 -ge $end) { break }
        if ($here) { $g.Fill($r, $col - 1, 2, $wide + 1, $c.bar) }
        $g.Text($r, $col, $x.name, $(if ($here) { $c.main } else { $c.soft })); $v = Get-Short $x.value ($wide - 8)
        if ($x.step -and $here) { $g.Text($r + 1, $col, $BackArrow, $c.main); $g.Text($r + 1, $col + 2, $v, $c.ink); $g.Text($r + 1, $col + 3 + $v.Length, $Arrow, $c.main) } else { $g.Text($r + 1, $col + 2, $v, $c.ink) }
        if ($x.swatch) { $k = Get-Swatch (Get-Colour $script:T.id) $script:T; $g.Text($r, $col + 8, $Block * 4, ($k[0] * 65536 + $k[1] * 256 + $k[2])) }
        $r += $step
    }
}
function Show-ThemeList($s, $row, $col, $wide, $room) {
    $g = $s.g; $c = $s.c; $n = $s.ids.Count; $first = [Math]::Max(0, [Math]::Min($s.at - [int][Math]::Floor($room / 2), $n - $room))
    for ($i = $first; $i -lt [Math]::Min($n, $first + $room); $i++) {
        $k = Get-PageInk $s.list[$i]; $r = $row + $i - $first; if ($i -eq $s.at) { $g.Fill($r, $col - 1, 1, $wide + 1, $c.bar) }
        $back = if ($k.back -lt 0) { 0 } else { $k.back }; $g.Text($r, $col, " $Block ", $k.main, $back)
        $g.Text($r, $col + 4, (Get-Short $s.list[$i].name ($wide - 6)), $(if ($i -eq $s.at) { $c.main } else { $c.ink })); if ($s.ids[$i] -eq $s.was.theme) { $g.Text($r, $col + $wide - 2, $DotMark, $c.main) }
    }
    if ($first -gt 0) { $g.Text($row - 1, $col, '...', $c.soft) }; if ($first + $room -lt $n) { $g.Text($row + $room, $col, '...', $c.soft) }
}
function Show-ThemeChrome($s) {
    # Everything but the box with the theme in it.
    $g = $s.g; $c = $s.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = $s.part -eq 'rows'; $about = if ($s.problem) { "This theme needs fixing: $($s.problem)" } else { "$($script:T.about)" }; $paint = if ($s.problem) { $c.bad } else { $c.mid }
    $g.Text(1, 3, 'Themes', $c.main); $g.End(1, $W - 3, 'Enter keep   Esc back', $c.soft)
    $foot = if ($rows) { "Up/Down = which one   Left/Right = change it   $(if ($s.rows[$s.row].open -in 'colour', 'back') { 'Space = see them all' } elseif ($s.rows[$s.row].open) { 'Space = play it' })" } elseif ($s.mode -eq 'cards') { 'Arrows = look at another one   Tab = its options   C = colour   P = play the opening' } else { 'Up/Down = look   Tab = its options   Left/Right or C = colour   P = opening' }
    $light = if ($script:T.whole) { Get-Light $script:T.ground } else { 0 }
    switch ($s.mode) {
        'cards' {
            $g.Text(1, 13, (Get-Short $about ($W - 50)), $paint); $line = [int][Math]::Floor($s.at / $s.across); $all = [int][Math]::Ceiling($s.ids.Count / $s.across); $first = [Math]::Max(0, [Math]::Min($line - $s.lines + 1, $all - $s.lines))
            for ($i = $first * $s.across; $i -lt [Math]::Min($s.ids.Count, ($first + $s.lines) * $s.across); $i++) {
                $k = Get-PageInk $s.list[$i]; $back = if ($k.back -lt 0) { 0 } else { $k.back }; $r = 4 + ([int][Math]::Floor($i / $s.across) - $first) * ($s.card + 2); $x = 4 + ($i % $s.across) * 23
                $g.Fill($r, $x, $s.card, 21, $back); $g.Text($r + [int]($s.card -gt 3), $x + 9, $Arrow, $k.main); $g.Text($r + [int]($s.card -gt 3), $x + 11, $Block, $k.ink); $g.Mid($r + $s.card - 2 + [int]($s.card -eq 3), $x, 21, (Get-Short $s.list[$i].name 19), $k.ink)
                if ($s.ids[$i] -eq $s.was.theme) { $g.Text($r, $x + 1, $DotMark, $k.main) }
                if ($i -eq $s.at) { $g.Box($r - 1, $x - 1, $s.card + 2, 23, $(if ($rows) { $c.soft } else { $c.main }), $BoxTwo) } elseif ([Math]::Abs((Get-Light @(($back -shr 16), ($back -shr 8 -band 255), ($back -band 255))) - $light) -lt 0.02) { $g.Box($r - 1, $x - 1, $s.card + 2, 23, $c.line, $BoxRound) }
            }
            if ($all -gt $s.lines) { $g.End(2, $W - 3, "$($s.at + 1) of $($s.ids.Count)", $c.soft) }
            $top, $left, $high, $wide = $s.view; $g.Box($top - 1, $left - 1, $high + 2, $wide + 2, $c.line, $BoxRound); $x = $left + $wide + 2; $g.Box($top - 1, $x, $high + 2, $W - 3 - $x, $(if ($rows) { $c.main } else { $c.line }), $BoxRound)
            Show-ThemeRows $s ($top + 1) ($x + 4) ($W - $x - 11) ($top + $high)
        }
        'side' {
            $g.Text(1, 32, (Get-Short $about ($W - 60)), $paint); $top, $left, $high, $wide = $s.view; $g.Box($top - 1, $left - 1, $high + 2, $wide + 2, $c.line, $BoxRound)
            if ($rows) { Show-ThemeRows $s 3 3 26 ($H - 2) } else { Show-ThemeList $s 3 3 26 ($H - 6) }
        }
        default { $g.Text(2, 3, (Get-Short $about ($W - 6)), $paint); Show-ThemeList $s 4 3 26 ($H - 7); Show-ThemeRows $s 4 34 ([Math]::Min(46, $W - 38)) ($H - 2) }
    }
    $g.Text($H - 1, 3, (Get-Short $foot ($W - 6)), $c.soft)
}
function Get-ThemePageFrame($s) { Show-ThemeChrome $s; $out = $s.g.Frame($s.whole); if ($s.whole -and $s.pv) { $s.pv.fresh = $true }; $s.whole = $false; "$out$(Get-ThemeViewFrame $s)" }

function Open-ThemeRow($s, $what) {
    switch ($what) {
        'colour' {
            $id = $script:T.id; $at = if ($s.mode -eq 'cards') { @($s.view[0], ($s.view[1] + 4)) } elseif ($s.mode -eq 'side') { @(6, 34) } else { @(5, 34) }
            # The colour list paints the page behind it again for every colour you look at.
            $kept = Read-ColourPick $at[0] $at[1] { $s.list[$s.at] = $script:T; Set-ThemeNow $s; Get-ThemePageFrame $s } { param($n) if ($n % 40 -eq 0) { '' } }
            if ($kept) { $s.wrote = $true }
        }
        'back' { Show-Backgrounds; $s.wrote = $true; if ($script:Leave) { return } }
        'opening' { Start-Opening -Now }
    }
    Set-ThemeNow $s
}
function Read-ThemePage($s, $options) {
    $s.ids = @(Get-ThemeIds); if (-not $s.ids) { throw "No themes were found in $Themes" }
    $s.list = @(foreach ($id in $s.ids) { try { Read-Theme $id } catch { $t = Read-Theme ''; $t.id = $id; $t.name = $id; $t.about = $_.Exception.Message; $t } }); $s.at = [Math]::Max(0, [array]::IndexOf($s.ids, $Set.theme))
    $s.part = if ($options) { 'rows' } else { 'cards' }; $s.row = 0; $s.size = ''; if (-not $script:Watch) { Update-Watch }
    try { Start-Grid; $plain = $false } catch { $plain = $true }
    $room = { -not $plain -and [Console]::WindowWidth -ge 74 -and [Console]::WindowHeight -ge 18 }; $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0; Clear-Keys
    while ($true) {
        if (-not (& $room)) {
            $short = @(for ($i = 0; $i -lt $s.ids.Count; $i++) { @{ key = "$($i + 1)"; name = $s.list[$i].name; info = $s.list[$i].about } })
            $pick = Read-Short 'THEMES' $short $s.at 'Up/Down, then Enter to use it. Esc = back' $room
            if ($pick -eq -2) { return }; if ($pick -eq -1) { $s.at = $script:ShortAt; $s.size = ''; continue }
            if (Use-Theme $s.ids[$pick]) { $s.at = $pick; continue }; $Set.theme = $s.ids[$pick]; $script:LayoutBroken = $null; Save-Settings; $s.kept = $true; return
        }
        $draw = $false; if ($s.size -ne (Get-Size)) { [void](Test-Window); New-ThemePage $s; Set-ThemeNow $s; Out-Raw "$E[?25l$E[3J"; $draw = $true }
        while ([Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true); $draw = $true; $k = "$($key.Key)"; $was = $s.at; if (Test-PaletteKey $key -Slash) { Open-Palette; $s.size = ''; break }
            $rows = $s.part -eq 'rows'; $x = $s.rows[$s.row]; $side = if ($k -eq 'LeftArrow') { -1 } elseif ($k -eq 'RightArrow') { 1 } else { 0 }; $down = if ($k -eq 'UpArrow') { -1 } elseif ($k -eq 'DownArrow') { 1 } else { 0 }; $char = "$($key.KeyChar)".ToUpperInvariant()
            if ($k -eq 'Escape' -or $char -eq '0') { if ($rows -and -not $options) { $s.part = 'cards'; continue }; return }
            if ($k -eq 'Enter') { if ($s.problem) { continue }; $script:LayoutBroken = $null; Save-Settings; $s.kept = $true; return }
            if ($k -eq 'Tab' -or $char -eq 'O') { $s.part = if ($rows) { 'cards' } else { 'rows' }; $options = $false; continue }
            if ($char -eq 'P') { Open-ThemeRow $s 'opening'; continue }
            if ($s.problem -and -not $down -and $s.mode -ne 'cards') { continue }
            if ($char -eq 'C') { Open-ThemeRow $s 'colour'; continue }
            if ($rows) {
                if ($down) { $s.row = ($s.row + $down + $s.rows.Count) % $s.rows.Count; Play 'move' }
                elseif ($side -and $x.step) { & $x.step $side $x; Set-ThemeNow $s; Play 'change' }
                elseif ($k -eq 'Spacebar' -and $x.open) { Open-ThemeRow $s $x.open; if ($script:Leave) { return } }
                continue
            }
            $n = $s.ids.Count
            if ($s.mode -eq 'cards') { $s.at = if ($side) { ($s.at + $side + $n) % $n } elseif ($down) { $to = $s.at + $down * $s.across; if ($to -ge 0 -and $to -lt $n) { $to } elseif ($down -gt 0 -and [Math]::Floor($s.at / $s.across) -lt [Math]::Floor(($n - 1) / $s.across)) { $n - 1 } else { $s.at } } else { $s.at } }
            elseif ($down) { $s.at = ($s.at + $down + $n) % $n }
            elseif ($side) { & @($s.rows | Where-Object { $_.swatch })[0].step $side; Set-ThemeNow $s; Play 'change' }
            if ($s.at -ne $was) { $s.row = 0; Play 'change'; if (-not [Console]::KeyAvailable) { Set-ThemeNow $s } else { $s.stale = $true } }
        }
        if ($s.stale) { $s.stale = $false; Set-ThemeNow $s; $draw = $true }
        if (-not $s.size) { continue }
        $out = if ($draw) { Get-ThemePageFrame $s } elseif ($clock.ElapsedMilliseconds -ge $next) { $next = $clock.ElapsedMilliseconds + 80; Get-ThemeViewFrame $s } else { '' }
        if ($out) { Out-Raw "$E[?2026h$out$E[?2026l" }
        Start-Sleep -Milliseconds 25
    }
}
