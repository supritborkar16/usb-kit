# The page while files are saved, compared or put back. It only shows: the engine does the work on another thread. pcbackup.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

function Get-PcbRunRows($run, $parts, $marks) {
    # Each part of the backup: how far it is. $marks = where each part starts, in bytes and in files.
    $bad = @{}; for ($i = 0; $i -lt $run.Notes.Count; $i++) { $n = $run.Notes[$i]; if ($n.Kind -in 'fail', 'cloud') { $bad[$n.Part] = 1 + $bad[$n.Part] } }
    $last = $run.PartNow -eq 'Last check' -or ($run.Finished -and $run.State -eq 'done')
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $m = $marks[$i]; $no = $i + 1; $x = $bad[$parts[$i].Name]; $row = @{ name = $parts[$i].Name; bytes = $m.bytes; files = $m.files; share = 0.0; kind = 'wait'; text = 'waiting' }
        if ($last -or $run.PartNo -gt $no) { $row.share = 1.0; $row.kind = if ($x) { 'bad' } elseif (-not $m.files) { 'none' } else { 'saved' }; $row.text = if ($x) { "saved, not $x" } elseif ($m.files) { 'saved' } else { 'nothing to save' } }
        elseif ($run.PartNo -eq $no) { $row.kind = 'now'; $row.share = if ($m.bytes) { [Math]::Max(0.0, [Math]::Min(1.0, ($run.Bytes - $m.from) / $m.bytes)) } else { 0.0 }; $row.text = "$([Math]::Floor($row.share * 100))% done" }
        $row
    }
}
function Get-PcbRunBar($wide, $share) { $n = [Math]::Max(0, [Math]::Min(2 * $wide, [int](2 * $wide * $share))); $k = [int][Math]::Floor($n / 2); "$($C.highlight)$($C.bar)$($Block * $k)$(if ($n % 2) { $PcbHalf })$(' ' * [Math]::Max(0, $wide - $k - $n % 2))$($C.black)" }
function Show-PcbRun($run, $title, $speed, $parts) {
    # Esc stops after the block of the moment. With $parts there is a line for each part, which turns to saved.
    $page = New-ListPage $title; $clock = [Diagnostics.Stopwatch]::StartNew(); $stop = $false; $ask = $false; $show = 0.0; $rate = 0.0; $seenAt = 0.0; $seenBytes = [long]0; $seenOld = [long]0
    $verb = if ($parts) { 'Saving' } elseif ($title -like 'Compar*') { 'Comparing' } else { 'Putting back' }; $marks = @(); $from = [long]0
    foreach ($p in $parts) { $b = [long]0; $f = [long]0; foreach ($r in $p.Roots) { if (-not $r.Off) { $b += $r.Bytes; $f += $r.Count } }; $marks += @{ from = $from; bytes = $b; files = $f }; $from += $b }
    $over = $false
    while (-not $over) {
        $over = $run.Finished; if ($over -and $run.State -ne 'done') { return }      # one last picture when all is done
        [void](Start-PcbFrame $page); $wide = Get-PcbWide; $high = [Math]::Max(12, [Console]::WindowHeight - 6); $t = $clock.Elapsed.TotalSeconds
        $share = if ($run.Total) { [Math]::Min(1.0, $run.Bytes / $run.Total) } elseif ($run.TotalFiles) { $run.Files / $run.TotalFiles } else { 0.0 }
        $show = if (-not $over -and $Set.animations -and $share -gt $show) { [Math]::Min($share, $show + [Math]::Max(0.002, ($share - $show) * 0.35)) } else { $share }
        if ($t - $seenAt -ge 1) {      # files that were on the drive already go by without copying, so they do not count as speed
            if ($run.Old -eq $seenOld -and $run.Bytes -gt $seenBytes) { $v = ($run.Bytes - $seenBytes) / ($t - $seenAt); $rate = if ($rate) { $rate * 0.6 + $v * 0.4 } else { $v } }; $seenAt = $t; $seenBytes = $run.Bytes; $seenOld = $run.Old
        }
        $left = 'working out the time'
        if ($speed -and $t -gt 4) {      # what the drive really does, compared with what was expected of it
            $guess = { param($b, $f) $b / $speed[0] + $f * $speed[1] }; $did = & $guess $run.CopiedBytes $run.Copied
            $factor = if ($did -gt 2) { [Math]::Max(0.1, $t / $did) } else { 1 }
            $left = "$(Format-Span ((& $guess ($run.Total - $run.Bytes) ($run.TotalFiles - $run.Files)) * $factor)) left"
        } elseif (-not $speed) { $left = "$([int]$t) s so far" }
        $bad = $run.Notes.Count; $big = $high -ge 30 -and $wide -ge 70; $pct = [int][Math]::Floor($show * 100); $out = New-Object Collections.Generic.List[string]
        $facts = @("$($C.white)$verb$(if ($parts -and $run.PartNow) { ": $(Get-Cut $run.PartNow 40)" })", "$($C.text)$('{0:N0}' -f $run.Files) of $(Format-Many $run.TotalFiles)", "$(Format-Size $run.Bytes) of $(Format-Size $run.Total)", "$left$(if ($rate) { "     $(Format-Size $rate) a second" })")
        if ($big) {
            $word = Get-BigWord "$pct"; $w = $word[0].Length + 4; $say = @("$($C.dim)PERCENT DONE") + $facts + @("$($C.highlight)$(if ($bad) { "$(Format-Many $bad) with a note so far. The list comes at the end." })")
            for ($i = 0; $i -lt 6; $i++) { $out.Add("$($C.accent)$($word[$i])$(' ' * [Math]::Max(0, 30 - $word[$i].Length))$($say[$i])") }
            $out.Add(''); $out.Add((Get-PcbRunBar $wide $show)); $out.Add((Get-PcbRunBar $wide $show))
        } else {
            $out.Add($facts[0]); $out.Add("$(Get-PcbRunBar ([Math]::Max(10, $wide - 11)) $show)$($C.white)  $pct% done"); $out.Add("$($facts[1])     $($facts[2])"); $out.Add("$($C.text)$($facts[3])$(if ($bad) { "     $($C.highlight)$(Format-Many $bad) with a note" })")
        }
        $out.Add(''); $now = $run.Now; $w = $wide - 5; if ($now.Length -gt $w) { $now = $now.Substring(0, 12) + '...' + $now.Substring($now.Length - $w + 15) }; $out.Add("$($C.dim)Now  $($C.text)$($now -replace '[\x00-\x1f\x7f-\x9f]', ' ')"); $out.Add('')
        $foot = @("$($C.text)$(Get-Cut 'You can walk away. Keep the lid open, the charger in and the drive connected.' $wide)", $(if ($ask) { "$($C.highlight)$(Get-Cut 'Stop now?  Y = stop. What is done stays, and you can go on later. Any other key = go on' $wide)" } elseif ($stop) { "$($C.highlight)Stopping..." } else { Get-PcbKeys @('Esc', 'stop. You can go on later from where it was') $wide }))
        if ($parts) {
            $rows = @(Get-PcbRunRows $run $parts $marks); $room = [Math]::Max(1, $high - $out.Count - $foot.Count - 1); $cols = [Math]::Max(1, [Math]::Min([int][Math]::Floor($wide / 62), [int][Math]::Ceiling($rows.Count / $room))); $w = [int][Math]::Floor(($wide - 4 * ($cols - 1)) / $cols)
            $first = if ($rows.Count -gt $room * $cols) { [Math]::Max(0, [Math]::Min($run.PartNo - 1 - [int]($room / 2), $rows.Count - $room * $cols)) } else { 0 }; $tall = [Math]::Min($room, [int][Math]::Ceiling($rows.Count / $cols)); $bar = [Math]::Max(0, [Math]::Min(80, $w - 72)); if ($bar -lt 8) { $bar = 0 }
            for ($i = 0; $i -lt $tall; $i++) {
                $out.Add((-join $(for ($c1 = 0; $c1 -lt $cols; $c1++) {
                    $k = $first + $c1 * $tall + $i; if ($k -ge $rows.Count) { continue }; $r = $rows[$k]; $on = $r.kind -eq 'now'; $paint = switch ($r.kind) { 'saved' { $C.green } 'bad' { $C.red } 'now' { $C.highlight } default { $C.dim } }
                    $sign = if ($on) { $Arrow } else { $PcbSigns[$r.kind] }; $name = [Math]::Max(8, [Math]::Min(44, $w - 2 - 18 - 10 - $(if ($bar) { $bar + 2 } else { 0 })))
                    "$(if ($c1) { "$($C.black)    " })$(Get-PcbPad "$(if ($on) { $C.bar })$paint$sign $(if ($on -or $r.share) { $C.white } else { $C.dim })$(Get-PcbFit $r.name $name)$($C.text)$($(if ($r.files) { Format-Size $r.bytes } else { '' }).PadLeft(9)) $paint$(Get-PcbFit $r.text 18)$(if ($bar -and $on) { "  $(Get-PcbRunBar $bar $r.share)" })" $w)"
                })))
            }
        }
        while ($out.Count -lt $high - $foot.Count) { $out.Add('') }; if ($out.Count -gt $high - $foot.Count) { $out.RemoveRange($high - $foot.Count, $out.Count - $high + $foot.Count) }; foreach ($l in $foot) { $out.Add($l) }
        Show-PcbLines $page $out $wide
        while ([Console]::KeyAvailable) { $k = [Console]::ReadKey($true); if ($ask) { if ($k.Key -eq 'Y') { $run.Stop = $true; $stop = $true }; $ask = $false } elseif ($k.Key -eq 'Escape' -and -not $stop) { $ask = $true } }
        if (-not $over) { Start-Sleep -Milliseconds 100 } elseif ($Set.animations -and $parts) { $clock.Restart(); while ($clock.ElapsedMilliseconds -lt 900 -and -not [Console]::KeyAvailable) { Start-Sleep -Milliseconds 30 } }
    }
}
