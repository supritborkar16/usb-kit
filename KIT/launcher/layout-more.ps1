# The whole themes with a moving picture: Reactor refined, Prompt first, Orbit, Preview pane, Film poster and Deck. layouts.ps1 loads this file.
# Show-...Look draws a page in $g from $d (see New-LayoutData), for any window from 76 x 20. Show-...Art paints what moves. Colours: layouts.ps1. Scenes: layout-scenes.ps1.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$BoxRound = "$([char]0x256D)$HLine$([char]0x256E)$([char]0x2502)$([char]0x2570)$([char]0x256F)"
$BackArrow = [string][char]0x25C4; $DotMark = [string][char]0x25CF; $DotSmall = [string][char]0x00B7

# ---------------------------------------------------------------- what they share
function Set-LookNav($d, $rows) { $d.nav.Clear(); foreach ($r in $rows) { $d.nav.Add([int[]]@($r | ForEach-Object { $_.pick })) } }
function Get-LookRows($d) { if (-not $d.rows) { $d.rows = @($d.list | Where-Object { $_.key -ne '0' }) }; $d.rows }      # Shut down is in the line with keys
function Show-LookName($g, $d, $row, $col, $wide, $from, $to, [string]$Text = $d.name, [switch]$Mid, [switch]$Flat) {
    # Big letters when they fit, else spaced ones on one line. Returns how many rows it took.
    if (-not $d.cache["w$Text"]) { $d.cache["w$Text"] = [string[]](Get-BigWord $Text) }
    $w = $d.cache["w$Text"]; $n = $w[0].Length
    if (-not $Flat -and $w[0].Trim() -and $n -le $wide) { $g.Big($row, $(if ($Mid) { $col + [int][Math]::Floor(($wide - $n) / 2) } else { $col }), $w, $from, $to); return 6 }
    $s = $Text.ToUpper().ToCharArray() -join ' '; if ($s.Length -gt $wide) { $s = Get-Short $Text $wide }
    if ($Mid) { $g.Mid($row, $col, $wide, $s, $from) } else { $g.Text($row, $col, $s, $from) }
    1
}
function Show-LookBar($g, $row, $col, $wide, $n, $on, $off) {
    $k = [int]($wide * [Math]::Max(0, [Math]::Min(100, [int]$n)) / 100); $g.Text($row, $col, $Block * $k, $on); $g.Text($row, $col + $k, $Shade * ($wide - $k), $off)
}
function Show-LookLine($g, $d, $row, $items, $ink, $key, $onInk, $onBack, $most) {
    # Menu items next to each other in the middle, the chosen one marked. Returns nothing. $most = the most space between two.
    $long = 0; foreach ($m in $items) { $long += $m.name.Length + 2 }
    if ($long + 2 * $items.Count -gt $g.W - 4) { $items = @($items | ForEach-Object { @{ pick = $_.pick; key = $_.key; name = $_.name.Split(' ')[0] } }); $long = 0; foreach ($m in $items) { $long += $m.name.Length + 2 } }      # narrow: first words only
    $gap = [Math]::Max(2, [Math]::Min($most, [int][Math]::Floor(($g.W - 4 - $long) / [Math]::Max(1, $items.Count - 1)))); $q = [int][Math]::Floor(($g.W - $long - $gap * ($items.Count - 1)) / 2)
    foreach ($m in $items) {
        $s = "$($m.key) $($m.name)"
        if ($m.pick -eq $d.sel) { $g.Text($row, $q - 1, " $s ", $(if ($d.flash) { $onBack } else { $onInk }), $(if ($d.flash) { $onInk } else { $onBack })) }
        else { $g.Text($row, $q, $m.key, $key); $g.Text($row, $q + 2, $m.name, $ink) }
        $q += $s.Length + $gap
    }
}
function Get-LookTime($d) { "$($d.date), $($d.clock)$(if ($d.timer) { "     $($d.timer)" })" }
function Get-LookSeconds($t) { if ($Set.animations) { $t } else { 60.0 } }      # without animations a scene shows how it ends
function Get-ChangeKey($d) { if ($d.look.typing) { 'Tab' } else { 'C' } }

# ---------------------------------------------------------------- Reactor refined
$CoreLines = [ordered]@{ due = 'Next deadline'; agent = 'Your agent'; stick = 'Stick and backup'; last = 'Where you stopped' }
function Get-BackupLine($d) { if ($null -eq $d.backup) { 'No kit backup yet' } elseif ($d.backup -lt 1) { 'Backed up today' } else { "Last kit backup: $($d.backup) day$(if ($d.backup -ne 1) { 's' }) ago" } }
function Get-CoreLines($d, $kind) {
    # Three short lines of something you can use: a heading, the thing, and what to do with it.
    if (-not $d.loaded) { return @('', '', '') }
    switch ($kind) {
        'agent' {
            $done = @($d.folders | Where-Object { $_.state })
            if ($done) { "$($done.Count) result$(if ($done.Count -ne 1) { 's' }) ready"; ($done[0].name -replace '^\d+ ', ''); 'T, then D shows them' }
            elseif ($d.folders) { "$($d.folders.Count) task folder$(if ($d.folders.Count -ne 1) { 's' }) waiting"; ($d.folders[0].name -replace '^\d+ ', ''); 'T, then D shows them' }
            else { $d.agent; 'Nothing is waiting for your agent'; 'T, then D gives it something to do' }
        }
        'stick' { Get-BackupLine $d; $(if ($d.free) { "$($d.free), $(Get-Percent $d.usb) used" } else { "$(Get-Percent $d.usb) used" }); 'T, then U backs up the kit' }
        'last' { if ($d.did) { "Last time, $(Format-InkTime $d.did[0].at)"; $d.did[0].text; 'T, then L goes on from there' } else { 'Where you stopped'; 'Nothing yet. This fills up by itself.'; '' } }
        default {
            if ($d.todo) { $m = $d.todo[0]; $due = "$(Format-Due $m.due)"; $n = $d.todo.Count - 1; $(if ($due) { "Due $due" } else { 'Next task' }); $m.text; "$(if ($n) { "$n more. " })T, then M shows them" }
            else { 'No deadlines'; 'Enjoy the quiet'; 'T, then M adds a task' }
        }
    }
}
function Show-RefinedLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne $rows.Count) { Set-LookNav $d $rows }
    $n = $rows.Count; $big = $W -ge 100 -and $H -ge 26; $d.logo = $null; $under = @(Get-CoreLines $d (Get-Option 'under'))
    if ($big) {
        $gap = [Math]::Max(1, [Math]::Min(3, [int][Math]::Floor(($H - 16) / $n))); $y = [Math]::Max(0, [int][Math]::Floor(($H - 16 - $n * $gap) / 2))
        $high = [Math]::Min($H - 10, [int][Math]::Floor($W * 0.19)); $L = 3 + [int]($W * 0.01); $x = $L + 2 * $high + 5; $in = $W - $x - 3; $top = [Math]::Max(2, [int][Math]::Floor(($H - $high - 5) / 2))
        $d.box = @($top, $L, $high, (2 * $high)); $row = $y + 1
        switch (Get-Option 'top') {
            'clock' { [void](Show-LookName $g $d $row $x $in $c.glow $c.deep $d.clock.Replace(':', '.')) }
            'hello' { [void](Show-LookName $g $d $row $x $in $c.glow $c.deep 'HELLO') }
            'logo' { $d.logo = @($row, $x, 7, 14); $g.Text($row + 2, $x + 18, $d.name, $c.ink); $g.Text($row + 3, $x + 18, (Get-LookTime $d), $c.soft) }
            default { [void](Show-LookName $g $d $row $x $in $c.glow $c.deep) }
        }
        $g.Text($y + 8, $x, 'What do you need?', $c.warn); $first = $y + 10
        $r = $top + $high + 1
    } else {
        $gap = [Math]::Max(1, [Math]::Min(2, [int][Math]::Floor(($H - 10) / $n))); $high = [Math]::Max(6, [Math]::Min($H - 9, [int][Math]::Floor(($W - 52) / 2))); $x = $W - 47; $in = 45; $L = 2; $first = 4
        $d.box = @(1, $L, $high, (2 * $high)); $g.Text(1, $x, $d.name, $c.glow); $g.End(1, $W - 3, $d.clock, $c.soft); $g.Text(2, $x, 'What do you need?', $c.warn); $r = [Math]::Min($H - 6, 2 + $high)
    }
    $room = $x - $L - 2
    if ($under.Count -ge 3) { $g.Text($r, $L, (Get-Short $under[0] $room), $c.warn); $g.Text($r + 1, $L, (Get-Short $under[1] $room), $c.ink); $g.Text($r + 2, $L, (Get-Short $under[2] $room), $c.soft) }
    for ($i = 0; $i -lt $n; $i++) {
        $m = $rows[$i]; $q = $first + $i * $gap; $on = $m.pick -eq $d.sel
        if ($on) { $g.Fill($q, $x - 1, 1, [Math]::Min($in, 62), $(if ($d.flash) { $c.main } else { $c.bar })); $g.Text($q, $x, $Arrow, $c.main) }
        $g.Text($q, $x + 2, $m.key, $(if ($on) { $c.warn } else { $c.main })); $g.Text($q, $x + 5, $m.name, $(if ($on) { $c.white } else { $c.ink })); $g.Text($q, $x + 22, (Get-Short $m.info ([Math]::Min($in, 62) - 23)), $c.soft)
    }
    $q = $first + $n * $gap + $(if ($big -and $gap -gt 1) { 0 } else { 1 })
    if ($q -lt $H - 3) {
        $bar = [Math]::Min(18, [int](($in - 26) / 2)); if ($null -eq $d.power) { $b = 'Memory '; $v = $d.mem } else { $b = 'Battery'; $v = $d.power }
        if ($bar -ge 5) { $g.Text($q, $x, 'CPU', $c.soft); Show-LookBar $g $q ($x + 4) $bar $d.cpu $c.main $c.line; $z = $x + $bar + 8; $g.Text($q, $z, $b, $c.soft); Show-LookBar $g $q ($z + 8) $bar $v $c.main $c.line; $g.Text($q, $z + 9 + $bar, (Get-Percent $v), $c.soft) }
    }
    if ($d.level -ne 'calm') { $g.Text($H - 3, $x, (Get-Short $d.status $in), (Get-LevelInk $d $c.soft)) }
    Show-InkKeys $g $d ($H - 1) 3 ($W - 6) 1 $c.main $c.soft
}
function Show-RefinedArt($g, $row, $col, $rows, $cols, $t, $p) {
    $c = $script:T.ink; $s = Get-LookSeconds $t
    $g.Core($row, $col, $rows, $cols, $s, $c.main, $c.core, $c.hot)
    if ($g.Tag.logo) { $b = $g.Tag.logo; Show-ArtSlot $g 'logo' $b[0] $b[1] $b[2] $b[3] $s 1.0 }
}

# ---------------------------------------------------------------- Prompt first: you just type
$Flows = @{ night = 0x0b0716, 0x4a1f9e, 0xa03a9c; sunset = 0x1a0a1c, 0x8a2f4a, 0xd9783a; ocean = 0x04121e, 0x0b5a78, 0x2aa39a; aurora = 0x04100f, 0x12705a, 0x5a3aa8 }
function Read-TypeKey($d, $key) {
    # Typing on the main menu. $null = not mine, $true = done, a number = open that. The menu keys still work: one on its own opens its page, more letters make it a sentence.
    $char = $key.KeyChar; $code = [int]$char
    if ($key.Key -eq 'Enter') {
        if ($d.hold) { return [int]$d.hold.pick }
        $say = $d.text.Trim(); if (-not $say) { return $null }
        $script:LayoutText = $say; $d.item = @{ name = $d.agent; run = { Start-Agent $null $script:LayoutText } }; return 399
    }
    if ($key.Key -eq 'Escape') { $had = $d.text -or $d.hold; $d.text = ''; $d.hold = $null; $d.edit = $null; if ($had) { return $true }; return $null }
    if ($key.Key -eq 'V' -and $key.Modifiers -band [ConsoleModifiers]::Control) {
        $more = try { Add-Type -AssemblyName System.Windows.Forms; [Windows.Forms.Clipboard]::GetText() -replace '[\x00-\x1f\x7f-\x9f]+', ' ' } catch { '' }
        if ($d.hold) { $d.text = $d.hold.char; $d.hold = $null }
        $d.text += $more; $d.text = $d.text.Substring(0, [Math]::Min(400, $d.text.Length)); $d.edit = if ($d.text) { @{ kind = 'say' } } else { $null }; return $true
    }
    if ($key.Key -ne 'Backspace' -and ($code -lt 32 -or $code -eq 127)) { return $null }
    if ($d.hold) { $d.text = $d.hold.char; $d.hold = $null }
    if ($key.Key -eq 'Backspace') { if ($d.text) { $d.text = $d.text.Substring(0, $d.text.Length - 1) } }
    elseif (-not $d.text) {
        if ($char -eq ' ') { return $true }
        $pick = Find-Pick $d $char
        if ("$char" -eq 'o') { $d.item = @{ name = 'Themes'; run = { Show-Themes -Options } }; $pick = 399 }
        if ($pick -ge 0) { $d.hold = @{ pick = $pick; char = "$char"; until = $clock.ElapsedMilliseconds + 500 } } else { $d.text = "$char" }
    } elseif ($d.text.Length -lt 400) { $d.text += $char }
    $d.edit = if ($d.text -or $d.hold) { @{ kind = 'say' } } else { $null }
    $true
}
function Show-TypeBox($g, $d, $row, $col, $wide, $edge, $hint) {
    $c = $d.c; $g.Fill($row, $col, 3, $wide, $c.panel); $g.Box($row, $col, 3, $wide, $edge, $BoxRound); $g.Text($row + 1, $col + 3, [string][char]0x203A, $c.main)
    $say = if ($d.hold) { $d.hold.char } else { $d.text }; $say = Get-InkTail $say ($wide - 9)
    if ($say) { $g.Text($row + 1, $col + 5, $say, $c.ink) } else { $g.Text($row + 1, $col + 6, (Get-Short $hint ($wide - 9)), $c.soft) }
    $g.Text($row + 1, $col + 5 + $say.Length, [string][char]0x258F, $c.main)
}
function Show-PromptLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne 1 -or $d.nav[0].Count -ne $rows.Count) { Set-LookNav $d @(, $rows) }
    $flat = $H -lt 25; $need = if ($flat) { 14 } else { 21 }; $y = [Math]::Max(1, [int][Math]::Floor(($H - 3 - $need) / 2)); $d.calm = @($y, ($y + $need), ([int]($W / 2) - 44), ([int]($W / 2) + 44))
    $y += Show-LookName $g $d $y 2 ($W - 4) $c.white $c.fade -Mid -Flat:$flat
    $g.Mid($y + 1, 0, $W, (Add-Greeting 'What should I do?'), $c.white)
    $wide = [Math]::Min(68, $W - 8); Show-TypeBox $g $d ($y + 3) ([int](($W - $wide) / 2)) $wide $(if ($d.flash) { $c.white } else { $c.main }) "Ask $($d.agent) anything"
    Show-LookLine $g $d ($y + 8) $rows $c.mid $c.main $c.white $c.bar 5
    $g.Mid($y + 10, 0, $W, $d.by[$d.sel].long, $c.soft)
    $next = Get-InkLine $d 'tasks'; if ($next) { $g.Mid($y + 12, 0, $W, (Get-Short $next ($W - 6)), $c.soft) }
    $g.Mid($y + 13, 0, $W, (Get-Short "$(Get-LookTime $d)     $($d.status)" ($W - 6)), (Get-LevelInk $d $c.soft))
    $g.Mid($H - 2, 0, $W, $(if ($d.text) { "Enter = send it to $($d.agent)     Esc = clear" } elseif ($W -ge 96) { 'Just type, or / to search     Tab  change what is behind     O  options     Esc twice = shut down' } else { 'Just type, or / to search     Tab  behind it     O  options' }), $c.mid)
}
function Show-PromptArt($g, $row, $col, $rows, $cols, $t, $p) {
    $c = $script:T.ink; $s = Get-LookSeconds $t; $q = if ($g.Tag.calm) { $g.Tag.calm } else { -1, -1, -1, -1 }
    switch (Get-Option 'behind') {
        'rain' { $g.Rainfall($row, $col, $rows, $cols, $s, $c.rain, $c.drop, $q[0], $q[1], $q[2], $q[3]) }
        'flow' { $f = $Flows[(Get-Option 'flow')]; $g.Flow($row, $col, $rows, $cols, $s, $f[0], $f[1], $f[2]) }
    }
}

# ---------------------------------------------------------------- Orbit: one thing in the middle, the others wait at the sides
function Show-OrbitLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne 1) { Set-LookNav $d @(, $rows) }
    $n = $rows.Count; $at = [Math]::Max(0, [array]::IndexOf([int[]]@($rows | ForEach-Object { $_.pick }), [int]$d.sel)); $m = $rows[$at]; $flat = $H -lt 26
    $high = if ($flat) { $H - 11 } else { [Math]::Min($H - 16, [int]($W * 0.3)) }; $top = 2 + [int][Math]::Floor(($H - $high - $(if ($flat) { 11 } else { 16 })) / 2)
    $d.box = @($top, ([int]($W / 2) - $high), $high, (2 * $high)); $r = $top + $high + 1
    $g.Text(0, 3, (Get-Short $d.status ($W - 40)), (Get-LevelInk $d $c.soft)); $g.End(0, $W - 3, (Get-LookTime $d), $c.soft)
    $mid = $top + [int]($high / 2); $side = [int](($W / 2 - $high) / 2)
    $s = "$BackArrow  $($rows[($at + $n - 1) % $n].name)"; $g.Text($mid, [Math]::Max(3, $side - [int]($s.Length / 2)), $s, $c.soft); $s = "$($rows[($at + 1) % $n].name)  $Arrow"; $g.Text($mid, [Math]::Min($W - 3 - $s.Length, $W - $side - [int]($s.Length / 2)), $s, $c.soft)
    $r += Show-LookName $g $d $r 2 ($W - 4) $(if ($d.flash) { $c.main } else { $c.white }) $c.main $m.name.ToUpper() -Mid -Flat:$flat
    $g.Mid($r + 1, 0, $W, $m.long, $c.mid)
    $q = [int]($W / 2) - [int](3 * ($n - 1) / 2); for ($i = 0; $i -lt $n; $i++) { $g.Text($r + 3, $q + 3 * $i, $(if ($i -eq $at) { $DotMark } else { $DotSmall }), $(if ($i -eq $at) { $c.main } else { $c.soft })) }
    $g.Mid($r + 4, 0, $W, "Enter opens it, or press $($m.key)", $c.soft)
    Show-InkKeys $g $d ($H - 1) 3 ($W - 6) 1 $c.main $c.soft
}
function Show-CoreArt($g, $row, $col, $rows, $cols, $t, $p) { $c = $script:T.ink; $g.Core($row, $col, $rows, $cols, (Get-LookSeconds $t), $c.main, $c.core, $c.hot) }
function Read-SideKey($d, $key) {
    # One row of things: Up and Down do the same as Left and Right.
    if ($key.Key -notin 'UpArrow', 'DownArrow') { return $null }
    Move-Pick $d $(if ($key.Key -eq 'UpArrow') { 'LeftArrow' } else { 'RightArrow' }); Play 'move'; $true
}

# ---------------------------------------------------------------- Preview pane: what is inside, before you open it
$PaneInks = 'pane1', 'pane2', 'pane3', 'pane4', 'pane5', 'pane6', 'pane7'
function Get-Peek($d, $m) {
    # Three true lines about a page. Read once, when you first point at it.
    if ($d.cache["p$($m.pick)"]) { return $d.cache["p$($m.pick)"] }
    if (-not $d.loaded) { return @() }
    $all = @(try { switch ($m.key) {
        '1' { $a = Get-Agent; $(if (Test-Agent $a) { "$($a.name) is on this stick" } else { "$($a.name) is not on this stick yet" }); $(if (Test-Login $a) { 'You are signed in' } else { 'You sign in the first time' }); "Access: $($Access[(Get-Level)][0])" }
        '2' {
            $v = Get-Item -LiteralPath $Vault -ErrorAction SilentlyContinue
            if ($v) { 'Locked'; "Last changed: $(Format-InkTime $v.LastWriteTime)"; 'KeePassXC asks for your password' } else { 'No vault yet'; 'Enter shows you how to make one'; 'Your passwords never leave the stick' }
        }
        '3' { $have = @($Apps.Keys | Where-Object { Test-Path -LiteralPath $Apps[$_] }); "$($have.Count) of $($Apps.Count) programs are on this stick"; $(if ($have) { $have -join ', ' } else { 'Run Setup.bat to add them' }); 'Also: what stays on this PC when you leave' }
        '4' { "Agent: $($d.agent)"; "Sound: $(if ($Set.sound) { 'on' } else { 'off' }), voice: $(if ($Set.voice) { $Voices[(Get-VoiceStyle)].name } else { 'off' })"; "Animations: $(if ($Set.animations) { 'on' } else { 'off' })" }
        '5' { "You use $($script:T.name)"; "$(@(Get-ThemeIds).Count) themes to choose from"; "Colour: $((Format-Colour (Get-Colour $script:T.id)).ToLower())" }
        '6' { 'Copies the folders you pick to a drive'; 'Every copy is checked'; 'Do this before you reset the PC' }
        'T' { "M  $($d.todo.Count) open task$(if ($d.todo.Count -ne 1) { 's' })"; "U  $(Get-BackupLine $d)"; "D  $($d.folders.Count) task folder$(if ($d.folders.Count -ne 1) { 's' }) for your agent" }
        default { $m.long }
    } } catch { $m.long })
    $d.cache["p$($m.pick)"] = $all
    $all
}
function Show-PaneLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne $rows.Count) { Set-LookNav $d $rows }
    $side = [Math]::Max(26, [Math]::Min(40, [int]($W * 0.26))); $n = $rows.Count; $gap = [Math]::Max(1, [Math]::Min(3, [int][Math]::Floor(($H - 8) / $n))); $x = $side + 6; $in = $W - $x - 4
    $g.Fill(0, 0, $H, $side, $c.panel); $at = 0; for ($i = 0; $i -lt $n; $i++) { if ($rows[$i].pick -eq $d.sel) { $at = $i } }
    $own = (Get-Colour $script:T.id) -ne 'theme'; $ink = { param($i) if ($own) { $c.main } else { $c[$PaneInks[$i % 7]] } }; $hot = & $ink $at; $d.hot = $hot
    $g.Text(1, 3, $d.name, $hot); $g.Text(2, 3, (Get-LookTime $d), $c.soft)
    for ($i = 0; $i -lt $n; $i++) {
        $m = $rows[$i]; $r = 5 + $i * $gap; $on = $i -eq $at
        if ($on) { $g.Fill($r, 0, 1, $side, $(if ($d.flash) { $hot } else { [KitGrid]::Mix($c.panel, $hot, 0.35) })) }
        $g.Text($r, 3, $m.key, $(if ($on) { $c.white } else { & $ink $i })); $g.Text($r, 6, $m.name, $(if ($on) { $c.white } else { $c.ink }))
    }
    $m = $rows[$at]; $high = [Math]::Max(5, [int]($H * 0.3)); $d.box = @(0, $side, $high, ($W - $side)); $flat = $H -lt 25
    $r = if ($flat) { $high - 2 } else { $high - 1 }; $r += Show-LookName $g $d $r $x $in $c.white $hot $m.name.ToUpper() -Flat:$flat
    $g.Text($r + 1, $x, $m.long, $c.mid); $r += 3
    $lines = @(Get-Peek $d $m); $step = if ($H - 2 - $r -ge 4 * $lines.Count) { 4 } else { 3 }
    foreach ($l in $lines) { if ($r + 3 -gt $H - 1) { break }; $wide = [Math]::Min(72, $in); $g.Box($r, $x, 3, $wide, [KitGrid]::Mix($c.back, $hot, 0.45), $BoxRound); $g.Text($r + 1, $x + 3, (Get-Short $l ($wide - 6)), $c.ink); $r += $step }
    if ($H - $r -ge 4 -and $d.level -ne 'calm') { $g.Text($H - 3, $x, (Get-Short $d.status $in), (Get-LevelInk $d $c.soft)) }
    Show-InkKeys $g $d ($H - 1) ($side + 2) ($W - $side - 4) 1 $hot $c.soft
}
function Show-PaneArt($g, $row, $col, $rows, $cols, $t, $p) { $g.Glow($row, $col, $rows, $cols, (Get-LookSeconds $t), $(if ($g.Tag.hot) { $g.Tag.hot } else { $script:T.ink.main })) }

# ---------------------------------------------------------------- Film poster: the sky follows the clock
$Skies = @{
    sunrise = @{ low = '#ffc58a'; high = '#54305e'; sun = '#fff1b8'; rim = '#ff9a5c'; back = '#1d1024'; ink = '#ffe9d2'; mid = '#ffcfa3'; soft = '#d59a80'; line = '#54305e'; bar = '#4a2a55'; name = '#ffd3a1'; main = '#ffb98a' }
    sunset  = @{ low = '#7a1220'; high = '#1a0408'; sun = '#ffb347'; rim = '#d8262c'; back = '#120305'; ink = '#ffd9cc'; mid = '#ffb8a0'; soft = '#b9796a'; line = '#4a1016'; bar = '#4a1016'; name = '#ffd9cc'; main = '#ff9d7d' }
    night   = @{ low = '#16204a'; high = '#04060f'; sun = '#f4f1e2'; rim = '#c9cbd6'; back = '#04060f'; ink = '#dfe6ff'; mid = '#b9c6ff'; soft = '#8290c4'; line = '#1d2a5c'; bar = '#1d2a5c'; name = '#b9c6ff'; main = '#93a2dc' }
}
function Get-SkyId { $s = Get-Option 'sky' 'poster'; if ($s -ne 'clock') { return $s }; $h = (Get-Date).Hour; if ($h -ge 5 -and $h -lt 12) { 'sunrise' } elseif ($h -ge 12 -and $h -lt 20) { 'sunset' } else { 'night' } }
function Show-PosterLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; $flat = $H -lt 26
    $rest = @($rows | Select-Object -Skip 1); $long = 0; foreach ($m in $rest) { $long += $m.name.Length + 7 }
    $k = if ($long -le $W) { $rest.Count } else { [int][Math]::Ceiling($rest.Count / 2) }; $lines = @(, @($rest | Select-Object -First $k)); if ($k -lt $rest.Count) { $lines += , @($rest | Select-Object -Skip $k) }
    if ($d.nav.Count -ne 1 + $lines.Count) { Set-LookNav $d (@(, @($rows[0])) + $lines) }
    $sky = $H - $(if ($flat) { 9 } else { 12 }) - $lines.Count + 1; $d.box = @(0, 0, $sky, $W); $on = $d.sel -eq $rows[0].pick
    $g.End(0, $W - 3, (Get-LookTime $d), $c.ink)
    if ($d.todo) { $g.Text(0, 3, 'COMING SOON', $c.mid); $g.Text(1, 3, (Get-Short "$($d.todo[0].text)$(if ($d.todo[0].due) { ", $(Format-Due $d.todo[0].due)" })" 34), $c.ink) }
    $r = $sky + [int]$flat; $r += Show-LookName $g $d $r 2 ($W - 4) $(if ($on -and $d.flash) { $c.main } else { $c.white }) $c.name -Mid -Flat:$flat; $r += 1
    foreach ($l in $lines) { Show-LookLine $g $d $r @($l | ForEach-Object { @{ pick = $_.pick; key = $_.key; name = $_.name.ToUpper() } }) $c.main $c.mid $c.back $c.main 5; $r++ }
    $say = if ($d.level -ne 'calm') { $d.status } elseif ($on) { Add-Greeting 'Press Enter to begin' } else { $d.by[$d.sel].long }
    $g.Mid($r + 1, 0, $W, (Get-Short $say ($W - 6)), $(if ($d.level -ne 'calm') { Get-LevelInk $d $c.mid } else { $c.mid }))
    Show-InkKeys $g $d ($H - 1) 3 ($W - 6) 1 $c.main $c.soft
}
function Show-PosterArt($g, $row, $col, $rows, $cols, $t, $p) { $c = $script:T.ink; $g.Sky($row, $col, $rows, $cols, (Get-LookSeconds $t), (Get-SkyId), $c.high, $c.low, $c.sun, $c.rim) }

# ---------------------------------------------------------------- Deck: a record with your album cover
function Get-Albums {
    # Three that come with the kit, then your own pictures in KIT\wallpapers.
    $all = [ordered]@{ night = 'Night drive'; desert = 'Desert'; ocean = 'Ocean' }
    foreach ($f in @(Get-Pictures)) { $all["my:$f"] = [IO.Path]::GetFileNameWithoutExtension($f) -replace '[-_]+', ' ' }
    $all
}
$script:Album = @{}
function Get-Album {
    # The colours of your own picture, read once. $null = one of the drawn covers, also when the file cannot be read.
    $id = Get-Option 'album' 'deck'; if ($id -notlike 'my:*') { return @{ kind = $id; pic = $null } }
    if (-not $script:Album.ContainsKey($id)) { $script:Album[$id] = try { , [KitGrid]::ReadCover((Join-Path $Pictures $id.Substring(3))) } catch { $null } }
    @{ kind = 'night'; pic = $script:Album[$id] }
}
function Show-DeckLook($g, $d) {
    $c = $d.c; $W = $g.W; $H = $g.H; $g.Clear($c.back); $rows = Get-LookRows $d; if ($d.nav.Count -ne 1) { Set-LookNav $d @(, $rows) }
    $n = $rows.Count; $at = [Math]::Max(0, [array]::IndexOf([int[]]@($rows | ForEach-Object { $_.pick }), [int]$d.sel)); $m = $rows[$at]; $flat = $H -lt 26
    $high = [Math]::Min($H - $(if ($flat) { 10 } else { 12 }), [int]($W * 0.28)); $top = 1 + [int][Math]::Floor(($H - $high - $(if ($flat) { 10 } else { 12 })) / 2); $d.record = @($top, ([int]($W / 2) - $high), $high, (2 * $high)); $d.box = @(0, 0, $H, $W)
    $g.Text(0, 3, $d.name, $c.main); $g.End(0, $W - 3, (Get-LookTime $d), $c.soft)
    $mid = $top + [int]($high / 2); $side = [int](($W / 2 - $high) / 2)
    foreach ($k in @(-1, $BackArrow), @(1, $Arrow)) {
        $o = $rows[($at + $k[0] + $n) % $n].name; $s = if ($k[0] -lt 0) { "$o   $BackArrow" } else { "$Arrow   $o" }; $q = if ($k[0] -lt 0) { [Math]::Max(3, $side - [int]($s.Length / 2)) } else { [Math]::Min($W - 3 - $s.Length, $W - $side - [int]($s.Length / 2)) }
        $g.Text($mid, $q, $s, $c.soft); $g.Text($mid, $(if ($k[0] -lt 0) { $q + $o.Length + 3 } else { $q }), $k[1], $c.main)
    }
    $r = $top + $high + 1; $d.calmFrom = $r - 1
    $g.Mid($r, 0, $W, "$($m.key)   $($m.name)", $(if ($d.flash) { $c.main } else { $c.white })); $g.Mid($r + 1, 0, $W, $m.long, $c.mid); $wide = [Math]::Min(100, $W - 20)
    $d.bars = @(($r + 3), ([int](($W - $wide) / 2)), $wide)
    $g.Mid($r + 5, 0, $W, "Album: $(Get-Short (Get-OptionName 'album') 30)     $(Get-Short $d.status ($W - 50))", (Get-LevelInk $d $c.soft))
    if (-not $flat) { $g.Mid($H - 3, 0, $W, 'Left/Right = another track     Enter = play     Up = the Toolbox', $c.soft) }
    Show-InkKeys $g $d ($H - 1) 3 ($W - 6) 1 $c.main $c.soft
}
function Show-DeckArt($g, $row, $col, $rows, $cols, $t, $p) {
    $c = $script:T.ink; $s = Get-LookSeconds $t; $a = Get-Album; $where = Get-Option 'cover' 'deck'; $x = $g.Tag
    if ($where -ne 'disc') { $g.Backdrop($row, $col, $rows, $cols, $a.kind, $a.pic, $(if ($x.record) { $x.calmFrom } else { 999 })) }
    $b = if ($x.record) { $x.record } else { @($row, $col, $rows, $cols) }
    $g.Record($b[0], $b[1], $b[2], $b[3], $s, $a.kind, $a.pic, ($where -ne 'behind'), $c.main)
    if ($x.bars) { $g.Bars($x.bars[0], $x.bars[1], $x.bars[2], $s, $c.main, $c.end) }
}
function Read-DeckKey($d, $key) { if ($key.Key -eq 'UpArrow') { return [int]@($d.rows | Where-Object { $_.key -eq 'T' })[0].pick }; Read-SideKey $d $key }
