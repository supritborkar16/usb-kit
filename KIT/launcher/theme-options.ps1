# What you can choose inside a theme, such as the sky of Film poster or the album of Deck. layouts.ps1 loads this file.
# A theme lists its choices in its row of $Layouts:  options = [ordered]@{ sky = @{ name = 'Sky'; values = [ordered]@{ clock = 'Follow the clock'; night = 'Night' } } }
# The first value is the usual one. values may be a script block. get and set are only for a choice that is kept somewhere else, as with Ink.
# Everything chosen is in one line of settings.json: "poster.sky=night;deck.album=ocean".
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

function Get-OptionMap {
    $map = @{}
    foreach ($p in "$($Set.themeOptions)".Split(';')) { $k, $v = $p.Split('=', 2); if ($v) { $map[$k] = [Uri]::UnescapeDataString($v) } }
    $map
}
function Get-OptionValues($id, $key) { $v = $Layouts[$id].options[$key].values; if ($v -is [scriptblock]) { & $v } else { $v } }
function Get-Option($key, $id = $script:T.id) {
    # The id of the value in use. One that no longer exists, such as a picture you took away, becomes the usual one.
    $o = $Layouts[$id].options[$key]; if ($o.get) { return (& $o.get) }
    $all = Get-OptionValues $id $key; $now = (Get-OptionMap)["$id.$key"]
    if ($now -and $all.Contains($now)) { $now } else { @($all.Keys)[0] }
}
function Set-Option($key, $value, $id = $script:T.id) {
    $o = $Layouts[$id].options[$key]; if ($o.set) { & $o.set $value; return }
    $map = Get-OptionMap; $map["$id.$key"] = $value
    $Set.themeOptions = @($map.Keys | Sort-Object | ForEach-Object { "$_=$([Uri]::EscapeDataString($map[$_]))" }) -join ';'
}
function Step-Option($key, $step, $id = $script:T.id) { Set-Option $key (Get-Next @((Get-OptionValues $id $key).Keys) (Get-Option $key $id) $step) $id }
function Get-OptionName($key, $id = $script:T.id) { (Get-OptionValues $id $key)[(Get-Option $key $id)] }
function Get-MainOption($id = $script:T.id) { @($Layouts[$id].options.Keys | Where-Object { $_ })[0] }      # the one C changes on the main menu

# ---------------------------------------------------------------- the rows on the Themes page
function Get-ThemeRows {
    # The theme's own choices first, then those every theme has. step = Left and Right. open = Enter, for what has a page or a list of its own.
    $id = $script:T.id
    foreach ($k in @($Layouts[$id].options.Keys | Where-Object { $_ })) {
        @{ name = $Layouts[$id].options[$k].name; value = (Get-OptionName $k $id); own = $true; step = { param($n, $row) Step-Option $row.key $n }; key = $k }
    }
    @{ name = 'Colour'; value = (Format-Colour (Get-Colour $id)); swatch = $true; open = 'colour'
        step = { param($n) Set-Colour $script:T.id (Get-Next (Get-ColourChoices $script:T) (Get-Colour $script:T.id) $n) } }
    if (-not $script:T.whole) {
        @{ name = 'Picture'; value = (Get-ArtName (Get-ArtId)); step = { param($n) Step-Art $n; $Set.themeArt = Get-ArtId } }
        @{ name = 'Background'; value = (Get-BackName); open = 'back' }
    }
    @{ name = 'Opening'; value = (Get-OpeningLabel)
        open = 'opening'; step = { $Set.opening = if ((Get-OpeningId) -eq 'rain') { 'theme' } else { 'rain' } } }
}
