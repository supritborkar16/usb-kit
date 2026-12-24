# Typing, colours, the name on the front, and the core that reacts to this PC. menu.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# ---------------------------------------------------------------- typing, with one rule: Esc goes back
class KitBack : Exception { KitBack() : base('back') { } }
function Exit-Back { throw [KitBack]::new() }

function Read-Text([switch]$Hidden, [string]$Start = '') {
    # A line editor. Esc goes back from anywhere. ReadLine cannot do that.
    if ([Console]::IsInputRedirected) { return $Host.UI.ReadLine() }
    $text = [Text.StringBuilder]::new($Start); $at = $Start.Length      # $Start = text that is already there to change
    $left = [Console]::CursorLeft; $top = [Console]::CursorTop; $wide = [Console]::BufferWidth
    [Console]::CursorVisible = $true
    Exit-Jump
    if ($Start) { Out-Raw $Start; $over = $top + [Math]::Floor(($left + $at) / $wide) - ([Console]::BufferHeight - 1); if ($over -gt 0) { $top -= $over } }
    while ($true) {
        $key = [Console]::ReadKey($true); $redraw = $true
        if (Test-PaletteKey $key) { Open-Palette; continue }
        switch ($key.Key) {
            'Escape' { Out-Raw "`r`n"; Exit-Back }
            'Enter' {
                [Console]::SetCursorPosition(($left + $text.Length) % $wide, [Math]::Min([Console]::BufferHeight - 1, $top + [Math]::Floor(($left + $text.Length) / $wide)))
                Out-Raw "`r`n"; return $text.ToString()
            }
            'Backspace' { if ($at) { $at--; [void]$text.Remove($at, 1) } }
            'Delete' { if ($at -lt $text.Length) { [void]$text.Remove($at, 1) } }
            'LeftArrow' { if ($at) { $at-- } }
            'RightArrow' { if ($at -lt $text.Length) { $at++ } }
            'Home' { $at = 0 }
            'End' { $at = $text.Length }
            default {
                if ($key.Key -eq 'V' -and $key.Modifiers -band [ConsoleModifiers]::Control) {
                    try { Add-Type -AssemblyName System.Windows.Forms; $paste = [Windows.Forms.Clipboard]::GetText() -replace '[\x00-\x1f\x7f]+', ' ' } catch { $paste = '' }
                    [void]$text.Insert($at, $paste); $at += $paste.Length
                }
                elseif ([int]$key.KeyChar -ge 32 -and [int]$key.KeyChar -ne 127) { [void]$text.Insert($at, $key.KeyChar); $at++ }
                else { $redraw = $false }
            }
        }
        # Pasted text arrives as many keys, so draw once at the end of it.
        if (-not $redraw -or [Console]::KeyAvailable) { continue }
        $show = if ($Hidden) { '*' * $text.Length } else { $text.ToString() }
        [Console]::SetCursorPosition($left, $top)
        Out-Raw "$show$E[J"
        # The window scrolls when the text runs past the last line, so the start moves up.
        $over = $top + [Math]::Floor(($left + $show.Length) / $wide) - ([Console]::BufferHeight - 1)
        if ($over -gt 0) { $top -= $over }
        [Console]::SetCursorPosition(($left + $at) % $wide, $top + [Math]::Floor(($left + $at) / $wide))
    }
}

function Read-Pick($Keys) {
    # Waits for one of the given keys. Esc and 0 go back.
    while ($true) {
        $k = [Console]::ReadKey($true)
        if (Test-PaletteKey $k -Slash) { Open-Palette }
        if ($k.Key -eq 'Escape' -or $k.KeyChar -eq '0') { Exit-Back }
        if ($k.Key -eq 'Enter') { if ($Keys -contains 'Enter') { return 'Enter' }; continue }
        $c = "$($k.KeyChar)".ToUpperInvariant()
        if ($c -and $Keys -contains $c) { return $c }
    }
}

# ---------------------------------------------------------------- colours
# A number is a hue. Thousands make it paler: 9195 is almost grey. Your own colours join this list, see colours.ps1.
$Tints = [ordered]@{ theme = $null; blue = 195; indigo = 232; purple = 270; magenta = 298; pink = 320; red = 355; orange = 22; gold = 45; lime = 85; green = 145; teal = 172; silver = 9195 }
$TintCode = @'
using System; using System.Collections.Generic; using System.Text.RegularExpressions;
public static class KitTint {
    static readonly Regex Codes = new Regex(@"([34]8;2;)(\d+);(\d+);(\d+)m", RegexOptions.Compiled);
    static readonly Dictionary<string, string> Seen = new Dictionary<string, string>();
    public static double Hue(int r, int g, int b) {
        double max = Math.Max(r, Math.Max(g, b)), d = max - Math.Min(r, Math.Min(g, b));
        if (d < 1) return 0;
        double h = max == r ? (g - b) / d : max == g ? 2 + (b - r) / d : 4 + (r - g) / d;
        return (h * 60 + 360) % 360;
    }
    static double Away(double h, double main) { double d = ((h - main) % 360 + 540) % 360 - 180; return d; }
    static double Light(double r, double g, double b) { return 0.3 * r + 0.59 * g + 0.11 * b; }
    // Paints a colour in the wanted hue and keeps how light it is, so shapes and text stay as clear as they were.
    // Hues that differ in the original still differ a little. Greys take the colour too.
    public static int[] Paint(int r, int g, int b, int want, int main) {
        double pale = 1 - want / 1000 / 10.0; want %= 1000;
        double max = Math.Max(r, Math.Max(g, b)), min = Math.Min(r, Math.Min(g, b)), sat = max < 1 ? 0 : (max - min) / max;
        double move = max - min < 12 ? 0 : Math.Max(-22, Math.Min(22, Away(Hue(r, g, b), main) * 0.3));
        double h = ((want + move) % 360 + 360) % 360, c = (0.6 + 0.4 * sat) * pale, x = c * (1 - Math.Abs(h / 60 % 2 - 1)), R = 0, G = 0, B = 0;
        if (h < 60) { R = c; G = x; } else if (h < 120) { R = x; G = c; } else if (h < 180) { G = c; B = x; }
        else if (h < 240) { G = x; B = c; } else if (h < 300) { R = x; B = c; } else { R = c; B = x; }
        R = (R + 1 - c) * 255; G = (G + 1 - c) * 255; B = (B + 1 - c) * 255;
        double goal = Light(r, g, b), full = Light(R, G, B);
        if (goal <= full) { double k = goal / full; R *= k; G *= k; B *= k; }
        else { double t = (goal - full) / (255 - full); R += (255 - R) * t; G += (255 - G) * t; B += (255 - B) * t; }
        return new[] { (int)Math.Round(R), (int)Math.Round(G), (int)Math.Round(B) };
    }
    public static int[] Lift(int[] c, double want) {
        double lum = Light(c[0], c[1], c[2]);
        if (lum >= want || lum < 1) return c;
        double t = (want - lum) / (255 - lum);
        return new[] { (int)(c[0] + (255 - c[0]) * t), (int)(c[1] + (255 - c[1]) * t), (int)(c[2] + (255 - c[2]) * t) };
    }
    // The average hue of a drawing. Strong colours count for more.
    public static int ArtHue(string s) {
        double x = 0, y = 0;
        foreach (Match m in Codes.Matches(s)) {
            int r = int.Parse(m.Groups[2].Value), g = int.Parse(m.Groups[3].Value), b = int.Parse(m.Groups[4].Value);
            double d = Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b)), a = Hue(r, g, b) * Math.PI / 180;
            x += d * Math.Cos(a); y += d * Math.Sin(a);
        }
        return (int)((Math.Atan2(y, x) * 180 / Math.PI + 360) % 360);
    }
    // sparks: colours far from the main hue are left alone, like Reactor's orange sparks.
    public static string Frame(string s, int want, int main, bool sparks) {
        string set = want + "," + main + "," + sparks + ",";
        return Codes.Replace(s, m => {
            string key = set + m.Value.Substring(5), c;
            if (!Seen.TryGetValue(key, out c)) {
                int r = int.Parse(m.Groups[2].Value), g = int.Parse(m.Groups[3].Value), b = int.Parse(m.Groups[4].Value);
                bool keep = sparks && Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b)) > 11 && Math.Abs(Away(Hue(r, g, b), main)) > 75;
                var t = keep ? new[] { r, g, b } : Paint(r, g, b, want, main);
                c = t[0] + ";" + t[1] + ";" + t[2] + "m"; Seen[key] = c;
            }
            return m.Groups[1].Value + c;
        });
    }
}
'@
function Start-Tint { if (-not ('KitTint' -as [type])) { Add-Type -TypeDefinition $TintCode } }
function Get-Hue($rgb) { Start-Tint; [int][KitTint]::Hue($rgb[0], $rgb[1], $rgb[2]) }

# Every theme remembers its own colour, in one line of settings.json: "reactor=pink;prism=blue".
$script:TryColour = @{}      # colours being looked at on the Themes page, not kept yet
function Get-Colours {
    $map = @{}
    foreach ($p in "$($Set.colours)".Split(';')) { $id, $name = $p.Split('=', 2); if ($name) { $map[[Uri]::UnescapeDataString($id)] = $name } }
    $map
}
function Get-Colour($id) {
    $name = if ($script:TryColour.ContainsKey("$id")) { $script:TryColour["$id"] } else { (Get-Colours)["$id"] }
    if ($name -and ($Tints.Contains($name) -or (Add-Tint $name))) { $name } else { 'theme' }
}
function Set-Colour($id, $name) {
    $map = Get-Colours
    if ($name -eq 'theme') { $map.Remove("$id") } else { $map["$id"] = $name }
    $Set.colours = @($map.Keys | Sort-Object | ForEach-Object { "$([Uri]::EscapeDataString($_))=$($map[$_])" }) -join ';'
}
function Get-ColourChoices($t) {
    # All the colours, without the one the theme already has.
    [void](Get-OwnColours)
    $own = Get-Rgb $t.ownAccent; $hue = Get-Hue $own; $most = ($own | Measure-Object -Maximum).Maximum
    $soft = $most - ($own | Measure-Object -Minimum).Minimum -lt 0.6 * $most
    @($Tints.Keys | Where-Object {
        $_ -eq 'theme' -or $_ -eq (Get-Colour $t.id) -or $soft -or $Tints[$_] -ge 1000 -or $_ -like '#*' -or [Math]::Abs((($Tints[$_] - $hue) % 360 + 540) % 360 - 180) -gt 12 })
}
function Format-Colour($name) { if ($name -eq 'theme') { 'Its own colours' } else { $name.Substring(0, 1).ToUpper() + $name.Substring(1) } }

function Get-ArtHue($t) {
    # The main hue of a drawn core, from its first frame. Text art takes its colours from theme.json.
    $file = Join-Path $t.dir 'core.gz'
    if ($t.sparks -or -not (Test-Path -LiteralPath $file)) { return $t.ownHue }
    $reader = New-Object IO.StreamReader (New-Object IO.Compression.GZipStream ([IO.File]::OpenRead($file)), ([IO.Compression.CompressionMode]::Decompress)), $Utf8
    try {
        $sb = New-Object Text.StringBuilder
        while ($null -ne ($line = $reader.ReadLine()) -and $line -ne 'F') { [void]$sb.Append($line) }
        [KitTint]::ArtHue($sb.ToString())
    } catch { $t.ownHue } finally { $reader.Close() }
}

function Get-Light($rgb) {
    # How light the eye finds a colour, 0 to 1. The WCAG way.
    $v = foreach ($n in $rgb) { $k = $n / 255; if ($k -le 0.03928) { $k / 12.92 } else { [Math]::Pow(($k + 0.055) / 1.055, 2.4) } }
    0.2126 * $v[0] + 0.7152 * $v[1] + 0.0722 * $v[2]
}
function Get-Readable($rgb, $ground, $want = 4.5) {
    # Moves a colour to black on a light ground, or to white on a dark one, until you can read it there.
    $g = Get-Light $ground; $end = if ($g -gt 0.4) { 0 } else { 255 }; $c = @($rgb)
    for ($k = 0; $k -le 20; $k++) {
        $l = Get-Light $c; if (([Math]::Max($l, $g) + 0.05) / ([Math]::Min($l, $g) + 0.05) -ge $want) { break }
        $c = @($rgb | ForEach-Object { [int]($_ + ($end - $_) * $k / 20) })
    }
    , [int[]]$c
}
$script:Tones = @{}
function Get-Tone($code) {
    # For a page with a colour of its own, such as "38;2;255;209;102": the same colour, or one you can read on the ground of a whole theme.
    if (-not $script:T.whole) { return $code }
    $key = "$($script:T.id)$code"
    if (-not $script:Tones[$key]) { $script:Tones[$key] = [regex]::Replace("$code", '(38;2;)(\d+);(\d+);(\d+)', { param($m) $m.Groups[1].Value + ((Get-Readable @([int]$m.Groups[2].Value, [int]$m.Groups[3].Value, [int]$m.Groups[4].Value) $script:T.ground 4.5) -join ';') }) }
    $script:Tones[$key]
}

function Set-ThemeTint($t) {
    # Recolours a theme in place. The highlight colour stays, because it marks what needs attention.
    $t.hue = $null
    $name = Get-Colour $t.id
    if ($name -eq 'theme') { return }
    Start-Tint
    $t.ownHue = Get-Hue $t.rgb.accent
    $want = $Tints[$name]
    $t.hue = $want
    $t.artHue = Get-ArtHue $t
    foreach ($k in 'accent', 'text', 'dim', 'selected') { $t.rgb[$k] = [KitTint]::Paint($t.rgb[$k][0], $t.rgb[$k][1], $t.rgb[$k][2], $want, $t.ownHue) }
    if ($name -like '#*') { $t.rgb.accent = [int[]](Get-Rgb $name) }      # exactly the colour you asked for
    $t.rgb.accent = [KitTint]::Lift($t.rgb.accent, 130); $t.rgb.dim = [KitTint]::Lift($t.rgb.dim, 118)
    $t.rgb.selected = @($t.rgb.selected | ForEach-Object { [int]($_ * 0.6) })      # reds and pinks need a darker bar behind the words
    foreach ($k in 'title', 'art') { $t[$k] = @($t[$k] | ForEach-Object { , [KitTint]::Paint($_[0], $_[1], $_[2], $want, $t.ownHue) }) }
}
. (Join-Path $PSScriptRoot 'colours.ps1')
function Get-Painted([string]$frame) { if ($null -eq $T.hue) { $frame } else { [KitTint]::Frame($frame, $T.hue, $T.artHue, $T.sparks) } }

# ---------------------------------------------------------------- the name on the front
$Letters = $null
function Get-BigWord($word) {
    # Six rows of block letters with a line shadow, from letters.txt.
    if (-not $script:Letters) {
        $script:Letters = @{}
        foreach ($l in [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'letters.txt'))) {
            if ($l -match '^(\S) ([#.|]+)$') { $script:Letters[$Matches[1]] = $Matches[2].Split('|') }
        }
    }
    $rows = @('', '', '', '', '', '')
    $draw = @{ LU = 0x2554; LUD = 0x2554; LD = 0x2551; L = 0x2557; UD = 0x2550; U = 0x255A; D = 0x255D }
    foreach ($ch in "$word".ToUpperInvariant().ToCharArray()) {
        $g = $script:Letters["$ch"]
        if (-not $g) { if ($ch -eq ' ') { $rows = @($rows | ForEach-Object { "$_   " }) }; continue }
        $w = $g[0].Length
        $on = { param($r, $q) $r -ge 0 -and $r -lt 5 -and $q -ge 0 -and $q -lt $w -and $g[$r][$q] -eq '#' }
        for ($r = 0; $r -lt 6; $r++) {
            for ($q = 0; $q -le $w; $q++) {
                if (& $on $r $q) { $rows[$r] += $Block; continue }
                $k = "$(if (& $on $r ($q - 1)) { 'L' })$(if (& $on ($r - 1) $q) { 'U' })$(if (& $on ($r - 1) ($q - 1)) { 'D' })"
                $rows[$r] += if ($k) { [char]$draw[$k] } else { ' ' }
            }
        }
    }
    , $rows
}

function Get-FrontName {
    if ($Set.title -eq 'agent') {
        try { return ((Get-Agent).name -split ' ')[0] } catch { return 'USB KIT' }
    }
    if ($Set.title -eq 'kit') { 'USB KIT' } else { $Set.title }
}

function Get-TitleLines {
    # The theme's own title, or the name you chose. Names too long for the screen are cut to whole letters.
    $file = Find-ThemeFile 'title' 'txt'
    if ($file) { return , @([IO.File]::ReadAllLines($file)) }
    $name = Get-FrontName
    while ($name.Length -gt 1 -and (Get-BigWord $name)[0].Length -gt 66) { $name = $name.Substring(0, $name.Length - 1).TrimEnd() }
    $rows = Get-BigWord $name
    if (-not $rows[0].Trim()) { $rows = Get-BigWord 'USB KIT' }
    , $rows
}

# ---------------------------------------------------------------- a core that reacts to this PC
function Get-Alert {
    # calm, amber or red, and the reason in a few words.
    # core = 'calm' means only the words change. The core keeps your colour unless something is urgent.
    if (-not $Set.live) { return @{ level = 'calm'; text = $T.status } }
    if ($null -ne $Stats.power -and -not $Stats.plugged -and $Stats.power -le 10) { return @{ level = 'red'; text = "BATTERY IS AT $($Stats.power)%. PLUG IT IN" } }
    if ($null -ne $Stats.usb -and $Stats.usb -ge 97) { return @{ level = 'red'; text = 'THE KIT DRIVE IS ALMOST FULL' } }
    if ($null -ne $Stats.power -and -not $Stats.plugged -and $Stats.power -le 20) { return @{ level = 'amber'; text = "BATTERY IS AT $($Stats.power)%" } }
    if ($null -ne $Stats.mem -and $Stats.mem -ge 93) { return @{ level = 'amber'; text = 'MEMORY IS ALMOST FULL' } }
    if ($null -ne $Stats.cpu -and $Stats.cpu -ge 88) { return @{ level = 'amber'; text = 'THIS PC IS WORKING HARD'; core = 'calm' } }
    if ($script:Watch.late) { return @{ level = 'amber'; text = "$($script:Watch.late) MISSION$(if ($script:Watch.late -ne 1) { 'S' }) OVERDUE. PRESS T, THEN M"; core = 'calm' } }
    if ($script:Watch.backup -gt 7) { return @{ level = 'amber'; text = "LAST BACKUP WAS $($script:Watch.backup) DAYS AGO"; core = 'calm' } }
    $line = Get-KitLine; if ($line) { return @{ level = 'amber'; text = $line } }
    @{ level = 'calm'; text = $T.status }
}

function Get-LiveFrame($art, $i, $level) {
    # Recoloured frames are kept, so each one is worked out once, when it is first shown.
    if ($level -eq 'calm' -and ($null -eq $T.hue -or $art.text)) { return $art.core[$i] }
    if (-not $art[$level]) { $art[$level] = @{} }
    if (-not $art[$level][$i]) {
        $art[$level][$i] = if ($level -eq 'calm') { Get-Painted $art.core[$i] } else {
            Start-Tint
            if ($null -eq $art.main) { $art.main = [KitTint]::ArtHue($art.core[0]) }
            [KitTint]::Frame($art.core[$i], $(if ($level -eq 'red') { 0 } else { 38 }), $art.main, $false)
        }
    }
    $art[$level][$i]
}
