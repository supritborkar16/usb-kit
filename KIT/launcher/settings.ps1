# The settings panel. menu.ps1 loads this file.
# To add a setting, add a row: value = the text to show, act = what a key press does.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

function Get-Next($keys, $now, $step) {
    $keys = @($keys); $i = [array]::IndexOf($keys, $now)
    $keys[($i + $step + $keys.Count) % $keys.Count]
}
function Switch-Setting($name) { $Set[$name] = -not $Set[$name]; Save-Settings }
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
       act   = { param($step) $Set.agent = Get-Next @(Get-Agents | ForEach-Object { $_.id }) (Get-Agent).id $step; Save-Settings } }
    @{ label = 'Access'; value = { $(if ((Get-Level) -eq 'full') { $C.highlight }) + $Access[(Get-Level)][0] }; hint = { $Access[(Get-Level)][1] }
       act   = { param($step) Set-Access $step }; redraw = $true }
    @{ label = 'Starts in'; value = { $Places[(Get-Place)][0] }; hint = { $Places[(Get-Place)][1] }
       act   = { param($step) $Set.place = Get-Next $Places.Keys (Get-Place) $step; Save-Settings } }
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
    @{ label = 'Theme'; value = { $Set.theme }; hint = { 'Colours, art and the opening screen.' }; button = $true; act = { Show-Themes } }
    @{ label = 'Transparent background'; value = { Format-Switch 'transparent' }; hint = { 'On = your terminal shows through, if it is see-through.' }
       act   = { Switch-Setting 'transparent'; Set-Background; $script:Loaded = @{} }; redraw = $true }   # reload the art
    @{ label = 'Animations'; value = { Format-Switch 'animations' }; hint = { 'Off = still picture, for slow PCs.' }; act = { Switch-Setting 'animations' } }
    @{ label = 'Sound effects'; value = { Format-Switch 'sound' }; hint = { '' }; act = { Switch-Setting 'sound'; Play 'launch' } }
    @{ label = 'Voice'; value = { Format-Switch 'voice' }; hint = { '' }; act = { Switch-Setting 'voice'; Say 'Voice on.' } }
)
function Get-Place { if ($Places.Contains($Set.place)) { $Set.place } else { 'pc' } }

function Show-Settings {
    $pick = 1
    $script:SettingNote = ''
    $redraw = $true
    while ($true) {
        if ($redraw) { Show-Page 'Settings'; $redraw = $false }
        $out = "$E[?25l"
        $row = 5
        for ($i = 0; $i -lt $SettingRows.Count; $i++) {
            $r = $SettingRows[$i]
            if ($r -is [string]) { $out += "$(At $row 3)$E[K$(At ($row + 1) 3)$($C.dim)$r$E[K"; $row += 2; continue }
            $on = $i -eq $pick
            $label = "$(if ($on) { "$($C.highlight)$Arrow $($C.white)" } else { "  $($C.text)" })$($r.label.PadRight(25))"
            $value = "$(if ($on) { $C.white } else { $C.accent })$(& $r.value)"
            $out += "$(At $row 3)$label$value$E[K"
            $row++
        }
        $hint = if ($script:SettingNote) { "$($C.green)$script:SettingNote" } else { "$($C.dim)$(& $SettingRows[$pick].hint)" }
        $keys = if ($SettingRows[$pick].button) { 'Enter = open' } else { 'Left / Right = change' }
        $out += "$(At ($row + 1) 3)$hint$E[K$(At ($row + 2) 3)$($C.dim)Up / Down = move     $keys     Esc = back$($C.text)$E[K$E[?25h$E[?25l"
        Out-Raw $out
        $key = [Console]::ReadKey($true)
        $script:SettingNote = ''
        if ("$($key.KeyChar)" -eq '0' -or $key.Key -eq 'Escape') { return }
        $step = switch ($key.Key) { 'LeftArrow' { -1 } 'RightArrow' { 1 } 'Enter' { 1 } 'Spacebar' { 1 } default { 0 } }
        if ($key.Key -in 'UpArrow', 'DownArrow') {
            $move = if ($key.Key -eq 'UpArrow') { -1 } else { 1 }
            do { $pick = ($pick + $move + $SettingRows.Count) % $SettingRows.Count } while ($SettingRows[$pick] -is [string])
            Play 'move'
        }
        elseif ($step -and (-not $SettingRows[$pick].button -or $key.Key -eq 'Enter')) {
            $note = ''
            try { & $SettingRows[$pick].act $step } catch [KitBack] { } catch { $note = $_.Exception.Message }
            if ($note) { $script:SettingNote = "$($C.red)$note" }
            $redraw = [bool]($SettingRows[$pick].button -or $SettingRows[$pick].redraw)
        }
    }
}
