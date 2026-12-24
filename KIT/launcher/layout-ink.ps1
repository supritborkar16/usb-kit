# The main menu of Ink: the menu, one moving picture, and boxes with your own things. layouts.ps1 loads this file.
# Its colours are in $Layouts in layouts.ps1. To add a picture: a case in KitGrid.Picture in layout-grid.ps1, and a name here.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$InkPictures = [ordered]@{ koi = 'Two koi'; dragon = 'Ink dragon'; circle = 'Circle that turns'; logo = 'Only the logo'; mountains = 'Mountains'; sea = 'Sea' }
$InkBoxes = [ordered]@{ tasks = 'Next tasks'; new = 'Quick new task'; did = 'Last things you did'; timer = 'Focus timer'; words = 'My own words'; empty = 'Empty' }
$InkMinutes = 25      # one round of the focus timer

# ---------------------------------------------------------------- the picture
function Get-InkPicture {
    # The one on show: the last one you looked at, else the one you kept.
    foreach ($id in $script:InkNow, $Set.layoutPicture) { if ($id -and $InkPictures.Contains("$id")) { return "$id" } }
    'koi'
}
function Show-InkArt($g, $row, $col, $rows, $cols, $t, $p) {
    $kind = Get-InkPicture; $bits = $null; $c = $script:T.ink
    if ($kind -eq 'logo') {
        $a = try { Get-Agent } catch { @{ id = ''; name = 'Kit' } }
        $kind = if ($a.id -in 'claude', 'codex', 'opencode', 'grok') { $a.id } else { 'letter' }
        # Your own agent gets its first letter.
        if ($kind -eq 'letter') { [void](Get-BigWord 'A'); $bits = [string[]]$script:Letters["$($a.name)".Substring(0, 1).ToUpperInvariant()] }
    }
    $g.Picture($kind, $row, $col, $rows, $cols, $t, $c.back, $c.ink, $c.main, $p, $bits)
}

# ---------------------------------------------------------------- the boxes
function Get-InkBoxIds { $all = @("$($Set.inkBoxes)".Split(',') | Where-Object { $InkBoxes.Contains($_) }); while ($all.Count -lt 2) { $all += 'empty' }; $all[0..1] }
function Format-InkTime($at) {
    $en = [Globalization.CultureInfo]::InvariantCulture
    switch (([DateTime]::Today - $at.Date).Days) { 0 { $at.ToString('HH:mm') } 1 { 'Yesterday' } default { $at.ToString('d MMM', $en) } }
}
function Get-InkDone {
    # The last things you did, newest first: what Ctrl + Space opened, and what handoff.ps1 noted.
    $kinds = @{ Action = 'Opened'; Setting = 'Settings:'; Agent = 'Opened'; Project = 'Project'; Script = 'Ran'; Routine = 'Protocol'; Plugin = 'Plugin' }
    $all = @(foreach ($r in @(Get-Recent | Select-Object -First 8)) {
        $kind, $id = "$($r.id)".Split(':', 2); $at = Get-StampTime $r.at
        if (-not $kinds[$kind] -or $at -eq [DateTime]::MinValue) { continue }
        $name = if ($kind -eq 'Project') { Split-Path -Leaf $id } elseif ($id -ceq $id.ToUpper() -and $id.Length -gt 1) { $id.Substring(0, 1) + $id.Substring(1).ToLower() } else { $id }
        @{ at = $at; text = "$($kinds[$kind]) $name" }
    })
    $h = Get-Handoff
    if ($h) {
        $at = Get-StampTime $h.at; $n = 0
        $more = @(if ($h.lastName) { "Worked on $($h.lastName)" }) + @($h.finished | Where-Object { $_ } | ForEach-Object { "Finished $_" }) + @($h.ideas | Where-Object { $_ } | ForEach-Object { "New idea: $_" })
        if ($at -ne [DateTime]::MinValue) { $all += @($more | ForEach-Object { @{ at = $at.AddMilliseconds(-$n++); text = $_ } }) }
    }
    @($all | Sort-Object { $_.at } -Descending | Select-Object -First 8)
}
function Read-InkData($d) {
    # Reads the task folders, your tasks and what you did last. After the first drawing, so a slow stick does not hold up the menu.
    $d.folders = @(try { Get-Tasks } catch { }); $d.todo = @(try { Get-Missions -Open } catch { }); $d.did = @(try { Get-InkDone } catch { })
    try { $i = New-Object IO.DriveInfo $Drive; $d.free = "Stick: $([int]($i.AvailableFreeSpace / 1GB)) GB free" } catch { $d.free = '' }
    $d.loaded = $true
}
function Get-InkRows($d, $id, $wide, $most) {
    # The rows of a box: a small word, the text, and $true for red. $most = how many rows fit.
    if (-not $d.loaded) { return , @(, @('', '')) }
    $rows = New-Object Collections.ArrayList; $add = { param($a, $b, $hot) [void]$rows.Add(@("$a", "$b", [bool]$hot)) }; $list = [Math]::Max(1, $most - 1)
    switch ($id) {
        'agent' {
            foreach ($f in @($d.folders | Sort-Object { -not $_.state } | Select-Object -First $list)) {
                $name = $f.name -replace '^\d+ ', ''
                if ($f.state) { & $add 'Ready' "$name, look at it" $true } else { & $add "$($f.count) file$(if ($f.count -ne 1) { 's' })" $name }
            }
            if ($d.folders) { & $add 'T, D' 'all task folders' } else { & $add '' 'Nothing is waiting. All calm here.'; & $add 'T, D' 'give your agent something to do' }
        }
        'tasks' {
            foreach ($m in @($d.todo | Select-Object -First $list)) { $n = Get-Days $m.due; $due = "$(Format-Due $m.due)"; & $add $(if ($due) { $due.Substring(0, 1).ToUpper() + $due.Substring(1) } else { 'Some day' }) $m.text ($null -ne $n -and $n -le 1) }
            if ($d.todo) { & $add 'T, M' "all your tasks, $($d.todo.Count) open" } else { & $add '' 'No tasks. Enjoy the quiet.'; & $add 'T, M' 'add one' }
        }
        'new' {
            $e = $d.edit
            if ($e.kind -eq 'task') { & $add '' "$Arrow $(Get-InkTail $e.text ($wide - 4))_" $true; & $add 'Enter' 'then you choose the day' }
            elseif ($e.kind -eq 'when') { & $add '' $e.task; & $add 'When' "$(Get-InkTail $e.text ($wide - 12))_" $true; & $add '' $(if ($e.note) { $e.note } else { 'today, tomorrow, fri, 30 dec. Enter = no day' }) }
            else { & $add 'N' 'type what you have to do'; if ($d.saved) { & $add '' "Saved: $($d.saved)" } }
        }
        'did' {
            foreach ($x in @($d.did | Select-Object -First $list)) { & $add (Format-InkTime $x.at) $x.text }
            if ($d.did) { & $add 'T, L' 'go on where you stopped' } else { & $add '' 'Nothing yet. This fills up by itself.' }
        }
        'timer' {
            if ($script:Timer) {
                $left = $script:Timer.end - [DateTime]::Now; if ($left.TotalSeconds -lt 0) { $left = [TimeSpan]::Zero }
                & $add 'Now' $script:Timer.name; & $add 'Left' "$([int][Math]::Floor($left.TotalMinutes)):$($left.Seconds.ToString('00'))" $true; & $add 'F' 'stop it'
            } else { & $add 'F' "start $InkMinutes quiet minutes"; & $add '' 'It tells you when the time is up.' }
        }
        'words' {
            if ($d.edit.kind -eq 'words') { foreach ($l in @(Get-Wrapped "$($d.edit.text)_" $wide | Select-Object -Last $list)) { & $add '' $l $true }; & $add 'Enter' 'keep it' }
            else {
                if ($Set.inkWords) { foreach ($l in @(Get-Wrapped $Set.inkWords $wide | Select-Object -First $list)) { & $add '' $l } } else { & $add '' 'Room for a line of your own.' }
                & $add 'E' $(if ($Set.inkWords) { 'change this text' } else { 'write it' })
            }
        }
        default { & $add 'X' 'put something of your own here' }
    }
    , @($rows | Select-Object -First $most)
}
function Get-InkTail($text, $n) { if ($text.Length -gt $n) { $text.Substring($text.Length - $n) } else { $text } }
function Show-InkBox($g, $d, $row, $col, $wide, $end, $title, $id, $on) {
    # A title, a line, and a row on every second line. $on = this one is being chosen with X.
    $c = $d.c
    if ($on) { $g.Fill($row, $col - 1, 1, $wide + 2, $c.bar); $g.Text($row, $col, "$([char]0x25C4) $title $Arrow", $c.main); $g.End($row, $col + $wide, "$($d.choose.at + 1) of 2", $c.soft) }
    else { $g.Text($row, $col, $title, $c.ink) }
    $g.Text($row + 1, $col, $HLine * $wide, $c.line)
    $rows = Get-InkRows $d $id $wide ([Math]::Max(1, [int][Math]::Floor(($end - $row - 2) / 2)))
    $long = 0; foreach ($r in $rows) { $long = [Math]::Max($long, $r[0].Length) }
    $in = if ($long) { [Math]::Max(7, $long + 3) } else { 0 }
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $a, $b, $hot = $rows[$i]; $r = $row + 3 + 2 * $i
        # A row without a small word uses the full width.
        $at = if ($a) { $in } else { 0 }
        $g.Text($r, $col, $a, $(if ($hot -or $a.Length -eq 1) { $c.main } else { $c.soft })); $g.Text($r, $col + $at, (Get-Short $b ($wide - $at)), $(if ($hot -and -not $a) { $c.main } else { $c.ink }))
    }
}

# ---------------------------------------------------------------- the page
function Show-InkMenu($g, $d, $row, $col, $gap, $wide) {
    $c = $d.c; $info = $wide - 22 -ge 12
    for ($i = 0; $i -lt $d.nav.Count; $i++) {
        $m = $d.by[$d.nav[$i][0]]; $r = $row + $gap * $i; $on = $m.pick -eq $d.sel
        if ($on) { $g.Fill($r, $col - 2, 1, $wide + 2, $c.bar) }
        $g.Text($r, $col, $(if ($on) { $Arrow } else { $m.key }), $c.main)
        $g.Text($r, $col + 4, (Get-Short $m.name 15), $(if ($on -and $d.flash) { $c.main } else { $c.ink }))
        if ($info) { $g.Text($r, $col + 20, (Get-Short $m.info ($wide - 21)), $c.soft) }
    }
}
function Show-InkName($g, $d, $row, $col, $wide) {
    # Big letters when they fit, else spaced ones on one line.
    if (-not $d.word) { $d.word = [string[]](Get-BigWord $d.name) }
    if ($d.word[0].Trim() -and $d.word[0].Length -le $wide) { $g.Big($row, $col, $d.word, $d.c.ink, [KitGrid]::Mix($d.c.back, $d.c.ink, 0.25)) }
    else { $s = $d.name.ToCharArray() -join '  '; $g.Text($row + 3, $col, $s.Substring(0, [Math]::Min($wide, $s.Length)), $d.c.ink) }
}
function Show-InkChooser($g, $d, $row, $col, $wide) {
    $c = $d.c; $id = Get-InkPicture; $name = $InkPictures[$id]
    $g.Text($row, $col, [string][char]0x25C4, $c.main); $g.Text($row, $col + 3, $name, $c.ink); $g.Text($row, $col + 22, $Arrow, $c.main)
    $keep = $id -eq $Set.layoutPicture
    $g.Text($row + 1, $col + 3, $(if ($wide -ge 48) { "C  change it      $(if ($keep) { 'this one is your default' } else { 'K  keep it as the default' })" } else { "C change  $(if ($keep) { 'your default' } else { 'K keep it' })" }), $c.soft)
}
function Show-InkKeys($g, $d, $row, $col, $wide, $lines) {
    # The keys that are not in the menu, spread over the width. A lower window gives them two lines.
    $c = $d.c; $all = @(, @('Ctrl+Space', 'Search')) + @($d.letters | ForEach-Object { , @($_.key, $_.name) }) + @(, @('C', 'Picture')) + @(, @('0', 'Shut down'))
    $each = [int][Math]::Ceiling($all.Count / $lines)
    for ($l = 0; $l -lt $lines; $l++) {
        $part = @($all | Select-Object -Skip ($l * $each) -First $each); $used = 0; foreach ($k in $part) { $used += $k[0].Length + 1 + $k[1].Length }
        $gap = [Math]::Max(1, [Math]::Min(10, [Math]::Floor(($wide - $used) / [Math]::Max(1, $part.Count - 1)))); $q = $col
        foreach ($k in $part) { $g.Text($row + $l, $q, $k[0], $c.main); $g.Text($row + $l, $q + $k[0].Length + 1, $k[1], $c.ink); $q += $k[0].Length + 1 + $k[1].Length + $gap }
    }
}
function Get-InkLine($d, $id) {
    # One box as one line, for windows without room for boxes.
    if (-not $d.loaded) { return '' }
    if ($id -eq 'agent') {
        $n = @($d.folders | Where-Object { $_.state }).Count
        if ($n) { "$n finished task$(if ($n -ne 1) { 's' }) to look at: T, then D" } elseif ($d.folders) { "$($d.folders.Count) task folder$(if ($d.folders.Count -ne 1) { 's' }) waiting for your agent: T, then D" } else { 'Nothing is waiting for your agent.' }
    } elseif ($d.todo) { $m = $d.todo[0]; "Next: $($m.text)$(if ($m.due) { ", $(Format-Due $m.due)" })" } else { 'No tasks. Enjoy the quiet.' }
}
function Show-InkLook($g, $d) {
    # Everything but the picture. Works out where things go from the size of the window, so it always fills it.
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $d.boxes = $false
    if ($d.nav.Count -ne $d.list.Count - 1) { $d.nav.Clear(); foreach ($m in $d.list) { if ($m.key -ne '0') { $d.nav.Add([int[]]@($m.pick)) } } }      # Shut down is in the line below
    $count = $d.nav.Count      # one more row in $Menu needs nothing here
    $calm = Get-LevelInk $d $c.soft; $time = "$($d.day), $($d.clock)$(if ($d.timer) { "     $($d.timer)" })"
    if ($W -ge 160 -and $H -ge 42) {
        # Large: menu, two boxes and the picture side by side.
        $L = [int]($W * 0.042); $in = $W - 2 * $L; $wide = [Math]::Min(54, [int]($in * 0.265)); $x2 = $L + $wide + [Math]::Max(6, [int]($in * 0.057)); $x3 = $x2 + $wide + 6
        $gap = if ($H -ge 58) { 3 } else { 2 }; $top = if ($H -ge 48) { 14 } else { 12 }; $low = $top + $count * $gap + 2; $end = $H - 5
        $g.Text(1, $L, $time, $c.ink); $g.Text(1, $x2, (Get-Short $d.status ($W - $L - $x2 - 24)), $calm); $g.End(1, $W - $L, "$($d.free)", $c.soft); $g.Text(3, $L, $HLine * $in, $c.line)
        Show-InkName $g $d 5 $L ($x3 - $L - 4)
        Show-InkMenu $g $d $top $L $gap $wide
        $ids = if ($d.choose) { $d.choose.ids } else { @(Get-InkBoxIds) }; $d.boxes = $true
        Show-InkBox $g $d $low $L $wide $end 'Waiting for your agent' 'agent' $false
        Show-InkBox $g $d ($top - 1) $x2 $wide ($low - 1) $InkBoxes[$ids[0]] $ids[0] ($d.choose -and $d.choose.at -eq 0)
        Show-InkBox $g $d $low $x2 $wide ($end - 1) $InkBoxes[$ids[1]] $ids[1] ($d.choose -and $d.choose.at -eq 1)
        $g.Text($end - 1, $x2, $(if ($d.choose) { 'Left/Right change   Up/Down other box   Enter keep' } else { 'X  change what is in these boxes' }), $(if ($d.choose) { $c.main } else { $c.soft }))
        $d.box = @(5, $x3, ($H - 23), ($W - $L - $x3)); $r = $H - 17
        Show-InkChooser $g $d $r ($x3 + 8) ($W - $L - $x3 - 8)
        $bar = [Math]::Max(10, [Math]::Min(40, $W - $L - $x3 - 30)); $r += 3
        foreach ($m in @(, @('Processor', $d.cpu)) + @(, @('Memory', $d.mem)) + @(if ($null -ne $d.power) { , @('Battery', $d.power) }) + @(, @('Stick used', $d.usb))) {
            $r += 2; if ($r -ge $H - 4) { break }
            $n = [int]($bar * [Math]::Max(0, [Math]::Min(100, [int]$m[1])) / 100)
            $g.Text($r, $x3 + 8, $m[0], $c.soft); $g.Text($r, $x3 + 21, $Block * $n, $c.ink); $g.Text($r, $x3 + 21 + $n, $Shade * ($bar - $n), $c.line); $g.Text($r, $x3 + 23 + $bar, (Get-Percent $m[1]), $c.ink)
        }
        $g.Text($H - 4, $L, $HLine * $in, $c.line); Show-InkKeys $g $d ($H - 2) $L $in 1
    } elseif ($W -ge 100 -and $H -ge 15 + 2 * $count) {
        # Medium: menu and picture, and the boxes as two lines.
        $L = 4; $in = $W - 8; $wide = 48; $x = $L + $wide + 6; $gap = [Math]::Max(2, [Math]::Min(3, [int][Math]::Floor(($H - 17) / $count)))
        $g.Text(1, $L, $time, $c.ink); $g.Text(1, $x, (Get-Short $d.status ($W - 4 - $x)), $calm)
        Show-InkName $g $d 3 $L 52
        Show-InkMenu $g $d 10 $L $gap $wide
        $r = 10 + $count * $gap; if ($r + 2 -lt $H - 4) { $r++ }
        if ($r -lt $H - 5) { $g.Text($r, $L, (Get-Short (Get-InkLine $d 'agent') $wide), $c.mid); $r++ }
        if ($r -lt $H - 4) { $g.Text($r, $L, (Get-Short (Get-InkLine $d 'tasks') $wide), $c.mid) }
        $d.box = @(3, $x, ($H - 10), ($W - 4 - $x)); Show-InkChooser $g $d ($H - 6) ($x + 2) ($W - 6 - $x)
        $g.Text($H - 4, $L, $HLine * $in, $c.line); Show-InkKeys $g $d ($H - 2) $L $in 1
    } else {
        # Small: the same, closer together. Without room for a picture the menu has the window for itself.
        $L = 3; $in = $W - 6; $art = $W -ge 76; $wide = if ($art) { 42 } else { [Math]::Min(48, $in) }; $x = $L + $wide + 2; $gap = [Math]::Max(1, [Math]::Min(2, [int][Math]::Floor(($H - 10) / $count)))
        $g.Text(0, $L, $d.name, $c.main); $g.End(0, $W - $L, "$($d.date), $($d.clock)", $c.soft)
        Show-InkMenu $g $d 2 $L $gap $wide
        $r = 2 + $count * $gap; if ($r -lt $H - 7) { $r++ }
        $lines = @(if ($d.timer) { , @($d.timer, $c.main) }; , @($d.status, $calm)) + @(, @((Get-InkLine $d 'agent'), $c.mid)) + @(, @((Get-InkLine $d 'tasks'), $c.mid))
        foreach ($n in $lines) { if ($r -ge $H - 4) { break }; $room = if ($art -and $r -lt $H - 7) { $wide } else { $in }; $g.Text($r, $L, (Get-Short $n[0] $room), $n[1]); $r++ }
        $d.box = if ($art) { @(2, $x, ($H - 13), ($W - 3 - $x)) } else { $null }
        if ($art) { Show-InkChooser $g $d ($H - 10) $x ($W - 3 - $x) }
        $g.Text($H - 4, $L, $HLine * $in, $c.line); Show-InkKeys $g $d ($H - 3) $L $in 2
    }
    if (-not $d.boxes) { $d.choose = $null; $d.edit = $null }
}

# ---------------------------------------------------------------- the keys: C and K for the picture, X for the boxes, N, E and F inside them
function Test-InkBox($d, $id) { $d.boxes -and @(Get-InkBoxIds) -contains $id }
function Read-InkKey($d, $key) {
    # $true = the key was for this page.
    if ($d.edit) { Read-InkEdit $d $key; return $true }
    if ($d.choose) {
        $x = $d.choose; $now = $x.ids[$x.at]
        switch ("$($key.Key)") {
            { $_ -in 'LeftArrow', 'RightArrow' } { $x.ids[$x.at] = Get-Next $InkBoxes.Keys $now $(if ($_ -eq 'LeftArrow') { -1 } else { 1 }); Play 'move' }
            { $_ -in 'UpArrow', 'DownArrow', 'Tab', 'X' } { $x.at = 1 - $x.at; Play 'move' }
            'Enter' { $Set.inkBoxes = $x.ids -join ','; $d.choose = $null; Save-Settings }
            'Escape' { $d.choose = $null }
        }
        return $true
    }
    switch ("$($key.KeyChar)".ToUpperInvariant()) {
        'C' { $script:InkNow = Get-Next $InkPictures.Keys (Get-InkPicture) 1; Play 'move'; return $true }
        'K' { $Set.layoutPicture = Get-InkPicture; Save-Settings; Show-Note 'KEPT' "$($InkPictures[$Set.layoutPicture]) is your picture from now on."; [void](Update-LayoutData $d); return $true }
        'X' { if ($d.boxes) { $d.choose = @{ at = 0; ids = @(Get-InkBoxIds) } } else { Show-Note 'NO ROOM' 'The boxes show up in a bigger window, such as full screen.'; [void](Update-LayoutData $d) }; return $true }
        'N' { if (Test-InkBox $d 'new') { $d.saved = $null; $d.edit = @{ kind = 'task'; text = '' }; return $true } }
        'E' { if (Test-InkBox $d 'words') { $d.edit = @{ kind = 'words'; text = "$($Set.inkWords)" }; return $true } }
        'F' {
            if (Test-InkBox $d 'timer') {
                $script:Timer = if ($script:Timer) { $null } else { @{ name = 'Focus'; end = [DateTime]::Now.AddMinutes($InkMinutes) } }
                [void](Update-LayoutData $d); return $true
            }
        }
    }
    $false
}
function Read-InkEdit($d, $key) {
    # Typing inside a box. Esc leaves everything as it was.
    $e = $d.edit; $e.note = $null
    if ($key.Key -eq 'Escape') { $d.edit = $null; return }
    if ($key.Key -eq 'Backspace') { if ($e.text) { $e.text = $e.text.Substring(0, $e.text.Length - 1) }; return }
    if ($key.Key -eq 'Enter') {
        $text = ($e.text -replace '\s+', ' ').Trim()
        switch ($e.kind) {
            'words' { $Set.inkWords = $text; $d.edit = $null; Save-Settings }
            'task' { $d.edit = if ($text) { @{ kind = 'when'; task = $text; text = '' } } else { $null } }
            'when' {
                $due = Read-Due $text
                if ($null -eq $due) { $e.note = 'I could not read that day. Try: fri, or 30 dec' }
                else { New-Mission $e.task $due; $d.saved = $e.task; $d.edit = $null; Update-Watch; $d.todo = @(Get-Missions -Open) }
            }
        }
        return
    }
    $new = if ($key.Key -eq 'V' -and $key.Modifiers -band [ConsoleModifiers]::Control) { try { Add-Type -AssemblyName System.Windows.Forms; [Windows.Forms.Clipboard]::GetText() -replace '\s+', ' ' } catch { '' } } elseif ([int]$key.KeyChar -ge 32) { "$($key.KeyChar)" } else { '' }
    $e.text = "$($e.text)$($new -replace '[\x00-\x1f\x7f-\x9f]', '')"; if ($e.text.Length -gt 200) { $e.text = $e.text.Substring(0, 200) }
}
