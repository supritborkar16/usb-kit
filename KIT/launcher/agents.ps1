# The AI agents: Claude Code, Codex, OpenCode, Grok, or your own. menu.ps1 loads this file.
# Each agent is one file in KIT\agents. Its settings, chats and login stay in KIT\data.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$AgentDir = Join-Path $Kit 'agents'
$Persona  = Join-Path $Data 'instructions.md'
$Mark     = '<!-- Copied from KIT\data\instructions.md. Edit that file, not this one. -->'
$Access = [ordered]@{
    look = @('Look only', 'Reads and searches. Cannot change anything.')
    ask  = @('Ask first', 'Reads freely. Asks you before it changes something.')
    full = @('Full access', 'Changes files and runs commands without asking.')
}
$Places = [ordered]@{
    pc     = @("Whole PC ($env:SystemDrive\)", 'It can look through the main drive.')
    home   = @('Your user folder', $env:USERPROFILE)
    choose = @('Choose each time', 'Pick a folder every time you open it.')
}
$DefaultPersona = @'
You run from the user's USB stick, on a Windows PC that may not be theirs.
- Use short, simple words.
- To find a file, stay inside the folder you were opened in, unless the user names another place.
  If that folder is a whole drive, start with Desktop, Documents, Downloads, Pictures and OneDrive under C:\Users.
- Search by file name with your built-in file search tools, not shell commands: they need no approval.
  Only open files if the names do not settle it. Give the full path of what you find.
- Ask before you delete, move or overwrite anything.
- Do not open password stores, browser profiles or key files unless the user asks for that exact file.
'@

function Read-Agent($file) {
    # One KIT\agents file, with full paths. Throws a plain message when the file is wrong.
    $id = [IO.Path]::GetFileNameWithoutExtension($file)
    try { $a = [IO.File]::ReadAllText($file) | ConvertFrom-Json } catch { throw "$id.json is not valid JSON." }
    foreach ($k in 'name', 'exe') { if (-not $a.$k) { throw "$id.json has no `"$k`"." } }
    # The kit deletes logins inside this folder, so it must be a folder of its own in KIT\data.
    $folder = if ($a.home) { $a.home } else { "data\$id" }
    $full = [IO.Path]::GetFullPath((Join-Path $Kit $folder))
    if ((Split-Path $full) -ne $Data -or (Split-Path -Leaf $full) -in 'vault', 'tmp') { throw "$id.json: `"home`" must be a folder like data\$id." }
    $exe = if ([IO.Path]::IsPathRooted($a.exe)) { $a.exe } else { Join-Path $Kit $a.exe }
    @{ id = $id; name = "$($a.name)"; exe = $exe; home = $full; raw = $a }
}

function Get-Agents {
    foreach ($f in @(Get-ChildItem -LiteralPath $AgentDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
        try { Read-Agent $f.FullName } catch { $script:AgentProblem = $_.Exception.Message }
    }
}

function Get-Agent {
    # The chosen agent, or the first one if its file has gone.
    $all = @(Get-Agents)
    if (-not $all) { throw "No usable agent files were found in $AgentDir. $script:AgentProblem" }
    $mine = @($all | Where-Object { $_.id -eq $Set.agent })
    if ($mine) { $mine[0] } else { $all[0] }
}

function Test-Agent($a) { Test-Path -LiteralPath $a.exe -PathType Leaf }
function Get-Level { if ($Access.Contains($Set.access)) { $Set.access } else { 'ask' } }
function Expand-Text($text, $a) { "$text".Replace('{home}', $a.home).Replace('{kit}', $Kit).Replace('{tmp}', $Tmp) }

function Get-LoginFiles($a) {
    foreach ($entry in @($a.raw.login | Where-Object { $_ })) {
        $path = [IO.Path]::GetFullPath((Join-Path $a.home ($entry -replace '\*', '_star_'))) -replace '_star_', '*'
        if (-not $path.StartsWith("$($a.home)\", [StringComparison]::OrdinalIgnoreCase)) { continue }
        $dir = Split-Path $path
        if (Test-Path -LiteralPath $dir) { [IO.Directory]::GetFiles($dir, (Split-Path -Leaf $path)) }
    }
}

function Invoke-WithAgentEnv($a, $level, [scriptblock]$Action) {
    # Settings, history and login go to the stick. The PC's own AI keys are ignored.
    $new = @{}
    foreach ($k in @($a.raw.ignore | Where-Object { $_ })) { $new[$k] = $null }
    foreach ($group in $a.raw.env, $a.raw.access.$level.env) {
        if ($group) { foreach ($p in $group.PSObject.Properties) { $new[$p.Name] = Expand-Text $p.Value $a } }
    }
    $old = @{}
    foreach ($k in $new.Keys) {
        $old[$k] = [Environment]::GetEnvironmentVariable($k)
        [Environment]::SetEnvironmentVariable($k, $new[$k])
    }
    try { & $Action }
    finally { foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) } }
}

function Remove-Login($a) {
    # Signs out of one agent and makes sure its saved login is gone from the stick.
    if (-not @(Get-LoginFiles $a)) { return }
    if ($a.raw.logout -and (Test-Agent $a)) {
        $words = @($a.raw.logout)
        try { Invoke-WithAgentEnv $a 'ask' { & $a.exe $words | Out-Null } } catch { }
    }
    foreach ($f in @(Get-LoginFiles $a)) { Remove-Item -LiteralPath $f -Force }
}
function Remove-AllLogins { foreach ($a in @(Get-Agents)) { Remove-Login $a } }

function Write-AgentFiles($a) {
    # First-run settings, and your instructions in the file name this agent reads.
    New-Item -ItemType Directory -Force $a.home | Out-Null
    if ($a.raw.files) {
        foreach ($p in $a.raw.files.PSObject.Properties) {
            $file = Join-Path $a.home $p.Name
            if (-not (Test-Path -LiteralPath $file)) {
                New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
                [IO.File]::WriteAllText($file, (Expand-Text $p.Value $a), $Utf8)
            }
        }
    }
    if (-not (Test-Path -LiteralPath $Persona)) { [IO.File]::WriteAllText($Persona, $DefaultPersona, $Utf8) }
    if ($a.raw.instructions) {
        $file = Join-Path $a.home $a.raw.instructions
        # A file you wrote yourself, without the mark, is left alone.
        if (-not (Test-Path -LiteralPath $file) -or [IO.File]::ReadAllText($file).StartsWith($Mark)) {
            New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
            [IO.File]::WriteAllText($file, "$Mark`r`n$([IO.File]::ReadAllText($Persona))", $Utf8)
        }
    }
}

function Get-AgentArgs($a, $level, $text) {
    $list = @($a.raw.args) + @($a.raw.access.$level.args) | Where-Object { $_ } | ForEach-Object { Expand-Text $_ $a }
    if ($text) {
        # Windows PowerShell does not escape double quotes or a last backslash for programs. The space in
        # front stops a request such as "help" or "-x" being read as a command.
        $safe = ' ' + ($text -replace '"', "'").TrimEnd('\')
        $shape = if ($a.raw.prompt) { @($a.raw.prompt) } else { @('{prompt}') }
        $list = @($list) + @($shape | ForEach-Object { "$_".Replace('{prompt}', $safe) })
    }
    , @($list)
}

function Install-Agent($a) {
    Show-Page "Get $($a.name)"
    if (-not $a.raw.setup) {
        Say-Line "The kit cannot download $($a.name). Put the program here yourself:"
        Say-Line $a.exe $C.accent
        Wait-Key; return
    }
    Say-Line "This downloads $($a.name) from its maker to the stick ($($a.raw.size)) and checks the file."
    Say-Line "It needs $($a.raw.account)."
    if ((Ask 'Press Enter to download it, or Esc to go back') -eq '0') { return }
    & "$PSHOME\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'setup.ps1') -Only $a.raw.setup
    Wait-Key
}

function Start-Agent {
    $a = Get-Agent
    if (-not (Test-Agent $a)) { Install-Agent $a; if (-not (Test-Agent $a)) { return } }
    $level = Get-Level
    $folder = switch ($Set.place) { 'home' { $env:USERPROFILE } 'choose' { $null } default { "$env:SystemDrive\" } }
    if (-not $folder) {
        Show-Page $a.name
        $folder = Select-Folder
        if (-not $folder) { return }
    }
    while ($true) {
        Show-Page $a.name
        Say-Line "Looking in  $($C.accent)$folder"
        Say-Line "Access      $(if ($level -eq 'full') { $C.highlight } else { $C.accent })$($Access[$level][0])$($C.dim)  $($Access[$level][1])"
        if (-not $a.raw.access.$level) { Say-Line "$($a.name) has no rule for this access level, so it follows its own settings." $C.highlight }
        Say-Line
        Say-Line 'Say what you want in your own words. For example:'
        Say-Line '  find the blood report I saved on this PC' $C.dim
        Say-Line '  what is taking up the most space here?' $C.dim
        Say-Line
        Say-Line 'Enter = just open it     F = another folder     Esc = back'
        Say-Line 'To come back to this menu later, type  /exit  in the agent.' $C.highlight
        Say-Line "What it reads is sent to the AI company behind it." $C.dim
        $text = Ask 'What should I do?'
        if ($text -eq '0') { return }
        if ($text -ne 'f') { break }
        $other = Select-Folder
        if ($other) { $folder = $other }
    }
    Write-AgentFiles $a
    if ($a.raw.login -and -not @(Get-LoginFiles $a)) {
        Say-Line
        Say-Line "First time on this stick. $($a.name) needs $($a.raw.account)." $C.highlight
        Say-Line 'If it asks you to sign in on a PC that is not yours, use the Firefox on this stick,'
        Say-Line "or that PC's browser may stay signed in to your account."
        Out-Raw "`r`n  $($C.dim)Press any key to start $($a.name), or Esc to go back...$($C.text)"
        Clear-Keys; if ([Console]::ReadKey($true).Key -eq 'Escape') { return }
    }
    Say "Opening $($a.name)."
    Out-Raw "$E[0m$E[2J$E[H$E[?25h`r`n  Loading $($a.name) from the stick. The first start can take a minute...`r`n`r`n  $($C.highlight)To come back to the menu, type  /exit$E[0m`r`n"
    $words = Get-AgentArgs $a $level $text
    $code = 0
    Push-Location -LiteralPath $folder
    try { Invoke-WithAgentEnv $a $level { & $a.exe $words }; $code = $LASTEXITCODE }
    finally {
        Pop-Location
        if (-not $Set.staySignedIn) { Remove-Login $a }
    }
    if ($code) {
        Say-Line
        Say-Line "$($a.name) closed with error code $code. Any message is shown above." $C.red
        Wait-Key
    }
}
