# The ASCII art library, the picture slot on the main menu, and the Customization page. layouts.ps1 loads this file.
# A theme is colours and layout. The picture is separate: C on the main menu goes through the ones you picked, in the colours of the theme.
# Your own art is a text file in KIT\art. It may start with "# name: ", "# by: " and "# about: " lines. A line with only === starts the next step of a moving one.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$ArtDir = Join-Path $Kit 'art'
$ArtMost = 5                       # how many pictures C goes through
$ArtLimit = 240, 120               # the biggest art that is kept, in characters
$ArtWide = '[\u1100-\u115f\u2e80-\ua4cf\uac00-\ud7a3\ud800-\udfff\uf900-\ufaff\ufe30-\ufe4f\uff00-\uff60]'      # characters that take two places
$script:Arts = $null               # the library, read once
$script:ArtNow = $null             # the picture C shows on a menu like Reactor, until you keep it. Ink has $InkNow.

# ---------------------------------------------------------------- the library
function Get-Arts {
    # Every picture by its id: the ones that come with the kit, then yours, as 'my:<file name>'.
    if ($script:Arts) { return $script:Arts }
    $all = [ordered]@{}
    foreach ($id in $InkPictures.Keys) { $all[$id] = @{ id = $id; name = $InkPictures[$id]; by = ''; own = $false } }
    foreach ($f in @(Get-ChildItem -LiteralPath $ArtDir -Filter '*.txt' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $a = @{ id = "my:$($f.BaseName)"; name = $f.BaseName; by = ''; about = ''; own = $true; file = $f.FullName }
        try { foreach ($l in @(Get-Content -LiteralPath $f.FullName -TotalCount 3 -Encoding UTF8)) { if ($l -match '^# (name|by|about): *(.+)$') { $a[$Matches[1]] = ($Matches[2] -replace '[\x00-\x1f\x7f-\x9f]', '').Trim() } else { break } } } catch { }
        $all[$a.id] = $a
    }
    $script:Arts = $all
    $all
}
function Get-ArtName($id) { $a = (Get-Arts)[$id]; if ($a) { $a.name } else { "The theme's own" } }
function Get-ArtPicks {
    # The pictures C goes through, in the order of the library. Never empty.
    $all = Get-Arts; $want = "$($Set.artPicks)".Split('|')
    $picks = @(foreach ($id in $all.Keys) { if ($id -in $want) { $id } })
    if (-not $picks) {
        # Nothing chosen yet: the first ones, and the one that was kept before there was a library.
        $picks = @($all.Keys | Select-Object -First $ArtMost)
        if ($all.Contains("$($Set.layoutPicture)") -and $Set.layoutPicture -notin $picks) { $picks[-1] = $Set.layoutPicture }
    }
    @($picks | Select-Object -First $ArtMost)
}
function Set-ArtPicks($ids) { $Set.artPicks = @($ids) -join '|' }
function Add-ArtPick($id) {
    # $false when C already has as many pictures as it can.
    $picks = @(Get-ArtPicks); if ($id -in $picks) { return $true }
    if ($picks.Count -ge $ArtMost) { return $false }
    Set-ArtPicks ($picks + $id); $true
}
function Save-Art($lines, $name, $by, $about) {
    # A new file in KIT\art. Returns its id.
    $slug = ("$name".ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $slug) { $slug = 'picture' }
    $slug = $slug.Substring(0, [Math]::Min(30, $slug.Length)).Trim('-'); $file = $slug; $n = 2
    while (Test-Path -LiteralPath (Join-Path $ArtDir "$file.txt")) { $file = "$slug-$n"; $n++ }
    New-Item -ItemType Directory -Force $ArtDir | Out-Null
    $head = @("# name: $name"; if ($by) { "# by: $by" }; if ($about) { "# about: $about" })
    [IO.File]::WriteAllText((Join-Path $ArtDir "$file.txt"), (($head + $lines) -join "`r`n"), $Utf8)
    $script:Arts = $null
    "my:$file"
}
function Remove-Art($id) {
    $a = (Get-Arts)[$id]; if (-not $a.own) { return }
    $picks = @(Get-ArtPicks | Where-Object { $_ -ne $id })
    Remove-Item -LiteralPath $a.file -Force
    $script:Arts = $null; Set-ArtPicks $picks; Save-Settings
}
function Import-OldArt {
    # Art used to be saved as a whole theme, KIT\themes\art-<name>. Those that hold only a picture move to the library. The old folder goes to KIT\art\_old-themes.
    $new = @{}
    foreach ($dir in @(Get-ChildItem -LiteralPath $Themes -Directory -Filter 'art-*' -ErrorAction SilentlyContinue)) {
        $core = Join-Path $dir.FullName 'core.txt'
        if (-not (Test-Path -LiteralPath $core) -or @('opening.txt', 'title.txt' | Where-Object { Test-Path -LiteralPath (Join-Path $dir.FullName $_) })) { continue }
        try {
            $json = try { [IO.File]::ReadAllText((Join-Path $dir.FullName 'theme.json')) | ConvertFrom-Json } catch { $null }
            $name = "$($json.name)"; if (-not $name) { $name = $dir.Name.Substring(4) }
            $old = Join-Path $ArtDir '_old-themes'; New-Item -ItemType Directory -Force $old | Out-Null
            $to = Join-Path $old $dir.Name; $n = 2; while (Test-Path -LiteralPath $to) { $to = Join-Path $old "$($dir.Name)-$n"; $n++ }
            $lines = [IO.File]::ReadAllText($core).TrimEnd() -split "`r?`n"
            $id = Save-Art $lines $name "$($json.author)" "$($json.about)"
            try { Move-Item -LiteralPath $dir.FullName -Destination $to } catch { Remove-Item -LiteralPath (Get-Arts)[$id].file -Force; $script:Arts = $null; throw }
            $new[$dir.Name] = $id
        } catch { }      # a stick that cannot be written: it stays a theme
    }
    if (-not $new.Count) { return }
    # They get a place on C. Before you have chosen anything, they take the place of some that come with the kit.
    $picks = @(Get-ArtPicks); $add = @($new.Values | Sort-Object | Select-Object -First ($ArtMost - 1))
    if (-not $Set.artPicks) {
        $keep = $ArtMost - $add.Count; $kept = Get-InkPicture
        $picks = @($kept) + @($picks | Where-Object { $_ -ne $kept -and $_ -notin $add }) | Select-Object -First $keep
    }
    Set-ArtPicks (@($picks) + $add | Select-Object -First $ArtMost)
    # The one that was in use as a theme stays on the menu, now as the picture.
    foreach ($k in 'themeBefore', 'theme') {
        if ($new[$Set[$k]]) { $id = $new[$Set[$k]]; $Set[$k] = 'reactor'; if (Add-ArtPick $id) { $Set.themeArt = $id } }
    }
    Save-Settings
}

# ---------------------------------------------------------------- the picture on the menu
function Get-ArtId {
    # The picture in use with the theme in use. 'own' = the core that belongs to a theme like Reactor.
    if ($script:T.whole) { return (Get-InkPicture) }
    $picks = @(Get-ArtPicks)
    foreach ($id in $script:ArtNow, $Set.themeArt) { if ($id -and ($id -eq 'own' -or $id -in $picks)) { return "$id" } }
    'own'
}
function Set-ArtNow($id) { if ($script:T.whole) { $script:InkNow = $id } else { $script:ArtNow = $id } }
function Step-Art($step = 1) {
    # What C does.
    Set-ArtNow (Get-Next $(if ($script:T.whole) { @(Get-ArtPicks) } else { @('own') + @(Get-ArtPicks) }) (Get-ArtId) $step)
}
function Save-ArtNow { $id = Get-ArtId; if ($script:T.whole) { $Set.layoutPicture = $id } else { $Set.themeArt = $id }; Save-Settings }

function Get-ArtInk {
    # The colours art is painted in. They always come from the theme.
    $t = $script:T; if ($t.whole) { return $t.ink }
    $n = { param($c) $c[0] * 65536 + $c[1] * 256 + $c[2] }
    @{ back = 0; ink = & $n $t.rgb.accent; main = & $n $t.rgb.highlight; from = & $n $t.art[0]; to = & $n $t.art[1] }
}
function Get-ArtShots($a) {
    # The steps of a text art, all of the same size. Hidden codes are dropped.
    if ($a.shots) { return }
    try {
        $text = [IO.File]::ReadAllText($a.file) -replace "`r", '' -replace "`t", '    ' -replace '[\x00-\x09\x0b-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\ufeff]', '' -replace $ArtWide, '?'
        $text = ($text -replace '\A(# (name|by|about):[^\n]*(\n|\z)){1,3}', '').TrimEnd()
        if (-not $text) { throw 'This file is empty.' }
        $shots = @([regex]::Split($text, '\n=== *\n') | Select-Object -First 60 | ForEach-Object { , @($_.Split("`n") | Select-Object -First $ArtLimit[1] | ForEach-Object { $s = $_.TrimEnd(); $s.Substring(0, [Math]::Min($s.Length, $ArtLimit[0])) }) })
    } catch { $shots = @(, @('I cannot read this art.')) }
    $a.w = 1; $a.h = 1
    foreach ($s in $shots) { $a.h = [Math]::Max($a.h, $s.Count); foreach ($l in $s) { $a.w = [Math]::Max($a.w, $l.Length) } }
    $a.fit = @{}
    $a.shots = @($shots | ForEach-Object { $s = $_; , [string[]]@(for ($i = 0; $i -lt $a.h; $i++) { "$($s[$i])".PadRight($a.w) }) })
}
function Get-ArtFit($a, $n, $rows, $cols) {
    # One step of an art, made to fit the slot. Big art is redrawn smaller, or cut to its middle on a PC that does not allow that.
    $key = "$n|$rows|$cols"; if ($a.fit[$key]) { return $a.fit[$key] }
    if ($a.w -le $cols -and $a.h -le $rows) { $f = @{ lines = $a.shots[$n]; w = $a.w; h = $a.h } }
    else {
        try {
            $k = [Math]::Min($cols / $a.w, $rows / $a.h); $w = [Math]::Max(1, [int][Math]::Floor($a.w * $k)); $h = [Math]::Max(1, [int][Math]::Floor($a.h * $k))
            $ink = @((-join $a.shots[$n]).Replace(' ', '').ToCharArray() | Group-Object -CaseSensitive | Sort-Object Count -Descending)
            if ($ink -and $ink[0].Count -gt 0.6 * ($ink | Measure-Object Count -Sum).Sum) {
                # Filled with one character, like big letters: leaving out rows and columns keeps the shape clean.
                $lines = @(for ($y = 0; $y -lt $h; $y++) { $from = $a.shots[$n][[int][Math]::Floor(($y + 0.5) / $k)]; -join $(for ($x = 0; $x -lt $w; $x++) { $from[[int][Math]::Floor(($x + 0.5) / $k)] }) })
            } else {
                Start-Draw; $b = [KitDraw]::Render($a.shots[$n])
                try { $lines = [KitDraw]::Convert($b, $w, $h, $false) } finally { $b.Dispose() }
            }
            $f = @{ lines = $lines; w = $w; h = $lines.Count }
        } catch {
            $x = [Math]::Max(0, [int](($a.w - $cols) / 2)); $y = [Math]::Max(0, [int](($a.h - $rows) / 2)); $w = [Math]::Min($cols, $a.w); $h = [Math]::Min($rows, $a.h)
            $f = @{ lines = @($a.shots[$n][$y..($y + $h - 1)] | ForEach-Object { $_.Substring($x, $w) }); w = $w; h = $h }
        }
    }
    $a.fit[$key] = $f
    $f
}
function Show-ArtSlot($g, $id, $row, $col, $rows, $cols, $t, $p) {
    # Paints one picture from the library in a box of $g. t = seconds, p = how far it has appeared.
    if ($rows -lt 1 -or $cols -lt 1) { return }
    $a = (Get-Arts)[$id]; $c = Get-ArtInk
    if ($a.own) {
        Get-ArtShots $a
        $f = Get-ArtFit $a ([int][Math]::Floor($t / 0.2) % $a.shots.Count) $rows $cols
        $from, $to = if ($script:T.whole) { $c.ink, $c.main } else { $c.from, $c.to }
        $g.Fill($row, $col, $rows, $cols, $c.back)
        $top = $row + [int][Math]::Floor(($rows - $f.h) / 2); $left = $col + [int][Math]::Floor(($cols - $f.w) / 2)
        for ($i = 0; $i -lt $f.h; $i++) { $g.Text($top + $i, $left, "$($f.lines[$i])", [KitGrid]::Mix($c.back, [KitGrid]::Mix($from, $to, $i / [Math]::Max(1, $f.h - 1)), $p)) }
        return
    }
    $kind = $id; $bits = $null
    if ($kind -eq 'logo') {
        $agent = try { Get-Agent } catch { @{ id = ''; name = 'Kit' } }
        $kind = if ($agent.id -in 'claude', 'codex', 'opencode', 'grok') { $agent.id } else { 'letter' }
        # Your own agent gets its first letter.
        if ($kind -eq 'letter') { [void](Get-BigWord 'A'); $bits = [string[]]$script:Letters["$($agent.name)".Substring(0, 1).ToUpperInvariant()] }
    }
    $g.Picture($kind, $row, $col, $rows, $cols, $t, $c.back, $c.ink, $c.main, $p, $bits)
}
function New-ArtGrid($id, $row, $col, $wide, $high) {
    # A picture from the library in a box on a page. Get-WholeArt in layouts.ps1 makes its frames.
    Start-Grid; $g = New-Object KitGrid $wide, $high, 0, 0
    $g.OutTop = $script:Row0 + $row - 1; $g.OutLeft = $script:Col0 + $col - 1; $g.Part = $true
    @{ g = $g; back = (Get-ArtInk).back; slot = $id }
}

# ---------------------------------------------------------------- the Customization page
function Show-Customization($Pick) {
    # Your library on the left, the chosen picture on the right. $Pick = the one to start on.
    $at = 0; $note = ''; $bad = $false; $draw = $true; $page = $true; $new = $true; $size = ''; $delete = $null
    if (-not $Pick) { $Pick = Get-ArtId }
    while ($true) {
        if ($page) {
            $page = $false; $draw = $true; $new = $true; $size = Get-Size
            $script:Arts = $null      # a file you just put in KIT\art shows up too
            $ids = @(if (-not $script:T.whole) { 'own' }) + @((Get-Arts).Keys); $at = [Math]::Max(0, [array]::IndexOf($ids, "$Pick"))
            Show-Page 'Customization'; Out-Raw "$E[?25l"
            $w = [Console]::WindowWidth; $h = [Console]::WindowHeight
            $show = $w -ge 74 -and $h -ge 16; $left = if ($show) { 42 } else { [Math]::Max(20, $w - 4) }; $room = [Math]::Max(1, $h - 12)
            $box = @{ row = 5; col = $left + 5; wide = [Math]::Min(70, $w - $left - 7); high = [Math]::Min(34, $h - 10) }
        }
        if ($draw) {
            $draw = $false; $picks = @(Get-ArtPicks); $now = Get-ArtId; $wide = [Math]::Max(1, $w - 4)
            $line = { param($r, $text, $paint, $n) "$E[$r;3H$($C.black)$paint$((Get-Short $text $n).PadRight($n))" }
            $out = "$E[?2026h$(& $line 5 'ASCII ART LIBRARY' $C.dim $left)$(& $line 6 "C on the main menu: $($picks.Count) of $ArtMost chosen" $C.text $left)"
            $first = [Math]::Max(0, [Math]::Min($at - [int][Math]::Floor($room / 2), $ids.Count - $room))
            for ($i = $first; $i -lt [Math]::Min($ids.Count, $first + $room); $i++) {
                $id = $ids[$i]; $a = (Get-Arts)[$id]; $on = $i -eq $at; $in = $id -eq 'own' -or $id -in $picks
                $what = if ($id -eq $now) { 'on the menu' } elseif ($a.own) { 'yours' } else { '' }
                $name = (Get-Short (Get-ArtName $id) ($left - 20)).PadRight($left - 19)
                $out += "$E[$(8 + $i - $first);3H$(if ($on) { "$($C.bar)$($C.highlight)$Arrow " } else { "$($C.black)  " })$(if ($in) { "$($C.accent)[x] " } else { "$($C.dim)[ ] " })$(if ($on) { $C.white } else { $C.text })$name$(if ($id -eq $now) { $C.highlight } else { $C.dim })$($what.PadRight(13))$($C.black)"
            }
            $a = (Get-Arts)[$ids[$at]]
            $say = if ($note) { $note } elseif ($ids[$at] -eq 'own') { "$($script:T.name)'s own picture. It is always there with C." } elseif ($a.own) { (@($a.about; if ($a.by) { "by $($a.by)" }) | Where-Object { $_ }) -join ', ' } else { 'Comes with the kit.' }
            $out += & $line ($h - 3) $say $(if ($bad) { $C.red } elseif ($note) { $C.green } else { $C.dim }) $wide
            $out += & $line ($h - 2) 'Up/Down move   Space in or out of C   Enter show it on the menu' $C.dim $wide
            $out += & $line ($h - 1) "N new art$(if ($a.own) { '   Delete remove from the library' })   Esc back" $C.dim $wide
            Out-Raw "$out$($C.text)$E[?2026l"
        }
        if ($new -and $show) {
            # Another picture: empty the box first, because a theme's own core does not paint every place.
            $new = $false; $tick = 0; $next = 0; $clock = [Diagnostics.Stopwatch]::StartNew(); $view = $null; $core = $null
            Out-Raw (-join (0..($box.high - 1) | ForEach-Object { "$E[$($box.row + $_);$($box.col)H$($C.black)$(' ' * $box.wide)" }))
            try {
                if ($ids[$at] -ne 'own') { $view = New-ArtGrid $ids[$at] $box.row $box.col $box.wide $box.high }
                elseif ($box.wide -ge 40 -and $box.high -ge 20) { $core = $true }
                else { Out-Raw "$E[$($box.row + 1);$($box.col)H$($C.dim)$(Get-Short 'A bigger window shows it here.' $box.wide)" }
            } catch { Out-Raw "$E[$($box.row + 1);$($box.col)H$($C.dim)$(Get-Short $_.Exception.Message $box.wide)" }
        }
        if (($view -or $core) -and ($tick -eq 0 -or $Set.animations) -and $clock.ElapsedMilliseconds -ge $next) {
            $next = $clock.ElapsedMilliseconds + 80
            if ($view) { $out = Get-WholeArt $view ($tick * 1.6) }
            else {
                $script:Row0 = $box.row - 3 + [int][Math]::Floor(($box.high - 20) / 2); $script:Col0 = $box.col - 3 + [int][Math]::Floor(($box.wide - 40) / 2)
                try { $out = Get-CoreFrame (Get-ThemeArt 'own') $tick } finally { $script:Row0 = 0; $script:Col0 = 0 }
            }
            if ($Set.transparent -and -not $script:T.whole) { $out = Remove-Black $out }
            Out-Raw "$out$($C.black)$($C.text)"; $tick++
        }
        while (-not $page -and [Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            if (Test-PaletteKey $key -Slash) { Open-Palette }
            $id = $ids[$at]; $a = (Get-Arts)[$id]; $note = ''; $bad = $false; $draw = $true; $sure = $delete -eq $id; $delete = $null
            $full = "C has its $ArtMost pictures. Take one out first, with Space."
            switch ("$($key.Key)") {
                'UpArrow'   { $at = ($at + $ids.Count - 1) % $ids.Count; $new = $true; Play 'move' }
                'DownArrow' { $at = ($at + 1) % $ids.Count; $new = $true; Play 'move' }
                'Spacebar' {
                    if ($id -eq 'own') { $note = 'This one belongs to the theme, so it is always there.' }
                    elseif ($id -notin $picks) { if (Add-ArtPick $id) { Save-Settings; $note = "C shows $($a.name) too." } else { $note = $full; $bad = $true } }
                    elseif ($picks.Count -eq 1) { $note = 'C needs at least one picture. Add another one first.'; $bad = $true }
                    else { Set-ArtPicks @($picks | Where-Object { $_ -ne $id }); Save-Settings; $note = "C skips $($a.name) now. It stays in the library." }
                    $picks = @(Get-ArtPicks)
                }
                'Enter' {
                    if ($id -eq 'own' -or (Add-ArtPick $id)) { Set-ArtNow $id; Save-ArtNow; $note = "$(Get-ArtName $id) is on the main menu now." } else { $note = $full; $bad = $true }
                }
                'N' {
                    $Pick = $id; $page = $true
                    try { $made = @(Add-WebArt)[-1] } catch [KitBack] { $made = $null }
                    if ($made) {
                        $Pick = $made
                        if (Add-ArtPick $made) { Set-ArtNow $made; Save-Settings; $note = "$(Get-ArtName $made) is in the library, and on C." }
                        else { $note = "Saved in the library. C is full: take one out with Space, then add this one." }
                    }
                }
                'Delete' {
                    if (-not $a.own) { $note = 'This one comes with the kit. Space takes it out of C.' }
                    elseif (-not $sure) { $delete = $id; $note = "Press Delete again to delete $($a.name) for good. Any other key keeps it."; $bad = $true }
                    else {
                        try { Remove-Art $id; $note = "$($a.name) is deleted."; $Pick = $ids[[Math]::Max(0, $at - 1)]; $page = $true }
                        catch { $note = $_.Exception.Message; $bad = $true }
                    }
                }
                'Escape' { return }
                default { if ("$($key.KeyChar)" -eq '0') { return } }
            }
        }
        if ($size -ne (Get-Size)) { do { $size = Get-Size; Start-Sleep -Milliseconds 120 } while ($size -ne (Get-Size)); $Pick = $ids[$at]; $page = $true }
        Start-Sleep -Milliseconds 25
    }
}
