# Whole themes: one row in $Layouts holds the colours, the main menu and the page style. menu.ps1 loads this file.
# Reactor is the menu that menu.ps1 draws itself, in the colours of the folders in KIT\themes. If a whole theme cannot draw, a plain list takes its place.
# To add a whole theme, add a row to $Layouts and a file with the function that draws it (see layout-ink.ps1).
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

. (Join-Path $PSScriptRoot 'rain.ps1')
. (Join-Path $PSScriptRoot 'layout-grid.ps1')
. (Join-Path $PSScriptRoot 'layout-ink.ps1')

# These settings live here, so menu.ps1 does not have to know them.
foreach ($p in @{ layout = 'reactor'; layoutPicture = 'koi'; opening = 'auto'; themeBefore = 'reactor'; inkBoxes = 'tasks,did'; inkWords = '' }.GetEnumerator()) {
    if (-not $Set.ContainsKey($p.Key)) { $Set[$p.Key] = if ($saved.($p.Key) -is [string]) { $saved.($p.Key) } else { $p.Value } }
}

# One row is one whole theme. It shows up on the Themes page by itself.
#   colours  the names are yours, but these are always needed: back (the ground), ink, mid, soft, line, bar (behind a chosen row), main one, warn, bad, good
#   main     the colour that follows the colour you choose for the theme. It is made readable on the ground by itself.
#   page     which colour every other page uses for what. Leave it out for the usual ones, see $PageStyle.
#   draw     draws the whole main menu in $g for a window of $g.W by $g.H. Called when something changed.
#   art      paints the moving picture in a box. Called for every step, so keep it quick. pictures = a list of what it can paint.
#   load     reads what is slow, after the first drawing. key = its own keys. least = the smallest window it can draw in.
$PageStyle = @{ white = 'ink'; accent = 'ink'; text = 'mid'; dim = 'soft'; highlight = 'main'; selected = 'bar'; red = 'bad'; green = 'good' }
$Layouts = [ordered]@{
    reactor = @{ name = 'Reactor'; about = 'The moving core and the list' }
    ink     = @{ name = 'Ink'; about = 'White paper, black ink, one red accent'; whole = $true
        words   = @{ header = 'INK'; tagline = 'PAPER, INK AND ONE RED'; status = 'This PC is fine. Nothing needs you.' }
        colours = @{ back = '#faf8f3'; ink = '#16130f'; mid = '#3f382f'; soft = '#756c60'; line = '#d8d0c3'; bar = '#efe8db'; main = '#c1121f'; warn = '#a34700'; bad = '#b00020'; good = '#1f7a3d' }
        draw = { param($g, $d) Show-InkLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-InkArt $g $row $col $rows $cols $t $p }
        load = { param($d) Read-InkData $d }; key = { param($d, $key) Read-InkKey $d $key }; intro = 700; least = 60, 18
        pictures = { $InkPictures.Keys }; pictureName = { $InkPictures[(Get-InkPicture)] } }
}
$Openings = [ordered]@{ auto = 'Rain, or the theme''s own with Reactor'; rain = 'Purple rain'; theme = 'The theme''s own' }

function Get-LayoutId { if ($script:T.whole) { $script:T.id } else { 'reactor' } }
function Get-LayoutName { $look = $Layouts[(Get-LayoutId)]; "$($look.name)$(if ($look.pictureName) { ", $("$(& $look.pictureName)".ToLower())" })" }
function Test-Layout { (Get-LayoutId) -ne 'reactor' -and $script:LayoutBroken -ne (Get-LayoutId) }
function Test-LayoutRoom { $n = $Layouts[(Get-LayoutId)].least; -not $n -or ([Console]::WindowWidth -ge $n[0] -and [Console]::WindowHeight -ge $n[1]) }

function Join-Look([switch]$Start) {
    # Theme and look are one choice: a whole theme brings its own menu, all others have Reactor's. Called before every save, so whichever of the two was changed counts.
    $of = { param($id) if ($Layouts["$id"].whole) { "$id" } else { 'reactor' } }
    if ($Start -and (& $of $Set.theme) -eq 'reactor' -and (& $of $Set.layout) -ne 'reactor') { $Set.themeBefore = $Set.theme; $Set.theme = $Set.layout }      # settings from before whole themes
    if ($Start -or $Set.theme -ne $script:Joined.theme) { $Set.layout = & $of $Set.theme }
    elseif ($Set.layout -ne $script:Joined.layout) { $Set.theme = if ($Layouts["$($Set.layout)"].whole) { "$($Set.layout)" } else { $Set.themeBefore }; [void](Use-Theme $Set.theme) }
    if (-not $Layouts["$($Set.theme)"].whole) { $Set.themeBefore = $Set.theme }
    $script:Joined = @{ theme = $Set.theme; layout = $Set.layout }
}
function Read-WholeTheme($id) {
    # A row of $Layouts as a theme: the same shape Read-Theme gives, and .ink with every colour as a number for the drawing engine.
    $look = $Layouts[$id]; $t = Read-Theme ''
    $t.id = $id; $t.name = $look.name; $t.about = $look.about; $t.whole = $true; $t.dir = Join-Path $Themes 'reactor'      # it borrows the sounds
    foreach ($k in $look.words.Keys) { $t[$k] = $look.words[$k] }
    $own = @{}; foreach ($k in $look.colours.Keys) { $own[$k] = Get-Rgb $look.colours[$k] }
    $t.ownAccent = $look.colours.main; $t.ground = $own.back; $t.hue = $null
    $name = Get-Colour $id
    if ($name -ne 'theme') {
        Start-Tint; $m = $own.main
        $own.main = Get-Readable $(if ($name -like '#*') { Get-Rgb $name } else { [KitTint]::Paint($m[0], $m[1], $m[2], $Tints[$name], (Get-Hue $m)) }) $own.back
    }
    $t.ink = @{}; foreach ($k in $own.Keys) { $t.ink[$k] = $own[$k][0] * 65536 + $own[$k][1] * 256 + $own[$k][2] }
    foreach ($k in $PageStyle.Keys) { $t.rgb[$k] = $own[$(if ($look.page.$k) { $look.page.$k } else { $PageStyle[$k] })] }
    $t.title = @($own.ink, $own.soft); $t.art = $t.title
    $t
}
function New-WholeArt($row, $col, $wide, $high) {
    # The picture of a whole theme in a box on another page, such as Themes. $null when the theme has none.
    if (-not $Layouts[$script:T.id].art) { return }
    Start-Grid; $g = New-Object KitGrid $wide, $high, 0, 0
    $g.OutTop = $script:Row0 + $row - 1; $g.OutLeft = $script:Col0 + $col - 1; $g.Part = $true
    @{ g = $g; back = $script:T.ink.back; draw = $Layouts[$script:T.id].art }
}
function Get-WholeArt($a, $tick) { $a.g.Clear($a.back); & $a.draw $a.g 0 0 $a.g.H $a.g.W ($tick * 0.05) 1.0; $a.g.Frame($tick -eq 0) }

function Get-OpeningId {
    if ($Set.opening -in 'rain', 'theme') { return $Set.opening }
    if (Test-Layout) { 'rain' } else { 'theme' }
}

# ---------------------------------------------------------------- colours and words
function Get-LookHue {
    # Each look has its own colours. A colour you chose, or a theme that is not blue like Reactor, repaints them.
    $name = Get-Colour $script:T.id
    if ($name -ne 'theme') { return $Tints[$name] }
    if ($script:T.whole) { return $null }
    if ($T.ownAccent -eq $Defaults.accent) { return $null }
    $a = $T.rgb.accent
    if (($a | Measure-Object -Maximum).Maximum - ($a | Measure-Object -Minimum).Minimum -lt 24) { return $null }
    Get-Hue $a
}
function Get-LookColours($colours, $tint, $main) {
    $hue = Get-LookHue; $out = @{}
    if ($null -ne $hue) { Start-Tint; $from = Get-Hue (Get-Rgb $colours[$main]) }
    foreach ($k in $colours.Keys) {
        if ($null -ne $hue -and $k -in $tint) { $c = Get-Rgb $colours[$k]; $p = [KitTint]::Paint($c[0], $c[1], $c[2], $hue, $from); $out[$k] = $p[0] * 65536 + $p[1] * 256 + $p[2] }
        else { $out[$k] = Get-Ink $colours[$k] }
    }
    $out
}
function Get-FrontWord($max) {
    # The big name, as rows of equal length. The theme's own title is used if it has one.
    $rows = @(Get-TitleLines | ForEach-Object { $_ } | Select-Object -First 6 | ForEach-Object { $BadCodes.Replace($_, '').Replace($E, '') })
    $w = [Math]::Max(1, [Math]::Min($max, [int]($rows | Measure-Object Length -Maximum).Maximum))
    , [string[]]@($rows | ForEach-Object { $_.PadRight($w).Substring(0, $w) })
}
function Get-Short($text, $n) { $text = "$text"; if ($text.Length -gt $n) { $text.Substring(0, [Math]::Max(0, $n - 3)).TrimEnd() + '...' } else { $text } }
function Get-Plain($text) {
    # 'BATTERY IS AT 9%. PLUG IT IN' reads better in small letters on a quiet page.
    if ("$text" -cne "$text".ToUpperInvariant()) { return "$text" }
    $s = [regex]::Replace("$text".ToLowerInvariant(), '(^|[.!?] )([a-z])', { param($m) $m.Value.ToUpperInvariant() })
    $s = [regex]::Replace($s, '(?i)\b(pc|usb|ai|esc)\b', { param($m) if ($m.Value -eq 'esc') { 'Esc' } else { $m.Value.ToUpperInvariant() } })
    [regex]::Replace($s, '(?i)(?<=(press|then) )[a-z]\b', { param($m) $m.Value.ToUpperInvariant() })
}

# ---------------------------------------------------------------- what every look draws from
$LookInfo = @{ '1' = 'Ask, find, explain'; '2' = 'Passwords and keys'
    '3' = 'What works here'; '4' = 'Agent, look, sound'; '5' = 'Colours and art'; '6' = 'Save this PC'; '0' = 'Close the menu'; 'T' = 'All the other tools' }
function New-LayoutData($id) {
    # pick = what Read-Menu returns for an item: 0 and up for the menu, 100 and up for a letter, 300 and up for a Toolbox tool,
    # 399 for something the look made itself, in $d.item.
    $look = $Layouts[$id]
    $d = @{ id = $id; look = $look; c = $script:T.ink; name = (Get-FrontName).ToUpper(); p = 1.0; t = 0.0; flash = $false
        list = @(); by = @{}; nav = (New-Object Collections.Generic.List[int[]]); agent = 'AI agent'; text = ''; open = $false; hold = $null }
    try { $d.agent = (Get-Agent).name } catch { }
    $add = { param($pick, $key, $name, $info, $long) $d.by[$pick] = @{ pick = $pick; key = $key; name = $name; info = $info; long = $long } }
    for ($i = 0; $i -lt $Menu.Count; $i++) {
        $m = $Menu[$i]; $name = if ($i) { $m.name.Substring(0, 1) + $m.name.Substring(1).ToLower() } else { $d.agent }
        & $add $i $m.key $name $(if ($LookInfo[$m.key]) { $LookInfo[$m.key] } else { $m.info }) $m.info
    }
    for ($i = 0; $i -lt $Extras.Count; $i++) {
        $m = $Extras[$i]; $name = if ($m.name -eq 'ASCII ART') { 'ASCII art' } else { $m.name.Substring(0, 1) + $m.name.Substring(1).ToLower() }
        & $add (100 + $i) $m.key $name $(if ($LookInfo[$m.key]) { $LookInfo[$m.key] } else { $m.info }) $m.info
    }
    for ($i = 0; $i -lt $Tools.Count; $i++) { & $add (300 + $i) $Tools[$i].key $Tools[$i].name $Tools[$i].info $Tools[$i].info }
    # The list most looks show: the numbered items, the Toolbox, then Shut down. The other letters go in one line.
    $toolbox = @($d.by.Values | Where-Object { $_.key -eq 'T' -and $_.pick -lt 300 })[0]
    $d.list = @(0..($Menu.Count - 2) | ForEach-Object { $d.by[$_] }) + $toolbox + $d.by[$Menu.Count - 1]
    $d.letters = @(for ($i = 0; $i -lt $Extras.Count; $i++) { if ($Extras[$i].key -ne 'T') { $d.by[100 + $i] } })
    $d.hint = ($d.letters | ForEach-Object { "$($_.key) $($_.name)" }) -join '   '
    $d.nav.Clear(); foreach ($i in $d.list) { $d.nav.Add([int[]]@($i.pick)) }
    $w = $script:Watch
    $d.missions = @($w.lines | Where-Object { $_ } | ForEach-Object { @{ text = $_.text; due = $_.due; days = $_.days; level = $(if ($null -ne $_.days -and $_.days -lt 0) { 'bad' } elseif ($null -ne $_.days -and $_.days -le 1) { 'warn' } else { 'soft' }) } })
    $d.count = [int]$w.count; $d.late = [int]$w.late; $d.backup = $w.backup
    $d
}
function Update-LayoutData($d) {
    # Once a second: the clock, this PC, and whatever needs you.
    $en = [Globalization.CultureInfo]::InvariantCulture; $now = [DateTime]::Now
    $d.now = $now; $d.clock = $now.ToString('HH:mm'); $d.date = $now.ToString('ddd d MMM', $en); $d.day = $now.ToString('dddd d MMMM', $en)
    $d.cpu = $Stats.cpu; $d.mem = $Stats.mem; $d.usb = $Stats.usb; $d.power = $Stats.power
    $d.timer = Get-TimerText
    if ($script:Note -and $now -lt $script:Note.until) { $d.status = "$(Get-Plain $script:Note.title). $($script:Note.text)"; $d.level = 'warn' }
    else {
        $script:Note = $null; $a = Get-Alert
        $d.status = Get-Plain $a.text; $d.level = switch ($a.level) { 'red' { 'bad' } 'amber' { 'warn' } default { 'calm' } }
    }
    # Returns $true when something you can see is different, so an idle menu does almost nothing.
    $sign = "$($d.clock)|$($d.timer)|$($d.status)|$($d.power)|$($d.cpu)|$($d.mem)|$($d.usb)"
    $new = $sign -ne $d.sign; $d.sign = $sign
    $new
}
function Get-LevelInk($d, $calm) { switch ($d.level) { 'bad' { $d.c.bad } 'warn' { $d.c.warn } default { $calm } } }
function Get-Percent($n) { if ($null -eq $n) { '--' } else { "$n%" } }

# ---------------------------------------------------------------- the keys
function New-LayoutGrid { Start-Grid; New-Object KitGrid ([Console]::WindowWidth), ([Console]::WindowHeight), 0, 0 }
function Move-Pick($d, $key) {
    # The arrows walk over the rows in $d.nav, whatever shape the look has.
    $row = 0; $at = 0
    for ($r = 0; $r -lt $d.nav.Count; $r++) { $i = [array]::IndexOf($d.nav[$r], [int]$d.sel); if ($i -ge 0) { $row = $r; $at = $i } }
    $n = $d.nav.Count
    switch ($key) {
        'UpArrow'    { $row = ($row + $n - 1) % $n }
        'DownArrow'  { $row = ($row + 1) % $n }
        'LeftArrow'  { $at = ($at + $d.nav[$row].Count - 1) % $d.nav[$row].Count }
        'RightArrow' { $at = ($at + 1) % $d.nav[$row].Count }
    }
    $d.sel = $d.nav[$row][[Math]::Min($at, $d.nav[$row].Count - 1)]
}
function Find-Pick($d, $char) {
    # The number keys and letters of the menu. Tools that a look shows itself work with their letter too.
    for ($i = 0; $i -lt $Menu.Count; $i++) { if ($Menu[$i].key -eq "$char") { return $i } }
    for ($i = 0; $i -lt $Extras.Count; $i++) { if ($Extras[$i].key -eq "$char") { return 100 + $i } }
    foreach ($row in $d.nav) { foreach ($p in $row) { if ($p -ge 300 -and $d.by[$p].key -eq "$char") { return $p } } }
    -1
}

function Read-Layout($selected) {
    # Shows the chosen look and waits. Returns what Read-Menu returns, or -3 when the menu should draw its usual look.
    if (-not (Test-Layout)) { return -3 }
    $id = Get-LayoutId
    try { return (Read-LayoutKeys $id $selected) }
    catch [KitJump] { throw }
    catch {
        $script:LayoutBroken = $id
        Out-Raw "$E[?7h$E[0m"; Clear-All
        Show-Note 'THAT LOOK DOES NOT WORK HERE' "$($_.Exception.Message)"
        return -3
    }
}
function Read-LayoutKeys($id, $selected) {
    $size = Get-Size
    $g = New-LayoutGrid
    $d = New-LayoutData $id; $look = $d.look
    # Coming back from a letter tool, that tool is still the chosen one.
    $d.sel = if ($script:LayoutLast -and $script:LayoutLast.id -eq $id -and $script:LayoutLast.selected -eq $selected) { $script:LayoutLast.sel } else { $selected }
    $intro = if ($Set.animations -and $look.intro -and $script:LayoutSeen -ne $id) { $look.intro } else { 0 }
    $script:LayoutSeen = $id
    if ($intro) { $d.p = 0.0 }
    [void](Update-LayoutData $d); & $look.draw $g $d      # fills $d.nav
    if (-not @($d.nav | Where-Object { $_ -contains $d.sel })) { $d.sel = $d.nav[0][0] }
    Clear-Keys
    Out-Raw (Get-GroundCode)
    $clock = [Diagnostics.Stopwatch]::StartNew(); $second = 1000; $step = 0; $last = 0; $touch = 0; $again = 0; $fresh = $true; $whole = $true; $draw = $true; $trail = ''
    while ($true) {
        $now = $clock.ElapsedMilliseconds
        if ($intro -and $d.p -lt 1) { $d.p = [Math]::Min(1.0, $now / $intro); $draw = $true }
        if ($now -ge $second) { $second = $now + 1000; if (Update-LayoutData $d) { $draw = $true } }
        if ($again -and $now -ge $again) { $again = 0; $whole = $true; $draw = $true }
        $move = $look.art -and $Set.animations -and $now -ge $step
        if ($move) {
            # Nobody at the keys: after a minute the picture moves slower and in fewer steps, after ten minutes hardly at all.
            $idle = $now - $touch; $pace, $speed = if ($idle -lt 60000) { 80, 1.0 } elseif ($idle -lt 600000) { 200, 0.45 } else { 1000, 0.2 }
            $d.t += [Math]::Min(0.3, ($now - $last) / 1000) * $speed; $last = $now; $step = $now + $pace
        }
        if ($draw) { & $look.draw $g $d }
        if (($draw -or $move) -and $look.art -and $d.box) { & $look.art $g $d.box[0] $d.box[1] $d.box[2] $d.box[3] $d.t $d.p }
        if ($draw -or $move) { Out-Raw $g.Frame($whole); $whole = $false; $draw = $false }
        if ($fresh) { $fresh = $false; if ($look.load) { & $look.load $d; $draw = $true; continue } }
        $pick = -9
        if ($d.hold -and $now -ge $d.hold.until) { $pick = $d.hold.pick }
        while ($pick -eq -9 -and [Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true); $was = $d.sel; $draw = $true; $touch = $now
            if (Test-PaletteKey $key -Slash:(-not $d.edit)) { Open-Palette; continue }      # in a text box a slash is just a slash
            if ($d.p -lt 1) { $d.p = 1.0; $intro = 0 }
            $trail = ("$trail $($key.Key)" -split ' ' | Select-Object -Last 8) -join ' '
            if ($trail -eq $SecretKeys) { return 200 }
            if ($look.key) {
                $did = & $look.key $d $key
                if ($did -is [int]) { $pick = $did; break }
                if ($did) { continue }
            }
            if ($key.Key -in 'UpArrow', 'DownArrow', 'LeftArrow', 'RightArrow') { Move-Pick $d "$($key.Key)"; if ($was -ne $d.sel) { Play 'move' } }
            elseif ($key.Key -eq 'Enter') { $pick = $d.sel }
            elseif ($key.Key -eq 'Escape') {
                if ($script:EscAt -and ([DateTime]::Now - $script:EscAt).TotalSeconds -lt 3) { return $Menu.Count - 1 }
                $script:EscAt = [DateTime]::Now; Show-Note 'PRESS ESC AGAIN TO SHUT DOWN' 'Or carry on with any other key.'; [void](Update-LayoutData $d)
            }
            else { $hit = Find-Pick $d $key.KeyChar; if ($hit -ge 0) { $pick = $hit } }
        }
        if ($pick -ne -9) {
            if ($pick -lt 399) { $d.sel = $pick }
            if ($Set.animations) { $d.p = 1.0; $d.flash = $true; & $look.draw $g $d; if ($look.art -and $d.box) { & $look.art $g $d.box[0] $d.box[1] $d.box[2] $d.box[3] $d.t 1.0 }; Out-Raw $g.Frame($false); Start-Sleep -Milliseconds 140 }
            $script:LayoutLast = if ($pick -ge 100 -and $pick -lt 399) { @{ id = $id; selected = $selected; sel = $pick } } else { $null }
            if ($pick -ge 300) { $script:LayoutItem = if ($pick -eq 399) { $d.item } else { $Tools[$pick - 300] } }
            return [int]$pick
        }
        if ($size -ne (Get-Size) -and (Test-LayoutRoom)) {
            # Another window size: the same page, drawn again for it. Once more a moment later, because the window may still be moving its own lines.
            $size = Get-Size; $g = New-LayoutGrid; $whole = $true; $draw = $true; $again = $now + 300; Out-Raw "$E[3J"; continue
        }
        if ($size -ne (Get-Size)) { $script:Resized = $true; $script:Chosen = if ($d.sel -lt $Menu.Count) { $d.sel } elseif ($d.sel -lt 200) { $Menu.Count + $d.sel - 100 } else { 0 }; return -1 }
        Start-Sleep -Milliseconds $(if ($d.p -lt 1) { 12 } else { 30 })
    }
}

# ---------------------------------------------------------------- the page where you choose a look
function Out-Strip($g, $lines) {
    # Three rows at the bottom of the window, over the preview. Each line is a list of colour, text, colour, text...
    $out = ''; $top = [Console]::WindowHeight - 2; $w = [Console]::WindowWidth
    for ($i = 0; $i -lt 3; $i++) {
        $used = 2; $out += "$E[$($top + $i);1H$(if ($script:T.whole) { $C.bar } else { "$E[48;2;20;20;28m" })$E[K  "
        for ($j = 0; $j -lt $lines[$i].Count; $j += 2) { $s = "$($lines[$i][$j + 1])"; $s = $s.Substring(0, [Math]::Min($s.Length, [Math]::Max(0, $w - 3 - $used))); $used += $s.Length; $out += "$($lines[$i][$j])$s" }
    }
    "$out$E[0m"
}
function Show-Looks {
    $was = @{ layout = $Set.layout; layoutPicture = $Set.layoutPicture; opening = $Set.opening; theme = $Set.theme; themeBefore = $Set.themeBefore }; $kept = $false
    try { $kept = Read-LookPick }
    finally { if (-not $kept) { foreach ($k in $was.Keys) { $Set[$k] = $was[$k] }; $script:Joined = @{ theme = $Set.theme; layout = $Set.layout }; [void](Use-Theme $Set.theme) } }
}
function Read-LookPick {
    # $true = keep it. The settings change while you look, and Show-Looks puts them back if you leave with Esc.
    $ids = @($Layouts.Keys); $at = [Math]::Max(0, [array]::IndexOf($ids, (Get-LayoutId)))
    $rows = @(for ($i = 0; $i -lt $ids.Count; $i++) { @{ key = "$($i + 1)"; name = $Layouts[$ids[$i]].name; info = $Layouts[$ids[$i]].about } })
    $new = $true; $g = $null; $resized = $false
    if (-not $script:Watch) { Update-Watch }
    Clear-Keys
    while ($true) {
        if ($resized -or -not (Test-Window)) {
            $pick = Read-Short 'LOOKS' $rows $at 'Up/Down, then Enter to use it. Esc = back. Looks need a window of 120 x 29.'
            $resized = $false; $new = $true
            if ($pick -eq -2) { return $false }
            if ($pick -eq -1) { $at = $script:ShortAt; continue }
            $Set.layout = $ids[$pick]; $script:LayoutBroken = $null; Save-Settings; return $true
        }
        if ($new) {
            $new = $false; $draw = $true; $whole = $true; $size = Get-Size; $id = $ids[$at]; $Set.layout = $id; Join-Look; $look = $Layouts[$id]; $problem = $null
            $white = "$E[38;2;255;255;255m"; $grey = "$E[38;2;150;150;170m"; $gold = "$E[38;2;255;190;90m"
            if ($script:T.whole) { $white = $C.white; $grey = $C.dim; $gold = $C.highlight }
            $clock = [Diagnostics.Stopwatch]::StartNew(); $second = 1000; $step = 0
            try {
                if ($look.draw) { Out-Raw (Get-GroundCode); $g = New-LayoutGrid; $d = New-LayoutData $id; $d.sel = 0; $d.preview = $true; if ($Set.animations -and $look.intro) { $d.p = 0.0 }; [void](Update-LayoutData $d); if ($look.load) { & $look.load $d } }
                else { [void](Test-Window); $art = Get-ThemeArt; $tick = 0 }
            } catch { $problem = $_.Exception.Message }
        }
        $now = $clock.ElapsedMilliseconds
        if (-not $problem -and $look.draw) {
            if ($d.p -lt 1) { $d.p = [Math]::Min(1.0, $now / $look.intro); $draw = $true }
            if ($now -ge $second) { $second = $now + 1000; if (Update-LayoutData $d) { $draw = $true } }
            if ($look.art -and $Set.animations -and $now -ge $step) { $step = $now + 80; $d.t += 0.08; $draw = $true }
        }
        if ($draw -or -not $look.draw) {
            $out = ''
            if ($problem) { if ($draw) { Clear-All; $out = "$E[3;4H$($C.red)$($look.name) does not work here.$E[5;4H$($C.text)$problem" } }
            elseif ($look.draw) {
                try { & $look.draw $g $d; if ($look.art -and $d.box) { & $look.art $g $d.box[0] $d.box[1] $d.box[2] $d.box[3] $d.t $d.p }; $out = $g.Frame($whole) } catch { $problem = $_.Exception.Message; $draw = $true; continue }
                # The strip hides the last rows, so they are painted again only when something under it changed.
            }
            else {
                if ($draw) { Clear-All; Out-Raw "$E[?25l$(Get-CoreFrame $art 0)$($art.title.still)"; Show-Frame 0 $false $true; Out-Raw (Get-Telemetry 0) }
                if ($Set.animations) { $out = "$(Get-CoreFrame $art $tick)$(Get-TitleFrame $art.title $tick)"; $tick++ }
            }
            if ($draw -or $out) {
                $more = if ($look.pictures) { @($grey, '      Picture: ', $white, "< $(& $look.pictureName) >", $grey, '  Left / Right') } else { @() }
                $strip = Out-Strip $g @(
                    (@($gold, "$($look.name)", $grey, "  $($at + 1) of $($ids.Count)   ", $white, $look.about) + $more),
                    @($grey, 'Opening when the kit starts: ', $white, $Openings["$(if ($Openings.Contains($Set.opening)) { $Set.opening } else { 'auto' })"], $grey, '     O = change     P = play the rain'),
                    @($grey, 'Up / Down = look     ', $gold, 'Enter', $grey, ' = keep it     ', $gold, 'Esc', $grey, ' = put the old one back'))
                Out-Raw "$E[?2026h$out$strip$E[?2026l"
            }
            $whole = $false; $draw = $false
        }
        while (-not $new -and [Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            switch ("$($key.Key)") {
                'UpArrow'   { $at = ($at + $ids.Count - 1) % $ids.Count; $new = $true; Play 'move' }
                'DownArrow' { $at = ($at + 1) % $ids.Count; $new = $true; Play 'move' }
                { $_ -in 'LeftArrow', 'RightArrow' } {
                    if (-not $look.pictures) { continue }
                    $Set.layoutPicture = Get-Next @(& $look.pictures) (Get-InkPicture) $(if ($_ -eq 'LeftArrow') { -1 } else { 1 }); $script:InkNow = $null
                    $new = $true; Play 'move'
                }
                'O' { $Set.opening = Get-Next $Openings.Keys $(if ($Openings.Contains($Set.opening)) { $Set.opening } else { 'auto' }) 1; $draw = $true }
                'P' { [void](Show-RainOpening -Now); $new = $true }
                'Escape' { return $false }
                'Enter' { if ($problem) { continue }; $script:LayoutBroken = $null; Save-Settings; return $true }
                default { if ("$($key.KeyChar)" -eq '0') { return $false } }
            }
        }
        if ($size -ne (Get-Size)) { $resized = $true }
        Start-Sleep -Milliseconds $(if ($look.draw -and -not $problem -and $d.p -lt 1) { 12 } elseif (-not $look.draw) { 50 } else { 30 })
    }
}
