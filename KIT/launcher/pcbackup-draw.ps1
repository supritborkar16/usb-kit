# How the main page of PC backup looks: the switches, the groups, the drive picture and the panels. pcbackup.ps1 loads this file.
# Every width is worked out from the window and never below what fits, because sizes grow while folders are still looked through.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PcbKnob = [string][char]0x25A0 * 2; $PcbHalf = [string][char]0x258C; $PcbTop = [string][char]0x2584; $PcbLow = [string][char]0x2580
$PcbSigns = @{ saved = [string][char]0x221A; changed = '~'; none = '-'; wait = ' '; bad = '!' }

# ---------------------------------------------------------------- small parts
function Set-PcbPaint {
    # Colours made from the theme in use: a switch that is on, one that is off, and the text on them.
    $g = if ($script:T.whole) { $script:T.ground } else { 0, 0, 0 }
    $script:PcbInk = @{
        on = "$E[48;2;$($script:T.rgb.accent -join ';')m$E[38;2;$($g -join ';')m"; go = "$E[48;2;$($script:T.rgb.highlight -join ';')m$E[38;2;$($g -join ';')m"
        off = "$((Get-Mix $g $script:T.rgb.dim 0.28) -replace '\[38;', '[48;')$($C.text)"; onEdge = "$E[38;2;$($script:T.rgb.accent -join ';')m"; offEdge = Get-Mix $g $script:T.rgb.dim 0.28
        warn = $(if ($script:T.ink.warn) { $n = [int]$script:T.ink.warn; "$E[38;2;$($n -shr 16);$(($n -shr 8) -band 255);$($n -band 255)m" } else { $C.highlight }) }
}
function Get-PcbWide { [Math]::Max(40, [Console]::WindowWidth - 4) }
function Get-PcbLong($text) { ($text -replace "$E\[[0-9;]*m", '').Length }
function Get-PcbPad($text, $wide) {
    # Exactly this wide. A line that is too long, in a very small window, is cut without breaking its colours.
    $n = $wide - (Get-PcbLong $text); if ($n -ge 0) { return "$text$(' ' * $n)$($C.black)" }
    $left = $wide; $s = ''; foreach ($x in [regex]::Matches($text, "$E\[[0-9;]*m|[^$E]+")) { if ($x.Value[0] -eq $E) { $s += $x.Value } elseif ($left -gt 0) { $y = $x.Value; if ($y.Length -gt $left) { $y = $y.Substring(0, $left) }; $s += $y; $left -= $y.Length } }; "$s$($C.black)"
}
function Get-PcbFit($text, $wide) { if ($wide -lt 4) { "$text".PadRight([Math]::Max(0, $wide)).Substring(0, [Math]::Max(0, $wide)) } else { (Get-Cut $text $wide).PadRight($wide) } }
function Show-PcbLines($page, $lines, $wide) {
    # Prints only the lines that changed. $lines start on row 6.
    $new = New-Object Text.StringBuilder
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($page.raw[$i] -cne $lines[$i]) { $page.raw[$i] = $lines[$i]; $l = Get-PcbPad $lines[$i] $wide; if ($page.shown[$i] -cne $l) { $page.shown[$i] = $l; [void]$new.Append("$(At (6 + $i) 3)$l") } } }
    foreach ($i in @($page.shown.Keys | Where-Object { $_ -ge $lines.Count })) { [void]$new.Append("$(At (6 + $i) 3)$($C.black)$(' ' * $wide)"); $page.shown.Remove($i); $page.raw.Remove($i) }
    if ($new.Length) { Out-Raw "$E[?2026h$E[?25l$new$($C.text)$E[?2026l" }
}
function Start-PcbFrame($page) {
    # A new page when the window changed or another page was on the screen.
    $size = Get-Size; if ($page.size -ne $size) { $page.size = $size; $page.shown = $null }
    if ($null -eq $page.shown) { Set-PcbPaint; Show-Page $page.title; Out-Raw "$E[?25l$(At 4 3)$($C.dim)$($HLine * (Get-PcbWide))$($C.text)"; $page.shown = @{}; $page.raw = @{}; $page.turn++ }
    $size
}
function Format-PcbTime($s) { if ($s -lt 50) { "$([Math]::Max(1, [Math]::Ceiling($s))) s" } elseif ($s -lt 5400) { "$([Math]::Max(1, [Math]::Round($s / 60))) min" } else { "$([Math]::Round($s / 3600, 1)) h" } }
function Format-PcbWhen($text, [switch]$Short) {
    # 2026-12-24T19:03:00 as "today 19:03", or shorter as "today".
    $d = [DateTime]::MinValue; if (-not [DateTime]::TryParse("$text", [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return 'some time ago' }
    $n = ([DateTime]::Today - $d.Date).Days; $t = if ($Short) { '' } else { " $($d.ToString('HH:mm'))" }
    if ($n -eq 0) { "today$t" } elseif ($n -eq 1) { "yesterday$t" } else { $d.ToString($(if ($d.Year -eq [DateTime]::Today.Year) { 'd MMM' } else { 'd MMM yyyy' }), [Globalization.CultureInfo]::InvariantCulture) + $t }
}
function Get-PcbKeys($items, $wide) {
    # The keys as buttons, as many on a line as fit. $items = key, what it does, key, what it does ...
    $line = ''; $n = 0
    for ($i = 0; $i -lt $items.Count; $i += 2) {
        $one = "$($PcbInk.off)$($C.highlight) $($items[$i]) $($C.black)$($C.text) $($items[$i + 1])"; $w = $items[$i].Length + 3 + $items[$i + 1].Length
        if ($n -and $n + 3 + $w -gt $wide) { $line; $line = ''; $n = 0 }
        if ($n) { $line += '   '; $n += 3 }; $line += $one; $n += $w
    }
    $line
}
function Get-PcbSwitch($at, [bool]$Big, $back, [switch]$Half) {
    # at: 0 = off, 1 = on, in between = moving. -Half: a group with some on. The word and the place of the knob say it too, not only the colour.
    $w = if ($Big) { 10 } else { 6 }
    if ($Half) { return "$($PcbInk.off)$(if ($Big) { "  SOME $($C.accent)$PcbKnob " } else { "SOME$($C.accent)$PcbKnob" })$back" }
    if ($at -ge 1) { return "$($PcbInk.on)$(if ($Big) { "   ON  $PcbKnob " } else { " ON $PcbKnob" })$back" }
    if ($at -le 0) { return "$($PcbInk.off)$($C.dim)$(if ($Big) { " $PcbKnob$($C.text)  OFF  " } else { "$PcbKnob$($C.text) OFF" })$back" }
    $n = [Math]::Max(0, [Math]::Min($w - 2, [int]($at * ($w - 2)))); "$($PcbInk.on)$(' ' * $n)$PcbKnob$($PcbInk.off)$(' ' * ($w - 2 - $n))$back"
}
function Get-PcbBar($wide, $total, $free, $add) {
    # The drive as one picture: used now, this backup, free.
    $wide = [Math]::Max(4, $wide); if ($free -lt 0 -or $total -le 0) { return "$($C.bar)$(' ' * $wide)$($C.black)" }
    $used = [Math]::Max([long]0, $total - $free); $u = [Math]::Min($wide, [int][Math]::Round($wide * $used / $total)); $fits = $add -le $free - $PcbSpare
    $half = $false; $a = if (-not $add) { 0 } elseif ($add -gt $free) { $wide - $u } else { $x = [int][Math]::Round(2 * $wide * $add / $total); $half = $x -gt 2 -and $x % 2; [Math]::Max(1, [int][Math]::Floor($x / 2)) }
    if ($u + $a -gt $wide) { if ($a -gt $wide / 2) { $a = $wide - $u } else { $u = $wide - $a } }; if ($add -and $a -lt 1) { $a = 1; $u = $wide - 1 }
    if ($u + $a -ge $wide) { $half = $false }
    "$($C.dim)$($Block * $u)$(if ($fits) { $C.highlight } else { $C.red })$($Block * $a)$($C.bar)$(if ($half) { $PcbHalf })$(' ' * [Math]::Max(0, $wide - $u - $a - $(if ($half) { 1 } else { 0 })))$($C.black)"
}
function Get-PcbLine($name, $wide) { "$($C.accent)$name $($C.dim)$($HLine * [Math]::Max(0, $wide - $name.Length - 1))" }

# ---------------------------------------------------------------- what a row says
function Get-PcbGap($p, $st) {
    # What stays behind when this row is saved, or nothing. all = nothing of it is saved. Kept, because a list of notes can be long.
    $s = $p.scan; if ($p.id -eq 'apps' -or -not $s.Done) { return }
    if (-not $st.gaps) { $st.gaps = @{} }; if ($st.gaps.ContainsKey($s.No)) { return $st.gaps[$s.No] }
    $cloud = 0; $fail = 0; $secret = 0; $why = ''; foreach ($n in $s.Notes) { switch ($n.Kind) { 'cloud' { $cloud++ } 'secret' { $secret++ } 'fail' { $fail++; if (-not $why) { $why = $n.Why } } } }
    $help = 'In Explorer, right-click it and choose "Always keep on this device". When it is there, come back.'
    $g = if ($s.Error) { @{ all = $true; kind = 'fail'; short = 'cannot be read'; text = "This could not be looked through: $($s.Error)" } }
    elseif (-not $s.Count) {
        if ($cloud) { @{ all = $true; kind = 'cloud'; short = 'only in the cloud'; text = "SAVES NOTHING: it is only in the cloud (OneDrive), not on this PC. $help" } }
        elseif ($fail) { @{ all = $true; kind = 'fail'; short = 'cannot be read'; text = "SAVES NOTHING: $why." } }
        elseif ($secret) { @{ all = $true; kind = 'secret'; short = 'only sign-ins, left out'; text = 'SAVES NOTHING: all that is in it are sign-ins or passwords, and those are left out on purpose.' } }
        else { @{ all = $true; kind = 'empty'; short = 'empty'; text = 'There is nothing in it, so there is nothing to save.' } }
    } elseif ($cloud -or $fail) {
        $n = @(if ($cloud) { "$(Format-Many $cloud) only in the cloud" }; if ($fail) { "$(Format-Many $fail 'thing') that cannot be read" }) -join ', '
        @{ all = $false; kind = 'part'; short = $n; text = "ONLY A PART is saved. Not saved: $n.$(if ($cloud) { " $help" })" } }
    $st.gaps[$s.No] = $g; $g
}
function Get-PcbOnDrive($p, $st, [switch]$Alone) {
    # What the backup on the chosen drive has of this row, compared with this PC now. kind: saved, changed, none, wait.
    $b = $st.old; $s = $p.scan; if (-not $b) { return @{ kind = 'none'; text = 'not saved yet'; short = 'not saved yet' } }
    $day = Format-PcbWhen $b.info.changed; $brief = Format-PcbWhen $b.info.changed -Short
    if ($p.id -eq 'apps') { if ('apps' -in @($b.info.parts | ForEach-Object { $_.id })) { return @{ kind = 'saved'; text = "saved $day"; short = "saved $brief" } } else { return @{ kind = 'none'; text = 'not saved yet'; short = 'not saved yet' } } }
    if ($s.Error) { return @{ kind = 'none'; text = 'not known'; short = 'not known' } }
    if (-not $s.Planned -or -not $st.counts -or -not $st.counts.Has($b.dir)) { return @{ kind = 'wait'; text = 'looking...'; short = 'looking...' } }
    # A folder can also be saved by a wider row, such as notes in Documents. Then that row says how it is.
    $need = [long]0; $have = [long]0; $in = $null; $old = $false
    foreach ($r in $s.Roots) {
        $n = $r.NeedFiles + $r.TooBig; $h = $st.counts.Of($b.dir, $r.Id)[0]; $have += $h; if (-not $n) { continue }
        if (-not $Alone) { foreach ($q in $st.all) { if ($q.id -ne $p.id -and [KitPc]::Holds($q.scan, $s, $r)) { $o = Get-PcbOnDrive $q $st -Alone; if ($o.kind -eq 'saved') { $n = 0; $in = $q; $have++; break } elseif ($o.kind -eq 'changed') { $old = $true; $in = $q } } } }
        $need += $n
    }
    if (-not $s.Count) { if ($have) { return @{ kind = 'changed'; text = 'an older copy is saved'; short = 'older copy saved' } } else { return @{ kind = 'none'; text = 'nothing there'; short = 'nothing there' } } }
    if (-not $need) { if ($in -and $s.Roots.Count -eq 1) { return @{ kind = 'saved'; text = "saved in $($in.name)"; short = "in $($in.name)" } }; return @{ kind = 'saved'; text = "saved $day"; short = "saved $brief" } }
    if ($have) { return @{ kind = 'changed'; text = "$('{0:N0}' -f $need) new or changed"; short = "$('{0:N0}' -f $need) changed" } }
    if ($old) { return @{ kind = 'changed'; text = "older, in $($in.name)"; short = 'older copy saved' } }
    @{ kind = 'none'; text = 'not saved yet'; short = 'not saved yet' }
}
function Get-PcbSeen($p, $st) { if (-not $st.states) { $st.states = @{} }; if (-not $st.states.ContainsKey($p.id)) { $st.states[$p.id] = Get-PcbOnDrive $p $st }; $st.states[$p.id] }
function Get-PcbState($p, $st) {
    # Size and time of a row, in a few letters.
    $s = $p.scan; if ($p.id -eq 'apps') { return 'a list', '30 s' }
    if (-not $s.Done) { return $(if ($s.Count -and $Set.animations) { "$(Format-Size $s.Bytes)" } else { '...' }), '' }
    $g = Get-PcbGap $p $st; if ($g.all) { return $(switch ($g.kind) { 'cloud' { 'in cloud' } 'secret' { 'left out' } 'fail' { 'problem' } default { 'empty' } }), '' }
    (Format-Size $s.Bytes), $(if ($s.Inside -or ($s.Planned -and -not $s.NeedFiles)) { '' } else { Format-PcbTime (Get-PcbSeconds $s $st.speed -Need) })
}
function Get-PcbDetail($p, $sum, $st) {
    # What the chosen row is, and what it costs. The first line is the one that matters most.
    $speed = $st.speed
    if ($p.head) {
        $n = @($p.parts | Where-Object { $_.on }).Count; $b = [long]0; foreach ($q in $p.parts) { if ($q.on) { $b += $q.scan.GoBytes } }
        return "$n of $($p.parts.Count) switched on, $(Format-Size $b) together. Enter switches the whole group $(if ($n -eq $p.parts.Count) { 'off' } else { 'on' })."
    }
    $s = $p.scan; $out = @(); $g = Get-PcbGap $p $st; if ($g.all) { return "$($g.text)`n$($p.info)" }
    if ($p.app -and $p.open) { $out += "$($p.name) is open: close it before you start, for a clean copy." }
    if ($g) { $out += $g.text }
    if ($p.id -ne 'apps' -and $s.Done) {
        $t = Get-PcbSeconds $s $speed -Need
        if ($s.Inside) { $out += "Saved together with $($s.Inside), so it adds nothing." }
        elseif ($s.NeedFiles) {
            $cost = "$(Format-Many $s.NeedFiles)$(if ($s.Planned -and $s.NeedFiles -lt $s.GoCount) { ' new or changed' }), $(Format-Size $s.NeedBytes), $(Format-Span $t)."
            $out += if ($p.on -and ($s.NeedBytes -ge 1GB -or ($s.NeedBytes -ge 50MB -and $s.NeedBytes * 4 -ge $sum.need))) { "HEAVY: $cost Leave it out and the backup is $(Format-Size ($sum.need - $s.NeedBytes)), $(Format-Span ([Math]::Max(0, $sum.time - $t)))." } elseif (-not $p.on) { "Switching it on adds $cost" } else { "Adds $cost" }
        } elseif ($s.Planned -and $s.Count) { $out += "On the drive already: $(Format-Many $s.Count)." }
        if ($s.TooBig) { $out += "$(Format-Many $s.TooBig) over 4 GB cannot go on this drive (FAT32)." }
    }
    "$($out -join ' ')$(if ($out) { "`n" })$($p.info)"
}

# ---------------------------------------------------------------- the list
function Get-PcbListLines($st, $page, $wide, $room) {
    # The column names and then the rows, in exactly the lines there are room for. A heading is a row too: Enter switches its group.
    $rows = $st.rows; $big = $wide -ge 100; $sw = if ($big) { 10 } else { 6 }; $seen = if ($big) { 30 } else { 17 }; $many = if ($wide -ge 92) { 15 } else { 0 }
    $heads = @($rows | Where-Object { $_.head }).Count; $gap = $rows.Count + $heads - 1 -le $room - 1; $tall = 2 * $rows.Count + $heads - 1 -le $room - 1; $deep = $rows.Count + 2 * $heads - 1 -le $room - 1      # room for a second line under rows, and under headings
    $name = $wide - 2 - $sw - 2 - 10 - 8 - $many - 2 - $seen; $info = 0; if ($name -gt 66) { $info = $name - 42; $name = 40 }; $name = [Math]::Max(8, $name)
    $units = New-Object Collections.Generic.List[int[]]; $at = 0
    for ($i = 0; $i -lt $rows.Count; $i++) { if ($gap -and $i -and $rows[$i].head) { $units.Add(@(-1, 0)) }; if ($i -eq $page.at) { $at = $units.Count }; $units.Add(@($i, 0)); if ($tall -or ($deep -and $rows[$i].head)) { $units.Add(@($i, 1)) } }
    $see = [Math]::Max(1, $room - 1); $first = [Math]::Max(0, [Math]::Min($at - [int][Math]::Floor($see / 2), $units.Count - $see)); $page.room = [Math]::Max(1, $see - 2)
    $after = [Math]::Max(0, $units.Count - $first - $see); $more = @(if ($first) { "$first above" }; if ($after) { "$after below" }) -join ', '
    $title = if ($more) { "WHAT ($more)" } else { "WHAT ($($PcbOrders[$st.cfg.order]))" }
    "$($C.dim)  $(Get-PcbFit $(if ($big) { 'SAVE IT?' } else { 'SAVE?' }) $sw)  $(Get-PcbFit $title ($name + $info + $(if ($info) { 2 } else { 0 })))$('SIZE'.PadLeft(10))$('TAKES'.PadLeft(8))$(if ($many) { 'FILES'.PadLeft($many) })  ON THE DRIVE NOW"
    if ($page.cellsOf -ne $page.turn -or -not $page.cells) { $page.cellsOf = $page.turn; $page.cells = @{} }
    for ($k = $first; $k -lt [Math]::Min($units.Count, $first + $see); $k++) {
        $i, $low = $units[$k]; if ($i -lt 0) { ''; continue }
        # Only the row under the cursor changes when you move, so the other lines are kept until something new is known.
        $on = $i -eq $page.at; $id = "$i|$low|$wide|$name"; $still = -not $on -and -not $page.slide
        if ($still -and $page.cells[$id]) { $page.cells[$id]; continue }
        $l = Get-PcbRowLine $st $page $rows[$i] $on $low $big $sw $seen $many $name $info $wide; if ($still) { $page.cells[$id] = $l }; $l
    }
}
function Get-PcbRowLine($st, $page, $p, $on, $low, $big, $sw, $seen, $many, $name, $info, $wide) {
    # One line of the list: a heading, a row, or the second line of one of them.
    $back = if ($on) { $C.bar } else { $C.black }; $lead = "$back$(if ($on -and -not $low) { "$($C.highlight)$Arrow " } else { '  ' })"
    if ($p.head -and -not $low) {
        $n = 0; $b = [long]0; $f = [long]0; $t = 0.0; $kept = 0
        foreach ($q in $p.parts) { if ($q.on) { $n++ }; if ($q.id -eq 'apps') { $t += 30 } elseif (-not $q.scan.Inside) { $b += $q.scan.Bytes; $f += $q.scan.Count; $t += Get-PcbSeconds $q.scan $st.speed -Need }; if ((Get-PcbSeen $q $st).kind -eq 'saved') { $kept++ } }
        $all1 = $n -eq $p.parts.Count; $l = "$($p.name.ToUpper())"; $c1 = "  $n of $($p.parts.Count) on"; $space = $name + $info + $(if ($info) { 2 } else { 0 })
        if ($l.Length + $c1.Length -gt $space) { $c1 = '' }; $l = Get-PcbFit $l ([Math]::Min($space - $c1.Length, $l.Length))
        $line = $HLine * [Math]::Max(0, $space - $l.Length - $c1.Length - 2)
        "$lead$(Get-PcbSwitch $(if ($all1) { Get-PcbAt $p $page 1 } else { Get-PcbAt $p $page 0 }) $big $back -Half:($n -and -not $all1))  $($C.accent)$l$($C.dim)$c1$(if ($line) { "  $line" } else { ' ' * [Math]::Max(0, $space - $l.Length - $c1.Length) })$($C.accent)$((Format-Size $b).PadLeft(10))$($(if ($t) { Format-PcbTime $t } else { '' }).PadLeft(8))$(if ($many) { (Format-Many $f).PadLeft($many) })$($C.dim)  $(if ($st.old) { "$kept of $($p.parts.Count) saved" })"
        return
    }
    if ($low) { "$lead$(if ($p.head) { $back } elseif ($p.on) { $PcbInk.on } else { $PcbInk.off })$(' ' * $sw)$back  $($C.dim)$(Get-Cut $p.info ([Math]::Max(8, $wide - $sw - 5)))"; return }
    $size, $time = Get-PcbState $p $st; $g = Get-PcbGap $p $st; $o = Get-PcbSeen $p $st; $kind = $o.kind; $say = if ($big) { $o.text } else { $o.short }
    if ($p.on -and $g.all) { if ($g.kind -eq 'empty') { $kind = 'none'; $say = if ($big) { 'nothing in it to save' } else { 'nothing in it' } } else { $kind = 'bad'; $say = if ($big) { "SAVES NOTHING, $(if ($g.kind -eq 'cloud') { 'in the cloud' } else { 'see below' })" } else { 'SAVES NOTHING' } } }
    elseif ($p.scan.Inside -and $kind -eq 'none') { $say = "goes in $($p.scan.Inside)" }
    elseif (-not $p.scan.Done -and $p.id -ne 'apps') { $kind = 'wait'; $say = 'looking...' }
    $paint = switch ($kind) { 'saved' { $C.green } 'changed' { $PcbInk.warn } 'bad' { $C.red } default { $C.dim } }
    $extra = if ($g -and -not $g.all -and $p.on) { ' (a part)' } else { '' }; $l = "$(Get-Cut $p.name ([Math]::Max(5, $name - $extra.Length)))"
    "$lead$(Get-PcbSwitch (Get-PcbAt $p $page ([int][bool]$p.on)) $big $back)  $(if ($p.on) { $C.white } else { $C.text })$l$($C.red)$extra$(' ' * [Math]::Max(0, $name - $l.Length - $extra.Length))$(if ($info) { "  $($C.dim)$(Get-PcbFit $p.info $info)" })$($C.text)$($size.PadLeft(10))$($time.PadLeft(8))$(if ($many) { $(if ($p.scan.Count) { Format-Many $p.scan.Count } else { '' }).PadLeft($many) })  $paint$($PcbSigns[$kind]) $(Get-Cut $say ($seen - 2))"
}
function Get-PcbAt($p, $page, $to) {
    # Where the knob of a switch is. It slides for a moment after you press Enter.
    $s = $page.slide; if (-not $s -or -not $s.ids[$p.id]) { return $to }; $t = [Math]::Min(1.0, $s.clock.ElapsedMilliseconds / 160); if ($to) { $t } else { 1 - $t }
}

# ---------------------------------------------------------------- the panels and the whole page
function Step-PcbEase($page, $sum) {
    # The numbers move to their new value in a few small steps. With animations off they are simply there.
    $to = @{ need = [double]$sum.need; files = [double]$sum.files }; if (-not $page.ease) { $page.ease = @{ need = 0.0; files = 0.0 } }; $page.moving = $false
    foreach ($k in 'need', 'files') { $d = $to[$k] - $page.ease[$k]; if (-not $Set.animations -or [Math]::Abs($d) -le [Math]::Max([double]$(if ($k -eq 'need') { 20000 } else { 1 }), [double]([Math]::Max($to[$k], $page.ease[$k]) * 0.01))) { $page.ease[$k] = $to[$k] } else { $page.ease[$k] += $d * 0.3; $page.moving = $true } }
    if ($page.slide) { if (-not $Set.animations -or $page.slide.clock.ElapsedMilliseconds -ge 160) { $page.slide = $null; $page.turn++ } else { $page.moving = $true } }
    @{ need = [long]$page.ease.need; files = [long]$page.ease.files }
}
function Get-PcbChoices($cfg, $wide, [switch]$Tall) {
    if ($Tall) {
        $w = [int][Math]::Floor(($wide - 6) / 4); $l = @('', '', '', ''); $n = 0
        foreach ($c1 in $PcbChoices) {
            $n++; $on = $c1.id -eq $cfg.choice; $ink = if ($on) { $PcbInk.on } else { $PcbInk.off }; $edge = if ($on) { $PcbInk.onEdge } else { $PcbInk.offEdge }; $sep = if ($n -gt 1) { '  ' } else { '' }
            $l[0] += "$sep$($C.black)$edge$($PcbTop * $w)"; $l[1] += "$($C.black)$sep$ink$(Get-PcbFit "  $n  $($c1.name.ToUpper())$(if ($on) { '  <' })" $w)"; $l[2] += "$($C.black)$sep$ink$(Get-PcbFit "     $($c1.short)" $w)"; $l[3] += "$($C.black)$sep$edge$($PcbLow * $w)"
        }
        return $l
    }
    $n = 0; $s = -join ($PcbChoices | ForEach-Object { $n++; if ($_.id -eq $cfg.choice) { "$($PcbInk.on)$Arrow$n $($_.name) $($C.black)  " } else { "$($PcbInk.off) $n $($_.name) $($C.black)  " } })
    $left = $wide - (Get-PcbLong $s); if ($left -gt 20) { $s += "$($C.dim)$(Get-Cut "= $(($PcbChoices | Where-Object { $_.id -eq $cfg.choice }).short)" $left)" }; $s
}
function Get-PcbGaps($all, $st) {
    # Rows that are on and will save nothing, or only a part.
    $none = @(); $part = @(); foreach ($p in $all) { if ($p.on) { $g = Get-PcbGap $p $st; if ($g.all) { if ($g.kind -ne 'empty') { $none += $p } } elseif ($g -or $p.scan.TooBig) { $part += $p } } }
    @{ none = $none; part = $part }
}
function Format-PcbGaps($g) { @(if ($g.none.Count) { "$(Format-Many $g.none.Count 'switched on row') $(if ($g.none.Count -eq 1) { 'saves' } else { 'save' }) nothing" }; if ($g.part.Count) { "$($g.part.Count) only a part" }) -join ', ' }
function Get-PcbWarn($st) { if ($st.free -lt 0) { 'NOT CONNECTED: connect it, or D = another drive' } elseif ($st.reset) { 'CAREFUL: a reset erases this drive' } else { '' } }
function Get-PcbLegend($st, $sum, $now, [switch]$Lines) {
    # The words for the drive picture, each with its own colour.
    if ($st.free -lt 0) { return }; $short = $sum.need + $PcbSpare - $st.free; $ink = if ($short -gt 0) { $C.red } else { $C.highlight }
    $all1 = @("$($C.dim)$($Block * 2) $($C.text)$(Format-Size ([Math]::Max([long]0, $st.total - $st.free))) used now", "$ink$($Block * 2) $(Format-Size $now.need) this backup", $(if ($short -gt 0) { "$($C.red)TOO BIG: $(Format-Size $short) short" } else { "$($C.bar)  $($C.black) $($C.text)$(Format-Size ([Math]::Max([long]0, $st.free - $now.need))) stays free" }))
    if ($Lines) { $all1 } else { $all1 -join '   ' }
}
function Get-PcbSide($st, $page, $sum, $now, $wide, $high) {
    # The panels on the right in a big window: the drive, this backup, the chosen row, my backups.
    $out = New-Object Collections.Generic.List[string]; $warn = Get-PcbWarn $st; $roomy = $high -ge 34
    $out.Add((Get-PcbLine 'THE DRIVE' $wide)); $out.Add("$($C.white)$(Get-Cut "$(Get-PcbDriveName $st $st.base)" $wide)"); $out.Add("$($C.dim)$(Get-Cut $st.base $wide)"); if ($warn) { $out.Add("$($C.red)$(Get-Cut $warn $wide)") }
    $bar = Get-PcbBar $wide $st.total $st.free $now.need; $out.Add($bar); if ($roomy) { $out.Add($bar); $out.Add('') }; foreach ($l in @(Get-PcbLegend $st $sum $now -Lines)) { $out.Add($l) }; $out.Add('')
    $key = "$wide|$high|$($page.at)|$($page.turn)|$($out.Count)"
    $out.Add((Get-PcbLine 'THIS BACKUP' $wide))
    $out.Add("$($C.white)$($sum.n) of $($st.all.Count) switched on   $(Format-Many $now.files)   $(Format-Size $now.need)")
    $out.Add("$($C.text)$(if ($sum.n) { "Takes $(Format-Span $sum.time)" } else { 'Nothing is switched on' })$(if ($sum.wait) { ', still looking' })$(if ($st.old -and $sum.size -gt $sum.need) { "$($C.dim)   the rest is on the drive already" })")
    if ($page.sideKey -ne $key) {
        $page.sideKey = $key; $low = New-Object Collections.Generic.List[string]
        $gaps = Format-PcbGaps (Get-PcbGaps $st.all $st); if ($gaps) { $low.Add("$($C.red)! $(Get-Cut $gaps ($wide - 2))") }
        $low.Add("$($PcbInk.go)  S  $(if ($st.old) { 'SAVE WHAT IS NEW' } else { 'START THE BACKUP' })  $($C.black)$(if ($st.last) { "   $($PcbInk.off)  U  UPDATE$(if ($wide -ge 56) { ' THE LAST ONE' })  $($C.black)" })"); $low.Add('')
        $p = $st.rows[$page.at]; $left = $high - $out.Count - $low.Count; $mine = [Math]::Min($(if ($st.found.Count) { 2 + 2 * $st.found.Count } else { 3 }), [Math]::Max(4, $left - 8)); $tall = [Math]::Max(1, [Math]::Min(9, $left - $mine - 3))
        $low.Add((Get-PcbLine (Get-Cut $p.name.ToUpper() ($wide - 4)) $wide))
        if (-not $p.head) { $o = Get-PcbSeen $p $st; $low.Add("$($C.white)$(if ($p.on) { 'Will be saved' } else { 'Stays out of this backup' })$($C.dim), on the drive now: $($C.text)$(Get-Cut $o.text ([Math]::Max(4, $wide - 46)))") } else { $tall++ }
        $more = @(Get-Wrapped (Get-PcbDetail $p $sum $st) $wide); $g = if (-not $p.head) { Get-PcbGap $p $st }
        for ($i = 0; $i -lt [Math]::Min($tall, $more.Count); $i++) { $l = $more[$i]; if ($i -eq $tall - 1 -and $more.Count -gt $tall) { $l = Get-Cut "$l ..." $wide }; $low.Add("$(if ($g -and $g.kind -ne 'empty' -and $i -lt 2) { $C.red } else { $C.text })$l") }
        $low.Add(''); foreach ($l in @(Get-PcbMineLines $st $wide ([Math]::Max(3, $high - $out.Count - $low.Count)))) { $low.Add($l) }; $page.side = $low
    }
    $out.AddRange($page.side); if ($out.Count -gt $high) { $out.RemoveRange($high, $out.Count - $high) }; , $out
}
function Get-PcbFrame($st, $page) {
    # All lines of the main page for this window.
    $cfg = $st.cfg; $wide = Get-PcbWide; $high = [Math]::Max(12, [Console]::WindowHeight - 6); if (-not $PcbInk) { Set-PcbPaint }
    $sum = Get-PcbSum $st.all $st.speed; $now = Step-PcbEase $page $sum; $out = New-Object Collections.Generic.List[string]
    $p = $st.rows[$page.at]; $near = $wide -lt 100
    $foot = @(Get-PcbKeys @('Enter', $(if ($p.head) { 'switch the group' } elseif ($near) { 'switch' } else { 'switch on or off' }); 'S', 'start'; 'M', 'my backups'; if ($st.last) { 'U', 'update' }; 'F', $(if ($near) { 'find' } else { 'find a file' }); 'O', 'order'; 'A', $(if ($near) { 'add' } else { 'add a folder' }); 'D', 'drive'; 'R', 'restore'; if ($p.own) { 'X', 'take off' }; 'Esc', 'back') $wide)
    if ($wide -ge 136 -and $high -ge 28) {      # a big window: the list on the left, the panels on the right
        foreach ($l in Get-PcbChoices $cfg $wide -Tall) { $out.Add($l) }; $out.Add('')
        $body = $high - $out.Count - $foot.Count - 1; $right = [Math]::Max(48, [Math]::Min(84, [int]($wide * 0.36))); $left = $wide - $right - 4
        $key = "$left|$body|$($page.at)|$($page.turn)"; if ($page.slide -or $page.listKey -ne $key) { $page.listKey = $key; $page.list = @(Get-PcbListLines $st $page $left $body | ForEach-Object { Get-PcbPad $_ $left }) }
        $side = Get-PcbSide $st $page $sum $now $right $body
        for ($i = 0; $i -lt $body; $i++) { $out.Add("$(if ($i -lt $page.list.Count) { $page.list[$i] } else { ' ' * $left })    $(if ($i -lt $side.Count) { Get-PcbPad $side[$i] $right })") }
        $out.Add('')
    } else {
        $rich = $high -ge 34 -and $wide -ge 100; foreach ($l in @(Get-PcbChoices $cfg $wide -Tall:$rich)) { $out.Add($l) }; if ($rich) { $out.Add('') }
        $warn = Get-PcbWarn $st; $out.Add("$($C.text)$(Get-Cut "Saves to $(Get-PcbDriveName $st $st.base)  $($st.base)" ([Math]::Max(12, $wide - $warn.Length - 2)))$(if ($warn) { "  $($C.red)$warn" })")
        $say = Get-PcbLegend $st $sum $now; $n = Get-PcbLong $say; if (-not $near -and $wide - $n -ge 40) { $out.Add("$(Get-PcbBar ($wide - $n - 3) $st.total $st.free $now.need)   $say") } else { $out.Add((Get-PcbBar $wide $st.total $st.free $now.need)); $out.Add("$say") }
        $gaps = Format-PcbGaps (Get-PcbGaps $st.all $st); $l = "$($sum.n) of $($st.all.Count) on   $(Format-Many $now.files)   $(Format-Size $now.need)   $(if ($near) { Format-PcbTime $sum.time } else { Format-Span $sum.time })$(if ($sum.wait) { ', still looking' })"
        if ($near) { $gaps = $gaps -replace ' switched on rows?', '' }; $room = $wide - $l.Length - 18; $out.Add("$($C.dim)This backup  $($C.white)$(Get-Cut $l ($wide - 13))$(if ($gaps -and $room -gt 12) { "   $($C.red)! $(Get-Cut $gaps $room)" })")
        $out.Add((Get-PcbMineLine $st $wide)); if ($high -ge 22) { $out.Add('') }
        $tall = if ($high -ge 34) { 5 } elseif ($high -ge 28) { 4 } elseif ($high -ge 22) { 3 } else { 2 }; $room = [Math]::Max(4, $high - $out.Count - $tall - $foot.Count - $(if ($high -ge 22) { 1 } else { 0 }))
        $heads = @($st.rows | Where-Object { $_.head }).Count; $spare = $room - ($st.rows.Count + $heads); $extra = @(); if ($spare -ge 6 -and 2 * $st.rows.Count -gt $room) { $extra = @(''; Get-PcbMineLines $st $wide ($spare - 1)); $room -= $extra.Count }
        $key = "$wide|$room|$($page.at)|$($page.turn)"; if ($page.slide -or $page.listKey -ne $key) { $page.listKey = $key; $page.list = @(Get-PcbListLines $st $page $wide $room) }
        foreach ($l in $page.list) { $out.Add($l) }; foreach ($l in $extra) { $out.Add($l) }; if ($high -ge 22) { $out.Add('') }
        $g = if (-not $p.head) { Get-PcbGap $p $st }; $more = @(Get-Wrapped (Get-PcbDetail $p $sum $st) $wide)
        for ($i = 0; $i -lt $tall; $i++) { $l = if ($i -lt $more.Count) { $more[$i] } else { '' }; if ($i -eq $tall - 1 -and $more.Count -gt $tall) { $l = Get-Cut "$l ..." $wide }; $out.Add("$(if ($g -and $g.kind -ne 'empty' -and -not $i) { $C.red } else { $C.text })$l") }
    }
    foreach ($l in $foot) { $out.Add($l) }
    if ($out.Count -gt $high) { $out.RemoveRange($high, $out.Count - $high) }
    $out
}
