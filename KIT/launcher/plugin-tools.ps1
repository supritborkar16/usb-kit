# Helpers for plugins written in PowerShell. Start your script with:   . "$env:KIT_TOOLS\plugin-tools.ps1"
# Esc anywhere in Ask leaves the plugin. Keep this file plain ASCII.

$ErrorActionPreference = 'Stop'
$E = [string][char]27
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
$KitColours = @("$env:KIT_COLOURS".Split('|')); if ($KitColours.Count -lt 4) { $KitColours = '0;210;255', '190;225;240', '0;140;200', '255;176;32' }
$Colour = @{ accent = "$E[38;2;$($KitColours[0])m"; text = "$E[38;2;$($KitColours[1])m"; dim = "$E[38;2;$($KitColours[2])m"; highlight = "$E[38;2;$($KitColours[3])m"
    white = "$E[38;2;$(if ($KitColours[4]) { $KitColours[4] } else { '255;255;255' })m"; red = "$E[38;2;$(if ($KitColours[5]) { $KitColours[5] } else { '255;80;80' })m"; green = "$E[38;2;$(if ($KitColours[6]) { $KitColours[6] } else { '60;255;170' })m" }

function Say($text = '', $colour = 'text') { [Console]::Write("  $($Colour[$colour])$("$text" -replace '[\x00-\x1f\x7f-\x9f]', ' ')$($Colour.text)`r`n") }
function Show-Title($text) {
    $w = try { [Math]::Max(20, [Console]::WindowWidth) } catch { 80 }; $line = [string][char]0x2500
    [Console]::Write("$E[$(if ($env:KIT_BLACK) { $env:KIT_BLACK } else { 0 })m$E[2J$E[3J$E[H`r`n  $($Colour.dim)$($line * 3) $($Colour.accent)$($text.ToUpper())     $($Colour.highlight)Esc$($Colour.dim) = back`r`n`r`n  $($line * [Math]::Min(60, $w - 4))$($Colour.text)`r`n`r`n")
}
function Exit-Plugin { exit 100 }      # back to the kit at once. A normal end waits for a key first, so the result can be read.
function Ask($question) {
    [Console]::Write("`r`n  $($Colour.highlight)$question`r`n  $($Colour.accent)> $($Colour.white)")
    if ([Console]::IsInputRedirected) { return "$([Console]::In.ReadLine())".Trim() }
    $s = ''
    while ($true) {
        $k = [Console]::ReadKey($true)
        if ($k.Key -eq 'Escape') { Exit-Plugin }
        if ($k.Key -eq 'Enter') { [Console]::Write("$($Colour.text)`r`n"); return $s.Trim() }
        if ($k.Key -eq 'Backspace') { if ($s) { $s = $s.Substring(0, $s.Length - 1); [Console]::Write("`b `b") } }
        elseif ([int]$k.KeyChar -ge 32) { $s += $k.KeyChar; [Console]::Write($k.KeyChar) }
    }
}
function Ask-Path($question) {
    # A file or folder that exists. Dragging one into the window works.
    while ($true) {
        $p = (Ask $question).TrimStart('&').Trim().Trim('"', "'")
        if ($p -and (Test-Path -LiteralPath $p)) { return (Resolve-Path -LiteralPath $p).ProviderPath }
        if ($p) { Say "I can't find: $p" 'red' }
    }
}
