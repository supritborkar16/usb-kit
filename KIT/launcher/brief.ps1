# The briefing (key B): what it can cover, choosing it, and reading it out. gadgets.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# To add something: add a row. now = quick, runs in the menu. later = slower, runs in the background with no kit functions;
# give = what it gets handed ($null = leave it out this time). Both return lines to read out. A line starting with ! needs attention.
$BriefParts = [ordered]@{
    time     = @{ group = 'TODAY'; name = 'Time and date'; info = 'The time, the day and the date.'
        now = { "It is $((Get-Date).ToString('h:mm tt, dddd d MMMM', $En))." } }
    today    = @{ group = 'TODAY'; name = 'Plan for today'; info = 'Up to three missions to do first: late ones, then today, then the rest.'
        now = {
            $list = @(Get-Missions -Open | Select-Object -First 3)
            if ($list) { "Do first: $(($list | ForEach-Object { Get-Cut $_.text 60 }) -join '. Then: ')." } else { 'Nothing is planned for today. Add missions in the Toolbox, key M.' }
        } }
    missions = @{ group = 'TODAY'; name = 'Missions'; info = 'How many are open, and the ones that are late or due soon.'
        now = {
            $open = @(Get-Missions -Open)
            if (-not $open) { return 'No open missions.' }
            "You have $(Format-Count $open.Count 'open mission')."
            foreach ($m in @($open | Where-Object { $n = Get-Days $_.due; $null -ne $n -and $n -le 2 } | Select-Object -First 4)) {
                if ((Get-Days $m.due) -lt 0) { "!Late: $($m.text), $(Format-Due $m.due)." } else { "Due $(Format-Due $m.due): $($m.text)." }
            }
        } }
    deadline = @{ group = 'TODAY'; name = 'Next deadline'; info = 'The next mission with a date, and how many days you have.'
        now = {
            $m = @(Get-Missions -Open | Where-Object { $n = Get-Days $_.due; $null -ne $n -and $n -ge 0 })[0]
            if (-not $m) { return 'No deadlines ahead.' }
            $n = Get-Days $m.due
            "Next deadline: $($m.text), $(if ($n -le 1) { Format-Due $m.due } else { "in $n days" })."
        } }
    battery  = @{ group = 'THIS PC'; name = 'Battery'; info = 'How full it is. Left out on a PC without a battery.'
        now = { if ($null -ne $Facts.battery) { "Battery is at $($Facts.battery) percent$(if ($Facts.plugged) { ' and plugged in' })." } } }
    space    = @{ group = 'THIS PC'; name = 'Free space'; info = 'On the stick and on this PC.'
        now = { "The kit drive has $($Facts.stick) gigabytes free$(if ($Drive -ne $env:SystemDrive) { ", and this PC has $($Facts.pc)" })." } }
    uptime   = @{ group = 'THIS PC'; name = 'Time since restart'; info = 'How long this PC has been on. A restart helps after a week.'
        later = {
            $up = (Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
            if ($up.TotalDays -ge 7) { "!This PC has been on for $([int]$up.TotalDays) days. A restart may help." } else { "This PC was last restarted $([int][Math]::Floor($up.TotalHours)) hours ago." }
        } }
    wifi     = @{ group = 'THIS PC'; name = 'Network name'; info = 'The Wi-Fi or network this PC is on.'
        later = {
            $on = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object { $_.Name -replace '[\x00-\x1f\x7f-\x9f]', '' } | Select-Object -Unique)
            if ($on) { "You are on the network $($on -join ' and ')." } else { '!This PC is not on a network.' }
        } }
    memory   = @{ group = 'THIS PC'; name = 'Biggest apps'; info = 'The three apps that use the most memory right now.'
        later = {
            $top = Get-Process | Group-Object ProcessName | ForEach-Object { @{ n = $_.Name; mb = ($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB } } | Sort-Object { -$_.mb } | Select-Object -First 3
            "Using the most memory: $(($top | ForEach-Object { "$($_.n), $([Math]::Round($_.mb / 1024, 1)) gigabytes" }) -join '; ')."
        } }
    updates  = @{ group = 'THIS PC'; name = 'Windows updates'; info = 'Updates waiting, or a restart needed, as far as Windows already knows. Takes a few seconds.'
        later = {
            if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { return '!Windows needs a restart to finish an update.' }
            $find = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
            $find.Online = $false      # uses the list Windows already has, so nothing is sent
            $n = $find.Search('IsInstalled=0 and IsHidden=0').Updates.Count
            if ($n) { "$n Windows update$(if ($n -ne 1) { 's are' } else { ' is' }) waiting." } else { 'No Windows updates are waiting.' }
        } }
    disk     = @{ group = 'THIS PC'; name = 'Drive health'; info = 'What the drives in this PC say about themselves. Takes a few seconds.'
        later = {
            $all = @(Get-PhysicalDisk); if (-not $all) { throw 'no answer' }
            $bad = @($all | Where-Object { "$($_.HealthStatus)" -ne 'Healthy' })
            if ($bad) { "!Drive problem: $(($bad | ForEach-Object { "$($_.FriendlyName) says $($_.HealthStatus)" }) -join ', '). Back up your files." } else { 'All drives say they are healthy.' }
        } }
    errors   = @{ group = 'THIS PC'; name = 'Recent errors'; info = 'Errors Windows wrote down in the last day. A few are normal. D (Diagnose) shows more.'
        later = {
            try { $all = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Level = 1, 2; StartTime = (Get-Date).AddDays(-1) } -MaxEvents 500) }
            catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }; $all = @() }
            $worst = @($all | Where-Object { $_.Level -eq 1 }).Count
            if ($worst) { "!Windows had $worst serious error$(if ($worst -ne 1) { 's' }) in the last day. Press D on the main screen to look." }
            else { "Windows wrote down $(if ($all.Count) { $all.Count } else { 'no' }) error$(if ($all.Count -ne 1) { 's' }) in the last day, none of them serious." }
        } }
    guard    = @{ group = 'THIS PC'; name = 'Antivirus'; info = 'Whether Windows says an antivirus is switched on.'
        later = {
            $on = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct | Where-Object { ($_.productState -shr 12 -band 0xF) -eq 1 } | ForEach-Object { $_.displayName } | Select-Object -Unique)
            if ($on) { "Antivirus is on: $($on -join ', ')." } else { '!Windows says no antivirus is switched on.' }
        } }
    files    = @{ group = 'THIS PC'; name = 'Downloads folder'; info = 'How many files are lying in it, and how big they are. It does not read them.'
        later = {
            $dir = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders').'{374DE290-123F-4565-9164-39C4925E467B}'
            if (-not $dir) { $dir = '%USERPROFILE%\Downloads' }
            $all = Get-ChildItem -LiteralPath ([Environment]::ExpandEnvironmentVariables($dir)) -File | Measure-Object Length -Sum
            "Your Downloads folder has $($all.Count) loose file$(if ($all.Count -ne 1) { 's' }), $(if ($all.Sum -ge 1GB) { "$([Math]::Round($all.Sum / 1GB, 1)) gigabytes" } else { 'less than a gigabyte' })."
        } }
    projects = @{ group = 'YOUR KIT'; name = 'Projects'; info = 'Your newest Workshop notes, and work you have not committed.'
        give  = {
            $all = @(Read-Json $ProjectFile | Where-Object { Test-Path -LiteralPath (Get-ProjectPath $_) } | Select-Object -Last 3 | ForEach-Object { @{ name = $_.name; path = (Get-ProjectPath $_); note = @($_.notes | Where-Object { $_ })[-1].text } })
            if ($all) { @{ all = $all; git = "${function:Get-GitLine}" } }
        }
        later = {
            param($x)
            foreach ($p in $x.all) {
                $git = & ([scriptblock]::Create($x.git)) $p.path
                $bits = @($(if ($git -match '(\d+) files? not committed') { "$($Matches[1]) file$(if ($Matches[1] -ne '1') { 's' }) not committed" }), $(if ($p.note) { "last note: $($p.note)" }) | Where-Object { $_ })
                if ($bits) { "Project $($p.name): $($bits -join '; ')." }
            }
        } }
    ideas    = @{ group = 'YOUR KIT'; name = 'Latest idea'; info = 'The last idea you saved, and how many you have.'
        now = { $all = @(Get-Ideas); if ($all) { "You have $(Format-Count $all.Count 'saved idea'). The latest: $($all[0].text)" } else { 'No ideas saved yet.' } } }
    old      = @{ group = 'YOUR KIT'; name = 'An old idea'; info = 'A different one each time, so good ideas are not forgotten.'
        now = { $all = @(Get-Ideas | Select-Object -Skip 1); if ($all) { $i = Get-Random $all; "From $(("$($i.when)" -split ' ')[0]): $($i.text)" } } }
    backup   = @{ group = 'YOUR KIT'; name = 'Backup'; info = 'How old your last backup is.'
        now = {
            $age = Get-BackupAge
            if ($null -eq $age) { 'You have not made a backup yet.' } elseif ($age -eq 0) { 'Last backup was today.' }
            else { "$(if ($age -gt 7) { '!' })Last backup was $(Format-Count $age 'day') ago." }
        } }
    login    = @{ group = 'YOUR KIT'; name = 'Claude login'; info = 'Whether Claude has a login saved on this stick. The one on the PC does not count.'
        now = { if (Test-Login (Read-Agent (Join-Path $AgentDir 'claude.json'))) { 'Claude has a login on this stick.' } else { 'Claude is not signed in on this stick.' } } }
    fact     = @{ group = 'EXTRAS'; name = 'A fact'; info = 'A small true thing. Add your own lines to KIT\launcher\facts.txt.'
        now = { Get-FactLine 'FACT' } }
    tip      = @{ group = 'EXTRAS'; name = 'A kit tip'; info = 'Something this kit can do that you may not have tried.'
        now = { Get-FactLine 'TIP' } }
    weather  = @{ group = 'FROM THE WEB'; name = 'Weather'; info = 'Uses the web: sends the town you type to open-meteo.com. Press W to choose the town.'
        give  = { if ($Set.town) { $Set.town } }
        later = {
            param($town)
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
                $at = @((Invoke-RestMethod "https://geocoding-api.open-meteo.com/v1/search?count=1&name=$([Uri]::EscapeDataString($town))" -TimeoutSec 10).results)[0]
                if (-not $at) { return "I could not find a town called $town. Press C, then W, to change it." }
                $w = Invoke-RestMethod "https://api.open-meteo.com/v1/forecast?latitude=$($at.latitude)&longitude=$($at.longitude)&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&forecast_days=1&timezone=auto" -TimeoutSec 10
            } catch { return 'The weather could not be fetched. Is this PC online?' }
            $sky = switch ([int]$w.current.weather_code) {
                { $_ -le 1 } { 'clear'; break } 2 { 'partly cloudy'; break } 3 { 'cloudy'; break } { $_ -le 48 } { 'foggy'; break } { $_ -le 57 } { 'drizzle'; break }
                { $_ -le 67 } { 'rain'; break } { $_ -le 77 } { 'snow'; break } { $_ -le 82 } { 'showers'; break } { $_ -le 86 } { 'snow showers'; break } default { 'thunderstorms' }
            }
            $rain = $w.daily.precipitation_probability_max[0]
            "Weather in $(@($at.name, $at.country | Where-Object { $_ }) -join ', '): $([int]$w.current.temperature_2m) degrees and $sky. Today $([int]$w.daily.temperature_2m_min[0]) to $([int]$w.daily.temperature_2m_max[0])$(if ($null -ne $rain) { ", $rain percent chance of rain" })."
        } }
    news     = @{ group = 'FROM THE WEB'; name = 'Your topics'; info = 'Uses the web: Claude looks up your topics, always last. Needs a Claude login. T = choose them.' }
}
$En = [Globalization.CultureInfo]::InvariantCulture
$Set.town = ''      # saved with the other settings
if ($saved.town -is [string]) { $Set.town = $saved.town }

function Format-Count($n, $what) { "$n $what$(if ($n -ne 1) { 's' })" }
function Get-BriefParts { @("$($Set.brief)" -split ',' | Where-Object { $_ -and $BriefParts.Contains($_) } | Select-Object -Unique) }
function Get-FactLine($kind) {
    $all = @([IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'facts.txt')) | Where-Object { $_ -match "^$kind +\S" })
    if ($all) { (Get-Random $all) -replace "^$kind +", '' }
}

# ---------------------------------------------------------------- choosing
function Get-BriefGrid($tall) {
    # Where each row goes: two columns if there is room, else one. Groups stay whole.
    # The width stops at 96, because some terminals say they are wider than they are.
    $wide = [Math]::Min(96, [Console]::WindowWidth - 4)
    $cols = if ($wide -ge 76) { 2 } else { 1 }
    $groups = @($BriefParts.Values | ForEach-Object { $_.group } | Select-Object -Unique)
    $col = 0; $row = 0; $cells = @(); $half = [Math]::Ceiling(($BriefParts.Count + 2 * $groups.Count) / $cols)
    foreach ($g in $groups) {
        $keys = @($BriefParts.Keys | Where-Object { $BriefParts[$_].group -eq $g })
        if ($col -lt $cols - 1 -and $row -and $row + ($keys.Count + 1) / 2 -gt $half) { $col++; $row = 0 }
        $cells += @{ col = $col; row = $row; head = $g }; $row++
        foreach ($k in $keys) { $cells += @{ col = $col; row = $row; key = $k }; $row++ }
        $row++
    }
    @{ cells = $cells; wide = [int][Math]::Floor($wide / $cols); full = $wide; room = [Math]::Max(3, $tall - 11); rows = [int]($cells | ForEach-Object { $_.row } | Measure-Object -Maximum).Maximum + 1 }
}

function Get-BriefRows($grid, $on, $at) {
    # Every row on the screen as place -> text. Set-Briefing prints only the ones that changed.
    $items = @($grid.cells | Where-Object { $_.key }); $here = $items[$at]; $out = [ordered]@{}
    $top = [Math]::Max(0, [Math]::Min($here.row - [int][Math]::Floor($grid.room / 2), $grid.rows - $grid.room))
    for ($r = 0; $r -lt $grid.room; $r++) { foreach ($q in 0..($grid.cells[-1].col)) { $out["$(At (6 + $r) (3 + $q * $grid.wide))"] = ' ' * ($grid.wide - 1) } }
    foreach ($cell in $grid.cells) {
        $r = $cell.row - $top; if ($r -lt 0 -or $r -ge $grid.room) { continue }
        $place = "$(At (6 + $r) (3 + $cell.col * $grid.wide))"; $w = $grid.wide - 1
        if ($cell.head) { $out[$place] = "$($C.accent)$($cell.head.PadRight($w))"; continue }
        $n = [array]::IndexOf($on, $cell.key) + 1; $me = $cell.key -eq $here.key
        $out[$place] = "$(if ($me) { "$($C.bar)$($C.highlight)$Arrow" } else { ' ' }) $(if ($n) { "$($C.green)[x] $("$n".PadLeft(2))" } else { "$($C.dim)[ ]   " })  $(if ($n -or $me) { $C.white } else { $C.text })$($BriefParts[$cell.key].name.PadRight($w - 10))$($C.black)"
    }
    $line = { param($text, $paint) "$paint$((Get-Cut $text $grid.full).PadRight($grid.full))" }
    $y = 6 + $grid.room; $more = @($(if ($top) { 'more above' }), $(if ($top + $grid.room -lt $grid.rows) { 'more below' }) | Where-Object { $_ }) -join ', '
    $out["$(At $y 3)"] = & $line $more $C.dim
    $out["$(At ($y + 1) 3)"] = & $line $BriefParts[$here.key].info $C.highlight
    $extra = switch ($here.key) { 'weather' { "Town: $(if ($Set.town) { $Set.town } else { 'none yet' })" } 'news' { "Topics: $(if ($Set.news) { $Set.news } else { 'none yet' })" } default { "$($on.Count) ticked. The numbers are the reading order. Slower ones join in when they are ready." } }
    $out["$(At ($y + 2) 3)"] = & $line $extra $C.dim
    $out
}

function Read-BriefText($title, $about, $ask) {
    # A question on its own page. $null when Esc was pressed, so the old answer stays.
    Show-Page $title
    foreach ($l in $about) { Say-Line $l $C.dim }
    try { Get-Cut (Ask $ask) 200 } catch [KitBack] { $null }
}

function Set-Briefing {
    $was = $Set.brief; $at = 0; $shown = $null; $size = ''
    $script:BriefOn = Get-BriefParts
    $choose = {
        # Asks for the town or topics. Ticks the row when there is an answer.
        param($key)
        if ($key -eq 'weather') { $t = Read-BriefText 'Weather' @('This uses the web. The town goes to open-meteo.com, and nothing else is sent.') 'Which town? (Enter = none)'; if ($null -ne $t) { $Set.town = $t } }
        else { $t = Read-BriefText 'Your topics' @('Claude looks these up on the web. It needs a Claude login on this stick.', 'For example: AI news, cricket scores, space launches') 'Which topics? Put a comma between them (Enter = none)'; if ($null -ne $t) { $Set.news = $t } }
        if ($t -and $script:BriefOn -notcontains $key) { $script:BriefOn += $key }
        Save-Settings
    }
    try {
        while ($true) {
            $now = "$([Console]::WindowWidth)x$([Console]::WindowHeight)"
            if ($size -ne $now) { $size = $now; $shown = $null }
            if ($null -eq $shown) {
                Show-Page 'What the briefing covers'
                $grid = Get-BriefGrid ([Console]::WindowHeight); $keys = @($grid.cells | Where-Object { $_.key } | ForEach-Object { $_.key }); $shown = @{}
                Out-Raw "$E[?25l$(At (9 + $grid.room) 3)$($C.dim)$(Get-Cut 'Enter or Space = tick     Esc = save and leave     Up / Down = move' $grid.full)$(At (10 + $grid.room) 3)$(Get-Cut 'F = read it first     W = weather town     T = topics     A = tick all but the web' $grid.full)$($C.text)"
            }
            $rows = Get-BriefRows $grid $script:BriefOn $at; $out = ''
            foreach ($p in $rows.Keys) { if ($shown[$p] -cne $rows[$p]) { $out += "$p$($rows[$p])"; $shown[$p] = $rows[$p] } }
            if ($out) { Out-Raw "$E[?2026h$out$($C.text)$E[?2026l" }
            while (-not [Console]::KeyAvailable -and $size -eq "$([Console]::WindowWidth)x$([Console]::WindowHeight)") { Start-Sleep -Milliseconds 25 }
            if (-not [Console]::KeyAvailable) { continue }
            $k = [Console]::ReadKey($true); $key = $keys[$at]
            switch ($k.Key) {
                'Escape' { return }
                'UpArrow' { $at = ($at + $keys.Count - 1) % $keys.Count }
                'DownArrow' { $at = ($at + 1) % $keys.Count }
                { $_ -in 'LeftArrow', 'RightArrow' } {
                    # The nearest row in the other column.
                    $me = @($grid.cells | Where-Object { $_.key -eq $key })[0]
                    $to = @($grid.cells | Where-Object { $_.key -and $_.col -ne $me.col } | Sort-Object { [Math]::Abs($_.row - $me.row) })[0]
                    if ($to) { $at = [array]::IndexOf($keys, $to.key) }
                }
                { $_ -in 'Spacebar', 'Enter' } {
                    if ($script:BriefOn -contains $key) { $script:BriefOn = @($script:BriefOn | Where-Object { $_ -ne $key }) }
                    elseif (($key -eq 'weather' -and -not $Set.town) -or ($key -eq 'news' -and -not $Set.news)) { & $choose $key; $shown = $null }
                    else { $script:BriefOn = @($script:BriefOn) + $key }
                }
                'F' { $script:BriefOn = @($key) + @($script:BriefOn | Where-Object { $_ -ne $key }) }
                'A' { $script:BriefOn = @($script:BriefOn) + @($keys | Where-Object { $script:BriefOn -notcontains $_ -and $BriefParts[$_].group -ne 'FROM THE WEB' }) }
                'W' { & $choose 'weather'; $shown = $null }
                'T' { & $choose 'news'; $shown = $null }
            }
        }
    } finally {
        $Set.brief = @($script:BriefOn) -join ','
        if ($Set.brief -ne $was) { Save-Settings }
        Out-Raw "$E[?25h"
    }
}

# ---------------------------------------------------------------- reading it out
function Get-BriefingLines {
    # The quick lines, in your order. A line starting with ! needs attention.
    $Facts = Get-Facts
    "$(Get-Greeting)."
    foreach ($k in (Get-BriefParts)) { if ($BriefParts[$k].now) { try { & $BriefParts[$k].now } catch { "$($BriefParts[$k].name) could not be read." } } }
    if ($Facts.warn) { "!Needs attention: $($Facts.warn -join ' ')" }
}

function Start-BriefJobs {
    # Starts every slower check at once, each on its own thread.
    $jobs = @(); $pool = $null
    foreach ($k in (Get-BriefParts)) {
        $part = $BriefParts[$k]; if (-not $part.later) { continue }
        $give = $null
        if ($part.give) { try { $give = & $part.give } catch { }; if (-not $give) { continue } }
        if (-not $pool) { $pool = [RunspaceFactory]::CreateRunspacePool(1, 6); $pool.Open() }
        # Stop on any error, so a check that failed is never read out as good news.
        $p = [PowerShell]::Create().AddScript('param($code, $x) $ErrorActionPreference = "Stop"; & ([scriptblock]::Create($code)) $x').AddArgument("$($part.later)").AddArgument($give)
        $p.RunspacePool = $pool
        $jobs += @{ name = $part.name; p = $p; wait = $p.BeginInvoke(); done = $false }
    }
    $jobs
}

function Write-BriefLine($line, [switch]$Add) {
    $bad = $line.StartsWith('!'); $line = $line.TrimStart('!')
    Out-Wrapped $line $(if ($bad) { $C.highlight } else { $C.text })
    Say $line -Add:$Add
    $bad
}

function Show-Briefing {
    while ($true) {
        Show-Page 'Briefing'
        $bad = 0; $first = $true
        $jobs = @(Start-BriefJobs)
        foreach ($l in @(Get-BriefingLines)) { if (Write-BriefLine $l -Add:(-not $first)) { $bad++ }; $first = $false }
        $clock = [Diagnostics.Stopwatch]::StartNew(); $skip = $false
        while (-not $skip -and ($left = @($jobs | Where-Object { -not $_.done }))) {
            foreach ($j in @($left | Where-Object { $_.wait.IsCompleted })) {
                $j.done = $true; Out-Raw "`r$E[K"
                try { $lines = @($j.p.EndInvoke($j.wait)) } catch { $lines = @("$($j.name) could not be checked on this PC.") }
                foreach ($l in $lines) { if ("$l" -and (Write-BriefLine "$l" -Add)) { $bad++ } }
                $j.p.Dispose()
            }
            $left = @($jobs | Where-Object { -not $_.done }); if (-not $left) { break }
            Out-Raw "`r  $($C.dim)$(Get-Cut "Still checking: $(($left | ForEach-Object { $_.name }) -join ', ')" 74)  Esc = skip$E[K"
            Start-Sleep -Milliseconds 80
            if ($clock.Elapsed.TotalSeconds -gt 25) { $skip = $true }
            while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq 'Escape') { $skip = $true } }
        }
        Out-Raw "`r$E[K"
        if ($skip) {
            $left = @($jobs | Where-Object { -not $_.done }); foreach ($j in $left) { [void]$j.p.BeginStop($null, $null) }
            Say-Line "Skipped: $(($left | ForEach-Object { $_.name }) -join ', ')" $C.dim
        } elseif (-not $bad) { [void](Write-BriefLine 'Nothing needs your attention.' -Add) }
        $on = Get-BriefParts
        if ($on -contains 'weather' -and -not $Set.town) { Say-Line 'Weather: no town yet. Press C, then W.' $C.dim }
        if ($on -contains 'news' -and -not $Set.news) { Say-Line 'Your topics: none yet. Press C, then T.' $C.dim }
        if ($on -contains 'news' -and $Set.news -and -not $skip) {
            Say-Line
            Say-Line "From the web: $(Get-Cut $Set.news 78)" $C.highlight
            $p = $null
            try {
                $a = Get-JarvisAgent 'Looking up your topics'
                $p = Open-Claude $a $JarvisRules
                $r = Get-Answer $p "Give me a short briefing for $((Get-Date).ToString('d MMMM yyyy', $En)) on these topics: $($Set.news). Search the web. One or two sentences for each topic, with only facts you found." (New-Reader $C.accent)
                if (-not $r) { Say-Line 'Skipped.' $C.dim }
            } catch [KitBack] { Say-Line 'Skipped.' $C.dim } catch { Say-Line $_.Exception.Message $C.red } finally { Close-Claude $p }
        }
        try { $pick = Ask 'C = choose what it covers     R = say it again     Esc = back' } finally { Stop-Voice }
        if ($pick -eq 'c') { Set-Briefing } elseif ($pick -ne 'r') { return }
    }
}
