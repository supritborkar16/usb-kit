# The apps that PC backup knows, and everything else it can save. pcbackup.ps1 loads this file.
# To add an app, add one row to $PcbAppTable. It shows up by itself on a PC that has it.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# id     never change it: a backup finds its way back by it
# run    the names of its programs, for the warning when it is open. Leave it out if that does not matter
# info   what is saved and what is not, in plain words
# save   one line for each folder: 'name in the backup | place | folder | only these files | not these | peek'
#        place = a name from Get-PcbPlaces (Roaming and Local are the two AppData folders, Profile is the user folder). The same place on
#        the new Windows is where it goes back. A * in the folder stands for any name. "Only" does not go into subfolders.
#        peek = small files are read first, and left out when a password or key seems to be written in them. For settings, not for notes.
$PcbAppTable = @(
    @{ id = 'claude'; name = 'Claude app'; run = 'Claude'; info = 'Settings, skills, agents, memory, and the list of its Code and Cowork sessions. Chats on claude.ai are in your account. Not the sign-in.'
       save = 'Claude notes|Profile|.claude|CLAUDE.md,keybindings.json', 'Claude settings|Profile|.claude|settings.json,settings.local.json||peek', 'Claude skills|Profile|.claude\skills', 'Claude agents|Profile|.claude\agents', 'Claude commands|Profile|.claude\commands', 'Claude styles|Profile|.claude\output-styles',
              'Claude tasks|Profile|.claude\scheduled-tasks', 'Claude plugins|Profile|.claude\plugins|*.json||peek', 'Claude memory|Profile|.claude\projects\*\memory', 'Claude app settings|Roaming|Claude|claude_desktop_config.json||peek', 'Claude app sessions|Roaming|Claude\claude-code-sessions', 'Claude app work|Roaming|Claude\local-agent-mode-sessions',
              'Claude app settings|Local|Claude-Data\claude_*|claude_desktop_config.json||peek', 'Claude app sessions|Local|Claude-Data\claude_*\claude-code-sessions', 'Claude app work|Local|Claude-Data\claude_*\local-agent-mode-sessions' }
    @{ id = 'claudechats'; name = 'Claude Code chats'; run = 'Claude'; info = 'Every chat of Claude Code on this PC, in full. What was typed or shown in a chat is in it, also a password.'
       save = , 'Claude chats|Profile|.claude\projects' }
    @{ id = 'learnharness'; name = 'LearnHarness'; run = 'LearnHarness'; info = 'What you learned: chats, flashcards, notes and the knowledge graph. Not the ChatGPT sign-in: sign in again afterwards.'
       save = 'LearnHarness|Roaming|LearnHarness\data||settings.json', 'LearnHarness settings|Roaming|LearnHarness\data|settings.json||peek' }
    @{ id = 'openbot'; name = 'OpenBot'; run = 'OpenBot'; info = 'Your agents and shared files. Not its chats and keys, which are kept in one place with its sign-ins.'
       save = 'OpenBot agents|Profile|OpenBot\Agents', 'OpenBot shared|Profile|OpenBot\Shared' }
    @{ id = 'anki'; name = 'Anki'; run = 'anki'; info = 'Your cards, pictures and add-ons. Not its settings file, because the sync sign-in is in there: make a profile with the same name first.'
       save = , 'Anki|Roaming|Anki2||prefs21.db,logs,crash.log' }
    @{ id = 'vscode'; name = 'VS Code'; run = 'Code'; info = 'Settings, keys, tasks, snippets and profiles. The names of the extensions are in the list of apps.'
       save = 'Settings Code|Roaming|Code\User|settings.json,keybindings.json,tasks.json||peek', 'Settings Code snippets|Roaming|Code\User\snippets|||peek', 'Settings Code profiles|Roaming|Code\User\profiles|||peek', 'Settings Code - Insiders|Roaming|Code - Insiders\User|settings.json,keybindings.json,tasks.json||peek', 'Settings Code - Insiders snippets|Roaming|Code - Insiders\User\snippets|||peek' }
    @{ id = 'cursor'; name = 'Cursor'; run = 'Cursor'; info = 'Settings, keys, tasks and snippets.'
       save = 'Settings Cursor|Roaming|Cursor\User|settings.json,keybindings.json,tasks.json||peek', 'Settings Cursor snippets|Roaming|Cursor\User\snippets|||peek' }
    @{ id = 'vscodium'; name = 'VSCodium'; run = 'VSCodium'; info = 'Settings, keys, tasks and snippets.'
       save = 'Settings VSCodium|Roaming|VSCodium\User|settings.json,keybindings.json,tasks.json||peek', 'Settings VSCodium snippets|Roaming|VSCodium\User\snippets|||peek' }
    @{ id = 'sticky'; name = 'Sticky Notes'; run = 'Microsoft.Notes'; info = 'The notes of the Windows Sticky Notes app.'
       save = , 'Sticky Notes|Local|Packages\Microsoft.MicrosoftStickyNotes_8wekyb3d8bbwe\LocalState|plum.sqlite,plum.sqlite-wal,plum.sqlite-shm' }
    @{ id = 'notepad'; name = 'Notepad tabs'; run = 'Notepad'; info = 'Text in Windows Notepad that you never saved as a file.'
       save = , 'Notepad tabs|Local|Packages\Microsoft.WindowsNotepad_8wekyb3d8bbwe\LocalState\TabState' }
    @{ id = 'notepadpp'; name = 'Notepad++'; run = 'notepad++'; info = 'Settings, the open files and unsaved text.'
       save = 'Notepad++|Roaming|Notepad++|config.xml,shortcuts.xml,session.xml,stylers.xml,langs.xml,contextMenu.xml', 'Notepad++ unsaved|Roaming|Notepad++\backup' }
    @{ id = 'office'; name = 'Office extras'; run = 'WINWORD', 'OUTLOOK', 'EXCEL', 'POWERPNT'; info = 'Your templates, e-mail signatures and the words you added to the dictionary.'
       save = 'Office signatures|Roaming|Microsoft\Signatures', 'Office templates|Roaming|Microsoft\Templates', 'Office dictionary|Roaming|Microsoft\UProof' }
    @{ id = 'zotero'; name = 'Zotero'; run = 'zotero'; info = 'Your sources, notes and saved papers.'
       save = , 'Zotero|Profile|Zotero' }
    @{ id = 'powertoys'; name = 'PowerToys'; run = 'PowerToys'; info = 'Its settings and shortcuts.'
       save = , 'PowerToys|Local|Microsoft\PowerToys||Logs,Updates,*.log|peek' }
    @{ id = 'qbittorrent'; name = 'qBittorrent'; run = 'qbittorrent'; info = 'Settings and the list of torrents. Not the downloaded files.'
       save = 'qBittorrent|Roaming|qBittorrent|*.ini,categories.json,watched_folders.json||peek', 'qBittorrent list|Local|qBittorrent\BT_backup' }
    @{ id = 'minecraft'; name = 'Minecraft worlds'; run = 'javaw', 'Minecraft.Windows'; info = 'Worlds, screenshots and resource packs. Not the game and not the sign-in.'
       save = 'Minecraft worlds|Roaming|.minecraft\saves', 'Minecraft pictures|Roaming|.minecraft\screenshots', 'Minecraft packs|Roaming|.minecraft\resourcepacks', 'Minecraft options|Roaming|.minecraft|options.txt,servers.dat' }
)
$PcbNoteMarks = '.obsidian', '.logseq', 'logseq'      # a folder with one of these inside is a note folder
$PcbSignInApps = [ordered]@{ 'Telegram Desktop' = 'Telegram'; 'Bitwarden' = 'Bitwarden'; 'discord' = 'Discord'; 'WhatsApp' = 'WhatsApp'; 'Signal' = 'Signal'; 'Slack' = 'Slack'; 'Spotify' = 'Spotify'; 'Thunderbird' = 'Thunderbird'; 'GitHub CLI' = 'GitHub CLI'; 'FileZilla' = 'FileZilla'; 'zen' = 'Zen browser' }      # in Roaming, never copied whole, named in the summary
# Folders that "Data of other apps" does not touch: Windows itself, programs, caches, and apps that are mostly a sign-in.
$PcbNotOther = 'Microsoft', 'Mozilla', 'Opera Software', 'npm*', 'NVIDIA*', 'Docker*', 'keepassxc*', 'Bitwarden*', 'Proton*', '1Password*', 'LastPass*', 'Exodus*', 'Electrum*', 'Bitcoin*', 'Ethereum*', 'Ledger*', 'gcloud', 'gh', 'ngrok*', 'rclone', 'WinSCP*', 'MobaXterm', 'HeidiSQL', 'DBeaver*', 'Postman', 'Insomnia', 'Skype*', 'Teams*', 'Zoom', 'Claude*', 'com.cloudflare*', 'NuGet', 'pip', 'uv', 'Python'
$PcbNotDots = '.cache', '.claude*', '.codex', '.gemini', '.grok', '.copilot', '.vscode*', '.cursor', '.docker', '.aws', '.azure', '.gnupg', '.ssh', '.kube', '.local', '.npm', '.nuget', '.gradle', '.m2', '.cargo', '.rustup', '.conda', '.android', '.bun', '.deno', '.pyenv', '.nvm', '.ollama', '.lmstudio', '.dotnet', '.git'

# ---------------------------------------------------------------- the table in use
function Get-PcbId($name, $place) {
    # A name in the backup that always means the same folder, so files of two folders never get mixed.
    $sha = [Security.Cryptography.SHA256]::Create(); try { $h = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$($place.token)|$($place.rel)".ToLowerInvariant()))[0..2] | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
    "$(Get-TaskName $name) $h"
}
function New-PcbRoot($id, $token, $rel, $only, $not, [switch]$Peek, [switch]$Strict) { @{ id = $id; token = $token; rel = $rel; only = $only; not = $not; peek = [bool]$Peek; strict = [bool]$Strict } }
function Get-PcbAppRoots($app) {
    # The folders of one app that are on this PC.
    foreach ($line in $app.save) {
        $id, $token, $rel, $only, $not, $peek = @($line -split '\|') + @('', '', ''); $home1 = (Get-PcbPlaces)[$token]; if (-not $home1) { continue }
        $found = @(@{ rel = ''; more = '' })
        foreach ($step in $rel -split '\\') {
            $found = @(foreach ($f in $found) {
                if ($step -notlike '*`**') { @{ rel = "$($f.rel)\$step".TrimStart('\'); more = $f.more } }
                else { foreach ($d in @(Get-ChildItem -LiteralPath (Join-Path $home1 $f.rel) -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like $step })) { @{ rel = "$($f.rel)\$($d.Name)".TrimStart('\'); more = "$($f.more) $($d.Name)" } } }
            })
        }
        foreach ($f in $found) { if ([IO.Directory]::Exists((Join-Path $home1 $f.rel))) { New-PcbRoot "$id$($f.more)" $token $f.rel $(if ($only) { $only -split ',' }) $(if ($not) { $not -split ',' }) -Peek:("$peek" -like 'peek*') } }
    }
}
function Get-PcbOpenApps($ids) {
    # Which of these apps are running now. Looks at names of programs only.
    foreach ($a in $PcbAppTable) { if ($a.id -in $ids -and $a.run -and @(Get-Process -Name $a.run -ErrorAction SilentlyContinue).Count) { $a.name } }
}
function Start-PcbNotes {
    # Obsidian and Logseq keep notes anywhere, so the usual places are looked through once, on another thread.
    if ($script:PcbNotes) { return }
    $w = Get-PcbPlaces
    $script:PcbNotes = New-Object KitPcMarks ([string[]]@($w.Documents, $w.Desktop, $w.OneDrive, $w.Profile | Where-Object { $_ })), ([string[]]$PcbNoteMarks), 4
}

# ---------------------------------------------------------------- what can be saved
function Get-PcbList($cfg) {
    # In the order of looking: small things first, study folders next, heavy folders last.
    $places = Get-PcbPlaces; $root = ${function:New-PcbRoot}
    @{ id = 'apps'; name = 'List of your apps'; rank = 0; on = $true; roots = @(); info = 'Names and versions, and a list that Windows can use to install most of them again. The apps themselves are not copied.' }
    $set = @(
        & $root 'Settings Git' 'Profile' '' @('.gitconfig', '.gitignore_global', '.bashrc', '.bash_profile', '.bash_aliases', '.vimrc', '.minttyrc', '.editorconfig') $null -Peek
        & $root 'Settings SSH' 'Profile' '.ssh' @('config', 'known_hosts', '*.pub') $null -Peek
        foreach ($p in 'WindowsPowerShell', 'PowerShell') { & $root "Settings $p" 'Documents' $p @('*profile.ps1') $null -Peek }
        & $root 'Settings Terminal' 'Local' 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState' @('settings.json') $null -Peek
        foreach ($b in @('Chrome', 'Local', 'Google\Chrome\User Data'), @('Edge', 'Local', 'Microsoft\Edge\User Data'), @('Brave', 'Local', 'BraveSoftware\Brave-Browser\User Data'), @('Vivaldi', 'Local', 'Vivaldi\User Data')) {
            $dir = Join-Path $places[$b[1]] $b[2]
            foreach ($d in @(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(Default|Profile \d+)$' })) { & $root "Bookmarks $($b[0]) $($d.Name)" $b[1] "$($b[2])\$($d.Name)" @('Bookmarks', 'AccountBookmarks') $null }
        }
        & $root 'Bookmarks Opera' 'Roaming' 'Opera Software\Opera Stable\Default' @('Bookmarks') $null
        foreach ($b in @('Firefox', 'Mozilla\Firefox\Profiles'), @('Zen', 'zen\Profiles')) { foreach ($d in @(Get-ChildItem -LiteralPath (Join-Path $places.Roaming $b[1]) -Directory -ErrorAction SilentlyContinue)) { & $root "Bookmarks $($b[0]) $($d.Name)" 'Roaming' "$($b[1])\$($d.Name)\bookmarkbackups" $null $null } }
    )
    @{ id = 'settings'; name = 'Settings and bookmarks'; rank = 0; on = $true; roots = $set; info = 'Git, the terminal, PowerShell, and the bookmarks of your browsers. No passwords and no sign-ins.' }
    foreach ($a in $PcbAppTable) { $r = @(Get-PcbAppRoots $a); if ($r.Count) { @{ id = $a.id; name = $a.name; rank = 0; on = $true; app = $true; roots = $r; info = $a.info } } }
    if ($script:PcbNotes.Done -and $script:PcbNotes.Found.Count) {
        $all = @($script:PcbNotes.Found | Sort-Object); $names = @($all | ForEach-Object { Split-Path -Leaf $_ })
        @{ id = 'notes'; name = "Notes: $($names -join ', ')"; rank = 0; on = $true; notes = $true; roots = @($all | ForEach-Object { $p = ConvertTo-PcbPlace $_; & $root (Get-PcbId "Notes $(Split-Path -Leaf $_)" $p) $p.token $p.rel $null $null }); info = "Note folders of Obsidian or Logseq: $($all -join '; ')" }
    }
    foreach ($f in @($cfg.folders)) {
        $name = if ($f.name) { $f.name } else { $f.id }
        $r = if ($f.file) { $p = ConvertTo-PcbPlace (Split-Path -Parent $f.path); & $root $f.id $p.token $p.rel @(Split-Path -Leaf $f.path) $null } else { $p = ConvertTo-PcbPlace $f.path; & $root $f.id $p.token $p.rel $null $null }
        @{ id = $f.id; name = $name; rank = 1; on = $true; roots = @($r); info = "$($f.path)   You added this. X takes it off the list."; must = $true; own = $true }
    }
    foreach ($k in 'Desktop', 'Documents') { @{ id = $k.ToLower(); name = $k; rank = 1; on = $true; roots = @(& $root $k $k '' $null $null); info = $places[$k]; must = $true } }
    # Folders you made yourself next to Documents. Without this row nobody would notice that they are missing.
    $not = @('AppData', '.*', 'OneDrive*', 'Application Data', 'Cookies', 'Local Settings', 'My Documents', 'NetHood', 'PrintHood', 'Recent', 'SendTo', 'Start Menu', 'Templates', 'Searches', 'Links', 'MicrosoftEdgeBackups', 'IntelGraphicsProfiles')
    $known = @($places.Keys | Where-Object { $_ -ne 'Profile' -and "$($places[$_])" -and (Split-Path $places[$_]) -eq $places.Profile } | ForEach-Object { Split-Path -Leaf $places[$_] })
    $here = @(Get-ChildItem -LiteralPath $places.Profile -Force -ErrorAction SilentlyContinue | Where-Object { $n = $_.Name; $known -contains $n -or @($not | Where-Object { $n -like $_ }).Count } | ForEach-Object { $_.Name })
    @{ id = 'other'; name = 'Other folders of yours'; rank = 1; on = $true; roots = @(& $root 'Other' 'Profile' '' $null ([string[]]$here)); info = "Everything else in $($places.Profile), except hidden folders whose name starts with a dot, and AppData." }
    @{ id = 'pictures'; name = 'Pictures'; rank = 2; on = $true; roots = @(& $root 'Pictures' 'Pictures' '' $null $null); info = $places.Pictures }
    @{ id = 'downloads'; name = 'Downloads'; rank = 2; on = $true; roots = @(& $root 'Downloads' 'Downloads' '' $null $null); info = $places.Downloads }
    @{ id = 'music'; name = 'Music'; rank = 2; on = $false; roots = @(& $root 'Music' 'Music' '' $null $null); info = $places.Music }
    @{ id = 'videos'; name = 'Videos'; rank = 2; on = $false; roots = @(& $root 'Videos' 'Videos' '' $null $null); info = $places.Videos }
    if ([IO.Directory]::Exists($places.OneDrive)) {
        $inside = @($places.Keys | Where-Object { $_ -ne 'OneDrive' -and "$($places[$_])" -and (Split-Path $places[$_]) -eq $places.OneDrive } | ForEach-Object { Split-Path -Leaf $places[$_] })
        @{ id = 'onedrive'; name = 'OneDrive'; rank = 2; on = $false; roots = @(& $root 'OneDrive' 'OneDrive' '' $null ([string[]]$inside)); info = "$($places.OneDrive)   Already safe online if OneDrive says it is up to date. Files that are only online are not copied." }
    }
    $mine = @($PcbAppTable | ForEach-Object { $_.save } | Where-Object { $_ -match '^[^|]*\|Roaming\|' } | ForEach-Object { ($_ -split '\|')[2].Split('\')[0] } | Select-Object -Unique)
    $more = @(& $root 'Other apps' 'Roaming' '' $null ([string[]]@($mine + $PcbNotOther + @($PcbSignInApps.Keys))) -Peek -Strict
        if ([IO.Directory]::Exists("$($places.Profile)\AppData\LocalLow")) { & $root 'Other apps LocalLow' 'Profile' 'AppData\LocalLow' $null @('Microsoft', 'Adobe', 'Sun', 'NVIDIA*') -Peek -Strict }
        foreach ($d in @(Get-ChildItem -LiteralPath $places.Profile -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $n = $_.Name; $n -like '.*' -and -not @($PcbNotDots | Where-Object { $n -like $_ }).Count })) { & $root "Other apps $($d.Name)" 'Profile' $d.Name $null $null -Peek -Strict })
    @{ id = 'otherapps'; name = 'Data of other apps'; rank = 2; on = $false; roots = $more; info = 'Settings and saves of apps without a row of their own. All that looks like a sign-in, a cache or a browser is left out. An app the kit does not know can still hide a sign-in somewhere.' }
}
function New-PcbPart($p) {
    $x = New-Object KitPcPart -Property @{ Id = $p.id; Name = $p.name }
    foreach ($r in $p.roots) {
        $path = if ($r.token) { (Get-PcbPlaces)[$r.token] } else { $r.rel }; if ($r.token -and $r.rel) { $path = Join-Path $path $r.rel }
        if (-not $path) { continue }
        $x.Roots.Add((New-Object KitPcRoot -Property @{ Id = $r.id; Path = $path; Only = $r.only; Not = $r.not; Must = [bool]$p.must; Peek = $r.peek; Strict = [bool]$r.strict }))
    }
    $x
}
function Start-PcbScan($p, $avoid, $old, $fat) { if ($p.scan) { $p.scan.Cancel = $true }; $p.scan = New-PcbPart $p; [KitPc]::StartScan($p.scan, [string[]]$avoid, "$(if ($old) { $old } else { 'C:\no backup yet' })", [bool]$fat) }
function Get-PcbSecrets {
    # Known places of passwords and sign-ins that exist here. They are named in the summary, so you can save them another way.
    $w = Get-PcbPlaces
    $ssh = @(Get-ChildItem -LiteralPath (Join-Path $w.Profile '.ssh') -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^(config|known_hosts.*|authorized_keys)$|\.pub$' })
    if ($ssh) { "SSH private keys ($(($ssh | ForEach-Object { $_.Name }) -join ', ')): copy them into your vault, or make new ones afterwards" }
    foreach ($b in @('Chrome', "$($w.Local)\Google\Chrome\User Data"), @('Edge', "$($w.Local)\Microsoft\Edge\User Data"), @('Brave', "$($w.Local)\BraveSoftware\Brave-Browser\User Data"), @('Firefox', "$($w.Roaming)\Mozilla\Firefox\Profiles"), @('Zen', "$($w.Roaming)\zen\Profiles")) {
        if (Test-Path -LiteralPath $b[1]) { "Passwords saved in $($b[0]): turn on its sync, or export them and put them in your vault" }
    }
    foreach ($a in @('Claude Code', '.claude\.credentials.json'), @('Codex', '.codex\auth.json'), @('OpenCode', '.local\share\opencode'), @('Gemini', '.gemini'), @('Grok', '.grok'), @('LearnHarness (ChatGPT)', 'AppData\Roaming\LearnHarness\chatgpt-credentials.json')) { if (Test-Path -LiteralPath (Join-Path $w.Profile $a[1])) { "The sign-in of $($a[0]): sign in again afterwards" } }
    $in = @($PcbSignInApps.Keys | Where-Object { Test-Path -LiteralPath (Join-Path $w.Roaming $_) } | ForEach-Object { $PcbSignInApps[$_] })
    if ($in) { "The sign-ins and data of $($in -join ', '): sign in again afterwards" }
    if (Test-Path -LiteralPath (Join-Path $w.Profile '.git-credentials')) { 'Git passwords (.git-credentials): sign in again afterwards' }
    'Wi-Fi passwords, and passwords kept by Windows itself: write down the ones you need'
    'Data of apps in AppData\Local, and of apps without a row of their own unless "Data of other apps" was ticked'
}
