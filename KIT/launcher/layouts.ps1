# Whole themes: one row in $Layouts holds the colours, the main menu and the page style. menu.ps1 loads this file.
# Reactor is the menu that menu.ps1 draws itself, in the colours of the folders in KIT\themes. If a whole theme cannot draw, a plain list takes its place.
# To add a whole theme, add a row to $Layouts and a function that draws it (see layout-more.ps1 and layout-print.ps1).
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

. (Join-Path $PSScriptRoot 'rain.ps1')
. (Join-Path $PSScriptRoot 'openings.ps1')
. (Join-Path $PSScriptRoot 'layout-grid.ps1')
. (Join-Path $PSScriptRoot 'layout-scenes.ps1')
. (Join-Path $PSScriptRoot 'layout-ink.ps1')
. (Join-Path $PSScriptRoot 'layout-more.ps1')
. (Join-Path $PSScriptRoot 'layout-print.ps1')
. (Join-Path $PSScriptRoot 'theme-options.ps1')
. (Join-Path $PSScriptRoot 'theme-page.ps1')
. (Join-Path $PSScriptRoot 'art.ps1')

# These settings live here, so menu.ps1 does not have to know them.
foreach ($p in @{ layout = 'reactor'; layoutPicture = 'koi'; opening = 'auto'; themeBefore = 'reactor'; inkBoxes = 'tasks,did'; inkWords = ''; artPicks = ''; themeArt = 'own'; themeOptions = '' }.GetEnumerator()) {
    if (-not $Set.ContainsKey($p.Key)) { $Set[$p.Key] = if ($saved.($p.Key) -is [string]) { $saved.($p.Key) } else { $p.Value } }
}

# One row is one whole theme. It shows up on the Themes page by itself.
#   colours  the names are yours, but these are always needed: back (the ground), ink, mid, soft, line, bar (behind a chosen row), main one, warn, bad, good
#            They may also be a script block that returns them, when they follow a choice.
#   main     the colour that follows the colour you choose for the theme. It is made readable on the ground by itself. tint = others that follow it.
#   page     which colour every other page uses for what. Leave it out for the usual ones, see $PageStyle.
#   draw     draws the whole main menu in $g for a window of $g.W by $g.H. Called when something changed.
#   art      paints the moving picture in a box. Called for every step, so keep it quick. pictures = a list of what it can paint.
#   box      set $d.box to the place of the moving picture. It is painted after the page and may lie behind the words, see layout-scenes.ps1.
#   options  what you can choose inside the theme, see theme-options.ps1. change = the word for the first one, which C changes. typing = you type on its page, so that key is Tab.
#   words    header, tagline and status, and hello: what the opening shows and says. The opening itself is a scene in opening-scenes.ps1, with a row in $Openings.
#   load     reads what is slow, after the first drawing. key = its own keys. least = the smallest window it can draw in.
$PageStyle = @{ white = 'ink'; accent = 'ink'; text = 'mid'; dim = 'soft'; highlight = 'main'; selected = 'bar'; red = 'bad'; green = 'good' }
$LoadLook = { param($d) Read-InkData $d }
$Layouts = [ordered]@{
    reactor = @{ name = 'Reactor'; about = 'The moving core and the list' }
    ink     = @{ name = 'Ink'; about = 'White paper, black ink, one red accent'; whole = $true
        words   = @{ header = 'INK'; tagline = 'PAPER, INK AND ONE RED'; status = 'This PC is fine. Nothing needs you.'; hello = 'The ink is dry.' }
        colours = @{ back = '#faf8f3'; ink = '#16130f'; mid = '#3f382f'; soft = '#756c60'; line = '#d8d0c3'; bar = '#efe8db'; main = '#c1121f'; warn = '#a34700'; bad = '#b00020'; good = '#1f7a3d' }
        draw = { param($g, $d) Show-InkLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-InkArt $g $row $col $rows $cols $t $p }
        load = $LoadLook; key = { param($d, $key) Read-InkKey $d $key }; intro = 700; least = 60, 18; change = 'Picture'
        options = [ordered]@{
            picture = @{ name = 'Picture'; values = { $all = [ordered]@{}; foreach ($id in @(Get-ArtPicks)) { $all[$id] = Get-ArtName $id }; $all }; get = { Get-InkPicture }; set = { param($v) $Set.layoutPicture = $v; $script:InkNow = $null } }
            box1 = @{ name = 'First box'; values = $InkBoxes; get = { @(Get-InkBoxIds)[0] }; set = { param($v) $Set.inkBoxes = "$v,$(@(Get-InkBoxIds)[1])" } }
            box2 = @{ name = 'Second box'; values = $InkBoxes; get = { @(Get-InkBoxIds)[1] }; set = { param($v) $Set.inkBoxes = "$(@(Get-InkBoxIds)[0]),$v" } } } }
    refined = @{ name = 'Reactor refined'; about = 'More air, one accent, and something useful under the core'; whole = $true
        words   = @{ header = 'REACTOR'; tagline = 'WHAT DO YOU NEED?'; status = 'This PC is fine. Nothing needs you.'; hello = 'The core is steady.' }
        colours = @{ back = '#03070f'; ink = '#cfe9f7'; white = '#ffffff'; mid = '#a9c9dc'; soft = '#6d9cb8'; line = '#12324a'; bar = '#0a2b45'; main = '#25c8ff'; warn = '#ffb545'; bad = '#ff6b6b'; good = '#4be3a4'; core = '#063a6b'; hot = '#ffffff'; glow = '#5fe0ff'; deep = '#2f7dff' }
        tint = 'soft', 'line', 'bar', 'core', 'glow', 'deep', 'mid'
        draw = { param($g, $d) Show-RefinedLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-RefinedArt $g $row $col $rows $cols $t $p }; load = $LoadLook; least = 76, 20; change = 'Top'
        options = [ordered]@{
            top = @{ name = 'At the top'; values = [ordered]@{ name = 'Agent name'; logo = 'Picture'; clock = 'Clock'; hello = 'Greeting' } }
            under = @{ name = 'Under the core'; values = $CoreLines } } }
    poster  = @{ name = 'Film poster'; about = 'Sunrise, sunset or a moon, by the clock'; whole = $true
        words   = @{ header = 'FILM POSTER'; tagline = 'ONE HUGE NAME'; status = 'This PC is fine. Nothing needs you.'; hello = 'Now showing: your kit.' }
        colours = { $Skies[(Get-SkyId)] + @{ white = '#ffffff'; warn = '#ffd166'; bad = '#ff8080'; good = '#7fe0a5' } }
        draw = { param($g, $d) Show-PosterLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-PosterArt $g $row $col $rows $cols $t $p }; load = $LoadLook; least = 76, 20; change = 'Sky'
        options = [ordered]@{ sky = @{ name = 'Sky'; values = [ordered]@{ clock = 'Follow the clock'; sunrise = 'Sunrise'; sunset = 'Sunset'; night = 'Night' } } } }
    metro   = @{ name = 'Metro map'; about = 'Follow a line to its stops'; whole = $true
        words   = @{ header = 'METRO MAP'; tagline = 'MIND THE GAP'; status = 'Good service on all lines.'; hello = 'All lines are running.' }
        colours = @{ back = '#ffffff'; ink = '#111111'; mid = '#333333'; soft = '#666666'; line = '#dddddd'; bar = '#e6eefb'; main = '#d7263d'; two = '#1a66d0'; three = '#107a40'; warn = '#a34700'; bad = '#b00020'; good = '#107a40' }
        draw = { param($g, $d) Show-MetroLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-MetroArt $g $row $col $rows $cols $t $p }; load = $LoadLook; intro = 600; least = 76, 20; noBox = $true }
    prompt  = @{ name = 'Prompt first'; about = 'You just type. Purple rain or a gradient behind it'; whole = $true; typing = $true
        words   = @{ header = 'PROMPT FIRST'; tagline = 'WHAT SHOULD I DO?'; status = 'This PC is fine. Nothing needs you.'; hello = 'Just start typing.' }
        colours = @{ back = '#0b0b0f'; ink = '#e9e7f2'; white = '#ffffff'; mid = '#d0cbe2'; soft = '#a09abb'; line = '#2b2740'; bar = '#3a2f66'; panel = '#14121d'; main = '#a78bfa'; fade = '#b9a2ff'; rain = '#7a5cff'; drop = '#efe6ff'; warn = '#ffcf70'; bad = '#ff8080'; good = '#7fe0a5' }
        tint = 'fade', 'rain', 'drop', 'bar', 'line', 'panel', 'soft'
        draw = { param($g, $d) Show-PromptLook $g $d; $d.box = @(0, 0, $g.H, $g.W) }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-PromptArt $g $row $col $rows $cols $t $p }; load = $LoadLook; key = { param($d, $key) Read-TypeKey $d $key }; least = 76, 20; change = 'Behind'
        options = [ordered]@{
            behind = @{ name = 'Behind it'; values = [ordered]@{ rain = 'Purple rain'; flow = 'Gradient'; none = 'Nothing' } }
            flow = @{ name = 'Gradient'; values = [ordered]@{ night = 'Purple night'; sunset = 'Sunset'; ocean = 'Ocean'; aurora = 'Aurora' } } } }
    tiles   = @{ name = 'Tiles'; about = 'Everything one glance and one key away'; whole = $true
        words   = @{ header = 'TILES'; tagline = 'ONE GLANCE, ONE KEY'; status = 'This PC is fine. Nothing needs you.'; hello = 'Everything is in its place.' }
        colours = @{ back = '#101418'; ink = '#eef2f4'; white = '#ffffff'; mid = '#cdd6db'; soft = '#8b98a3'; line = '#2b343c'; bar = '#26313b'; panel = '#1a2026'; main = '#3bb3ff'; warn = '#ffd166'; bad = '#ff7a7a'; good = '#54d69a' }
        draw = { param($g, $d) Show-TilesLook $g $d }; load = $LoadLook; least = 76, 20 }
    case    = @{ name = 'Case file'; about = 'Cold, quiet and serious, with one red mark'; whole = $true
        words   = @{ header = 'CASE FILE'; tagline = 'COLD, QUIET AND SERIOUS'; status = 'This PC is fine. Nothing needs you.'; hello = 'The file is open.' }
        colours = @{ back = '#0c0d0f'; ink = '#c9ccd1'; white = '#f2f3f5'; fade = '#8d939b'; mid = '#a9adb4'; soft = '#7f848c'; line = '#3a3e44'; bar = '#24272c'; main = '#ff4d52'; warn = '#ffb84d'; bad = '#ff6b6b'; good = '#7fd6a0' }
        draw = { param($g, $d) Show-CaseLook $g $d }; load = $LoadLook; intro = 500; least = 76, 20 }
    paper   = @{ name = 'Morning paper'; about = 'Your briefing as a front page, for daytime'; whole = $true
        words   = @{ header = 'MORNING PAPER'; tagline = 'ALL THE NEWS THAT FITS THE STICK'; status = 'This PC is fine. Nothing needs you.'; hello = 'Your morning edition is here.' }
        colours = @{ back = '#f4f1ea'; ink = '#1b1b1b'; mid = '#3b3833'; soft = '#6b675e'; line = '#cfc9bc'; bar = '#e4ddcf'; main = '#a4161a'; warn = '#94420a'; bad = '#a4161a'; good = '#1f6b38' }
        draw = { param($g, $d) Show-PaperLook $g $d }; load = $LoadLook; least = 76, 20; change = 'Headline'
        options = [ordered]@{ headline = @{ name = 'Headline'; values = [ordered]@{ tasks = 'Your tasks'; clock = 'The time'; name = 'Your agent' } } } }
    talk    = @{ name = 'Conversation'; about = 'The kit talks first. Every tool is a reply'; whole = $true; typing = $true
        words   = @{ header = 'CONVERSATION'; tagline = 'WHAT CAN I DO FOR YOU?'; status = 'This PC is fine. Nothing needs you.'; hello = 'I am your kit. Ask me anything.' }
        colours = { @{ warn = '#ffcf70'; bad = '#ff8a80'; good = '#7fe0a5' } + @{} | ForEach-Object { $x = $_; $t = Get-TalkColours; foreach ($k in $t.Keys) { $x[$k] = $t[$k] }; $x } }
        draw = { param($g, $d) Show-TalkLook $g $d }; load = $LoadLook; key = { param($d, $key) Read-TypeKey $d $key }; intro = 1400; least = 76, 20; change = 'Colours'
        options = [ordered]@{ colours = @{ name = 'Colours of'; values = [ordered]@{ warm = 'Warm'; ink = 'Ink'; reactor = 'Reactor'; astrolabe = 'Astrolabe'; prism = 'Prism'; sigil = 'Sigil' } } } }
    deck    = @{ name = 'Deck'; about = 'A record with your album cover'; whole = $true
        words   = @{ header = 'DECK'; tagline = 'PRESS PLAY'; status = 'This PC is fine. Nothing needs you.'; hello = 'Side A is playing.' }
        colours = @{ back = '#0a0a12'; ink = '#f0f0ff'; white = '#ffffff'; mid = '#c9c9e0'; soft = '#a3a3c2'; line = '#2c2c42'; bar = '#2c2c42'; main = '#ff4d8d'; end = '#7a5cff'; warn = '#ffcf70'; bad = '#ff8080'; good = '#7fe0a5' }
        tint = , 'end'
        draw = { param($g, $d) Show-DeckLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-DeckArt $g $row $col $rows $cols $t $p }; load = $LoadLook; key = { param($d, $key) Read-DeckKey $d $key }; least = 76, 20; change = 'Album'
        options = [ordered]@{
            album = @{ name = 'Album'; values = { Get-Albums } }
            cover = @{ name = 'Cover'; values = [ordered]@{ disc = 'On the disc'; behind = 'Behind it'; both = 'Both' } } } }
    orbit   = @{ name = 'Orbit'; about = 'One thing in the middle, the rest waits'; whole = $true
        words   = @{ header = 'ORBIT'; tagline = 'ONE THING AT A TIME'; status = 'This PC is fine. Nothing needs you.'; hello = 'Everything is in orbit.' }
        colours = @{ back = '#07030f'; ink = '#e8dcff'; white = '#ffffff'; mid = '#c9b6ea'; soft = '#8f7ab5'; line = '#2d1a4d'; bar = '#3b1370'; main = '#b36bff'; core = '#3b1370'; hot = '#ffffff'; warn = '#ffcf70'; bad = '#ff8080'; good = '#7fe0a5' }
        tint = 'core', 'mid', 'soft', 'line', 'bar'
        draw = { param($g, $d) Show-OrbitLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-CoreArt $g $row $col $rows $cols $t $p }; load = $LoadLook; key = { param($d, $key) Read-SideKey $d $key }; least = 76, 20 }
    pane    = @{ name = 'Preview pane'; about = 'See what is inside before you open it'; whole = $true
        words   = @{ header = 'PREVIEW PANE'; tagline = 'LOOK INSIDE FIRST'; status = 'This PC is fine. Nothing needs you.'; hello = 'Take a look inside.' }
        colours = @{ back = '#0d1117'; ink = '#d5dde6'; white = '#ffffff'; mid = '#9fabb8'; soft = '#7d8a97'; line = '#2c3a46'; bar = '#1f3a34'; panel = '#121a22'; main = '#54d69a'; warn = '#ffd166'; bad = '#ff8080'; good = '#54d69a'
            pane1 = '#e08a5b'; pane2 = '#ffd166'; pane3 = '#54d69a'; pane4 = '#7ad7e0'; pane5 = '#c49bff'; pane6 = '#6ea8fe'; pane7 = '#ff8fb3' }
        draw = { param($g, $d) Show-PaneLook $g $d }; art = { param($g, $row, $col, $rows, $cols, $t, $p) Show-PaneArt $g $row $col $rows $cols $t $p }; load = $LoadLook; least = 76, 20 }
    panes   = @{ name = 'Two panes'; about = 'The classic blue file manager'; whole = $true
        words   = @{ header = 'TWO PANES'; tagline = 'REAL KEYBOARD SPEED'; status = 'This PC is fine. Nothing needs you.'; hello = 'Ready at the keyboard.' }
        colours = @{ back = '#0a1a8c'; ink = '#d7e3ff'; white = '#ffffff'; mid = '#d7e3ff'; soft = '#9fb7ff'; line = '#4a63d0'; bar = '#1c3fc4'; main = '#ffe45e'; pick = '#1fb6c9'; dark = '#000000'; warn = '#ffc078'; bad = '#ffb0b0'; good = '#8ff0b0' }
        draw = { param($g, $d) Show-PanesLook $g $d }; load = $LoadLook; least = 76, 20; change = 'Right side'
        options = [ordered]@{ right = @{ name = 'Right side'; values = [ordered]@{ ideas = 'Ideas'; tasks = 'Tasks'; did = 'Last things you did' } } } }
}

function Get-LayoutId { if ($script:T.whole) { $script:T.id } else { 'reactor' } }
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
    $all = if ($look.colours -is [scriptblock]) { & $look.colours } else { $look.colours }
    $own = @{}; foreach ($k in $all.Keys) { $own[$k] = Get-Rgb $all[$k] }
    $t.ownAccent = $all.main; $t.ground = $own.back; $t.hue = $null
    $name = Get-Colour $id
    if ($name -ne 'theme') {
        Start-Tint; $m = $own.main; $hue = Get-Hue $m
        foreach ($k in @($look.tint | Where-Object { $_ })) { $x = $own[$k]; $own[$k] = [KitTint]::Paint($x[0], $x[1], $x[2], $Tints[$name], $hue) }
        $own.main = Get-Readable $(if ($name -like '#*') { Get-Rgb $name } else { [KitTint]::Paint($m[0], $m[1], $m[2], $Tints[$name], $hue) }) $own.back
    }
    $t.ink = @{}; foreach ($k in $own.Keys) { $t.ink[$k] = $own[$k][0] * 65536 + $own[$k][1] * 256 + $own[$k][2] }
    foreach ($k in $PageStyle.Keys) { $t.rgb[$k] = $own[$(if ($look.page.$k) { $look.page.$k } else { $PageStyle[$k] })] }
    $t.title = @($own.ink, $own.soft); $t.art = $t.title
    $t
}
function New-WholeArt($row, $col, $wide, $high) {
    # The picture of a whole theme in a box on another page, such as Themes. $null when the theme has none.
    if (-not $Layouts[$script:T.id].art -or $Layouts[$script:T.id].noBox) { return }
    Start-Grid; $g = New-Object KitGrid $wide, $high, 0, 0
    $g.OutTop = $script:Row0 + $row - 1; $g.OutLeft = $script:Col0 + $col - 1; $g.Part = $true
    @{ g = $g; back = $script:T.ink.back; draw = $Layouts[$script:T.id].art }
}
function Get-WholeArt($a, $tick) {
    # One frame of such a box, or of one with a picture from the library (New-ArtGrid in art.ps1). fresh = something else was printed there, so paint every place.
    $a.g.Clear($a.back)
    if ($a.slot) { Show-ArtSlot $a.g $a.slot 0 0 $a.g.H $a.g.W ($tick * 0.05) 1.0 } else { & $a.draw $a.g 0 0 $a.g.H $a.g.W ($tick * 0.05) 1.0 }
    $whole = $tick -eq 0 -or $a.fresh; $a.fresh = $false
    $a.g.Frame($whole)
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
    $d = @{ id = $id; look = $look; c = $script:T.ink; cache = @{}; todo = @(); folders = @(); did = @(); name = (Get-FrontName).ToUpper(); p = 1.0; t = 0.0; flash = $false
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
function Show-LookStep($look, $g, $d, $page) {
    # One step: the page when something on it changed, then what moves. The page is kept, so a scene can be painted behind it again and again.
    if ($page) { $g.Tag = $d; & $look.draw $g $d; $g.Save() } else { $g.Load() }
    if ($look.art -and $d.box) { & $look.art $g $d.box[0] $d.box[1] $d.box[2] $d.box[3] $d.t $d.p }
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
        if ($draw -or $move) { Show-LookStep $look $g $d $draw }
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
            if ($look.change -and ($key.Key -eq 'Tab' -or "$($key.KeyChar)" -eq 'c')) {
                # The first choice of the theme, such as the album. It is kept at once.
                Step-Option (Get-MainOption) 1; Save-Settings; [void](Use-Theme $id); $d.c = $script:T.ink; $d.t = 0.0; Out-Raw (Get-GroundCode); Play 'change'; continue
            }
            if ("$($key.KeyChar)" -eq 'o') { $d.item = @{ name = 'Themes'; run = { Show-Themes -Options } }; $pick = 399; break }
            if ($key.Key -in 'UpArrow', 'DownArrow', 'LeftArrow', 'RightArrow') { Move-Pick $d "$($key.Key)"; if ($was -ne $d.sel) { Play 'move' } }
            elseif ($key.Key -eq 'Enter') { $pick = $d.sel }
            elseif ($key.Key -eq 'Escape') {
                if ($script:EscAt -and ([DateTime]::Now - $script:EscAt).TotalSeconds -lt 3) { return $Menu.Count - 1 }
                $script:EscAt = [DateTime]::Now; Play 'notice'; Show-Note 'PRESS ESC AGAIN TO SHUT DOWN' 'Or carry on with any other key.'; [void](Update-LayoutData $d)
            }
            else { $hit = Find-Pick $d $key.KeyChar; if ($hit -ge 0) { $pick = $hit } }
        }
        if ($pick -ne -9) {
            if ($pick -lt 399) { $d.sel = $pick }
            if ($Set.animations) { $d.p = 1.0; $d.flash = $true; Show-LookStep $look $g $d $true; Out-Raw $g.Frame($false); Start-Sleep -Milliseconds 140 }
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
