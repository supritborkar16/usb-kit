# Makes the sounds of the whole themes' openings, KIT\sounds\opening-<theme>.wav. Every sound is worked out here, nothing is a recording.
# The times are those of the scenes in KIT\launcher\opening-scenes.ps1. Change one, then change the other.
#   powershell -ExecutionPolicy Bypass -File tools\make_sounds.ps1            all of them
#   powershell -ExecutionPolicy Bypass -File tools\make_sounds.ps1 deck,ink   only these
param([string]$Only = '', [string]$Out = (Join-Path (Split-Path $PSScriptRoot) 'KIT\sounds'))
Add-Type -TypeDefinition @'
using System; using System.IO;
public class Track {
    const int Rate = 32000; readonly int n; readonly double[] L, R; readonly Random dice = new Random(7);
    public Track(double seconds) { n = (int)(seconds * Rate); L = new double[n]; R = new double[n]; }
    void Put(int i, double v, double pan) { if (i < 0 || i >= n) return; L[i] += v * Math.Min(1, 1 - pan); R[i] += v * Math.Min(1, 1 + pan); }
    static double Wave(string k, double p) {
        double s = Math.Sin(p * 2 * Math.PI), f = p - Math.Floor(p);
        switch (k) { case "square": return f < 0.5 ? 0.6 : -0.6; case "soft": return s + 0.35 * Math.Sin(p * 4 * Math.PI) + 0.15 * Math.Sin(p * 6 * Math.PI); case "saw": { double v = 0; for (int h = 1; h < 9; h++) v += Math.Sin(p * h * 2 * Math.PI) / h; return v * 0.6; } default: return s; }
    }
    // A note from f1 to f2. rise = how long it takes to get loud, fall = how quickly it dies after that (0 = it stays until the end).
    public void Note(double at, double len, double f1, double f2, double loud, double rise, double fall, string kind, double pan) {
        double p = 0; int m = (int)(len * Rate), a = (int)(at * Rate);
        for (int i = 0; i < m; i++) { double t = (double)i / Rate, u = t / len; p += f1 * Math.Pow(f2 / f1, u) / Rate; double e = Math.Min(1, t / Math.Max(0.002, rise)) * (fall > 0 ? Math.Exp(-Math.Max(0, t - rise) * fall) : 1) * Math.Min(1, (len - t) / Math.Min(0.05, len / 3)); Put(a + i, Wave(kind, p) * e * loud, pan); }
    }
    public void Pluck(double at, double f, double loud, double pan) { Note(at, 1.6, f, f, loud, 0.002, 4.5, "sine", pan); Note(at, 0.8, f * 2.01, f * 2, loud * 0.4, 0.002, 8, "sine", pan); Note(at, 0.25, f * 4.03, f * 4, loud * 0.22, 0.002, 22, "sine", pan); }
    public void Chord(double at, double len, double[] f, double loud, double rise, double fall, string kind) { for (int i = 0; i < f.Length; i++) { double pan = f.Length < 2 ? 0 : (i * 2.0 / (f.Length - 1) - 1) * 0.5; Note(at, len, f[i], f[i], loud, rise, fall, kind, pan); Note(at, len, f[i] * 1.004, f[i] * 1.004, loud * 0.6, rise, fall, kind, -pan); } }
    // Air: noise around a pitch that moves from f1 to f2. shape: 0 = a swell, 1 = loud at once, 2 = louder to the end.
    public void Air(double at, double len, double f1, double f2, double width, double loud, int shape, double pan1, double pan2) {
        double lo = 0, band = 0; int m = (int)(len * Rate), a = (int)(at * Rate);
        for (int i = 0; i < m; i++) { double u = (double)i / m, f = 2 * Math.Sin(Math.PI * Math.Min(6000, f1 * Math.Pow(f2 / f1, u)) / Rate); double x = dice.NextDouble() * 2 - 1; lo += f * band; double hi = x - lo - width * band; band += f * hi; double e = shape == 0 ? Math.Sin(Math.PI * u) : shape == 1 ? Math.Min(1, i / 40.0) * Math.Pow(1 - u, 3) : u * u * Math.Min(1, (1 - u) * 30); Put(a + i, band * e * loud, pan1 + (pan2 - pan1) * u); }
    }
    public void Thump(double at, double loud) { Note(at, 0.45, 150, 42, loud, 0.002, 9, "sine", 0); Air(at, 0.06, 900, 300, 1, loud * 0.35, 1, 0, 0); }
    public void Click(double at, double f, double loud, double pan) { Air(at, 0.03, f, f * 0.7, 0.6, loud, 1, pan, pan); Note(at, 0.03, f * 0.5, f * 0.35, loud * 0.4, 0.001, 90, "sine", pan); }
    public void Bubble(double at, double f, double loud, double pan) { Note(at, 0.11, f, f * 1.9, loud, 0.004, 22, "sine", pan); }
    public void Room(double wet, double size) {
        // Some space around it: a few echoes that feed each other.
        int[] d = { 1116, 1277, 1422, 1617 }; foreach (int side in new[] { 0, 1 }) { var s = side == 0 ? L : R; var sum = new double[n];
            foreach (int q in d) { int k = (int)(q * size) + side * 23; var b = new double[k]; double low = 0; for (int i = 0; i < n; i++) { double o = b[i % k]; low = o * 0.7 + low * 0.3; b[i % k] = s[i] + low * 0.8; sum[i] += o; } }
            foreach (int q in new[] { 556, 225 }) { var b = new double[q]; for (int i = 0; i < n; i++) { double o = b[i % q], x = sum[i]; b[i % q] = x + o * 0.5; sum[i] = o - x * 0.5; } }
            for (int i = 0; i < n; i++) s[i] += sum[i] * wet * 0.25; }
    }
    public string Save(string file, double top) {
        double most = 1e-9; for (int i = 0; i < n; i++) most = Math.Max(most, Math.Max(Math.Abs(L[i]), Math.Abs(R[i]))); double k = 1.6 / most, edge = Math.Tanh(1.6), all = 0, sum = 0; for (int i = 0; i < n; i++) { double v = Math.Tanh(L[i] * k) / edge * top; sum += v * v; } top *= Math.Min(1, 0.13 / Math.Sqrt(sum / n));      // a little rounded at the top, so quiet parts are easier to hear
        using (var w = new BinaryWriter(File.Create(file))) {
            w.Write(0x46464952); w.Write(36 + n * 4); w.Write(0x45564157); w.Write(0x20746d66); w.Write(16); w.Write((short)1); w.Write((short)2); w.Write(Rate); w.Write(Rate * 4); w.Write((short)4); w.Write((short)16); w.Write(0x61746164); w.Write(n * 4);
            for (int i = 0; i < n; i++) { double fade = Math.Min(1, (n - i) / (Rate * 0.5)); foreach (var s in new[] { L, R }) { double v = Math.Tanh(s[i] * k) / edge * top * fade; all += v * v; w.Write((short)(v * 32767)); } }
        }
        return string.Format("{0,-22} {1:n1} s  {2:n0} KB  loudness {3:n1} dB", Path.GetFileName(file), (double)n / Rate, n * 4 / 1024.0, 10 * Math.Log10(all / n / 2));
    }
}
'@
$five = 261.6, 293.7, 329.6, 392.0, 440.0, 523.3, 587.3, 659.3, 784.0, 880.0      # five notes that always sound well together
$make = [ordered]@{
    ink = { $t.Note(0.1, 0.45, 1500, 700, 0.05, 0.2, 0, 'sine', 0); $t.Note(0.55, 0.16, 320, 1150, 0.7, 0.003, 16, 'sine', 0); $t.Thump(0.55, 0.6); $t.Air(0.58, 1.4, 260, 700, 0.9, 0.3, 0, -0.4, 0.4); $t.Air(2.1, 1.0, 900, 300, 0.9, 0.22, 0, 0.5, 0)
        $i = 0; foreach ($f in 220, 261.6, 329.6, 440) { $t.Pluck(2.15 + 0.26 * $i, $f, 0.42, (0.3 * $i - 0.45)); $i++ }; $t.Thump(3.4, 0.9); $t.Click(3.4, 1800, 0.4, 0.4); $t.Pluck(3.42, 220, 0.5, 0); $t.Pluck(3.42, 659.3, 0.28, 0.3); $t.Room(0.5, 1.5) }
    refined = { $t.Note(0, 1.75, 48, 104, 0.5, 1.4, 0, 'saw', 0); $t.Note(0.3, 1.45, 220, 830, 0.12, 1.2, 0, 'sine', 0); $t.Air(0.2, 1.55, 300, 4200, 0.5, 0.32, 2, -0.3, 0.3); for ($i = 0; $i -lt 4; $i++) { $t.Click(0.4 + 0.27 * $i, 1400 + 500 * $i, 0.5, (0.4 - 0.27 * $i)); $t.Note(0.4 + 0.27 * $i, 0.3, 330 * [Math]::Pow(1.26, $i), 330 * [Math]::Pow(1.26, $i), 0.14, 0.01, 9, 'sine', 0) }
        $t.Thump(1.75, 1.5); $t.Air(1.75, 1.5, 3500, 250, 0.8, 0.6, 1, 0, 0); $t.Chord(1.78, 2.9, [double[]](110, 164.8, 220, 277.2, 329.6), 0.17, 0.05, 0.9, 'soft'); $t.Note(1.8, 2, 1318, 1318, 0.06, 0.02, 2, 'sine', 0.3); $t.Room(0.7, 1.7) }
    poster = { for ($i = 0; $i -lt 21; $i++) { $t.Click($i / 14, 700, 0.12, 0) }; foreach ($s in 0, 0.5, 1.0) { $t.Note($s, 0.11, 1000, 1000, 0.32, 0.004, 0, 'sine', 0) }
        $t.Thump(1.5, 1.2); $t.Air(1.5, 0.5, 5000, 500, 0.9, 0.35, 1, 0, 0); $t.Chord(1.55, 3.7, [double[]](65.4, 98, 130.8), 0.3, 1.3, 0.35, 'saw'); $t.Chord(2.0, 3.2, [double[]](196, 261.6, 329.6, 392), 0.13, 1.1, 0.5, 'saw'); $t.Chord(3.1, 2.2, [double[]](523.3, 659.3, 784), 0.08, 0.3, 1.1, 'soft'); $t.Thump(3.1, 0.7); $t.Room(0.8, 1.9) }
    metro = { $t.Air(0, 1.4, 500, 1800, 0.7, 0.16, 0, -0.8, 0.8); $i = 0; foreach ($s in 0.17, 0.21, 0.26, 0.37, 0.43, 0.5) { $t.Pluck($s * 1.73, $five[$i], 0.34, (-0.5 + 0.2 * $i)); $i++ }; $t.Pluck(1.35, 1046.5, 0.25, -0.5)
        $t.Air(1.6, 1.4, 130, 260, 0.35, 0.5, 0, -0.9, 0); $t.Note(1.7, 1.2, 180, 90, 0.12, 0.3, 0, 'saw', -0.2); $t.Air(2.75, 0.3, 4500, 2500, 0.7, 0.14, 1, 0, 0); $i = 0; foreach ($f in 659.3, 523.3, 784) { $t.Pluck(2.85 + 0.2 * $i, $f, 0.5, 0); $i++ }; $t.Air(3.4, 1.1, 170, 380, 0.35, 0.5, 0, 0, 0.9); $t.Note(3.4, 1.0, 90, 220, 0.12, 0.3, 0, 'saw', 0.4); $t.Room(0.45, 1.6) }
    prompt = { for ($i = 0; $i -lt 7; $i++) { $s = 0.76 + $i * 0.95 / 6; $t.Click($s, 1900 + 170 * ($i * 5 % 4), 0.75, (0.12 * $i - 0.36)); $t.Click($s + 0.055, 1100, 0.2, (0.12 * $i - 0.36)) }; $t.Click(2.15, 900, 1.1, 0.3); $t.Thump(2.16, 0.9)
        $t.Chord(2.15, 2.6, [double[]](110, 164.8, 246.9, 277.2), 0.16, 0.5, 0.6, 'soft'); $t.Air(2.15, 1.5, 250, 2600, 0.8, 0.22, 0, -0.3, 0.3); $t.Pluck(2.5, 554.4, 0.16, 0.3); $t.Pluck(2.75, 740, 0.14, -0.3); $t.Pluck(3.0, 987.8, 0.12, 0); $t.Room(0.7, 1.7) }
    tiles = { for ($i = 0; $i -lt 46; $i++) { $s = 0.25 + 1.55 * $i / 46 + 0.012 * ($i * 7 % 5); $p = $i % 9 / 4.5 - 0.9; $t.Click($s, 1500 + 210 * ($i * 5 % 7), 0.34, $p); if ($i % 4 -eq 0) { $t.Pluck($s, $five[($i / 4) % 10], 0.12, $p) } }; $t.Air(2.5, 0.75, 2400, 500, 0.6, 0.3, 0, 0, 0)
        for ($i = 0; $i -lt 7; $i++) { $t.Pluck(2.52 + 0.07 * $i, $five[$i], 0.22, (0.2 * $i - 0.6)) }; $t.Thump(3.1, 0.6); $t.Chord(3.1, 1.5, [double[]](261.6, 329.6, 392, 523.3), 0.12, 0.01, 2, 'soft'); $t.Room(0.4, 1.3) }
    case = { $t.Note(0, 4.6, 58, 58, 0.09, 0.6, 0, 'saw', 0); $t.Air(0, 4.6, 180, 140, 0.5, 0.1, 0, -0.3, 0.3); for ($i = 0; $i -lt 16; $i++) { $t.Click(0.06 + 0.045 * $i + 0.01 * ($i * 3 % 4), 2300 + 260 * ($i % 3), 0.18, ($i / 16 - 0.5)) }; $t.Click(0.38, 1200, 0.7, -0.5)
        $t.Air(2.15, 0.45, 300, 1500, 0.6, 0.55, 2, -0.6, 0.6); $t.Thump(2.6, 1.0); $t.Chord(2.6, 2.1, [double[]](73.4, 110, 146.8), 0.2, 0.01, 1.6, 'soft'); foreach ($s in 2.85, 2.98, 3.1, 3.2) { $t.Air($s, 0.14, 2600, 3400, 0.5, 0.2, 0, -0.4, 0.4) }; $t.Pluck(3.35, 293.7, 0.35, 0.1); $t.Pluck(3.35, 349.2, 0.25, -0.1); $t.Room(0.9, 2.1) }
    paper = { $s = 0.05; for ($i = 0; $i -lt 4; $i++) { $d = 0.22 + 0.08 * $i; $t.Air($s, $d, 500, 1500, 0.5, (0.35 + 0.13 * $i), 0, (-0.7 + 1.4 * ($i % 2)), (0.7 - 1.4 * ($i % 2))); $s += $d * 0.92 }; $t.Thump(1.35, 1.5); $t.Air(1.35, 0.25, 3000, 900, 1.2, 0.8, 1, 0, 0); $t.Air(1.55, 0.35, 4200, 3000, 1, 0.12, 0, 0.3, -0.2)
        $t.Pluck(1.75, 784, 0.32, 0.2); $t.Pluck(1.75, 1568, 0.12, 0.2); $i = 0; foreach ($f in 392, 493.9, 587.3) { $t.Pluck(2.1 + 0.16 * $i, $f, 0.24, (0.3 * $i - 0.3)); $i++ }; $t.Chord(2.55, 1.8, [double[]](196, 246.9, 293.7), 0.1, 0.05, 1.2, 'soft'); $t.Air(4.0, 0.7, 500, 1700, 0.7, 0.22, 0, 0, 0); $t.Room(0.4, 1.3) }
    talk = { $t.Bubble(0.12, 420, 0.6, -0.4); foreach ($s in 0.35, 0.5, 0.65, 0.8) { $t.Click($s, 1300, 0.1, -0.4) }; $t.Bubble(0.97, 560, 0.7, -0.4); $t.Bubble(1.47, 380, 0.7, 0.5); $t.Bubble(1.55, 520, 0.4, 0.5); $t.Bubble(2.32, 420, 0.6, -0.4); foreach ($s in 2.55, 2.7, 2.85) { $t.Click($s, 1300, 0.1, -0.4) }
        $t.Bubble(2.96, 300, 0.8, 0); for ($i = 0; $i -lt 7; $i++) { $t.Pluck(3.08 + 0.045 * $i, $five[$i + 1], 0.2, (0.15 * $i - 0.45)) }; $t.Chord(3.4, 1.2, [double[]](196, 293.7, 392), 0.1, 0.02, 1.8, 'soft'); $t.Room(0.35, 1.2) }
    deck = { $t.Air(0, 0.95, 300, 900, 0.6, 0.18, 0, -0.9, -0.3); $t.Click(0.72, 900, 0.3, 0); $t.Click(1.28, 700, 0.9, -0.2); $t.Air(1.28, 0.12, 2500, 900, 0.5, 0.5, 1, -0.2, -0.2); for ($i = 0; $i -lt 40; $i++) { $t.Click(1.1 + 3.7 * (($i * 0.618) % 1), 3800, 0.06, (($i * 0.37) % 1.6 - 0.8)) }
        $bass = 55, 55, 65.4, 73.4, 82.4, 73.4, 65.4, 55; for ($i = 0; $i -lt 8; $i++) { $s = 1.3 + 0.46 * $i; $t.Thump($s, 1.0); $t.Air($s + 0.23, 0.07, 5500, 5000, 0.8, 0.2, 1, 0.3, 0.3); if ($i % 2) { $t.Air($s, 0.16, 1900, 1400, 0.9, 0.42, 1, 0, 0) }; $t.Note($s + 0.02, 0.4, $bass[$i], $bass[$i], 0.42, 0.01, 4, 'saw', 0) }
        foreach ($s in 1.3, 2.105, 3.14, 3.945) { $t.Chord($s, 0.7, [double[]](220, 261.6, 329.6, 392), 0.1, 0.005, 5, 'saw') }; for ($i = 0; $i -lt 7; $i++) { $t.Pluck(1.32 + 0.115 * $i, $five[$i + 3], 0.16, (0.15 * $i - 0.1)) }; $t.Room(0.3, 1.2) }
    orbit = { $t.Note(0, 4.8, 55, 55, 0.24, 1, 0, 'soft', 0); $t.Chord(0.2, 4.4, [double[]](110, 164.8, 246.9), 0.08, 1.4, 0.2, 'soft'); for ($i = 0; $i -lt 6; $i++) { $t.Note(0.25 + 0.09 * $i, 0.5, 700 + 160 * $i, 500 + 160 * $i, 0.05, 0.1, 5, 'sine', (0.3 * $i - 0.75)) }; foreach ($s in 0.4, 0.95, 1.45) { $t.Air($s, 0.7, 400, 900, 0.4, 0.16, 0, -0.9, 0.9) }
        $k = 0; foreach ($i in 0, 1, 2, 4, 5, 6) { $t.Pluck(2.28 + 0.11 * $i, $five[$k + 2], 0.38, (0.3 * $k - 0.75)); $k++ }; $t.Air(2.9, 1.7, 700, 2600, 0.3, 0.12, 0, -0.8, 0.8); $t.Pluck(3.3, 1318, 0.12, 0.3); $t.Pluck(3.7, 1760, 0.08, -0.3); $t.Room(1.0, 2.2) }
    pane = { for ($i = 0; $i -lt 7; $i++) { $p = 0.28 * $i - 0.84; $s = 0.05 + 0.07 * $i; $t.Air($s, 0.4, 400, 1400, 0.6, 0.2, 0, $p, $p); $t.Pluck($s + 0.2, $five[$i], 0.36, $p); $t.Air(1.2 + 0.07 * $i, 0.42, 1300, 400, 0.6, 0.2, 0, $p, $p); $t.Pluck(1.5 + 0.07 * $i, $five[$i + 3], 0.2, $p) }
        $t.Chord(2.25, 2.0, [double[]](130.8, 196, 261.6, 329.6, 392), 0.12, 0.08, 1.2, 'soft'); $t.Thump(2.25, 0.6); $i = 0; foreach ($f in 784, 880, 1046.5) { $t.Pluck(2.75 + 0.07 * $i, $f, 0.2, (0.3 * $i - 0.6)); $i++ }; $t.Room(0.5, 1.5) }
    panes = { $t.Note(0, 2.1, 118, 121, 0.06, 0.8, 0, 'saw', 0); $t.Note(0.12, 0.14, 988, 988, 0.4, 0.002, 0, 'square', 0); foreach ($s in 0.35, 0.39, 0.47, 0.51, 0.62, 0.66, 0.7, 0.82, 0.9) { $t.Note($s, 0.03, 160, 110, 0.4, 0.002, 30, 'square', 0.3); $t.Click($s, 800, 0.35, 0.3) }; foreach ($s in 1.27, 1.34, 1.41) { $t.Click($s, 2100, 0.7, -0.2) }; $t.Click(1.68, 1100, 0.9, -0.1)
        $t.Air(1.75, 0.38, 300, 1300, 0.6, 0.5, 2, 0, 0); $t.Thump(2.13, 1.3); $t.Click(2.13, 1500, 0.9, 0); $i = 0; foreach ($f in 523.3, 659.3, 784, 1046.5) { $t.Note(2.3 + 0.09 * $i, 0.085, $f, $f, 0.3, 0.002, 0, 'square', 0); $i++ }; $t.Note(2.66, 0.3, 1046.5, 1046.5, 0.3, 0.002, 6, 'square', 0); for ($i = 0; $i -lt 10; $i++) { $t.Click(2.36 + 0.03 * $i, 2600, 0.12, (0.18 * $i - 0.8)) }; $t.Room(0.15, 0.8) }
}
$long = @{ poster = 5.3; deck = 5.0; orbit = 5.0; ink = 4.9; paper = 4.8; case = 4.7; panes = 3.6 }
foreach ($id in $make.Keys) { if ($Only -and $id -notin $Only.Split(',')) { continue }; $t = New-Object Track $(if ($long[$id]) { $long[$id] } else { 4.6 }); & $make[$id]; $t.Save((Join-Path $Out "opening-$id.wav"), 0.72) }
