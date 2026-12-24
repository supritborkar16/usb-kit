# The command palette: Ctrl + Space, or / on pages without typing. menu.ps1 loads this file, after safe.ps1.
# A search box over the page you are on. It finds actions, settings, projects, missions, ideas, scripts, files, agents and plugins.
# It works inside the kit's window only: it is not a shortcut for the whole PC.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PaletteFile = Join-Path $Data 'palette.json'      # what you used last. No typed words are saved.
class KitJump : Exception { KitJump() : base('jump') { } }      # leaves the page you are on, and runs what you picked

# ---------------------------------------------------------------- the search, compiled so every key is instant
$FindCode = @'
using System; using System.Collections.Generic; using System.IO; using System.Text; using System.Threading; using System.Runtime.InteropServices;
public static class KitFind {
    // ---- matching
    static readonly HashSet<string> Small = new HashSet<string>(("a an the my me i on in this that these to of for is are was what whats where how do does did please can you could would find open show start " +
        "run go get give tell with and it some into from at be have has want need let lets hey jarvis there all any about").Split(' '));
    public static string[] Words(string s) {
        var list = new List<string>(); var sb = new StringBuilder();
        foreach (char ch in (s ?? "").ToLowerInvariant()) {
            if (char.IsLetterOrDigit(ch)) sb.Append(ch); else if (ch != '\'' && sb.Length > 0) { list.Add(sb.ToString()); sb.Clear(); }
        }
        if (sb.Length > 0) list.Add(sb.ToString());
        return list.ToArray();
    }
    public static string[] Content(string s) {
        var all = Words(s); var keep = new List<string>();
        foreach (var w in all) if (!Small.Contains(w)) keep.Add(w);
        return keep.Count > 0 ? keep.ToArray() : all;
    }
    // How many typing mistakes turn t into the start of w. Two swapped letters count as one.
    static int Typos(string t, string w, int most) {
        int n = t.Length, m = Math.Min(w.Length, n + most);
        if (m < n - most) return 99;
        var a = new int[m + 1]; var b = new int[m + 1]; var c = new int[m + 1];
        for (int j = 0; j <= m; j++) b[j] = j;
        for (int i = 1; i <= n; i++) {
            c[0] = i; int low = i;
            for (int j = 1; j <= m; j++) {
                int v = Math.Min(Math.Min(c[j - 1], b[j]) + 1, b[j - 1] + (t[i - 1] == w[j - 1] ? 0 : 1));
                if (i > 1 && j > 1 && t[i - 1] == w[j - 2] && t[i - 2] == w[j - 1]) v = Math.Min(v, a[j - 2] + 1);
                c[j] = v; if (v < low) low = v;
            }
            if (low > most) return 99;
            var x = a; a = b; b = c; c = x;
        }
        int best = 99; for (int j = 0; j <= m; j++) best = Math.Min(best, b[j]);
        return best;
    }
    static int One(string t, string w, bool typos) {
        if (t == w) return 100;
        if (w.StartsWith(t, StringComparison.Ordinal)) return 90 - Math.Min(12, w.Length - t.Length);
        if (t.Length >= 5 && w.Length >= 4 && t.StartsWith(w, StringComparison.Ordinal) && t.Length - w.Length < 3) return 78;    // missions, mission
        if (t.Length >= 3 && w.IndexOf(t, StringComparison.Ordinal) > 0) return 55;
        if (!typos || t.Length < 4) return 0;
        int most = t.Length < 8 ? 1 : 2, d = Typos(t, w, most);
        return d > most ? 0 : 62 - 12 * d - (t[0] == w[0] ? 0 : 8);
    }
    static int Best(string t, string[] words, bool typos) { int b = 0; foreach (var w in words) { int s = One(t, w, typos); if (s > b) b = s; } return b; }

    public class Row { public string Name; public string[] InName, InWords, Phrases; public int Boost; public bool Every; }
    public static Row Make(string name, string words, int boost, bool every) {
        var r = new Row { Name = string.Join(" ", Words(name)), InName = Words(name), InWords = Words(words), Boost = boost, Every = every };
        var p = new List<string>(); foreach (var x in (words ?? "").Split('|')) { var y = string.Join(" ", Words(x)); if (y.Length > 0) p.Add(y); }
        r.Phrases = p.ToArray(); return r;
    }
    public static int Score(string[] all, string[] say, Row r) {
        string whole = string.Join(" ", all); int sum = 0, hit = 0;
        foreach (var t in say) {
            int s = Math.Max(Best(t, r.InName, true), Best(t, r.InWords, true) - 12);
            if (s > 0) { sum += s; hit++; }
        }
        // A sentence may hold words nobody planned for. Things you wrote yourself have to match every word.
        bool enough = hit == say.Length || (!r.Every && say.Length >= 3 && hit * 2 > say.Length);
        int score = enough && hit > 0 ? sum * 10 / say.Length + r.Boost - Math.Min(20, r.InName.Length * 2) : 0;
        if (whole.Length > 1) {
            if (r.Name == whole) score = Math.Max(score, 1000) + 300; else if (r.Name.StartsWith(whole, StringComparison.Ordinal)) score = Math.Max(score, 800) + 120;
            foreach (var p in r.Phrases) if (p == whole) { score = Math.Max(score, 1000) + 200; break; }
            if (all.Length == 1 && r.InName.Length == whole.Length && !r.Every) {      // sc = system check
                bool same = true; for (int i = 0; i < whole.Length; i++) same &= r.InName[i][0] == whole[i];
                if (same) score = Math.Max(score, 900 + r.Boost);
            }
        }
        return score;
    }
    // The best rows as score, number, score, number...
    public static int[] Find(string q, Row[] rows, int max) {
        var all = Words(q); if (all.Length == 0) return new int[0];
        var say = Content(q); var hits = new List<long>();
        for (int i = 0; i < rows.Length; i++) { int s = Score(all, say, rows[i]); if (s > 0) hits.Add(-(long)s * 1000000 + i); }
        hits.Sort(); var o = new List<int>();
        for (int i = 0; i < hits.Count && i < max; i++) { int n = (int)(((hits[i] % 1000000) + 1000000) % 1000000); o.Add((int)((n - hits[i]) / 1000000)); o.Add(n); }
        return o.ToArray();
    }

    // ---- the files on the stick
    class Leaf { public string Path; public string[] Words; public long Size; }
    static volatile List<Leaf> files = new List<Leaf>();
    static int busy; static DateTime last = DateTime.MinValue;
    public static bool Ready { get { return last != DateTime.MinValue && busy == 0; } }
    public static bool Cut;
    static IEnumerable<FileInfo> Walk(string root, HashSet<string> skip, DateTime stop, Func<bool> full) {
        var todo = new Queue<string>(); todo.Enqueue(root);
        while (todo.Count > 0) {
            if (DateTime.UtcNow > stop || full()) { Cut = true; yield break; }
            var dir = new DirectoryInfo(todo.Dequeue()); FileSystemInfo[] list;
            try { list = dir.GetFileSystemInfos(); } catch { continue; }
            foreach (var x in list) {
                if ((x.Attributes & FileAttributes.Directory) == 0) { yield return (FileInfo)x; continue; }
                if ((x.Attributes & FileAttributes.ReparsePoint) == 0 && !skip.Contains(x.Name) && !skip.Contains(x.FullName)) todo.Enqueue(x.FullName);
            }
        }
    }
    public static void Scan(string root, string[] skip, int max, int seconds) {
        if ((DateTime.UtcNow - last).TotalMinutes < 2 || Interlocked.Exchange(ref busy, 1) == 1) return;
        var t = new Thread(() => {
            var now = new List<Leaf>();
            try {
                foreach (var f in Walk(root, new HashSet<string>(skip, StringComparer.OrdinalIgnoreCase), DateTime.UtcNow.AddSeconds(seconds), () => now.Count >= max))
                    try { now.Add(new Leaf { Path = f.FullName, Words = Words(f.Name), Size = f.Length }); } catch { }
            } catch { }
            files = now; last = DateTime.UtcNow; Interlocked.Exchange(ref busy, 0);
        });
        t.IsBackground = true; t.Priority = ThreadPriority.BelowNormal; t.Start();
    }
    public static string[] Files(string q, int max) {
        var say = Content(q); var hits = new List<KeyValuePair<int, string>>(); string whole = string.Join(" ", Words(q));
        if (whole.Length < 2) return new string[0];
        for (int pass = 0; pass < 2 && hits.Count == 0; pass++)
            foreach (var f in files) {
                int sum = 0; bool ok = true, weak = false;
                foreach (var t in say) { int s = Best(t, f.Words, pass == 1); if (s == 0) { ok = false; break; } sum += s; weak |= s == 55 && t.Length < 5; }
                if (ok) hits.Add(new KeyValuePair<int, string>(sum * 10 / say.Length - f.Words.Length * 2 + (string.Join(" ", f.Words).StartsWith(whole, StringComparison.Ordinal) ? 60 : 0) - (weak ? 1000 : 0), f.Path));      // a short word inside another one, like ink in drinks: below everything else
            }
        hits.Sort((a, b) => b.Key != a.Key ? b.Key.CompareTo(a.Key) : string.CompareOrdinal(a.Value, b.Value));
        var o = new List<string>(); for (int i = 0; i < hits.Count && i < max; i++) o.Add(hits[i].Key + "|" + hits[i].Value);
        return o.ToArray();
    }
    public static int FileCount { get { return files.Count; } }
    // The biggest files below a folder as "bytes|path". Looks everywhere, programs too.
    public static string[] Biggest(string root, int max, int seconds) {
        Cut = false; var top = new List<KeyValuePair<long, string>>(); long all = 0; int n = 0;
        foreach (var f in Walk(root, new HashSet<string>(), DateTime.UtcNow.AddSeconds(seconds), () => false)) {
            long s; try { s = f.Length; } catch { continue; }
            n++; all += s;
            if (top.Count < max || s > top[top.Count - 1].Key) { top.Add(new KeyValuePair<long, string>(s, f.FullName)); top.Sort((a, b) => b.Key.CompareTo(a.Key)); if (top.Count > max) top.RemoveAt(max); }
        }
        var o = new List<string> { all + "|" + n }; foreach (var x in top) o.Add(x.Key + "|" + x.Value); return o.ToArray();
    }

    // ---- the letters that are on the screen now, for the picture behind the box
    [StructLayout(LayoutKind.Sequential)] struct Info { public short w, h, x, y; public ushort at; public short L, T, R, B, mw, mh; }
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
    [DllImport("kernel32.dll")] static extern bool GetConsoleScreenBufferInfo(IntPtr h, out Info i);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool ReadConsoleOutputCharacterW(IntPtr h, [Out] char[] s, uint n, int at, out uint got);
    public static string[] Screen() {
        Info i; var h = GetStdHandle(-11); if (!GetConsoleScreenBufferInfo(h, out i)) return new string[0];
        int w = i.R - i.L + 1, t = i.B - i.T + 1; var o = new string[t];
        for (int r = 0; r < t; r++) {
            var c = new char[w]; uint got; ReadConsoleOutputCharacterW(h, c, (uint)w, (ushort)i.L | ((i.T + r) << 16), out got);
            // Big shapes would become solid blocks in one colour, so only letters and lines are kept.
            for (int k = 0; k < w; k++) if (c[k] < ' ' || c[k] >= '\u2580' && c[k] <= '\u259F' || c[k] >= '\u1100' && c[k] <= '\u11FF' || c[k] >= '\u2E80') c[k] = ' ';
            o[r] = new string(c).TrimEnd();
        }
        return o;
    }
}
'@

$script:Pal = [hashtable]::Synchronized(@{})
function Start-Palette {
    # Compiles the search and lists the files in the background, so the box opens at once later. menu.ps1 calls this at the start.
    if ($Pal.job) { return }
    $Pal.root, $Pal.skip = Get-PaletteRoot
    $Pal.job = [PowerShell]::Create().AddScript({
        param($s, $code)
        try {
            $s.type = @(Add-Type -PassThru -TypeDefinition $code | Where-Object { $_.Name -eq 'KitFind' })[0]
            $s.type::Scan($s.root, $s.skip, 20000, 20)
        } catch { $s.error = $_.Exception.Message }
    }).AddArgument($Pal).AddArgument($FindCode)
    [void]$Pal.job.BeginInvoke()
}
function Get-PaletteRoot {
    # On a stick: the whole stick. When the kit is a folder on the PC's own drive: only that folder.
    if ($Drive -ne $env:SystemDrive) { "$Drive\" } else { Split-Path $Kit }
    , [string[]]($SkipFolders + (Join-Path $Kit 'apps') + (Join-Path $Kit 'data') + (Join-Path $Kit 'themes') + (Join-Path $Kit 'launcher') + (Join-Path $Kit 'agents') + (Join-Path $Kit 'protocols') + $Scripts)
}
function Wait-Palette {
    Start-Palette
    while (-not $Pal.type) { if ($Pal.error) { throw "The search could not start: $($Pal.error)" }; Start-Sleep -Milliseconds 15 }
    $Pal.type
}

# ---------------------------------------------------------------- the key
function Test-PaletteKey($Key, [switch]$Slash) {
    # Ctrl + Space reaches a program in three shapes: a space, an empty space, or an empty key without a name.
    if ($Slash -and $Key.KeyChar -eq '/') { return $true }
    ($Key.Modifiers -band [ConsoleModifiers]::Control) -and -not ($Key.Modifiers -band [ConsoleModifiers]::Alt) -and
        ($Key.Key -eq 'Spacebar' -or ([int]$Key.KeyChar -eq 0 -and [int]$Key.Key -in 64, 50))
}
function Exit-Jump { if ($script:Jump) { throw [KitJump]::new() } }      # for pages that caught the first one by accident

function Get-JumpItem {
    # What was picked, for the main loop. Shutting down has no run part, like its row in the menu.
    $i = $script:Jump; $script:Jump = $null
    if (-not $i) { return @{ run = { } } }
    if ($i.run) { @{ run = { & $args[0].run $args[0].arg }; arg = $i } } else { @{ run = $null } }
}

# ---------------------------------------------------------------- everything the kit can do
# Other words people use for a tool, by its name. A row in $Menu, $Extras or $Tools can also bring its own: also = 'one', 'two words'
$OtherWords = @{
    'AI AGENT' = 'claude|agent|ask|assistant|explain this folder|find a file';
    'VAULT' = 'passwords|password|keepass|api keys|login|secrets'; 'PYTHON' = 'python tools|script|scripts|code|program|py'
    'SYSTEM CHECK' = 'version|missing|what works|what stays|traces|about'; 'SETTINGS' = 'options|preferences|configure|change'
    'THEMES' = 'theme|look|skin|design'; 'SHUT DOWN' = 'quit|exit|close|goodbye|bye|stop'
    'JARVIS' = 'voice mode|talk|speak|question|chat|conversation|ask jarvis'; 'BRIEFING' = 'summary|news|today|weather|good morning|update me'
    'DIAGNOSE' = 'diagnostics|scan this pc|problem|slow|health|antivirus|errors|fix|this computer'; 'ASCII ART' = 'draw|drawing|art|picture'
    'LOCKDOWN' = 'panic|emergency|lock|lock the pc'; 'TOOLBOX' = 'tools|extras'
    'Workshop' = 'project|projects|folder|git|repository'; 'Idea to plan' = 'plan|steps'; 'Protocols' = 'routine|routines|timer|study|break'
    'Voice commands' = 'voice|microphone|listen|speak'; 'Missions' = 'tasks|task|todo|to do|deadline|deadlines|homework|assignment|what should i do today'
    'Search all' = 'search everything|find everywhere|look for'; 'BACKUP' = 'back up|restore|reset|save this pc'; 'Kit backup' = 'copy|restore|save my kit'
    'Safe eject' = 'eject|remove|unplug|take out the stick'; 'Locker' = 'encrypt|hide|private files|secret|safe'
    'Trust scan' = 'scan|is this pc safe|safe|keylogger|virus|spy'; 'Tamper check' = 'changed|hash|fingerprint'
    'Network' = 'wifi|wi fi|devices|router|who is on my wifi'; 'File inspector' = 'inspect a file|check a file|suspicious|malware'
    'Last time' = 'last session|previous|resume|carry on|continue where i left off'; 'AI memory' = 'memory|remember|preferences|forget'; 'PC check' = 'will it work here|weak pc|compatible'
    'Agent team' = 'team|compare|two agents|compare two answers|second opinion|planner|reviewer'; 'Plugins' = 'plugin|add on|extensions|extras'
    'If it is lost' = 'lost|lost stick|found|return card'
}
$SettingWords = @{
    'Access' = 'permission|allow|full access|look only|ask first'; 'Agent' = 'switch agent|which ai'; 'Starts in' = 'folder|whole pc'
    'Stay signed in' = 'login|remember'; 'Its instructions' = 'prompt|rules|personality'; 'Download or update' = 'install|get codex|get grok|get opencode'
    'Sign out' = 'log out|logout'; 'Background' = 'glass|transparent|see through|wallpaper|picture'; 'Animations' = 'motion|lag|slow|still'
    'Core reacts to this PC' = 'live|busy'; 'Sound effects' = 'mute|silent|quiet|noise|sound'; 'Voice' = 'mute|silent|speak'; 'Voice style' = 'butler|sage|captain|male|female'
    'Name on the front' = 'title|rename'; 'Colour' = 'color|tint'; 'Check PC before vault' = 'scan'
}
$OnOff = @{ sound = 'sound', 'sounds', 'sound effects'; voice = 'voice', 'speaking'; animations = 'animations', 'animation', 'motion' }

function New-PaletteItem($kind, $id, $name, $info, $words, $run, $arg, $boost, [switch]$Every) {
    @{ kind = $kind; id = "$($kind):$id"; name = $name; info = $info; words = $words; run = $run; arg = $arg; boost = $boost; every = [bool]$Every }
}

function Get-KitActions {
    # The fixed part of the list: the same for the box and for voice commands. phrases = what you can say, first one first.
    foreach ($m in @($Menu) + @($Extras) + @($Tools)) {
        $name = if ($m.name -ceq $m.name.ToUpper()) { switch ($m.name) { 'AI AGENT' { 'AI agent' } 'ASCII ART' { 'ASCII art' } default { $m.name.Substring(0, 1) + $m.name.Substring(1).ToLower() } } } else { $m.name }
        $words = @($m.also) + @($m.say) + @("$($OtherWords[$m.name])" -split '\|') | Where-Object { $_ }
        if ($m.name -eq 'THEMES' -and (Get-Command Show-Looks -ErrorAction Ignore)) { $words = @($words | Where-Object { $_ -ne 'look' }) }      # that has its own page then
        New-PaletteItem 'Action' $m.name $name $m.info ($words -join '|') $m.run $null 60
    }
    # Pages that change how the kit looks, opened at once instead of through Settings.
    if (Get-Command Show-Looks -ErrorAction Ignore) { New-PaletteItem 'Action' 'looks' 'Change the look' 'How the main menu is laid out' 'look|looks|layout|layouts|menu look|main menu' { Show-Looks } $null 50 }
    if (Get-Command Show-Backgrounds -ErrorAction Ignore) { New-PaletteItem 'Action' 'background' 'Background' 'Black, glass, or your own picture' "$($SettingWords['Background'])|backgrounds" { Show-Backgrounds } $null 50 }
    if (Get-Command Read-ColourPick -ErrorAction Ignore) { New-PaletteItem 'Action' 'colour' 'Colour' "For the theme you use now" 'color|colours|colors|tint|accent|change the colour' { Show-ColourList } $null 50 }
    if (Get-Command Show-RainOpening -ErrorAction Ignore) { New-PaletteItem 'Action' 'rain' 'Rain opening' 'Plays it now. Any key ends it' 'rain|purple rain|opening|intro|start screen' { [void](Show-RainOpening -Now) } $null 30 }
    # Python has no row on the main menu. Its page (your scripts and a prompt) opens from here.
    New-PaletteItem 'Action' 'PYTHON' 'Python' 'Your scripts, or a Python prompt' $OtherWords['PYTHON'] { Start-Python } $null 60
    New-PaletteItem 'Action' 'biggest' 'Biggest files on this stick' 'Reads only. Changes nothing.' 'biggest files|large|largest|big|size|space|what takes up space|usb' { Show-Biggest } $null 50
    # The Toolbox may have this under 'Last time' already (handoff.ps1). Then that one is used.
    if (-not (Get-Command Show-Handoff -ErrorAction Ignore)) { New-PaletteItem 'Action' 'last' 'Continue where I left off' 'Your last project' 'last project|last session|previous|resume|carry on|yesterday' { Open-LastProject } $null 50 }
    New-PaletteItem 'Action' 'github' 'GitHub' 'Opens github.com in the browser' 'git hub|code|repositories' { Open-ArtSite 'https://github.com' } $null 30
    foreach ($a in @(Get-Agents)) {
        New-PaletteItem 'Agent' $a.id "Open $($a.name)" $(if (Test-Agent $a) { 'This once. Your own agent stays the same.' } else { 'Not on this stick yet. You can download it.' }) "$($a.name)|$($a.id)" { Start-ThisAgent $args[0] } $a.id 55
    }
    foreach ($p in @(Get-Protocols)) { New-PaletteItem 'Routine' $p.name "$($p.name) protocol" $p.about "$($p.name)|start $($p.name)|routine|timer" { Start-Protocol $args[0] } $p 35 }
    if (Get-Command Get-PluginActions -CommandType Function -ErrorAction SilentlyContinue) {      # plugins.ps1: only the ones that are on
        foreach ($p in @(Get-PluginActions)) { New-PaletteItem 'Plugin' $p.id $p.name $p.info $p.words $p.run $p.arg 45 }
    }
}
function Get-PaletteItems {
    # Everything except files, which the search keeps itself.
    Get-KitActions
    $direct = @('Theme'; if (Get-Command Show-Looks -ErrorAction Ignore) { 'Look' }; if (Get-Command Show-Backgrounds -ErrorAction Ignore) { 'Background' }; if (Get-Command Read-ColourPick -ErrorAction Ignore) { 'Colour' })
    for ($i = 0; $i -lt $SettingRows.Count; $i++) {
        $s = $SettingRows[$i]
        if ($s -is [string] -or $s.label -in $direct) { continue }
        New-PaletteItem 'Setting' $s.label $s.label 'Opens Settings on this line' "$($SettingWords[$s.label])|setting|settings" { Show-Settings $args[0] } $i 20
    }
    if (Get-Command Show-Looks -ErrorAction Ignore) {      # layouts.ps1
        foreach ($id in $Layouts.Keys) { New-PaletteItem 'Look' "layout:$id" "$($Layouts[$id].name) look" $Layouts[$id].about 'menu look layout' { Switch-Look $args[0] } $id 12 }
    }
    foreach ($id in @(Get-ThemeIds)) { New-PaletteItem 'Look' $id "$($id.Substring(0, 1).ToUpper() + $id.Substring(1)) theme" 'Changes the look now' 'theme look colours' { Switch-Theme $args[0] } $id 5 }
    foreach ($p in @(Read-Json $ProjectFile)) { New-PaletteItem 'Project' $p.path $p.name (Get-ProjectPath $p) 'project' { Open-Project $args[0] } $p 40 }
    foreach ($f in @(Get-ChildItem -LiteralPath $Scripts -Filter '*.py' -File -ErrorAction SilentlyContinue)) { New-PaletteItem 'Script' $f.Name $f.Name 'Runs in this window' 'python|script' { Start-Script $args[0] } $f.FullName 25 }
    foreach ($m in @(Get-Missions -Open)) { New-PaletteItem 'Mission' $m.at $m.text $(if ($m.due) { "Due $(Format-Due $m.due)" } else { 'No date' }) 'mission|task' { Show-OneMission $args[0] } $m 10 -Every }
    foreach ($x in @(Get-Ideas | Select-Object -First 400)) { New-PaletteItem 'Idea' $x.when $x.text $x.when 'idea' { Show-OneIdea $args[0] } $x 0 -Every }
}

function Get-PaletteSpoken {
    # For voice.ps1: what you can say, and what it opens. Same list as the box.
    $map = [ordered]@{}
    $add = { param($phrase, $i) $w = ("$phrase".ToLowerInvariant() -replace '[^a-z0-9 ]+', ' ' -replace '\s+', ' ').Trim(); if ($w -and -not $map.Contains($w)) { $map[$w] = $i } }
    $all = @(Get-KitActions)
    foreach ($i in $all) { & $add $i.name $i }      # names first, so another tool's extra word never takes one
    # Short words are easy to mishear, and leaving the kit takes its full name.
    foreach ($i in $all) {
        if ($i.name -in 'Shut down', 'Lockdown', 'Safe eject') { continue }
        foreach ($w in $i.words.Split('|')) { if ($w.Length -ge 5 -or $w -in 'idea', 'art', 'scan', 'news') { & $add $w $i } }
    }
    foreach ($i in $all) { if ($i.id -eq 'Action:Safe eject') { & $add 'eject' $i } }
    foreach ($p in @(Read-Json $ProjectFile | Select-Object -First 30)) { & $add "project $($p.name)" @{ name = $p.name; run = { Open-Project $args[0] }; arg = $p } }
    $map
}

# ---------------------------------------------------------------- plain sentences, without AI
function Get-Sentences($text) {
    # Rows for sentences that hold something of their own: a day, a word to look for, a website, on or off.
    $t = $text.Trim() -replace '[.?!]+$', ''; $row = { param($name, $info, $run, $arg) $i = New-PaletteItem 'Sentence' '' $name $info '' $run $arg 0; $i.id = ''; $i.kind = 'Action'; $i }
    if ($t -match '\b(turn|switch) (?<how>on|off) (the |my )?(?<what>[a-z ]+)$|\b(turn|switch) (the |my )?(?<what>[a-z ]+?) (?<how>on|off)$|^(?<how>un)?mute$') {
        $how = "$($Matches.how)"; $what = "$($Matches.what)"
        foreach ($k in $(if ($what) { $OnOff.Keys | Where-Object { $OnOff[$_] -contains $what } } else { 'sound' })) {
            $on = $how -in 'on', 'un'
            & $row "Turn $k $(if ($on) { 'on' } else { 'off' })" 'Changes the setting now' { $Set[$args[0].key] = $args[0].on; Save-Settings; if (-not $args[0].on) { Stop-Voice }; Show-Note 'DONE' "$($args[0].key) is $(if ($args[0].on) { 'on' } else { 'off' })." } @{ key = $k; on = $on }
        }
    }
    if ($t -match '^ask (?<who>[a-z]+)(?: code)?(?: to)?,? (?<w>.{3,})$') {
        $who = $Matches.who; $w = $Matches.w
        $a = @(Get-Agents | Where-Object { $_.id -eq $who -or ($_.name -split ' ')[0] -eq $who })[0]
        if ($a) { & $row "Ask $($a.name): $w" "$($Access[(Get-Level)][0])" { Start-ThisAgent $args[0].id $args[0].text } @{ id = $a.id; text = $w } }
    }
    if ($t -match '\bproject\b' -and $t -match '\b(yesterday|today|last|latest|recent|worked|before)\b' -or $t -match '\b(left off|last project|last session)\b') {
        $p = Get-LastProject $(if ($t -match 'yesterday') { 'yesterday' })
        if ($p) { & $row "Open $($p.p.name)" "Last changed $(Format-When $p.at)" { Open-Project $args[0] } $p.p }
    }
    if ($t -match '\b(free|left)\b.*\b(space|room)\b|\b(space|room)\b.*\b(free|left)\b|\bhow full\b') {
        try { $d = New-Object IO.DriveInfo $Drive; & $row "$([Math]::Round($d.AvailableFreeSpace / 1GB, 1)) GB free on this stick" "Of $([Math]::Round($d.TotalSize / 1GB, 1)) GB. Enter = see the biggest files" { Show-Biggest } } catch { }
    }
    if ($t -match '\b(notes?|ideas?|about|search|look for|everything|called|named)\b' -and $t -match '^(?:please )?(?:find|search|look for|show)(?: me)?(?: for)?(?: in)? ?(?:all |any |my |the )*(?:saved )?(?:notes?|ideas?|everything|files?)?(?: that say| called| named| about| on| with| for|) (?<w>.{2,})$') {
        $w = ($Matches.w -replace '^(for|about|called|named|my|the) ', '').Trim()
        if ($w -and $w -notmatch '^(notes?|ideas?|everything|all|files?)$') { & $row "Search everything for `"$w`"" 'Ideas, plans, missions, notes and projects' { Search-Everything $args[0] } $w }
    }
    if ($t -match '^(?:add |new )?(?:a )?(?:mission|task|todo|to do|remind me to|reminder)[: ]+(?<w>.{3,})$') {
        $w = $Matches.w; $due = ''
        if ($w -match '^(?<a>.+?),? (?:by |on |due |for )?(?<d>today|tomorrow|(?:next )?(?:mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)(?:day)?|\d{1,2} [a-z]{3,9})$') { $a = $Matches.a; $d = Read-Due $Matches.d; if ($d) { $w = $a; $due = $d } }
        & $row "Add mission: $w" $(if ($due) { "Due $(Format-Due $due)" } else { 'No date' }) { New-Mission $args[0].text $args[0].due; Show-Missions } @{ text = $w; due = $due }
    }
    if ($t -match '^(?:open |go to )?(?<w>(?:https?://)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|org|net|io|dev|in|edu|gov|co|uk|ai|app|eu|de|nl|fr)(?:/[^\s"]*)?)$') {
        $u = $Matches.w; if ($u -notmatch '^https?://') { $u = "https://$u" }
        & $row "Open $($Matches.w)" 'In the browser' { Open-ArtSite $args[0] } $u
    }
}
function Get-LastProject($day) {
    # The project whose files changed last, or changed yesterday. Looks at the top folder, its files and Git, not deeper.
    if (-not $Pal.projects) {
        $Pal.projects = @(foreach ($p in @(Read-Json $ProjectFile | Select-Object -First 40)) {
            $path = Get-ProjectPath $p; $at = [DateTime]::MinValue
            if (-not (Test-Path -LiteralPath $path -PathType Container)) { continue }
            foreach ($f in @($path) + @([IO.Directory]::GetFileSystemEntries($path) | Select-Object -First 200) + @('index', 'logs\HEAD' | ForEach-Object { Join-Path $path ".git\$_" })) {
                $w = [IO.File]::GetLastWriteTime($f); if ($w -gt $at -and $w -le [DateTime]::Now.AddDays(1)) { $at = $w }
            }
            @{ p = $p; at = $at }
        })
    }
    $all = @($Pal.projects | Sort-Object { $_.at } -Descending)
    if ($day -eq 'yesterday') {
        # Changed yesterday is best. Otherwise the last one from before today, and the row says its real date.
        $y = @($all | Where-Object { $_.at.Date -eq [DateTime]::Today.AddDays(-1) }) + @($all | Where-Object { $_.at.Date -lt [DateTime]::Today })
        if ($y) { return $y[0] }
    }
    if ($all) { $all[0] }
}
function Format-When($at) {
    $n = ([DateTime]::Today - $at.Date).Days; $t = $at.ToString('HH:mm')
    if ($n -le 0) { "today $t" } elseif ($n -eq 1) { "yesterday $t" } else { $at.ToString('d MMM yyyy', [Globalization.CultureInfo]::InvariantCulture) }
}

# ---------------------------------------------------------------- what the rows do
function Open-LastProject {
    $Pal.projects = $null; $p = Get-LastProject
    if ($p) { Open-Project $p.p } else { Show-Workshop }
}
function Start-ThisAgent($id, $words) {
    # Opens another agent without changing which one is yours. Signing in to another one there still changes it.
    $was = $Set.agent; $Set.agent = $id
    try { Start-Agent $null $words } finally { if ($Set.agent -eq $id) { $Set.agent = $was } }
}
function Switch-Theme($id) {
    $problem = Use-Theme $id
    if ($problem) { [void](Use-Theme $Set.theme); throw $problem }
    $Set.theme = $id; Save-Settings; Show-Note 'NEW LOOK' "$($T.name). Press 5 to see them all."
}
function Switch-Look($id) {
    $Set.layout = $id; $script:LayoutBroken = $null; Save-Settings
    Show-Note 'NEW LOOK' "$($Layouts[$id].name).$(if ($id -ne 'reactor' -and -not (Test-Window)) { ' Make this window bigger to see it.' })"
}
function Show-ColourList {
    # The colour list from Settings, on a page of its own. Another window size closes the list, so then it opens again.
    do {
        Show-Page 'Colour'; $size = Get-Size
        $kept = Read-ColourPick 7 28 { "$(Get-PageHead 'Colour')$(Get-CorePreview 0)" } { param($n) Get-CorePreview $n }
    } while (-not $kept -and $size -ne (Get-Size))
    if ($kept) { Show-Note 'COLOUR SAVED' "For $($T.name)." }
}
function Start-Script($file) {
    if (-not (Test-App 'Python')) { return }
    Show-Page (Split-Path -Leaf $file)
    & $Apps['Python'] -B -X utf8 $file
    if ($LASTEXITCODE) { Say-Line; Say-Line "The script stopped with error code $LASTEXITCODE." $C.red }
    Wait-Key
}
function Open-FoundFile($file) {
    # Documents open. Anything else is only shown in its folder, because a found file could be a program.
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "That file is not there any more: $file" }
    if ($file -match $SafeOpen) { Invoke-Item -LiteralPath $file; Show-Note 'OPENING' (Get-Cut (Split-Path -Leaf $file) 46) }
    else { Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$file`""; Show-Note 'SHOWN IN ITS FOLDER' (Get-Cut (Split-Path -Leaf $file) 46) }
}
function Show-OneMission($m) {
    Show-Page 'Mission'
    Out-Wrapped $m.text $C.white
    Say-Line $(if ($m.due) { "Due $(Format-Due $m.due)" } else { 'No date' }) $C.dim
    if ((Ask 'Enter = done, tick it off     Esc = back') -ne '') { return }
    $all = @(Read-Json $MissionFile)
    foreach ($x in $all) { if ($x.at -eq $m.at -and $x.text -eq $m.text) { $x.done = $true } }
    Write-Json $MissionFile $all
    Say 'Done. Well played.'; Show-Note 'DONE' (Get-Cut $m.text 46)
}
function Show-OneIdea($i) {
    Show-Page 'Idea'
    Out-Wrapped $i.text $C.white
    Say-Line "Saved $($i.when)" $C.dim
    $has = Test-Path -LiteralPath (Join-Path $PlanDir "$(Get-Slug $i.text).txt")
    if ((Ask "P = $(if ($has) { 'open its plan' } else { 'turn it into a plan (sends the idea to Anthropic)' })     Esc = back") -eq 'p') { Show-Plan $i.text }
}
function Format-Size($n) { if ($n -ge 1GB) { "$([Math]::Round($n / 1GB, 1)) GB" } elseif ($n -ge 1MB) { "$([Math]::Round($n / 1MB)) MB" } else { "$([Math]::Ceiling($n / 1KB)) KB" } }
function Show-Biggest {
    $root = (Get-PaletteRoot)[0]; $find = Wait-Palette
    while ($true) {
        Show-Page 'Biggest files'
        Say-Line "Looking in $root. Nothing is changed." $C.dim
        Say-Line
        $list = @($find::Biggest($root, [Math]::Max(5, [Math]::Min(18, [Console]::WindowHeight - 16)), 20)); $all, $n = $list[0].Split('|')
        $w = [Math]::Max(20, [Math]::Min(110, [Console]::WindowWidth - 22)); $files = @($list | Select-Object -Skip 1 | ForEach-Object { $s, $f = $_.Split('|', 2); @{ size = [long]$s; path = $f } })
        for ($i = 0; $i -lt $files.Count; $i++) {
            $p = $files[$i].path.Substring($root.TrimEnd('\').Length + 1); if ($p.Length -gt $w) { $p = '...' + $p.Substring($p.Length - $w + 3) }
            Out-Raw "  $($C.accent)$("$($i + 1)".PadLeft(2))  $($C.white)$((Format-Size $files[$i].size).PadLeft(8))  $($C.text)$($p -replace '[\x00-\x1f\x7f-\x9f]', ' ')`r`n"
        }
        Say-Line
        Say-Line "$n files, $(Format-Size ([long]$all)) in total.$(if ($find::Cut) { ' It is very large, so I stopped after 20 seconds.' })" $C.dim
        $k = Get-Number (Ask 'Number = show it in its folder     Esc = back') $files.Count
        if (-not $k) { return }
        Start-Process -FilePath explorer.exe -ArgumentList "/select,`"$($files[$k - 1].path)`""
    }
}

# ---------------------------------------------------------------- recently used
function Get-Recent { @(Read-Json $PaletteFile | Where-Object { $_.id }) }
function Add-Recent($id) {
    if (-not $id) { return }
    $was = @(Get-Recent); $old = @($was | Where-Object { $_.id -eq $id })[0]
    $new = [pscustomobject]@{ id = $id; n = 1 + [int]$old.n; at = [DateTime]::Now.ToString('s') }
    try { Write-Json $PaletteFile (@($new) + @($was | Where-Object { $_.id -ne $id } | Select-Object -First 29)) } catch { }      # a full or locked stick is no reason to stop
}

# ---------------------------------------------------------------- the box
function Open-Palette([scriptblock]$Behind) {
    # Returns when you press Esc. Leaves with a KitJump when you pick something: menu.ps1 then runs it.
    # Drawn on the terminal's second screen, so the page below comes back exactly as it was, also half-typed text.
    $row = $script:Row0; $col = $script:Col0
    $back = if ($Behind) { $null } elseif ($Pal.type) { try { $Pal.type::Screen() } catch { } }
    $dot = try { [Console]::CursorVisible } catch { $true }      # put back as it was: the main menu hides it
    Out-Raw "$E[?1049h$E[?25l"
    try { $pick = Read-Palette $back $Behind }
    finally {
        Out-Raw "$E[?1049l$($C.black)$($C.text)$(if ($dot) { "$E[?25h" })"
        $script:Row0 = $row; $script:Col0 = $col
    }
    if (-not $pick) { return }
    Add-Recent $pick.id
    $script:Jump = $pick; Play 'launch'
    throw [KitJump]::new()
}

function Read-Palette($back, $Behind) {
    $text = New-Object Text.StringBuilder; $at = 0; $on = 0; $first = 0; $shown = $null; $size = ''; $rows = @(); $all = $null; $waiting = $false; $filed = $false
    while ($true) {
        if ($size -ne (Get-Size)) {
            # The page behind, in grey. After a resize it no longer fits, so then it is left out.
            $w = [Console]::WindowWidth; $h = [Console]::WindowHeight
            $wide = [Math]::Max(20, [Math]::Min(84, $w - 4)); $tall = [Math]::Max(1, [Math]::Min(11, $h - 8))
            $left = [int](($w - $wide) / 2) + 1; $top = [Math]::Max(1, [int](($h - $tall - 6) / 3))
            $out = "$E[?2026h$($C.black)$E[2J"
            if (-not $size) {
                if ($Behind) { Out-Raw $out; & $Behind; $out = '' }
                else { for ($r = 0; $r -lt @($back).Count; $r++) { if ($back[$r]) { $out += "$E[$($r + 1);1H$($C.dim)$($back[$r])" } } }
            }
            $size = Get-Size; $shown = $null
        } else { $out = "$E[?2026h" }
        if ("$text" -ne $shown -or $waiting) {
            $shown = "$text"
            if (-not $all) {
                # The empty box first, then the list: a slow stick must not hold up the box.
                Out-Raw "$out$(Get-PaletteBox $left $top $wide $tall '' 0 @() 0 0)$E[?2026l"; $out = "$E[?2026h"
                $find = Wait-Palette; $all = @(Get-PaletteItems); $Pal.projects = $null
                $cards = New-Object "$($find.FullName)+Row[]" $all.Count
                $used = @{}; $n = 0; foreach ($u in @(Get-Recent)) { $used[$u.id] = [Math]::Max(2, 24 - 2 * $n++) + [Math]::Min(10, [int]$u.n) }
                for ($i = 0; $i -lt $all.Count; $i++) { $cards[$i] = $find::Make($all[$i].name, $all[$i].words, $all[$i].boost + [int]$used[$all[$i].id], $all[$i].every) }
                $find::Scan($Pal.root, $Pal.skip, 20000, 20)
            }
            $filed = $find::Ready
            $rows = @(Get-PaletteRows $shown $all $cards $find ([Math]::Max(1, $tall - 1))); $on = 0; $first = 0; $waiting = $false
        }
        if ($on -lt $first) { $first = $on } elseif ($on -ge $first + $tall) { $first = $on - $tall + 1 }
        Out-Raw "$out$(Get-PaletteBox $left $top $wide $tall $shown $at $rows $on $first)$E[?2026l"
        if (-not $Pal.warm -and -not [Console]::KeyAvailable) { $Pal.warm = $true; [void]@(Get-PaletteRows 'warm up' $all $cards $find 5) }      # so the first letter is as quick as the rest
        while (-not [Console]::KeyAvailable) {
            if ($size -ne (Get-Size)) { break }
            if (-not $filed -and $shown -and $find::Ready) { $waiting = $true; break }      # the file list is ready now
            Start-Sleep -Milliseconds 15
        }
        while ([Console]::KeyAvailable) {      # fast typing: read what is there, then draw once
            $k = [Console]::ReadKey($true)
            if (Test-PaletteKey $k) { return }
            $ctrl = $k.Modifiers -band [ConsoleModifiers]::Control
            switch ("$($k.Key)") {
                'Escape' { return }
                'Enter' {
                    if ("$text" -ne $shown) { $rows = @(Get-PaletteRows "$text" $all $cards $find ([Math]::Max(1, $tall - 1))); $on = 0 }
                    if ($rows) { return $rows[$on] }
                }
                'UpArrow' { if ($rows) { $on = ($on + $rows.Count - 1) % $rows.Count } }
                'DownArrow' { if ($rows) { $on = ($on + 1) % $rows.Count } }
                'PageUp' { $on = [Math]::Max(0, $on - $tall) }
                'PageDown' { $on = [Math]::Max(0, [Math]::Min($rows.Count - 1, $on + $tall)) }
                'LeftArrow' { if ($at) { $at-- } }
                'RightArrow' { if ($at -lt $text.Length) { $at++ } }
                'Home' { $at = 0 }
                'End' { $at = $text.Length }
                'Backspace' { if ($ctrl) { [void]$text.Remove(0, $at); $at = 0 } elseif ($at) { $at--; [void]$text.Remove($at, 1) } }
                'Delete' { if ($at -lt $text.Length) { [void]$text.Remove($at, 1) } }
                default {
                    $add = ''
                    if ($ctrl -and $k.Key -eq 'V') { try { Add-Type -AssemblyName System.Windows.Forms; $add = [Windows.Forms.Clipboard]::GetText() -replace '[\x00-\x1f\x7f]+', ' ' } catch { } }
                    elseif ([int]$k.KeyChar -ge 32 -and [int]$k.KeyChar -ne 127) { $add = "$($k.KeyChar)" }
                    $add = $add.Substring(0, [Math]::Min($add.Length, 200 - $text.Length))
                    if ($add) { [void]$text.Insert($at, $add); $at += $add.Length }
                }
            }
        }
    }
}

function Get-PaletteRows($text, $all, $cards, $find, $most) {
    if (-not $text.Trim()) {
        # Before you type: what you used last, then what makes sense now.
        $by = @{}; foreach ($i in $all) { $by[$i.id] = $i }
        $seen = @{}; $list = @(foreach ($r in @(Get-Recent)) {
            $i = $by[$r.id]
            if (-not $i -and $r.id -like 'File:*') { $f = $r.id.Substring(5); if (Test-Path -LiteralPath $f) { $i = New-FileItem $f } }
            if ($i) { $i.tag = 'USED'; $i }
        }) | Select-Object -First 6
        foreach ($i in $list) { $seen[$i.id] = 1 }
        $list
        $last = Get-LastProject
        $next = @(if ($last) { "Project:$($last.p.path)" }) + @($all | Where-Object { $_.kind -eq 'Mission' -and $null -ne (Get-Days $_.arg.due) -and (Get-Days $_.arg.due) -le 1 } | Select-Object -First 2 | ForEach-Object { $_.id }) +
            'Action:AI AGENT', 'Action:JARVIS', 'Action:TOOLBOX', 'Action:VAULT', 'Action:Missions', 'Action:biggest', 'Action:SETTINGS'
        foreach ($id in $next) { if ($by[$id] -and -not $seen[$id]) { $seen[$id] = 1; $by[$id].tag = ''; $by[$id] } }
        return
    }
    $own = @(Get-Sentences $text); $own
    $hits = $find::Find($text, $cards, 40)
    $list = @(for ($i = 0; $i -lt $hits.Count; $i += 2) { @{ s = $hits[$i]; i = $all[$hits[$i + 1]] } })
    $list += @($find::Files($text, 12) | ForEach-Object { $s, $f = $_.Split('|', 2); @{ s = [int]$s - 60; i = (New-FileItem $f) } })
    if (@($own | Where-Object { $_.arg.path })) { $list = @($list | Where-Object { $_.i.id -ne 'Action:last' }) }      # the same project twice
    $list = @($list | Sort-Object { -$_.s } | Select-Object -First $most)

    foreach ($x in $list) { $x.i.tag = ''; $x.i }
    try { $who = (Get-Agent).name } catch { return }
    New-PaletteItem 'Ask' '' "Ask $who`: $text" "Opens $who. $($Access[(Get-Level)][0]). Your words go to its company." '' { Start-Agent $null $args[0] } $text 0 | ForEach-Object { $_.id = ''; $_ }
}
function New-FileItem($f) {
    $doc = $f -match $SafeOpen
    New-PaletteItem 'File' $f (Split-Path -Leaf $f) "$(if ($doc) { 'Opens it' } else { 'Shows it in its folder' }).  $(Split-Path $f)" '' { Open-FoundFile $args[0] } $f 0
}

function Get-PaletteBox($left, $top, $wide, $tall, $text, $at, $rows, $on, $first) {
    # The whole box as one string, so it never flickers. Every line is padded to the full width.
    $in = $wide - 2; $side = "$($C.dim)$([char]0x2502)"; $sb = New-Object Text.StringBuilder; $r = $top
    $put = { param($colour, $s) if ($s.Length -gt $in) { $s = $s.Substring(0, $in) }; [void]$sb.Append("$E[$r;${left}H$($C.black)$side$colour").Append($s.PadRight($in)).Append("$($C.black)$side") }
    $rule = { param($a, $b) [void]$sb.Append("$E[$r;${left}H$($C.black)$($C.dim)$([char]$a)$($HLine * $in)$([char]$b)") }
    & $rule 0x256D 0x256E; $r++
    # Long text scrolls so the cursor stays in view.
    $room = $in - 5; $from = [Math]::Max(0, $at - $room); $part = $text.Substring($from); $part = $part.Substring(0, [Math]::Min($room, $part.Length)); $here = $at - $from
    $dot = if ($here -lt $part.Length) { "$($part[$here])" } else { ' ' }; $rest = if ($here -lt $part.Length) { $part.Substring($here + 1) } else { '' }
    $hint = if ($text) { '' } else { ' Type what you want, in your own words' }; $hint = $hint.Substring(0, [Math]::Min($hint.Length, $room))
    [void]$sb.Append("$E[$r;${left}H$($C.black)$side$($C.highlight) $Arrow $($C.white)$($part.Substring(0, $here))$($C.flash)$dot$($C.black)$($C.white)$rest$($C.dim)$hint").Append(' ' * [Math]::Max(0, $in - 4 - $here - $rest.Length - $hint.Length)).Append($side); $r++
    & $rule 0x251C 0x2524; $r++
    $name = [Math]::Max(10, [Math]::Min(34, [int]($in * 0.45))); $info = [Math]::Max(0, $in - $name - 13)
    for ($i = $first; $i -lt $first + $tall; $i++) {
        if ($i -ge $rows.Count) { & $put $C.dim $(if (-not $rows -and $i -eq $first -and -not $text) { '   One moment...' } else { '' }) }
        else {
            $x = $rows[$i]; $me = $i -eq $on; $bg = if ($me) { $C.bar } else { $C.black }
            if ($x.kind -eq 'Ask') { $n = (Get-Cut $x.name ([Math]::Max(12, $in - 13))); $d = ''; $wn = $in - 13 + 1 } else { $n = Get-Cut $x.name $name; $d = if ($info -gt 8) { Get-Cut $x.info $info } else { '' }; $wn = $name + 1 }
            $kind = if ($x.tag) { $x.tag } else { $x.kind.ToUpper() }
            $line = "$bg$(if ($me) { "$($C.highlight)$Arrow " } else { '  ' })$(if ($me) { $C.white } else { $C.text })$($n.PadRight($wn))$(if ($me) { $C.text } else { $C.dim })$($d.PadRight([Math]::Max(0, $in - $wn - 11)))$(if ($me) { $C.highlight } else { $C.accent })$($kind.PadLeft(8)) "
            [void]$sb.Append("$E[$r;${left}H$($C.black)$side$line$($C.black)$side")
        }
        $r++
    }
    & $rule 0x251C 0x2524; $r++
    $foot = if ($rows -and $rows[$on].kind -eq 'Ask') { " $($rows[$on].info)" } else { ' Up / Down     Enter = open     Esc = close' }
    $note = if ($text) { "$($rows.Count) found " } else { 'Works in this window only ' }
    if ($foot.Length + $note.Length + 2 -gt $in) { $note = '' }
    & $put $C.dim ($foot.PadRight($in - $note.Length) + $note); $r++
    & $rule 0x2570 0x256F
    $sb.ToString()
}
