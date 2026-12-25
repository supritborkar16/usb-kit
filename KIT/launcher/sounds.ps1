# The kit's sounds. menu.ps1 loads this file.
# Two sets: 'lab' (KIT\sounds, made with the React Bits Sound Lab, and the openings of the whole themes with tools\make_sounds.ps1) and 'classic' (the first sounds, in KIT\themes). Settings switches between them.
# Each moment: file = its sound in the new set, old = what the classic set plays then. '' = the classic set is silent there.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$SoundDir  = Join-Path $Kit 'sounds'
$SoundSets = [ordered]@{ lab = 'New (Sound Lab)'; classic = 'Classic' }
$Sounds = @{
    opening = 'opening'; closing = 'closing'; launch = 'launch'; move = 'move'      # these four have the same name in both sets
    start   = 'launch'      # a short opening
    change  = 'move'        # another picture, theme or choice
    back    = ''            # back on the main menu
    on      = ''; off = ''  # a switch in Settings
    set     = ''            # another choice in Settings
    notice  = ''            # Esc once on the main menu
    keep    = ''            # a picture is kept
    time    = 'launch'      # a timer is over
    score   = 'move'; merge = 'move'; hit = 'move'; point = 'launch'                # games
    lost    = 'launch'; best = 'launch'; won = 'launch'; boom = 'launch'; big = 'launch'
}

function Get-SoundSet { if ($SoundSets.Contains("$($Set.sounds)")) { $Set.sounds } else { 'lab' } }

function Get-SoundFile($name) {
    # The file to play now, or nothing.
    if ((Get-SoundSet) -eq 'lab') {
        # A theme somebody made keeps its own sounds. The kit's own themes, and art saved from them, use the new set.
        if (-not $script:T.whole -and $script:T.id -notin 'reactor', 'astrolabe', 'prism', 'sigil' -and $script:T.id -notlike 'art-*') {
            $own = Find-ThemeFile $name 'wav'; if ($own) { return $own }
        }
        $file = if ($name -eq 'set') { 'change' } else { $name }
        foreach ($f in "$file-$($script:T.id)", $file) { $path = Join-Path $SoundDir "$f.wav"; if (Test-Path -LiteralPath $path -PathType Leaf) { return $path } }
    }
    $old = if ($Sounds.ContainsKey($name)) { $Sounds[$name] } else { $name }
    if (-not $old) { return }
    $path = Find-ThemeFile $old 'wav'
    if ($path) { $path } else { Join-Path $Themes "reactor\$old.wav" }
}

function Play($name) {
    if (-not $Set.sound) { return }
    $file = Get-SoundFile $name
    if (-not $file) { return }
    try { (New-Object Media.SoundPlayer $file).Play() } catch { }
}
