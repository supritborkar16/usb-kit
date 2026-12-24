# PC check (Toolbox, key Q): what this PC can do for the kit, and how the kit can adapt to it. menu.ps1 loads this file.
# Diagnose (D) looks at the health of the PC, and Trust scan (C) at its safety. This one only asks: will the kit work here?
# It also holds the list page that memory.ps1 and handoff.ps1 use.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PcFile = Join-Path $Data 'pcs.json'      # only PCs where you chose something: "light" or "hide this"
function Get-PcName { "$env:COMPUTERNAME" }

# ---------------------------------------------------------------- a list you can walk through, with details below it
function Get-Wrapped($text, $wide) {
    foreach ($para in ("$text" -replace "`r", '') -split "`n") {
        $line = ''
        foreach ($word in ($para -replace '[\x00-\x1f\x7f-\x9f]', ' ') -split ' ') {
            while ($word.Length -gt $wide) { if ($line) { $line; $line = '' }; $word.Substring(0, $wide); $word = $word.Substring($wide) }
            if ($line -and $line.Length + 1 + $word.Length -gt $wide) { $line; $line = $word } else { $line = if ($line) { "$line $word" } else { $word } }
        }
        $line
    }
}
function Get-FootLines($items, $wide) {
    # Key hints, as many on a line as fit.
    $line = ''
    foreach ($i in $items) { if ($line -and $line.Length + 5 + $i.Length -gt $wide) { $line; $line = $i } else { $line = if ($line) { "$line     $i" } else { $i } } }
    $line
}
function New-ListPage($title) { @{ title = $title; at = 0; shown = $null; size = '' } }
function Read-ListPage($page, $rows, [string[]]$foot, [string]$keys, $tall = 4, $intro = '', [scriptblock]$Until) {
    # rows: @{ mark; paint; name; text; more }. Returns 'Enter', 'Esc', one of the letters in $keys, or 'Again' when $Until says so.
    # Only lines that changed are printed. Set $page.shown = $null after another page was on the screen.
    $rows = @($rows)
    while ($true) {
        $size = "$([Console]::WindowWidth)x$([Console]::WindowHeight)"
        $wide = [Math]::Max(20, [Math]::Min(96, [Console]::WindowWidth - 4))      # some terminals say they are wider than they are
        if ($page.size -ne $size) { $page.size = $size; $page.shown = $null }
        if ($null -eq $page.shown) { Show-Page $page.title; $page.shown = @{} }
        $page.at = [Math]::Max(0, [Math]::Min($page.at, $rows.Count - 1))
        $low = @(Get-FootLines $foot $wide)
        $top = 6; $out = [ordered]@{}
        foreach ($l in @(if ($intro) { Get-Wrapped $intro $wide })) { $out["$(At $top 3)"] = "$($C.dim)$($l.PadRight($wide))"; $top++ }
        if ($intro) { $top++ }
        $room = [Math]::Max(1, [Math]::Min($rows.Count, [Console]::WindowHeight - $top - $tall - $low.Count - 2))
        $first = [Math]::Max(0, [Math]::Min($page.at - [int][Math]::Floor($room / 2), $rows.Count - $room))
        $broad = [Math]::Max(8, [int](@($rows | ForEach-Object { "$($_.name)".Length } | Measure-Object -Maximum).Maximum) + 2)
        $marks = [int](@($rows | ForEach-Object { "$($_.mark)".Length } | Measure-Object -Maximum).Maximum); if ($marks) { $marks++ }
        for ($r = 0; $r -lt $room; $r++) {
            $i = $first + $r; $line = ' ' * $wide
            if ($i -lt $rows.Count) {
                $x = $rows[$i]; $on = $i -eq $page.at; $left = [Math]::Max(4, $wide - 2 - $marks - $broad)
                $line = "$(if ($on) { "$($C.bar)$($C.highlight)$Arrow " } else { '  ' })$($x.paint)$("$($x.mark)".PadRight($marks))$($C.white)$("$($x.name)".PadRight($broad))$($C.text)$((Get-Cut $x.text $left).PadRight($left))$($C.black)"
            }
            $out["$(At ($top + $r) 3)"] = $line
        }
        $y = $top + $room
        $note = if ($rows.Count -gt $room) { "$($page.at + 1) of $($rows.Count)" } else { '' }
        $out["$(At $y 3)"] = "$($C.dim)$($note.PadRight($wide))"
        $more = @(if ($rows.Count -and $rows[$page.at].more) { Get-Wrapped $rows[$page.at].more $wide })
        for ($r = 0; $r -lt $tall; $r++) {
            $l = if ($r -lt $more.Count) { $more[$r] } else { '' }
            if ($r -eq $tall - 1 -and $more.Count -gt $tall) { $l = (Get-Cut "$l ..." $wide) }
            $out["$(At ($y + 1 + $r) 3)"] = "$($C.text)$($l.PadRight($wide))"
        }
        for ($r = 0; $r -lt $low.Count; $r++) { $out["$(At ($y + $tall + 2 + $r - 1) 3)"] = "$($C.highlight)$((Get-Cut $low[$r] $wide).PadRight($wide))" }
        $new = ''
        foreach ($p in $out.Keys) { if ($page.shown[$p] -cne $out[$p]) { $new += "$p$($out[$p])" } }
        foreach ($p in @($page.shown.Keys)) { if (-not $out.Contains($p)) { $new = "$p$(' ' * $wide)$new" } }
        $page.shown = @{}; foreach ($p in $out.Keys) { $page.shown[$p] = $out[$p] }
        if ($new) { Out-Raw "$E[?2026h$E[?25l$new$($C.text)$E[?2026l" }
        Exit-Jump
        while (-not [Console]::KeyAvailable -and $size -eq "$([Console]::WindowWidth)x$([Console]::WindowHeight)") {
            if ($Until -and (& $Until)) { return 'Again' }
            Start-Sleep -Milliseconds 25
        }
        if (-not [Console]::KeyAvailable) { continue }
        $k = [Console]::ReadKey($true); if (Test-PaletteKey $k -Slash) { Open-Palette; continue }; $c1 = "$($k.KeyChar)".ToUpperInvariant()
        switch ($k.Key) {
            'Escape' { return 'Esc' }
            'Enter' { return 'Enter' }
            'UpArrow' { if ($rows.Count) { $page.at = ($page.at + $rows.Count - 1) % $rows.Count } }
            'DownArrow' { if ($rows.Count) { $page.at = ($page.at + 1) % $rows.Count } }
            'PageUp' { $page.at -= $room }
            'PageDown' { $page.at += $room }
            'Home' { $page.at = 0 }
            'End' { $page.at = $rows.Count - 1 }
            default { if ($c1 -eq '0') { return 'Esc' }; if ($c1 -match '^[A-Z]$' -and $keys.Contains($c1)) { return $c1 } }
        }
    }
}

# ---------------------------------------------------------------- looking, on a second thread
# Reads settings of this PC only. It changes nothing, sends nothing and starts no program.
$PcLook = {
    param($s, $kit, $drive, $apps, $agentDir)
    $read = { param($path, $name) try { (Get-ItemProperty -LiteralPath $path -ErrorAction Stop).$name } catch { } }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    try {
        $v = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $s.build = [int](& $read $v 'CurrentBuild'); $s.version = "$(& $read $v 'DisplayVersion')"
        $s.cpu = "$(& $read 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' 'PROCESSOR_ARCHITECTURE')".ToUpper()
    } catch { }
    try { $o = Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize, FreePhysicalMemory; $s.ram = [Math]::Round($o.TotalVisibleMemorySize / 1MB, 1); $s.free = [Math]::Round($o.FreePhysicalMemory / 1MB, 1) } catch { }
    try { $s.pcFree = [Math]::Round((New-Object IO.DriveInfo $env:SystemDrive).AvailableFreeSpace / 1GB, 1) } catch { }
    try { $s.kitFree = [Math]::Round((New-Object IO.DriveInfo $drive).AvailableFreeSpace / 1GB, 1) } catch { }
    # Windows itself knows whether it can reach the internet. Asking it sends nothing.
    try { $s.net = if (([Activator]::CreateInstance([Type]::GetTypeFromCLSID([Guid]'DCB00C01-570F-4A9B-8D69-199FDBA5723B'))).IsConnectedToInternet) { 'on' } elseif ([Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) { 'half' } else { 'off' } } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms; $b = [Windows.Forms.SystemInformation]::PowerStatus
        if ("$($b.BatteryChargeStatus)" -notmatch 'NoSystemBattery|Unknown') { $s.battery = [int]($b.BatteryLifePercent * 100); $s.plugged = "$($b.PowerLineStatus)" -eq 'Online' }
    } catch { }
    # Rules set by a school or a company.
    foreach ($h in 'HKLM:', 'HKCU:') {
        $p = "$h\SOFTWARE\Policies\Microsoft\Windows"
        if ($null -eq $s.scripts) { $on = & $read "$p\PowerShell" 'EnableScripts'; if ($on -eq 0) { $s.scripts = 'Restricted' } elseif ($on -eq 1) { $s.scripts = "$(& $read "$p\PowerShell" 'ExecutionPolicy')" } }
        foreach ($d in 'RemovableStorageDevices', 'RemovableStorageDevices\{53f5630d-b6bf-11d0-94f2-00a0c91efb8b}') {
            if ((& $read "$p\$d" 'Deny_Execute') -eq 1 -or (& $read "$p\$d" 'Deny_All') -eq 1) { $s.rule = 'stick' }
            if ((& $read "$p\$d" 'Deny_Write') -eq 1) { $s.readOnly = $true }
        }
        if (-not $s.rule -and (& $read "$p\Safer\CodeIdentifiers" 'DefaultLevel') -eq 0) { $s.rule = 'list' }
    }
    if (-not $s.rule) {
        $list = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\SrpV2\Exe'
        if ((& $read $list 'EnforcementMode') -eq 1 -and @(Get-ChildItem -LiteralPath $list -ErrorAction SilentlyContinue)) { $s.rule = 'list' }
        elseif ((& $read 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' 'SkuPolicyRequired') -eq 1) { $s.rule = 'smode' }
    }
    # What kind of processor each program was made for, from the first bytes of its file.
    $all = @($apps.Keys | ForEach-Object { @{ name = $_; exe = $apps[$_] } })
    foreach ($f in @(Get-ChildItem -LiteralPath $agentDir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        try { $a = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json; if ($a.exe) { $all += @{ name = "$($a.name)"; id = $f.BaseName; exe = $(if ([IO.Path]::IsPathRooted($a.exe)) { $a.exe } else { Join-Path $kit $a.exe }) } } } catch { }
    }
    $s.programs = @(foreach ($p in $all) {
        if (-not (Test-Path -LiteralPath $p.exe -PathType Leaf)) { continue }
        try {
            $f = New-Object IO.FileStream $p.exe, 'Open', 'Read', 'ReadWrite'
            try { $r = New-Object IO.BinaryReader $f; $f.Position = 60; $f.Position = $r.ReadInt32() + 4; $p.made = switch ($r.ReadUInt16()) { 0x8664 { 'x64' } 0x14c { 'x86' } 0xAA64 { 'arm64' } default { '' } } } finally { $f.Dispose() }
        } catch { $p.made = '' }
        $p
    })
    $sys = [Environment]::SystemDirectory
    $s.runtime = (Test-Path "$sys\msvcp140.dll") -and (Test-Path "$sys\vcruntime140_1.dll")
    $s.ms = $clock.ElapsedMilliseconds
    $s.done = $true
}
$Pc = [hashtable]::Synchronized(@{ done = $false })
function Start-PcCheck {
    # Returns at once. $Pc.done says when the answers are in.
    try {
        if ($script:PcJob -and -not $Pc.done) { return }
        if ($script:PcJob) { $script:PcJob.Dispose() }
        $Pc.Clear(); $Pc.done = $false; $script:PcLineOf = $null
        $script:PcJob = [PowerShell]::Create().AddScript("$PcLook").AddArgument($Pc).AddArgument($Kit).AddArgument($Drive).AddArgument($Apps).AddArgument($AgentDir)
        [void]$script:PcJob.BeginInvoke()
    } catch { $Pc.done = $true }
}

# ---------------------------------------------------------------- what it means for the kit
function Test-Made($made, $pc) {
    # Can a program made for this kind of processor run on this PC?
    if (-not $made -or -not $pc.cpu) { return $true }
    switch ($pc.cpu) { 'X86' { $made -eq 'x86' } 'ARM64' { $made -ne 'x64' -or $pc.build -ge 22000 } default { $made -ne 'arm64' } }
}
function Get-ProgramTrouble($p, $pc) {
    # Why this program will not work here, or nothing. What was really tried counts most.
    if ($pc.tried -and $pc.tried.ContainsKey($p.name)) { return $pc.tried[$p.name] }
    if (-not (Test-Made $p.made $pc)) { return 'made for another kind of PC' }
    if ($p.id -eq 'claude' -and $pc.build -and $pc.build -lt 17763) { return 'needs Windows 10 version 1809 or newer' }
    if ($p.name -eq 'KeePassXC' -and $pc.runtime -eq $false) { return 'needs a Microsoft file. Vault (2) tells you which' }
    if ($pc.rule -eq 'stick') { return 'this PC does not let programs run from a stick' }
}
function Get-PcRows($pc) {
    # One row for each thing that was checked. state: ok, warn or info. line = the words for the main menu.
    $offline = 'Still works: ideas, missions, projects, Python, vault, locker and backup.'
    $light = if ($script:LightHere) { 'Animations are off on this PC.' } elseif ($Set.animations) { 'Press L to turn animations off on this PC only.' } else { 'Animations are already off.' }
    if ($null -ne $pc.ram) {
        $low = $pc.ram -le 4.6 -or $pc.free -lt 1
        @{ id = 'memory'; name = 'Memory'; state = $(if ($low) { 'warn' } else { 'ok' }); text = "$($pc.ram) GB, $($pc.free) GB of it free"; line = $(if ($low -and -not $script:LightHere) { 'LOW MEMORY HERE' })
           more = $(if ($low) { "This PC has little memory to spare. Use one thing at a time: an AI agent or Firefox, not both, and close other programs first. $light" } else { "Enough for an AI agent and Firefox together. $light" }) }
    }
    if ($null -ne $pc.pcFree) {
        $low = $pc.pcFree -lt 2; $full = $null -ne $pc.kitFree -and $pc.kitFree -lt 0.5
        @{ id = 'space'; name = 'Free space'; state = $(if ($low -or $full) { 'warn' } else { 'ok' }); text = "$($pc.pcFree) GB on this PC, $($pc.kitFree) GB on the kit drive"; line = $(if ($low -or $full) { 'ALMOST NO SPACE LEFT' })
           more = $(if ($full) { 'The kit drive is nearly full, so downloading another agent will fail, and saving may too. Search all or KIT\scripts\big_files.py helps to find what is big.' } elseif ($low) { 'The main drive of this PC is nearly full. Windows and Firefox can stop working well. The kit saves on its own drive, so your notes are fine.' } else { 'Enough for the kit. A new agent takes up to about 310 MB on the kit drive.' }) }
    }
    if ($pc.build) {
        $old = $pc.build -lt 17763; $name = if ($pc.build -ge 22000) { 'Windows 11' } elseif ($pc.build -ge 10240) { 'Windows 10' } else { 'Older than Windows 10' }
        @{ id = 'windows'; name = 'Windows'; state = $(if ($old) { 'warn' } else { 'ok' }); text = "$name $($pc.version), build $($pc.build)"; line = $(if ($old) { 'WINDOWS IS OLD HERE' })
           more = $(if ($old) { "Claude Code needs Windows 10 version 1809 (build 17763) or newer, so Jarvis and plans will not work here either. $offline" } else { 'New enough for everything in the kit.' }) }
    }
    if ($pc.cpu) {
        $not = @($pc.programs | Where-Object { $_ -and -not (Test-Made $_.made $pc) } | ForEach-Object { $_.name })
        $what = switch ($pc.cpu) { 'X86' { '32-bit' } 'ARM64' { 'ARM, 64-bit' } default { '64-bit' } }
        @{ id = 'type'; name = 'Processor'; state = $(if ($not) { 'warn' } else { 'ok' }); text = $what
           more = $(if ($not) { "The kit's programs are made for 64-bit PCs, so these cannot run here: $($not -join ', '). The menu itself, ideas, missions and projects still work." } elseif ($pc.cpu -eq 'ARM64') { 'Windows translates the kit''s programs while they run. They work, but they start more slowly.' } else { 'The usual kind. The kit''s programs are made for it.' }) }
    }
    if ($pc.net) {
        @{ id = 'net'; name = 'Internet'; state = $(if ($pc.net -eq 'on') { 'ok' } else { 'warn' }); text = $(switch ($pc.net) { 'on' { 'Connected' } 'half' { 'On a network, but Windows cannot reach the internet' } default { 'No network' } }); line = $(if ($pc.net -ne 'on') { 'NO INTERNET HERE' })
           more = $(if ($pc.net -eq 'on') { 'AI agents, downloads, weather and news can work. A school or company can still block some websites.' } else { "$(if ($pc.net -eq 'half') { 'Many school and hotel networks want you to sign in first: open Firefox (2) and see. ' })Without internet these do not work: AI agents, Jarvis, plans, downloads, weather and news. $offline" }) }
    }
    if ($pc.done) {
        $all = @($pc.programs | Where-Object { $_ }); $bad = @(foreach ($p in $all) { $why = Get-ProgramTrouble $p $pc; if ($why) { "$($p.name): $why" } })
        $maybe = $pc.rule -in 'list', 'smode' -and -not $pc.tried
        $text = if (-not $all) { 'None on this stick yet. KIT\Setup.bat gets them' } elseif ($bad) { "$($bad.Count) of $($all.Count) will not work here" } elseif ($maybe) { 'This PC only allows some programs. Press T to try' } elseif ($pc.tried) { "Tried $($pc.tried.Count) of $($all.Count): they start" } else { "$($all.Count) found, and all should run here" }
        $more = if ($bad) { "$($bad -join '. '). Everything that is only the menu still works: ideas, missions, projects." }
            elseif ($maybe) { "A rule on this PC $(if ($pc.rule -eq 'smode') { '(Windows in S mode)' } else { '(from a school or company)' }) decides which programs may run. The kit does not go around such rules. T shows what is allowed, or ask whoever looks after this PC." }
            else { "$(($all | ForEach-Object { $_.name }) -join ', '). This is read from the files and the rules of this PC. T starts each one for a moment to be sure." }
        @{ id = 'programs'; name = 'Kit programs'; state = $(if ($bad -or $maybe) { 'warn' } else { 'ok' }); text = $text; more = $more; line = $(if ($bad) { 'SOME PROGRAMS WILL NOT RUN' } elseif ($maybe) { 'PROGRAMS MAY BE BLOCKED' }) }
        $tight = $pc.scripts -in 'Restricted', 'AllSigned'
        @{ id = 'scripts'; name = 'Scripts'; state = $(if ($tight -or $pc.readOnly) { 'warn' } else { 'ok' }); line = $(if ($pc.readOnly) { 'THIS PC BLOCKS SAVING' } elseif ($tight) { 'SCRIPTS ARE BLOCKED HERE' })
           text = $(if ($pc.readOnly) { 'This PC does not let you save on a stick' } elseif ($tight) { 'PowerShell scripts are blocked by a rule' } elseif ($pc.scripts) { "A rule is set ($($pc.scripts)), and the kit works with it" } else { 'PowerShell is not restricted' })
           more = $(if ($pc.readOnly) { 'A rule on this PC stops writing to USB sticks. New ideas, missions, settings and chats cannot be saved here.' } elseif ($tight) { 'These start a script of their own and will be refused: Setup, getting a new agent, and the last step of Safe eject. Use Eject in Windows instead. The menu may not open here next time.' } else { 'The menu, downloads and Safe eject can all run.' }) }
    }
    if ($pc.done) {
        $low = $null -ne $pc.battery -and -not $pc.plugged -and $pc.battery -le 20
        @{ id = 'battery'; name = 'Battery'; state = $(if ($low) { 'warn' } else { 'ok' }); text = $(if ($null -eq $pc.battery) { 'None, this PC runs on mains power' } else { "$($pc.battery)%, $(if ($pc.plugged) { 'plugged in' } else { 'not plugged in' })" })
           more = $(if ($low) { "Plug it in before a backup, a download or a long job for an agent. $light" } elseif ($null -eq $pc.battery) { 'Nothing to watch.' } else { "Fine for now. $light" }) }
    }
}

# ---------------------------------------------------------------- choices for one PC
function Get-PcChoice { @(Read-Json $PcFile | Where-Object { $_.pc -eq (Get-PcName) })[0] }
function Set-PcChoice($light, $hide) {
    # A PC with no choice left is taken off the list.
    $list = @(Read-Json $PcFile | Where-Object { $_.pc -ne (Get-PcName) })
    if ($light -or $hide) { $list += [pscustomobject]@{ pc = (Get-PcName); light = [bool]$light; hide = "$hide" } }
    if ($list -or (Test-Path -LiteralPath $PcFile)) { Write-Json $PcFile $list }
}
function Set-Light([bool]$on) {
    # Animations off on this PC only. The setting on the stick stays as it was, see Get-SetToSave.
    Set-PcChoice $on (Get-PcChoice).hide
    $script:LightHere = $on; $Set.animations = -not $on; $script:PcLineOf = $null
}
function Get-SetToSave {
    # What belongs in settings.json. Turning animations on by hand in Settings also ends the light choice for this PC.
    $keep = $Set.Clone()
    if ($script:LightHere) {
        if ($Set.animations) { $script:LightHere = $false; try { Set-PcChoice $false (Get-PcChoice).hide } catch { } } else { $keep.animations = $true }
    }
    $keep
}
$script:LightHere = $false
try { if ($Set.animations -and (Get-PcChoice).light) { $script:LightHere = $true; $Set.animations = $false } } catch { }

function Get-PcLine {
    # A few words for the main menu when something here matters, or nothing. Worked out once for each check.
    if (-not $Pc.done) { return '' }
    if ($null -eq $script:PcLineOf) {
        $script:PcLineOf = ''
        try {
            $all = @(Get-PcRows $Pc | Where-Object { $_.line }); $hide = "$((Get-PcChoice).hide)" -split ','
            $new = @($all | Where-Object { $hide -notcontains $_.id })
            if ($new) { $script:PcLineOf = "$($new[0].line). PRESS T, THEN Q" }
        } catch { }
    }
    $script:PcLineOf
}

# ---------------------------------------------------------------- trying the programs
function Test-Program($p) {
    # Starts one program so that it says its version and stops. Returns '' when that works, or why it does not.
    $exe = $p.exe; $words = '--version'
    if ($p.name -eq 'Python') { $words = '-B -c pass' }
    if ($p.name -eq 'KeePassXC') { $exe = $BoxTool }
    $info = New-Object Diagnostics.ProcessStartInfo $exe, $words
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true; $info.WorkingDirectory = $Tmp
    $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    $script:Trial = $null
    try {
        if ($p.id) { Invoke-WithAgentEnv (Read-Agent (Join-Path $AgentDir "$($p.id).json")) 'look' { $script:Trial = [Diagnostics.Process]::Start($info) } } else { $script:Trial = [Diagnostics.Process]::Start($info) }
    } catch {
        $x = $_.Exception; while ($x.InnerException -and $x -isnot [ComponentModel.Win32Exception]) { $x = $x.InnerException }
        return $(switch ($x.NativeErrorCode) { { $_ -in 1260, 4551, 5 } { 'blocked by a rule on this PC' } { $_ -in 225, 226 } { 'stopped by the antivirus' } { $_ -in 193, 216 } { 'made for another kind of PC' } default { "did not start ($($x.Message.Trim().TrimEnd('.')))" } })
    }
    $t = $script:Trial
    try {
        $t.StandardInput.Close(); $t.BeginOutputReadLine(); $t.BeginErrorReadLine()
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while (-not $t.WaitForExit(50)) {
            if ([Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'Escape') { $t.Kill(); Exit-Back }
            if ($clock.Elapsed.TotalSeconds -gt 40) { $t.Kill(); return 'did not answer within 40 seconds' }
        }
        switch ($t.ExitCode) { 0 { '' } -1073741515 { 'a Windows file it needs is missing' } -1073741795 { 'the processor of this PC is too old for it' } default { "stopped with error code $_" } }
    } finally { $t.Dispose() }
}
function Test-Programs {
    Show-Page 'Trying the programs'
    Say-Line 'Each one starts, says its version and stops. Agents do not sign in.'
    Say-Line 'From a USB stick the first start can take a while. Esc = stop.' $C.dim
    Say-Line
    if (-not ('KitQuiet' -as [type])) { Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class KitQuiet { [DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint m); }' }
    $old = [KitQuiet]::SetErrorMode(3); $tried = @{}      # a missing file gives an error code, not a pop-up
    try {
        foreach ($p in @($Pc.programs | Where-Object { $_ })) {
            if ($p.name -eq 'Firefox') { Say-Line "-        $($p.name.PadRight(14)) not tried, because it would open a window" $C.dim; continue }
            Out-Raw "  $($C.dim)...      $($p.name)"
            $why = Test-Program $p; $tried[$p.name] = $why
            Out-Raw "`r$E[K"
            if ($why) { Say-Line "NO       $($p.name.PadRight(14)) $why" $C.red } else { Say-Line "OK       $($p.name)" $C.green }
        }
        $Pc.tried = $tried; $script:PcLineOf = $null
    } finally { [void][KitQuiet]::SetErrorMode($old) }
    Wait-Key
}

# ---------------------------------------------------------------- the page
function Show-PcCheck {
    $page = New-ListPage 'PC check'; $first = $true
    if (-not $script:PcJob) { Start-PcCheck }
    while ($true) {
        if (-not $Pc.done) {
            $k = Read-ListPage $page @(@{ name = 'Looking at this PC...'; text = '' }) @('Esc = back') '' 4 '' { $Pc.done }
            if ($k -eq 'Esc') { return }; continue
        }
        $rows = @(Get-PcRows $Pc)
        foreach ($r in $rows) { $r.mark, $r.paint = if ($r.state -eq 'warn') { 'LOOK', $C.highlight } else { 'OK', $C.green } }
        if ($first) { $first = $false; for ($i = $rows.Count - 1; $i -ge 0; $i--) { if ($rows[$i].state -eq 'warn') { $page.at = $i } } }
        $ids = @($rows | Where-Object { $_.line } | ForEach-Object { $_.id }) -join ','
        $foot = @(
            if ($script:LightHere) { 'L = animations on again here' } elseif ($Set.animations) { 'L = animations off on this PC' }
            if ($ids) { if ((Get-PcChoice).hide -eq $ids) { 'H = tell me on the main menu' } else { 'H = do not tell me again on this PC' } }
            'T = try the programs'; 'A = look again'; 'Esc = back')
        $k = Read-ListPage $page $rows $foot 'LHTA' 4 "Will the kit work on $(Get-PcName)? For the health of the PC, use Diagnose (D on the main menu). For its safety, use Trust scan (C)."
        switch ($k) {
            'Esc' { $script:PcLineOf = ''; return }      # seen, so the main menu stops saying it for now
            'L' { if ($script:LightHere) { Set-Light $false } elseif ($Set.animations) { Set-Light $true } }
            'H' { if ($ids) { Set-PcChoice $script:LightHere $(if ((Get-PcChoice).hide -eq $ids) { '' } else { $ids }) } }
            'T' { try { Test-Programs } catch [KitBack] { }; $page.shown = $null }
            'A' { Start-PcCheck }
        }
    }
}
