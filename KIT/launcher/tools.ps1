# The Toolbox (key T): missions and search. menu.ps1 loads this file. To add a tool, add a row to $Tools.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$MissionFile = Join-Path $Data 'missions.json'

$Tools = @(
    @{ group = 'EVERY DAY'; key = 'M'; name = 'Missions';       info = 'Tasks and deadlines';            run = { Show-Missions } }
    @{ group = 'EVERY DAY'; key = 'S'; name = 'Search all';     info = 'Ideas, tasks and scripts'; run = { Search-Everything } }
)
$ToolColours = @{ 'EVERY DAY' = "$E[38;2;255;209;102m" }

function Show-Toolbox {
    $groups = @($Tools | ForEach-Object { $_.group } | Select-Object -Unique)
    $at = 0; $draw = $true
    while ($true) {
        if ($draw) {
            Show-Page 'Toolbox'; $draw = $false; $size = Get-Size
            $roomy = [Console]::WindowWidth -ge 110 -and [Console]::WindowHeight -ge 26
            if ($roomy) {
                for ($g = 0; $g -lt $groups.Count; $g++) { Out-Raw "$(At 6 (3 + $g * 38))$($ToolColours[$groups[$g]])$($groups[$g])$(At 7 (3 + $g * 38))$($HLine * 34)" }
                Out-Raw "$(At 27 3)$($C.dim)Press a letter, or use the arrow keys and Enter"
            } else { foreach ($t in $Tools) { Say-Line "$($t.key)  $($t.name.PadRight(16)) $($t.info)" } }
        }
        if ($roomy) {
            $out = "$E[?25l"; $gap = if (@($Tools | Group-Object { $_.group } | Where-Object { $_.Count -gt 6 }).Count) { 2 } else { 3 }      # closer together when a column holds more than six
            for ($i = 0; $i -lt $Tools.Count; $i++) {
                $t = $Tools[$i]; $g = [array]::IndexOf($groups, $t.group)
                $r = 9 + $gap * (@($Tools[0..$i] | Where-Object { $_.group -eq $t.group }).Count - 1); $q = 3 + $g * 38
                $on = $i -eq $at; $back = if ($on) { $C.bar } else { $C.black }
                $out += "$(At $r $q)$back$($ToolColours[$t.group])$(if ($on) { $Arrow } else { ' ' }) $($t.key)  $($C.white)$($t.name.PadRight(30))$(At ($r + 1) $q)$back     $(if ($on) { $C.text } else { $C.dim })$($t.info.PadRight(30))$($C.black)"
            }
            Out-Raw $out
        }
        while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) { Start-Sleep -Milliseconds 25 }
        if ($size -ne (Get-Size)) {      # the window changed: wait until it stops, then draw the page again
            do { $size = Get-Size; Start-Sleep -Milliseconds 120 } while ($size -ne (Get-Size))
            $draw = $true; continue
        }
        $key = [Console]::ReadKey($true); $run = $null
        if ($key.Key -eq 'Escape' -or $key.KeyChar -eq '0') { return }
        $mine = $Tools[$at].group; $column = @(0..($Tools.Count - 1) | Where-Object { $Tools[$_].group -eq $mine }); $place = [array]::IndexOf($column, $at)
        switch ($key.Key) {
            'UpArrow' { $at = $column[($place + $column.Count - 1) % $column.Count]; Play 'move' }
            'DownArrow' { $at = $column[($place + 1) % $column.Count]; Play 'move' }
            { $_ -in 'LeftArrow', 'RightArrow' } {
                $next = $groups[([array]::IndexOf($groups, $mine) + $(if ($key.Key -eq 'LeftArrow') { $groups.Count - 1 } else { 1 })) % $groups.Count]
                $other = @(0..($Tools.Count - 1) | Where-Object { $Tools[$_].group -eq $next }); $at = $other[[Math]::Min($place, $other.Count - 1)]; Play 'move'
            }
            'Enter' { $run = $Tools[$at] }
            default { for ($i = 0; $i -lt $Tools.Count; $i++) { if ($Tools[$i].key -eq "$($key.KeyChar)") { $at = $i; $run = $Tools[$i] } } }
        }
        if (-not $run) { continue }
        Play 'launch'
        try { & $run.run } catch [KitBack] { } catch { Show-Page $run.name; Say-Line $_.Exception.Message $C.red; Wait-Key }
        $draw = $true
    }
}

# ---------------------------------------------------------------- shared helpers
function Read-Json($file) {
    # A list from a JSON file, or nothing. A damaged file is kept under another name, never overwritten.
    if (-not (Test-Path -LiteralPath $file)) { return }
    try { ([IO.File]::ReadAllText($file) | ConvertFrom-Json) | ForEach-Object { $_ } | Where-Object { $null -ne $_ } }
    catch { Copy-Item -LiteralPath $file "$file.damaged-$([DateTime]::Now.ToString('yyyyMMddHHmmss'))" }
}
function Write-Json($file, $list) {
    # Written beside the old file first, so pulling the stick out cannot leave half a file.
    $json = if ($list -is [hashtable]) { $list | ConvertTo-Json -Depth 6 } else { ConvertTo-Json -InputObject @($list) -Depth 6 }
    New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
    [IO.File]::WriteAllText("$file.new", $json, $Utf8)
    if (Test-Path -LiteralPath $file) { [IO.File]::Replace("$file.new", $file, [NullString]::Value) } else { [IO.File]::Move("$file.new", $file) }
}
function Get-Cut($text, $n) { $text = "$text" -replace '[\x00-\x1f\x7f-\x9f]', ' '; if ($text.Length -gt $n) { $text.Substring(0, $n - 3) + '...' } else { $text } }
function Get-Number($text, $max) { $n = 0; if ([int]::TryParse("$text", [ref]$n) -and $n -ge 1 -and $n -le $max) { $n } else { 0 } }
function Get-Ideas {
    # Newest first.
    if (-not (Test-Path -LiteralPath $IdeaFile)) { return }
    $all = @([IO.File]::ReadAllLines($IdeaFile) | Where-Object { $_ -match '^- \*\*' })
    [array]::Reverse($all)
    foreach ($l in $all) { if ($l -match '^- \*\*(.+?)\*\* ?(.*)$') { @{ when = $Matches[1]; text = $Matches[2] } } }
}

# ---------------------------------------------------------------- missions
function Read-Due($text) {
    # "tomorrow", "fri", "+3", "30 dec" or "2026-12-30". Returns yyyy-MM-dd, '' for none, or $null when unclear.
    $t = "$text".Trim().ToLowerInvariant(); $today = [DateTime]::Today
    $en = [Globalization.CultureInfo]::InvariantCulture
    if (-not $t) { return '' }
    $day = $null; $exact = [DateTime]::MinValue
    if ($t -eq 'today') { $day = $today }
    elseif ($t -match '^tom') { $day = $today.AddDays(1) }
    elseif ($t -match '^\+?(\d{1,3})( ?d(ays?)?)?$') { $day = $today.AddDays([int]$Matches[1]) }
    elseif ($t -match '^(next )?(mon|tue|wed|thu|fri|sat|sun)[a-z]*$') {
        $want = [array]::IndexOf(@('sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat'), $Matches[2])
        $ahead = ($want - [int]$today.DayOfWeek + 7) % 7; if (-not $ahead) { $ahead = 7 }
        $day = $today.AddDays($ahead)
    }
    elseif ([DateTime]::TryParseExact($t, [string[]]('yyyy-M-d', 'd MMM yyyy', 'd MMMM yyyy', 'MMM d yyyy'), $en, 'None', [ref]$exact)) { $day = $exact }
    elseif ([DateTime]::TryParseExact($t, [string[]]('d MMM', 'd MMMM', 'MMM d', 'MMMM d'), $en, 'None', [ref]$exact)) {
        $day = $exact; if ($day -lt $today) { $day = $day.AddYears(1) }    # "3 jan" said in December
    }
    if ($day) { $day.ToString('yyyy-MM-dd', $en) } else { $null }
}
function Get-Days($due) {
    $d = [DateTime]::MinValue
    if ($due -and [DateTime]::TryParseExact("$due", 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { ($d - [DateTime]::Today).Days } else { $null }
}
function Format-Due($due) {
    $n = Get-Days $due
    if ($null -eq $n) { return '' }
    if ($n -eq 0) { 'today' } elseif ($n -eq 1) { 'tomorrow' } elseif ($n -eq -1) { 'yesterday' } elseif ($n -lt 0) { "$(-$n) days late" }
    elseif ($n -lt 7) { [DateTime]::Today.AddDays($n).ToString('dddd', [Globalization.CultureInfo]::InvariantCulture) }
    else { [DateTime]::Today.AddDays($n).ToString('d MMM', [Globalization.CultureInfo]::InvariantCulture) }
}
function Get-Missions([switch]$Open) {
    # Dated ones first, soonest at the top. Finished ones last.
    $all = @(Read-Json $MissionFile)
    if ($Open) { $all = @($all | Where-Object { -not $_.done }) }
    $all | Sort-Object { [bool]$_.done }, { if ($_.due) { "$($_.due)" } else { '9999' } }, { "$($_.at)" }
}
function New-Mission($text, $due) {
    $m = [pscustomobject]@{ text = $text; due = $due; done = $false; at = [DateTime]::Now.ToString('s') }
    Write-Json $MissionFile (@(Read-Json $MissionFile) + $m)
}

function Show-Missions {
    while ($true) {
        Show-Page 'Missions'
        $all = @(Get-Missions); $room = [Math]::Max(5, [Console]::WindowHeight - 14)
        if (-not $all) { Say-Line 'Nothing here yet. Press A to add your first task.' }
        for ($i = 0; $i -lt [Math]::Min($all.Count, $room); $i++) {
            $m = $all[$i]; $n = Get-Days $m.due
            $paint = if ($m.done) { $C.dim } elseif ($null -ne $n -and $n -lt 0) { $C.red } elseif ($null -ne $n -and $n -le 1) { $C.highlight } else { $C.accent }
            $box = if ($m.done) { '[x]' } else { '[ ]' }
            Out-Raw "  $($C.accent)$("$($i + 1)".PadLeft(2))  $paint$box  $(if ($m.done) { $C.dim } else { $C.white })$((Get-Cut $m.text 66).PadRight(68))$paint$(if ($m.done) { 'done' } else { Format-Due $m.due })$($C.text)`r`n"
        }
        if ($all.Count -gt $room) { Say-Line "... and $($all.Count - $room) more" $C.dim }
        $pick = Ask 'Number = tick it off or back on     A = add     D = remove the finished ones     Esc = back'
        if ($pick -in '', '0') { return }
        $n = Get-Number $pick $all.Count
        if ($n) { $all[$n - 1].done = -not $all[$n - 1].done; Write-Json $MissionFile $all; if ($all[$n - 1].done) { Say 'Done. Well played.' } }
        elseif ($pick -eq 'a') {
            $text = (Ask 'What needs doing?') -replace '\s+', ' '
            if (-not $text) { continue }
            do {
                $due = Read-Due (Ask 'When? Such as: tomorrow, fri, 30 dec, +3. Enter = no date')
                if ($null -eq $due) { Say-Line 'I could not read that date.' $C.red }
            } while ($null -eq $due)
            New-Mission $text $due
        }
        elseif ($pick -eq 'd') {
            $done = @($all | Where-Object { $_.done })
            if ($done -and (Ask "Remove $($done.Count) finished? Type yes") -eq 'yes') { Write-Json $MissionFile @($all | Where-Object { -not $_.done }) }
        }
    }
}

function Update-Watch {
    # What the main screen says about tasks. Read each time the menu opens, not on every frame.
    $script:Watch = @{ lines = @() }
    try {
        $open = @(Get-Missions -Open)
        $script:Watch.lines = @($open | Select-Object -First 2 | ForEach-Object { @{ text = (Get-Cut $_.text 28); due = (Format-Due $_.due); days = (Get-Days $_.due) } })
    } catch { }
}
function Get-MissionLines {
    # Two rows under the core on the main screen.
    $out = ''; $w = $script:Watch
    for ($i = 0; $i -lt 2; $i++) {
        $m = if ($w -and $i -lt $w.lines.Count) { $w.lines[$i] } else { $null }
        $text = if ($m) {
            $paint = if ($null -ne $m.days -and $m.days -lt 0) { $C.red } elseif ($null -ne $m.days -and $m.days -le 1) { $C.highlight } else { $C.dim }
            "$($C.accent)$([char]0x25CB) $($C.text)$($m.text.PadRight(30))$paint$($m.due.PadRight(12))"
        } else { ' ' * 44 }
        $out += "$(At (27 + $i) 3)$text"
    }
    $out
}

# ---------------------------------------------------------------- search everything
$SkipFolders = 'node_modules', '.git', '__pycache__', '.venv', 'venv', 'dist', 'build', 'bin', 'obj', 'AppData', '$RECYCLE.BIN', 'System Volume Information'
function Get-TreeFiles($root, $clock, $ms) {
    # Files below a folder, without following links, until the time is up.
    $todo = New-Object Collections.Generic.Queue[string]; $todo.Enqueue($root)
    while ($todo.Count -and $clock.ElapsedMilliseconds -lt $ms) {
        $dir = $todo.Dequeue()
        try {
            foreach ($f in [IO.Directory]::EnumerateFiles($dir)) { $f }
            foreach ($d in [IO.Directory]::EnumerateDirectories($dir)) {
                if ((Split-Path -Leaf $d) -notin $SkipFolders -and -not ([IO.File]::GetAttributes($d) -band [IO.FileAttributes]::ReparsePoint)) { $todo.Enqueue($d) }
            }
        } catch { }
    }
    if ($todo.Count) { $script:SearchCut = $true }
}
function Find-Everything($words) {
    $script:SearchCut = $false
    $match = { param($text) foreach ($w in $words) { if ("$text".IndexOf($w, [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $false } }; $true }
    foreach ($i in @(Get-Ideas)) { if (& $match $i.text) { @{ kind = 'Idea'; text = $i.text; path = $IdeaFile } } }
    foreach ($m in @(Get-Missions)) { if (& $match $m.text) { @{ kind = 'Mission'; text = "$($m.text)$(if ($m.done) { ' (done)' })"; path = $MissionFile } } }
    $clock = [Diagnostics.Stopwatch]::StartNew(); $seen = @{}
    foreach ($r in @($Scripts)) {
        if (-not (Test-Path -LiteralPath $r)) { continue }
        foreach ($f in (Get-TreeFiles $r $clock 6000)) {
            if ($seen[$f]) { continue }; $seen[$f] = 1
            $leaf = Split-Path -Leaf $f
            if (& $match $leaf) { @{ kind = 'File'; text = $leaf; path = $f }; continue }
            if ($leaf -match '\.(md|txt|py|ps1|js|ts|html|css|json|csv|c|cpp|java)$' -and (New-Object IO.FileInfo $f).Length -lt 200KB) {
                try { $body = [IO.File]::ReadAllText($f) } catch { continue }
                if (& $match $body) {
                    $line = @($body -split "`n" | Where-Object { $_.IndexOf($words[0], [StringComparison]::OrdinalIgnoreCase) -ge 0 })[0]
                    @{ kind = 'In file'; text = "${leaf}: $("$line".Trim())"; path = $f }
                }
            }
        }
    }
}
function Search-Everything {
    while ($true) {
        Show-Page 'Search all'
        Say-Line 'Looks in your ideas, your missions and the files in KIT\scripts.' $C.dim
        $words = @((Ask 'Search for? Esc = back') -split '\s+' | Where-Object { $_ })
        if (-not $words) { return }
        Say-Line
        $hits = @(Find-Everything $words); $room = [Math]::Max(5, [Console]::WindowHeight - 17)
        for ($i = 0; $i -lt [Math]::Min($room, $hits.Count); $i++) { Out-Raw "  $($C.accent)$("$($i + 1)".PadLeft(2))  $($C.dim)$($hits[$i].kind.PadRight(9))$($C.text)$(Get-Cut $hits[$i].text 92)`r`n" }
        Say-Line
        Say-Line "$($hits.Count) found$(if ($hits.Count -gt $room) { ", first $room shown" }).$(if ($script:SearchCut) { ' There are a lot of files, so I stopped after six seconds.' })" $C.dim
        while ($hits) {
            $n = Get-Number (Ask 'Number = show where it is     Enter = search again     Esc = back') ([Math]::Min($room, $hits.Count))
            if (-not $n) { break }
            # Shown in Explorer, not opened: a found file could be a program.
            if (Test-Path -LiteralPath $hits[$n - 1].path) { Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$($hits[$n - 1].path)`"" }
        }
        if (-not $hits) { [void](Ask 'Enter = search again     Esc = back') }
    }
}
