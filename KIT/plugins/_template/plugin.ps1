# Copy this folder, give it a new name without _ in front, and change both files.
. "$env:KIT_TOOLS\plugin-tools.ps1"

Show-Title 'My plugin'
$folder = Ask-Path 'Which folder? Drag it here and press Enter'
$n = @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue).Count
Say "$n files in $folder" 'green'
# Keep files of your own in $env:KIT_DATA, never in this folder: a change here turns the plugin off.
