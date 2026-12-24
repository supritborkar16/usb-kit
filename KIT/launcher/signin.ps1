# One sign-in screen for every feature that needs an AI agent. agents.ps1 loads this file.
# The kit has its own logins, in KIT\data. It never looks at the logins of the PC.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$SignOutFile = Join-Path $Data 'signed-out.json'     # who was signed out, when and why. No secrets in it.
# The words each program uses for signing in. An agent file can bring its own: "signin": ["login"].
$SignInWords = @{ claude = 'auth login'; codex = '-c cli_auth_credentials_store=file login'; grok = 'login' }

function Get-SignInWords($a) { if ($a.raw.signin) { @($a.raw.signin) -join ' ' } else { $SignInWords[$a.id] } }

function Test-Login($a) {
    # Is there a login that can work? Claude can leave its login file behind with nothing useful in it, and then says "Not logged in".
    # Only looks at the file in the kit. Whether the company still accepts the login shows when it is used.
    $files = @(Get-LoginFiles $a)
    if (-not $files -or $a.id -ne 'claude') { return [bool]$files }
    try { $text = [IO.File]::ReadAllText($files[0]) } catch { return $true }      # in use by another program: let Claude decide
    try { $j = $text | ConvertFrom-Json } catch { return $false }
    if (-not $j) { return $false }
    if ($j.claudeAiOauth) { return [bool]($j.claudeAiOauth.accessToken -or $j.claudeAiOauth.refreshToken) }
    # Only logins of add-ons, or nothing at all. Anything else may be a newer kind of login, so that counts.
    [bool]@($j.PSObject.Properties | Where-Object { $_.Name -notin 'mcpOAuth', 'claudeAiOauth' })
}

function Get-LoginState($a) {
    # missing = not on the stick, in = has a login, free = needs none that the kit knows of, out = has to sign in.
    if (-not (Test-Agent $a)) { 'missing' }
    elseif (Test-Login $a) { 'in' }
    elseif (-not $a.raw.login -or "$($a.raw.account)" -like 'no account*') { 'free' }
    else { 'out' }
}

function Save-SignOut($ids, $why) {
    # Remembers the reason, so the next sign-in can say it. With no reason, it forgets the old one.
    try {
        $list = @(Read-Json $SignOutFile | Where-Object { $ids -notcontains $_.id })
        if (-not $why -and -not (Test-Path -LiteralPath $SignOutFile)) { return }
        if ($why) { $list += @($ids | ForEach-Object { [pscustomobject]@{ id = $_; why = $why; at = [DateTime]::Now.ToString('s') } }) }
        Write-Json $SignOutFile $list
    } catch { }     # only a note: never a reason to stop
}

function Get-SignOutLine($a) {
    $n = @(Read-Json $SignOutFile | Where-Object { $_.id -eq $a.id })[-1]; $when = [DateTime]::MinValue
    if (-not $n) { if (@(Get-LoginFiles $a) -and -not (Test-Login $a)) { "The saved $($a.name) login stopped working, so you need to sign in again." }; return }
    $at = if ([DateTime]::TryParse("$($n.at)", [ref]$when)) { " on $($when.ToString('d MMM, HH:mm', [Globalization.CultureInfo]::InvariantCulture))" }
    switch ($n.why) {
        'lockdown' { "Lockdown signed you out$at. It does that on purpose." }
        'locker'   { "You put your logins in the Locker$at. Take them out there (T, then K), or sign in again." }
        'stay'     { '"Stay signed in" is off, so the kit signs you out each time. Turn it on in Settings (4).' }
        default    { "You signed out in Settings$at." }
    }
}

function Request-Agent($what, [switch]$ClaudeOnly, [switch]$Expired) {
    # The sign-in screen. Returns an agent that is ready to use. Esc goes back.
    # It is drawn on the terminal's second screen, so afterwards the page you were on is there again, as you left it.
    $row = $script:Row0; $col = $script:Col0
    Out-Raw "$E[?1049h"
    try {
        $at = -1; $problem = ''
        while ($true) {
            $all = @(Get-Agents)
            $all = @($all | Where-Object { $_.id -eq 'claude' }) + @($all | Where-Object { $_.id -ne 'claude' -and (Test-Agent $_) })
            if (-not $all) { throw "No usable agent files were found in $AgentDir. $script:AgentProblem" }
            foreach ($a in $all) {
                $a.state = Get-LoginState $a
                if ($Expired -and $a.id -eq 'claude' -and $a.state -eq 'in') { $a.state = 'old' }
                $a.can = -not $ClaudeOnly -or $a.id -eq 'claude'
            }
            if ($at -lt 0) { $at = if ($ClaudeOnly) { 0 } else { [Math]::Max(0, [array]::IndexOf(@($all | ForEach-Object { $_.id }), (Get-Agent).id)) } }
            $at = [Math]::Min($at, $all.Count - 1)
            $w = [Math]::Max(30, [Math]::Min(94, [Console]::WindowWidth - 5)); $size = Get-Size
            Show-Page 'Sign in'
            Out-Wrapped $(if ($ClaudeOnly) { "$what needs Claude. Sign in, and you carry on where you were." } else { "$what needs an AI agent. Pick one, and you carry on where you were." })
            $why = if ($Expired) { 'The Claude login on this stick no longer works, so you need to sign in again.' } else { Get-SignOutLine $all[$at] }
            if ($why) { Out-Wrapped $why $C.highlight }
            Say-Line
            $top = [Console]::CursorTop + 1
            Out-Raw ("`r`n" * ($all.Count + 4))
            $notes = @(
                if ($Set.staySignedIn) { 'Sign in once. It lasts, also on other PCs, until you sign out or use Lockdown.' } elseif ($why -notlike '"Stay*') { '"Stay signed in" is off in Settings, so you will be asked again next time.' }
                'The kit keeps its own logins, so being signed in on this PC does not count.'
                if (-not $ClaudeOnly) { 'The one you pick becomes your agent. More agents: Settings (4).' }
            )
            # Only as many notes as fit: a page that scrolls would put the list in the wrong place.
            $room = [Console]::WindowHeight - $top - $all.Count - 5 - $(if ($problem) { 3 } else { 0 })
            foreach ($n in $notes) { $room -= [Math]::Ceiling($n.Length / ($w - 6)); if ($room -lt 0) { break }; Out-Wrapped $n $C.dim }
            if ($problem) { Say-Line; Out-Wrapped $problem $C.red; $problem = '' }
            Clear-Keys
            $go = $null
            while (-not $go) {
                $out = "$E[?25l"
                for ($i = 0; $i -lt $all.Count; $i++) {
                    $a = $all[$i]; $on = $i -eq $at
                    $state, $paint = switch ($a.state) { 'in' { 'signed in', $C.green } 'free' { 'no login needed', $C.green } 'old' { 'login ran out', $C.highlight } 'missing' { 'not on this stick', $C.red } default { 'not signed in', $C.highlight } }
                    $extra = if (-not $a.can) { 'Cannot do this. Use it in AI agent (1) or the Workshop' } else { '' }
                    $name = (Get-Cut $a.name 14).PadRight(16); $state = $state.PadRight(19); $left = [Math]::Max(0, $w - 39)
                    if ($extra.Length -gt $left) { $extra = if ($left -ge 15) { 'cannot do this' } else { '' } }
                    $out += "$E[$($top + $i);1H  $(if ($on) { "$($C.bar)$($C.highlight)$Arrow" } else { ' ' })  $(if ($a.can) { $C.white } else { $C.dim })$name$(if ($a.can) { $paint } else { $C.dim })$state$($C.dim)$($extra.PadRight($left))$($C.black)"
                }
                $a = $all[$at]; $fox = $a.can -and $a.id -eq 'claude' -and $a.state -in 'out', 'old' -and (Test-Path -LiteralPath $Apps['Firefox'] -PathType Leaf)
                $hint = if (-not $a.can) { 'Move to Claude' } else { switch ($a.state) { 'missing' { 'Enter = download it' } { $_ -in 'in', 'free' } { 'Enter = use it' } default { if (Get-SignInWords $a) { 'Enter = sign in' } else { 'Enter = open it, it asks you to sign in' } } } }
                $more = if ($fox) { 'Not your PC? F = sign in with the Firefox on this stick.' } elseif ($a.can -and $a.state -in 'out', 'old') { 'Not your PC? Sign out in its browser afterwards.' } else { '' }
                $line = "$hint$(if ($all.Count -gt 1) { '     Up / Down = move' })     Esc = back"
                $out += "$E[$($top + $all.Count + 1);1H  $($C.highlight)$((Get-Cut $line $w).PadRight($w))$E[$($top + $all.Count + 2);1H  $($C.dim)$((Get-Cut $more $w).PadRight($w))$($C.text)"
                Out-Raw $out
                while (-not [Console]::KeyAvailable -and $size -eq (Get-Size)) { Start-Sleep -Milliseconds 25 }
                if (-not [Console]::KeyAvailable) { break }      # the window changed size: draw it again
                $k = [Console]::ReadKey($true)
                if ($k.Key -eq 'Escape' -or $k.KeyChar -eq '0') { Exit-Back }
                elseif ($k.Key -in 'UpArrow', 'DownArrow') {
                    $at = ($at + $(if ($k.Key -eq 'UpArrow') { $all.Count - 1 } else { 1 })) % $all.Count
                    if (-not $Expired -and (Get-SignOutLine $all[$at]) -ne $why) { break }      # another agent, another reason
                }
                elseif ($a.can -and ($k.Key -eq 'Enter' -or ($fox -and "$($k.KeyChar)" -eq 'f'))) { $go = $a }
            }
            if (-not $go) { continue }
            if ($go.state -eq 'missing') { try { Install-Agent $go } catch [KitBack] { }; continue }
            if ($go.state -in 'out', 'old' -and (Get-SignInWords $go)) {
                Show-Page "Sign in to $($go.name)"
                try { $done = Invoke-Login $go $(if ("$($k.KeyChar)" -eq 'f') { $Apps['Firefox'] }) } catch [KitBack] { continue }
                if (-not $done) { $problem = 'The sign-in did not finish. Is this PC online? You can try again.'; continue }
                Say-Line 'Signed in. Taking you back...' $C.green
                Start-Sleep -Milliseconds 900
            }
            if ($go.state -ne 'out') { Save-SignOut @($go.id) $null }
            if (-not $ClaudeOnly -and $go.id -ne (Get-Agent).id) { $Set.agent = $go.id; Save-Settings }
            return $go
        }
    } finally {
        Out-Raw "$E[?1049l$($C.black)$($C.text)$E[?25h"
        $script:Row0 = $row; $script:Col0 = $col
        $Host.UI.RawUI.WindowTitle = 'My USB Kit'      # the sign-in program changes it
    }
}

function Invoke-Login($a, $browser) {
    # Runs the agent's own sign-in, which opens the browser. The kit only passes on a code if you paste one. $true when it worked.
    Write-AgentFiles $a
    Say-Line 'Your browser opens now. Sign in there, then come back to this window. Esc = stop.'
    Say-Line
    $before = @(Get-LoginFiles $a | ForEach-Object { [IO.File]::GetLastWriteTimeUtc($_).Ticks }) -join ','
    $info = New-Object Diagnostics.ProcessStartInfo $a.exe, (Get-SignInWords $a)
    $info.WorkingDirectory = $Tmp; $info.UseShellExecute = $false; $info.RedirectStandardInput = $true
    $script:Opened = $null; $old = $env:BROWSER
    try {
        if ($browser) { $env:BROWSER = $browser }
        Invoke-WithAgentEnv $a 'ask' { $script:Opened = [Diagnostics.Process]::Start($info) }
    } finally { $env:BROWSER = $old }
    $p = $script:Opened; $code = New-Object Text.StringBuilder; $stopped = $false
    try {
        while (-not $p.WaitForExit(60)) {
            while ([Console]::KeyAvailable) {
                $k = [Console]::ReadKey($true); $add = ''
                if ($k.Key -eq 'Escape') { $stopped = $true; $p.Kill(); [void]$p.WaitForExit(3000); break }
                elseif ($k.Key -eq 'Enter') {
                    if (-not $code.Length) { continue }
                    $bytes = $Utf8.GetBytes("$code`n"); [void]$code.Clear(); Out-Raw "`r`n"
                    try { $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.BaseStream.Flush() } catch { }
                }
                elseif ($k.Key -eq 'Backspace') { if ($code.Length) { [void]$code.Remove($code.Length - 1, 1); Out-Raw "`b `b" } }
                elseif ($k.Key -eq 'V' -and $k.Modifiers -band [ConsoleModifiers]::Control) {
                    try { Add-Type -AssemblyName System.Windows.Forms; $add = [Windows.Forms.Clipboard]::GetText().Trim() -replace '[\x00-\x1f\x7f]', '' } catch { }
                }
                elseif ([int]$k.KeyChar -gt 32) { $add = "$($k.KeyChar)" }
                if ($add) { [void]$code.Append($add); Out-Raw ('*' * $add.Length) }
            }
        }
    } finally {
        # Also when this window is interrupted: never leave a sign-in waiting in the background.
        if (-not $p.HasExited) { try { $p.Kill() } catch { } }
        $worked = -not $stopped -and $p.HasExited -and $p.ExitCode -eq 0
        $p.Dispose(); Out-Raw "$($C.black)$($C.text)`r`n"
    }
    if ($stopped) { Exit-Back }
    $after = @(Get-LoginFiles $a | ForEach-Object { [IO.File]::GetLastWriteTimeUtc($_).Ticks }) -join ','
    $ok = $worked -and $after -and $after -ne $before
    if ($ok) { Save-SignOut @($a.id) $null }
    $ok
}
