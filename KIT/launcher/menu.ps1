# My USB Kit launcher. Runs on the Windows PowerShell 5.1 built into Windows 10 and 11.
# All paths are worked out from this file's location, so any drive letter works.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Host 'This PC restricts PowerShell scripts, so the menu cannot run here.'
    Write-Host 'You can still open the programs yourself from the KIT\apps folder.'
    exit 1
}
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- paths and settings
$Kit      = Split-Path -Parent $PSScriptRoot
$Data     = Join-Path $Kit 'data'
$Tmp      = Join-Path $Data 'tmp'
$Vault    = Join-Path $Data 'vault\vault.kdbx'
$Scripts  = Join-Path $Kit 'scripts'
$IdeaFile = Join-Path $Kit 'ideas\ideas.md'
$CfgFile  = Join-Path $Data 'settings.json'
$Drive    = (Split-Path -Qualifier $Kit)
$Utf8     = New-Object Text.UTF8Encoding $false

$Apps = [ordered]@{
    'Firefox'     = Join-Path $Kit 'apps\FirefoxPortable\FirefoxPortable.exe'
    'KeePassXC'   = Join-Path $Kit 'apps\KeePassXC\KeePassXC.exe'
    'Python'      = Join-Path $Kit 'apps\python\python.exe'
}

$Set = @{ staySignedIn = $true; animations = $true; sound = $true; voice = $true; transparent = $false; theme = 'reactor'; agent = 'claude'; access = 'ask'; place = 'pc' }
try {
    $saved = Get-Content -LiteralPath $CfgFile -Raw | ConvertFrom-Json
    foreach ($k in @($Set.Keys)) { if ($null -ne $saved.$k -and $saved.$k.GetType() -eq $Set[$k].GetType()) { $Set[$k] = $saved.$k } }
} catch { }   # first run, or a damaged file: use the defaults

function Save-Settings { [IO.File]::WriteAllText($CfgFile, ($Set | ConvertTo-Json), $Utf8) }

# ---------------------------------------------------------------- screen helpers
$E = [string][char]27
$C = @{   # Use-Theme adds the theme's own colours
    white = "$E[38;2;255;255;255m"; red = "$E[38;2;255;80;80m"; green = "$E[38;2;60;255;170m"; black = "$E[48;2;0;0;0m"
}
function Set-Background {
    # 49 = the terminal's own background, which shows through if the terminal is see-through.
    $C.black = if ($Set.transparent) { "$E[49m" } else { "$E[48;2;0;0;0m" }
}
Set-Background
$HLine = [string][char]0x2500
$Block = [string][char]0x2588
$Shade = [string][char]0x2591
$Arrow = [string][char]0x25BA
$script:Row0 = 0; $script:Col0 = 0
$Wide = 120; $High = 29

function Out-Raw([string]$s) { [Console]::Write($s) }
. (Join-Path $PSScriptRoot 'look.ps1')
function Get-Size { "$([Console]::WindowWidth)x$([Console]::WindowHeight)" }
function At($r, $col) { "$E[$($script:Row0 + $r);$($script:Col0 + $col)H" }
function Clear-All { Out-Raw "$($C.black)$($C.text)$E[2J$E[3J$E[H" }
function Clear-Keys { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } }

function Test-Window {
    # True when the full display fits; sets the offsets that centre it.
    if ([Console]::WindowWidth -lt $Wide -or [Console]::WindowHeight -lt $High) {
        try {
            $w = [Math]::Max([Console]::WindowWidth, $Wide); $h = [Math]::Max([Console]::WindowHeight, 30)
            if ([Console]::BufferWidth -lt $w) { [Console]::BufferWidth = $w }
            if ([Console]::BufferHeight -lt $h) { [Console]::BufferHeight = $h }
            [Console]::SetWindowSize($w, $h)
        } catch { }
    }
    $script:Row0 = [Math]::Max(0, [int][Math]::Floor(([Console]::WindowHeight - $High) / 2))
    $script:Col0 = [Math]::Max(0, [int][Math]::Floor(([Console]::WindowWidth - $Wide) / 2))
    ([Console]::WindowWidth -ge $Wide) -and ([Console]::WindowHeight -ge $High)
}

function Remove-Black([string]$frame) {
    # Drawn art uses black only as a background (see to_cells in tools\artkit.py), so this is enough.
    $frame.Replace("$E[48;2;0;0;0m", "$E[49m")
}

# ---------------------------------------------------------------- themes
# A theme is a folder in KIT\themes with a theme.json and art files. It holds only data: nothing
# in it is ever run, and only colour codes are let through to the screen. See KIT\themes\README.md.
$Themes = Join-Path $Kit 'themes'
$Defaults = @{
    accent = '#00D2FF'; text = '#BEE1F0'; dim = '#006991'; highlight = '#FFB020'; selected = '#003C5A'
    title = @('#00E1FF', '#0082FF')
}
$BadCodes = New-Object Regex '\x1b(?!\[[34]8;2;\d{1,3};\d{1,3};\d{1,3}m)|[\x00-\x1a\x1c-\x1f\x7f-\x9f]', 'Compiled'

function Get-Rgb($hex) {
    if ("$hex" -notmatch '^#[0-9a-fA-F]{6}$') { throw "'$hex' is not a colour. Write it like #00D2FF." }
    , @(1, 3, 5 | ForEach-Object { [Convert]::ToInt32($hex.Substring($_, 2), 16) })
}
function Get-Mix($from, $to, $t) {
    # Colour code for a point between two colours.
    "$E[38;2;$([int]($from[0] + ($to[0] - $from[0]) * $t));$([int]($from[1] + ($to[1] - $from[1]) * $t));$([int]($from[2] + ($to[2] - $from[2]) * $t))m"
}

function Get-ThemeIds {
    $ids = @(Get-ChildItem -LiteralPath $Themes -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '_*' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'theme.json')) } | Sort-Object Name | ForEach-Object { $_.Name })
    @($ids | Where-Object { $_ -eq 'reactor' }) + @($ids | Where-Object { $_ -ne 'reactor' })
}

function Read-Theme($id) {
    # Missing settings fall back to the defaults, so a theme.json can be as short as {}.
    $dir = Join-Path $Themes $id
    $t = @{
        id = $id; dir = $dir; name = $id; author = ''; about = ''; header = 'MY USB KIT'; tagline = 'CARRY MY AI ANYWHERE'
        status = 'CORE ONLINE'; hello = 'All systems online.'; goodbye = 'Shutting down. Goodbye.'; coreMs = 200; openingMs = 200
    }
    $json = $null
    try { if ($id) { $json = [IO.File]::ReadAllText((Join-Path $dir 'theme.json')) | ConvertFrom-Json } }
    catch { throw 'theme.json is broken: check commas and quotes' }
    $longest = @{ name = 14; about = 41; header = 20; tagline = 60; status = 40; author = 30; hello = 200; goodbye = 200 }
    foreach ($k in $longest.Keys) {
        if ($json.$k -is [string]) {
            $v = $json.$k -replace '[\x00-\x1f\x7f-\x9f]', ''
            $t[$k] = $v.Substring(0, [Math]::Min($v.Length, $longest[$k]))
        }
    }
    foreach ($k in 'coreMs', 'openingMs') { if ($json.$k -as [int]) { $t[$k] = [Math]::Max(40, [Math]::Min(5000, [int]$json.$k)) } }
    $hex = @{}
    foreach ($k in $Defaults.Keys) { $hex[$k] = if ($json.colors.$k) { $json.colors.$k } else { $Defaults[$k] } }
    $t.rgb = @{}
    foreach ($k in 'accent', 'text', 'dim', 'highlight', 'selected') { $t.rgb[$k] = Get-Rgb $hex[$k] }
    $pair = @($hex.title)
    $t.title = @((Get-Rgb $pair[0]), (Get-Rgb $pair[-1]))
    $pair = if ($json.colors.art) { @($json.colors.art) } else { $pair }
    $t.art = @((Get-Rgb $pair[0]), (Get-Rgb $pair[-1]))
    $t
}

function Use-Theme($id) {
    # Switches the colours and words. Returns what was wrong with the theme, if anything.
    $problem = $null
    try { $t = Read-Theme $id }
    catch { $problem = $_.Exception.Message; $t = Read-Theme ''; $t.id = $id; $t.name = $id; $t.dir = Join-Path $Themes $id }
    $t.problem = $problem
    $script:T = $t
    foreach ($k in 'accent', 'text', 'dim', 'highlight') { $C[$k] = "$E[38;2;$($t.rgb[$k] -join ';')m" }
    $C.bar = "$E[48;2;$($t.rgb.selected -join ';')m"
    $C.flash = "$E[48;2;$($t.rgb.accent -join ';')m$E[38;2;0;0;0m"
    $problem
}

function Find-ThemeFile($name, [string[]]$types) {
    foreach ($type in $types) {
        $file = Join-Path $T.dir "$name.$type"
        if ($T.dir -and (Test-Path -LiteralPath $file -PathType Leaf)) { return $file }
    }
}

function Read-TextArt($file, $row, $col, $w, $h) {
    # Plain text art. A line with only === starts the next frame. All frames share one centred box.
    $text = $BadCodes.Replace(([IO.File]::ReadAllText($file) -replace "`r", '' -replace "`t", '    ' -replace "`n", [char]0xE000), '')
    $text = $text.Replace($E, '')
    $shots = @(($text.TrimEnd([char]0xE000) -split "$([char]0xE000)=== *$([char]0xE000)") | ForEach-Object { , @($_.Split([char]0xE000)) })
    $tall = 1; $broad = 1
    foreach ($s in $shots) {
        $tall = [Math]::Max($tall, $s.Count)
        foreach ($l in $s) { $broad = [Math]::Max($broad, $l.TrimEnd().Length) }
    }
    $top = [Math]::Max(0, [int][Math]::Floor(($h - $tall) / 2)); $left = [Math]::Max(0, [int][Math]::Floor(($w - $broad) / 2))
    $frames = New-Object Collections.Generic.List[string]
    foreach ($s in $shots) {
        $sb = New-Object Text.StringBuilder
        for ($r = 0; $r -lt $h; $r++) {
            $line = if ($r -ge $top -and $r - $top -lt $s.Count) { (' ' * $left) + $s[$r - $top] } else { '' }
            [void]$sb.Append((At ($row + $r) $col)).Append((Get-Mix $T.art[0] $T.art[1] ($r / $h))).Append($line.PadRight($w).Substring(0, $w))
        }
        $frames.Add($sb.ToString())
    }
    , $frames
}

function Read-Art($file, [scriptblock]$EachFrame) {
    # Drawn art. Turns "row;col;text" lines into one ready-to-print string per frame, and hands
    # over each one as soon as it is read. Stops early when the receiver returns $false.
    $sb = New-Object Text.StringBuilder
    $zip = New-Object IO.Compression.GZipStream ([IO.File]::OpenRead($file)), ([IO.Compression.CompressionMode]::Decompress)
    $reader = New-Object IO.StreamReader $zip, $Utf8
    try {
        [void]$reader.ReadLine()
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -eq 'F') {
                if ((& $EachFrame $sb.ToString()) -eq $false) { return }
                [void]$sb.Clear(); continue
            }
            $p = $line.Split([char[]]';', 3)
            if ($BadCodes.IsMatch($p[2])) { throw "$(Split-Path -Leaf $file) contains codes that are not allowed." }
            [void]$sb.Append("$E[$($script:Row0 + [int]$p[0]);$($script:Col0 + [int]$p[1])H").Append($p[2])
        }
        [void](& $EachFrame $sb.ToString())
    } finally { $reader.Close() }
}

function Read-Title {
    # The big title, coloured left to right, plus the frames of a glint passing over it.
    $file = Find-ThemeFile 'title' 'txt'
    if (-not $file) { $file = Join-Path $PSScriptRoot 'title.txt' }
    $lines = @([IO.File]::ReadAllLines($file) | Select-Object -First 6 | ForEach-Object { $BadCodes.Replace($_, '').Replace($E, '') })
    $w = [Math]::Min(66, [int]($lines | Measure-Object Length -Maximum).Maximum)
    if ($w -lt 1) { throw 'title.txt is empty.' }
    $lines = @($lines | ForEach-Object { $_.PadRight($w).Substring(0, $w) })
    $from, $to = $T.title
    $tint = New-Object 'double[,]' $w, 3
    for ($q = 0; $q -lt $w; $q++) { for ($i = 0; $i -lt 3; $i++) { $tint[$q, $i] = $from[$i] + ($to[$i] - $from[$i]) * $q / $w } }
    $cells = @(foreach ($l in $lines) {
        , [string[]]@(for ($q = 0; $q -lt $w; $q++) { "$E[38;2;$([int]$tint[$q, 0]);$([int]$tint[$q, 1]);$([int]$tint[$q, 2])m$($l[$q])" })
    })
    $still = -join $(for ($r = 0; $r -lt $lines.Count; $r++) { "$(At (2 + $r) 50)$($C.black)$(-join $cells[$r])" })
    $white = @(0..8 | ForEach-Object { [Math]::Exp(-[Math]::Pow($_ / 4, 2)) })
    $frames = New-Object Collections.Generic.List[string]
    for ($f = 0; $f -lt 60; $f++) {
        $mid = [int](-10 + $f * 2.4)
        if ($mid - 8 -ge $w) { $frames.Add($still); continue }
        $sb = New-Object Text.StringBuilder
        for ($r = 0; $r -lt $lines.Count; $r++) {
            $lo = [Math]::Max(0, $mid + $r - 7); $hi = [Math]::Min($w - 1, $mid + $r + 7)
            [void]$sb.Append((At (2 + $r) 50)).Append($C.black)
            if ($hi -lt $lo) { [void]$sb.Append([string]::Concat($cells[$r])); continue }
            [void]$sb.Append([string]::Join('', $cells[$r], 0, $lo))
            for ($q = $lo; $q -le $hi; $q++) {
                $k = $white[[Math]::Abs($q - $mid - $r)]
                $x = $tint[$q, 0]; $y = $tint[$q, 1]; $z = $tint[$q, 2]
                [void]$sb.Append("$E[38;2;$([int]($x + (255 - $x) * $k));$([int]($y + (255 - $y) * $k));$([int]($z + (255 - $z) * $k))m").Append($lines[$r][$q])
            }
            [void]$sb.Append([string]::Join('', $cells[$r], $hi + 1, $w - $hi - 1))
        }
        $frames.Add($sb.ToString())
    }
    @{ frames = $frames; still = $still; cells = $cells; width = $w }
}

function Get-TitleReveal($title, $step) {
    # Step 0 to 28 of the title appearing out of noise, left to right.
    $noise = '01<>/\|#%$&*+=?'
    $sb = New-Object Text.StringBuilder
    $w = $title.width
    $done = [Math]::Max(0, [Math]::Min($w, [int]($w * ($step / 26 - 0.32) / 0.6)))
    $seen = [Math]::Max($done, [Math]::Min($w, [int]($w * $step / 26 / 0.6)))
    for ($r = 0; $r -lt $title.cells.Count; $r++) {
        [void]$sb.Append((At (2 + $r) 50)).Append($C.black).Append([string]::Join('', $title.cells[$r], 0, $done)).Append($C.dim)
        for ($q = $done; $q -lt $seen; $q++) { [void]$sb.Append($(if ($title.cells[$r][$q][-1] -eq ' ') { ' ' } else { $noise[(Get-Random $noise.Length)] })) }
    }
    $sb.ToString()
}

$script:Loaded = @{}
function Get-ThemeArt {
    # Core and title of the current theme, placed for the current window size.
    # A theme with a broken or missing file borrows the original look, and says so.
    $size = "$([Console]::WindowWidth)x$([Console]::WindowHeight)"
    $key = "$($T.id)|$size"
    if ($script:Loaded[$key]) { return $script:Loaded[$key] }
    $art = @{ size = $size; hold = 1; problem = $null; core = New-Object Collections.Generic.List[string] }
    try {
        $file = Find-ThemeFile 'core' 'txt', 'gz'
        if (-not $file) { throw 'There is no core.txt or core.gz.' }
        if ($file -like '*.txt') { $art.core = Read-TextArt $file 3 3 40 20; $art.hold = [Math]::Max(1, [int]($T.coreMs / 50)) }
        else { Read-Art $file { param($f) $art.core.Add($f) } }
    } catch {
        $art.problem = $_.Exception.Message
        $art.core.Clear(); $art.hold = 1
        try { Read-Art (Join-Path $Themes 'reactor\core.gz') { param($f) $art.core.Add($f) } } catch { $art.core.Clear(); $art.core.Add('') }
    }
    try { $art.title = Read-Title }
    catch { $art.problem = $_.Exception.Message; $art.title = @{ frames = @(''); still = ''; cells = @(); width = 1 } }
    $script:Loaded[$key] = $art
    $art
}

function Show-Steady($clock, $n, $ms) {
    # Waits until frame n is due. False when a key was pressed, which skips the rest.
    $wait = $n * $ms - $clock.ElapsedMilliseconds
    if ($wait -gt 0) { Start-Sleep -Milliseconds $wait }
    if ([Console]::KeyAvailable) { Clear-Keys; return $false }
    $true
}

function Show-Opening {
    # The theme's own opening, or its core appearing line by line if it has none.
    if (-not $Set.animations -or -not (Test-Window)) { return }
    $art = Get-ThemeArt
    Clear-All
    Out-Raw "$E[?25l"
    $file = Find-ThemeFile 'opening' 'txt', 'gz'
    $own = Find-ThemeFile 'opening' 'wav'
    $state = @{ n = 0; clock = $null }
    try {
        if ($file -like '*.gz') {
            Read-Art $file {
                param($f)
                if (-not $state.clock) { Play 'opening'; $state.clock = [Diagnostics.Stopwatch]::StartNew() }
                if ($Set.transparent) { $f = Remove-Black $f }
                if ($state.n -ge 96) { $f += Get-TitleReveal $art.title ($state.n - 96) }
                Out-Raw "$E[?2026h$f$E[?2026l"
                $state.n++
                Show-Steady $state.clock $state.n 40
            }
            return
        }
        if ($own) { Play 'opening' } else { Play 'launch' }
        $clock = [Diagnostics.Stopwatch]::StartNew(); $n = 0
        if ($file) {
            foreach ($f in (Read-TextArt $file 1 1 $Wide $High)) { Out-Raw $f; $n++; if (-not (Show-Steady $clock $n $T.openingMs)) { return } }
            Clear-All
            $clock.Restart(); $n = 0
        }
        $rows = @((Get-CoreFrame $art 0) -split "(?=$E\[\d+;\d+H)" | Where-Object { $_ })
        for ($i = 0; $i -lt 29; $i++) {
            $out = Get-TitleReveal $art.title $i
            if ($i -lt $rows.Count) { $out = $rows[$i] + $out }
            if ($i -lt 19) { $out += "$(At (4 + $i) 3)$($C.black)$($C.highlight)$($HLine * 40)" }
            Out-Raw $out
            $n++
            if (-not (Show-Steady $clock $n 45)) { return }
        }
    } catch { $script:Note = $null; Show-Note 'THE OPENING COULD NOT PLAY' $_.Exception.Message }
}

function Show-Closing {
    if (-not $Set.animations -or -not (Test-Window)) { return }
    $file = Find-ThemeFile 'closing' 'gz'
    if (-not $file) { return }
    Clear-All
    Play 'closing'
    $state = @{ n = 0; clock = [Diagnostics.Stopwatch]::StartNew() }
    try { Read-Art $file { param($f) Out-Raw $(if ($Set.transparent) { Remove-Black $f } else { $f }); $state.n++; Show-Steady $state.clock $state.n 40 } } catch { }
}

function Show-Decode($r, $col, $text, $colour) {
    # Text that resolves out of random symbols.
    if ($Set.animations) {
        $noise = '01<>/\|#%$&*+=?'
        for ($i = 0; $i -le $text.Length; $i += 2) {
            $tail = -join (1..[Math]::Max(1, [Math]::Min(8, $text.Length - $i)) | ForEach-Object { $noise[(Get-Random $noise.Length)] })
            if ($i -ge $text.Length) { $tail = '' }
            Out-Raw "$(At $r $col)$colour$($text.Substring(0, $i))$($C.dim)$tail"
            Start-Sleep -Milliseconds 14
        }
    }
    Out-Raw "$(At $r $col)$colour$text$($C.text)$E[K"
}

function Play($name) {
    if (-not $Set.sound) { return }
    $file = Find-ThemeFile $name 'wav'
    if (-not $file) { $file = Join-Path $Themes "reactor\$name.wav" }
    try { (New-Object Media.SoundPlayer $file).Play() } catch { }
}

$script:Speaker = $null
function Say($text) {
    if (-not $Set.voice) { return }
    try {
        if (-not $script:Speaker) {
            Add-Type -AssemblyName System.Speech
            $script:Speaker = New-Object Speech.Synthesis.SpeechSynthesizer
            $script:Speaker.Rate = 1
        }
        $script:Speaker.SpeakAsyncCancelAll()
        [void]$script:Speaker.SpeakAsync($text)
    } catch { }   # no speakers or no voice on this PC
}

# ---------------------------------------------------------------- simple screens
function Get-PageHead($title) {
    # The title, the line under it and the Esc hint, ready to print.
    $w = [Console]::WindowWidth
    $title = $title.ToUpper(); if ($title.Length -gt $w - 8) { $title = $title.Substring(0, [Math]::Max(1, $w - 8)) }
    # The hint goes right of the title, or on the line below it when the window is too narrow for both.
    $at = if ($w - 12 -gt $title.Length + 8) { At 2 ($w - 12) } else { At 3 7 }
    "$(At 2 3)$($C.black)$($C.dim)$($HLine * 3)$(At 2 7)$($C.accent)$title$(At 4 3)$($C.dim)$($HLine * [Math]::Max(1, [Math]::Min(60, $w - 4)))$at$($C.highlight)Esc$($C.dim) = back$($C.text)"
}
function Show-Page($title) {
    Clear-All
    $script:Row0 = 0; $script:Col0 = 0
    if ($Set.animations) {
        Out-Raw "$E[?25l$(Get-PageHead '')"
        Show-Decode 2 7 $title.ToUpper().Substring(0, [Math]::Min($title.Length, [Math]::Max(1, [Console]::WindowWidth - 8))) $C.accent
    }
    Out-Raw "$E[?25l$(Get-PageHead $title)$(At 6 1)$E[?25h"
}
function Say-Line($text = '', $colour = $C.text) { Out-Raw "  $colour$text$($C.text)`r`n" }
function Ask($prompt) {
    Out-Raw "`r`n  $($C.highlight)$prompt`r`n  $($C.accent)> $($C.white)"
    $answer = Read-Text
    Out-Raw $C.text
    "$answer".Trim()
}
function Wait-Key {
    Out-Raw "`r`n  $($C.dim)Press any key to go back...$($C.text)"
    Clear-Keys
    [void][Console]::ReadKey($true)
}
function Test-App($name) {
    # Clear message instead of a crash when an app is not on the stick.
    if (Test-Path -LiteralPath $Apps[$name] -PathType Leaf) { return $true }
    Show-Page "$name is missing"
    Say "$name is missing."
    Say-Line "$name is not on this stick. I looked for it here:" $C.red
    Say-Line $Apps[$name]
    Say-Line
    Say-Line 'To add it, open the KIT folder and run Setup.bat (needs internet).'
    Wait-Key
    $false
}

# ---------------------------------------------------------------- features
. (Join-Path $PSScriptRoot 'agents.ps1')
. (Join-Path $PSScriptRoot 'settings.ps1')

function Select-Folder {
    while ($true) {
        $path = (Ask 'Type, paste or drag a folder here. Press Enter to pick from a window. Esc = back').Trim('"', "'", ' ')
        if ($path -eq '0') { return $null }
        if (-not $path) {
            Add-Type -AssemblyName System.Windows.Forms
            $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
            $dialog = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = 'Choose the folder to work in' }
            try { if ($dialog.ShowDialog($owner) -eq 'OK') { $path = $dialog.SelectedPath } }
            finally { $dialog.Dispose(); $owner.Dispose() }
            if (-not $path) { continue }
        }
        if (Test-Path -LiteralPath $path -PathType Container) { return (Resolve-Path -LiteralPath $path).ProviderPath }
        Say-Line "I can't find a folder called: $path" $C.red
    }
}

function Start-Browser {
    if (-not (Test-App 'Firefox')) { return }
    Say 'Opening browser.'
    Start-Process -FilePath $Apps['Firefox']
    Show-Note 'FIREFOX IS OPENING' 'The first start from a USB stick can take a minute.'
}

function Start-Vault {
    if (-not (Test-App 'KeePassXC')) { return }
    $sys = [Environment]::SystemDirectory
    if (-not (Test-Path "$sys\msvcp140.dll") -or -not (Test-Path "$sys\vcruntime140_1.dll")) {
        Show-Page 'This PC needs one Microsoft file'
        Say-Line 'KeePassXC needs the Microsoft Visual C++ runtime, which this PC does not have.' $C.red
        Say-Line 'With the PC owner''s OK, install it from here (needs admin rights):'
        Say-Line (Join-Path $Kit 'apps\KeePassXC\vc_redist.x64.exe')
        Wait-Key; return
    }
    # KeePassXC keeps its settings beside itself because its .portable file is present.
    if (Test-Path -LiteralPath $Vault) {
        Say 'Opening vault.'
        Start-Process -FilePath $Apps['KeePassXC'] -ArgumentList "`"$Vault`""
        Show-Note 'VAULT IS OPENING' 'Unlock it in the KeePassXC window.'
        return
    }
    Show-Page 'Create your vault'
    Say-Line 'You do not have a vault yet. KeePassXC will open so you can make one:'
    Say-Line
    Say-Line '1. Click Create Database and follow the steps.'
    Say-Line '2. Choose a long master password. Nobody can recover it for you.'
    Say-Line '3. Save the file with exactly this name and place:'
    Say-Line "   $Vault" $C.accent
    Say-Line
    Say-Line 'After that, this menu option opens your vault directly.'
    Start-Process -FilePath $Apps['KeePassXC']
    Wait-Key
}

function Start-Python {
    if (-not (Test-App 'Python')) { return }
    Show-Page 'Python'
    $files = @(Get-ChildItem -LiteralPath $Scripts -Filter '*.py' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    for ($i = 0; $i -lt $files.Count; $i++) { Say-Line "$($i + 1)  $($files[$i].Name)" }
    if (-not $files) { Say-Line 'No scripts yet.' }
    Say-Line 'P  Python prompt (type exit() to leave)'
    Say-Line
    Say-Line "Put your own .py files in $Scripts" $C.dim
    $pick = Ask 'Which one? (Esc = back)'
    $n = 0
    $run = @('-B', '-X', 'utf8')      # -B: no cache files left behind
    if ($pick -eq 'p') { $run += '-i', '-c', 'from sys import exit' }   # this Python has no exit() of its own
    elseif ([int]::TryParse($pick, [ref]$n) -and $n -ge 1 -and $n -le $files.Count) { $run += $files[$n - 1].FullName }
    else { return }
    Say-Line
    & $Apps['Python'] $run
    if ($LASTEXITCODE) { Say-Line; Say-Line "The script stopped with error code $LASTEXITCODE." $C.red }
    if ($pick -ne 'p') { Wait-Key }
}

function Add-Idea {
    Show-Page 'New idea'
    $idea = (Ask 'What is the idea? (Esc = back)') -replace '\s+', ' '
    if (-not $idea) { return }
    $text = ''
    if (-not (Test-Path -LiteralPath $IdeaFile)) { $text = "# Ideas`r`n`r`n" }
    else {
        $old = [IO.File]::ReadAllText($IdeaFile)
        if ($old -and -not $old.EndsWith("`n")) { $text = "`r`n" }
    }
    $stamp = [DateTime]::Now.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    [IO.File]::AppendAllText($IdeaFile, "$text- **$stamp** $idea`r`n", $Utf8)
    Say 'Idea saved.'
    Say-Line
    Say-Line "Saved: $stamp" $C.green
    Wait-Key
}

function Search-Ideas {
    Show-Page 'Search ideas'
    if (-not (Test-Path -LiteralPath $IdeaFile)) { Say-Line 'No ideas saved yet.'; Wait-Key; return }
    $words = @((Ask 'Search for? (Enter = show the newest 15)') -split '\s+' | Where-Object { $_ })
    $all = @([IO.File]::ReadAllLines($IdeaFile) | Where-Object { $_ -match '^- \*\*' })
    [array]::Reverse($all)
    $hits = @($all | Where-Object {
        $line = $_
        -not ($words | Where-Object { $line.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -lt 0 })
    })
    $shown = if ($words) { $hits } else { @($hits | Select-Object -First 15) }
    Say-Line
    foreach ($line in $shown) {
        $null = $line -match '^- \*\*(.+?)\*\* ?(.*)$'
        $when = $Matches[1]; $body = $Matches[2]
        if ($words) {
            $any = ($words | ForEach-Object { [regex]::Escape($_) }) -join '|'
            $body = [regex]::Replace($body, $any, { param($m) "$($C.highlight)$($m.Value)$($C.text)" }, 'IgnoreCase')
        }
        Out-Raw "  $($C.accent)$when$($C.text)  $body`r`n"
    }
    Say-Line
    Say-Line "$(@($shown).Count) shown, $($all.Count) saved in total." $C.dim
    Wait-Key
}

function Show-Check {
    Show-Page 'System check'
    foreach ($name in $Apps.Keys) {
        if (Test-Path -LiteralPath $Apps[$name]) { Say-Line "OK       $name" $C.green } else { Say-Line "MISSING  $name (run KIT\Setup.bat)" $C.red }
    }
    foreach ($a in @(Get-Agents)) {
        if (Test-Agent $a) { Say-Line "OK       $($a.name)" $C.green } else { Say-Line "-        $($a.name) (optional, download it in Settings)" $C.dim }
    }
    $signed = @(Get-Agents | Where-Object { Get-LoginFiles $_ } | ForEach-Object { $_.name }) -join ', '
    if (-not $signed) { $signed = 'none' }
    $hasVault = if (Test-Path -LiteralPath $Vault) { 'created' } else { 'not created yet' }
    $net = if ([Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) { 'network connected' } else { 'no network (the AI agents need internet)' }
    Say-Line
    Say-Line "Running from:         $Kit"
    Say-Line "Agent logins saved:   $signed"
    Say-Line "Vault:                $hasVault"
    Say-Line "Internet:             $net"
    Say-Line
    Say-Line 'What stays on this PC after you remove the stick' $C.highlight
    Say-Line '- Windows records that this USB stick was plugged in and which programs ran.'
    Say-Line '- Files you save, download or let an agent change on this PC.'
    Say-Line '- Your claude.ai sign-in, if you signed in using this PC''s own browser.'
    Say-Line '- A few small leftovers from the apps. README.md has the full list.'
    Wait-Key
}

. (Join-Path $PSScriptRoot 'gadgets.ps1')
. (Join-Path $PSScriptRoot 'tools.ps1')

# ---------------------------------------------------------------- main menu
$Menu = @(
    @{ key = '1'; name = 'AI AGENT';     info = 'Find, explain or do things on this PC'; run = { Start-Agent } },
    @{ key = '2'; name = 'BROWSER';      info = 'Firefox with your own profile';         run = { Start-Browser }; stay = $true },
    @{ key = '3'; name = 'VAULT';        info = 'Passwords and API keys';                run = { Start-Vault }; stay = $true },
    @{ key = '4'; name = 'PYTHON';       info = 'Run your scripts';                      run = { Start-Python } },
    @{ key = '5'; name = 'NEW IDEA';     info = 'Save a thought with date and time';     run = { Add-Idea } },
    @{ key = '6'; name = 'SEARCH IDEAS'; info = 'Find an old idea';                      run = { Search-Ideas } },
    @{ key = '7'; name = 'SYSTEM CHECK'; info = 'What works, and what stays on this PC'; run = { Show-Check } },
    @{ key = '8'; name = 'SETTINGS';     info = 'Agent, access, look and sound';         run = { Show-Settings } },
    @{ key = '9'; name = 'THEMES';       info = 'Change the look and the opening';       run = { Show-Themes } },
    @{ key = '0'; name = 'SHUT DOWN';    info = 'Close the menu';                        run = $null }
)

# PC readings come from a second thread, so slow queries never stall the animation.
$Stats = [hashtable]::Synchronized(@{ cpu = $null; mem = $null; usb = $null; power = $null; run = $true; pause = $false })
$Probe = [PowerShell]::Create().AddScript({
    param($s, $drive)
    while ($s.run) {
        if (-not $s.pause) {
            try { $s.cpu = [int](Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average } catch { }
            try { $o = Get-CimInstance Win32_OperatingSystem; $s.mem = [int](100 - 100 * $o.FreePhysicalMemory / $o.TotalVisibleMemorySize) } catch { }
            try { $d = New-Object IO.DriveInfo $drive; $s.usb = [int](100 - 100 * $d.AvailableFreeSpace / $d.TotalSize) } catch { }
            try { $s.power = (Get-CimInstance Win32_Battery | Select-Object -First 1).EstimatedChargeRemaining } catch { }
        }
        Start-Sleep -Milliseconds 1500
    }
}).AddArgument($Stats).AddArgument($Drive)

$script:Note = $null
function Show-Note($title, $text) { $script:Note = @{ title = $title; text = $text; until = [DateTime]::Now.AddSeconds(8) } }

function Get-ItemLine($i, $selected) {
    $m = $Menu[$i]
    $r = At (11 + $i) 50
    if ($i -eq $selected) { "$r$($C.bar)$($C.highlight)$Arrow $($m.key)  $($C.white)$($m.name.PadRight(15))$($C.accent)$($m.info.PadRight(45))$($C.black)" }
    else { "$r$($C.black)  $($C.accent)$($m.key)  $($C.text)$($m.name.PadRight(15))$($C.dim)$($m.info.PadRight(45))" }
}

function Get-Gauge($row, $label, $value) {
    if ($null -eq $value) { return "$(At $row 50)$($C.dim)$label $($Shade * 30)  --  " }
    $value = [Math]::Max(0, [Math]::Min(100, [int]$value)); $full = [int]($value * 0.3)
    $colour = if ($value -ge 90 -and $label -notlike 'POWER*') { $C.highlight } else { $C.accent }
    "$(At $row 50)$($C.dim)$label $colour$($Block * $full)$($C.dim)$($Shade * (30 - $full)) $($C.text)$("$value%".PadLeft(4))"
}

function Get-Telemetry($tick) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append("$(At 1 100)$($C.dim)$([DateTime]::Now.ToString('dd MMM  HH:mm:ss').PadLeft(18))")
    [void]$sb.Append((Get-Gauge 23 'CPU LOAD ' $Stats.cpu)).Append((Get-Gauge 24 'MEMORY   ' $Stats.mem))
    [void]$sb.Append((Get-Gauge 25 'USB USED ' $Stats.usb))
    if ($null -ne $Stats.power) { [void]$sb.Append((Get-Gauge 26 'POWER    ' $Stats.power)) }
    if ($script:Note -and [DateTime]::Now -lt $script:Note.until) {
        [void]$sb.Append("$(At 24 3)$($C.highlight)$($script:Note.title.PadRight(44))$(At 25 3)$($C.text)$($script:Note.text.PadRight(46).Substring(0, 46))")
    } else {
        $script:Note = $null
        [void]$sb.Append("$(At 24 3)$($C.green)$($T.status.PadRight(44))")
        $wave = -join (0..39 | ForEach-Object {
            $v = 1.5 + [Math]::Sin($tick * 0.5 + $_ * 0.45) + 0.8 * [Math]::Sin($tick * 0.83 - $_ * 0.9)
            [char](0x2591, 0x2592, 0x2593, 0x2588)[[int][Math]::Max(0, [Math]::Min(3, $v))]
        })
        [void]$sb.Append("$(At 25 3)$($C.dim)$wave      ")
    }
    $sb.ToString()
}

function Show-Frame($selected, $reveal) {
    Out-Raw "$(At 1 3)$($C.dim)$($T.header)  $($HLine * 3)  RUNNING FROM $Drive\"
    Show-Decode 9 50 $T.tagline $C.highlight
    Out-Raw "$(At 10 50)$($C.dim)$($HLine * 66)$(At 21 50)$($C.dim)$($HLine * 66)$(At 22 50)$($C.dim)THIS PC: $env:COMPUTERNAME"
    for ($i = 0; $i -lt $Menu.Count; $i++) {
        Out-Raw (Get-ItemLine $i $selected)
        if ($reveal -and $Set.animations) { Start-Sleep -Milliseconds 35 }
    }
    Out-Raw "$(Get-MissionLines)$(At 27 50)$($C.accent)$ExtrasHint$(At 28 50)$($C.dim)Press a number or letter, or use the arrow keys and Enter"
}

$script:EscAt = $null
function Test-SecondEsc {
    # On the main menu, Esc shuts down only when it is pressed twice within three seconds.
    $second = $script:EscAt -and ([DateTime]::Now - $script:EscAt).TotalSeconds -lt 3
    $script:EscAt = [DateTime]::Now
    $second
}

function Read-CompactMenu {
    # Plain list for windows too small for the full display.
    Show-Page 'My USB Kit'
    foreach ($m in $Menu + $Extras) { Say-Line "$($m.key)  $($m.name.PadRight(14)) $($m.info)" }
    Say-Line
    Say-Line 'Make this window bigger to see the full display.' $C.dim
    while ($true) {
        try { $pick = Ask 'Choose a number or letter' }
        catch [KitBack] {
            if (Test-SecondEsc) { return $Menu.Count - 1 }      # the last row is SHUT DOWN
            Say-Line 'Press Esc again to shut down.' $C.highlight; continue
        }
        for ($i = 0; $i -lt $Menu.Count; $i++) { if ($Menu[$i].key -eq $pick) { return $i } }
        for ($i = 0; $i -lt $Extras.Count; $i++) { if ($Extras[$i].key -eq $pick) { return 100 + $i } }
    }
}

function Read-Menu($selected, $reveal) {
    Update-Watch
    if (-not (Test-Window)) { return (Read-CompactMenu) }
    $art = Get-ThemeArt
    $problem = if ($T.problem) { $T.problem } else { $art.problem }
    if ($problem) { Show-Note 'THIS THEME NEEDS FIXING' $problem }
    if (-not $reveal) { Clear-All }
    Out-Raw "$E[?25l$(Get-CoreFrame $art 0)$($art.title.still)"
    Show-Frame $selected $reveal
    Clear-Keys
    $tick = 0
    $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0
    while ($true) {
        if ($Set.animations) {
            # 2026 = draw the whole frame at once, where the terminal supports it.
            $out = "$E[?2026h$(Get-CoreFrame $art $tick)$($art.title.frames[$tick % $art.title.frames.Count])"
            if ($tick % 4 -eq 0) { $out += Get-Telemetry ($tick / 4) }
            Out-Raw "$out$E[?2026l"
        } elseif ($tick % 20 -eq 0) { Out-Raw (Get-Telemetry 0) }
        $tick++
        while ([Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            $was = $selected
            switch ($key.Key) {
                'UpArrow'   { $selected = ($selected + $Menu.Count - 1) % $Menu.Count }
                'DownArrow' { $selected = ($selected + 1) % $Menu.Count }
                'Enter'     { return $selected }
                'Escape'    {
                    if (Test-SecondEsc) { return $Menu.Count - 1 }
                    Show-Note 'PRESS ESC AGAIN TO SHUT DOWN' 'Or carry on with any other key.'
                }
            }
            for ($i = 0; $i -lt $Menu.Count; $i++) {
                if ($Menu[$i].key -eq "$($key.KeyChar)") { Out-Raw "$(Get-ItemLine $was -1)$(Get-ItemLine $i $i)"; return $i }
            }
            for ($i = 0; $i -lt $Extras.Count; $i++) { if ($Extras[$i].key -eq "$($key.KeyChar)") { return 100 + $i } }   # 100 and up = a letter tool
            if ($was -ne $selected) { Out-Raw "$(Get-ItemLine $was $selected)$(Get-ItemLine $selected $selected)"; Play 'move' }
        }
        if ($art.size -ne "$([Console]::WindowWidth)x$([Console]::WindowHeight)") { return -1 }
        $next += 50
        $wait = $next - $clock.ElapsedMilliseconds
        if ($wait -gt 0) { Start-Sleep -Milliseconds $wait } else { $next = $clock.ElapsedMilliseconds }
    }
}

function Get-CoreFrame($art, $tick) {
    # Frames are converted the first time they are shown, so nothing has to wait for it.
    $i = [int][Math]::Floor($tick / $art.hold) % $art.core.Count
    if ($Set.transparent -and $art.core[$i].Contains("$E[48;2;0;0;0m")) { $art.core[$i] = Remove-Black $art.core[$i] }
    $art.core[$i]
}

function Show-Engage($i) {
    # Short burst between choosing an option and opening it.
    Play 'launch'
    if (-not $Set.animations -or -not (Test-Window)) { return }
    $art = Get-ThemeArt
    for ($n = 0; $n -lt 14; $n++) {
        $flash = if ($n % 2) { "$($C.black)$($C.highlight)" } else { $C.flash }
        $m = $Menu[$i]
        Out-Raw "$(Get-CoreFrame $art ($n * 5))$(At (11 + $i) 50)$flash$Arrow $($m.key)  $($m.name.PadRight(15))$('ACCESS GRANTED'.PadRight(45))$($C.black)"
        Start-Sleep -Milliseconds 28
    }
}

# ---------------------------------------------------------------- theme picker
function Show-Themes {
    $ids = @(Get-ThemeIds)
    if (-not $ids) { throw "No themes were found in $Themes" }
    if (-not (Test-Window)) {
        Show-Page 'Themes'
        for ($i = 0; $i -lt $ids.Count; $i++) { Say-Line "$($i + 1)  $($ids[$i])" }
        $n = 0
        if ([int]::TryParse((Ask 'Which one? (Esc = back)'), [ref]$n) -and $n -ge 1 -and $n -le $ids.Count) {
            $problem = Use-Theme $ids[$n - 1]
            if ($problem) { Say-Line $problem $C.red; [void](Use-Theme $Set.theme); Wait-Key; return }
            $Set.theme = $ids[$n - 1]; Save-Settings
        }
        return
    }
    # Each row shows the theme in its own accent colour.
    $list = @(foreach ($id in $ids) { try { Read-Theme $id } catch { @{ id = $id; name = $id; about = $_.Exception.Message; author = ''; rgb = @{ accent = @(255, 80, 80) } } } })
    $at = [Math]::Max(0, [array]::IndexOf($ids, $Set.theme))
    $rows = 11; $tick = 0; $draw = $true
    $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0
    Clear-Keys
    while ($true) {
        if ($draw) {
            $problem = Use-Theme $ids[$at]
            if (-not (Test-Window)) { [void](Use-Theme $Set.theme); return }
            $art = Get-ThemeArt
            if (-not $problem) { $problem = $art.problem }
            Clear-All
            $out = "$E[?25l$(Get-CoreFrame $art 0)$($art.title.still)$(At 1 3)$($C.dim)$($T.header)  $($HLine * 3)  THEMES"
            $out += "$(At 9 50)$($C.highlight)CHOOSE A LOOK$(At 10 50)$($C.dim)$($HLine * 66)"
            $first = [Math]::Max(0, [Math]::Min($at - 5, $list.Count - $rows))
            for ($i = $first; $i -lt [Math]::Min($list.Count, $first + $rows); $i++) {
                $t2 = $list[$i]
                $paint = "$E[38;2;$($t2.rgb.accent -join ';')m"
                $mark = if ($t2.id -eq $Set.theme) { 'IN USE' } else { '' }
                $back = if ($i -eq $at) { "$($C.bar)$($C.highlight)$Arrow " } else { "$($C.black)  " }
                $about = "$($t2.about)".PadRight(42).Substring(0, 41) + ' '
                $out += "$(At (11 + $i - $first) 50)$back$paint$($Block * 2) $($C.white)$("$($t2.name)".PadRight(14).Substring(0, 14)) $($C.text)$about$($C.highlight)$($mark.PadLeft(6))$($C.black)"
            }
            $out += "$(At 22 50)$($C.dim)$($HLine * 66)$(At 24 3)$($C.green)$($T.status)"
            if ($problem) {
                $problem = $problem.PadRight(66).Substring(0, 66)
                $out += "$(At 23 50)$($C.red)This theme needs fixing:$(At 24 50)$($C.text)$problem"
            } else { $out += "$(At 23 50)$($C.dim)Folder: $($C.text)KIT\themes\$($T.id)$(if ($T.author) { "$($C.dim)   by $($C.text)$($T.author)" })" }
            $out += "$(At 26 50)$($C.dim)Up/Down to look, Enter to use it, P to play its opening, Esc to go back"
            $out += "$(At 27 50)$($C.dim)Make your own: open KIT\themes\README.md"
            Out-Raw $out
            $draw = $false; $tick = 0; $next = $clock.ElapsedMilliseconds
        }
        if ($Set.animations) { Out-Raw "$E[?2026h$(Get-CoreFrame $art $tick)$($art.title.frames[$tick % $art.title.frames.Count])$E[?2026l" }
        $tick++
        while (-not $draw -and [Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            if ($key.Key -eq 'UpArrow') { $at = ($at + $ids.Count - 1) % $ids.Count; $draw = $true; Play 'move' }
            elseif ($key.Key -eq 'DownArrow') { $at = ($at + 1) % $ids.Count; $draw = $true; Play 'move' }
            elseif ($key.Key -eq 'P') { Show-Opening; $draw = $true }
            elseif ($key.Key -eq 'Escape' -or $key.KeyChar -eq '0') { [void](Use-Theme $Set.theme); return }
            elseif ($key.Key -eq 'Enter' -and -not $problem) {
                $Set.theme = $ids[$at]; Save-Settings
                Show-Opening
                Say $T.hello
                return
            }
        }
        if ($art.size -ne "$([Console]::WindowWidth)x$([Console]::WindowHeight)") { $draw = $true }
        $next += 50
        $wait = $next - $clock.ElapsedMilliseconds
        if ($wait -gt 0) { Start-Sleep -Milliseconds $wait } else { $next = $clock.ElapsedMilliseconds }
    }
}

# ---------------------------------------------------------------- start
if ($Set.theme -notin @(Get-ThemeIds)) { $Set.theme = 'reactor' }
[void](Use-Theme $Set.theme)
$oldOut = [Console]::OutputEncoding
$oldTitle = $Host.UI.RawUI.WindowTitle
$exit = 0
try {
    [Console]::OutputEncoding = $Utf8
    $Host.UI.RawUI.WindowTitle = 'My USB Kit'
    New-Item -ItemType Directory -Force $Tmp, $Scripts, (Split-Path $Vault), (Split-Path $IdeaFile) | Out-Null
    if (-not $Set.staySignedIn) { Remove-AllLogins }    # in case the window was closed last time
    $Probe.Runspace.ThreadOptions = 'ReuseThread'
    [void]$Probe.BeginInvoke()

    Clear-All
    Out-Raw "$E[?25l"
    $reveal = $false
    if ($Set.animations -and (Test-Window)) {
        Show-Opening
        Clear-All
        $reveal = $true
    }
    $hour = (Get-Date).Hour
    $part = if ($hour -lt 12) { 'Good morning' } elseif ($hour -lt 18) { 'Good afternoon' } else { 'Good evening' }
    Say "$part. $($T.hello) $(Get-StartupLine)"

    $selected = 0
    while ($true) {
        $pick = Read-Menu $selected $reveal
        $reveal = $false
        if ($pick -lt 0) { continue }
        if ($pick -ge 100) { $item = $Extras[$pick - 100] } else { $selected = $pick; $item = $Menu[$pick] }
        if (-not $item.run) { break }
        $Stats.pause = $true
        try { if ($pick -ge 100) { Play 'launch' } else { Show-Engage $pick }; & $item.run }
        catch [KitBack] { }      # Esc was pressed at a question
        catch {
            Show-Page 'Something went wrong'
            Say-Line $_.Exception.Message $C.red
            Say-Line 'Nothing else is affected. You can carry on using the menu.'
            Wait-Key
        }
        $Stats.pause = $false
        $Host.UI.RawUI.WindowTitle = 'My USB Kit'
    }

    if (-not $Set.staySignedIn) { Remove-AllLogins }
    Say $T.goodbye
    Show-Closing
    Clear-All
    Out-Raw "`r`n  $($C.accent)Goodbye.$($C.text) Close Firefox and KeePassXC, then use Eject in Windows before you remove the stick.`r`n"
    Start-Sleep -Seconds 3
}
catch {
    $exit = 1
    Out-Raw "$E[0m`r`n  The menu had to stop: $($_.Exception.Message)`r`n"
}
finally {
    $Stats.run = $false
    Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue
    Out-Raw "$E[0m$E[?25h"
    [Console]::OutputEncoding = $oldOut
    $Host.UI.RawUI.WindowTitle = $oldTitle
}
exit $exit
