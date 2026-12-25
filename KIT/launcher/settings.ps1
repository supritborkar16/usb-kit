# The settings panel. menu.ps1 loads this file.
# To add a setting, add a row: value = the text to show, act = what a key press does.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

function Get-Next($keys, $now, $step) {
    $keys = @($keys); $i = [array]::IndexOf($keys, $now)
    $keys[($i + $step + $keys.Count) % $keys.Count]
}
function Switch-Setting($name) { $Set[$name] = -not $Set[$name]; Save-Settings; Play $(if ($Set[$name]) { 'on' } else { 'off' }) }
function Format-Switch($name) { if ($Set[$name]) { "$($C.green)ON" } else { "$($C.red)OFF" } }

function Set-Access($step) {
    $next = Get-Next $Access.Keys (Get-Level) $step
    if ($next -eq 'full') {
        Show-Page 'Full access'
        Say-Line 'With full access the agent changes, moves and deletes files, and runs commands,' $C.highlight
        Say-Line 'on whatever PC the stick is in. It does not ask you first, and there is no undo.' $C.highlight
        Say-Line
        Say-Line '"Ask first" can do the same jobs. It just checks with you before each change.'
        if ((Ask 'Type yes to turn on full access, or press Enter to leave it off') -ne 'yes') {
            # Arrow keys carry on past it to the next level.
            $next = Get-Next $Access.Keys 'full' $step
        }
    }
    $Set.access = $next
    Save-Settings
}

$SettingRows = @(
    'AI AGENT'
    @{ label = 'Agent'
       value = { $a = Get-Agent; $a.name + $(if (-not (Test-Agent $a)) { "$($C.highlight)  not on this stick yet" }) }
       hint  = { "Needs $((Get-Agent).raw.account). More: add a file in KIT\agents." }
       act   = { param($step) $Set.agent = Get-Next @(Get-Agents | ForEach-Object { $_.id }) (Get-Agent).id $step; Save-Settings; Play 'set' } }
    @{ label = 'Access'; value = { $(if ((Get-Level) -eq 'full') { $C.highlight }) + $Access[(Get-Level)][0] }; hint = { $Access[(Get-Level)][1] }
       act   = { param($step) Set-Access $step; Play 'set' }; redraw = $true }
    @{ label = 'Starts in'; value = { $Places[(Get-Place)][0] }; hint = { $Places[(Get-Place)][1] }
       act   = { param($step) $Set.place = Get-Next $Places.Keys (Get-Place) $step; Save-Settings; Play 'set' } }
    @{ label = 'Stay signed in'; value = { Format-Switch 'staySignedIn' }; hint = { 'Off = sign out every time the agent closes.' }
       act   = { Switch-Setting 'staySignedIn'; if (-not $Set.staySignedIn) { Remove-AllLogins } } }
    @{ label = 'Its instructions'; value = { 'Edit' }; hint = { 'How it should talk and work. Every agent reads them.' }; button = $true
       act   = {
           if (-not (Test-Path -LiteralPath $Persona)) { [IO.File]::WriteAllText($Persona, $DefaultPersona, $Utf8) }
           Start-Process notepad.exe -ArgumentList "`"$Persona`""
           $script:SettingNote = 'Save the file in Notepad. The agent reads it the next time it opens.' } }
    @{ label = 'Download or update'; value = { (Get-Agent).name }; hint = { 'From its maker. Needs internet.' }; button = $true
       act   = { Install-Agent (Get-Agent) } }
    @{ label = 'Sign out'; value = { 'All agents' }; hint = { "$((Get-Agent).raw.loginNote)" }; button = $true
       act   = { Remove-AllLogins; $script:SettingNote = 'Signed out. No agent login is saved on this stick.' } }
    'LOOK AND SOUND'
    @{ label = 'Theme'; value = { $T.name }; hint = { 'How the whole kit looks. Point at one and everything changes with it.' }; button = $true; act = { Show-Themes } }
    @{ label = 'Theme options'; value = { $k = Get-MainOption $T.id; if ($k) { "$($Layouts[$T.id].options[$k].name): $(Get-OptionName $k)" } else { 'Colour and opening' } }; hint = { "What you can choose inside $($T.name). O on the main menu opens this too." }; button = $true; act = { Show-Themes -Options } }
    @{ label = 'Customization'; value = { "ASCII art, $(@(Get-ArtPicks).Count) on C" }; hint = { 'Your art library, and which pictures C shows on the main menu.' }; button = $true; act = { Show-Customization } }
    @{ label = 'Colour'; value = { Format-Colour (Get-Colour $Set.theme) }; hint = { "For $($T.name). Every theme remembers its own." }
       open  = {
           param($row)
           $page = { "$(Get-PageHead 'Settings')$(Get-SettingsPage $pick)$(Get-CorePreview 0)" }
           if (Read-ColourPick ($row + 1) 28 $page { param($n) Get-CorePreview $n }) { $script:SettingNote = 'Colour saved.' } }
       act   = { param($step) Set-Colour $Set.theme (Get-Next (Get-ColourChoices $T) (Get-Colour $Set.theme) $step); Save-Settings; [void](Use-Theme $Set.theme); Play 'set' }; redraw = $true }
    @{ label = 'Name on the front'; value = { Get-FrontName }; hint = { 'Left / Right: your agent, USB KIT, or your own.' }
       act   = {
           param($step)
           $now = if ($Set.title -in 'agent', 'kit') { $Set.title } else { 'own' }
           $next = Get-Next @('agent', 'kit', 'own') $now $step
           if ($next -eq 'own') {
               Show-Page 'Name on the front'
               $own = ((Ask 'What should it say? Up to about 8 letters') -replace '[^A-Za-z0-9 .!-]', '').Trim()
               if (-not $own -or $own -in 'agent', 'kit') { return }
               $next = $own.Substring(0, [Math]::Min(12, $own.Length))
           }
           $Set.title = $next; Save-Settings }; redraw = $true }
    @{ label = 'Background'; value = { if ($T.whole) { "Comes with $($T.name)" } else { Get-BackName } }; hint = { if ($T.whole) { 'Black, glass and pictures are for the other themes.' } else { 'Black, glass, or your own picture. You see each one before you keep it.' } }; button = $true
       act   = { if ($T.whole) { $script:SettingNote = "$($T.name) has its own ground. Choose another theme first." } else { Show-Backgrounds } } }
    @{ label = 'Animations'; value = { Format-Switch 'animations' }; hint = { 'Off = still picture, for slow PCs.' }; act = { Switch-Setting 'animations' } }
    @{ label = 'Core reacts to this PC'; value = { Format-Switch 'live' }; hint = { 'Faster when busy. Amber or red when something needs you.' }; act = { Switch-Setting 'live' } }
    @{ label = 'Sound effects'; value = { Format-Switch 'sound' }; hint = { '' }; act = { Switch-Setting 'sound'; Play 'launch' } }
    @{ label = 'Sound set'; value = { $SoundSets[(Get-SoundSet)] }; hint = { if ((Get-SoundSet) -eq 'lab') { 'Soft sounds that fit each moment. Classic = the sounds the kit had before.' } else { 'The sounds the kit had before. New = a sound for every moment.' } }
       act   = { param($step) $Set.sounds = Get-Next $SoundSets.Keys (Get-SoundSet) $step; Save-Settings; Play 'launch' } }
    @{ label = 'Voice'; value = { Format-Switch 'voice' }; hint = { '' }; act = { Switch-Setting 'voice'; Stop-Voice; Say 'Voice on.' } }
    @{ label = 'Voice style'; value = { $Voices[(Get-VoiceStyle)].name }; hint = { $Voices[(Get-VoiceStyle)].about }
       act   = { param($step) $Set.voiceStyle = Get-Next $Voices.Keys (Get-VoiceStyle) $step; Save-Settings; Say $Voices[(Get-VoiceStyle)].line } }
    @{ label = 'Greeting'; value = { Format-Switch 'greeting' }; hint = { 'Good morning and the theme''s own line when the kit opens. Off = it just opens.' }
       act   = { Switch-Setting 'greeting'; Stop-Voice; if ($Set.greeting) { Say (Add-Greeting $T.hello) } } }
    'SAFETY'
    @{ label = 'Check PC before vault'; value = { Format-Switch 'vaultScan' }; hint = { 'A quick trust scan before your passwords open.' }; act = { Switch-Setting 'vaultScan' } }
)
function Get-Place { if ($Places.Contains($Set.place)) { $Set.place } else { 'pc' } }

function Get-SettingsPage($pick) {
    # All the rows and the two lines below them, ready to print. In a low window the list scrolls with you.
    $lines = @(); $spot = 0
    for ($i = 0; $i -lt $SettingRows.Count; $i++) {
        $r = $SettingRows[$i]
        if ($r -is [string]) { if ($i) { $lines += '' }; $lines += "$($C.dim)$r"; continue }
        $on = $i -eq $pick; if ($on) { $spot = $lines.Count }
        $label = "$(if ($on) { "$($C.highlight)$Arrow $($C.white)" } else { "  $($C.text)" })$($r.label.PadRight(25))"
        $lines += "$label$(if ($on) { $C.white } else { $C.accent })$(& $r.value)"
    }
    $room = [Math]::Max(1, [Math]::Min($lines.Count, [Console]::WindowHeight - 7))
    $first = [Math]::Max(0, [Math]::Min($spot - [int][Math]::Floor($room / 2), $lines.Count - $room)); $row = 5
    $script:SettingRow = $row + $spot - $first
    $out = "$E[?25l"
    for ($i = $first; $i -lt $first + $room; $i++) { $out += "$(At $row 3)$($lines[$i])$E[K"; $row++ }
    $wide = [Math]::Max(0, [Console]::WindowWidth - 4)
    $hint = if ($script:SettingNote) { "$($C.green)$script:SettingNote" } else { $h = "$(& $SettingRows[$pick].hint)"; "$($C.dim)$($h.Substring(0, [Math]::Min($h.Length, $wide)))" }
    $keys = if ($SettingRows[$pick].button) { 'Enter = open' } elseif ($SettingRows[$pick].open) { 'Left/Right = change   Enter = see them all' } else { 'Left/Right = change' }
    $keys = "Up/Down = move   $keys   Esc = back"
    "$out$(At $row 3)$E[K$(At ($row + 1) 3)$hint$E[K$(At ($row + 2) 3)$($C.dim)$($keys.Substring(0, [Math]::Min($keys.Length, $wide)))$($C.text)$E[K"
}
function Show-Settings($At = 1) {
    $pick = $At
    $script:SettingNote = ''
    $redraw = $true
    while ($true) {
        if ($redraw) { Show-Page 'Settings'; $redraw = $false }
        Out-Raw (Get-SettingsPage $pick)
        $key = [Console]::ReadKey($true)
        if (Test-PaletteKey $key -Slash) { Open-Palette }
        $script:SettingNote = ''
        if ("$($key.KeyChar)" -eq '0' -or $key.Key -eq 'Escape') { return }
        $step = switch ($key.Key) { 'LeftArrow' { -1 } 'RightArrow' { 1 } 'Enter' { 1 } 'Spacebar' { 1 } default { 0 } }
        if ($key.Key -in 'UpArrow', 'DownArrow') {
            $move = if ($key.Key -eq 'UpArrow') { -1 } else { 1 }
            do { $pick = ($pick + $move + $SettingRows.Count) % $SettingRows.Count } while ($SettingRows[$pick] -is [string])
            Play 'move'
        }
        elseif ($SettingRows[$pick].open -and $key.Key -in 'Enter', 'Spacebar') { & $SettingRows[$pick].open $script:SettingRow; $redraw = $true }
        elseif ($step -and (-not $SettingRows[$pick].button -or $key.Key -eq 'Enter')) {
            $note = ''
            try { & $SettingRows[$pick].act $step } catch [KitJump] { throw } catch [KitBack] { $redraw = $true } catch { $note = $_.Exception.Message }
            if ($script:Leave) { return }
            if ($note) { $script:SettingNote = "$($C.red)$note" }
            $redraw = $redraw -or [bool]($SettingRows[$pick].button -or $SettingRows[$pick].redraw)
        }
    }
}
