# How the kit speaks and listens. menu.ps1 loads this file. Both work offline, with parts built into Windows.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

# ---------------------------------------------------------------- speaking
# find = the Windows voices to try, in order. pitch and speed go from -10 to 10.
$Voices = [ordered]@{
    butler  = @{ name = 'Butler (male)';    about = 'Low, calm and unhurried.';          find = 'Mark', 'David', 'Male';  pitch = -4; speed = 0;  line = 'At your service. All systems are ready.' }
    sage    = @{ name = 'Sage (female)';    about = 'Even and exact, like a guide.';     find = 'Zira', 'Female';         pitch = -2; speed = -1; line = 'Notice. All systems are ready.' }
    captain = @{ name = 'Captain (male)';   about = 'Clear and a little quicker.';       find = 'David', 'Mark', 'Male';  pitch = -2; speed = 1;  line = 'Ready when you are.' }
    bright  = @{ name = 'Bright (female)';  about = 'Light and friendly.';               find = 'Zira', 'Female';         pitch = 2;  speed = 1;  line = 'Hello! Everything is ready.' }
}
function Get-VoiceStyle { if ($Voices.Contains("$($Set.voiceStyle)")) { $Set.voiceStyle } else { 'butler' } }

$script:Speaker = $null
function Get-Speaker {
    if ($script:Speaker) { return $script:Speaker }
    $script:Speaker = New-Object -ComObject SAPI.SpVoice
    # Windows keeps its newer voices in a second list, which most programs never look at.
    $script:Tokens = @(foreach ($place in 'Speech_OneCore', 'Speech') {
        try {
            $list = New-Object -ComObject SAPI.SpObjectTokenCategory
            $list.SetId("HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\$place\Voices", $false)
            foreach ($t in $list.EnumerateTokens()) { @{ token = $t; name = $t.GetDescription(); sex = $t.GetAttribute('Gender'); english = "$($t.GetAttribute('Language'))" -match '9(;|$)' } }
        } catch { }
    })
    $script:Speaker
}

function Say($text, [switch]$Add) {
    # Speaks in the background. With -Add it waits for the last sentence to finish instead of cutting it off.
    if (-not $Set.voice -or -not "$text".Trim()) { return }
    try {
        $s = Get-Speaker; $v = $Voices[(Get-VoiceStyle)]
        if ($script:SpeakerStyle -ne $Set.voiceStyle) {
            foreach ($want in $v.find) {
                $hit = @($script:Tokens | Where-Object { $_.name -match "\b$want\b" -or $_.sex -eq $want } | Sort-Object { -not $_.english })
                if ($hit) { $s.Voice = $hit[0].token; break }
            }
            $script:SpeakerStyle = $Set.voiceStyle
        }
        $plain = [Security.SecurityElement]::Escape(("$text" -replace '[*_#`]+|https?://\S+', ' ' -replace '[\x00-\x1f]+', ' '))
        [void]$s.Speak("<pitch absmiddle=`"$($v.pitch)`"/><rate absspeed=`"$($v.speed)`"/>$plain", $(if ($Add) { 9 } else { 11 }))
    } catch { }   # no speakers or no voice on this PC
}
function Stop-Voice { if ($script:Speaker) { try { [void]$script:Speaker.Speak('', 3) } catch { } } }

# Shows an answer word by word as it arrives, and speaks each sentence as soon as it is complete.
function New-Reader($colour) { @{ line = 0; word = ''; sentence = ''; colour = $colour; wide = [Math]::Max(40, [Math]::Min(100, [Console]::WindowWidth - 4)) } }
function Write-Word($r) {
    if (-not $r.word) { return }
    if ($r.line -and $r.line + 1 + $r.word.Length -gt $r.wide) { Out-Raw "`r`n"; $r.line = 0 }
    if ($r.line) { Out-Raw " $($r.word)"; $r.line += 1 + $r.word.Length } else { Out-Raw "  $($r.colour)$($r.word)"; $r.line = $r.word.Length }
    $r.word = ''
}
function Add-Words($r, $text) {
    foreach ($ch in ("$text" -replace "`r" -replace '[\x00-\x09\x0b-\x1f\x7f-\x9f]', ' ').ToCharArray()) {
        $r.sentence += $ch
        if ($ch -eq ' ' -or $ch -eq "`n") {
            Write-Word $r
            if ($ch -eq "`n") { Out-Raw "`r`n"; $r.line = 0 }
            if ($r.sentence -match '[.!?:]["'')]?\s$' -and $r.sentence.Length -gt 12) { Say $r.sentence -Add; $r.sentence = '' }
        } else { $r.word += $ch }
    }
}
function Close-Reader($r) { Write-Word $r; Say $r.sentence -Add; $r.sentence = ''; Out-Raw "$($C.text)`r`n" }

# ---------------------------------------------------------------- listening
$EarCode = @'
using System; using System.Speech.Recognition;
public class KitEar : IDisposable {
    public readonly SpeechRecognitionEngine Engine;
    public volatile string Heard; public volatile int Sure; public volatile int Level; public volatile bool Unsure;
    public KitEar(string[] names, string[] verbs) {
        var all = SpeechRecognitionEngine.InstalledRecognizers();
        if (all.Count == 0) throw new Exception("Windows has no speech recognition for this language.");
        var pick = all[0];
        foreach (var r in all) if (r.Culture.TwoLetterISOLanguageName == "en") { pick = r; break; }
        Engine = new SpeechRecognitionEngine(pick);
        var g = new GrammarBuilder { Culture = pick.Culture };
        g.Append(new Choices(verbs), 0, 1);
        g.Append(new SemanticResultKey("what", new Choices(names)));
        Engine.LoadGrammar(new Grammar(g));
        Engine.SpeechRecognized += (s, e) => { if (e.Result.Confidence >= 0.72f) { Sure = (int)(e.Result.Confidence * 100); Heard = (string)e.Result.Semantics["what"].Value; } else Unsure = true; };
        Engine.SpeechRecognitionRejected += (s, e) => { Unsure = true; };
        Engine.AudioLevelUpdated += (s, e) => { Level = e.AudioLevel; };
    }
    public void Listen() { Heard = null; Unsure = false; Engine.SetInputToDefaultAudioDevice(); Engine.RecognizeAsync(RecognizeMode.Multiple); }
    public void Stop() { try { Engine.RecognizeAsyncCancel(); } catch { } }
    public void Dispose() { Stop(); Engine.Dispose(); }
}
'@
function Start-Ear($names) {
    if (-not ('KitEar' -as [type])) { Add-Type -AssemblyName System.Speech; Add-Type -TypeDefinition $EarCode -ReferencedAssemblies System.Speech }
    New-Object KitEar ([string[]]$names), ([string[]]('open', 'open the', 'start', 'run', 'show', 'show me', 'new'))
}

function Start-VoiceCommands {
    $map = Get-PaletteSpoken      # palette.ps1: the same list as Ctrl + Space
    try { $ear = Start-Ear @($map.Keys) }
    catch { Show-Page 'Voice commands'; Say-Line "Listening is not available here. $($_.Exception.Message)" $C.red; Wait-Key; return }
    try {
        while ($true) {
            Show-Page 'Voice commands'
            Say-Line 'Say the name of a tool. It is worked out on this PC: nothing is recorded or sent.'
            Say-Line
            Out-Wrapped ('"Open vault"     "Python"     "Briefing"     "Missions"     "Trust scan"     "Study protocol"') $C.accent
            Say-Line
            Say-Line 'Tools that need typing still ask you to type. Afterwards it listens again.' $C.dim
            Say-Line
            Stop-Voice
            try { $ear.Listen() } catch { Say-Line 'No microphone was found, or Windows does not let apps use it.' $C.red; Say-Line 'Check Windows Settings > Privacy and security > Microphone.'; Wait-Key; return }
            Clear-Keys
            while (-not $ear.Heard) {
                $n = [Math]::Min(40, [int]($ear.Level * 0.8))
                $say = if ($ear.Unsure) { 'I did not catch that. Try again.' } else { 'Listening' }
                Out-Raw "`r  $($C.accent)$($Block * $n)$($C.dim)$($Shade * (40 - $n))  $say$E[K$E[?25l"
                Start-Sleep -Milliseconds 80
                if ([Console]::KeyAvailable) { $k = [Console]::ReadKey($true); if ($k.Key -eq 'Escape' -or $k.KeyChar -eq '0') { Out-Raw "`r`n"; Exit-Back } }
            }
            $item = $map[$ear.Heard]; $ear.Stop()
            Out-Raw "`r$E[K"; Say-Line "Heard: $($item.name)" $C.green
            Start-Sleep -Milliseconds 400
            if (-not $item.run) { $script:Leave = $true; return }
            try { & $item.run $item.arg } catch [KitJump] { throw } catch [KitBack] { }
            if ($script:Leave) { return }
        }
    } finally { $ear.Dispose() }
}
