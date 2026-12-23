# My USB Kit launcher. Runs on the Windows PowerShell 5.1 built into Windows 10 and 11.
# All paths are worked out from this file's location, so any drive letter works.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Host 'This PC restricts PowerShell scripts, so the menu cannot run here.'
    Write-Host 'You can still open the programs yourself from the KIT\apps folder.'
    exit 1
}
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- paths and settings
$Kit      = Split-Path -Parent $PSScriptRoot
$Art      = Join-Path $PSScriptRoot 'art'
$Data     = Join-Path $Kit 'data'
$ClaudeCfg = Join-Path $Data 'claude'
$Tmp      = Join-Path $Data 'tmp'
$Vault    = Join-Path $Data 'vault\vault.kdbx'
$Scripts  = Join-Path $Kit 'scripts'
$IdeaFile = Join-Path $Kit 'ideas\ideas.md'
$CfgFile  = Join-Path $Data 'settings.json'
$Drive    = (Split-Path -Qualifier $Kit)
$Utf8     = New-Object Text.UTF8Encoding $false

$Apps = [ordered]@{
    'Claude Code' = Join-Path $Kit 'apps\claude\claude.exe'
    'Firefox'     = Join-Path $Kit 'apps\FirefoxPortable\FirefoxPortable.exe'
    'KeePassXC'   = Join-Path $Kit 'apps\KeePassXC\KeePassXC.exe'
    'Python'      = Join-Path $Kit 'apps\python\python.exe'
}

$Set = @{ staySignedIn = $true; animations = $true; sound = $true; voice = $true }
try {
    $saved = Get-Content -LiteralPath $CfgFile -Raw | ConvertFrom-Json
    foreach ($k in @($Set.Keys)) { if ($saved.$k -is [bool]) { $Set[$k] = $saved.$k } }
} catch { }   # first run, or a damaged file: use the defaults

function Save-Settings { [IO.File]::WriteAllText($CfgFile, ($Set | ConvertTo-Json), $Utf8) }

# ---------------------------------------------------------------- screen helpers
$E = [string][char]27
$C = @{
    cyan = "$E[38;2;0;210;255m"; dim = "$E[38;2;0;105;145m"; text = "$E[38;2;190;225;240m"
    white = "$E[38;2;255;255;255m"; amber = "$E[38;2;255;176;32m"; red = "$E[38;2;255;80;80m"
    green = "$E[38;2;60;255;170m"; bar = "$E[48;2;0;60;90m"; black = "$E[48;2;0;0;0m"
}
$HLine = [string][char]0x2500
$Block = [string][char]0x2588
$Shade = [string][char]0x2591
$Arrow = [string][char]0x25BA
$script:Row0 = 0; $script:Col0 = 0
$Wide = 120; $High = 29

function Out-Raw([string]$s) { [Console]::Write($s) }
function At($r, $col) { "$E[$($script:Row0 + $r);$($script:Col0 + $col)H" }
function Clear-All { Out-Raw "$($C.black)$($C.text)$E[2J$E[3J$E[H" }
function Clear-Keys { while ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) } }

function Test-Window {
    # True when the full display fits; sets the offsets that centre it.
    if ([Console]::WindowWidth -lt $Wide -or [Console]::WindowHeight -lt $High) {
        try {
            $w = [Math]::Max([Console]::WindowWidth, $Wide); $h = [Math]::Max([Console]::WindowHeight, 30)
            if ([Console]::BufferWidth -lt $w) { [Console]::BufferWidth = $w }
            if ([Console]::BufferHeight -lt $h) { [Console]::BufferHeight = $h }
            [Console]::SetWindowSize($w, $h)
        } catch { }
    }
    $script:Row0 = [Math]::Max(0, [int][Math]::Floor(([Console]::WindowHeight - $High) / 2))
    $script:Col0 = [Math]::Max(0, [int][Math]::Floor(([Console]::WindowWidth - $Wide) / 2))
    ([Console]::WindowWidth -ge $Wide) -and ([Console]::WindowHeight -ge $High)
}

function Read-Art($name) {
    # Turns "row;col;text" lines into one ready-to-print string per frame.
    $frames = New-Object Collections.Generic.List[string]
    $sb = New-Object Text.StringBuilder
    $zip = New-Object IO.Compression.GZipStream ([IO.File]::OpenRead((Join-Path $Art $name))), ([IO.Compression.CompressionMode]::Decompress)
    $reader = New-Object IO.StreamReader $zip, $Utf8
    try {
        [void]$reader.ReadLine()
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -eq 'F') { $frames.Add($sb.ToString()); [void]$sb.Clear(); continue }
            $p = $line.Split([char[]]';', 3)
            [void]$sb.Append("$E[$($script:Row0 + [int]$p[0]);$($script:Col0 + [int]$p[1])H").Append($p[2])
        }
        $frames.Add($sb.ToString())
    } finally { $reader.Close() }
    , $frames
}

function Show-Frames($frames, $ms) {
    # Plays frames at a steady pace; any key skips.
    $clock = [Diagnostics.Stopwatch]::StartNew(); $n = 0
    foreach ($f in $frames) {
        Out-Raw $f
        $n++
        $wait = $n * $ms - $clock.ElapsedMilliseconds
        if ($wait -gt 0) { Start-Sleep -Milliseconds $wait }
        if ([Console]::KeyAvailable) { Clear-Keys; return }
    }
}

function Show-Decode($r, $col, $text, $colour) {
    # Text that resolves out of random symbols.
    if ($Set.animations) {
        $noise = '01<>/\|#%$&*+=?'
        for ($i = 0; $i -le $text.Length; $i += 2) {
            $tail = -join (1..[Math]::Max(1, [Math]::Min(8, $text.Length - $i)) | ForEach-Object { $noise[(Get-Random $noise.Length)] })
            if ($i -ge $text.Length) { $tail = '' }
            Out-Raw "$(At $r $col)$colour$($text.Substring(0, $i))$($C.dim)$tail"
            Start-Sleep -Milliseconds 14
        }
    }
    Out-Raw "$(At $r $col)$colour$text$($C.text)$E[K"
}

function Play($name) {
    if (-not $Set.sound) { return }
    try { (New-Object Media.SoundPlayer (Join-Path $Art "$name.wav")).Play() } catch { }
}

$script:Speaker = $null
function Say($text) {
    if (-not $Set.voice) { return }
    try {
        if (-not $script:Speaker) {
            Add-Type -AssemblyName System.Speech
            $script:Speaker = New-Object Speech.Synthesis.SpeechSynthesizer
            $script:Speaker.Rate = 1
        }
        $script:Speaker.SpeakAsyncCancelAll()
        [void]$script:Speaker.SpeakAsync($text)
    } catch { }   # no speakers or no voice on this PC
}

# ---------------------------------------------------------------- simple screens
function Show-Page($title) {
    Clear-All
    $script:Row0 = 0; $script:Col0 = 0
    Out-Raw "$E[?25l$(At 2 3)$($C.dim)$($HLine * 3)$(At 4 3)$($C.dim)$($HLine * 60)"
    Show-Decode 2 7 $title.ToUpper() $C.cyan
    Out-Raw "$(At 6 1)$E[?25h"
}
function Say-Line($text = '', $colour = $C.text) { Out-Raw "  $colour$text$($C.text)`r`n" }
function Ask($prompt) {
    Out-Raw "`r`n  $($C.amber)$prompt`r`n  $($C.cyan)> $($C.white)"
    $answer = $Host.UI.ReadLine()
    Out-Raw $C.text
    "$answer".Trim()
}
function Wait-Key {
    Out-Raw "`r`n  $($C.dim)Press any key to go back to the menu...$($C.text)"
    Clear-Keys
    [void][Console]::ReadKey($true)
}
function Test-App($name) {
    # Clear message instead of a crash when an app is not on the stick.
    if (Test-Path -LiteralPath $Apps[$name] -PathType Leaf) { return $true }
    Show-Page "$name is missing"
    Say "$name is missing."
    Say-Line "$name is not on this stick. I looked for it here:" $C.red
    Say-Line $Apps[$name]
    Say-Line
    Say-Line 'To add it, open the KIT folder and run Setup.bat (needs internet).'
    Wait-Key
    $false
}

# ---------------------------------------------------------------- features
function Remove-Login {
    # Signs out of Claude on this stick and makes sure the saved login is gone.
    $file = Join-Path $ClaudeCfg '.credentials.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    if (Test-Path -LiteralPath $Apps['Claude Code']) {
        try { Invoke-WithClaudeEnv { & $Apps['Claude Code'] auth logout | Out-Null } } catch { }
    }
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
}

function Invoke-WithClaudeEnv([scriptblock]$Action) {
    # Settings, history and login go to the stick. The PC's own Claude keys are ignored.
    $new = @{
        CLAUDE_CONFIG_DIR = $ClaudeCfg; CLAUDE_CODE_TMPDIR = $Tmp; DISABLE_AUTOUPDATER = '1'
        ANTHROPIC_API_KEY = $null; ANTHROPIC_AUTH_TOKEN = $null; ANTHROPIC_BASE_URL = $null
        CLAUDE_CODE_OAUTH_TOKEN = $null; CLAUDE_CODE_USE_BEDROCK = $null; CLAUDE_CODE_USE_VERTEX = $null
    }
    $old = @{}
    foreach ($k in $new.Keys) {
        $old[$k] = [Environment]::GetEnvironmentVariable($k)
        [Environment]::SetEnvironmentVariable($k, $new[$k])
    }
    try { & $Action }
    finally { foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) } }
}

function Select-Folder {
    while ($true) {
        $path = (Ask 'Type, paste or drag a folder here. Press Enter to pick from a window. 0 = back').Trim('"', "'", ' ')
        if ($path -eq '0') { return $null }
        if (-not $path) {
            Add-Type -AssemblyName System.Windows.Forms
            $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
            $dialog = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = 'Choose the folder Claude should work in' }
            try { if ($dialog.ShowDialog($owner) -eq 'OK') { $path = $dialog.SelectedPath } }
            finally { $dialog.Dispose(); $owner.Dispose() }
            if (-not $path) { continue }
        }
        if (Test-Path -LiteralPath $path -PathType Container) { return (Resolve-Path -LiteralPath $path).ProviderPath }
        Say-Line "I can't find a folder called: $path" $C.red
    }
}

function Start-Claude {
    if (-not (Test-App 'Claude Code')) { return }
    Show-Page 'Claude Code'
    $folder = Select-Folder
    if (-not $folder) { return }
    Say-Line "Folder: $folder" $C.green
    Say-Line
    Say-Line '1  Just open Claude here'
    Say-Line '2  Scan this folder and explain what is in it'
    Say-Line '3  Find a file by describing it'
    Say-Line '4  Explain one file'
    $safe = 'Do not change, move or delete anything.'
    $prompt = $null
    switch (Ask 'What do you want to do? (Enter = 1, 0 = back)') {
        '0' { return }
        '2' { $prompt = "Scan this folder and explain in simple words what is in it, what the main files are for, and anything unusual. $safe" }
        '3' {
            $what = Ask 'Describe the file you are looking for'
            if (-not $what) { return }
            $prompt = "Find files in this folder and its subfolders that match this description, and list their full paths with a short reason for each: $what. $safe"
        }
        '4' {
            $what = Ask 'Which file? Type its name or path'
            if (-not $what) { return }
            $prompt = "Explain this file in simple words, including what it is for: $what. $safe"
        }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $ClaudeCfg '.credentials.json'))) {
        Say-Line
        Say-Line 'You are not signed in on this stick yet. Claude will ask you to sign in.' $C.amber
        Say-Line 'On a PC that is not yours, open the sign-in link in the Firefox on this stick,'
        Say-Line "or that PC's browser may keep you signed in to claude.ai."
        Out-Raw "`r`n  $($C.dim)Press any key to start Claude...$($C.text)"
        Clear-Keys; [void][Console]::ReadKey($true)
    }
    Say 'Opening Claude.'
    Out-Raw "$E[0m$E[2J$E[H$E[?25h`r`n  Loading Claude Code from the stick. The first start can take a minute...`r`n"
    Push-Location -LiteralPath $folder
    try {
        Invoke-WithClaudeEnv {
            # Windows PowerShell does not escape double quotes for programs, so swap them.
            if ($prompt) { & $Apps['Claude Code'] ($prompt -replace '"', "'") } else { & $Apps['Claude Code'] }
        }
    } finally {
        Pop-Location
        if (-not $Set.staySignedIn) { Remove-Login }
    }
    if ($LASTEXITCODE) {
        Say-Line
        Say-Line "Claude Code closed with error code $LASTEXITCODE. Any message is shown above." $C.red
        Wait-Key
    }
}

function Start-Browser {
    if (-not (Test-App 'Firefox')) { return }
    Say 'Opening browser.'
    Start-Process -FilePath $Apps['Firefox']
    Show-Note 'FIREFOX IS OPENING' 'The first start from a USB stick can take a minute.'
}

function Start-Vault {
    if (-not (Test-App 'KeePassXC')) { return }
    $sys = [Environment]::SystemDirectory
    if (-not (Test-Path "$sys\msvcp140.dll") -or -not (Test-Path "$sys\vcruntime140_1.dll")) {
        Show-Page 'This PC needs one Microsoft file'
        Say-Line 'KeePassXC needs the Microsoft Visual C++ runtime, which this PC does not have.' $C.red
        Say-Line 'With the PC owner''s OK, install it from here (needs admin rights):'
        Say-Line (Join-Path $Kit 'apps\KeePassXC\vc_redist.x64.exe')
        Wait-Key; return
    }
    # KeePassXC keeps its settings beside itself because its .portable file is present.
    if (Test-Path -LiteralPath $Vault) {
        Say 'Opening vault.'
        Start-Process -FilePath $Apps['KeePassXC'] -ArgumentList "`"$Vault`""
        Show-Note 'VAULT IS OPENING' 'Unlock it in the KeePassXC window.'
        return
    }
    Show-Page 'Create your vault'
    Say-Line 'You do not have a vault yet. KeePassXC will open so you can make one:'
    Say-Line
    Say-Line '1. Click Create Database and follow the steps.'
    Say-Line '2. Choose a long master password. Nobody can recover it for you.'
    Say-Line '3. Save the file with exactly this name and place:'
    Say-Line "   $Vault" $C.cyan
    Say-Line
    Say-Line 'After that, this menu option opens your vault directly.'
    Start-Process -FilePath $Apps['KeePassXC']
    Wait-Key
}

function Start-Python {
    if (-not (Test-App 'Python')) { return }
    Show-Page 'Python'
    $files = @(Get-ChildItem -LiteralPath $Scripts -Filter '*.py' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    for ($i = 0; $i -lt $files.Count; $i++) { Say-Line "$($i + 1)  $($files[$i].Name)" }
    if (-not $files) { Say-Line 'No scripts yet.' }
    Say-Line 'P  Python prompt (type exit() to leave)'
    Say-Line
    Say-Line "Put your own .py files in $Scripts" $C.dim
    $pick = Ask 'Which one? (0 = back)'
    $n = 0
    $run = @('-B', '-X', 'utf8')      # -B: no cache files left behind
    if ($pick -eq 'p') { $run += '-i', '-c', 'from sys import exit' }   # this Python has no exit() of its own
    elseif ([int]::TryParse($pick, [ref]$n) -and $n -ge 1 -and $n -le $files.Count) { $run += $files[$n - 1].FullName }
    else { return }
    Say-Line
    & $Apps['Python'] $run
    if ($LASTEXITCODE) { Say-Line; Say-Line "The script stopped with error code $LASTEXITCODE." $C.red }
    if ($pick -ne 'p') { Wait-Key }
}

function Add-Idea {
    Show-Page 'New idea'
    $idea = (Ask 'What is the idea? (Enter on an empty line = back)') -replace '\s+', ' '
    if (-not $idea) { return }
    $text = ''
    if (-not (Test-Path -LiteralPath $IdeaFile)) { $text = "# Ideas`r`n`r`n" }
    else {
        $old = [IO.File]::ReadAllText($IdeaFile)
        if ($old -and -not $old.EndsWith("`n")) { $text = "`r`n" }
    }
    $stamp = [DateTime]::Now.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
    [IO.File]::AppendAllText($IdeaFile, "$text- **$stamp** $idea`r`n", $Utf8)
    Say 'Idea saved.'
    Say-Line
    Say-Line "Saved: $stamp" $C.green
    Wait-Key
}

function Search-Ideas {
    Show-Page 'Search ideas'
    if (-not (Test-Path -LiteralPath $IdeaFile)) { Say-Line 'No ideas saved yet.'; Wait-Key; return }
    $words = @((Ask 'Search for? (Enter = show the newest 15)') -split '\s+' | Where-Object { $_ })
    $all = @([IO.File]::ReadAllLines($IdeaFile) | Where-Object { $_ -match '^- \*\*' })
    [array]::Reverse($all)
    $hits = @($all | Where-Object {
        $line = $_
        -not ($words | Where-Object { $line.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -lt 0 })
    })
    $shown = if ($words) { $hits } else { @($hits | Select-Object -First 15) }
    Say-Line
    foreach ($line in $shown) {
        $null = $line -match '^- \*\*(.+?)\*\* ?(.*)$'
        $when = $Matches[1]; $body = $Matches[2]
        if ($words) {
            $any = ($words | ForEach-Object { [regex]::Escape($_) }) -join '|'
            $body = [regex]::Replace($body, $any, { param($m) "$($C.amber)$($m.Value)$($C.text)" }, 'IgnoreCase')
        }
        Out-Raw "  $($C.cyan)$when$($C.text)  $body`r`n"
    }
    Say-Line
    Say-Line "$(@($shown).Count) shown, $($all.Count) saved in total." $C.dim
    Wait-Key
}

function Show-Check {
    Show-Page 'System check'
    foreach ($name in $Apps.Keys) {
        if (Test-Path -LiteralPath $Apps[$name]) { Say-Line "OK       $name" $C.green } else { Say-Line "MISSING  $name (run KIT\Setup.bat)" $C.red }
    }
    $signed = if (Test-Path -LiteralPath (Join-Path $ClaudeCfg '.credentials.json')) { 'yes' } else { 'no' }
    $hasVault = if (Test-Path -LiteralPath $Vault) { 'created' } else { 'not created yet' }
    $net = if ([Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) { 'network connected' } else { 'no network (Claude Code needs internet)' }
    Say-Line
    Say-Line "Running from:         $Kit"
    Say-Line "Claude login saved:   $signed"
    Say-Line "Vault:                $hasVault"
    Say-Line "Internet:             $net"
    Say-Line
    Say-Line 'What stays on this PC after you remove the stick' $C.amber
    Say-Line '- Windows records that this USB stick was plugged in and which programs ran.'
    Say-Line '- Files you save, download or let Claude change on this PC.'
    Say-Line '- Your claude.ai sign-in, if you signed in using this PC''s own browser.'
    Say-Line '- A few small leftovers from the apps. README.md has the full list.'
    Wait-Key
}

function Show-Settings {
    $items = @(
        @('staySignedIn', 'Stay signed in to Claude', 'Off = sign out every time Claude closes'),
        @('animations', 'Animations', 'Off = still picture, for slow PCs'),
        @('sound', 'Sound effects', ''),
        @('voice', 'Voice', '')
    )
    Show-Page 'Settings'
    while ($true) {
        Out-Raw "$(At 6 1)$E[?25l"
        for ($i = 0; $i -lt $items.Count; $i++) {
            $on = $Set[$items[$i][0]]
            $state = if ($on) { "$($C.green)ON " } else { "$($C.red)OFF" }
            Out-Raw "  $($C.cyan)$($i + 1)  $state  $($C.text)$($items[$i][1].PadRight(28))$($C.dim)$($items[$i][2])$E[K`r`n"
        }
        Out-Raw "  $($C.cyan)5       $($C.text) Sign out of Claude on this stick now$E[K`r`n"
        Out-Raw "`r`n  $($C.dim)Press a number to switch it, or 0 to go back.$($C.text)$E[K"
        $key = [Console]::ReadKey($true)
        $n = "$($key.KeyChar)"
        if ($n -eq '0' -or $key.Key -eq 'Escape') { return }
        if ($n -match '^[1-4]$') {
            $name = $items[[int]$n - 1][0]
            $Set[$name] = -not $Set[$name]
            Save-Settings
            if ($name -eq 'staySignedIn' -and -not $Set.staySignedIn) { Remove-Login }
            if ($name -eq 'voice') { Say 'Voice on.' }
            if ($name -eq 'sound') { Play 'launch' }
        }
        if ($n -eq '5') { Remove-Login; Out-Raw "$(At 14 1)  $($C.green)Signed out. No Claude login is saved on this stick.$($C.text)$E[K" }
    }
}

# ---------------------------------------------------------------- main menu
$Menu = @(
    @{ key = '1'; name = 'CLAUDE CODE';  info = 'AI in any folder: scan, find, explain'; run = { Start-Claude } },
    @{ key = '2'; name = 'BROWSER';      info = 'Firefox with your own profile';         run = { Start-Browser }; stay = $true },
    @{ key = '3'; name = 'VAULT';        info = 'Passwords and API keys';                run = { Start-Vault }; stay = $true },
    @{ key = '4'; name = 'PYTHON';       info = 'Run your scripts';                      run = { Start-Python } },
    @{ key = '5'; name = 'NEW IDEA';     info = 'Save a thought with date and time';     run = { Add-Idea } },
    @{ key = '6'; name = 'SEARCH IDEAS'; info = 'Find an old idea';                      run = { Search-Ideas } },
    @{ key = '7'; name = 'SYSTEM CHECK'; info = 'What works, and what stays on this PC'; run = { Show-Check } },
    @{ key = '8'; name = 'SETTINGS';     info = 'Login, animations, sound, voice';       run = { Show-Settings } },
    @{ key = '0'; name = 'SHUT DOWN';    info = 'Close the menu';                        run = $null }
)

# PC readings come from a second thread, so slow queries never stall the animation.
$Stats = [hashtable]::Synchronized(@{ cpu = $null; mem = $null; usb = $null; power = $null; run = $true; pause = $false })
$Probe = [PowerShell]::Create().AddScript({
    param($s, $drive)
    while ($s.run) {
        if (-not $s.pause) {
            try { $s.cpu = [int](Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average } catch { }
            try { $o = Get-CimInstance Win32_OperatingSystem; $s.mem = [int](100 - 100 * $o.FreePhysicalMemory / $o.TotalVisibleMemorySize) } catch { }
            try { $d = New-Object IO.DriveInfo $drive; $s.usb = [int](100 - 100 * $d.AvailableFreeSpace / $d.TotalSize) } catch { }
            try { $s.power = (Get-CimInstance Win32_Battery | Select-Object -First 1).EstimatedChargeRemaining } catch { }
        }
        Start-Sleep -Milliseconds 1500
    }
}).AddArgument($Stats).AddArgument($Drive)

$script:Note = $null
function Show-Note($title, $text) { $script:Note = @{ title = $title; text = $text; until = [DateTime]::Now.AddSeconds(8) } }

function Get-ItemLine($i, $selected) {
    $m = $Menu[$i]
    $r = At (11 + $i) 50
    if ($i -eq $selected) { "$r$($C.bar)$($C.amber)$Arrow $($m.key)  $($C.white)$($m.name.PadRight(15))$($C.cyan)$($m.info.PadRight(45))$($C.black)" }
    else { "$r$($C.black)  $($C.cyan)$($m.key)  $($C.text)$($m.name.PadRight(15))$($C.dim)$($m.info.PadRight(45))" }
}

function Get-Gauge($row, $label, $value) {
    if ($null -eq $value) { return "$(At $row 50)$($C.dim)$label $($Shade * 30)  --  " }
    $value = [Math]::Max(0, [Math]::Min(100, [int]$value)); $full = [int]($value * 0.3)
    $colour = if ($value -ge 90 -and $label -notlike 'POWER*') { $C.amber } else { $C.cyan }
    "$(At $row 50)$($C.dim)$label $colour$($Block * $full)$($C.dim)$($Shade * (30 - $full)) $($C.text)$("$value%".PadLeft(4))"
}

function Get-Telemetry($tick) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append("$(At 1 100)$($C.dim)$([DateTime]::Now.ToString('dd MMM  HH:mm:ss').PadLeft(18))")
    [void]$sb.Append((Get-Gauge 23 'CPU LOAD ' $Stats.cpu)).Append((Get-Gauge 24 'MEMORY   ' $Stats.mem))
    [void]$sb.Append((Get-Gauge 25 'USB USED ' $Stats.usb))
    if ($null -ne $Stats.power) { [void]$sb.Append((Get-Gauge 26 'POWER    ' $Stats.power)) }
    if ($script:Note -and [DateTime]::Now -lt $script:Note.until) {
        [void]$sb.Append("$(At 24 3)$($C.amber)$($script:Note.title.PadRight(44))$(At 25 3)$($C.text)$($script:Note.text.PadRight(46).Substring(0, 46))")
    } else {
        $script:Note = $null
        [void]$sb.Append("$(At 24 3)$($C.green)$('CORE ONLINE'.PadRight(44))")
        $wave = -join (0..39 | ForEach-Object {
            $v = 1.5 + [Math]::Sin($tick * 0.5 + $_ * 0.45) + 0.8 * [Math]::Sin($tick * 0.83 - $_ * 0.9)
            [char](0x2591, 0x2592, 0x2593, 0x2588)[[int][Math]::Max(0, [Math]::Min(3, $v))]
        })
        [void]$sb.Append("$(At 25 3)$($C.dim)$wave      ")
    }
    $sb.ToString()
}

function Show-Frame($selected, $reveal) {
    Out-Raw "$(At 1 3)$($C.dim)MY USB KIT  $($HLine * 3)  RUNNING FROM $Drive\"
    Show-Decode 9 50 'CARRY MY AI ANYWHERE' $C.amber
    Out-Raw "$(At 10 50)$($C.dim)$($HLine * 66)$(At 21 50)$($C.dim)$($HLine * 66)$(At 22 50)$($C.dim)THIS PC: $env:COMPUTERNAME"
    for ($i = 0; $i -lt $Menu.Count; $i++) {
        Out-Raw (Get-ItemLine $i $selected)
        if ($reveal -and $Set.animations) { Start-Sleep -Milliseconds 35 }
    }
    Out-Raw "$(At 28 50)$($C.dim)Press a number, or use the arrow keys and Enter"
}

function Read-CompactMenu {
    # Plain list for windows too small for the full display.
    Show-Page 'My USB Kit'
    foreach ($m in $Menu) { Say-Line "$($m.key)  $($m.name.PadRight(14)) $($m.info)" }
    Say-Line
    Say-Line 'Make this window bigger to see the full display.' $C.dim
    while ($true) {
        $pick = Ask 'Choose a number'
        for ($i = 0; $i -lt $Menu.Count; $i++) { if ($Menu[$i].key -eq $pick) { return $i } }
    }
}

$script:ArtFor = ''
function Read-Menu($selected, $reveal) {
    if (-not (Test-Window)) { return (Read-CompactMenu) }
    $size = "$([Console]::WindowWidth)x$([Console]::WindowHeight)"
    if ($script:ArtFor -ne $size) {
        $script:Reactor = Read-Art 'reactor.gz'; $script:Title = Read-Art 'title.gz'; $script:ArtFor = $size
    }
    if (-not $reveal) { Clear-All }
    Out-Raw "$E[?25l$($script:Reactor[0])$($script:Title[0])"
    Show-Frame $selected $reveal
    Clear-Keys
    $tick = 0
    $clock = [Diagnostics.Stopwatch]::StartNew(); $next = 0
    while ($true) {
        if ($Set.animations) {
            # 2026 = draw the whole frame at once, where the terminal supports it.
            $out = "$E[?2026h$($script:Reactor[$tick % 60])$($script:Title[$tick % 60])"
            if ($tick % 4 -eq 0) { $out += Get-Telemetry ($tick / 4) }
            Out-Raw "$out$E[?2026l"
        } elseif ($tick % 20 -eq 0) { Out-Raw (Get-Telemetry 0) }
        $tick++
        while ([Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            $was = $selected
            switch ($key.Key) {
                'UpArrow'   { $selected = ($selected + $Menu.Count - 1) % $Menu.Count }
                'DownArrow' { $selected = ($selected + 1) % $Menu.Count }
                'Enter'     { return $selected }
                'Escape'    { return $Menu.Count - 1 }
            }
            for ($i = 0; $i -lt $Menu.Count; $i++) {
                if ($Menu[$i].key -eq "$($key.KeyChar)") { Out-Raw "$(Get-ItemLine $was -1)$(Get-ItemLine $i $i)"; return $i }
            }
            if ($was -ne $selected) { Out-Raw "$(Get-ItemLine $was $selected)$(Get-ItemLine $selected $selected)"; Play 'move' }
        }
        if ($size -ne "$([Console]::WindowWidth)x$([Console]::WindowHeight)") { return -1 }
        $next += 50
        $wait = $next - $clock.ElapsedMilliseconds
        if ($wait -gt 0) { Start-Sleep -Milliseconds $wait } else { $next = $clock.ElapsedMilliseconds }
    }
}

function Show-Engage($i) {
    # Short burst between choosing an option and opening it.
    Play 'launch'
    if (-not $Set.animations -or -not (Test-Window)) { return }
    for ($t = 0; $t -lt 14; $t++) {
        $flash = if ($t % 2) { "$($C.black)$($C.amber)" } else { "$E[48;2;0;210;255m$E[38;2;0;0;0m" }
        $m = $Menu[$i]
        Out-Raw "$($script:Reactor[($t * 5) % 60])$(At (11 + $i) 50)$flash$Arrow $($m.key)  $($m.name.PadRight(15))$('ACCESS GRANTED'.PadRight(45))$($C.black)"
        Start-Sleep -Milliseconds 28
    }
}

# ---------------------------------------------------------------- start
$oldOut = [Console]::OutputEncoding
$oldTitle = $Host.UI.RawUI.WindowTitle
$exit = 0
try {
    [Console]::OutputEncoding = $Utf8
    $Host.UI.RawUI.WindowTitle = 'My USB Kit'
    New-Item -ItemType Directory -Force $ClaudeCfg, $Tmp, $Scripts, (Split-Path $Vault), (Split-Path $IdeaFile) | Out-Null
    if (-not $Set.staySignedIn) { Remove-Login }    # in case the window was closed last time
    $Probe.Runspace.ThreadOptions = 'ReuseThread'
    [void]$Probe.BeginInvoke()

    Clear-All
    Out-Raw "$E[?25l"
    $reveal = $false
    if ($Set.animations -and (Test-Window)) {
        $boot = Read-Art 'boot.gz'
        Play 'boot'
        Show-Frames $boot 40
        $boot = $null
        Clear-All
        $reveal = $true
    }
    $hour = (Get-Date).Hour
    $part = if ($hour -lt 12) { 'Good morning' } elseif ($hour -lt 18) { 'Good afternoon' } else { 'Good evening' }
    Say "$part. All systems online."

    $selected = 0
    while ($true) {
        $pick = Read-Menu $selected $reveal
        $reveal = $false
        if ($pick -lt 0) { continue }
        $selected = $pick
        $item = $Menu[$pick]
        if (-not $item.run) { break }
        $Stats.pause = $true
        try { Show-Engage $pick; & $item.run }
        catch {
            Show-Page 'Something went wrong'
            Say-Line $_.Exception.Message $C.red
            Say-Line 'Nothing else is affected. You can carry on using the menu.'
            Wait-Key
        }
        $Stats.pause = $false
        $Host.UI.RawUI.WindowTitle = 'My USB Kit'
    }

    if (-not $Set.staySignedIn) { Remove-Login }
    Say 'Shutting down. Goodbye.'
    if ($Set.animations -and (Test-Window)) {
        $outro = Read-Art 'outro.gz'
        Clear-All
        Play 'outro'
        Show-Frames $outro 40
    }
    Clear-All
    Out-Raw "`r`n  $($C.cyan)Goodbye.$($C.text) Close Firefox and KeePassXC, then use Eject in Windows before you remove the stick.`r`n"
    Start-Sleep -Seconds 3
}
catch {
    $exit = 1
    Out-Raw "$E[0m`r`n  The menu had to stop: $($_.Exception.Message)`r`n"
}
finally {
    $Stats.run = $false
    Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue
    Out-Raw "$E[0m$E[?25h"
    [Console]::OutputEncoding = $oldOut
    $Host.UI.RawUI.WindowTitle = $oldTitle
}
exit $exit
