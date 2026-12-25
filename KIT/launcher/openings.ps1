# Plays the openings. Every whole theme has its own scene (opening-scenes.ps1), the folders in KIT\themes have their own drawn one, and purple rain can be chosen instead. layouts.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

. (Join-Path $PSScriptRoot 'opening-scenes.ps1')

# What each whole theme's opening is called on the Themes page. A theme without a row here opens with a short fade.
$Openings = [ordered]@{
    ink = 'A drop of ink'; refined = 'The core lights up'; poster = 'Three, two, one, action'; metro = 'The first train'; prompt = 'Somebody types'
    tiles = 'The tiles turn over'; case = 'Torch in the archive'; paper = 'Hot off the press'; talk = 'A new message'; deck = 'The needle drops'
    orbit = 'Letters in orbit'; pane = 'Seven panes'; panes = 'An old PC starts'
}
function Get-OpeningId { if ($Set.opening -eq 'rain') { 'rain' } else { 'theme' } }
function Get-OpeningLabel {
    if ((Get-OpeningId) -eq 'rain') { 'Purple rain' } elseif ($script:T.whole) { $n = $Openings[$script:T.id]; if ($n) { $n } else { 'A short fade' } } else { 'Its own' }
}
function Get-OpeningName {
    # The kit opens as itself, whichever agent you use. A name you chose in Settings is used instead.
    if ($Set.title -in 'agent', 'kit') { 'USB KIT' } else { "$($Set.title)" }
}
function Get-OpeningWords($id) {
    # The small words a scene shows. They are true: the real date, the real drive.
    $en = [Globalization.CultureInfo]::InvariantCulture; $now = Get-Date
    switch ($id) {
        'poster' { , [string[]]@(Get-SkyId) }
        'metro' { , [string[]]@('Vault', 'Backup') }
        'case' { , [string[]]@("OPENED $($now.ToString('d MMM yyyy, HH:mm', $en).ToUpperInvariant())") }
        'paper' { , [string[]]@($now.ToString('dddd d MMMM yyyy', $en)) }
        'talk' { , [string[]]@("$(Get-Greeting).", 'Hi. Who is this?') }
        'panes' {
            $free = try { "$([Math]::Round((New-Object IO.DriveInfo $Drive).AvailableFreeSpace / 1GB, 1).ToString($en)) GB free" } catch { 'ready' }
            , [string[]]@('USB KIT', "Windows $([Environment]::OSVersion.Version.Build), $([Environment]::ProcessorCount) processors", "$Drive drive: $free", "$Drive\>kit")
        }
        default { , [string[]]@() }
    }
}

function Show-WholeOpening([switch]$Now) {
    # Returns $true when it played. Any key ends it, and so does another window size.
    $id = $script:T.id
    if (-not $script:T.whole -or -not $Openings.Contains($id) -or (-not $Now -and -not $Set.animations) -or -not (Test-Window)) { return $false }
    $quick = $false
    try {
        Start-Grid
        $size = Get-Size; $g = New-Object KitGrid ([Console]::WindowWidth), ([Console]::WindowHeight), 0, 0
        $show = New-Object KitOpening $g, $id, (Get-OpeningName), $(if ($Set.greeting) { "$($script:T.hello)" } else { '' }), (Get-OpeningWords $id), $script:T.ink
        $next = $script:T.ink.back; $end = $show.End
        [void]$show.Step(0.01, $true, 0, $next)      # the first step is the slowest one, so it is not part of the show
        Clear-Keys; Out-Raw "$(Get-GroundCode)$E[?25l"; Play $(if ((Get-SoundSet) -eq 'lab') { 'opening' } else { 'start' })
        [void][KitRain]::timeBeginPeriod(1); $quick = $true
        $clock = [Diagnostics.Stopwatch]::StartNew(); $whole = $true
        while (($t = $clock.Elapsed.TotalSeconds) -lt $end) {
            $out = $show.Step($t, $whole, [Math]::Max(0, ($t - $end + 0.4) / 0.4), $next); if ($out) { Out-Raw $out }; $whole = $false
            if ([Console]::KeyAvailable) { Clear-Keys; break }
            if ((Get-Size) -ne $size) { break }
            $wait = 25 - ($clock.Elapsed.TotalSeconds - $t) * 1000
            if ($wait -ge 1) { [Threading.Thread]::Sleep([int]$wait) }
        }
        if ((Get-Size) -eq $size) { Out-Raw $show.Step($end, $false, 1, $next) }      # also when a key ended it early
        $true
    } catch { $script:Note = $null; Show-Note 'THE OPENING COULD NOT PLAY' $_.Exception.Message; $false }
    finally { if ($quick) { [void][KitRain]::timeEndPeriod(1) } }
}
function Start-Opening([switch]$Now) {
    # The one that is chosen: rain, the scene of a whole theme, or the drawn one of a theme folder.
    if ((Get-OpeningId) -eq 'rain' -and (Show-RainOpening -Now:$Now)) { return }
    if (Show-WholeOpening -Now:$Now) { return }
    Show-Opening
}
