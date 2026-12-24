# How typing works in the menu. menu.ps1 loads this file.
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
    if ($Start) { Out-Raw $Start; $over = $top + [Math]::Floor(($left + $at) / $wide) - ([Console]::BufferHeight - 1); if ($over -gt 0) { $top -= $over } }
    while ($true) {
        $key = [Console]::ReadKey($true); $redraw = $true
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
