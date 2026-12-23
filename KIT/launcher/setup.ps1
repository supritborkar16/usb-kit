# Downloads or updates the kit's apps from their official sites.
# Every file is checked against its published SHA-256 before it is used.
# Usage: setup.ps1 [-Only Claude|KeePassXC|Python|Firefox] [-NoFirefox]
param(
    [ValidateSet('Claude', 'KeePassXC', 'Python', 'Firefox')][string[]]$Only,
    [switch]$NoFirefox
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Kit  = Split-Path -Parent $PSScriptRoot
$Apps = Join-Path $Kit 'apps'
$Tmp  = Join-Path $Kit 'data\tmp\setup'

# To move to a newer Python, change all three lines (hash is on the python.org release page).
$PyVersion = '3.14.11'
$PyUrl     = "https://www.python.org/ftp/python/$PyVersion/python-$PyVersion-embed-amd64.zip"
$PySha     = '52b9775fe08eb7344068fb2ea161482cd78fdccbbe921603271cd60aaaec5964'

function Get-Verified($Url, $Name, $Sha) {
    if ($Sha -notmatch '^[0-9a-fA-F]{64}$') { throw "No published checksum was found for $Name, so it was not downloaded." }
    $out = Join-Path $Tmp $Name
    Write-Host "  Downloading $Url"
    (New-Object Net.WebClient).DownloadFile($Url, $out)
    $actual = (Get-FileHash -LiteralPath $out -Algorithm SHA256).Hash
    if ($actual -ne $Sha) {
        Remove-Item -LiteralPath $out -Force
        throw "$Name does not match its published checksum. The file was deleted."
    }
    Write-Host '  Checksum OK' -ForegroundColor Green
    $out
}

function Expand-App($Zip, $Name) {
    # Returns the folder that really holds the files, even if the zip wraps them in one folder.
    $dir = Join-Path $Tmp $Name
    if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
    [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $dir)
    $items = @(Get-ChildItem -LiteralPath $dir -Force)
    if ($items.Count -eq 1 -and $items[0].PSIsContainer) { return $items[0].FullName }
    $dir
}

function Install-Folder($Source, $Name) {
    # The old copy is only removed once the new one is in place.
    $dest = Join-Path $Apps $Name
    $old = "$dest.old"
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force }
    if (Test-Path -LiteralPath $dest) { Move-Item -LiteralPath $dest -Destination $old }
    try { Move-Item -LiteralPath $Source -Destination $dest }
    catch {
        if (Test-Path -LiteralPath $old) { Move-Item -LiteralPath $old -Destination $dest }
        throw
    }
    if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force }
}

function Install-Claude {
    $base = 'https://downloads.claude.ai/claude-code-releases'
    $v = "$(Invoke-RestMethod "$base/stable")".Trim()
    if ($v -notmatch '^\d+\.\d+\.\d+') { throw 'The Claude Code download service did not return a version.' }
    $info = (Invoke-RestMethod "$base/$v/manifest.json").platforms.'win32-x64'
    $file = Get-Verified "$base/$v/win32-x64/claude.exe" 'claude.exe' $info.checksum
    $dir = Join-Path $Apps 'claude'
    New-Item -ItemType Directory -Force $dir | Out-Null
    Move-Item -LiteralPath $file -Destination (Join-Path $dir 'claude.exe') -Force
    "Claude Code $v"
}

function Install-KeePassXC {
    $rel = Invoke-RestMethod 'https://api.github.com/repos/keepassxreboot/keepassxc/releases/latest' -Headers @{ 'User-Agent' = 'usb-kit-setup' }
    $asset = $rel.assets | Where-Object { $_.name -match '^KeePassXC-[\d.]+-x64\.zip$' } | Select-Object -First 1
    if (-not $asset) { throw 'The KeePassXC portable zip was not found in the latest release.' }
    $zip = Get-Verified $asset.browser_download_url $asset.name ("$($asset.digest)" -replace '^sha256:', '')
    $src = Expand-App $zip 'KeePassXC'
    $oldConfig = Join-Path $Apps 'KeePassXC\config'
    if (Test-Path -LiteralPath $oldConfig) { Copy-Item -LiteralPath $oldConfig -Destination $src -Recurse -Force }
    Install-Folder $src 'KeePassXC'
    "KeePassXC $($rel.tag_name)"
}

function Install-Python {
    $zip = Get-Verified $PyUrl "python-$PyVersion.zip" $PySha
    $src = Expand-App $zip 'python'
    # Relative line, so scripts can import each other on any drive letter.
    $pth = Get-ChildItem -LiteralPath $src -Filter 'python*._pth' | Select-Object -First 1
    Add-Content -LiteralPath $pth.FullName -Value '..\..\scripts' -Encoding ASCII
    Install-Folder $src 'python'
    "Python $PyVersion"
}

function Install-Firefox {
    $exe = Join-Path $Apps 'FirefoxPortable\FirefoxPortable.exe'
    if (Test-Path -LiteralPath $exe) { return 'Firefox Portable is already here (it updates itself)' }
    Write-Host '  PortableApps.com does not allow script downloads, so this one needs you:'
    Write-Host '   1. Your browser opens the official page. Click Download.'
    Write-Host '   2. Run the file you downloaded.'
    Write-Host '   3. When it asks for a destination folder, use exactly:'
    Write-Host "      $(Join-Path $Apps 'FirefoxPortable')" -ForegroundColor Cyan
    Start-Process 'https://portableapps.com/apps/internet/firefox_portable'
    Read-Host '  Press Enter here when the installer has finished' | Out-Null
    if (-not (Test-Path -LiteralPath $exe)) { throw "Firefox Portable was not found at $exe" }
    'Firefox Portable'
}

$list = if ($Only) { $Only } else { 'Claude', 'KeePassXC', 'Python', 'Firefox' }
if ($NoFirefox) { $list = @($list | Where-Object { $_ -ne 'Firefox' }) }

New-Item -ItemType Directory -Force $Apps, $Tmp, (Join-Path $Kit 'scripts') | Out-Null
$failed = 0
try {
    foreach ($app in $list) {
        Write-Host "`n[$app]" -ForegroundColor Cyan
        try { Write-Host "  Ready: $(& "Install-$app" | Select-Object -Last 1)" -ForegroundColor Green }
        catch { $failed++; Write-Host "  Failed: $($_.Exception.Message)" -ForegroundColor Red }
    }
}
finally { Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue }

if ($failed) { Write-Host "`n$failed app(s) failed. Run Setup again to retry." -ForegroundColor Yellow; exit 1 }
Write-Host "`nAll done." -ForegroundColor Green
exit 0
