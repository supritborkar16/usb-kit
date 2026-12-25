# Finding a file or folder by name, to add it to the PC backup. pcbackup.ps1 loads this file.
# It reads names and sizes only, never what is in a file. Keep this file plain ASCII.

function Start-PcbSearch($base) {
    # The names on this PC are read once and kept while PC backup is open, so every next search is instant.
    if ($script:PcbSearch -and ([DateTime]::Now - $script:PcbSearch.Born).TotalMinutes -lt 10) { return $script:PcbSearch }
    if ($script:PcbSearch) { $script:PcbSearch.Quit() }
    $w = Get-PcbPlaces; $roots = @($w.Documents, $w.Desktop, $w.Downloads, $w.Pictures, $w.Music, $w.Videos | Where-Object { $_ -and -not "$_\".StartsWith("$($w.Profile)\", [StringComparison]::OrdinalIgnoreCase) }); $roots = @($w.Profile) + $roots; $not = @($base, (Join-Path $Top $PcbFolder))
    if ($w.Profile -eq $env:USERPROFILE) {      # not in tests
        foreach ($d in [IO.DriveInfo]::GetDrives()) { $r = $d.RootDirectory.FullName; if ($d.DriveType -eq 'Fixed' -and $d.IsReady -and $r.TrimEnd('\') -ne $Drive) { $roots += $r; $not += @('Windows', 'Program Files', 'Program Files (x86)', 'ProgramData', 'Recovery', 'PerfLogs', 'Windows.old', '$WinREAgent' | ForEach-Object { "$r$_" }) } }
    }
    $script:PcbSearch = New-Object KitPcSearch ([string[]]$roots), ([string[]]$not), ([string[]]@('AppData')); $script:PcbSearch
}
function Get-PcbInside($all, $path) {
    # The ticked row that saves this place already, or nothing.
    foreach ($p in $all) { if ($p.on -and -not $p.own) { foreach ($r in $p.scan.Roots) { if (-not $r.Only) {
        $top1 = "$($r.Path.TrimEnd('\'))\"; if ("$path\".StartsWith($top1, [StringComparison]::OrdinalIgnoreCase)) { $n = "$path\".Substring($top1.Length).Split('\')[0]; if (-not @($r.Not | Where-Object { $n -like $_ }).Count) { return $p.name } }
    } } } }
}
function Show-PcbFind($cfg, $all, $base) {
    $page = New-ListPage 'Find a file or folder'; $find = Start-PcbSearch $base; $find.Ask(''); $text = ''; $say = ''; $inside = @{}; $first = 0
    try {
        while ($true) {
            $size = Start-PcbFrame $page; $wide = Get-PcbWide; $high = [Console]::WindowHeight
            $hits = $find.Hits(); $busy = $find.Busy; if ($page.at -gt 0 -and $mine) { $i = [array]::IndexOf($hits, $mine); if ($i -ge 0) { $page.at = $i } }; $page.at = [Math]::Max(0, [Math]::Min($page.at, $hits.Count - 1)); $picked = @{}; foreach ($f in $cfg.folders) { $picked[$f.path] = $f.id }
            $out = New-Object Collections.Generic.List[string]
            $out.Add("$($C.highlight)Name: $($C.white)$(if ($text.Length -gt $wide - 9) { $text.Substring($text.Length - $wide + 9) } else { $text })$($C.highlight)_")
            $n = "$('{0:N0}' -f $hits.Count)$(if ($hits.Count -ge [KitPcSearch]::Max) { ' or more' }) found"; $read = '{0:N0}' -f $find.Read
            $out.Add("$($C.dim)$(Get-Cut $(if (-not $text) { 'Type a part of a name. Two words = both are in it. With a \ it looks at the whole path.' } elseif ($busy) { "Looking... $n, $read names read.   Esc = stop" } elseif ($find.Pause) { "Stopped. $n in the first $read names. Type to go on." } else { "$n.   $read names on this PC, without Windows, programs and caches." }) $wide)")
            $out.Add('')
            $room = [Math]::Max(3, $high - 6 - 3 - 5); $page.room = $room; $first = [Math]::Max(0, [Math]::Min([Math]::Max([Math]::Min($first, $page.at), $page.at - $room + 1), [Math]::Max(0, $hits.Count - $room)))
            $nameWide = [Math]::Max(20, [int]($wide * 0.4)); $pathWide = $wide - 6 - $nameWide - 11
            for ($i = $first; $i -lt $first + $room; $i++) {
                if ($i -ge $hits.Count) { $out.Add(''); continue }
                $h = $hits[$i]; $path = $h.Path; $where = Split-Path $path; if (-not $inside.ContainsKey($path)) { $inside[$path] = Get-PcbInside $all $path }
                $mark = if ($picked[$path]) { '[x]' } elseif ($inside[$path]) { ' + ' } else { '[ ]' }; if ($where.Length -gt $pathWide) { $where = '...' + $where.Substring($where.Length - $pathWide + 3) }
                $out.Add("$(if ($i -eq $page.at) { "$($C.bar)$($C.highlight)$Arrow " } else { '  ' })$($C.accent)$mark $($C.white)$((Get-Cut "$($h.Name)$(if ($h.Folder) { '\' })" $nameWide).PadRight($nameWide))$($C.text)$((Format-Size $h.Size).PadLeft(9))  $($C.dim)$($where -replace '[\x00-\x1f\x7f-\x9f]', ' ')")
            }
            $out.Add("$($C.dim)$(if ($hits.Count) { "$($page.at + 1) of $($hits.Count).   [x] = you added it     + = a row that is on saves it already" })")
            $h = if ($hits.Count) { $hits[$page.at] }; $mine = $h; $now = if ($say) { $say } elseif ($h) { "$($h.Path)$(if ($inside[$h.Path]) { "   Saved with $($inside[$h.Path])." })" } elseif ($text -and -not $busy) { 'No name like that was found.' } else { '' }
            $l = @(Get-Wrapped $now $wide); $paint = if ($say) { $C.highlight } else { $C.text }; $out.Add("$paint$($l[0])"); $out.Add("$paint$(Get-Cut "$($l[1..9] -join ' ')" $wide)")
            $out.Add("$($C.highlight)$(Get-Cut "Up, Down = choose     Enter = add or take off     Esc = $(if ($busy) { 'stop' } else { 'back' })" $wide)")
            Show-PcbLines $page $out $wide
            Exit-Jump; $clock = [Diagnostics.Stopwatch]::StartNew(); $seen = "$($find.Hits().Count)$busy$($find.Read)"
            while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) { if ($clock.ElapsedMilliseconds -gt 200) { $clock.Restart(); if ($seen -ne "$($find.Hits().Count)$($find.Busy)$($find.Read)") { break } }; Start-Sleep -Milliseconds 10 }
            $asked = $text
            while ([Console]::KeyAvailable) {
                $k = [Console]::ReadKey($true); if (Test-PaletteKey $k) { Open-Palette; continue }; $say = ''; $many = [Math]::Max(1, $hits.Count)
                switch ($k.Key) {
                    'Escape' { if ($find.Busy -and $text -eq $asked) { $find.Pause = $true } else { return } }
                    'UpArrow' { $page.at = ($page.at + $many - 1) % $many } 'DownArrow' { $page.at = ($page.at + 1) % $many }
                    'PageUp' { $page.at = [Math]::Max(0, $page.at - $room) } 'PageDown' { $page.at += $room }
                    'Backspace' { if ($text) { $text = if ($k.Modifiers -band [ConsoleModifiers]::Control) { '' } else { $text.Substring(0, $text.Length - 1) } } }
                    'Enter' {
                        if ($text -ne $asked -or -not $hits.Count) { break }
                        $h = $hits[[Math]::Min($page.at, $hits.Count - 1)]; $path = $h.Path
                        if ($picked[$path]) { Remove-PcbPick $cfg $picked[$path]; $picked.Remove($path); $say = "$($h.Name) is off the list again." }
                        else {
                            $why = if ("$path\" -like "$($env:SystemRoot)\*") { 'that is Windows itself' } else { [KitPc]::WhyNot($path) }
                            if ($why) { $say = "$($h.Name) is not added: $why." } else { Add-PcbPick $cfg $all $path -File:(-not $h.Folder); $picked[$path] = $cfg.folders[-1].id; $say = "$($h.Name) is added to the list, switched on.$(if ($h.Folder) { ' Caches, passwords and sign-ins in it stay out.' })" }
                        }
                    }
                    default { if ([int]$k.KeyChar -ge 32 -and [int]$k.KeyChar -ne 127 -and $text.Length -lt 200) { $text += $k.KeyChar } }
                }
            }
            if ($page.at -lt $hits.Count -and $page.at -ge 0) { $mine = $hits[$page.at] }
            if ($text -ne $asked) { $page.at = 0; $first = 0; $find.Ask($text) }
        }
    } finally { $find.Pause = $true }
}
