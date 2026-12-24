# Backgrounds: black, glass or your own picture. menu.ps1 loads this file.
# Block picture: the kit draws it itself, in every window (see blocks.ps1). Sharp picture: the real one, and blur, need
# Windows Terminal. So the kit can carry its own copy of that in
# KIT\apps\Terminal and open its menu there. That copy keeps its settings beside itself, so nothing changes on the PC.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$Pictures  = Join-Path $Kit 'wallpapers'
$OwnExe    = Join-Path $Kit 'apps\Terminal\WindowsTerminal.exe'
$OwnConfig = Join-Path $Kit 'apps\Terminal\settings\settings.json'
$OwnReady  = Join-Path $Data 'window.txt'
$WinBuild  = [Environment]::OSVersion.Version.Build
. (Join-Path $PSScriptRoot 'blocks.ps1')

# ---------------------------------------------------------------- which window is this?
function Get-WinApi {
    if (-not ('Kit.Win' -as [type])) {
        Add-Type -Name Win -Namespace Kit -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("kernel32.dll")] public static extern bool GetSystemPowerStatus(byte[] s);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
[DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
[DllImport("user32.dll")] public static extern bool SetLayeredWindowAttributes(IntPtr h, uint key, byte alpha, uint flags);
'@
    }
    [Kit.Win]
}
function Get-WindowKind {
    # own = the kit's own Windows Terminal, old = the old console window, other = some other terminal
    if (-not $script:WindowKind) {
        $script:WindowKind = 'other'
        if ($KitWindow) { $script:WindowKind = 'own' }
        else {
            try {
                # Behind any newer terminal, the console window is a hidden stand-in with another class name.
                $api = Get-WinApi; $name = New-Object Text.StringBuilder 100
                [void]$api::GetClassName($api::GetConsoleWindow(), $name, 100)
                if ("$name" -eq 'ConsoleWindowClass') { $script:WindowKind = 'old' }
            } catch { }
        }
    }
    $script:WindowKind
}

# ---------------------------------------------------------------- colours that stay readable
function Get-Lifted($rgb, $want) {
    # Mixes in white until the colour is bright enough to read on something that is not black.
    $lum = 0.3 * $rgb[0] + 0.59 * $rgb[1] + 0.11 * $rgb[2]
    if ($lum -ge $want) { return , $rgb }
    $t = ($want - $lum) / (255 - $lum)
    , @($rgb | ForEach-Object { [int]($_ + (255 - $_) * $t) })
}
function Get-PictureLimit($file) {
    # How strong this picture may get, in percent, before its bright parts make the text hard to read.
    Add-Type -AssemblyName System.Drawing
    $img = [Drawing.Image]::FromFile($file)
    try {
        $small = New-Object Drawing.Bitmap 48, 27
        $g = [Drawing.Graphics]::FromImage($small)
        try {
            $g.DrawImage($img, 0, 0, 48, 27)
            $lums = @(for ($y = 0; $y -lt 27; $y++) { for ($x = 0; $x -lt 48; $x++) { $p = $small.GetPixel($x, $y); (0.3 * $p.R + 0.59 * $p.G + 0.11 * $p.B) * $p.A / 255 } }) | Sort-Object
        } finally { $g.Dispose(); $small.Dispose() }
    } finally { $img.Dispose() }
    [int][Math]::Max(10, [Math]::Min(100, 100 * 50 / [Math]::Max(1, $lums[[int]($lums.Count * 0.97)])))
}

# ---------------------------------------------------------------- the choice
function Get-Back {
    # What was chosen. An older settings file only has transparent on or off.
    $id = if ($Set.back) { $Set.back } elseif ($Set.transparent) { 'own' } else { 'black' }
    @{ id = $id; glass = $Set.backGlass; picture = $Set.backPicture; bright = $Set.backBright; limit = $Set.backLimit }
}
function Get-BackName {
    $b = Get-Back
    switch ($b.id) {
        'black' { 'Black' } 'clear' { 'Clear glass' } 'frosted' { 'Frosted glass' } 'tinted' { 'Tinted glass' }
        { $_ -in 'blocks', 'picture' } { "$(if ($b.id -eq 'blocks') { 'Block' } else { 'Sharp' }) picture: $([IO.Path]::GetFileNameWithoutExtension($b.picture))" } default { 'This window''s own look' }
    }
}
function Get-BlurStop {
    # Why Windows would show blur as a solid colour right now, or nothing.
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    if ((Get-ItemProperty $key -ErrorAction SilentlyContinue).EnableTransparency -eq 0) { return 'Transparency effects are off in Windows Settings' }
    $s = New-Object byte[] 12
    try { if ((Get-WinApi)::GetSystemPowerStatus($s) -and $s[3] -eq 1) { return 'Energy Saver is on, and it turns blur off' } } catch { }
}

function Get-OwnConfig($b) {
    # The settings file for the kit's own Windows Terminal. The drive letter can change, so it is made fresh every start.
    $p = [ordered]@{
        guid = '{6f0d2c1e-7b7a-4c55-9d0e-5a1f3c2b9e10}'; name = 'My USB Kit'
        commandline = "`"$PSHOME\powershell.exe`" -NoLogo -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'menu.ps1')`" -KitWindow"
        startingDirectory = (Split-Path $Kit); closeOnExit = 'graceful'; background = '#000000'; foreground = '#D0D0D0'
        opacity = 100; useAcrylic = $false; padding = '8'; bellStyle = 'none'
    }
    $see = [int]$b.glass
    switch ($b.id) {
        { $_ -in 'clear', 'own' } { $p.opacity = 100 - [int]($see * 0.8) }
        'frosted' { $p.opacity = 100 - [int]($see * 0.9); $p.useAcrylic = $true }
        'tinted'  { $p.opacity = 100 - [int]($see * 0.7); $p.background = '#{0:X2}{1:X2}{2:X2}' -f @($T.rgb.accent | ForEach-Object { [int]($_ * 0.22) }) }
        'picture' {
            $file = Join-Path $Pictures $b.picture
            if ($b.picture -and (Test-Path -LiteralPath $file -PathType Leaf)) {
                $p.backgroundImage = $file; $p.backgroundImageStretchMode = 'uniformToFill'
                $p.backgroundImageOpacity = [Math]::Round($b.bright * $b.limit / 10000, 3)
            }
        }
    }
    # Before Windows 11, Windows Terminal can only be see-through with blur.
    if ($p.opacity -lt 100 -and $WinBuild -lt 22000) { $p.useAcrylic = $true }
    [ordered]@{
        defaultProfile = $p.guid; theme = 'dark'; initialCols = 122; initialRows = 31
        alwaysShowTabs = $false; showTabsInTitlebar = $false; confirmCloseAllTabs = $false; windowingBehavior = 'useNew'
        disabledProfileSources = @('Windows.Terminal.Wsl', 'Windows.Terminal.Azure', 'Windows.Terminal.PowershellCore', 'Windows.Terminal.VisualStudio', 'Windows.Terminal.SSH')
        profiles = @{ list = @($p) }
    } | ConvertTo-Json -Depth 5
}
function Save-OwnConfig($b) {
    New-Item -ItemType Directory -Force (Split-Path $OwnConfig) | Out-Null
    [IO.File]::WriteAllText($OwnConfig, (Get-OwnConfig $b), $Utf8)
}

function Use-Back($b) {
    # Shows a background now. In the kit's own window, Windows Terminal picks up the new file by itself.
    # A sharp picture outside that window is drawn in blocks, so your picture is there on every PC. Returns what went wrong.
    $kind = Get-WindowKind; $problem = $null; $file = $null
    if ($b.picture -and ($b.id -eq 'blocks' -or ($b.id -eq 'picture' -and $kind -ne 'own'))) { $file = Join-Path $Pictures $b.picture }
    # 100% would be too bright to live with, so the strength goes up to 70% of the real picture.
    try { Set-Canvas $file ([int]($b.bright * 0.7)) } catch { $problem = 'That picture cannot be opened. Try another one.'; Set-Canvas $null }
    $Set.transparent = if ($kind -eq 'old' -or $b.id -eq 'blocks') { $Canvas -or $b.id -eq 'own' } else { $b.id -ne 'black' }
    Set-Background
    $script:Loaded = @{}      # drawn art holds the old background
    [void](Use-Theme $T.id)
    if ($kind -eq 'own') { Save-OwnConfig $b }
    if ($kind -eq 'old') { Set-Fade $(if ($b.id -eq 'clear') { $b.glass } else { 0 }) }
    $problem
}
function Set-Fade($see) {
    # The old console can only fade as a whole, words too, so it stops at 60%.
    if (-not $see -and -not $script:Faded) { return }
    $api = Get-WinApi; $h = $api::GetConsoleWindow()
    [void]$api::SetWindowLong($h, -20, ($api::GetWindowLong($h, -20) -bor 0x80000))
    [void]$api::SetLayeredWindowAttributes($h, 0, [byte](255 - 1.02 * $see), 2)
    $script:Faded = $true
}
function Start-Back {
    # At the start of the menu. Most starts are plain black in a normal window, and need nothing.
    $b = Get-Back
    if ($KitWindow -or $b.id -ne 'black') { [void](Use-Back $b) }
}

# ---------------------------------------------------------------- the kit's own window
function Start-OwnWindow {
    # Opens the menu in the kit's own Windows Terminal. True once the new menu says it is running.
    if ($KitWindow -or [Console]::IsInputRedirected -or -not (Test-Path -LiteralPath $OwnExe)) { return $false }
    try {
        Remove-Item -LiteralPath $OwnReady -Force -ErrorAction SilentlyContinue
        Save-OwnConfig (Get-Back)
        $p = Start-Process -FilePath $OwnExe -PassThru
        $clock = [Diagnostics.Stopwatch]::StartNew(); $gone = 0
        while ($clock.Elapsed.TotalSeconds -lt 25) {
            if (Test-Path -LiteralPath $OwnReady) { return $true }
            if ($p.HasExited) { $gone++; if ($gone -gt 30) { break } }      # it may hand over to a copy that is already open
            Start-Sleep -Milliseconds 100
        }
        if (-not $p.HasExited) { $p.Kill() }
    } catch { }
    $false
}

function Get-Terminal {
    Show-Page 'Get the kit''s own window'
    Say-Line 'Sharp pictures and glass need Windows Terminal: free, open source, made by Microsoft.'
    Say-Line 'The kit keeps its own copy on this stick and opens its menu in it, on any PC.'
    Say-Line
    Say-Line 'From:   github.com/microsoft/terminal'
    Say-Line "To:     $(Split-Path $OwnExe)"
    Say-Line 'Size:   about 12 MB to download. Needs internet.'
    Say-Line
    Say-Line 'Nothing is installed or changed on this PC.' $C.green
    [void](Ask 'Enter = download     Esc = back')
    $dir = Join-Path $Tmp 'terminal'
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Say-Line 'Looking for the newest version...' $C.dim
        $rel = Invoke-RestMethod 'https://api.github.com/repos/microsoft/terminal/releases/latest' -Headers @{ 'User-Agent' = 'usb-kit-setup' } -TimeoutSec 30
        $file = $rel.assets | Where-Object { $_.name -match '^Microsoft\.WindowsTerminal_[\d.]+_x64\.zip$' } | Select-Object -First 1
        $sha = "$($file.digest)" -replace '^sha256:', ''
        if ($sha -notmatch '^[0-9a-fA-F]{64}$') { throw 'No published checksum was found, so it was not downloaded.' }
        Say-Line "Downloading $($file.name), $([Math]::Round($file.size / 1MB, 1)) MB..." $C.dim
        Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force $dir | Out-Null
        $zip = Join-Path $dir 'terminal.zip'
        (New-Object Net.WebClient).DownloadFile($file.browser_download_url, $zip)
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $sha) { throw 'The download does not match its published checksum, so it was deleted.' }
        Say-Line 'Checksum OK. Unpacking...' $C.dim
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, "$dir\new")
        $exe = Get-ChildItem -LiteralPath "$dir\new" -Recurse -Filter 'WindowsTerminal.exe' | Select-Object -First 1
        if (-not $exe) { throw 'The download did not hold WindowsTerminal.exe.' }
        $sig = Get-AuthenticodeSignature -LiteralPath $exe.FullName
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation(,|$)') { throw 'The file is not signed by Microsoft, so it was not used.' }
        [IO.File]::WriteAllText((Join-Path $exe.DirectoryName '.portable'), '')      # keeps its settings beside itself
        $to = Split-Path $OwnExe
        New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
        if (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Recurse -Force }
        Move-Item -LiteralPath $exe.DirectoryName -Destination $to
    } catch {
        Say-Line $_.Exception.Message $C.red; Wait-Key; return
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
    Open-OwnWindow
}
function Open-OwnWindow {
    Say-Line 'Opening the kit in its own window...' $C.green
    if (Start-OwnWindow) { $script:Moved = $true; $script:Leave = $true; return }
    Say-Line 'It did not open on this PC, so the menu stays here. Everything else still works.' $C.red
    Wait-Key
}

# ---------------------------------------------------------------- your pictures
function Get-Pictures {
    @(Get-ChildItem -LiteralPath $Pictures -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.jpg', '.jpeg', '.png', '.bmp', '.gif' } | Sort-Object Name | ForEach-Object { $_.Name })
}
function Add-Picture {
    # Copies a picture into KIT\wallpapers, so it travels with the stick. Returns its name, or nothing.
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true }
    $dialog = New-Object Windows.Forms.OpenFileDialog -Property @{ Title = 'Choose a picture for the background'; Filter = 'Pictures|*.jpg;*.jpeg;*.png;*.bmp;*.gif' }
    try { if ($dialog.ShowDialog($owner) -ne 'OK') { return }; $from = $dialog.FileName }
    finally { $dialog.Dispose(); $owner.Dispose() }
    Copy-Picture $from
}
function Copy-Picture($from) {
    Add-Type -AssemblyName System.Drawing
    New-Item -ItemType Directory -Force $Pictures | Out-Null
    if ((Split-Path $from) -eq $Pictures) { return (Split-Path -Leaf $from) }
    try { $img = [Drawing.Image]::FromFile($from) } catch { throw 'That file is not a picture this can show.' }
    try {
        $base = [IO.Path]::GetFileNameWithoutExtension($from); $type = [IO.Path]::GetExtension($from).ToLower()
        # Huge photos are made smaller, or the window would be slow to open from a stick.
        $shrink = $type -ne '.gif' -and $img.Width -gt 2560
        if ($shrink) { $type = '.jpg' }
        $name = "$base$type"
        for ($i = 2; Test-Path -LiteralPath (Join-Path $Pictures $name); $i++) { $name = "$base ($i)$type" }
        $to = Join-Path $Pictures $name
        if ($shrink) {
            $small = New-Object Drawing.Bitmap $img, 2560, ([int](2560 * $img.Height / $img.Width))
            try { $small.Save($to, [Drawing.Imaging.ImageFormat]::Jpeg) } finally { $small.Dispose() }
        } else { Copy-Item -LiteralPath $from $to }
    } finally { $img.Dispose() }
    $name
}

# ---------------------------------------------------------------- the page
function Get-BackRows([switch]$Sharp) {
    @{ id = 'black'; name = 'Black'; info = 'The easiest to read' }
    switch (Get-WindowKind) {
        'own' {
            $blur = Get-BlurStop
            if ($WinBuild -ge 22000) {
                @{ id = 'clear'; name = 'Clear glass'; info = 'See what is behind the window' }
                @{ id = 'tinted'; name = 'Tinted glass'; info = 'Clear, in the colour of your theme' }
            }
            @{ id = 'frosted'; name = 'Frosted glass'; info = 'Blurred, so words stay easy to read'; stop = $blur }
        }
        'old' { @{ id = 'clear'; name = 'Clear glass'; info = 'This old window fades as a whole, words too' } }
        default { @{ id = 'own'; name = 'This window''s own look'; info = 'Its colour or glass shows, if it has any' } }
    }
    $all = @(Get-Pictures)
    foreach ($f in $all) { @{ id = $(if ($Sharp) { 'picture' } else { 'blocks' }); name = $(if ($Sharp) { 'Sharp picture' } else { 'Block picture' }); info = [IO.Path]::GetFileNameWithoutExtension($f); picture = $f } }
    if (-not $all) { @{ id = 'none'; name = 'Your own picture'; info = 'Press N to choose one'; stop = 'Press N to choose a picture first' } }
}

function Show-Backgrounds {
    $was = Get-Back; $b = Get-Back; $kind = Get-WindowKind
    if ($b.id -eq 'own' -and $kind -ne 'other') { $b.id = 'clear' }
    if ($b.id -eq 'picture' -and $kind -ne 'own') { $b.id = 'blocks' }
    $sharp = $kind -eq 'own' -and $b.id -ne 'blocks'
    $rows = @(Get-BackRows -Sharp:$sharp); $pick = 0; $note = ''; $limits = @{}; $broken = 'That picture cannot be opened. Try another one.'
    $find = { for ($i = 0; $i -lt $rows.Count; $i++) { if ($rows[$i].id -eq $b.id -and ($b.id -notin 'picture', 'blocks' -or $rows[$i].picture -eq $b.picture)) { return $i } }; 0 }
    $pick = & $find
    $count = { $n = @($rows | Where-Object { $_.picture }); "$([array]::IndexOf(@($n | ForEach-Object { $_.picture }), $row.picture) + 1) of $($n.Count)" }
    $have = Test-Path -LiteralPath $OwnExe
    $page = {
        # Everything below the title, ready to print.
        $w = [Console]::WindowWidth - 5; $room = [Math]::Max(1, [Console]::WindowHeight - $(if ($kind -eq 'own') { 15 } else { 18 }))
        $put = { param($r, $colour, $text) "$(At $r 3)$($C.black)$colour$(if ($text.Length -gt $w) { $text.Substring(0, [Math]::Max(0, $w)) } else { $text })$($C.text)$E[K" }
        $row = $rows[$pick]; $line = 6
        $first = [Math]::Max(0, [Math]::Min($pick - [int][Math]::Floor($room / 2), $rows.Count - $room))
        $out = "$E[?25l"
        for ($i = $first; $i -lt [Math]::Min($rows.Count, $first + $room); $i++) {
            $mark = if ($i -eq $pick) { "$Arrow " } else { '  ' }
            $info = if ($rows[$i].stop) { "Not now: $($rows[$i].stop)" } else { $rows[$i].info }
            $out += & $put $line $(if ($i -eq $pick) { $C.white } else { $C.text }) "$mark$($rows[$i].name.PadRight(25))$info"; $line++
        }
        $out += & $put $line '' ''; $line++
        if ($row.id -in 'clear', 'tinted', 'frosted', 'picture', 'blocks') {
            $n = if ($row.picture) { $b.bright } else { $b.glass }
            $out += & $put $line $C.accent "  $($(if ($row.picture) { 'Picture strength' } else { 'See-through' }).PadRight(25))$("$Block$Block" * ($n / 10))$("$Shade$Shade" * (10 - $n / 10))  $n%"
        } else { $out += & $put $line '' '' }
        $line += 2
        $hint = switch ($row.id) {
            'picture' { "The real picture, $(& $count). Bright ones are dimmed, so words stay readable." }
            'blocks' { "Drawn by the kit in coloured blocks, $(& $count). Works in every window." }
            'black' { '' } 'none' { 'Or put pictures in KIT\wallpapers. They show up here by themselves.' } 'own' { 'The kit cannot change how this window looks. It only stops painting it black.' }
            default { 'Hard to read over something bright? Press Left.' }
        }
        if ($note) { $out += & $put $line $C.green $note } else { $out += & $put $line $C.dim $hint }
        $line++
        if ($kind -ne 'own') {
            $out += & $put $line '' ''; $line++
            $out += & $put $line $C.highlight $(if ($have) { 'Sharp pictures and more glass need the kit''s own window: G = open it' } elseif ($WinBuild -lt 19041) { 'Sharp pictures and frosted glass need a newer Windows than this PC has.' } else { 'Sharp pictures and more glass need the kit''s own window: G = get it (12 MB)' }); $line++
            $out += & $put $line $C.dim 'It lives on the stick. Nothing on this PC is changed.'; $line++
        }
        $out += & $put $line '' ''; $line++
        $out += & $put $line $C.dim 'Up/Down = look   Left/Right = strength   Enter = keep   Esc = old one back'; $line++
        $out += & $put $line $C.dim "N = add a picture   O = open the pictures folder   C = colour$(if ($kind -eq 'own') { '   B = blocks or sharp' })"
        "$out$E[J"
    }
    $size = ''; $draw = $true; $clock = [Diagnostics.Stopwatch]::StartNew(); $kept = $false
    try {
        while ($true) {
            if ($size -ne (Get-Size)) { $size = Get-Size; Show-Page 'Background'; $draw = $true }
            if ($draw) {
                $draw = $false
                Out-Raw (-join (& $page))
            }
            if (-not [Console]::KeyAvailable) {
                Start-Sleep -Milliseconds 40
                if ($clock.ElapsedMilliseconds -gt 1500) {
                    # Pictures dropped in the folder, and blur coming back, show up by themselves.
                    $clock.Restart(); $new = @(Get-BackRows -Sharp:$sharp)
                    if ((@($new | ForEach-Object { "$($_.info)$($_.stop)" }) -join '|') -ne (@($rows | ForEach-Object { "$($_.info)$($_.stop)" }) -join '|')) { $rows = $new; $pick = & $find; $size = '' }
                }
                continue
            }
            $key = [Console]::ReadKey($true); $note = ''; $show = $false; $draw = $true
            switch ("$($key.Key)") {
                'Escape' { return }
                'D0' { return }
                'UpArrow' { $pick = ($pick + $rows.Count - 1) % $rows.Count; $show = $true; Play 'move' }
                'DownArrow' { $pick = ($pick + 1) % $rows.Count; $show = $true; Play 'move' }
                { $_ -in 'LeftArrow', 'RightArrow' } {
                    $k = if ($rows[$pick].picture) { 'bright' } else { 'glass' }
                    $b[$k] = [Math]::Max(10, [Math]::Min(100, $b[$k] + $(if ($key.Key -eq 'LeftArrow') { -10 } else { 10 }))); $show = $true
                }
                'Enter' {
                    if ($rows[$pick].stop) { $note = "$($rows[$pick].stop)."; continue }
                    if ($rows[$pick].picture -and $limits[$rows[$pick].picture] -eq -1) { $note = $broken; continue }
                    $Set.back = $b.id; $Set.backGlass = $b.glass; $Set.backPicture = "$($b.picture)"; $Set.backBright = $b.bright; $Set.backLimit = $b.limit
                    $kept = $true; Save-Settings; $script:SettingNote = 'Background saved.'; return
                }
                'N' {
                    try { $name = Add-Picture } catch { $note = $_.Exception.Message; continue }
                    if ($name) { $b.id = if ($sharp) { 'picture' } else { 'blocks' }; $b.picture = $name; $rows = @(Get-BackRows -Sharp:$sharp); $pick = & $find; $show = $true; $size = '' }
                }
                'O' { New-Item -ItemType Directory -Force $Pictures | Out-Null; Start-Process explorer.exe "`"$Pictures`"" }
                'C' {
                    if (Read-ColourPick 7 28 { "$(Get-PageHead 'Background')$(-join (& $page))$(Get-CorePreview 0)" } { param($n) Get-CorePreview $n }) { $note = "Colour saved for $($T.name)." }
                    $size = ''
                }
                'B' {
                    if ($kind -ne 'own') { continue }
                    $sharp = -not $sharp; $f = $rows[$pick].picture; $rows = @(Get-BackRows -Sharp:$sharp); $size = ''
                    if ($f) { $b.id = $(if ($sharp) { 'picture' } else { 'blocks' }); $b.picture = $f; $pick = & $find; $show = $true } else { $pick = & $find }
                }
                'G' {
                    if ($kind -eq 'own' -or $WinBuild -lt 19041) { continue }
                    try { if ($have) { Show-Page 'Background'; Open-OwnWindow } else { Get-Terminal } } catch [KitBack] { }
                    if ($script:Leave) { $kept = $true; return }
                    $have = Test-Path -LiteralPath $OwnExe; $size = ''
                }
            }
            if (-not $show -or $rows[$pick].stop) { continue }
            if ($rows[$pick].id -eq 'picture') {
                $f = $rows[$pick].picture
                if (-not $limits[$f]) { try { $limits[$f] = Get-PictureLimit (Join-Path $Pictures $f) } catch { $limits[$f] = -1 } }
                if ($limits[$f] -eq -1) { $note = $broken; continue }
                $b.picture = $f; $b.limit = $limits[$f]
            }
            elseif ($rows[$pick].id -eq 'blocks') { $b.picture = $rows[$pick].picture }
            $b.id = $rows[$pick].id
            $paint = "$($C.black)$Canvas"
            $problem = Use-Back $b
            if ($problem) { $note = $problem; $limits[$b.picture] = -1 }
            if ($paint -ne "$($C.black)$Canvas") { $size = '' }      # repaint the whole page
        }
    } finally { if (-not $kept) { [void](Use-Back $was) } }
}
