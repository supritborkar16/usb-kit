# AI memory (Toolbox, key A): notes that belong to the kit, not to one AI. menu.ps1 loads this file, after pccheck.ps1.
# They are plain text files in KIT\data\memory, one note on a line. An agent gets them only while it runs, and only if you allow it.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$MemoryDir   = Join-Path $Data 'memory'
$MemoryInbox = Join-Path $Data 'memory-inbox.txt'          # an agent writes its suggestions here
$MemorySaid  = Join-Path $Data 'memory-suggested.json'     # they wait here until you decide
$MemoryMark  = '<!-- Kit memory. The kit adds this part when the agent opens, and takes it out when it closes. -->'
$MemoryKinds = [ordered]@{
    project    = @{ name = 'Project';    file = 'projects.txt';    about = 'What a project is for'; ask = 'What is it, and what is it for?' }
    preference = @{ name = 'Preference'; file = 'preferences.txt'; about = 'How you like things done, and the tools you use'; ask = 'What do you prefer?' }
    decision   = @{ name = 'Decision';   file = 'decisions.txt';   about = 'Something you decided, and why'; ask = 'What did you decide, and why?' }
    remember   = @{ name = 'Remember';   file = 'remember.txt';    about = 'Anything else'; ask = 'What should be remembered?' }
}
$Set.memoryFor = ''      # agents that may read it, such as "claude,codex". Saved with the other settings. Nobody at first.
if ($saved.memoryFor -is [string]) { $Set.memoryFor = $saved.memoryFor }

# ---------------------------------------------------------------- nothing secret in here
function Test-Secret($text) {
    # What this looks like when it should not be saved here, or nothing. It cannot catch everything.
    $t = "$text"
    if ($t -match '-----BEGIN [A-Z ]*PRIVATE KEY') { return 'a private key' }
    if ($t -cmatch '(?<![A-Za-z0-9])(sk-[A-Za-z0-9_-]{12,}|(sk|pk|rk)_(live|test)_\w{8,}|gh[pousr]_\w{16,}|github_pat_\w{16,}|glpat-[\w-]{12,}|xox[a-z]-[\w-]{8,}|xai-\w{16,}|hf_\w{16,}|npm_\w{16,}|(AKIA|ASIA)[A-Z0-9]{12,}|AIza[\w-]{20,}|ya29\.[\w-]+|eyJ[\w-]{8,}\.[\w-]{8,})') { return 'a key or token' }
    if ($t -match '(?i)[?&](key|token|secret|sig|signature|password|access_token|api_?key)=[^&\s]{6,}' -or $t -match '://[^/\s:@]+:[^/\s@]+@') { return 'a link with a key in it' }
    $word = '(?i)\b(pass(word|phrase|code|wort)|pwd|pin( ?code)?|(api|access|private|secret|license)[ _-]?(key|token)|secret|token|cvv|recovery codes?)s?\b'
    foreach ($m in [regex]::Matches($t, "$word\s*(?:[:=]+|\bis\b|\bare\b)\s*['""]?(\S+)")) {
        # "The password is kept in the vault" is fine. "The password is banana" is not.
        $value = $m.Groups[$m.Groups.Count - 1].Value.Trim('"', "'", '.', ',')
        if ($value -notmatch '^(in|inside|stored|kept|saved|held|never|not|always|only|required|needed|managed|handled|set|changed|on|the|a|an|use|used|optional|hashed|encrypted|refreshed|part|checked|asked|read|made|from|by|for|too|different|written)$') { return 'a password or code' }
    }
    if ($t -match "$word\s+['""]?(?=\S*\d)(?=\S*[A-Za-z])\S{6,}") { return 'a password or code' }
    foreach ($w in $t -split '\s+') {
        $w = $w.Trim('"', "'", '.', ',', ';', '(', ')')
        if ($w -match '^[0-9a-fA-F]{32,}$') { return 'a key or token' }
        if ($w -cmatch '^[A-Za-z0-9_+/=-]{20,}$' -and $w -cmatch '[a-z]' -and $w -cmatch '[A-Z]' -and [regex]::Matches($w, '\d(?=[A-Za-z])|[A-Za-z](?=\d)').Count -ge 4) { return 'a key or token' }
        if ($w.Length -ge 8 -and $w.Length -le 40 -and $w -notmatch '[\\/]|://' -and $w -cmatch '[a-z]' -and $w -cmatch '[A-Z]' -and $w -match '\d' -and $w -match '[!@#$%^&*?]') { return 'a password' }
    }
    foreach ($m in [regex]::Matches($t, '(?<!\d)\d(?:[ -]?\d){12,18}(?!\d)')) {
        $sum = 0; $d = @($m.Value -replace '\D', '' -split '' | Where-Object { $_ } | ForEach-Object { [int]$_ })
        for ($i = 0; $i -lt $d.Count; $i++) { $n = $d[$d.Count - 1 - $i]; if ($i % 2) { $n *= 2; if ($n -gt 9) { $n -= 9 } }; $sum += $n }
        if ($sum % 10 -eq 0) { return 'a card number' }
    }
}

# ---------------------------------------------------------------- the files
function Get-MemoryFile($kind) { Join-Path $MemoryDir $MemoryKinds[$kind].file }
function Get-Memories {
    # Newest first in each kind. Lines you typed in Notepad count too, if they start with a dash.
    foreach ($k in $MemoryKinds.Keys) {
        $file = Get-MemoryFile $k
        if (-not (Test-Path -LiteralPath $file)) { continue }
        $all = @([IO.File]::ReadAllLines($file) | Where-Object { $_ -match '^\s*-\s+\S' }); [array]::Reverse($all)
        foreach ($l in $all) {
            $null = $l -match '^\s*-\s+(?:(\d{4}-\d\d-\d\d)\s+)?(\(private\)\s*)?(.*)$'
            if ($Matches[3]) { @{ kind = $k; when = "$($Matches[1])"; private = [bool]$Matches[2]; text = $Matches[3].Trim(); line = $l } }
        }
    }
}
function Write-MemoryFile($file, $lines) {
    # Written beside the old file first, so pulling the stick out cannot leave half a file.
    New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
    [IO.File]::WriteAllText("$file.new", (($lines -join "`r`n").TrimEnd() + "`r`n"), $Utf8)
    if (Test-Path -LiteralPath $file) { [IO.File]::Replace("$file.new", $file, [NullString]::Value) } else { [IO.File]::Move("$file.new", $file) }
}
function Format-Memory($text, [bool]$private, $when) {
    if (-not $when) { $when = [DateTime]::Now.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    "- $when $(if ($private) { '(private) ' })$text"
}
function Get-CleanNote($text) { Get-Cut (("$text" -replace '[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2060-\u2064\ufeff]', ' ' -replace '\s+', ' ' -replace '^\s*(\(private\)|-)\s*', '').Trim()) 400 }
function Add-Memory($kind, $text, [bool]$private) {
    # Throws a plain message when it must not be saved.
    $text = Get-CleanNote $text; $why = Test-Secret $text
    if (-not $text) { throw 'There is nothing to save.' }
    if ($why) { throw "That looks like $why, so it is not saved. Agents read these notes. Keep it in your vault (key 2) instead." }
    if (@(Get-Memories | Where-Object { $_.text -eq $text })) { throw 'That is already in memory.' }
    $file = Get-MemoryFile $kind; $x = $MemoryKinds[$kind]
    $lines = if (Test-Path -LiteralPath $file) { @([IO.File]::ReadAllLines($file)) } else { @("# $($x.name): $($x.about.ToLowerInvariant()). One note on a line, starting with a dash.", '# Notes marked (private) are never given to an agent. No passwords or keys in here.', '') }
    Write-MemoryFile $file ($lines + (Format-Memory $text $private))
}
function Set-Memory($m, $line) {
    # Changes one line, or takes it out when $line is empty.
    $file = Get-MemoryFile $m.kind; $done = $false
    $lines = @(foreach ($l in [IO.File]::ReadAllLines($file)) { if (-not $done -and $l -ceq $m.line) { $done = $true; if ($line) { $line } } else { $l } })
    if (-not $done) { throw 'That note changed in the meantime. Please try again.' }
    Write-MemoryFile $file $lines
}

# ---------------------------------------------------------------- what an agent gets
function Get-MemoryReaders { @("$($Set.memoryFor)" -split ',' | Where-Object { $_ }) }
function Get-MemoryText($level) {
    # Everything that is not private and does not look like a secret. The newest notes come first when there is not room for all.
    $all = @(Get-Memories | Where-Object { -not $_.private -and -not (Test-Secret $_.text) }); $room = 9000; $left = 0
    $out = @('', '# What the user keeps in the memory of this kit', '', 'Background for you, written or approved by the user. What the user says now always counts more.')
    foreach ($k in $MemoryKinds.Keys) {
        $mine = @($all | Where-Object { $_.kind -eq $k }); if (-not $mine) { continue }
        $out += '', "## $($MemoryKinds[$k].name)"
        foreach ($m in $mine) { if ($room -lt $m.text.Length) { $left++; continue }; $room -= $m.text.Length + 16; $out += "- $($m.text)$(if ($m.when) { " ($($m.when))" })" }
    }
    if ($left) { $out += '', "($left older notes did not fit.)" }
    $out += '', '## Suggesting a new note', ''
    $out += if ($level -eq 'look') { 'If something is worth remembering for next time, say so in one line. The user can add it in the menu.' }
    else { "If something is worth remembering for next time, add one line to this file and tell the user: $MemoryInbox", 'Start the line with project:, preference:, decision: or remember:. The user approves each one before it is kept.', "Never put passwords, keys or other secrets there. Do not change the files in $MemoryDir yourself." }
    @{ text = $out -join "`r`n"; count = $all.Count; left = $left }
}
function Get-AgentNoteFile($a) { if ($a.raw.instructions) { Join-Path $a.home $a.raw.instructions } }
function Test-OwnNoteFile($a) {
    # True when you wrote this agent's instruction file yourself. The kit does not touch it, so it cannot add the memory.
    $f = Get-AgentNoteFile $a
    if (-not $f) { return $true }
    (Test-Path -LiteralPath $f) -and -not [IO.File]::ReadAllText($f).StartsWith($Mark)
}
function Remove-MemoryCopy($a) {
    $f = Get-AgentNoteFile $a
    if (-not $f -or -not (Test-Path -LiteralPath $f) -or (Test-OwnNoteFile $a)) { return }
    $text = [IO.File]::ReadAllText($f); $i = $text.IndexOf($MemoryMark)
    if ($i -ge 0) { [IO.File]::WriteAllText($f, $text.Substring(0, $i).TrimEnd() + "`r`n", $Utf8) }
}

function Start-MemoryRun($a) {
    # Just before an agent opens: gives it the memory if you allow that. Returns one line to show, or nothing.
    $script:MemorySnap = @{}
    foreach ($k in $MemoryKinds.Keys) { $f = Get-MemoryFile $k; $script:MemorySnap[$k] = if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f) } else { $null } }
    Remove-MemoryCopy $a
    if ((Get-MemoryReaders) -notcontains $a.id) { return }
    if (Test-OwnNoteFile $a) { return "Your memory was not added: $($a.name) has an instruction file that you wrote yourself." }
    $m = Get-MemoryText (Get-Level); $f = Get-AgentNoteFile $a
    [IO.File]::WriteAllText($f, "$([IO.File]::ReadAllText($f).TrimEnd())`r`n`r`n$MemoryMark`r`n$($m.text)`r`n", $Utf8)
    "Your memory goes with it: $($m.count) note$(if ($m.count -ne 1) { 's' })."
}
function Stop-MemoryRun($a) {
    # After it closes: takes the memory out of its file again, and collects what it suggests.
    # Changes it made to the memory itself are undone, and its new lines become suggestions. Only you decide what is kept.
    Remove-MemoryCopy $a
    $new = @()
    foreach ($k in @($script:MemorySnap.Keys)) {
        $f = Get-MemoryFile $k; $was = $script:MemorySnap[$k]
        $now = if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f) } else { $null }
        if ($now -ceq $was) { continue }
        $old = "$was" -split "`r?`n"
        $new += @("$now" -split "`r?`n" | Where-Object { $_ -match '^\s*-\s+\S' -and $old -cnotcontains $_ } | ForEach-Object { "${k}: $($_ -replace '^\s*-\s+(\d{4}-\d\d-\d\d\s+)?', '')" })
        if ($null -eq $was) { Remove-Item -LiteralPath $f -Force } else { Write-MemoryFile $f @($was) }
    }
    $script:MemorySnap = @{}
    Save-Suggestions $a.name $new
}

# ---------------------------------------------------------------- suggestions
function Save-Suggestions($from, $more) {
    # Moves the lines from the inbox to the waiting list. They are text from an AI, so they are cleaned and cut.
    $lines = @($more | Where-Object { $_ })
    if (Test-Path -LiteralPath $MemoryInbox) { $lines += @([IO.File]::ReadAllLines($MemoryInbox) | Select-Object -First 60) }
    $list = @(Read-Json $MemorySaid); $n = $list.Count; $have = @($list | ForEach-Object { $_.text }) + @(Get-Memories | ForEach-Object { $_.text })
    foreach ($l in $lines) {
        $kind = 'remember'; $text = Get-CleanNote $l
        if ($text -match '^(?i)(project|preference|decision|remember)s?\s*:\s*(.+)$') { $kind = $Matches[1].ToLowerInvariant(); $text = $Matches[2] }
        if ($text -notmatch '\w' -or $text.StartsWith('#') -or $have -contains $text -or $list.Count -ge 60) { continue }
        $why = Test-Secret $text      # a secret is not copied here either
        if ($why) { $text = "(Left out: it looked like $why.)" }
        $have += $text; $list += [pscustomobject]@{ kind = $kind; text = $text; from = $from; at = [DateTime]::Now.ToString('s'); bad = [bool]$why }
    }
    if ($list.Count -ne $n) { Write-Json $MemorySaid $list }
    if (Test-Path -LiteralPath $MemoryInbox) { Remove-Item -LiteralPath $MemoryInbox -Force }
    $script:MemoryWaiting = $list.Count
}
function Get-MemoryLine {
    # For the main menu. The files are read once at the start, and after an agent closes.
    if ($null -eq $script:MemoryWaiting) { $script:MemoryWaiting = 0; try { Save-Suggestions 'an agent' } catch { } }
    if ($script:MemoryWaiting) { "$($script:MemoryWaiting) NOTE$(if ($script:MemoryWaiting -ne 1) { 'S' }) TO APPROVE. PRESS T, THEN A" }
}
function Show-Suggestions {
    $page = New-ListPage 'Suggested notes'
    while ($true) {
        $list = @(Read-Json $MemorySaid); $script:MemoryWaiting = $list.Count
        if (-not $list) { return }
        $rows = @($list | ForEach-Object { @{ name = "$($MemoryKinds["$($_.kind)"].name)"; text = $_.text; more = "$($_.text)`n(From $($_.from), $("$($_.at)" -replace 'T', ' '))" } })
        $k = Read-ListPage $page $rows @('Enter = keep it', 'E = change it, then keep', 'X = throw it away', 'Esc = decide later') 'EX' 7 'An agent wants these remembered. Nothing is kept until you say so. Read each one: it came from an AI, and maybe from a web page it read.'
        if ($k -eq 'Esc') { return }
        $x = $list[$page.at]; $gone = $k -eq 'X'
        try {
            if ($k -eq 'E' -or ($k -eq 'Enter' -and $x.bad)) {
                $page.shown = $null; $text = Read-Note 'Change it' $MemoryKinds["$($x.kind)"].ask $(if ($x.bad) { '' } else { $x.text })
                if ($text) { Add-Memory $x.kind $text; $gone = $true }
            } elseif ($k -eq 'Enter') { Add-Memory $x.kind $x.text; $gone = $true }
        } catch [KitBack] { } catch { Show-MemoryError $_.Exception.Message; $page.shown = $null }
        if ($gone) { $left = @(for ($i = 0; $i -lt $list.Count; $i++) { if ($i -ne $page.at) { $list[$i] } }); Write-Json $MemorySaid $left }
    }
}

# ---------------------------------------------------------------- the pages
function Show-MemoryError($text) { Show-Page 'Not saved'; Out-Wrapped $text $C.highlight; Wait-Key }
function Read-Note($title, $ask, $old) {
    # One line of text. With an old text, that is there to change.
    Show-Page $title
    Say-Line 'No passwords or keys: agents read these notes, and the file is not locked.' $C.dim
    Out-Raw "`r`n  $($C.highlight)$ask`r`n  $($C.accent)> $($C.white)"
    $answer = Read-Text -Start "$old"
    Out-Raw $C.text
    Get-CleanNote $answer
}
function New-Memory {
    Show-Page 'Remember something'
    $kinds = @($MemoryKinds.Keys)
    for ($i = 0; $i -lt $kinds.Count; $i++) { Out-Raw "  $($C.accent)$($i + 1)  $($C.white)$($MemoryKinds[$kinds[$i]].name.PadRight(14))$($C.dim)$($MemoryKinds[$kinds[$i]].about)$($C.text)`r`n" }
    $n = Get-Number (Ask 'What kind? A number, or Enter for 4') 4; $kind = $kinds[$(if ($n) { $n - 1 } else { 3 })]
    $start = ''
    if ($kind -eq 'project') {
        # The Workshop already knows your projects by name.
        $known = @(Get-Memories | Where-Object { $_.kind -eq 'project' } | ForEach-Object { $_.text })
        $all = @(Read-Json $ProjectFile | Where-Object { $p = $_; -not ($known | Where-Object { $_.StartsWith("$($p.name): ", [StringComparison]::OrdinalIgnoreCase) }) } | Select-Object -First 9)
        if ($all) {
            Show-Page 'Which project?'
            Say-Line 'From your Workshop, without a note yet:' $C.dim
            for ($i = 0; $i -lt $all.Count; $i++) { Out-Raw "  $($C.accent)$($i + 1)  $($C.white)$(Get-Cut $all[$i].name 60)$($C.text)`r`n" }
            $n = Get-Number (Ask 'A number, or Enter for another project') $all.Count
            if ($n) { $start = "$($all[$n - 1].name): " }
        }
    }
    $text = Read-Note $MemoryKinds[$kind].name $MemoryKinds[$kind].ask $start
    if (-not $text -or $text -eq $start.Trim()) { return }
    Add-Memory $kind $text
}
function Show-MemoryReaders {
    # Which agents may read it.
    $page = New-ListPage 'Who may read your memory'
    while ($true) {
        $all = @(Get-Agents); $on = @(Get-MemoryReaders)
        $rows = @(foreach ($a in $all) {
            $yes = $on -contains $a.id; $own = Test-OwnNoteFile $a
            @{ mark = $(if ($yes) { 'ON' } else { 'OFF' }); paint = $(if ($yes) { $C.green } else { $C.dim }); name = $a.name
               text = $(if ($own) { 'has an instruction file you wrote, so this cannot be added' } elseif (-not (Test-Agent $a)) { 'not on this stick yet' } else { '' })
               more = $(if ($yes) { "$($a.name) gets your notes each time you open it from the kit, and they are sent to the AI company behind it." } else { "$($a.name) does not see your memory. If you turn this on, your notes go to the AI company behind it each time you open it." }) + ' Private notes are never given.' }
        })
        $k = Read-ListPage $page $rows @('Enter = on or off', 'V = see exactly what they get', 'Esc = back') 'V' 4 'Off for everyone until you turn it on. An agent that may look through this whole PC could still open the files in KIT\data\memory by itself.'
        if ($k -eq 'Esc') { return }
        if ($k -eq 'V') {
            $view = New-ListPage 'What an agent gets'; $m = Get-MemoryText (Get-Level)
            $wide = [Math]::Max(20, [Math]::Min(92, [Console]::WindowWidth - 14))
            $lines = @(Get-Wrapped $m.text.Trim() $wide | ForEach-Object { @{ text = $_ } })
            while ((Read-ListPage $view $lines @('Up / Down = move', 'Esc = back') '' 1) -ne 'Esc') { }
            $page.shown = $null; continue
        }
        $id = $all[$page.at].id
        $Set.memoryFor = @(if ($on -contains $id) { $on | Where-Object { $_ -ne $id } } else { $on + $id }) -join ','
        Save-Settings
    }
}
function Show-Memory {
    try { Save-Suggestions 'an agent' } catch { }
    if ($script:MemoryWaiting) { Show-Suggestions }
    $page = New-ListPage 'AI memory'; $words = @()
    while ($true) {
        $all = @(Get-Memories)
        $list = @($all | Where-Object { $m = $_; -not ($words | Where-Object { "$($m.text) $($m.kind)".IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -lt 0 }) })
        $rows = @($list | ForEach-Object {
            $bad = Test-Secret $_.text
            @{ mark = $(if ($bad) { '!' } elseif ($_.private) { 'P' } else { '' }); paint = $(if ($bad) { $C.red } else { $C.highlight }); name = $MemoryKinds[$_.kind].name; text = $_.text
               more = "$($_.text)`n$(if ($_.when) { "($($_.when)) " })$(if ($bad) { "This looks like $bad. It is not given to any agent. Please forget it here, and keep it in your vault." } elseif ($_.private) { 'Private: not given to any agent.' })" }
        })
        if (-not $rows) { $rows = @(@{ name = $(if ($words) { 'Nothing found.' } else { 'Nothing here yet.' }); text = '' ; more = $(if (-not $words) { 'For example: what a project is for, "I like short answers", "We use Python 3.14", or why you chose something. Press A to add the first one.' }) }) }
        $names = @(Get-Agents | Where-Object { (Get-MemoryReaders) -contains $_.id } | ForEach-Object { $_.name }) -join ', '
        $foot = @('A = add'; if ($list) { 'Enter = change'; 'F = forget'; 'P = private or not' }; if ($all) { 'S = search' }; 'G = who may read it'
            if ($script:MemoryWaiting) { "N = $($script:MemoryWaiting) suggested" }; 'O = open the files'; $(if ($words) { 'Esc = show all' } else { 'Esc = back' }))
        $k = Read-ListPage $page $rows $foot 'AFPSGNO' 5 "$(if ($words) { "Search: $($words -join ' ')" } else { "$($all.Count) note$(if ($all.Count -ne 1) { 's' }), kept by the kit and not by one AI" }). May read it: $(if ($names) { $names } else { 'nobody yet, press G' })."
        $m = if ($list) { $list[$page.at] } else { $null }
        try {
            switch ($k) {
                'Esc' { if (-not $words) { return }; $words = @(); $page.at = 0 }
                'A' { $page.shown = $null; New-Memory; if (-not $all -and -not $Set.memoryFor -and @(Get-Memories)) { Show-MemoryReaders } }
                'Enter' {
                    if (-not $m) { continue }
                    $page.shown = $null; $text = Read-Note 'Change it' $MemoryKinds[$m.kind].ask $m.text
                    if (-not $text -or $text -ceq $m.text) { continue }
                    $why = Test-Secret $text; if ($why) { throw "That looks like $why, so it is not saved. Keep it in your vault (key 2) instead." }
                    Set-Memory $m (Format-Memory $text $m.private)
                }
                'F' { if ($m) { $page.shown = $null; Show-Page 'Forget'; Out-Wrapped $m.text; if ((Ask 'Forget this for good? Type yes') -eq 'yes') { Set-Memory $m '' } } }
                'P' { if ($m) { Set-Memory $m (Format-Memory $m.text (-not $m.private) $m.when) } }
                'S' { if ($all) { $page.shown = $null; Show-Page 'Search memory'; $words = @((Ask 'Search for? (Enter = show all)') -split '\s+' | Where-Object { $_ }); $page.at = 0 } }
                'G' { $page.shown = $null; Show-MemoryReaders }
                'N' { $page.shown = $null; Show-Suggestions }
                'O' { New-Item -ItemType Directory -Force $MemoryDir | Out-Null; Start-Process -FilePath explorer.exe -ArgumentList "`"$MemoryDir`"" }
            }
        } catch [KitBack] { } catch { Show-MemoryError $_.Exception.Message; $page.shown = $null }
    }
}

# ---------------------------------------------------------------- locker and backup
function Get-MemoryFiles { foreach ($f in @(Get-ChildItem -LiteralPath $MemoryDir -Filter '*.txt' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) + $MemoryInbox + $MemorySaid) { if (Test-Path -LiteralPath $f -PathType Leaf) { $f } } }
function Join-MemoryFile($from, $to) {
    # Coming back from the locker while there is a newer file: keeps the lines of both.
    if ($to -eq $MemorySaid) { $new = @(Read-Json $to); Write-Json $to (@(Read-Json $from | Where-Object { $x = $_; -not ($new | Where-Object { $_.text -eq $x.text }) }) + $new); return }
    $old = @([IO.File]::ReadAllLines($from)); Write-MemoryFile $to ($old + @([IO.File]::ReadAllLines($to) | Where-Object { $_.Trim() -and $old -cnotcontains $_ }))
}
