# Plugins: small programs in KIT\plugins that add something to the kit. menu.ps1 loads this file, before palette.ps1.
# A plugin is a folder with plugin.json and one script. A pack is a folder with pack.json and plugins in it.
# A plugin can do anything you can do. The list, the ticks and the check for changes help you decide. They do not hold it back.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PluginDir   = Join-Path $Kit 'plugins'
$PluginFile  = Join-Path $Data 'plugins.json'       # which ones are on, and the fingerprint they had when you said yes
$PluginData  = Join-Path $Data 'plugins'            # each plugin keeps its own files here, never beside its script
$PluginShare = Join-Path $PluginDir '_shared'
$PluginMost  = @{ files = 200; bytes = 50MB }

# ---------------------------------------------------------------- reading them
function Get-PluginFiles($dir) {
    # Every file of a plugin, without following links out of its folder.
    $todo = New-Object Collections.Generic.Queue[string]; $todo.Enqueue($dir); $n = 0
    while ($todo.Count) {
        foreach ($x in (New-Object IO.DirectoryInfo $todo.Dequeue()).GetFileSystemInfos()) {
            if ($x.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'It has a link to another place in it.' }
            if ($x -is [IO.DirectoryInfo]) { $todo.Enqueue($x.FullName) } else { $x; if (++$n -gt $PluginMost.files) { throw "It has more than $($PluginMost.files) files." } }
        }
    }
}
function Get-PluginPrint($dir) {
    # One fingerprint for the whole folder: names and contents. A new, changed or missing file changes it.
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $lines = @(Get-PluginFiles $dir | Sort-Object FullName | ForEach-Object {
            $s = [IO.File]::OpenRead($_.FullName); try { "$($_.FullName.Substring($dir.Length).ToLowerInvariant())=$([BitConverter]::ToString($sha.ComputeHash($s)))" } finally { $s.Dispose() }
        })
        [BitConverter]::ToString($sha.ComputeHash($Utf8.GetBytes($lines -join "`n"))) -replace '-', ''
    } finally { $sha.Dispose() }
}
function Read-Plugin($dir, $pack) {
    # One plugin with a plain reason in .problem when it cannot be used.
    $id = $dir.Substring($PluginDir.Length + 1); $j = $null
    $p = @{ id = $id; dir = $dir; pack = $pack; name = (Split-Path -Leaf $dir); about = ''; author = 'not said'; version = ''; does = @(); online = $false; words = ''; script = ''; problem = '' }
    try { $j = [IO.File]::ReadAllText((Join-Path $dir 'plugin.json')) | ConvertFrom-Json } catch { $p.problem = 'plugin.json is broken: check commas and quotes'; return $p }
    foreach ($k in @{ name = 26; about = 60; author = 30; version = 10; words = 200 }.GetEnumerator()) { if ($j.($k.Key) -is [string] -and $j.($k.Key).Trim()) { $p[$k.Key] = Get-Cut $j.($k.Key).Trim() $k.Value } }
    $p.does = @($j.does | Where-Object { $_ -is [string] } | Select-Object -First 6 | ForEach-Object { Get-Cut $_ 90 })
    $p.online = $j.online -eq $true
    $s = "$($j.script)"
    if ($s -notmatch '^[\w][\w .-]*\.(ps1|py)$') { $p.problem = '"script" in plugin.json must be a .ps1 or .py file in the same folder' }
    elseif (-not (Test-Path -LiteralPath (Join-Path $dir $s) -PathType Leaf)) { $p.problem = "$s is missing" }
    else { $p.script = Join-Path $dir $s }
    $p
}
function Get-Plugins {
    # Loose ones first, then pack by pack. Folders that start with _ are not plugins.
    $dirs = @(Get-ChildItem -LiteralPath $PluginDir -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '_*' } | Sort-Object Name)
    foreach ($d in $dirs) { if (Test-Path -LiteralPath (Join-Path $d.FullName 'plugin.json')) { Read-Plugin $d.FullName '' } }
    foreach ($d in $dirs) {
        $file = Join-Path $d.FullName 'pack.json'
        if ((Test-Path -LiteralPath (Join-Path $d.FullName 'plugin.json')) -or -not (Test-Path -LiteralPath $file)) { continue }
        $name = $d.Name; try { $j = [IO.File]::ReadAllText($file) | ConvertFrom-Json; if ($j.name -is [string]) { $name = Get-Cut $j.name 30 } } catch { }
        foreach ($s in @(Get-ChildItem -LiteralPath $d.FullName -Directory | Sort-Object Name)) { if (Test-Path -LiteralPath (Join-Path $s.FullName 'plugin.json')) { Read-Plugin $s.FullName $name } }
    }
}
function Get-PluginState($p) {
    # on, off, new (never turned on), changed (different from when you said yes), or broken.
    if ($p.problem) { return 'broken' }
    $s = @(Read-Json $PluginFile | Where-Object { $_.id -eq $p.id })[0]
    if (-not $s) { return 'new' }
    if (-not $s.on -and $s.why -ne 'changed') { return 'off' }
    try { $now = Get-PluginPrint $p.dir } catch { $p.problem = $_.Exception.Message; return 'broken' }
    if ($s.on -and $now -eq $s.print) { return 'on' }
    # Turned off for good, so putting the old file back does not turn it on again without you.
    if ($s.on) { Save-PluginState $p.id $false 'changed' }
    'changed'
}
function Save-PluginState($id, [bool]$on, $why = '', $print = '') {
    $list = @(Read-Json $PluginFile | Where-Object { $_.id -ne $id })
    Write-Json $PluginFile ($list + [pscustomobject]@{ id = $id; on = $on; why = $why; print = $print; at = [DateTime]::Now.ToString('s') })
}
function Get-PluginActions {
    # For the command palette and voice commands. One that is off opens its page, and is never run from there.
    $saved = @{}; foreach ($s in @(Read-Json $PluginFile)) { if ($s.on) { $saved["$($s.id)"] = 1 } }
    foreach ($p in @(Get-Plugins)) {
        if ($p.problem) { continue }
        $on = [bool]$saved[$p.id]
        @{ id = $p.id; name = $p.name; info = $(if ($on) { $p.about } else { 'Off. Enter shows what it does' }); words = "$($p.words)|plugin"; run = { Open-Plugin $args[0] }; arg = $p }
    }
}

# ---------------------------------------------------------------- a quick look at the code
# Words in a script that are worth knowing about before you say yes. Finding nothing proves nothing: code can hide what it does.
$PluginSigns = [ordered]@{
    'uses the internet' = 'Invoke-WebRequest|Invoke-RestMethod|\bi[wr][rm]\b|\bcurl\b|\bwget\b|Net\.WebClient|HttpClient|Net\.Sockets|Start-BitsTransfer|\burllib\b|\bhttp\.client\b|\bsocket\b|\bsmtplib\b|\bftplib\b|\brequests\b'
    'deletes files or folders' = 'Remove-Item|\b(rm|del|rmdir|erase)\s|\.Delete\(|os\.(remove|unlink|rmdir|removedirs)|shutil\.rmtree|\.unlink\(|Clear-Content'
    'moves or renames files' = 'Move-Item|Rename-Item|\.Move(To)?\(|os\.(rename|replace)|shutil\.move'
    'starts other programs' = 'Start-Process|Invoke-Item|Diagnostics\.Process|\bcmd(\.exe)?\s*/c|\bsubprocess\b|os\.(system|startfile|popen|exec|spawn)|WScript\.Shell'
    'changes Windows settings' = 'HKCU:|HKLM:|\breg(\.exe)?\s+add|\bwinreg\b|Set-ItemProperty|schtasks|Register-ScheduledTask|New-Service'
    'reads the clipboard or keys' = 'Clipboard|GetAsyncKeyState|SetWindowsHookEx'
    'touches your vault, logins or browser' = '\.kdbx|credentials|\bvault\b|FirefoxPortable|cookies\.sqlite|logins\.json|auth\.json'
    'runs code that is hidden or made up on the spot' = 'Invoke-Expression|\biex\b|FromBase64String|-enc(odedcommand)?\s|\bexec\(|\beval\(|(?<![\w.])compile\(|b64decode|\bmarshal\b|__import__|Add-Type\s+(?!-A)|DllImport|\bctypes\b|Reflection\.Assembly'
}
function Get-PluginLook($p) {
    $found = @{}; $other = @()
    foreach ($f in @(Get-PluginFiles $p.dir)) {
        if ($f.Extension -match '^\.(exe|dll|pyd|com|scr|msi|bat|cmd|vbs|js|jar|lnk)$') { $other += $f.Name; continue }
        if ($f.Extension -notmatch '^\.(ps1|psm1|py|pyw)$' -or $f.Length -gt 2MB) { continue }
        # Comments are left out, so a note about deleting is not taken for deleting.
        $text = [IO.File]::ReadAllText($f.FullName) -replace '(?m)^\s*#.*$', ''
        foreach ($k in $PluginSigns.Keys) { if ($text -match $PluginSigns[$k]) { $found[$k] = 1 } }
    }
    @{ signs = @($PluginSigns.Keys | Where-Object { $found[$_] }); programs = $other }
}

# ---------------------------------------------------------------- one plugin
function Show-Code($p) {
    # In Notepad, which only shows text. Never opened by double-click, because that could run it.
    foreach ($f in @(Get-PluginFiles $p.dir | Where-Object { $_.Extension -match '^\.(ps1|psm1|py|pyw|json|txt|md)$' } | Select-Object -First 5)) { Start-Process -FilePath notepad.exe -ArgumentList "`"$($f.FullName)`"" }
}
function Open-Plugin($p) { if ((Get-PluginState $p) -eq 'on') { Start-Plugin $p } else { Show-OnePlugin $p } }

function Show-OnePlugin($p) {
    # What it says it does, what a look at the code finds, and then the question. True when it is on afterwards.
    while ($true) {
        $state = Get-PluginState $p
        Show-Page $p.name
        if ($state -eq 'broken') { Say-Line 'This plugin cannot be used.' $C.red; Out-Wrapped $p.problem; Say-Line $p.dir $C.dim; Wait-Key; return $false }
        Out-Wrapped $p.about $C.white
        Out-Wrapped "By $($p.author)$(if ($p.version) { ", version $($p.version)" })$(if ($p.pack) { ", from $($p.pack)" }). The kit cannot check who really made it." $C.dim
        if ($state -eq 'changed') { Say-Line; Out-Wrapped 'Its files changed since you turned it on, so it was turned off. If you did not change or update it, do not turn it on.' $C.red }
        $print = Get-PluginPrint $p.dir; $look = Get-PluginLook $p; $files = @(Get-PluginFiles $p.dir)
        Say-Line
        Say-Line 'It says it' $C.dim
        if ($p.does) { foreach ($d in $p.does) { Out-Wrapped $d $C.text '  ' } } else { Say-Line '  nothing. Its maker did not write what it does.' $C.highlight }
        Say-Line "  $(if ($p.online) { 'uses the internet' } else { 'works offline' })"
        Say-Line 'A quick look at the code finds that it' $C.dim
        if ($look.signs) { foreach ($s in $look.signs) { Say-Line "  $s" $(if ($s -eq 'uses the internet' -and -not $p.online) { $C.red } else { $C.highlight }) } } else { Out-Wrapped 'has none of the things I look for. That is no proof: code can hide what it does.' $C.text '  ' }
        if ($look.programs) { Out-Wrapped "It also brings programs I cannot look into: $(($look.programs | Select-Object -First 5) -join ', ')" $C.red '  ' }
        Say-Line "Runs $(Split-Path -Leaf $p.script), $($files.Count) file$(if ($files.Count -ne 1) { 's' }) in KIT\plugins\$($p.id)" $C.dim
        if ($state -eq 'on') {
            $k = Ask 'It is on.   Enter = run it     O = turn it off     V = see the code     Esc = back'
            if ($k -eq 'o') { Save-PluginState $p.id $false; return $false }
            if ($k -eq '') { Start-Plugin $p; return $true }
        } else {
            Say-Line
            Out-Wrapped 'A plugin is a program. Once it is on, it can do anything you can do on this PC, whatever it says here. Turning it on is a choice, not protection.' $C.highlight
            $k = Ask 'Type yes to turn it on     V = see the code     Esc = leave it off'
            if ($k -eq 'yes') {
                # The files you were shown are the ones that count, not what is there a minute later.
                if ((Get-PluginPrint $p.dir) -ne $print) { Say-Line 'Its files changed while you were reading. Look again.' $C.red; Wait-Key; continue }
                Save-PluginState $p.id $true '' $print
                Say-Line "$($p.name) is on. You find it here and with Ctrl + Space." $C.green
                if ((Ask 'Enter = run it now     Esc = back') -eq '') { Start-Plugin $p }
                return $true
            }
        }
        if ($k -eq 'v') { Show-Code $p } elseif ($k -in '0', '') { return $state -eq 'on' }
    }
}

function Start-Plugin($p) {
    # Checked again right before it starts. It runs as its own program in this window, with its own folder for data.
    if ((Get-PluginState $p) -ne 'on') { [void](Show-OnePlugin $p); return }
    $py = $p.script -like '*.py'
    if ($py -and -not (Test-App 'Python')) { return }
    $data = Join-Path $PluginData ($p.id -replace '[\\/]', '-')
    New-Item -ItemType Directory -Force $data | Out-Null
    $new = @{ KIT_TOOLS = $PSScriptRoot; KIT_DIR = $Kit; KIT_DRIVE = $Drive; KIT_PLUGIN = $p.dir; KIT_DATA = $data; KIT_NAME = $p.name; KIT_BLACK = "$(if ($script:T.whole) { "48;2;$($script:T.ground -join ';')" } elseif ($Set.transparent) { 49 } else { '48;2;0;0;0' })"
        KIT_COLOURS = (@('accent', 'text', 'dim', 'highlight') + $(if ($script:T.whole) { 'white', 'red', 'green' }) | ForEach-Object { $script:T.rgb[$_] -join ';' }) -join '|' }
    $old = @{}; foreach ($k in $new.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $new[$k]) }
    Stop-Voice; Clear-All
    $script:Row0 = 0; $script:Col0 = 0
    Push-Location -LiteralPath $data
    try {
        if ($py) { & $Apps['Python'] -B -X utf8 $p.script } else { & "$PSHOME\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File $p.script }
        $code = $LASTEXITCODE
    } finally { Pop-Location; foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) } }
    Out-Raw "$($C.black)$($C.text)$E[?25h"
    if ($code -eq 100) { return }      # Esc in the plugin
    if ($code) { Say-Line; Say-Line "$($p.name) stopped with error code $code. Any message is shown above." $C.red }
    Wait-Key
}

# ---------------------------------------------------------------- adding, sharing and removing
function Get-ZipProblem($zip) {
    # Why this zip file is not opened, or nothing. Read before anything is unpacked.
    $bytes = 0; $n = 0
    foreach ($e in $zip.Entries) {
        $name = $e.FullName.Replace('\', '/')
        if ($name.StartsWith('/') -or $name -match '(^|/)\.\.(/|$)|:|[\x00-\x1f<>"|?*]' -or $name -match '(^|/)(con|prn|aux|nul|com\d|lpt\d)(\.[^/]*)?(/|$)' -or $name -match '[ .](/|$)') { return "It holds a file with an unsafe name: $(Get-Cut $name 60)" }
        if (++$n -gt $PluginMost.files + 50) { return "It holds more than $($PluginMost.files) files." }
        $bytes += $e.Length; if ($bytes -gt $PluginMost.bytes) { return 'It is larger than 50 MB when unpacked.' }
    }
}
function Expand-Plugin($file) {
    # Unpacks into a temporary folder and returns the plugin or pack folder in it. Nothing in it is run.
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $dir = Join-Path $Tmp "plugin-$([Guid]::NewGuid().ToString('N').Substring(0, 8))"
    try { $zip = [IO.Compression.ZipFile]::OpenRead($file) } catch { throw 'That is not a zip file I can open.' }
    try {
        $no = Get-ZipProblem $zip; if ($no) { throw "Not added. $no" }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $left = [long]$PluginMost.bytes
        foreach ($e in $zip.Entries) {
            if ($e.FullName -match '[\\/]$') { continue }
            $to = [IO.Path]::GetFullPath((Join-Path $dir $e.FullName))
            if (-not $to.StartsWith("$dir\", [StringComparison]::OrdinalIgnoreCase)) { throw 'Not added. A file in it wants to go somewhere else.' }
            New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
            # Counted while unpacking, because a zip file can lie about its sizes.
            $in = $e.Open(); $out = [IO.File]::Create($to)
            try { $b = New-Object byte[] 65536; while (($n = $in.Read($b, 0, $b.Length)) -gt 0) { $left -= $n; if ($left -lt 0) { throw 'Not added. It is larger than 50 MB when unpacked.' }; $out.Write($b, 0, $n) } } finally { $out.Dispose(); $in.Dispose() }
        }
    } finally { $zip.Dispose() }
    # Many zip files hold one folder with everything in it.
    foreach ($d in @($dir) + @(Get-ChildItem -LiteralPath $dir -Directory | ForEach-Object { $_.FullName })) { foreach ($f in 'plugin.json', 'pack.json') { if (Test-Path -LiteralPath (Join-Path $d $f)) { return $d } } }
    throw 'Not added. There is no plugin.json or pack.json in it.'
}
function Add-Plugin {
    # Returns the ids of what was added.
    Show-Page 'Add a plugin'
    Say-Line 'From a zip file on this PC or stick. It is unpacked, not run. It stays off until you turn it on.'
    Say-Line 'Only add plugins from people you trust, the same as any program.' $C.highlight
    $file = (Ask 'Drag the zip file here and press Enter. Enter alone = pick it from a window. Esc = back').TrimStart('&').Trim().Trim('"', "'")
    if ($file -eq '0') { return }
    if (-not $file) {
        Add-Type -AssemblyName System.Windows.Forms
        $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
        $dialog = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Choose a plugin'; Filter = 'Plugin in a zip file|*.zip' }
        try { if ($dialog.ShowDialog($owner) -ne 'OK') { return }; $file = $dialog.FileName } finally { $dialog.Dispose(); $owner.Dispose() }
    }
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "I could not find that file: $file" }
    $from = $null
    try {
        $from = Expand-Plugin $file
        $id = Get-Slug $(if ((Split-Path $from) -eq $Tmp) { [IO.Path]::GetFileNameWithoutExtension($file) } else { Split-Path -Leaf $from })
        $to = Join-Path $PluginDir $id
        if (Test-Path -LiteralPath $to) {
            if ((Ask "You already have `"$id`". Type yes to replace it. The old one is kept in KIT\data\plugins\old") -ne 'yes') { return }
            Remove-Plugin $to
        }
        New-Item -ItemType Directory -Force $PluginDir | Out-Null
        Copy-Item -LiteralPath $from $to -Recurse       # copied, not moved: the zip may be on another drive
        @(Get-Plugins | Where-Object { $_.id -eq $id -or $_.id -like "$id\*" })
    } finally { Get-ChildItem -LiteralPath $Tmp -Directory -Filter 'plugin-*' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
}
function Remove-Plugin($dir) {
    # Put aside, not deleted, and forgotten, so it asks again if it ever comes back.
    $id = $dir.Substring($PluginDir.Length + 1); $old = Join-Path $PluginData "old\$($id -replace '[\\/]', '-')-$([DateTime]::Now.ToString('yyyyMMdd-HHmmss'))"
    New-Item -ItemType Directory -Force (Split-Path $old) | Out-Null
    [IO.Directory]::Move($dir, $old)
    Write-Json $PluginFile @(Read-Json $PluginFile | Where-Object { $_.id -ne $id -and "$($_.id)" -notlike "$id\*" })
}
function Export-Plugin($p) {
    # A plugin, or the whole pack it is in, as one zip file. Your own data and settings for it are not in there.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $dir = $p.dir
    if ($p.pack) { Show-Page 'Share'; if ((Ask "Enter = the whole $($p.pack)     1 = only $($p.name)     Esc = back") -ne '1') { $dir = Split-Path $p.dir } }
    New-Item -ItemType Directory -Force $PluginShare | Out-Null
    $file = Join-Path $PluginShare "$(Split-Path -Leaf $dir).zip"
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    [IO.Compression.ZipFile]::CreateFromDirectory($dir, $file, 'Optimal', $true)
    $file
}

# ---------------------------------------------------------------- the page
function Show-Plugins {
    $at = 0; $load = $true; $size = ''; $note = ''
    while ($true) {
        if ($load) { $all = @(Get-Plugins); foreach ($p in $all) { $p.state = Get-PluginState $p }; $at = [Math]::Max(0, [Math]::Min($at, $all.Count - 1)); $load = $false; $size = '' }
        if ($size -ne (Get-Size)) {
            $size = Get-Size; Show-Page 'Plugins'; $w = [Math]::Max(30, [Math]::Min(112, [Console]::WindowWidth - 5))
            Out-Wrapped 'Small programs that add something to the kit. One that is on can do anything you can do on this PC.' $C.dim
            $top = [Console]::CursorTop + 2
        }
        # Pack names are lines of their own, so work out the lines first and keep the chosen one in view.
        $lines = New-Object Collections.Generic.List[object]; $pack = ''
        for ($i = 0; $i -lt $all.Count; $i++) { if ($all[$i].pack -ne $pack) { $pack = $all[$i].pack; $lines.Add(@{ head = $pack }) }; if ($i -eq $at) { $here = $lines.Count }; $lines.Add(@{ i = $i }) }
        $room = [Math]::Max(1, [Console]::WindowHeight - $top - 7); $first = if ($all) { [Math]::Max(0, [Math]::Min($here - [int]($room / 2), $lines.Count - $room)) } else { 0 }
        $out = "$E[?25l"; $r = $top
        if (-not $all) { $out += "$E[$r;3H$($C.text)No plugins yet. Press A to add one from a zip file.$E[K"; $r++ }
        for ($n = $first; $n -lt [Math]::Min($lines.Count, $first + $room); $n++) {
            $x = $lines[$n]
            if ($x.head) { $out += "$E[$r;3H$($C.dim)$(Get-Cut $x.head $w)$E[K"; $r++; continue }
            $p = $all[$x.i]; $on = $x.i -eq $at
            $mark, $paint = switch ($p.state) { 'on' { 'ON', $C.green } 'changed' { 'CHANGED', $C.red } 'broken' { 'BROKEN', $C.red } 'new' { 'NEW, OFF', $C.highlight } default { 'OFF', $C.dim } }
            $text = Get-Cut $(if ($p.problem) { $p.problem } else { $p.about }) ([Math]::Max(4, $w - 42))
            $out += "$E[$r;3H$(if ($on) { "$($C.bar)$($C.highlight)$Arrow " } else { '  ' })$paint$($mark.PadRight(10))$($C.white)$($p.name.PadRight(28))$(if ($on) { $C.text } else { $C.dim })$($text.PadRight([Math]::Max(0, $w - 40)))$($C.black)$E[K"; $r++
        }
        while ($r -lt $top + $room) { $out += "$E[$r;1H$E[K"; $r++ }
        $p = $all[$at]
        $say = if ($note) { "$($C.green)$(Get-Cut $note $w)" } elseif ($p) { "$($C.text)$(Get-Cut "By $($p.author). $(if ($p.does) { "Says it: $($p.does -join '; ')" })" $w)" } else { '' }
        $keys = if ($p) { "Enter = $(if ($p.state -eq 'on') { 'run it' } else { 'look at it' })   O = on or off   V = see the code   S = share" } else { '' }
        $out += "$E[$($r + 1);3H$say$E[K$E[$($r + 2);3H$($C.highlight)$(Get-Cut $keys $w)$E[K$E[$($r + 3);3H$($C.highlight)X = remove   A = add from a zip file   $($C.dim)Make one: KIT\plugins\README.md$E[K$($C.text)"
        Out-Raw $out
        while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) { Start-Sleep -Milliseconds 25 }
        if (-not [Console]::KeyAvailable) { continue }
        $k = [Console]::ReadKey($true); $note = ''
        if (Test-PaletteKey $k -Slash) { Open-Palette }
        if ($k.Key -eq 'Escape' -or $k.KeyChar -eq '0') { return }
        try {
            switch ("$($k.Key)") {
                'UpArrow' { if ($all) { $at = ($at + $all.Count - 1) % $all.Count; Play 'move' } }
                'DownArrow' { if ($all) { $at = ($at + 1) % $all.Count; Play 'move' } }
                'Enter' { if ($p) { $load = $true; Open-Plugin $p } }
                'O' { if ($p) { $load = $true; if ($p.state -eq 'on') { Save-PluginState $p.id $false; $note = "$($p.name) is off." } else { [void](Show-OnePlugin $p) } } }
                'V' { if ($p) { Show-Code $p; $note = 'Opened in Notepad.' } }
                'A' { $load = $true; $new = @(Add-Plugin); if ($new) { $note = "Added: $(($new | ForEach-Object { $_.name }) -join ', '). Off until you turn it on."; $ids = @(Get-Plugins | ForEach-Object { $_.id }); $at = [Math]::Max(0, [array]::IndexOf($ids, $new[0].id)) } }
                'S' { if ($p) { $load = $true; $f = Export-Plugin $p; Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$f`""; $note = "Saved: KIT\plugins\_shared\$(Split-Path -Leaf $f). Give that file to a friend." } }
                'X' { if ($p) { $load = $true; Show-Page 'Remove'; if ((Ask "Take $($p.name) out of the kit? It is kept in KIT\data\plugins\old. Type yes") -eq 'yes') { Remove-Plugin $p.dir; $note = "$($p.name) was removed." } } }
            }
        } catch [KitJump] { throw } catch [KitBack] { } catch { Show-Page 'Plugins'; Out-Wrapped $_.Exception.Message $C.red; Wait-Key }
    }
}
