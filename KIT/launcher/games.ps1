# The Games page (key Y in the Toolbox): five games, their high scores, and what they all share.
# The games are in games-action.ps1 (Snake, Tetris, Pong) and games-board.ps1 (2048, Minesweeper). menu.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

. (Join-Path $PSScriptRoot 'games-action.ps1')
. (Join-Path $PSScriptRoot 'games-board.ps1')

$GameFile = Join-Path $Data 'games.json'

# ---------------------------------------------------------------- high scores
function Get-Scores {
    $scores = @{}
    try {
        foreach ($item in @(Read-Json $GameFile)) {
            foreach ($p in $item.PSObject.Properties) { $n = 0; if ([int]::TryParse("$($p.Value)", [ref]$n) -and $n -gt 0) { $scores[$p.Name] = $n } }
        }
    } catch { }
    $scores
}
function Save-Score($id, [int]$value, [switch]$Low) {
    # True when this is a new best. Low = a smaller number is better (a time). A stick that cannot be written never ends a game.
    if ($value -le 0) { return $false }
    $scores = Get-Scores
    if ($scores.ContainsKey($id) -and $(if ($Low) { $value -ge $scores[$id] } else { $value -le $scores[$id] })) { return $false }
    $scores[$id] = $value
    try { Write-Json $GameFile $scores } catch { return $false }
    $true
}

# ---------------------------------------------------------------- the screen of a game
# Every game is drawn on 80 x 25, in the middle of a larger window. Put remembers what is where, so only changes are sent.
function New-Game($title, $keys) {
    Clear-Keys
    @{ title = $title; keys = $keys; size = ''; fresh = $false; paused = $false; quit = $false; pad = $false; held = @{}
       cells = @{}; out = (New-Object Text.StringBuilder) }
}
function Put($g, [int]$row, [int]$col, [string]$text) {
    $id = $row * 1000 + $col
    if ($g.cells[$id] -cne $text) { $g.cells[$id] = $text; [void]$g.out.Append("$(At $row $col)$text$($C.black)") }
}
function Show-Cells($g) {
    if ($g.out.Length) { Out-Raw "$E[?2026h$E[?25l$($g.out)$E[?2026l"; [void]$g.out.Clear() }
}
function Put-Frame($g, [int]$top, [int]$left, [int]$inner, [int]$rows) {
    # A box around the playing field. inner and rows are the space inside.
    $line = $HLine * $inner; $side = [string][char]0x2502
    Put $g $top $left "$($C.dim)$([char]0x250C)$line$([char]0x2510)"
    for ($i = 1; $i -le $rows; $i++) { Put $g ($top + $i) $left "$($C.dim)$side"; Put $g ($top + $i) ($left + $inner + 1) "$($C.dim)$side" }
    Put $g ($top + $rows + 1) $left "$($C.dim)$([char]0x2514)$line$([char]0x2518)"
}
function Put-Head($g, $status) { Put $g 1 2 "$($C.dim)$($HLine * 3) $($C.accent)$($g.title.ToUpper().PadRight(14))$($C.text)$("$status".PadRight(58))" }
function Put-Message($g, $text, $colour = $C.highlight) {
    if ($g.paused) { $text = 'PAUSED - press P to go on'; $colour = $C.highlight }
    $text = "$text"; $left = [int][Math]::Floor((78 - $text.Length) / 2)
    Put $g 24 2 "$colour$((' ' * $left + $text).PadRight(78))"
}

function Show-TooSmall($g) {
    Clear-All
    $w = [Console]::WindowWidth; $script:Row0 = 0; $script:Col0 = 0; $r = 1; $out = ''
    foreach ($line in 'Make this window bigger.', "$($g.title) needs 80 x 25.", "It is $w x $([Console]::WindowHeight) now.", 'Esc = back') {
        if ($r -le [Console]::WindowHeight) { $out += "$E[$r;1H$($C.highlight)$($line.Substring(0, [Math]::Max(0, [Math]::Min($line.Length, $w - 1))))" }
        $r++
    }
    Out-Raw $out
}

function Read-RawKeys($g) {
    if (-not $g.pad) { while ([Console]::KeyAvailable) { [Console]::ReadKey($true) }; return }
    # The pad says when a key goes down and when it comes up again, so two players can hold keys at once.
    foreach ($n in [KitPad]::Read()) {
        if ($n -eq 0) { $g.held.Clear(); continue }      # the window lost the keyboard: nothing is held
        $vk = ($n -shr 1) -band 255; $letter = [char]($n -shr 9)
        if ($vk -notin 13, 27, 32, 37, 38, 39, 40, 80, 83, 87, 191) { continue }      # only keys a game uses
        if (-not ($n -band 1)) { $g.held.Remove($vk); continue }
        if ($g.held[$vk]) { continue }      # the key repeating while it is held
        $g.held[$vk] = $true
        New-Object ConsoleKeyInfo $letter, ([ConsoleKey]$vk), $false, $false, $false
    }
}

function Read-Game($g) {
    # The keys pressed since last time. Looks after Esc, P, Ctrl+Space and the window size; sets fresh when all must be drawn.
    $g.fresh = $false
    while ($true) {
        $now = Get-Size
        $fits = [Console]::WindowWidth -ge 80 -and [Console]::WindowHeight -ge 25
        if ($now -ne $g.size) {
            do { $now = Get-Size; Start-Sleep -Milliseconds 120 } while ($now -ne (Get-Size))
            if ($g.size) { $g.paused = $true }      # a changed window pauses, so nothing is lost while you drag it
            $g.size = $now; $g.cells.Clear(); [void]$g.out.Clear(); $g.held.Clear()
            $fits = [Console]::WindowWidth -ge 80 -and [Console]::WindowHeight -ge 25
            if ($fits) {
                Clear-All
                $script:Row0 = [int][Math]::Floor(([Console]::WindowHeight - 25) / 2); $script:Col0 = [int][Math]::Floor(([Console]::WindowWidth - 80) / 2)
                $g.fresh = $true
                Put $g 25 2 "$($C.dim)$($g.keys)   P = pause   $($C.highlight)Esc$($C.dim) = back"      # at most 78 long, or the screen scrolls
            } else { $g.paused = $true; Show-TooSmall $g }
        }
        $keys = @(Read-RawKeys $g)
        if ($fits) { break }
        if (@($keys | Where-Object { $_.Key -eq 'Escape' }).Count) { $g.quit = $true; return }
        Start-Sleep -Milliseconds 50
    }
    foreach ($key in $keys) {
        if ($key.Key -eq 'Escape') { $g.quit = $true; return }
        if (Test-PaletteKey $key -Slash) { $g.paused = $true; Open-Palette; $g.size = 'again'; continue }
        if ($key.Key -eq 'P') { $g.paused = -not $g.paused; continue }
        if (-not $g.paused) { $key }
    }
}

# ---------------------------------------------------------------- the page
function Get-GameList {
    $s = Get-Scores
    $mines = @(foreach ($m in @(@(3, 'hard'), @(2, 'medium'), @(1, 'easy'))) { if ($s["mines$($m[0])"]) { "$($m[1]) in $($s["mines$($m[0])"])s" } })
    @(
        @{ name = 'Snake';       info = 'Eat, grow, do not bite';     best = $(if ($s.snake) { "best $($s.snake)" }); run = { Start-Snake } }
        @{ name = 'Tetris';      info = 'Fill lines with the blocks'; best = $(if ($s.tetris) { "best $($s.tetris)" }); run = { Start-Tetris } }
        @{ name = '2048';        info = 'Slide and add the tiles';    best = $(if ($s['2048']) { "best $($s['2048'])" }); run = { Start-2048 } }
        @{ name = 'Minesweeper'; info = 'Find the safe squares';      best = $(if ($mines.Count) { "best $($mines[0])" }); run = { Start-Mines } }
        @{ name = 'Pong';        info = 'Two players, one keyboard';  best = $(if ($s.pong) { "longest rally $($s.pong)" }); run = { Start-Pong } }
    )
}

function Show-Games {
    $at = 0; $draw = $true
    while ($true) {
        if ($draw) {
            Show-Page 'Games'; $draw = $false; $size = Get-Size
            $list = @(Get-GameList)
            $across = [Console]::WindowWidth
            Out-Raw "$E[?25l$(At 18 3)$($C.dim)$(Get-Cut 'Press a number, or use the arrow keys and Enter' ([Math]::Max(10, $across - 4)))"
        }
        $out = "$E[?25l"
        for ($i = 0; $i -lt $list.Count; $i++) {
            $item = $list[$i]; $on = $i -eq $at
            $line = " $($i + 1)  $($item.name.PadRight(13)) $($item.info.PadRight(30)) $("$($item.best)".PadRight(22))"
            if ($line.Length -gt $across - 5) { $line = $line.Substring(0, [Math]::Max(1, $across - 5)) }
            $out += "$(At (6 + 2 * $i) 3)$(if ($on) { "$($C.bar)$($C.highlight)$Arrow$($C.white)" } else { "$($C.black) $($C.text)" })$line$($C.black)"
        }
        Out-Raw $out
        while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) { Start-Sleep -Milliseconds 25 }
        if ($size -ne (Get-Size)) {
            do { $size = Get-Size; Start-Sleep -Milliseconds 120 } while ($size -ne (Get-Size))
            $draw = $true; continue
        }
        $key = [Console]::ReadKey($true); $run = $null
        if (Test-PaletteKey $key -Slash) { Open-Palette; $draw = $true; continue }
        if ($key.Key -eq 'Escape' -or $key.KeyChar -eq '0') { Out-Raw "$E[?25h"; return }
        switch ($key.Key) {
            'UpArrow' { $at = ($at + $list.Count - 1) % $list.Count; Play 'move' }
            'DownArrow' { $at = ($at + 1) % $list.Count; Play 'move' }
            'Enter' { $run = $list[$at] }
            default { $n = [int]$key.KeyChar - 49; if ($n -ge 0 -and $n -lt $list.Count) { $at = $n; $run = $list[$n] } }
        }
        if (-not $run) { continue }
        Play 'launch'
        try { & $run.run } catch [KitJump] { throw } catch [KitBack] { } catch { $script:Row0 = 0; $script:Col0 = 0; Show-Page $run.name; Say-Line $_.Exception.Message $C.red; Wait-Key }
        finally { $script:Row0 = 0; $script:Col0 = 0 }
        Clear-Keys
        $draw = $true
    }
}
