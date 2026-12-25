# The colour drop-down: ready colours, and your own by its code, like #8A2BE2. look.ps1 loads this file.
# Settings, Themes and Background all open it. The page behind it takes each colour while you move.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# ---------------------------------------------------------------- your own colours
function Get-TintCode($rgb) {
    # Hue, plus 1000 for every step it is paler than a full colour. [KitTint]::Paint reads both.
    $most = ($rgb | Measure-Object -Maximum).Maximum; $gap = $most - ($rgb | Measure-Object -Minimum).Minimum
    if ($most -lt 1 -or $gap -lt 1) { return 10195 }
    $r, $g, $b = $rgb
    $h = if ($most -eq $r) { ($g - $b) / $gap } elseif ($most -eq $g) { 2 + ($b - $r) / $gap } else { 4 + ($r - $g) / $gap }
    [int][Math]::Min(10, [Math]::Round(10 - 10 * $gap / $most)) * 1000 + [int][Math]::Floor(($h * 60 + 360) % 360)
}
function Add-Tint($hex) {
    # Makes a code like #8A2BE2 one of the colours. False when it is not a colour.
    if ("$hex" -notmatch '^#[0-9A-Fa-f]{6}$') { return $false }
    if (-not $Tints.Contains("$hex")) { $Tints["$hex".ToUpperInvariant()] = Get-TintCode (Get-Rgb $hex) }
    $true
}
function Get-OwnColours { @("$($Set.ownColours)".Split(',') | Where-Object { Add-Tint $_ } | ForEach-Object { $_.ToUpperInvariant() }) }
function Save-OwnColour($hex, [switch]$Forget) {
    # The last nine are remembered.
    $all = @(Get-OwnColours | Where-Object { $_ -ne $hex }); if (-not $Forget) { $all += $hex.ToUpperInvariant() }
    foreach ($k in @(Get-OwnColours) + $hex) { if ($k -notin @($all | Select-Object -Last 9)) { $Tints.Remove($k) } }
    $Set.ownColours = @($all | Select-Object -Last 9) -join ','
    [void](Get-OwnColours); Save-Settings
}
function Get-Swatch($name, $t) {
    if ($name -eq 'theme') { return , (Get-Rgb $t.ownAccent) }
    if ($t.whole) { Start-Tint; return , (Get-Readable $(if ($name -like '#*') { Get-Rgb $name } else { $m = Get-Rgb $t.ownAccent; [KitTint]::Paint($m[0], $m[1], $m[2], $Tints[$name], (Get-Hue $m)) }) $t.ground) }
    if ($name -like '#*') { return , (Get-Rgb $name) }
    Start-Tint
    , [KitTint]::Paint(120, 200, 230, $Tints[$name], 195)
}

# ---------------------------------------------------------------- the box
function Get-CorePreview($tick) {
    # The moving core on the right of a page with room for it, so you see the colour on it.
    $w = [Console]::WindowWidth
    if ($w -lt 118 -or [Console]::WindowHeight -lt 27) { return '' }
    $row = $script:Row0; $col = $script:Col0
    $script:Row0 = 3; $script:Col0 = $w - 44
    try { Get-CoreFrame (Get-ThemeArt) $tick } finally { $script:Row0 = $row; $script:Col0 = $col }
}
function Get-ColourBox($top, $left, $names, $at, $typed) {
    $back = if ($T.whole) { $C.bar } else { "$E[48;2;14;14;20m" }; $edge = "$back$($C.dim)"; $wide = 44; $side = [string][char]0x2502
    $line = { param($s, $n) "$E[$($script:BoxRow);${left}H$edge$side$back$s$back$(' ' * [Math]::Max(0, $wide - $n))$edge$side"; $script:BoxRow++ }
    $chosen = if ($T.whole) { $C.black } else { $C.bar }      # the bar behind the one you are on
    $script:BoxRow = $top + 1
    $title = " COLOUR FOR $("$($T.name)".ToUpper()) "
    $out = "$E[$top;${left}H$edge$([char]0x250C)$HLine$($C.accent)$title$edge$($HLine * ($wide - 1 - $title.Length))$([char]0x2510)"
    for ($i = 0; $i -lt $names.Count - 1; $i += 3) {
        $s = ''; $n = 0
        for ($k = $i; $k -lt [Math]::Min($i + 3, $names.Count - 1); $k++) {
            $label = if ($names[$k] -eq 'theme') { 'Its own' } else { Format-Colour $names[$k] }
            $on = $k -eq $at
            $s += "$(if ($on) { "$chosen$($C.highlight)$Arrow" } else { "$back " })$E[38;2;$((Get-Swatch $names[$k] $T) -join ';')m$($Block * 3)$(if ($on) { $C.white } else { $C.text }) $($label.PadRight(9))$back"; $n += 14
        }
        $out += & $line $s $n
    }
    $on = $at -eq $names.Count - 1
    if ($null -ne $typed) {
        $full = $typed.Length -eq 6
        $s = " $($C.white)Code: #$typed$($C.dim)$('_' * (6 - $typed.Length))"; $n = 14
        if ($full) { $s += "  $E[38;2;$((Get-Rgb "#$typed") -join ';')m$($Block * 6)"; $n += 8 }
        $out += & $line $s $n
        $tip = if ($full -and $T.whole) { if ((Get-Readable (Get-Rgb "#$typed") $T.ground)[0] -ne (Get-Rgb "#$typed")[0]) { 'Hard to read here, so it gets a bit darker.' } else { '' } } elseif ($full -and [KitTint]::Lift((Get-Rgb "#$typed"), 130)[0] -ne (Get-Rgb "#$typed")[0]) { 'Dark: words get a lighter shade of it.' } elseif ($full) { '' } else { 'Six letters or numbers, like 8A2BE2.' }
        $keys = 'Enter = use it   Esc = back'
    } else {
        $s = "$(if ($on) { "$chosen$($C.highlight)$Arrow$($C.white)" } else { "$back $($C.text)" })+ Your own colour, by its code".PadRight(1); $out += & $line $s 31
        $tip = if ($names[$at] -like '#*') { 'Yours. Delete = forget it.' } else { '' }
        $keys = 'Arrows = look   Enter = keep   Esc = back'
    }
    $out += & $line " $($C.dim)$tip" (1 + $tip.Length)
    $out += & $line " $($C.dim)$keys" (1 + $keys.Length)
    "$out$E[$($script:BoxRow);${left}H$edge$([char]0x2514)$($HLine * $wide)$([char]0x2518)$($C.black)"
}

function Read-ColourPick($Top, $Left, [scriptblock]$Behind, [scriptblock]$Tick) {
    # Behind and Tick return what to print: the whole page in the colour of the moment, and one step of what moves on it.
    # Enter keeps the colour for this theme and returns $true. Esc, or another window size, puts the old one back.
    $id = $T.id; $tried = $script:TryColour[$id]; $was = Get-Colour $id; $kept = $false
    $look = { param($name) $script:TryColour[$id] = $name; [void](Use-Theme $id) }
    Start-Tint
    $names = @(Get-ColourChoices $T) + '+'; $spot = [Math]::Max(0, [array]::IndexOf($names, $was)); $now = $was
    $typed = $null; $draw = $true; $size = Get-Size; $n = 0; $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0
    try {
        while ($size -eq (Get-Size)) {
            if ($draw) {
                $draw = $false
                $row = [Math]::Max(1, [Math]::Min($Top, [Console]::WindowHeight - [Math]::Ceiling(($names.Count - 1) / 3) - 5)); $col = [Math]::Max(1, [Math]::Min($Left, [Console]::WindowWidth - 47))
                Out-Raw "$E[?2026h$E[?25l$(-join (& $Behind))$(-join (Get-ColourBox $row $col $names $spot $typed))$E[?2026l"
            }
            if ($Set.animations) { $n++; Out-Raw "$E[?2026h$(-join (& $Tick $n))$E[?2026l" }
            while (-not $draw -and [Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true); $draw = $true; $last = $names.Count - 1; $old = $spot
                if ($null -ne $typed) {
                    switch ("$($key.Key)") {
                        'Escape' { $typed = $null; & $look $now }
                        'Backspace' { if ($typed) { $typed = $typed.Substring(0, $typed.Length - 1) } }
                        'Enter' {
                            if ($typed.Length -eq 3) { $typed = -join ($typed.ToCharArray() | ForEach-Object { "$_$_" }) }      # the short way to write it
                            if ($typed.Length -eq 6) { Save-OwnColour "#$typed"; & $look "#$typed"; $kept = $true; return $true }
                        }
                        default {
                            $new = "$($key.KeyChar)"
                            if ($key.Key -eq 'V' -and $key.Modifiers -band [ConsoleModifiers]::Control) { try { Add-Type -AssemblyName System.Windows.Forms; $new = [Windows.Forms.Clipboard]::GetText(); $typed = '' } catch { $new = '' } }
                            $typed += ($new -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
                            $typed = $typed.Substring(0, [Math]::Min(6, $typed.Length))
                        }
                    }
                    if ($typed.Length -eq 6) { [void](Add-Tint "#$typed"); & $look "#$typed" }
                    continue
                }
                switch ("$($key.Key)") {
                    'LeftArrow'  { $spot = ($spot + $last) % ($last + 1) }
                    'RightArrow' { $spot = ($spot + 1) % ($last + 1) }
                    'UpArrow'    { $spot = if ($spot -eq $last) { $last - 1 } elseif ($spot -ge 3) { $spot - 3 } else { $last } }
                    'DownArrow'  { $spot = if ($spot -eq $last) { 0 } elseif ($spot + 3 -lt $last) { $spot + 3 } elseif ([Math]::Floor($spot / 3) -lt [Math]::Floor(($last - 1) / 3)) { $last - 1 } else { $last } }
                    'Escape'     { return $false }
                    'Enter'      { if ($spot -eq $last) { $typed = '' } else { $kept = $true; return $true } }
                    'Delete'     {
                        if ($names[$spot] -notlike '#*') { continue }
                        Save-OwnColour $names[$spot] -Forget
                        $spot = 0; & $look 'theme'; $names = @(Get-ColourChoices $T) + '+'; $now = 'theme'
                    }
                    default      { if ($key.KeyChar -eq '0') { return $false }; if ($key.KeyChar -in '+', '#') { $spot = $last; $typed = '' } }
                }
                if ($old -ne $spot -and $spot -lt $names.Count - 1) { $now = $names[$spot]; & $look $now; Play 'change' }
            }
            $next += 50; $wait = $next - $clock.ElapsedMilliseconds
            if ($wait -gt 0) { Start-Sleep -Milliseconds $wait } else { $next = $clock.ElapsedMilliseconds }
        }
        return $false
    } finally {
        if ($kept) { if ($script:TryColour[$id]) { Set-Colour $id $script:TryColour[$id] }; $script:TryColour.Remove($id); Save-Settings }
        elseif ($null -ne $tried) { $script:TryColour[$id] = $tried } else { $script:TryColour.Remove($id) }
        [void](Use-Theme $id)
    }
}
