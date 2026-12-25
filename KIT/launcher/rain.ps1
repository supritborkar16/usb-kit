# The opening where the name forms out of purple rain. Any theme can have it instead of its own, see openings.ps1. layouts.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$RainCode = @'
public class KitRain {
    // Rain in three depths. Far rain is thin, dim and slow, and lands high on the ground. Near rain is wide, bright and fast.
    // The last drops to fall leave the letters of the name behind.
    class Drop { public int X, Deep, Land; public double Y, Speed, Len; }
    class Ring { public double X, Born; public int Row, Deep; }
    [DllImport("winmm.dll")] public static extern int timeBeginPeriod(int ms);      // lets Windows wait for a few ms instead of 16
    [DllImport("winmm.dll")] public static extern int timeEndPeriod(int ms);
    readonly KitGrid g; readonly Random dice = new Random(); readonly List<Drop> drops = new List<Drop>(); readonly List<Ring> rings = new List<Ring>();
    readonly KitWord word; readonly string[] art; readonly double[] start; readonly double[,] glow; readonly int[] dots = new int[64];
    readonly int back, rain, from, to, row, col, wide, high, W, H; readonly string under; double last;
    static readonly double[] Slow = { 11, 24, 46 }, Long = { 4.5, 8, 13 }, Bright = { 0.34, 0.66, 1 };
    const double Fall = 44;
    public KitRain(KitGrid grid, KitWord word, string[] art, string line, int back, int rain, int from, int to) {
        g = grid; W = g.W; H = g.H; this.word = word; this.art = art; under = line; this.back = back; this.rain = rain; this.from = from; this.to = to;
        wide = art != null ? art[0].Length : word.Cols; high = art != null ? art.Length : word.Rows; col = (W - wide) / 2; row = Math.Max(1, (H - high) / 2 - 2); glow = new double[H, W];
        for (int i = 0; i < W * 8 / 5; i++) { int deep = i % 20 < 10 ? 0 : i % 20 < 16 ? 1 : 2; drops.Add(New(deep, -dice.NextDouble() * H * (deep == 2 ? 2.4 : 1.3))); }
        start = new double[wide]; double drift = 0;
        for (int x = 0; x < wide; x++) { drift = 0.75 * drift + 0.25 * dice.NextDouble(); start[x] = 1.25 + 1.2 * dice.NextDouble() + 0.5 * drift; }
    }
    Drop New(int deep, double y) {
        double near = 0.82 + 0.36 * dice.NextDouble();
        return new Drop { X = dice.Next(W), Deep = deep, Y = y, Speed = Slow[deep] * near, Len = Long[deep] * near * (0.8 + 0.4 * dice.NextDouble()), Land = H - new[] { 6, 4, 2 }[deep] + dice.Next(2) };
    }
    void Glow(int r, int c, double v) { if (r >= 0 && c >= 0 && r < H && c < W) glow[r, c] += v; }
    int Ground(int r, int c) {
        // Night at the top, a little violet mist near the ground, and the light of what falls.
        double mist = Math.Max(0, (r - H * 0.55) / (H * 0.45)); return KitGrid.Mix(back, rain, Math.Min(0.5, 0.11 * mist * mist + glow[r, c]));
    }
    void Streak(int x, double y, double len, int deep, int land, double power) {
        // y = where the front of the drop is. The front place is as bright as the part of it that is already wet, so it glides.
        int head = (int)Math.Floor(y);
        for (int k = 0; k <= len + 1; k++) {
            int r = head - k; if (r < 0 || r >= H || r > land) continue;
            double far = y - r - 1, f = (far < 0 ? 1 + far : Math.Pow(Math.Max(0, 1 - far / len), 1.5)) * Bright[deep] * power; if (f < 0.02) continue;
            if (deep == 2) { Glow(r, x, 0.10 * f); Glow(r, x - 1, 0.05 * f); Glow(r, x + 1, 0.05 * f); }
            int c = KitGrid.Mix(rain, 0xffffff, deep == 2 ? Math.Max(0, 0.8 - 0.3 * Math.Abs(far)) : deep == 1 ? 0.12 : 0);
            light[r, x] = Math.Max(light[r, x], f); if (deep >= depth[r, x]) { depth[r, x] = deep; tone[r, x] = c; }
        }
    }
    double[,] light; int[,] depth, tone;
    // t = seconds since the start, stop = when no new rain falls, veil = how far the picture has faded into the next page.
    public string Frame(double t, double stop, bool whole, double veil, int next) {
        double step = Math.Min(0.1, t - last); last = t;
        if (light == null) { light = new double[H, W]; depth = new int[H, W]; tone = new int[H, W]; }
        Array.Clear(glow, 0, glow.Length); Array.Clear(light, 0, light.Length); Array.Clear(depth, 0, depth.Length);
        for (int i = drops.Count - 1; i >= 0; i--) {
            var d = drops[i]; bool above = d.Y < d.Land + 1; d.Y += d.Speed * step;
            if (above && d.Y >= d.Land + 1) rings.Add(new Ring { X = d.X, Row = d.Land, Born = t, Deep = d.Deep });
            if (d.Y - d.Len > d.Land + 1) { if (t < stop) drops[i] = New(d.Deep, -dice.NextDouble() * (d.Deep == 2 ? 34 : 8)); else drops.RemoveAt(i); continue; }
            Streak(d.X, d.Y, d.Len, d.Deep, d.Land, 1);
        }
        // Every column of the name has its own drop.
        double formed = 0;
        for (int x = 0; x < wide; x++) {
            double y = (t - start[x]) * Fall; if (y < 0) continue;
            formed += Math.Min(1, Math.Max(0, (y - row - high) / 12)) / wide;
            if (y - 9 < row + high) Streak(col + x, Math.Min(y, row + high), 9, x % 3 == 0 ? 2 : 1, row + high - 1, 1);
        }
        for (int r = Math.Max(0, row - 3); r < H; r++) for (int c = Math.Max(0, col - 14); c < Math.Min(W, col + wide + 14); c++) {
            // The name lights the air around it, and the wet ground below.
            double dx = Math.Max(0, Math.Abs(c - W / 2.0) - wide * 0.36) / 12, up = (r - row - high * 0.55) / 4.5, low = (r - H + 3) / 2.6;
            glow[r, c] += formed * Math.Exp(-dx * dx) * (0.10 * Math.Exp(-up * up) + 0.12 * Math.Exp(-low * low));
        }
        g.Clear(back);
        string mark = KitGrid.Fine ? "\u2502\u258e\u258c" : "\u2502\u2502\u258c";
        for (int r = 0; r < H; r++) for (int c = 0; c < W; c++) {
            int b = Ground(r, c); double v = light[r, c];
            if (v > 0.02) g.Text(r, c, mark[depth[r, c]].ToString(), KitGrid.Mix(b, tone[r, c], v), b); else g.Text(r, c, " ", 0, b);
        }
        // Rings spread where drops land, flat because you look at them from the side.
        for (int i = rings.Count - 1; i >= 0; i--) {
            var o = rings[i]; double age = (t - o.Born) / (0.35 + 0.15 * o.Deep); if (age > 1) { rings.RemoveAt(i); continue; }
            double reach = age * (1.2 + 1.6 * o.Deep); int c1 = (int)Math.Round(o.X - reach), c2 = (int)Math.Round(o.X + reach); double v = (1 - age) * (0.3 + 0.3 * o.Deep);
            for (int c = c1; c <= c2; c++) if (c >= 0 && c < W && (c - c1 < 1 + o.Deep || c2 - c < 1 + o.Deep) && light[o.Row, c] < 0.1) g.Text(o.Row, c, "\u2500", KitGrid.Mix(Ground(o.Row, c), KitGrid.Mix(rain, 0xffffff, 0.35), v), KitGrid.Keep);
        }
        // The letters
        for (int r = 0; r < high; r++) for (int x = 0; x < wide; x++) {
            double y = (t - start[x]) * Fall - row - r; if (y < 0) continue;
            int b = Ground(row + r, col + x), c = KitGrid.Mix(0xffffff, KitGrid.Mix(from, to, 0.15 * r / high + 0.85 * x / wide), y / 34);
            if (art != null) { if (art[r][x] != ' ') g.Text(row + r, col + x, art[r][x].ToString(), KitGrid.Mix(b, c, y), b); continue; }
            bool any = false;
            for (int i = 0; i < 64; i++) { double v = word.At(x * 8 + (i & 7), r * 8 + (i >> 3)); if (v > 0) any = true; dots[i] = KitGrid.Mix(b, c, v * Math.Min(1, y)); }
            if (any) g.Fit(row + r, col + x, dots);
        }
        double say = Math.Min(1, (t - 3.5) / 0.7);
        if (say > 0 && under.Length > 0) {
            int c = (W - under.Length) / 2, r = row + high + 1;
            for (int i = -2; i < under.Length + 2; i++) if (c + i >= 0 && c + i < W) { int b = Ground(r, c + i); g.Text(r, c + i, i < 0 || i >= under.Length ? " " : under[i].ToString(), KitGrid.Mix(b, to, say), b); }
        }
        if (veil > 0) g.Veil(next, veil);
        return g.Frame(whole);
    }
}
'@

function Show-RainOpening([switch]$Now) {
    # Returns $true when it played, so the usual opening is skipped. Any key ends it.
    if (-not $Now -and ((Get-OpeningId) -ne 'rain' -or -not $Set.animations -or -not (Test-Window))) { return $false }
    $quick = $false
    try {
        Start-Grid
        $size = Get-Size
        $g = New-Object KitGrid ([Console]::WindowWidth), ([Console]::WindowHeight), 0, 0
        $ink = Get-LookColours @{ back = '#02030a'; rain = '#7a5cff'; from = '#ffffff'; to = '#a78bfa' } @('rain', 'to') 'rain'
        # Your theme's own title is used as it is. Any other name is set in smooth letters.
        $rows = $null; $word = $null
        if (Find-ThemeFile 'title' 'txt') { $rows = [string[]](Get-FrontWord ($g.W - 4)) } else { $word = New-Object KitWord ((Get-OpeningName).ToUpper()), 'Segoe UI Semibold', $false, 6, ($g.W - 16), 0.07 }
        $rain = New-Object KitRain $g, $word, $rows, $(if ($Set.greeting) { "$($T.hello)" } else { '' }), $ink.back, $ink.rain, $ink.from, $ink.to
        # At the end it fades into the page that comes next.
        $next = if ($script:T.whole) { $script:T.ink.back } else { 0 }
        Clear-Keys
        Play 'opening'
        [void][KitRain]::timeBeginPeriod(1); $quick = $true
        $clock = [Diagnostics.Stopwatch]::StartNew(); $whole = $true; $end = 6.4
        while (($t = $clock.Elapsed.TotalSeconds) -lt $end) {
            Out-Raw $rain.Frame($t, 3.9, $whole, [Math]::Max(0, ($t - $end + 0.5) / 0.5), $next); $whole = $false
            if ([Console]::KeyAvailable) { Clear-Keys; break }
            if ((Get-Size) -ne $size) { break }
            $wait = 16 - ($clock.Elapsed.TotalSeconds - $t) * 1000
            if ($wait -ge 1) { [Threading.Thread]::Sleep([int]$wait) }
        }
        if ((Get-Size) -eq $size) { Out-Raw $rain.Frame($end, 0, $false, 1, $next) }      # also when a key ended it early
        $true
    } catch { $script:Note = $null; Show-Note 'THE OPENING COULD NOT PLAY' $_.Exception.Message; $false }
    finally { if ($quick) { [void][KitRain]::timeEndPeriod(1) } }
}
