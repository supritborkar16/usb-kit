# The tools that protect the kit: locker, backup, trust scan, tamper check, network, file inspector,
# return card and eject. menu.ps1 loads this file, after tools.ps1.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$LockerFile = Join-Path $Data 'locker\locker.kdbx'
$SealFile   = Join-Path $Data 'fingerprints.json'
$NetFile    = Join-Path $Data 'network.json'
$Top        = Split-Path $Kit                 # the folder with Start.bat in it
$CardFile   = Join-Path $Top 'IF FOUND - RETURN TO OWNER.txt'
$BoxTool    = Join-Path $Kit 'apps\KeePassXC\keepassxc-cli.exe'

# ---------------------------------------------------------------- encrypted boxes
# A box is a normal KeePassXC database with files attached to one entry, so KeePassXC can open it without this kit.
# The password goes to keepassxc-cli through a private pipe. It is never on a command line or on the drive.
function Invoke-Box([string[]]$Words, $Password, [switch]$New) {
    if (-not (Test-Path -LiteralPath $BoxTool)) { throw 'This needs KeePassXC. Run KIT\Setup.bat to add it.' }
    $info = New-Object Diagnostics.ProcessStartInfo $BoxTool
    $info.Arguments = ($Words | ForEach-Object { '"' + ($_ -replace '"', '') + '"' }) -join ' '
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = $Utf8; $info.StandardErrorEncoding = $Utf8
    $p = [Diagnostics.Process]::Start($info)
    try {
        $out = $p.StandardOutput.ReadToEndAsync(); $err = $p.StandardError.ReadToEndAsync()
        $line = $Utf8.GetBytes($(if ($New) { "$Password`n$Password`n" } else { "$Password`n" }))
        $p.StandardInput.BaseStream.Write($line, 0, $line.Length); $p.StandardInput.BaseStream.Flush(); $p.StandardInput.Close()
        if (-not $p.WaitForExit(180000)) { $p.Kill(); throw 'KeePassXC took too long.' }
        if ($p.ExitCode) {
            $why = "$($err.Result)".Trim()
            if ($why -match 'Invalid credentials|HMAC mismatch|wrong key') { throw 'That password is not right.' }
            if (-not $why) { throw 'That did not open. Check the password. If you are sure of it, the file may be damaged.' }
            throw "KeePassXC said: $why"
        }
        $out.Result
    } finally { $p.Dispose() }
}
function New-Box($file, $password) {
    New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
    [void](Invoke-Box 'db-create', '-q', '-p', $file $password -New)
    [void](Invoke-Box 'add', '-q', $file, 'files' $password)
}
function Get-BoxList($file, $password) {
    foreach ($l in ((Invoke-Box 'show', '-q', '--show-attachments', $file, 'files' $password) -split "`r?`n")) {
        if ($l -match '^  (.+) \(([\d.,]+ \w+)\)$') { @{ name = $Matches[1]; size = $Matches[2] } }
    }
}
function Get-Hash($file) { (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash }
function New-TmpDir { $d = Join-Path $Tmp ([Guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Force $d | Out-Null; $d }
function Add-ToBox($file, $password, $path, $name) {
    # Puts one file in, takes it out again and compares the two. Throws unless they are identical.
    [void](Invoke-Box 'attachment-import', '-q', '-f', $file, 'files', $name, $path $password)
    $dir = New-TmpDir
    try {
        $test = Join-Path $dir 'check'
        [void](Invoke-Box 'attachment-export', '-q', $file, 'files', $name, $test $password)
        if ((Get-Hash $test) -ne (Get-Hash $path)) { throw "$name did not come back the same, so nothing was removed." }
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}
function Remove-FromBox($file, $password, $name) {
    # KeePassXC keeps old versions of an entry, so taking a file off it does not erase the file. Instead, everything
    # else moves to a new entry, and the old entry goes for good. The caller keeps a spare copy until this is done.
    $dir = New-TmpDir
    try {
        [void](Invoke-Box 'add', '-q', $file, 'files-new' $password)
        foreach ($x in @(Get-BoxList $file $password | Where-Object { $_.name -ne $name })) {
            $copy = Join-Path $dir 'moving'; $test = Join-Path $dir 'check'
            [void](Invoke-Box 'attachment-export', '-q', $file, 'files', $x.name, $copy $password)
            [void](Invoke-Box 'attachment-import', '-q', $file, 'files-new', $x.name, $copy $password)
            [void](Invoke-Box 'attachment-export', '-q', $file, 'files-new', $x.name, $test $password)
            if ((Get-Hash $copy) -ne (Get-Hash $test)) { throw "$($x.name) did not move safely." }
            Remove-Item -LiteralPath $copy, $test -Force
        }
        [void](Invoke-Box 'rm', '-q', $file, 'files' $password)                       # to the recycle bin
        $left = @((Invoke-Box 'ls', '-q', '-R', '-f', $file $password) -split "`r?`n" | Where-Object { $_ -match '^Recycle Bin/files$' })
        if ($left) { [void](Invoke-Box 'rm', '-q', $file, 'Recycle Bin/files' $password) }   # and out of it
        [void](Invoke-Box 'edit', '-q', '-t', 'files', $file, 'files-new' $password)
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}
function Read-NewPassword($what) {
    while ($true) {
        Out-Raw "`r`n  $($C.highlight)Choose a password for $what (12 characters or more)`r`n  $($C.accent)> $($C.white)"
        $one = Read-Text -Hidden
        if ($one.Length -lt 12) { Say-Line 'Please use at least 12 characters. Four random words work well.' $C.red; continue }
        if ($one -match '[^\x20-\x7e]') { Say-Line 'Please use plain English letters, numbers and symbols, so it works on every PC.' $C.red; continue }
        Out-Raw "  $($C.highlight)Type it again`r`n  $($C.accent)> $($C.white)"
        if ((Read-Text -Hidden) -ceq $one) { return $one }
        Say-Line 'Those two were different. Try again.' $C.red
    }
}
function Read-Password($prompt) { Out-Raw "`r`n  $($C.highlight)$prompt`r`n  $($C.accent)> $($C.white)"; Read-Text -Hidden }

# ---------------------------------------------------------------- locker
function Get-Private {
    # The plain files on the stick that say the most about you: ideas, missions, notes and agent logins.
    foreach ($f in @($IdeaFile, $MissionFile, $ProjectFile) + @(Get-CarryFiles) + @(Get-ChildItem -LiteralPath $PlanDir, $NoteDir -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) + @(Get-Agents | ForEach-Object { Get-LoginFiles $_ })) {
        if (Test-Path -LiteralPath $f -PathType Leaf) { $f }
    }
}
function Hide-Private($password) {
    # Ideas, missions, plans, notes and logins go in as one zip. The plain copies go only after the check.
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $files = @(Get-Private); if (-not $files) { throw 'There is nothing to put away.' }
    if (@(Get-BoxList $LockerFile $password | Where-Object { $_.name -eq 'kit-private.zip' })) { [void](Show-Private $password) }   # keep what is already inside
    $files = @(Get-Private); $dir = New-TmpDir
    try {
        $zip = Join-Path $dir 'kit-private.zip'
        $z = [IO.Compression.ZipFile]::Open($zip, 'Create')
        try { foreach ($f in $files) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $f, $f.Substring($Kit.Length + 1).Replace('\', '/')) } } finally { $z.Dispose() }
        Add-ToBox $LockerFile $password $zip 'kit-private.zip'
        $who = @(Get-Agents | Where-Object { @(Get-LoginFiles $_) } | ForEach-Object { $_.id })
        foreach ($f in $files) { Remove-Item -LiteralPath $f -Force }
        if ($who) { Save-SignOut $who 'locker' }
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    $files.Count
}
function Show-Private($password) {
    # Puts them back. Anything written since then is kept: ideas and missions are joined together.
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $dir = New-TmpDir
    try {
        $zip = Join-Path $dir 'p.zip'; $n = 0
        [void](Invoke-Box 'attachment-export', '-q', $LockerFile, 'files', 'kit-private.zip', $zip $password)
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $dir 'x'))
        $root = Join-Path $dir 'x'
        foreach ($f in @(Get-ChildItem -LiteralPath $root -Recurse -File)) {
            $to = Join-Path $Kit $f.FullName.Substring($root.Length + 1); $n++
            New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
            if (-not (Test-Path -LiteralPath $to) -or (Get-Hash $to) -eq (Get-Hash $f.FullName)) { Copy-Item -LiteralPath $f.FullName $to -Force }
            elseif ($to -eq $IdeaFile) {
                $old = [IO.File]::ReadAllLines($f.FullName); $new = @([IO.File]::ReadAllLines($to) | Where-Object { $_ -match '^- \*\*' -and $old -notcontains $_ })
                [IO.File]::WriteAllText($to, ((@($old) + $new) -join "`r`n") + "`r`n", $Utf8)
            }
            elseif ($to -eq $MissionFile) {
                $old = @(Read-Json $f.FullName); $new = @(Read-Json $to | Where-Object { $m = $_; -not ($old | Where-Object { $_.text -eq $m.text -and $_.at -eq $m.at }) })
                Write-Json $to ($old + $new)
            }
            elseif ($to -eq $ProjectFile) {
                # Projects from both, and for a project in both, the notes from both.
                $old = @(Read-Json $f.FullName); $new = @(Read-Json $to)
                foreach ($p in $new) {
                    $same = @($old | Where-Object { $_.path -eq $p.path })[0]
                    if (-not $same) { $old += $p; continue }
                    $have = @($same.notes | Where-Object { $_ })
                    $same.notes = $have + @($p.notes | Where-Object { $m = $_; $m -and -not ($have | Where-Object { $_.when -eq $m.when -and $_.text -eq $m.text }) })
                }
                Write-Json $to $old
            }
            elseif (Join-KitFile $f.FullName $to) { }
            elseif ($to -like '*credentials*' -or $to -like "$Data\*") { }     # you signed in again since then: keep the newer login
            else { Copy-Item -LiteralPath $f.FullName ($to -replace '(\.\w+)$', ' (from locker)$1') -Force }
        }
        $n
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}

function Show-Locker {
    Show-Page 'Locker'
    if (-not (Test-Path -LiteralPath $BoxTool)) { Say-Line 'This needs KeePassXC. Run KIT\Setup.bat to add it.' $C.red; Wait-Key; return }
    if (Test-Path -LiteralPath $LockerFile) {
        $list = $null
        while ($null -eq $list) {
            $password = Read-Password 'Locker password'
            if (-not $password) { return }
            Say-Line 'Unlocking...' $C.dim
            try { $list = @(Get-BoxList $LockerFile $password) } catch { Say-Line $_.Exception.Message $C.red }
        }
    } else {
        Say-Line 'A locked box on the stick for documents, ideas and logins. Without the password, nobody can read it.'
        Say-Line 'Nobody can recover the password, so keep it in your vault as well.' $C.highlight
        $password = Read-NewPassword 'the locker'
        Say-Line 'Making the locker...' $C.dim
        New-Box $LockerFile $password; $list = @()
    }
    while ($true) {
        Show-Page 'Locker'
        if (-not $list) { Say-Line 'The locker is empty.' }
        for ($i = 0; $i -lt $list.Count; $i++) {
            $name = if ($list[$i].name -eq 'kit-private.zip') { 'Your ideas, missions, notes and AI logins' } else { $list[$i].name }
            Out-Raw "  $($C.accent)$("$($i + 1)".PadLeft(2))  $($C.white)$((Get-Cut $name 60).PadRight(62))$($C.dim)$($list[$i].size)$($C.text)`r`n"
        }
        Say-Line; Say-Line 'It locks again when you leave this page.' $C.dim
        $pick = Ask 'A = put a file in     P = put ideas and logins away     number = take out     X = delete one     Esc = back'
        if ($pick -in '', '0') { return }
        # One spare copy, in case the stick is pulled out while KeePassXC is writing.
        Copy-Item -LiteralPath $LockerFile "$LockerFile.bak" -Force
        $n = Get-Number $pick $list.Count
        try {
            if ($pick -eq 'a') { Add-LockerFile $password }
            elseif ($pick -eq 'p') {
                Say-Line 'This moves your ideas, missions, plans, notes and saved AI logins into the locker.'
                Say-Line 'The menu shows none of them until you take them out again.'
                if ((Ask 'Type yes to go on') -eq 'yes') { Say-Line 'Working...' $C.dim; $k = Hide-Private $password; Say-Line "$k files are locked away." $C.green; Wait-Key }
            }
            elseif ($n) { Get-LockerFile $password $list[$n - 1].name }
            elseif ($pick -eq 'x') {
                $n = Get-Number (Ask 'Delete which number?') $list.Count
                if ($n -and (Ask "Delete $($list[$n - 1].name) from the locker for good? Type yes") -eq 'yes') {
                    Say-Line 'Deleting it and checking the rest...' $C.dim
                    try { Remove-FromBox $LockerFile $password $list[$n - 1].name }
                    catch { Copy-Item -LiteralPath "$LockerFile.bak" $LockerFile -Force; throw "Nothing was deleted. $($_.Exception.Message)" }
                    Copy-Item -LiteralPath $LockerFile "$LockerFile.bak" -Force     # so that the spare does not still hold it
                }
            }
            $list = @(Get-BoxList $LockerFile $password)
        } catch [KitBack] { } catch { Say-Line $_.Exception.Message $C.red; Wait-Key }
    }
}
function Add-LockerFile($password) {
    $path = (Ask 'Type, paste or drag a file or folder here. Press Enter to pick from a window').Trim('"', "'", ' ')
    if (-not $path) {
        Add-Type -AssemblyName System.Windows.Forms
        $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Choose a file for the locker' }
        $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
        try { if ($d.ShowDialog($owner) -eq 'OK') { $path = $d.FileName } } finally { $d.Dispose(); $owner.Dispose() }
        if (-not $path) { return }
    }
    if (-not (Test-Path -LiteralPath $path)) { throw "I can't find: $path" }
    $item = Get-Item -LiteralPath $path -Force; $dir = $null
    try {
        if ($item.PSIsContainer) {
            if (@(Get-ChildItem -LiteralPath $path -Recurse -File -Force | Measure-Object Length -Sum)[0].Sum -gt 200MB) { throw 'That is too big. The locker takes up to 200 MB at a time.' }
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $dir = New-TmpDir; $source = Join-Path $dir "$($item.Name).zip"
            [IO.Compression.ZipFile]::CreateFromDirectory($item.FullName, $source)
        } else { if ($item.Length -gt 200MB) { throw 'That is too big. The locker takes up to 200 MB at a time.' }; $source = $item.FullName }
        $name = (Split-Path -Leaf $source) -replace '["/\\]', '_'
        $taken = @(Get-BoxList $LockerFile $password | ForEach-Object { $_.name }); $base = $name; $k = 2
        while ($taken -contains $name) { $name = [IO.Path]::GetFileNameWithoutExtension($base) + " ($k)" + [IO.Path]::GetExtension($base); $k++ }
        Say-Line 'Locking it, then checking the locked copy...' $C.dim
        Add-ToBox $LockerFile $password $source $name
        Say-Line "Locked: $name" $C.green
        if ((Ask 'Enter = keep the original too     D = delete the original (cannot be undone)') -eq 'd') {
            Remove-Item -LiteralPath $item.FullName -Recurse -Force
            Say-Line 'The original is deleted. Special recovery tools can sometimes still find deleted files.' $C.dim; Wait-Key
        }
    } finally { if ($dir) { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue } }
}
function Get-LockerFile($password, $name) {
    if ($name -eq 'kit-private.zip') {
        if ((Ask 'Put your ideas, missions, notes and logins back in the kit? Type yes') -ne 'yes') { return }
        $n = Show-Private $password; Say-Line "$n files are back." $C.green; Wait-Key; return
    }
    $to = [Environment]::GetFolderPath('MyDocuments')
    $ask = (Ask "Save it where? Enter = $to").Trim('"', "'", ' ')
    if ($ask) { $to = $ask }
    if (-not (Test-Path -LiteralPath $to -PathType Container)) { throw "I can't find a folder called: $to" }
    $file = Join-Path $to $name
    if (Test-Path -LiteralPath $file) { throw "There is already a file with that name in $to" }
    [void](Invoke-Box 'attachment-export', '-q', $LockerFile, 'files', $name, $file $password)
    Say-Line "Saved: $file" $C.green
    Say-Line 'That copy is not locked. Delete it when you are done, above all on a PC that is not yours.' $C.highlight
    Wait-Key
}

# ---------------------------------------------------------------- backup
function Get-BackupAge {
    # Whole days since the last backup, or $null when there has never been one.
    $b = @(Read-Json $BackupFile)[0]; $d = [DateTime]::MinValue
    if ($b -and [DateTime]::TryParse("$($b.at)", [ref]$d)) { [Math]::Max(0, [int][Math]::Floor(([DateTime]::Now - $d).TotalDays)) } else { $null }
}
function New-Backup($dir, $password) {
    # Vault, locker and your own files in one new encrypted box. AI logins and chats are left out on purpose.
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $file = Join-Path $dir "usb-kit-$([DateTime]::Now.ToString('yyyy-MM-dd-HHmmss')).kdbx"
    $part = "$file.unfinished"; $work = New-TmpDir
    try {
        $zip = Join-Path $work 'kit.zip'
        $z = [IO.Compression.ZipFile]::Open($zip, 'Create'); $n = 0
        try {
            $all = @($MissionFile, $ProjectFile, $CfgFile, $Persona, $NetFile, $SealFile, $PcFile) + @(Get-CarryFiles) + @(Get-ChildItem -LiteralPath (Split-Path $IdeaFile), $ProtocolDir, $Scripts -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
            # Looks you made or drew yourself, and the agent list. The looks that come with the kit are not needed.
            $all += @(Get-ChildItem -LiteralPath $Themes -Directory | Where-Object { $_.Name -notin 'reactor', 'astrolabe', 'prism', 'sigil', '_template' } | Get-ChildItem -Recurse -File | ForEach-Object { $_.FullName })
            $all += @(Get-ChildItem -LiteralPath (Join-Path $Kit 'agents') -Filter '*.json' -File | ForEach-Object { $_.FullName })
            $all += @(Get-ChildItem -LiteralPath (Join-Path $Kit 'tasks') -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
            foreach ($f in $all) { if (Test-Path -LiteralPath $f -PathType Leaf) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $f, $f.Substring($Kit.Length + 1).Replace('\', '/')); $n++ } }
        } finally { $z.Dispose() }
        New-Box $part $password
        Add-ToBox $part $password $zip 'kit.zip'
        foreach ($f in $Vault, $LockerFile) { if (Test-Path -LiteralPath $f) { Add-ToBox $part $password $f (Split-Path -Leaf $f) } }
        [IO.File]::Move($part, $file)
    } finally { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue; if (Test-Path -LiteralPath $part) { Remove-Item -LiteralPath $part -Force } }
    @{ file = $file; count = $n }
}
function Show-Backup {
    while ($true) {
        Show-Page 'Backup'
        $last = @(Read-Json $BackupFile)[0]; $age = Get-BackupAge
        if ($last) { Say-Line "Last backup: $(if ($age) { "$age day$(if ($age -ne 1) { 's' }) ago" } else { 'today' }), on $($last.pc)" $(if ($age -gt 7) { $C.highlight } else { $C.green }); Say-Line $last.file $C.dim }
        else { Say-Line 'No backup yet. If you lose the stick, your vault and ideas are gone.' $C.highlight }
        Say-Line
        Say-Line 'A backup holds your vault, locker, ideas, missions, notes, scripts, settings and your own looks, in one encrypted file.'
        Say-Line 'AI logins, chats and the Firefox profile are left out. Projects are too: use Git for those.' $C.dim
        Say-Line 'Only do this on a PC you trust: you type a password here.' $C.dim
        $pick = Ask 'Enter = back up now     R = get files back from a backup     Esc = back'
        if ($pick -eq '0') { return }
        try {
            if ($pick -eq 'r') { Restore-Backup; continue }
            if ($pick) { continue }
            $home1 = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'USB Kit backup'
            if ($last -and $last.pc -eq $env:COMPUTERNAME -and (Test-Path -LiteralPath (Split-Path $last.file))) { $home1 = Split-Path $last.file }
            $dir = (Ask "Save it where? Enter = $home1").Trim('"', "'", ' ')
            if (-not $dir) { $dir = $home1 }
            if ([IO.Path]::GetPathRoot($dir).TrimEnd('\') -eq $Drive -and $Drive -ne $env:SystemDrive) { Say-Line 'That is on the stick itself, so it would be lost with it. Choose a folder on the PC.' $C.red; Wait-Key; continue }
            New-Item -ItemType Directory -Force $dir | Out-Null
            $password = Read-NewPassword 'this backup'
            Say-Line 'Backing up, then checking every file...' $C.dim
            $r = New-Backup $dir $password
            Write-Json $BackupFile @{ at = [DateTime]::Now.ToString('s'); file = $r.file; pc = $env:COMPUTERNAME }
            Say 'Backup complete.'
            Say-Line "Done and checked: $($r.file)" $C.green
            Say-Line 'KeePassXC opens it on any PC, even without this kit. Older backups are kept: delete the ones you do not need.'
            Wait-Key
        } catch [KitBack] { } catch { Say-Line $_.Exception.Message $C.red; Wait-Key }
    }
}
function Restore-Backup {
    # Never writes over the kit: everything lands in a new folder, and you choose what to copy.
    $file = (Ask 'Type, paste or drag the backup file here').Trim('"', "'", ' ')
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "I can't find: $file" }
    $password = Read-Password 'Password of that backup'
    Say-Line 'Unlocking...' $C.dim
    $list = @(Get-BoxList $file $password)
    $to = Join-Path $Top "restored $([DateTime]::Now.ToString('yyyy-MM-dd HHmmss'))"
    New-Item -ItemType Directory -Force $to | Out-Null
    foreach ($x in $list) { [void](Invoke-Box 'attachment-export', '-q', $file, 'files', $x.name, (Join-Path $to (Split-Path -Leaf $x.name)) $password) }
    $zip = Join-Path $to 'kit.zip'
    if (Test-Path -LiteralPath $zip) { Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::ExtractToDirectory($zip, (Join-Path $to 'kit')); Remove-Item -LiteralPath $zip }
    Say-Line "Everything is in: $to" $C.green
    Say-Line 'Nothing in the kit was changed. Copy back what you need: vault.kdbx goes in KIT\data\vault.'
    Wait-Key
}

# ---------------------------------------------------------------- trust scan
function Get-Startup {
    # Programs that start with Windows: a name and the program file.
    foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
        $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
        if ($key) { foreach ($n in $key.GetValueNames()) { @{ name = $n; run = [Environment]::ExpandEnvironmentVariables("$($key.GetValue($n))") } } }
    }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($d in [Environment]::GetFolderPath('Startup'), [Environment]::GetFolderPath('CommonStartup')) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'desktop.ini' })) {
            $s = if ($f.Extension -eq '.lnk') { $l = $shell.CreateShortcut($f.FullName); "`"$($l.TargetPath)`" $($l.Arguments)" } else { "`"$($f.FullName)`"" }
            @{ name = $f.BaseName; run = $s }
        }
    }
}
function Test-Startup($s) {
    # Why a startup program looks unusual, or nothing.
    $exe = if ($s.run -match '^\s*"([^"]+)"') { $Matches[1] } elseif ($s.run -match '^\s*(.+?\.(exe|bat|cmd|vbs|js|ps1|scr|com))(\s|$)') { $Matches[1] } else { ($s.run -split ' ')[0] }
    if ((Split-Path -Leaf $exe) -match '^(wscript|cscript|mshta|powershell|pwsh|cmd|regsvr32)(\.exe)?$') {
        if ($s.run -match '(?i)-e(nc|ncodedcommand)?\s|https?:|\\temp\\|frombase64|hidden') { return @{ level = 'red'; why = 'starts a hidden or downloaded script' } }
        return @{ level = 'amber'; why = 'starts a script' }
    }
    if ($exe -match '\\(Temp|Downloads)\\') { return @{ level = 'red'; why = 'runs from a temporary or Downloads folder' } }
    if ((Test-Path -LiteralPath $exe -PathType Leaf) -and "$((Get-AuthenticodeSignature -LiteralPath $exe).Status)" -ne 'Valid') { return @{ level = 'amber'; why = 'has no valid signature' } }
}
function Get-Trust {
    # Read-only. Green means nothing obvious was found. It never means the PC is safe.
    $jobs = @(
        @('Antivirus', {
            $all = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct)
            $on = @($all | Where-Object { ($_.productState -shr 12 -band 0xF) -eq 1 })
            $old = @($on | Where-Object { $_.productState -band 0x10 })
            if (-not $on) { 'red', 'Windows reports no antivirus switched on' }
            elseif ($old.Count -eq $on.Count) { 'amber', "On, but its virus list is out of date: $(@($on.displayName | Select-Object -Unique) -join ', ')" }
            else { 'green', "On: $(@($on.displayName | Select-Object -Unique) -join ', ')" } }),
        @('Firewall', {
            $off = @(Get-NetFirewallProfile | Where-Object { "$($_.Enabled)" -ne 'True' } | ForEach-Object { $_.Name })
            if ($off) { 'amber', "Off for: $($off -join ', ')" } else { 'green', 'On' } }),
        @('Windows updates', {
            $d = (New-Object -ComObject Microsoft.Update.AutoUpdate).Results.LastInstallationSuccessDate
            if (-not $d) { throw 'unknown' }
            $n = [int]([DateTime]::UtcNow - $d).TotalDays
            $(if ($n -gt 90) { 'red' } elseif ($n -gt 40) { 'amber' } else { 'green' }), "Last installed $n days ago" }),
        @('Starts with Windows', {
            $all = @(Get-Startup); $odd = @(foreach ($s in $all) { $t = Test-Startup $s; if ($t) { @{ level = $t.level; text = "$($s.name) $($t.why)" } } })
            if ($odd) { $(if ($odd | Where-Object { $_.level -eq 'red' }) { 'red' } else { 'amber' }), "$($odd.Count) of $($all.Count) look unusual: $(($odd | ForEach-Object { $_.text }) -join '; ')" }
            else { 'green', "$($all.Count) programs, none unusual" } }),
        @('Running from odd places', {
            $odd = @(Get-Process | Where-Object { $_.Path -match '\\(Temp|Downloads)\\' } | Select-Object -ExpandProperty Path -Unique | Where-Object { "$((Get-AuthenticodeSignature -LiteralPath $_).Status)" -ne 'Valid' })
            if ($odd) { 'red', "Unsigned programs are running from Temp or Downloads: $(($odd | ForEach-Object { Split-Path -Leaf $_ }) -join ', ')" } else { 'green', 'None found' } }),
        @('Remote control apps', {
            $on = @(Get-Process | Where-Object { $_.ProcessName -match '^(TeamViewer|AnyDesk|rustdesk|vncserver|winvnc|tvnserver|UltraViewer_Desktop|SupremoSystem|ScreenConnect.*|LogMeIn|remoting_host)' } | Select-Object -ExpandProperty ProcessName -Unique)
            if ($on) { 'amber', "Running, so someone else may be able to see this screen: $($on -join ', ')" } else { 'green', 'None of the common ones are running' } })
    )
    foreach ($j in $jobs) {
        try { $r = @(& $j[1]) } catch { $r = 'amber', 'Could not be checked on this PC' }
        @{ title = $j[0]; level = $r[0]; text = $r[1] }
    }
}
function Get-Worst($list) { if ($list | Where-Object { $_.level -eq 'red' }) { 'red' } elseif ($list | Where-Object { $_.level -eq 'amber' }) { 'amber' } else { 'green' } }
function Show-TrustList {
    # Runs the scan and prints it. Returns the worst colour.
    $list = @(Get-Trust | ForEach-Object {
        $paint = @{ green = $C.green; amber = $C.highlight; red = $C.red }[$_.level]
        Out-Raw "  $paint$($Block * 2) $($_.level.ToUpper().PadRight(6)) $($C.white)$($_.title)`r`n"; Out-Wrapped $_.text $C.text '          '
        $_
    })
    $worst = Get-Worst $list
    Say-Line
    switch ($worst) {
        'green' { Say-Line 'GREEN: nothing obvious found. That does not prove this PC is safe.' $C.green }
        'amber' { Say-Line 'AMBER: something is worth a look. Think twice before you type passwords here.' $C.highlight }
        'red' { Say-Line 'RED: do not open your vault or sign in to anything on this PC.' $C.red }
    }
    $script:Trusted = $worst
    $worst
}
function Show-Trust {
    Show-Page 'Trust scan'
    Say-Line 'Reading only. Nothing on this PC is changed or sent.' $C.dim
    Say-Line
    $worst = Show-TrustList
    Say "The scan is $worst."
    Wait-Key
}
function Confirm-Vault {
    # Before the vault opens: true when it is fine to go on. Scans once per session.
    if (-not $Set.vaultScan -or $script:Trusted -eq 'green') { return $true }
    Show-Page 'Before your vault opens'
    Say-Line 'A quick look at this PC. You can turn this off in Settings (4).' $C.dim
    Say-Line
    $worst = Show-TrustList
    if ($worst -eq 'green') { Start-Sleep -Milliseconds 900; return $true }
    Say "Careful. The scan is $worst."
    if ($worst -eq 'red') { return ((Ask 'Type open to open the vault anyway     Esc = back') -eq 'open') }
    (Ask 'Enter = open the vault anyway     Esc = back') -ne '0'
}

# ---------------------------------------------------------------- tamper check
function Get-KitPrograms {
    # Everything in the kit that can run. Your own data, the Firefox profile and KeePassXC's
    # settings are left out: they change in normal use.
    foreach ($d in 'launcher', 'agents', 'apps', 'plugins') {
        Get-ChildItem -LiteralPath (Join-Path $Kit $d) -Recurse -File -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notlike "$Kit\apps\FirefoxPortable\Data\*" -and $_.Name -ne 'keepassxc.ini' -and ($d -ne 'apps' -or $_.Extension -match '^\.(exe|dll|pyd|py|pth|_pth|ps1|bat|cmd|vbs|js|zip|ja|xpi|com|sys|ini|cfg)$') } | ForEach-Object { $_.FullName }
    }
    foreach ($f in (Join-Path $Top 'Start.bat'), (Join-Path $Kit 'Setup.bat')) { if (Test-Path -LiteralPath $f) { $f } }
}
function Get-Fingerprints {
    $files = @(Get-KitPrograms); $out = [ordered]@{}; $n = 0
    foreach ($f in ($files | Sort-Object)) {
        $n++; Out-Raw "`r  $($C.dim)Reading $n of $($files.Count)$E[K"
        $out[$f.Substring($Top.TrimEnd('\').Length + 1)] = try { Get-Hash $f } catch { 'could not be read' }
    }
    Out-Raw "`r$E[K"; $out
}
function Get-Seal($prints) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $h = [BitConverter]::ToString($sha.ComputeHash($Utf8.GetBytes((@($prints.Keys | ForEach-Object { "$_=$($prints[$_])" }) -join "`n")))) -replace '-', ''
    $sha.Dispose(); ($h.Substring(0, 16) -split '(.{4})' | Where-Object { $_ }) -join '-'
}
function Compare-Prints($old, $new) {
    foreach ($k in $new.Keys) { if (-not $old.ContainsKey($k)) { @{ what = 'NEW'; file = $k } } elseif ($old[$k] -ne $new[$k]) { @{ what = 'CHANGED'; file = $k } } }
    foreach ($k in $old.Keys) { if (-not $new.Contains($k)) { @{ what = 'MISSING'; file = $k } } }
}
function Show-Tamper {
    Show-Page 'Tamper check'
    Say-Line 'Compares every program in the kit with the fingerprints you saved earlier.'
    Say-Line
    $new = Get-Fingerprints
    $saved = @(Read-Json $SealFile)[0]; $seal = Get-Seal $new
    if ($saved) {
        $old = @{}; foreach ($p in $saved.prints.PSObject.Properties) { $old[$p.Name] = $p.Value }
        $diff = @(Compare-Prints $old $new)
        if ($diff) {
            Say-Line "$($diff.Count) different since $($saved.at):" $C.red
            foreach ($d in ($diff | Select-Object -First 14)) { Say-Line "  $($d.what.PadRight(8)) $($d.file)" $C.highlight }
            if ($diff.Count -gt 14) { Say-Line "  ... and $($diff.Count - 14) more" $C.dim }
            Say-Line
            Say-Line 'This is normal right after Setup or an update. If you changed nothing, do not trust the kit: set it up again.'
            Say "$($diff.Count) files are different."
        } else { Say-Line "All $($new.Count) programs match the ones saved on $($saved.at)." $C.green; Say 'Everything matches.' }
    } else { Say-Line 'No fingerprints saved yet. Save them now, while you know the kit is clean.' $C.highlight }
    Say-Line
    Say-Line "Seal of the kit right now:  $($C.accent)$seal"
    Say-Line 'Someone who changes the kit could also change the saved list, or make this page lie. So write the seal down' $C.dim
    Say-Line 'somewhere else and compare. If you have real doubts, set the kit up again from a clean download.' $C.dim
    if ((Ask 'S = save these as the correct ones     Esc = back') -eq 's') {
        Write-Json $SealFile @{ at = [DateTime]::Now.ToString('yyyy-MM-dd HH:mm'); prints = $new }
        Say-Line "Saved. Seal: $seal" $C.green; Wait-Key
    }
}

# ---------------------------------------------------------------- network
function Get-MyNetwork {
    # This PC's address, and the router's address and hardware number.
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
    $me = Get-NetIPAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 | Select-Object -First 1
    [void](New-Object Net.NetworkInformation.Ping).Send($route.NextHop, 1000)
    $mac = (Get-NetNeighbor -InterfaceIndex $route.InterfaceIndex -IPAddress $route.NextHop -ErrorAction SilentlyContinue | Select-Object -First 1).LinkLayerAddress
    @{ index = $route.InterfaceIndex; ip = $me.IPAddress; router = $route.NextHop; mac = "$mac"; name = "$((Get-NetConnectionProfile -InterfaceIndex $route.InterfaceIndex -ErrorAction SilentlyContinue).Name)" }
}
function Find-Devices($net, $addresses) {
    # One ping to each address, then the list Windows keeps of who answered.
    $pings = @(foreach ($a in $addresses) { (New-Object Net.NetworkInformation.Ping).SendPingAsync($a, 1200) })
    try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$pings, 8000) } catch { }
    foreach ($n in @(Get-NetNeighbor -InterfaceIndex $net.index -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -in $addresses -and $_.LinkLayerAddress -match '[1-9A-F]' -and $_.LinkLayerAddress -notmatch '^(FF-?){6}$' -and "$($_.State)" -notin 'Unreachable', 'Incomplete' })) {
        $look = [Net.Dns]::GetHostEntryAsync($n.IPAddress); $name = ''
        try { if ($look.Wait(700)) { $name = $look.Result.HostName } } catch { }
        @{ ip = $n.IPAddress; mac = $n.LinkLayerAddress; name = $name; hidden = $n.LinkLayerAddress -match '^.[26AE]' }
    }
}
function Show-Network {
    Show-Page 'Network'
    try { $net = Get-MyNetwork } catch { Say-Line 'This PC is not connected to a network.' $C.highlight; Wait-Key; return }
    if (-not $net.mac) { Say-Line 'I could not identify the router, so I cannot scan this network.' $C.highlight; Wait-Key; return }
    $book = @(Read-Json $NetFile); $mine = @($book | Where-Object { $_.router -eq $net.mac })[0]
    if (-not $mine) {
        Say-Line "Connected to: $($net.name)"
        Say-Line
        Say-Line 'This asks every address on the network "are you there?". Only do it on a network that is yours.' $C.highlight
        Say-Line 'Schools, offices and cafes often forbid it.' $C.highlight
        if ((Ask 'Is this your own network? Type yes') -ne 'yes') { return }
        $mine = [pscustomobject]@{ router = $net.mac; name = $net.name; known = @() }
    }
    $first = -not @($mine.known | Where-Object { $_ }).Count
    Say-Line 'Looking for devices, about ten seconds...' $C.dim
    $base = $net.ip -replace '\.\d+$', ''
    $found = @(Find-Devices $net (1..254 | ForEach-Object { "$base.$_" }))
    Show-Page "Network: $(Get-Cut $mine.name 30)"
    $new = @($found | Where-Object { $m = $_.mac; -not ($mine.known | Where-Object { $_.mac -eq $m }) })
    $i = 0
    foreach ($d in $found) {
        $i++; $k = @($mine.known | Where-Object { $_.mac -eq $d.mac })[0]
        $label = if ($d.ip -eq $net.router) { 'Your router' } elseif ($k.name) { $k.name } elseif ($d.name) { $d.name } elseif ($d.hidden) { 'Phone or laptop with a private address' } else { 'Unnamed device' }
        $tag = if (-not $first -and $new -contains $d) { "$($C.highlight)NEW" } else { '' }
        Out-Raw "  $($C.accent)$("$i".PadLeft(3))  $($C.white)$((Get-Cut $label 40).PadRight(42))$($C.dim)$($d.ip.PadRight(17))$($d.mac)  $tag$($C.text)`r`n"
    }
    Say-Line
    Say-Line "$($found.Count) devices$(if ($first) { '. This is your first scan, so nothing is marked as new' } else { ", $($new.Count) new" }). This PC is not in the list." $(if ($new -and -not $first) { $C.highlight } else { $C.green })
    Say-Line 'Phones often change their address, so a new entry can be a phone you already know. Sleeping devices may not answer.' $C.dim
    Say "$($found.Count) devices$(if ($new -and -not $first) { ", $($new.Count) new" })."
    while ($true) {
        $pick = Ask 'Number = give a device a name     Enter = remember these     Esc = do not remember the new ones'
        $n = Get-Number $pick $found.Count
        if ($n) { $found[$n - 1].label = Get-Cut (Ask 'What is it? Such as: Mum''s phone') 40; continue }
        break
    }
    $known = @($mine.known | Where-Object { $_ })
    foreach ($d in $found) {
        $k = @($known | Where-Object { $_.mac -eq $d.mac })[0]
        if (-not $k) { $k = [pscustomobject]@{ mac = $d.mac; name = $d.name }; $known += $k }
        if ($d.label) { $k.name = $d.label }
    }
    $mine.known = $known
    Write-Json $NetFile (@($book | Where-Object { $_.router -ne $net.mac }) + $mine)
}

# ---------------------------------------------------------------- file inspector
$FileKinds = @(
    @('4D5A', 'Windows program', 'exe dll scr sys com ocx cpl pyd msi mui'), @('25504446', 'PDF document', 'pdf'), @('89504E47', 'PNG picture', 'png'),
    @('FFD8FF', 'JPEG picture', 'jpg jpeg jfif'), @('47494638', 'GIF picture', 'gif'), @('504B0304', 'ZIP file, or an Office document', 'zip docx xlsx pptx docm xlsm pptm jar apk epub odt ods odp xpi whl vsix'),
    @('526172211A07', 'RAR archive', 'rar'), @('377ABCAF271C', '7-Zip archive', '7z'), @('D0CF11E0', 'Older Office document or installer', 'doc xls ppt msi msg'),
    @('1F8B', 'GZIP file', 'gz tgz svgz'), @('4C00000001140200', 'Windows shortcut', 'lnk'), @('7F454C46', 'Linux program', 'so elf'), @('494433', 'MP3 sound', 'mp3'), @('52494646', 'WAV, AVI or WebP file', 'wav avi webp'),
    @('4D534346', 'Windows cabinet file', 'cab'), @('53514C69', 'SQLite database', 'db sqlite sqlite3'), @('03D9A29A67FB4BB5', 'KeePass vault', 'kdbx')
)
$RunKinds = 'exe', 'com', 'scr', 'bat', 'cmd', 'ps1', 'vbs', 'vbe', 'js', 'jse', 'wsf', 'hta', 'msi', 'lnk', 'jar', 'reg', 'cpl', 'pif', 'iso', 'img', 'vhd', 'docm', 'xlsm', 'pptm'
function Get-FileReport($path) {
    # Reads the file. Never opens or runs it.
    $f = Get-Item -LiteralPath $path -Force; $ext = $f.Extension.TrimStart('.').ToLowerInvariant()
    $r = @{ name = $f.Name; size = $f.Length; warn = @(); note = @() }
    $s = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite'); $b = New-Object byte[] 512
    try { $n = $s.Read($b, 0, 512) } finally { $s.Close() }
    $hex = if ($n) { [BitConverter]::ToString($b, 0, $n) -replace '-', '' } else { '' }
    $kind = $FileKinds | Where-Object { $hex.StartsWith($_[0]) } | Select-Object -First 1
    if ($hex.Length -ge 24 -and $hex.Substring(8, 8) -eq '66747970') { $kind = @('', 'MP4 or similar video, or a phone photo', 'mp4 mov m4a m4v heic avif 3gp') }
    $r.kind = if ($kind) { $kind[1] } elseif (-not $n) { 'Empty file' } elseif ($n -and -not ($b[0..($n - 1)] -contains 0)) { 'Text' } else { 'Unknown' }
    if ($kind -and $ext -and $ext -notin ($kind[2] -split ' ')) { $r.warn += "The name ends in .$ext, but inside it is: $($kind[1])." }
    if (-not $kind -and $ext -match '^(pdf|png|jpe?g|gif|docx|xlsx|pptx|zip|mp4)$' -and $n) { $r.warn += "The name ends in .$ext, but the contents do not look like one." }
    if ($f.Name -match '\.(pdf|docx?|xlsx?|pptx?|jpe?g|png|txt|mp4|zip)\s*\.(\w+)$' -and $Matches[2] -in $RunKinds) { $r.warn += 'It has two endings, a common trick to make a program look like a document.' }
    if ($f.Name -match '[\u200b-\u200f\u202a-\u202e\u2066-\u2069]') { $r.warn += 'The name has hidden characters that can disguise its real ending.' }
    $r.runs = $ext -in $RunKinds -or ($kind -and $kind[1] -eq 'Windows program')
    if ($r.runs) { $r.note += 'Opening this can run code.' }
    $r.hash = Get-Hash $path
    if ($r.runs -or $ext -match '^(dll|sys|psm1|cab|cat)$') {
        $sig = Get-AuthenticodeSignature -LiteralPath $path; $who = "$($sig.SignerCertificate.Subject)" -replace '^.*?CN="?([^",]+).*$', '$1'
        $r.sign = switch ("$($sig.Status)") { 'Valid' { "Signed by $who, and unchanged since" } 'NotSigned' { 'Not signed' } 'HashMismatch' { 'BROKEN: changed after it was signed' } default { "Signature not trusted ($($sig.Status))" } }
        if ("$($sig.Status)" -eq 'HashMismatch') { $r.warn += 'It was changed after its maker signed it.' }
        elseif ("$($sig.Status)" -ne 'Valid') { $r.note += 'Nobody vouches for this program. That is common for small projects, but be careful.' }
    }
    try {
        $zone = Get-Content -LiteralPath $path -Stream Zone.Identifier -ErrorAction Stop
        if ($zone -match 'ZoneId=[34]') { $from = @($zone | Where-Object { $_ -match '^HostUrl=(https?://[^/]+)' } | ForEach-Object { $_ -replace '^HostUrl=(https?://[^/]+).*', '$1' })[0]; $r.from = "The internet$(if ($from) { ", $from" })" }
    } catch { }
    $r
}
function Show-Inspector {
    while ($true) {
        Show-Page 'File inspector'
        Say-Line 'Reads a file without opening it. Nothing is sent anywhere.' $C.dim
        $path = (Ask 'Type, paste or drag a file here. Press Enter to pick from a window. Esc = back').Trim('"', "'", ' ')
        if ($path -eq '0') { return }
        if (-not $path) {
            Add-Type -AssemblyName System.Windows.Forms
            $d = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Choose a file to inspect'; DereferenceLinks = $false }; $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
            try { if ($d.ShowDialog($owner) -eq 'OK') { $path = $d.FileName } } finally { $d.Dispose(); $owner.Dispose() }
            if (-not $path) { continue }
        }
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Say-Line "I can't find a file called: $path" $C.red; Wait-Key; continue }
        Say-Line 'Reading...' $C.dim
        $r = Get-FileReport $path
        Show-Page 'File inspector'
        Say-Line "File         $($C.white)$(Get-Cut $r.name 90)"
        Say-Line "Really is    $($C.white)$($r.kind)"
        Say-Line "Size         $(if ($r.size -ge 1MB) { "$([Math]::Round($r.size / 1MB, 1)) MB" } else { "$([Math]::Ceiling($r.size / 1KB)) KB" })"
        if ($r.sign) { Say-Line "Signature    $(if ($r.sign -like 'Signed*') { $C.green } else { $C.highlight })$($r.sign)" }
        if ($r.from) { Say-Line "Came from    $($r.from)" }
        Say-Line "SHA-256      $($C.accent)$($r.hash)"
        Say-Line
        foreach ($w in $r.warn) { Say-Line "WARNING  $w" $C.red }
        foreach ($w in $r.note) { Say-Line "NOTE     $w" $C.highlight }
        if (-not $r.warn) { Say-Line 'No tricks found in the name or type. This is not a virus scan.' $C.green }
        Say $(if ($r.warn) { 'Warning. This file is not what it seems.' } else { 'No tricks found.' })
        if ((Ask 'C = copy the SHA-256 fingerprint     Enter = another file     Esc = back') -eq 'c') { Add-Type -AssemblyName System.Windows.Forms; [Windows.Forms.Clipboard]::SetText($r.hash) }
    }
}

# ---------------------------------------------------------------- if the stick is lost
function Show-LostCard {
    while ($true) {
        Show-Page 'If it is lost'
        $has = Test-Path -LiteralPath $CardFile
        Say-Line "Return card   $(if ($has) { "$($C.green)on the stick, next to Start.bat" } else { "$($C.highlight)not made yet" })"
        Say-Line
        Say-Line 'If you lose the stick, do this from another PC, in this order:' $C.highlight
        $n = 1
        foreach ($a in @(Get-Agents | Where-Object { @(Get-LoginFiles $_) })) { Say-Line "$n. $($a.name): sign out of all devices in your account settings. Its login is on this stick."; $n++ }
        if (Test-Path -LiteralPath $Apps['Firefox']) { Say-Line "$n. Firefox: change the passwords you saved in it, and sign out of all sessions in Google and other accounts."; $n++ }
        if (Test-Path -LiteralPath $Vault) { Say-Line "$n. Vault: encrypted, so there is no rush. If the master password is short, change the important passwords inside."; $n++ }
        if (Test-Path -LiteralPath $LockerFile) { Say-Line "$n. Locker: encrypted. Nothing to do if its password is long."; $n++ }
        if (@(Get-Ideas).Count) { Say-Line "$n. Ideas and notes: not encrypted. Assume the finder can read them. The Locker (K) can hide them."; $n++ }
        Say-Line "$n. Get your files back from your last backup: $(if ($null -ne ($age = Get-BackupAge)) { "$age days old" } else { 'you have none yet, press U in the Toolbox' })."
        $pick = Ask "M = $(if ($has) { 'change' } else { 'make' }) the return card     S = save this checklist to this PC$(if ($has) { '     X = remove the card' })     Esc = back"
        if ($pick -in '', '0') { return }
        if ($pick -eq 'm') {
            Say-Line 'Anyone who finds the stick can read this. Use only what you are happy to share, and no home address.' $C.highlight
            $name = Ask 'Name on the card, such as a first name'
            $how = Ask 'How can they reach you? An email or phone number'
            if (-not $how) { continue }
            $thanks = Ask 'Reward or message (Enter = none)'
            $text = "THIS USB STICK IS LOST. PLEASE HELP IT GET HOME.`r`n`r`nOwner:    $name`r`nContact:  $how`r`n$(if ($thanks) { "`r`n$thanks`r`n" })`r`nPlease do not open the other files: some are private. Thank you!`r`n"
            [IO.File]::WriteAllText($CardFile, $text, (New-Object Text.UTF8Encoding $true))
            Say-Line 'The card is on the stick.' $C.green; Start-Sleep -Milliseconds 900
        }
        elseif ($pick -eq 's') {
            $file = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'If I lose my USB stick.txt'
            $who = @(Get-Agents | Where-Object { @(Get-LoginFiles $_) } | ForEach-Object { $_.name }) -join ', '
            [IO.File]::WriteAllText($file, "If I lose my USB kit ($([DateTime]::Now.ToString('yyyy-MM-dd')))`r`n`r`n1. Sign out of all devices: $(if ($who) { $who } else { 'any AI agent I signed in to' })`r`n2. Change the passwords saved in the stick's Firefox, and sign out of those accounts everywhere`r`n3. If my vault password is short, change the important passwords in the vault`r`n4. Get my files back from the last backup`r`n", $Utf8)
            Say-Line "Saved: $file" $C.green; Wait-Key
        }
        elseif ($pick -eq 'x' -and $has) { Remove-Item -LiteralPath $CardFile }
    }
}

# ---------------------------------------------------------------- safe eject
function Test-Stick($letter) {
    # True for a USB drive. The PC's own drives are never ejected.
    if ("$letter" -eq $env:SystemDrive) { return $false }
    try { return "$((Get-Partition -DriveLetter "$letter".Substring(0, 1) -ErrorAction Stop | Get-Disk).BusType)" -eq 'USB' } catch { }
    try { (New-Object IO.DriveInfo $letter).DriveType -eq 'Removable' } catch { $false }
}
function Start-Eject {
    Show-Page 'Safe eject'
    if (-not (Test-Stick $Drive)) {
        Say-Line "The kit is running from $Drive, which is not a USB stick, so there is nothing to eject."
        Say-Line 'Start it from the stick to use this.' $C.dim; Wait-Key; return
    }
    Say-Line 'This closes Firefox, KeePassXC and the kit''s other apps, closes this menu, and ejects the stick.'
    Say-Line 'Save your work first.' $C.highlight
    $age = Get-BackupAge
    if ($null -eq $age) { Say-Line 'You have never made a backup. Press U in the Toolbox to make one.' $C.highlight } elseif ($age -gt 7) { Say-Line "Your last backup was $age days ago." $C.highlight }
    if ((Ask 'Enter = go on     Esc = back') -eq '0') { return }
    Say-Line 'Closing the kit''s apps...' $C.dim
    $left = @(Close-KitApps)
    if ($left) { Say-Line "Still running: $($left -join ', '). Close it yourself, then try again." $C.red; Wait-Key; return }
    # The last part runs from the PC, because a stick cannot be ejected by a program that lives on it.
    $copy = Join-Path $env:TEMP "usb-kit-eject-$PID.ps1"
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'eject.ps1') $copy -Force
    Start-Process -FilePath "$PSHOME\powershell.exe" -WorkingDirectory $env:SystemRoot -ArgumentList "-NoLogo -NoProfile -ExecutionPolicy Bypass -File `"$copy`" $($Drive.Substring(0, 1)) $PID"
    $script:Ejecting = $true; $script:Leave = $true
}
