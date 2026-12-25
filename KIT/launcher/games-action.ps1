# Snake, Tetris and Pong. games.ps1 loads this file and has what every game shares.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# ---------------------------------------------------------------- snake
# The field is 38 x 20. A square is one number: y * 38 + x.
function New-SnakeState {
    $s = @{ body = (New-Object Collections.Generic.List[int]); used = @{}; dx = 1; dy = 0; turns = (New-Object Collections.Generic.Queue[object]); food = -1; score = 0; over = $false }
    foreach ($x in 6..9) { $p = 10 * 38 + $x; $s.body.Add($p); $s.used[$p] = $true }
    Set-SnakeFood $s
    $s
}
function Set-SnakeFood($s) {
    $free = @(for ($i = 0; $i -lt 760; $i++) { if (-not $s.used[$i]) { $i } })
    $s.food = if ($free.Count) { $free[(Get-Random -Maximum $free.Count)] } else { -1 }
}
function Add-SnakeTurn($s, $dx, $dy) {
    # Two turns are remembered, so a quick corner is not lost. Turning straight back is not a turn.
    $last = if ($s.turns.Count) { @($s.turns.ToArray())[-1] } else { @($s.dx, $s.dy) }
    if ($s.turns.Count -ge 2 -or ($last[0] -ne 0) -eq ($dx -ne 0)) { return }
    $s.turns.Enqueue(@($dx, $dy))
}
function Step-Snake($s) {
    # One square forward. Returns @{ head; old = the square that became free, or -1 }.
    if ($s.turns.Count) { $s.dx, $s.dy = $s.turns.Dequeue() }
    $head = $s.body[$s.body.Count - 1]
    $x = $head % 38 + $s.dx; $y = [int][Math]::Floor($head / 38) + $s.dy
    $next = $y * 38 + $x; $old = -1
    if ($x -lt 0 -or $x -ge 38 -or $y -lt 0 -or $y -ge 20) { $s.over = $true; return @{ head = -1; old = -1 } }
    if ($next -ne $s.food) { $old = $s.body[0]; $s.body.RemoveAt(0); $s.used.Remove($old) }
    if ($s.used[$next]) { $s.over = $true; return @{ head = -1; old = $old } }
    $s.body.Add($next); $s.used[$next] = $true
    if ($next -eq $s.food) { $s.score += 10; Set-SnakeFood $s; if ($s.food -lt 0) { $s.over = $true } }
    @{ head = $next; old = $old }
}
function Put-SnakeCell($g, $p, $text) { Put $g (3 + [int][Math]::Floor($p / 38)) (3 + 2 * ($p % 38)) $text }

function Start-Snake {
    $g = New-Game 'Snake' 'Arrows or WASD = steer   Enter = new game'
    $s = New-SnakeState; $best = [int](Get-Scores).snake; $note = 'Press an arrow key to start'; $started = $false
    $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0; $full = $true
    while ($true) {
        $keys = @(Read-Game $g); if ($g.quit) { break }
        foreach ($key in $keys) {
            $turn = switch ($key.Key) { { $_ -in 'UpArrow', 'W' } { 0, -1 } { $_ -in 'DownArrow', 'S' } { 0, 1 } { $_ -in 'LeftArrow', 'A' } { -1, 0 } { $_ -in 'RightArrow', 'D' } { 1, 0 } }
            if ($turn -and -not $s.over) { Add-SnakeTurn $s $turn[0] $turn[1]; if (-not $started) { $started = $true; $note = ''; $next = $clock.ElapsedMilliseconds } }
            if ($key.Key -eq 'Enter' -and $s.over) { $s = New-SnakeState; $started = $false; $note = 'Press an arrow key to start'; $full = $true }
        }
        $step = [Math]::Max(65, 140 - [int]($s.score / 4))
        if ($g.paused -or -not $started -or $s.over) { $next = $clock.ElapsedMilliseconds + $step }
        $moved = $null; $ate = $false
        if ($clock.ElapsedMilliseconds -ge $next) {
            $next += $step; if ($next -lt $clock.ElapsedMilliseconds) { $next = $clock.ElapsedMilliseconds + $step }
            $before = $s.score; $moved = Step-Snake $s; $ate = $s.score -ne $before
            if ($ate) { Play 'score' }
            if ($s.over) {
                $new = Save-Score 'snake' $s.score
                $note = "$(if ($new) { 'NEW BEST!' } else { 'Game over.' }) Score $($s.score). Enter = again, Esc = back"; Play $(if ($new) { 'best' } else { 'lost' })
            }
        }
        $body = "$($C.green)$($Block * 2)"; $head = "$($C.white)$($Block * 2)"
        if ($g.fresh -or $full) {
            $full = $false
            Put-Frame $g 2 2 76 20
            for ($i = 0; $i -lt 760; $i++) { if ($s.used[$i]) { Put-SnakeCell $g $i $body } elseif ($g.cells[(3 + [int][Math]::Floor($i / 38)) * 1000 + 3 + 2 * ($i % 38)]) { Put-SnakeCell $g $i '  ' } }
            Put-SnakeCell $g $s.body[$s.body.Count - 1] $head
        }
        if ($moved) {
            if ($moved.old -ge 0) { Put-SnakeCell $g $moved.old '  ' }
            if ($moved.head -ge 0) { if ($s.body.Count -gt 1) { Put-SnakeCell $g $s.body[$s.body.Count - 2] $body }; Put-SnakeCell $g $moved.head $head }
        }
        if ($s.food -ge 0) { Put-SnakeCell $g $s.food "$($C.red)<>" }
        Put-Head $g "Score $($s.score)    Best $([Math]::Max($best, $s.score))"
        Put-Message $g $note
        Show-Cells $g
        Start-Sleep -Milliseconds 8
    }
    [void](Save-Score 'snake' $s.score)
}

# ---------------------------------------------------------------- tetris
# The well is 10 x 20 in one list: 0 = empty, 1-7 = the colour of a piece.
$TetrisShapes = @(      # size of its box, then x,y of the four squares
    @(4, 0,1, 1,1, 2,1, 3,1), @(2, 0,0, 1,0, 0,1, 1,1), @(3, 1,0, 0,1, 1,1, 2,1), @(3, 1,0, 2,0, 0,1, 1,1),
    @(3, 0,0, 1,0, 1,1, 2,1), @(3, 0,0, 0,1, 1,1, 2,1), @(3, 2,0, 0,1, 1,1, 2,1))
$TetrisRgb = '0;210;230', '245;210;40', '180;90;240', '70;210;90', '235;70;70', '70;120;245', '245;145;30'

function New-Piece([int]$kind) {
    $shape = $TetrisShapes[$kind]
    @{ kind = $kind; box = $shape[0]; cells = @($shape[1..8]); x = [int][Math]::Floor((10 - $shape[0]) / 2); y = 0 }
}
function Test-Fit($well, $cells, [int]$x, [int]$y) {
    for ($i = 0; $i -lt 8; $i += 2) {
        $cx = $x + $cells[$i]; $cy = $y + $cells[$i + 1]
        if ($cx -lt 0 -or $cx -ge 10 -or $cy -ge 20) { return $false }
        if ($cy -ge 0 -and $well[$cy * 10 + $cx]) { return $false }
    }
    $true
}
function Invoke-Turn($well, $piece) {
    # A quarter turn to the right. Next to a wall, the floor or other blocks, the piece is pushed aside to make room.
    $n = $piece.box
    $turned = @(for ($i = 0; $i -lt 8; $i += 2) { $n - 1 - $piece.cells[$i + 1]; $piece.cells[$i] })
    foreach ($kick in @(@(0, 0), @(-1, 0), @(1, 0), @(-2, 0), @(2, 0), @(0, -1), @(0, -2))) {
        if (Test-Fit $well $turned ($piece.x + $kick[0]) ($piece.y + $kick[1])) { $piece.cells = $turned; $piece.x += $kick[0]; $piece.y += $kick[1]; return $true }
    }
    $false
}
function Add-Piece($well, $piece) {
    for ($i = 0; $i -lt 8; $i += 2) { $cy = $piece.y + $piece.cells[$i + 1]; if ($cy -ge 0) { $well[$cy * 10 + $piece.x + $piece.cells[$i]] = $piece.kind + 1 } }
}
function Remove-FullLines($well) {
    # Takes out every full line, moves the rest down and says how many went.
    $to = 19; $gone = 0
    for ($y = 19; $y -ge 0; $y--) {
        $full = $true; for ($x = 0; $x -lt 10; $x++) { if (-not $well[$y * 10 + $x]) { $full = $false; break } }
        if ($full) { $gone++; continue }
        for ($x = 0; $x -lt 10; $x++) { $well[$to * 10 + $x] = $well[$y * 10 + $x] }
        $to--
    }
    for (; $to -ge 0; $to--) { for ($x = 0; $x -lt 10; $x++) { $well[$to * 10 + $x] = 0 } }
    $gone
}

function Start-Tetris {
    $g = New-Game 'Tetris' 'Arrows = move, turn, down   Space = drop'
    $best = [int](Get-Scores).tetris; $restart = $true
    $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0
    while ($true) {
        if ($restart) {
            $well = New-Object int[] 200; $piece = New-Piece (Get-Random -Maximum 7); $after = Get-Random -Maximum 7
            $score = 0; $lines = 0; $over = $false; $note = ''; $restart = $false; $change = $true; $next = $clock.ElapsedMilliseconds + 600
        }
        $keys = @(Read-Game $g); if ($g.quit) { break }
        $level = 1 + [int][Math]::Floor($lines / 10); $step = [Math]::Max(80, 600 - 55 * ($level - 1))
        $fall = $false
        foreach ($key in $keys) {
            if ($over) { if ($key.Key -eq 'Enter') { $restart = $true }; continue }
            switch ($key.Key) {
                'LeftArrow' { if (Test-Fit $well $piece.cells ($piece.x - 1) $piece.y) { $piece.x--; $change = $true } }
                'RightArrow' { if (Test-Fit $well $piece.cells ($piece.x + 1) $piece.y) { $piece.x++; $change = $true } }
                'UpArrow' { if (Invoke-Turn $well $piece) { $change = $true } }
                'DownArrow' { if (Test-Fit $well $piece.cells $piece.x ($piece.y + 1)) { $piece.y++; $score++; $change = $true; $next = $clock.ElapsedMilliseconds + $step } }
                'Spacebar' { while (Test-Fit $well $piece.cells $piece.x ($piece.y + 1)) { $piece.y++; $score += 2 }; $fall = $true }
            }
            if ($fall) { break }      # the rest of the keys belong to the next piece
        }
        if ($g.paused -or $over) { $next = $clock.ElapsedMilliseconds + $step }
        if (-not $over -and -not $restart -and ($fall -or $clock.ElapsedMilliseconds -ge $next)) {
            $next = $clock.ElapsedMilliseconds + $step; $change = $true
            if (-not $fall -and (Test-Fit $well $piece.cells $piece.x ($piece.y + 1))) { $piece.y++ }
            else {
                Add-Piece $well $piece
                $gone = Remove-FullLines $well
                if ($gone) { $score += (0, 100, 300, 500, 800)[$gone] * $level; $lines += $gone; Play 'score' }
                $piece = New-Piece $after; $after = Get-Random -Maximum 7
                if (-not (Test-Fit $well $piece.cells $piece.x $piece.y)) {
                    $over = $true
                    $new = Save-Score 'tetris' $score
                    $note = "$(if ($new) { 'NEW BEST!' } else { 'Game over.' }) Score $score. Enter = again, Esc = back"; Play $(if ($new) { 'best' } else { 'lost' })
                }
            }
        }
        if ($g.fresh) { Put-Frame $g 2 30 20 20; $change = $true }
        if ($change) {
            $change = $false
            $shown = [int[]]$well.Clone(); if (-not $over) { Add-Piece $shown $piece }
            for ($y = 0; $y -lt 20; $y++) {
                $row = ''
                for ($x = 0; $x -lt 10; $x++) { $v = $shown[$y * 10 + $x]; $row += if ($v) { "$(Get-Tone "$E[38;2;$($TetrisRgb[$v - 1])m")$($Block * 2)" } else { "$($C.dim) ." } }
                Put $g (3 + $y) 31 $row
            }
            $peek = New-Piece $after
            for ($y = 0; $y -lt 2; $y++) {
                $row = ''
                for ($x = 0; $x -lt 4; $x++) {
                    $on = $false; for ($i = 0; $i -lt 8; $i += 2) { if ($peek.cells[$i] -eq $x -and $peek.cells[$i + 1] -eq $y) { $on = $true } }
                    $row += if ($on) { "$(Get-Tone "$E[38;2;$($TetrisRgb[$after])m")$($Block * 2)" } else { '  ' }
                }
                Put $g (5 + $y) 56 $row
            }
            Put $g 3 56 "$($C.dim)NEXT"
            Put $g 9 56 "$($C.dim)SCORE  $($C.white)$("$score".PadRight(10))"
            Put $g 11 56 "$($C.dim)BEST   $($C.text)$("$([Math]::Max($best, $score))".PadRight(10))"
            Put $g 13 56 "$($C.dim)LINES  $($C.text)$("$lines".PadRight(10))"
            Put $g 15 56 "$($C.dim)LEVEL  $($C.text)$("$(1 + [int][Math]::Floor($lines / 10))".PadRight(10))"
        }
        Put-Head $g ''
        Put-Message $g $note
        Show-Cells $g
        Start-Sleep -Milliseconds 8
    }
    [void](Save-Score 'tetris' $score)
}

# ---------------------------------------------------------------- pong
$PadCode = @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class KitPad {
    [StructLayout(LayoutKind.Explicit)] public struct Rec {
        [FieldOffset(0)] public ushort Type; [FieldOffset(4)] public int Down; [FieldOffset(10)] public ushort Vk; [FieldOffset(14)] public ushort Ch; [FieldOffset(16)] public uint State; }
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] static extern bool GetNumberOfConsoleInputEvents(IntPtr h, out int n);
    [DllImport("kernel32.dll", EntryPoint="ReadConsoleInputW")] static extern bool ReadInput(IntPtr h, [Out] Rec[] r, int n, out int got);
    // One number for each key: letter * 512 + key * 2 + 1 when it went down. 0 = the window lost the keyboard.
    public static int[] Read() {
        var list = new List<int>(); IntPtr h = GetStdHandle(-10); int n, got;
        if (!GetNumberOfConsoleInputEvents(h, out n) || n < 1) return list.ToArray();
        var r = new Rec[n]; if (!ReadInput(h, r, n, out got)) return list.ToArray();
        for (int i = 0; i < got; i++) {
            if (r[i].Type == 16) list.Add(0);
            if (r[i].Type == 1 && r[i].Vk > 0 && r[i].Vk < 256) list.Add((r[i].Ch << 9) | (r[i].Vk << 1) | (r[i].Down != 0 ? 1 : 0));
        }
        return list.ToArray();
    }
}
'@
function Start-Pad {
    # False when this PC does not allow it. Pong then moves a paddle one step for each press.
    if ('KitPad' -as [type]) { return $true }
    try { Add-Type -TypeDefinition $PadCode; $true } catch { $false }
}

# The field is 76 x 20. The paddles are 4 high, in columns 1 and 74.
function New-Ball($s, [int]$toward) {
    $s.x = 37.5; $s.y = 2.0 + (Get-Random -Maximum 16); $s.speed = 24.0
    $s.vx = 24.0 * $toward; $s.vy = (4 + (Get-Random -Maximum 6)) * $(if (Get-Random -Maximum 2) { 1 } else { -1 }); $s.rally = 0
}
function Step-Ball($s, [double]$dt) {
    # Moves the ball. Returns 'hit', 'left' or 'right' (who won the point), or nothing.
    $was = $s.x; $s.x += $s.vx * $dt; $s.y += $s.vy * $dt
    if ($s.y -lt 0) { $s.y = - $s.y; $s.vy = - $s.vy }
    if ($s.y -gt 19) { $s.y = 38 - $s.y; $s.vy = - $s.vy }
    $side = -1
    if ($s.vx -lt 0 -and $was -gt 2 -and $s.x -le 2) { $side = 0; $edge = 2 }
    if ($s.vx -gt 0 -and $was -lt 73 -and $s.x -ge 73) { $side = 1; $edge = 73 }
    if ($side -ge 0) {
        $off = [Math]::Round($s.y) - $s.pad[$side]
        if ($off -ge 0 -and $off -le 3) {
            $s.speed = [Math]::Min(55.0, $s.speed + 1.5)
            $s.vx = $s.speed * $(if ($side) { -1 } else { 1 }); $s.vy = ($off - 1.5) * $s.speed / 4; $s.x = [double]$edge; $s.rally++
            return 'hit'
        }
    }
    if ($s.x -lt 0) { return 'right' }
    if ($s.x -gt 75) { return 'left' }
}

function Start-Pong {
    $g = New-Game 'Pong' 'Left: W S  Right: Up Down  Space = serve'
    if (-not $script:NoPad) { $g.pad = Start-Pad }
    $s = @{ pad = @(8.0, 8.0) }; New-Ball $s 1
    $points = @(0, 0); $longest = 0; $state = 'serve'; $best = [int](Get-Scores).pong
    $clock = [Diagnostics.Stopwatch]::StartNew(); $last = 0.0; $bx = -1; $by = -1
    while ($true) {
        $keys = @(Read-Game $g); if ($g.quit) { break }
        $now = $clock.Elapsed.TotalSeconds; $dt = [Math]::Min(0.05, $now - $last); $last = $now
        foreach ($key in $keys) {
            $side = -1; $way = 0
            switch ($key.Key) {
                'W' { $side = 0; $way = -1 } 'S' { $side = 0; $way = 1 } 'UpArrow' { $side = 1; $way = -1 } 'DownArrow' { $side = 1; $way = 1 }
                'Spacebar' { if ($state -eq 'serve') { $state = 'play' } }
                'Enter' { if ($state -eq 'over') { $points = @(0, 0); $state = 'serve'; New-Ball $s 1 } }
            }
            if ($side -ge 0) { $s.pad[$side] = [Math]::Max(0, [Math]::Min(16, $s.pad[$side] + $(if ($g.pad) { 1 } else { 2 }) * $way)) }      # a tap is one step even when held keys work
        }
        if ($g.pad -and -not $g.paused) {
            $moves = @(@(87, 83), @(38, 40))
            for ($i = 0; $i -lt 2; $i++) {
                $way = [int][bool]$g.held[$moves[$i][1]] - [int][bool]$g.held[$moves[$i][0]]
                if ($way) { $s.pad[$i] = [Math]::Max(0.0, [Math]::Min(16.0, $s.pad[$i] + 28 * $dt * $way)) }
            }
        }
        if ($state -eq 'play' -and -not $g.paused) {
            $pads = @($s.pad); $s.pad = @([Math]::Round($pads[0]), [Math]::Round($pads[1]))      # hits match what is on screen
            $hit = Step-Ball $s $dt; $s.pad = $pads
            if ($s.rally -gt $longest) { $longest = $s.rally }
            if ($hit -eq 'hit') { Play 'hit' }
            if ($hit -eq 'left' -or $hit -eq 'right') {
                $who = [int]($hit -eq 'right'); $points[$who]++; Play 'point'
                [void](Save-Score 'pong' $longest)
                New-Ball $s $(if ($who) { -1 } else { 1 })
                $state = if ($points[$who] -ge 7) { 'over' } else { 'serve' }
            }
        }
        $net = [string][char]0x2502
        if ($g.fresh) {
            Put-Frame $g 2 2 76 20
            for ($i = 0; $i -lt 20; $i += 2) { Put $g (3 + $i) 40 "$($C.dim)$net" }
            $bx = -1
        }
        for ($i = 0; $i -lt 20; $i++) {
            for ($p = 0; $p -lt 2; $p++) {
                $top = [int][Math]::Round($s.pad[$p])
                Put $g (3 + $i) (4 + 73 * $p) $(if ($i -ge $top -and $i -le $top + 3) { "$($C.accent)$Block" } else { ' ' })
            }
        }
        $col = 3 + [int][Math]::Max(0, [Math]::Min(75, [Math]::Round($s.x))); $row = 3 + [int][Math]::Max(0, [Math]::Min(19, [Math]::Round($s.y)))
        if ($bx -ge 0 -and ($bx -ne $col -or $by -ne $row) -and $bx -ne 4 -and $bx -ne 77) {      # the paddle columns repaint themselves
            Put $g $by $bx $(if ($bx -eq 40 -and ($by - 3) % 2 -eq 0) { "$($C.dim)$net" } else { ' ' })
        }
        $bx = $col; $by = $row
        if ($state -ne 'over') { Put $g $by $bx "$($C.white)O" }
        Put-Head $g "Left $($points[0])   -   $($points[1]) Right      Rally $($s.rally)   Longest ever $([Math]::Max($best, $longest))"
        $note = switch ($state) {
            'serve' { 'Press Space to serve. First to 7 wins.' }
            'over' { "$(if ($points[0] -gt $points[1]) { 'LEFT' } else { 'RIGHT' }) PLAYER WINS! Enter = again, Esc = back" }
            default { '' }
        }
        if (-not $g.pad -and $state -eq 'serve') { $note = 'Space = serve. On this PC, press a key once for each step.' }
        Put-Message $g $note
        Show-Cells $g
        Start-Sleep -Milliseconds 8
    }
    [void](Save-Score 'pong' $longest)
}
