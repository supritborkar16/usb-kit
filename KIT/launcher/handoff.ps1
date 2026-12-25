# Handoff (Toolbox, key L): remembers where you stopped, so you can go on from there on any PC. menu.ps1 loads this file, after memory.ps1.
# It keeps names, times and folders in KIT\data\handoff.json, never what is inside your files. Nothing leaves the stick by itself.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$HandoffFile = Join-Path $Data 'handoff.json'
$Set.handoff = $true      # saved with the other settings
if ($saved.handoff -is [bool]) { $Set.handoff = $saved.handoff }

# ---------------------------------------------------------------- noting what you do
function New-Work { @{ start = [DateTime]::Now; open = $null; ideas = @(); projects = [ordered]@{}; last = $null; agent = $null; folder = $null } }
$script:Work = New-Work
function Get-MissionKey($m) { "$($m.at)|$($m.text)" }
function Start-Handoff {
    # At the start of the menu: which missions and ideas are there now, to see later what you finished and added.
    $script:Work = New-Work
    try { $script:Work.open = @(Get-Missions -Open | ForEach-Object { @{ key = (Get-MissionKey $_); text = $_.text } }); $script:Work.ideas = @(Get-Ideas | ForEach-Object { "$($_.when)|$($_.text)" }) } catch { }
}
function Get-Handoff { @(Read-Json $HandoffFile)[0] }
function ConvertTo-AnyPc($path) {
    # A folder without the drive letter of the stick, or the name of the user on this PC.
    $path = "$path"; $me = "$env:USERPROFILE".TrimEnd('\')
    if ($Drive -ne $env:SystemDrive -and $path.StartsWith("$Drive\", [StringComparison]::OrdinalIgnoreCase)) { return '{drive}' + $path.Substring($Drive.Length) }
    if ($me -and $path.StartsWith("$me\", [StringComparison]::OrdinalIgnoreCase)) { return '{home}' + $path.Substring($me.Length) }
    $path
}
function ConvertFrom-AnyPc($path) { "$path".Replace('{drive}', $Drive).Replace('{home}', "$env:USERPROFILE".TrimEnd('\')) }
function Get-StampTime($text) { $d = [DateTime]::MinValue; if ([DateTime]::TryParse("$text", [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { $d } else { [DateTime]::MinValue } }
function Get-ChangedFiles($root, $since) {
    # Names of files changed since then, newest first. It looks for at most 0.7 seconds, and does not open them.
    $clock = [Diagnostics.Stopwatch]::StartNew()
    @(Get-TreeFiles $root $clock 700 | ForEach-Object {
        $t = [IO.File]::GetLastWriteTime($_)
        if ($t -ge $since) { @{ name = $_.Substring($root.TrimEnd('\').Length + 1); at = $t } }
    } | Where-Object { $_.name -notlike '.claude\*' } | Sort-Object { $_.at } -Descending | ForEach-Object { $_.name })
}
function Save-Handoff([switch]$Quick) {
    # Quick leaves the project folders alone. Never a reason for the menu to stop.
    if (-not $Set.handoff) { return }
    try {
        $w = $script:Work; $old = Get-Handoff; $now = [DateTime]::Now
        # Coming back within three hours on the same PC counts as the same piece of work.
        $same = $old -and $old.pc -eq (Get-PcName) -and $old.start -and ($now - (Get-StampTime $old.at)).TotalHours -lt 3
        $start = if ($same) { Get-StampTime $old.start } else { $w.start }
        $done = @(if ($same) { $old.finished })
        if (Test-Path -LiteralPath $MissionFile) {
            $all = @(Get-Missions)
            foreach ($m in $w.open) { $is = @($all | Where-Object { (Get-MissionKey $_) -eq $m.key })[0]; if (-not $is -or $is.done) { $done += $m.text } }
            $done += @($all | Where-Object { $_.done -and (Get-StampTime $_.at) -ge $w.start } | ForEach-Object { $_.text })
            $undone = @($all | Where-Object { -not $_.done } | ForEach-Object { $_.text }); $done = @($done | Where-Object { $_ -and $undone -notcontains $_ } | Select-Object -Unique)
        }
        $from = $w.start.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
        $ideas = @(Get-Ideas | Where-Object { "$($_.when)" -ge $from -and $w.ideas -notcontains "$($_.when)|$($_.text)" } | ForEach-Object { Get-Cut $_.text 200 })
        $ideas = @(@($ideas) + @(if ($same) { $old.ideas }) | Where-Object { $_ } | Select-Object -Unique -First 10)
        if (-not $w.projects.Count -and -not $w.folder -and -not $done -and -not $ideas) { return }
        $list = @(if ($same) { $old.projects | Where-Object { $_ -and -not $w.projects.Contains("$($_.path)") } })
        foreach ($k in @($w.projects.Keys)) {
            $p = $w.projects[$k]; $was = @(if ($same) { $old.projects | Where-Object { $_.path -eq $k } })[0]
            $x = [ordered]@{ name = $p.name; path = $k; files = @($was.files | Where-Object { $_ }); count = [int]$was.count; git = "$($was.git)" }
            $dir = ConvertFrom-AnyPc $k
            if (-not $Quick -and (Test-Path -LiteralPath $dir -PathType Container)) {
                $f = @(Get-ChangedFiles $dir $start); $x.files = @($f | Select-Object -First 12); $x.count = $f.Count; $x.git = "$(Get-GitLine $dir)"
            }
            $list += [pscustomobject]$x
        }
        $new = @{
            pc = (Get-PcName); start = $start.ToString('s'); at = $now.ToString('s'); projects = $list; finished = $done; ideas = $ideas
            last = $(if ($w.last) { $w.last } else { $old.last }); lastName = $(if ($w.last) { $w.projects[$w.last].name } else { $old.lastName })
            agent = $(if ($w.agent) { $w.agent } else { $old.agent }); folder = $(if ($w.folder) { $w.folder } else { $old.folder })
            next = "$($old.next)"; welcomed = "$($old.welcomed)"
        }
        # Nothing new: leave the file alone, so that the time still says when you worked.
        $look = { param($h) ConvertTo-Json -Compress -Depth 6 @($h.pc, $h.start, @($h.projects), @($h.finished), @($h.ideas), $h.last, $h.agent, $h.folder) }
        if ($old -and (& $look $old) -ceq (& $look $new)) { return }
        Write-Json $HandoffFile $new
    } catch { }
}
function Add-HandoffProject($p) {
    # The Workshop calls this when you open a project.
    if (-not $Set.handoff) { return }
    try { $k = ConvertTo-AnyPc (Get-ProjectPath $p); $script:Work.projects[$k] = @{ name = $p.name }; $script:Work.last = $k; Save-Handoff -Quick } catch { }
}
function Start-KitRun($a, $folder) {
    # Just before an agent opens. Gives it the memory, and notes the agent and its folder.
    try { $line = Start-MemoryRun $a; if ($line) { Out-Raw "`r`n  $($C.dim)$line$E[0m`r`n" } } catch { Out-Raw "`r`n  $($C.dim)Your memory could not be added.$E[0m`r`n" }
    if ($Set.handoff) { $script:Work.agent = $a.name; $script:Work.folder = ConvertTo-AnyPc $folder; Save-Handoff -Quick }
}
function Stop-KitRun($a) { try { Stop-MemoryRun $a } catch { }; Save-Handoff }

function Get-KitLine {
    # The one line these tools may put on the main menu. Asked for with every frame, so it only looks at things already known.
    foreach ($f in 'Get-PcLine', 'Get-MemoryLine') { try { $l = & $f; if ($l) { return $l } } catch { } }
}

# ---------------------------------------------------------------- showing it
function Format-When($text) {
    $d = Get-StampTime $text; if ($d -eq [DateTime]::MinValue) { return 'some time ago' }
    $day = switch (([DateTime]::Today - $d.Date).Days) { 0 { 'today' } 1 { 'yesterday' } default { 'on ' + $d.ToString('d MMMM', [Globalization.CultureInfo]::InvariantCulture) } }
    "$day at $($d.ToString('HH:mm'))"
}
function Get-WorkPlace($h) {
    # The project to go on with, or the last folder an agent worked in: its name, and its folder if this PC has it.
    $key = if ($h.last) { "$($h.last)" } else { "$($h.folder)" }
    if (-not $key) { return }
    $dir = ConvertFrom-AnyPc $key
    $p = @(Read-Json $ProjectFile | Where-Object { (Get-ProjectPath $_) -eq $dir })[0]
    # On another PC the list can know it under the folder it had there.
    if (-not $p -and $h.last) { $p = @(Read-Json $ProjectFile | Where-Object { $_.name -eq $h.lastName })[0] }
    if ($p -and -not (Test-Path -LiteralPath $dir -PathType Container)) { $other = Get-ProjectPath $p; if (Test-Path -LiteralPath $other -PathType Container) { $dir = $other } }
    @{ name = $(if ($h.last) { $h.lastName } else { $dir }); dir = $dir; here = (Test-Path -LiteralPath $dir -PathType Container); project = $p; key = $key }
}
function Get-LastNotes($place) { @($place.project.notes | Where-Object { $_ } | Select-Object -Last 3) }
function Join-Some($list) { $all = @($list | Where-Object { $_ }); "$($all.Count): $($all -join ', ')" }
function Get-HandoffRows($h, $place) {
    $mine = @($h.projects | Where-Object { $_ -and $_.path -eq $h.last })[0]; $notes = @(Get-LastNotes $place)
    if ($place) { @{ name = $(if ($h.last) { 'Project' } else { 'Folder' }); text = $place.name; more = "$($place.dir)$(if (-not $place.here) { "`nThis folder is not on this PC. Projects you keep on the stick can be opened everywhere." })" } }
    if ($h.next) { @{ name = 'Next step'; text = $h.next; more = $h.next } }
    if ($notes) { @{ name = 'Last note'; text = $notes[-1].text; more = (($notes | ForEach-Object { "$($_.when)  $($_.text)" }) -join "`n") } }
    if ($mine.count) { @{ name = 'Files changed'; text = "$($mine.count): $(@($mine.files) -join ', ')"; more = "$(@($mine.files) -join ', ')$(if ($mine.count -gt @($mine.files).Count) { ' and more' })" } }
    if ($mine.git) { @{ name = 'Git'; text = $mine.git; more = "$($mine.git)`n(As it was when you stopped.)" } }
    $rest = @($h.projects | Where-Object { $_ -and $_.path -ne $h.last } | ForEach-Object { $_.name })
    if ($rest) { @{ name = 'Also opened'; text = (Join-Some $rest); more = $rest -join ', ' } }
    if ($h.agent) { @{ name = 'Agent'; text = "$($h.agent) in $(ConvertFrom-AnyPc $h.folder)"; more = 'The last AI agent you opened, and the folder it worked in.' } }
    $done = @($h.finished | Where-Object { $_ }); if ($done) { @{ name = 'Finished'; text = (Join-Some $done); more = $done -join "`n" } }
    $open = @(Get-Missions -Open); if ($open) { @{ name = 'Still open'; text = (Join-Some @($open | ForEach-Object { $_.text })); more = (($open | Select-Object -First 4 | ForEach-Object { "$($_.text)$(if ($_.due) { "  ($(Format-Due $_.due))" })" }) -join "`n") } }
    $new = @($h.ideas | Where-Object { $_ }); if ($new) { @{ name = 'New ideas'; text = (Join-Some $new); more = $new -join "`n" } }
}
function Read-NextStep($old) {
    # Returns the new line. Esc goes back and keeps the old one.
    Show-Page 'Next step'
    Say-Line 'One line for later: what do you want to do first when you come back?'
    Say-Line 'The agent gets it when you go on. Clear the line to have none.' $C.dim
    Out-Raw "`r`n  $($C.accent)> $($C.white)"
    $t = Read-Text -Start "$old"; Out-Raw $C.text
    $t = Get-CleanNote $t; $why = Test-Secret $t
    if ($why) { throw "That looks like $why, so it is not saved. Keep it in your vault (key 2) instead." }
    $t
}
function Set-NextStep($text) {
    $h = Get-Handoff
    if (-not $h) { if (-not $text) { return }; $now = [DateTime]::Now.ToString('s'); $h = [pscustomobject]@{ pc = (Get-PcName); start = $now; at = $now; projects = @(); finished = @(); ideas = @(); last = $null; lastName = $null; agent = $null; folder = $null; welcomed = '' } }
    $h | Add-Member next "$text" -Force
    Write-Json $HandoffFile $h
}

function Get-ResumeText($h, $place) {
    # The first message for the agent. Missions are only told when they name this project.
    $mine = @($h.projects | Where-Object { $_ -and $_.path -eq $h.last })[0]
    $t = "Continue where I left off here. First read the README and the layout of this folder, then tell me in a few lines where things stand and what to do next. Do not change anything yet. I last worked on it $(Format-When $h.at)."
    if ($h.next) { $t += " My next step: $($h.next)." }
    if ($mine.count) { $t += " Files I changed then: $(@($mine.files) -join ', ')." }
    $git = if ($place.here) { Get-GitLine $place.dir } else { $null }
    if ($git) { $t += " Git says now: $git." }
    $about = { param($x) $h.lastName -and "$x".IndexOf("$($h.lastName)", [StringComparison]::OrdinalIgnoreCase) -ge 0 }
    $done = @($h.finished | Where-Object { & $about $_ }); $open = @(Get-Missions -Open | ForEach-Object { $_.text } | Where-Object { & $about $_ })
    if ($done) { $t += " Finished: $($done -join '; ')." }
    if ($open) { $t += " Still to do: $($open -join '; ')." }
    $notes = @(Get-LastNotes $place); if ($notes) { $t += ' My last notes, oldest first: ' + (($notes | ForEach-Object { "$($_.when) $($_.text)" }) -join ' / ') }
    Get-Cut $t 1500
}
function Resume-Work {
    # Opens the last project with the agent, and tells the agent where you stopped.
    $h = Get-Handoff; $place = if ($h) { Get-WorkPlace $h }
    if (-not $place) { Show-Page 'Last time'; Say-Line 'There is no project to go on with yet. Open one in the Workshop (T, then W).'; Wait-Key; return }
    if (-not $place.here) {
        Show-Page $place.name
        Say-Line 'This folder is not on this PC:'
        Out-Wrapped $place.dir $C.accent
        Say-Line
        Say-Line 'If you have a copy of the project here, choose its folder.'
        $dir = Select-Folder
        if (-not $dir) { return }
        $place.dir = $dir; $place.here = $true
        Add-Project $dir $(if ($h.last) { $h.lastName })
        $new = @(Read-Json $ProjectFile | Where-Object { (Get-ProjectPath $_) -eq $dir })[0]
        if ($new -and -not $place.project) { $place.project = $new }
    }
    $text = Get-ResumeText $h $place      # before the lines below write a newer record
    if ($h.last) { Add-HandoffProject ([pscustomobject]@{ name = $place.name; path = $place.dir }) }
    Start-Agent $place.dir $text
    if ($script:Leave) { return }
    try { $next = Read-NextStep $h.next; if ($next -cne "$($h.next)") { Set-NextStep $next } } catch [KitBack] { }
}

function Read-HandoffPage($title, [bool]$hello) {
    # One page for both: Welcome back at the start, and key L in the Toolbox. $true when you chose to go on with the work.
    $page = New-ListPage $title
    while ($true) {
        $h = Get-Handoff; $place = if ($h) { Get-WorkPlace $h }
        $rows = @(if ($h) { Get-HandoffRows $h $place })
        if (-not $rows) { $rows = @(@{ name = 'Nothing yet.'; text = ''; more = $(if ($Set.handoff) { 'Open a project in the Workshop (W) or an AI agent, and it is noted here.' } else { 'Recording is off. Press S to turn it on.' }) }) }
        $agent = (Get-Agent).name
        $foot = @(
            if ($place) { if ($place.here) { "Enter = go on, with $agent" } else { 'Enter = find the folder on this PC' } }
            'N = next step'
            if (-not $hello) { if ($Set.handoff) { 'S = stop recording' } else { 'S = record again' }; if ($h) { 'X = clear this' } }
            if ($hello) { 'Esc = main menu' } else { 'Esc = back' })
        $intro = if ($h) { "You stopped $(Format-When $h.at)$(if ($h.pc -eq (Get-PcName)) { ' on this PC' } else { ", on $($h.pc)" }). " } else { '' }
        $intro += if (-not $Set.handoff) { 'Recording is OFF.' }
            else { 'This list stays on the stick: names, folders and times, not what is in your files. If you go on, the agent gets the parts about this project.' }
        $k = Read-ListPage $page $rows $foot $(if ($hello) { 'N' } else { 'NSX' }) 4 $intro
        try {
            switch ($k) {
                'Esc' { return $false }
                'Enter' { if ($place) { return $true } }
                'N' { $page.shown = $null; Set-NextStep (Read-NextStep $h.next) }
                'S' { $Set.handoff = -not $Set.handoff; Save-Settings; $script:Work = New-Work; if ($Set.handoff) { Start-Handoff } }
                'X' {
                    if (-not $h) { continue }
                    $page.shown = $null; Show-Page 'Clear'
                    Say-Line 'This forgets where you stopped, and your next step.'
                    Say-Line 'Projects, notes, missions and ideas stay as they are.' $C.dim
                    if ((Ask 'Clear it? Type yes') -eq 'yes') { Remove-Item -LiteralPath $HandoffFile -Force; Start-Handoff }
                }
            }
        } catch [KitBack] { } catch { Show-MemoryError $_.Exception.Message; $page.shown = $null }
    }
}
function Show-Handoff {
    if ($Set.handoff) { Save-Handoff }
    while (Read-HandoffPage 'Last time' $false) { try { Resume-Work } catch [KitBack] { }; if ($script:Leave) { return } }
}
function Show-Welcome {
    # At the start. A page of its own on another PC, once. On the same PC only a short note on the main menu.
    try {
        Start-Handoff
        $h = Get-Handoff
        if (-not $Set.handoff -or -not $h -or -not ($h.last -or $h.folder -or $h.next)) { return }
        $me = Get-PcName
        if ($h.pc -eq $me -or $h.welcomed -eq "$me $($h.at)") {
            $name = if ($h.lastName) { $h.lastName } elseif ($h.next) { $h.next }
            if ($name -and ([DateTime]::Now - (Get-StampTime $h.at)).TotalDays -lt 30) { Show-Note 'GO ON WHERE YOU STOPPED: PRESS T, THEN L' (Get-Cut $name 46) }
            return
        }
        $h | Add-Member welcomed "$me $($h.at)" -Force; try { Write-Json $HandoffFile $h } catch { }
        if ($Set.greeting) { Say 'Welcome back.' -Add }
        if (Read-HandoffPage 'Welcome back' $true) { Resume-Work }
    } catch [KitBack] { } catch { Show-Note 'WELCOME BACK COULD NOT OPEN' $_.Exception.Message }
    finally { Out-Raw "$E[?25l"; Clear-All }
}

# ---------------------------------------------------------------- locker and backup
function Get-CarryFiles { @(Get-MemoryFiles); if (Test-Path -LiteralPath $HandoffFile) { $HandoffFile } }
function Join-KitFile($from, $to) {
    # Called when a file comes out of the locker and there is a newer one. $true when it was joined here.
    if ($to -eq $HandoffFile) { if ((Get-StampTime @(Read-Json $from)[0].at) -gt (Get-StampTime (Get-Handoff).at)) { Copy-Item -LiteralPath $from $to -Force }; return $true }
    if ($to -eq $MemorySaid -or $to -eq $MemoryInbox -or $to.StartsWith("$MemoryDir\", [StringComparison]::OrdinalIgnoreCase)) { Join-MemoryFile $from $to; return $true }
    $false
}
