# 2048 and Minesweeper. games.ps1 loads this file and has what every game shares.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# ---------------------------------------------------------------- 2048
function Merge-Line([int[]]$line) {
    # Slides four tiles towards the front. A tile made by adding does not add again in the same move.
    $tiles = @($line | Where-Object { $_ })
    $new = New-Object int[] 4; $to = 0; $gain = 0
    for ($i = 0; $i -lt $tiles.Count; $i++) {
        if ($i + 1 -lt $tiles.Count -and $tiles[$i] -eq $tiles[$i + 1]) { $new[$to] = 2 * $tiles[$i]; $gain += $new[$to]; $i++ }
        else { $new[$to] = $tiles[$i] }
        $to++
    }
    @{ line = $new; gain = $gain }
}
function Move-Tiles([int[]]$grid, $way) {
    # The grid is 16 numbers, row by row. Returns @{ grid; gain; moved }.
    $new = [int[]]$grid.Clone(); $gain = 0; $moved = $false
    for ($n = 0; $n -lt 4; $n++) {
        $places = switch ($way) {
            'Left'  { @(0..3 | ForEach-Object { $n * 4 + $_ }) }
            'Right' { @(3..0 | ForEach-Object { $n * 4 + $_ }) }
            'Up'    { @(0..3 | ForEach-Object { $_ * 4 + $n }) }
            'Down'  { @(3..0 | ForEach-Object { $_ * 4 + $n }) }
        }
        $result = Merge-Line @($places | ForEach-Object { $grid[$_] })
        $gain += $result.gain
        for ($i = 0; $i -lt 4; $i++) { if ($new[$places[$i]] -ne $result.line[$i]) { $new[$places[$i]] = $result.line[$i]; $moved = $true } }
    }
    @{ grid = $new; gain = $gain; moved = $moved }
}
function Add-Tile([int[]]$grid) {
    $free = @(0..15 | Where-Object { -not $grid[$_] })
    if ($free.Count) { $grid[$free[(Get-Random -Maximum $free.Count)]] = $(if ((Get-Random -Maximum 10) -eq 0) { 4 } else { 2 }) }
}
function Test-Stuck([int[]]$grid) {
    foreach ($way in 'Left', 'Right', 'Up', 'Down') { if ((Move-Tiles $grid $way).moved) { return $false } }
    $true
}
$TileRgb = @{ 2 = '238;228;218'; 4 = '237;224;190'; 8 = '242;177;121'; 16 = '245;149;99'; 32 = '246;124;95'; 64 = '246;94;59'
    128 = '237;207;114'; 256 = '237;204;97'; 512 = '237;200;80'; 1024 = '237;197;63'; 2048 = '237;194;46' }

function Start-2048 {
    $g = New-Game '2048' 'Arrows or WASD = slide   Enter = new game'
    $best = [int](Get-Scores)['2048']; $restart = $true
    while ($true) {
        if ($restart) {
            $grid = New-Object int[] 16; Add-Tile $grid; Add-Tile $grid
            $score = 0; $over = $false; $won = $false; $note = 'Join equal tiles until you reach 2048'; $restart = $false; $change = $true
        }
        $keys = @(Read-Game $g); if ($g.quit) { break }
        foreach ($key in $keys) {
            if ($key.Key -eq 'Enter') { [void](Save-Score '2048' $score); $best = [Math]::Max($best, $score); $restart = $true; continue }
            $way = switch ($key.Key) { { $_ -in 'UpArrow', 'W' } { 'Up' } { $_ -in 'DownArrow', 'S' } { 'Down' } { $_ -in 'LeftArrow', 'A' } { 'Left' } { $_ -in 'RightArrow', 'D' } { 'Right' } }
            if (-not $way -or $over -or $restart) { continue }
            $result = Move-Tiles $grid $way
            if (-not $result.moved) { continue }
            $grid = $result.grid; $score += $result.gain; Add-Tile $grid; $change = $true; $note = ''
            if ($result.gain) { Play 'merge' }
            if (-not $won -and $grid -contains 2048) { $won = $true; $note = 'You made 2048! Keep going if you like.'; Play 'big' }
            if (Test-Stuck $grid) {
                $over = $true
                $new = Save-Score '2048' $score
                $note = "$(if ($new) { 'NEW BEST!' } else { 'No moves left.' }) Score $score. Enter = again, Esc = back"; Play $(if ($new) { 'best' } else { 'lost' })
            }
        }
        if ($g.fresh) { $change = $true }
        if ($change) {
            $change = $false
            for ($i = 0; $i -lt 16; $i++) {
                $v = $grid[$i]; $top = 3 + 5 * [int][Math]::Floor($i / 4); $left = 17 + 12 * ($i % 4)
                $paint = if (-not $v) { "$($C.bar)$($C.dim)" } else {
                    $rgb = if ($TileRgb[$v]) { $TileRgb[$v] } else { '90;60;160' }
                    "$E[48;2;${rgb}m$(if ($v -le 4) { "$E[38;2;60;55;50m" } else { "$E[38;2;255;255;255m" })$(if ($v -eq 128 -or $v -ge 256 -and $v -le 2048) { "$E[38;2;40;30;0m" })" }
                $word = if ($v) { "$v" } else { '' }
                $middle = (' ' * [int][Math]::Floor((10 - $word.Length) / 2) + $word).PadRight(10)
                for ($r = 0; $r -lt 4; $r++) { Put $g ($top + $r) $left "$paint$(if ($r -eq 1) { $middle } else { ' ' * 10 })" }
            }
        }
        Put-Head $g "Score $score    Best $([Math]::Max($best, $score))"
        Put-Message $g $note
        Show-Cells $g
        Start-Sleep -Milliseconds 15
    }
    [void](Save-Score '2048' $score)
}

# ---------------------------------------------------------------- minesweeper
function New-Field([int]$wide, [int]$tall, [int]$mines) {
    $n = $wide * $tall
    @{ wide = $wide; tall = $tall; mines = $mines; mine = (New-Object bool[] $n); open = (New-Object bool[] $n); flag = (New-Object bool[] $n)
       near = (New-Object int[] $n); placed = $false; left = $n - $mines; dead = -1 }
}
function Get-Around($f, [int]$p) {
    $x = $p % $f.wide; $y = [int][Math]::Floor($p / $f.wide)
    for ($j = [Math]::Max(0, $y - 1); $j -le [Math]::Min($f.tall - 1, $y + 1); $j++) {
        for ($i = [Math]::Max(0, $x - 1); $i -le [Math]::Min($f.wide - 1, $x + 1); $i++) { $q = $j * $f.wide + $i; if ($q -ne $p) { $q } }
    }
}
function Set-Mines($f, [int]$first) {
    # The mines go down after the first square is chosen, and never on it or next to it.
    $keep = @{ $first = $true }; foreach ($q in Get-Around $f $first) { $keep[$q] = $true }
    $free = New-Object Collections.Generic.List[int]
    for ($i = 0; $i -lt $f.mine.Count; $i++) { if (-not $keep[$i]) { $free.Add($i) } }
    for ($k = 0; $k -lt $f.mines -and $free.Count; $k++) {
        $r = Get-Random -Maximum $free.Count; $p = $free[$r]; $free.RemoveAt($r)
        $f.mine[$p] = $true; foreach ($q in Get-Around $f $p) { $f.near[$q]++ }
    }
    $f.placed = $true
}
function Open-Square($f, [int]$p) {
    if ($f.flag[$p] -or $f.open[$p] -or $f.dead -ge 0) { return }
    if (-not $f.placed) { Set-Mines $f $p }
    if ($f.mine[$p]) { $f.dead = $p; return }
    $todo = New-Object Collections.Generic.Stack[int]; $todo.Push($p)
    while ($todo.Count) {
        $q = $todo.Pop(); if ($f.open[$q] -or $f.flag[$q]) { continue }
        $f.open[$q] = $true; $f.left--
        if (-not $f.near[$q]) { foreach ($n in Get-Around $f $q) { if (-not $f.open[$n]) { $todo.Push($n) } } }
    }
}
function Open-Around($f, [int]$p) {
    # On an open number with that many flags around it: opens the other squares next to it.
    $around = @(Get-Around $f $p)
    if (@($around | Where-Object { $f.flag[$_] }).Count -ne $f.near[$p]) { return }
    foreach ($q in $around) { Open-Square $f $q }
}
$MineLevels = @{ 1 = @(9, 9, 10, 'Easy'); 2 = @(16, 16, 40, 'Medium'); 3 = @(30, 16, 99, 'Hard') }
$NumberRgb = '', '90;160;255', '80;200;100', '255;90;90', '180;120;255', '230;140;50', '60;200;200', '230;230;230', '160;160;160'

function Start-Mines {
    $g = New-Game 'Minesweeper' 'Arrows  Space = open  F = flag  1 2 3 = size'
    $level = 1; $drawn = 1; $restart = $true; $clock = New-Object Diagnostics.Stopwatch
    while ($true) {
        if ($restart) {
            $shape = $MineLevels[$level]; $f = New-Field $shape[0] $shape[1] $shape[2]
            $at = [int]([Math]::Floor($f.tall / 2) * $f.wide + [Math]::Floor($f.wide / 2))
            $clock.Reset(); $state = 'play'; $restart = $false; $change = $true; $best = [int](Get-Scores)["mines$level"]
            $note = "$($shape[3]): the first square you open is always safe"
        }
        $keys = @(Read-Game $g); if ($g.quit) { break }
        foreach ($key in $keys) {
            $x = $at % $f.wide; $y = [int][Math]::Floor($at / $f.wide); $change = $true
            $digit = "$($key.KeyChar)"
            if ($digit -match '^[123]$') { $level = [int]$digit; $restart = $true; break }
            switch ($key.Key) {
                'UpArrow' { $at = (($y + $f.tall - 1) % $f.tall) * $f.wide + $x }
                'DownArrow' { $at = (($y + 1) % $f.tall) * $f.wide + $x }
                'LeftArrow' { $at = $y * $f.wide + ($x + $f.wide - 1) % $f.wide }
                'RightArrow' { $at = $y * $f.wide + ($x + 1) % $f.wide }
                'F' { if ($state -eq 'play' -and -not $f.open[$at]) { $f.flag[$at] = -not $f.flag[$at] } }
                'Spacebar' { if ($state -eq 'play') { if ($f.open[$at]) { Open-Around $f $at } else { Open-Square $f $at; $note = '' } } }
                'Enter' { if ($state -ne 'play') { $restart = $true } elseif ($f.open[$at]) { Open-Around $f $at } else { Open-Square $f $at; $note = '' } }
            }
            if ($restart) { break }
        }
        if ($restart) { continue }
        if ($state -eq 'play') {
            if ($f.placed -and -not $g.paused) { $clock.Start() } else { $clock.Stop() }
            if ($f.dead -ge 0) { $state = 'lost'; $clock.Stop(); $note = 'BOOM! Enter = again, Esc = back'; $change = $true; Play 'boom' }
            elseif (-not $f.left) {
                $state = 'won'; $clock.Stop(); $seconds = [Math]::Max(1, [int][Math]::Floor($clock.Elapsed.TotalSeconds))
                $new = Save-Score "mines$level" $seconds -Low
                if ($new) { $best = $seconds }
                $note = "$(if ($new) { 'NEW BEST TIME!' } else { 'You won.' }) $seconds s. Enter = again, Esc = back"; $change = $true; Play $(if ($new) { 'best' } else { 'won' })
            }
        }
        $span = 2 * $f.wide; $left = [int][Math]::Floor((80 - $span - 3) / 2) + 1; $top = [int][Math]::Floor((20 - $f.tall) / 2) + 3
        if ($drawn -ne $level) { $drawn = $level; if (-not $g.fresh) { $g.size = ''; continue } }      # another size of board: start from a clean screen
        if ($g.fresh) { Put-Frame $g ($top - 1) $left ($span + 1) $f.tall; $change = $true }
        if ($change) {
            $change = $false
            for ($y = 0; $y -lt $f.tall; $y++) {
                $row = ''
                for ($x = 0; $x -lt $f.wide; $x++) {
                    $p = $y * $f.wide + $x
                    $mark = if ($f.open[$p]) { if ($f.near[$p]) { "$($f.near[$p])" } else { ' ' } }
                        elseif ($state -ne 'play' -and $f.mine[$p]) { '*' } elseif ($f.flag[$p]) { 'P' } else { [string][char]0x00B7 }
                    $paint = if ($f.open[$p]) { if ($f.near[$p]) { Get-Tone "$E[38;2;$($NumberRgb[$f.near[$p]])m" } else { '' } }
                        elseif ($mark -eq '*') { $C.red } elseif ($mark -eq 'P') { $C.highlight } else { $C.dim }
                    $back = if ($p -eq $f.dead) { "$E[48;2;160;30;30m" } elseif (-not $f.open[$p]) { $C.bar } else { $C.black }
                    if ($p -eq $at) { $back = $C.flash; $paint = '' }
                    $row += "$back$paint $mark"
                }
                Put $g ($top + $y) ($left + 1) "$row$($C.black) "
            }
        }
        $flags = 0; foreach ($v in $f.flag) { if ($v) { $flags++ } }
        Put-Head $g "Mines $($f.mines - $flags)    Time $([int][Math]::Floor($clock.Elapsed.TotalSeconds))s    Best $(if ($best) { "${best}s" } else { '-' })"
        Put-Message $g $note
        Show-Cells $g
        Start-Sleep -Milliseconds 15
    }
}
