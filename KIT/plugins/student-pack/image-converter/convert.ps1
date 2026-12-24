# Changes the type and size of pictures, with the parts that come with Windows. The originals are never touched.
. "$env:KIT_TOOLS\plugin-tools.ps1"
Add-Type -AssemblyName System.Drawing

$types = [ordered]@{ jpg = 'Jpeg'; png = 'Png'; gif = 'Gif'; bmp = 'Bmp'; tiff = 'Tiff' }

function Convert-One($file, $type, $most, $to) {
    # Returns the new file. Turned photos are put upright. Place and camera details are left out of the new file.
    $bytes = New-Object IO.MemoryStream (, [IO.File]::ReadAllBytes($file))
    $img = $null; $new = $null; $g = $null
    try {
        try { $img = [Drawing.Image]::FromStream($bytes) } catch { throw 'Windows cannot open this kind of picture' }
        if ($img.PropertyIdList -contains 0x0112) {
            $turn = switch ($img.GetPropertyItem(0x0112).Value[0]) { 2 { 'RotateNoneFlipX' } 3 { 'Rotate180FlipNone' } 4 { 'RotateNoneFlipY' } 5 { 'Rotate90FlipX' } 6 { 'Rotate90FlipNone' } 7 { 'Rotate270FlipX' } 8 { 'Rotate270FlipNone' } }
            if ($turn) { $img.RotateFlip($turn) }
        }
        $k = if ($most) { [Math]::Min(1.0, $most / [Math]::Max($img.Width, $img.Height)) } else { 1 }
        $w = [Math]::Max(1, [int]($img.Width * $k)); $h = [Math]::Max(1, [int]($img.Height * $k))
        $new = New-Object Drawing.Bitmap $w, $h
        $g = [Drawing.Graphics]::FromImage($new)
        if ($type -in 'jpg', 'bmp') { $g.Clear([Drawing.Color]::White) }      # these two have no see-through parts
        $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'
        $g.DrawImage($img, (New-Object Drawing.Rectangle 0, 0, $w, $h))
        $base = [IO.Path]::GetFileNameWithoutExtension($file); $out = Join-Path $to "$base.$type"
        for ($i = 2; Test-Path -LiteralPath $out; $i++) { $out = Join-Path $to "$base ($i).$type" }
        if ($type -eq 'jpg') {
            $codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
            $set = New-Object Drawing.Imaging.EncoderParameters 1
            $set.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]88)
            $new.Save($out, $codec, $set)
        } else { $new.Save($out, [Drawing.Imaging.ImageFormat]::($types[$type])) }
        @{ file = $out; w = $w; h = $h }
    } finally { foreach ($x in $g, $new, $img, $bytes) { if ($x) { $x.Dispose() } } }
}

Show-Title 'Image converter'
Say 'Opens JPG, PNG, GIF, BMP and TIFF. Windows cannot open WEBP or HEIC this way.'
Say 'Your old pictures stay as they are. The new ones do not hold the place or camera of a photo.' 'dim'
$from = Ask-Path 'Drag a picture, or a folder of pictures, here and press Enter'
$folder = Test-Path -LiteralPath $from -PathType Container
$files = @(if ($folder) { Get-ChildItem -LiteralPath $from -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|gif|bmp|tiff?)$' } | ForEach-Object { $_.FullName } } else { $from })
if (-not $files) { Say 'There are no pictures I can open in that folder.' 'red'; exit 0 }
Say "$($files.Count) picture$(if ($files.Count -ne 1) { 's' })." 'accent'
do { $type = (Ask 'To which type? jpg, png, gif, bmp or tiff. Enter = jpg').ToLower().TrimStart('.'); if (-not $type) { $type = 'jpg' }; if ($type -eq 'jpeg') { $type = 'jpg' }; if ($type -eq 'tif') { $type = 'tiff' } } until ($types.Contains($type))
$most = 0
do { $a = Ask 'Longest side in pixels, such as 1600. Enter = keep the size' } until (-not $a -or ([int]::TryParse($a, [ref]$most) -and $most -ge 1 -and $most -le 20000))
$to = Join-Path $(if ($folder) { $from } else { Split-Path $from }) 'converted'
New-Item -ItemType Directory -Force $to | Out-Null
Say
$done = 0; $was = 0L; $now = 0L
foreach ($f in $files) {
    $name = Split-Path -Leaf $f
    try {
        $r = Convert-One $f $type $most $to
        $a = (Get-Item -LiteralPath $f).Length; $b = (Get-Item -LiteralPath $r.file).Length; $was += $a; $now += $b; $done++
        if ($done -le 15) { Say "$(Split-Path -Leaf $r.file)   $($r.w) x $($r.h)   $([Math]::Ceiling($a / 1KB)) KB to $([Math]::Ceiling($b / 1KB)) KB" }
    } catch { Say "Skipped $name`: $($_.Exception.Message)" 'highlight' }
}
if ($done -gt 15) { Say "... and $($done - 15) more" 'dim' }
Say
Say "$done of $($files.Count) done. $([Math]::Round($was / 1MB, 1)) MB became $([Math]::Round($now / 1MB, 1)) MB." 'green'
Say "They are in $to"
