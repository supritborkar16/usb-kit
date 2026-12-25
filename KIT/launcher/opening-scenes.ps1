# The openings of the whole themes, one scene each. Built together with the drawing engine (layout-grid.ps1). openings.ps1 plays them and loads this file.
# A scene is one function of t, the seconds since the start, so a slow PC shows fewer steps but never falls behind the sound.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$OpeningCode = @'
public class KitOpening {
    // Everything is painted on a sheet with 8 x 8 points for each character place, and KitGrid.Fit turns that into characters.
    // x and y count in half places: a place is 1 wide and 2 high, so a circle is round.
    class Letter { public KitWord W; public double X, Wide; }
    class Line { public int Row, Col, Ink; public string S; public double A; }
    readonly KitGrid g; readonly int W, H, sw, sh; readonly double w, h, cx, cy; readonly int[] px; readonly string kind, hello; readonly string[] words; readonly System.Collections.Hashtable ink;
    readonly List<Letter> L = new List<Letter>(); readonly List<Line> lines = new List<Line>(); double wide; readonly double high; readonly int cap; readonly KitWord[] extra;
    readonly int back; public readonly double End;
    const double Tau = Math.PI * 2;
    public KitOpening(KitGrid grid, string kind, string name, string hello, string[] words, System.Collections.Hashtable ink) {
        g = grid; W = g.W; H = g.H; w = W; h = H * 2; cx = w / 2; cy = h / 2; sw = W * 8; sh = H * 8; px = new int[sw * sh];
        this.kind = kind; this.hello = hello ?? ""; this.words = words; this.ink = ink; back = C("back");
        string font = "Segoe UI Semibold"; bool bold = false; double gap = 0.9, most = w * 0.72; int c = Math.Max(3, Math.Min(9, H / 5)); End = 4.6;
        switch (kind) {
            case "ink": font = "Georgia"; bold = true; End = 5.0; break;
            case "refined": c = Math.Max(3, H / 6); gap = 1.6; End = 4.6; break;
            case "poster": font = "Impact"; c = Math.Max(4, H / 4); gap = 1.3; most = w * 0.8; End = 5.4; break;
            case "metro": font = "Segoe UI"; bold = true; gap = 1.4; break;
            case "prompt": font = "Consolas"; bold = true; gap = 1.8; break;
            case "tiles": font = "Segoe UI"; bold = true; c = Math.Max(3, H / 7); break;
            case "case": font = "Courier New"; bold = true; gap = 1.6; End = 4.8; break;
            case "paper": font = "Georgia"; bold = true; most = Math.Min(w * 0.76, h * 1.35); c = Math.Max(3, Math.Min(8, H / 7)); End = 4.8; break;
            case "talk": c = Math.Max(3, H / 6); most = w * 0.6; break;
            case "deck": font = "Segoe UI Black"; most = w * 0.45; End = 5.0; break;
            case "orbit": font = "Segoe UI Light"; gap = 2.4; End = 5.0; break;
            case "pane": font = "Segoe UI"; bold = true; gap = 1.4; End = 4.4; break;
            case "panes": font = "Consolas"; bold = true; gap = 1.6; most = w * 0.72; End = 5.0; break;
        }
        while (true) {
            // Letter by letter, so each one can move on its own. A long name gets smaller letters and more of the window, down to what you can still read.
            L.Clear(); wide = 0; high = 0;
            foreach (char k in name) {
                if (k == ' ') { L.Add(new Letter { X = wide, Wide = c * 0.75 }); wide += c * 0.75 + gap; continue; }
                var q = new KitWord(k.ToString(), font, bold, c, 9999, 0); double ends = 0;
                for (int x = q.Cols * 8 - 1; x >= 0 && ends == 0; x--) for (int y = 0; y < q.Rows * 8; y++) if (q.At(x, y) > 0.3) { ends = (x + 1) / 8.0; break; }
                L.Add(new Letter { W = q, X = wide, Wide = ends }); wide += ends + gap;
            }
            foreach (var l in L) l.X = Math.Round(l.X);      // letters on whole places have clean edges
            wide -= gap; if (wide <= most) break;
            if (c > 3) { c = Math.Min(c - 1, Math.Max(3, (int)(c * most / wide))); continue; }
            if (gap > 0.7) { gap = 0.7; font = "Segoe UI Semibold"; bold = false; continue; }
            if (name.Length < 2) break; name = name.Substring(0, name.Length - 1).TrimEnd();
        }
        cap = c; high = c * 2;
        if (kind == "poster") extra = new[] { Digit("3"), Digit("2"), Digit("1") };
    }
    KitWord Digit(string s) { return new KitWord(s, "Arial", true, Math.Max(3, H / 4), 999, 0); }
    int C(string k) { return ink.ContainsKey(k) ? (int)ink[k] : (int)ink["main"]; }

    // ------------------------------------------------ tools
    static int Mix(int a, int b, double t) { return KitGrid.Mix(a, b, t); }
    static double Row(double y) { return 2 * Math.Round(y / 2); }      // the nearest whole row
    static double Clip(double v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
    static double S(double a, double b, double x) { double t = Clip((x - a) / (b - a)); return t * t * (3 - 2 * t); }
    static double Out(double a, double b, double x) { double t = 1 - Clip((x - a) / (b - a)); return 1 - t * t * t; }      // fast, then slow
    static double In(double a, double b, double x) { double t = Clip((x - a) / (b - a)); return t * t * t; }              // slow, then fast
    static double Pop(double a, double b, double x) { double t = Clip((x - a) / (b - a)); if (t <= 0) return 0; t -= 1; return 1 + 2.4 * t * t * t + 1.4 * t * t; }      // a little too far, and back
    static double Hash(int n) { unchecked { int v = n * 374761393 + 668265263; v = (v ^ (v >> 13)) * 1274126177; return ((v ^ (v >> 16)) & 0xffff) / 65535.0; } }
    static double Noise(double x, double y) {
        int a = (int)Math.Floor(x), b = (int)Math.Floor(y); double u = x - a, v = y - b; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v);
        return (Hash(a + b * 57) * (1 - u) + Hash(a + 1 + b * 57) * u) * (1 - v) + (Hash(a + b * 57 + 57) * (1 - u) + Hash(a + b * 57 + 58) * u) * v;
    }
    static double Wrap(double a) { a = a % Tau; return a < 0 ? a + Tau : a; }
    static double Len(double x, double y) { return Math.Sqrt(x * x + y * y); }
    static double Edge(double d) { return Clip(0.5 - d / 0.24); }      // d = how far outside a shape, in half places

    void Fill(int c) { for (int i = 0; i < px.Length; i++) px[i] = c; }
    void Area(double x1, double y1, double x2, double y2, Func<double, double, double> a, int c) { Area(x1, y1, x2, y2, a, (x, y) => c); }
    void Area(double x1, double y1, double x2, double y2, Func<double, double, double> a, Func<double, double, int> c) {
        // a = how much of the colour each point gets. The rows are shared between the processors.
        int l = Math.Max(0, (int)(x1 * 8)), r = Math.Min(sw, (int)(x2 * 8) + 1), t = Math.Max(0, (int)(y1 * 4)), b = Math.Min(sh, (int)(y2 * 4) + 1); if (r <= l || b <= t) return;
        Action<int> row = j => { double y = (j + 0.5) / 4; for (int i = l; i < r; i++) { double x = (i + 0.5) / 8, v = a(x, y); if (v > 0.004) { int k = j * sw + i; px[k] = Mix(px[k], c(x, y), v); } } };
        if ((r - l) * (b - t) > 6000) System.Threading.Tasks.Parallel.For(t, b, row); else for (int j = t; j < b; j++) row(j);
    }
    void Disc(double x, double y, double r, int c, double a) { if (r <= 0 || a <= 0) return; Area(x - r - 1, y - r - 1, x + r + 1, y + r + 1, (u, v) => a * Edge(Len(u - x, v - y) - r), c); }
    void Halo(double x, double y, double r, int c, double a) { if (r <= 0 || a <= 0) return; Area(x - r, y - r, x + r, y + r, (u, v) => { double d = 1 - Len(u - x, v - y) / r; return d <= 0 ? 0 : a * d * d; }, c); }
    void Ring(double x, double y, double r, double thick, double from, double sweep, int c, double a) {
        if (r <= 0 || a <= 0 || sweep <= 0) return; double o = r + thick + 1;
        Area(x - o, y - o, x + o, y + o, (u, v) => { double d = Math.Abs(Len(u - x, v - y) - r) - thick / 2; if (d > 0.13) return 0; return sweep >= Tau || Wrap(Math.Atan2(v - y, u - x) - from) <= sweep ? a * Edge(d) : 0; }, c);
    }
    void Box(double x, double y, double wd, double hg, int c, double a) {
        if (wd <= 0 || hg <= 0 || a <= 0) return;
        Area(x, y, x + wd, y + hg, (u, v) => a * Clip(Math.Min(u - x, x + wd - u) * 8 + 0.5) * Clip(Math.Min(v - y, y + hg - v) * 4 + 0.5), c);
    }
    static double Round(double u, double v, double x, double y, double wd, double hg, double r) {
        double dx = Math.Abs(u - x - wd / 2) - wd / 2 + r, dy = Math.Abs(v - y - hg / 2) - hg / 2 + r; return Len(Math.Max(dx, 0), Math.Max(dy, 0)) + Math.Min(Math.Max(dx, dy), 0) - r;
    }
    void Card(double x, double y, double wd, double hg, double r, int c, double a) { if (wd <= 0 || hg <= 0) return; r = Math.Min(r, Math.Min(wd, hg) / 2); Area(x - 1, y - 1, x + wd + 1, y + hg + 1, (u, v) => a * Edge(Round(u, v, x, y, wd, hg, r)), c); }
    void Frame(double x, double y, double wd, double hg, double r, double thick, int c, double a) { if (wd <= 0 || hg <= 0) return; Area(x - 1, y - 1, x + wd + 1, y + hg + 1, (u, v) => a * Edge(Math.Abs(Round(u, v, x, y, wd, hg, r)) - thick / 2), c); }
    void Stroke(double x1, double y1, double x2, double y2, double thick, int c, double a) {
        double dx = x2 - x1, dy = y2 - y1, l = dx * dx + dy * dy, m = thick / 2 + 1; if (a <= 0) return;
        Area(Math.Min(x1, x2) - m, Math.Min(y1, y2) - m, Math.Max(x1, x2) + m, Math.Max(y1, y2) + m, (u, v) => { double k = l < 1e-9 ? 0 : Clip(((u - x1) * dx + (v - y1) * dy) / l); return a * Edge(Len(u - x1 - k * dx, v - y1 - k * dy) - thick / 2); }, c);
    }
    // A line with bends, drawn as far as "far". Returns where its front is.
    double[] Track(double[] p, double far, double thick, int c) {
        for (int i = 0; i + 3 < p.Length; i += 2) {
            double l = Len(p[i + 2] - p[i], p[i + 3] - p[i + 1]), k = Math.Min(1, far / l), x = p[i] + (p[i + 2] - p[i]) * k, y = p[i + 1] + (p[i + 3] - p[i + 1]) * k;
            Stroke(p[i], p[i + 1], x, y, thick, c, 1); if (k < 1) return new[] { x, y }; far -= l;
        }
        return new[] { p[p.Length - 2], p[p.Length - 1] };
    }
    static double At(Letter l, double u, double v) { return u < -0.2 || v < 0 || l.W == null ? 0 : l.W.At((int)Math.Floor(u * 8), (int)Math.Floor(v * 4)); }
    static double AtWord(KitWord q, double u, double v) { return q.At((int)Math.Floor(u * 8), (int)Math.Floor(v * 4)); }
    // One letter. x and y = where the top left of its capital goes, sx and sy = its size.
    void Put(Letter l, double x, double y, double sx, double sy, int c, double a, Func<double, double, double> only) {
        if (l.W == null || a <= 0 || sx <= 0.02 || sy <= 0.02) return; double mx = x + l.Wide / 2, my = y + high / 2;
        Area(mx - (l.Wide / 2 + 1) * sx, my - (high / 2 + 2) * sy, mx + (l.Wide / 2 + 1) * sx, my + (l.W.Rows * 2 - 2 - high / 2) * sy,
            (u, v) => { double q = At(l, (u - mx) / sx + l.Wide / 2, (v - my) / sy + high / 2 + 2) * a; return q <= 0 || only == null ? q : q * only(u, v); }, c);
    }
    double NameAt(double u, double v) { foreach (var l in L) if (u >= l.X - 0.1 && u <= l.X + l.Wide + 0.2) return At(l, u - l.X, v + 2); return 0; }      // from the top left of the name
    void Name(double x, double y, int from, int to, double a, Func<double, double, double> only) { foreach (var l in L) Put(l, x + l.X, y, 1, 1, Mix(from, to, wide <= 0 ? 0 : (l.X + l.Wide / 2) / wide), a, only); }
    void Say(int row, int col, string s, int c, double a) { if (a > 0.02 && !string.IsNullOrEmpty(s)) lines.Add(new Line { Row = row, Col = col, S = s, Ink = c, A = Clip(a) }); }
    void SayMid(double y, string s, int c, double a) { Say((int)Math.Min(H - 2, y / 2), (int)((W - s.Length) / 2), s, c, a); }
    void SayMid(double y, double x, string s, int c, double a) { Say((int)(y / 2), (int)(x - s.Length / 2.0), s, c, a); }

    // ------------------------------------------------ Ink: a drop falls, the paper drinks it, and the name stays behind
    void Ink(double t) {
        int black = C("ink"), red = C("main"); double x0 = Math.Round(cx - wide / 2), y0 = Row(cy - high / 2 - 1), my = y0 + high / 2;
        if (t < 0.55) { double k = t / 0.55, y = -5 + (my + 5) * k * k; Disc(cx, y, 1.1, black, 1); for (int i = 1; i < 9; i++) Disc(cx, y - i * 0.5 * k, 1.1 - i * 0.12, black, 1); return; }
        double grow = Out(0.55, 1.9, t), dry = S(2.1, 3.1, t), size = (wide / 2 / 1.9 + 9) * grow * (1 - dry) * 1.28, soak = dry > 0 ? 1 : 0;
        for (int i = 0; i < 34; i++) {
            // Splashes. Small ones fly far.
            double a = Hash(i) * Tau, r = 0.3 + 1.1 * Math.Pow(Hash(i + 90), 3), far = (8 + 30 * Hash(i + 50)) * (1.5 - r * 0.6), f = Out(0.55, 0.85 + 0.25 * Hash(i + 7), t);
            Disc(cx + Math.Cos(a) * far * 1.7 * f, my + Math.Sin(a) * far * 0.75 * f, r * (1 - dry), black, 1);
        }
        double reach = size * 1.6;
        Area(cx - reach * 1.9, my - reach, cx + reach * 1.9, my + reach, (u, v) => {
            double dx = (u - cx) / 1.9, dy = v - my, d = Len(dx, dy); if (d < 0.01) return 1; double ax = dx / d, ay = dy / d;
            double edge = size * (0.74 + 0.34 * Noise(ax * 2 + 9, ay * 2 + 9) + 0.16 * Noise(ax * 7 + 30, ay * 7 + 30) + 0.05 * Noise(ax * 22 + 60, ay * 22 + 60));
            return Clip((edge - d) / 0.35 + 0.5);
        }, black);
        // Inside the blot the letters are paper. Where the ink has gone back, they are ink.
        Area(x0 - 1, y0 - 2, x0 + wide + 1, y0 + high + 4, (u, v) => {
            double q = NameAt(u - x0, v - y0); if (q <= 0) return 0; int at = px[Math.Min(sh - 1, (int)(v * 4)) * sw + Math.Min(sw - 1, (int)(u * 8))];
            double wet = Clip(((back & 255) - (at & 255)) / Math.Max(1.0, (back & 255) - (black & 255))); return soak > 0 ? q : q * wet;
        }, (u, v) => { int at = px[Math.Min(sh - 1, (int)(v * 4)) * sw + Math.Min(sw - 1, (int)(u * 8))]; double wet = Clip(((back & 255) - (at & 255)) / Math.Max(1.0, (back & 255) - (black & 255))); return Mix(black, back, wet); });
        if (t > 3.3) {
            // The red seal of the artist: a USB plug.
            double z = 2.1 - 1.1 * Out(3.3, 3.45, t), a = S(3.3, 3.4, t), r = 3.4 * z, sx = Math.Min(w - 5, x0 + wide + 7), sy = y0 + high - 2.6;
            Card(sx - r, sy - r, 2 * r, 2 * r, 0.8, red, a); Box(sx - 1.4 * z, sy - 0.6 * z, 2.8 * z, 2.7 * z, back, a); Box(sx - 0.95 * z, sy - 2.3 * z, 0.7 * z, 1.8 * z, back, a); Box(sx + 0.25 * z, sy - 2.3 * z, 0.7 * z, 1.8 * z, back, a);
        }
        SayMid(y0 + high + 6, hello, C("soft"), S(3.6, 4.1, t));
    }

    // ------------------------------------------------ Reactor refined: the core charges, lights, and its wave writes the name
    void Refined(double t) {
        int main = C("main"), deep = C("core"), hot = C("hot"), glow = C("glow"); double y0 = Row(h - high - 9), my = (y0 - 1) / 2 + 0.5, R = Math.Min(my - 1.5, w * 0.2), fire = 1.75, beat = 1 + 0.05 * Math.Sin(t * 5);
        if (t < fire) for (int i = 0; i < 46; i++) {
            // Light is pulled in from all sides, faster and faster.
            double start = Hash(i) * 1.25, k = (t - start) / 0.5; if (k <= 0 || k >= 1) continue; double a = Hash(i + 200) * Tau, far = R * (1.1 + 1.6 * Hash(i + 70)), r1 = far * (1 - k * k) + R * 0.16, r2 = Math.Min(far, r1 + 3 + 6 * k);
            Stroke(cx + Math.Cos(a) * r1, my + Math.Sin(a) * r1, cx + Math.Cos(a) * r2, my + Math.Sin(a) * r2, 0.35, Mix(deep, main, k), 0.4 + 0.6 * k);
        }
        double[] at = { 0.42, 0.62, 0.84, 0.97 }, thick = { 0.075, 0.14, 0.075, 0.05 };
        for (int i = 0; i < 4; i++) {
            double p = S(0.35 + 0.27 * i, 0.85 + 0.27 * i, t); if (p <= 0) continue; int way = i % 2 == 0 ? 1 : -1, n = i == 1 ? 12 : i == 3 ? 36 : 0; double turn = way * (t * 0.55 + 2.5 * (1 - p)), r = at[i] * R, th = Math.Max(0.45, thick[i] * R), sweep = (i == 2 ? 0.62 : 1) * Tau * p;
            int c = i == 0 ? main : i == 2 ? main : Mix(deep, main, 0.5);
            Area(cx - r - th, my - r - th, cx + r + th, my + r + th, (u, v) => {
                double d = Math.Abs(Len(u - cx, v - my) - r) - th / 2; if (d > 0.13) return 0; double a = Wrap(Math.Atan2(v - my, u - cx) - turn); if (a > sweep) return 0;
                return n > 0 && ((int)(a / Tau * n) & 1) == 1 ? 0 : Edge(d);
            }, c);
        }
        double charge = S(0, fire, t), lit = S(fire - 0.05, fire + 0.12, t);
        Halo(cx, my, R * (0.3 + 0.25 * lit) * beat + R * 1.2 * lit * (1 - S(fire, fire + 0.7, t)), main, 0.35 + 0.5 * lit); Disc(cx, my, R * (0.04 + 0.1 * charge * charge + 0.06 * lit) * beat, hot, Clip(t * 4));
        double wave = (t - fire) * w * 0.85;
        if (wave > 0 && wave < w) { double f = 1 - wave / w; Ring(cx, my, wave, 0.6 + 2.2 * f, 0, Tau, glow, f * f * 0.9); }
        if (wave > 0) {
            Func<double, double, double> seen = (u, v) => Clip((wave - Len(u - cx, v - my)) / 2); double cool = S(fire + 0.45, fire + 1.3, t);
            Name(Math.Round(cx - wide / 2), y0, Mix(hot, glow, cool), Mix(hot, C("deep"), cool), 1, seen);
        }
        SayMid(y0 + high + 3, hello, C("soft"), S(2.7, 3.2, t));
    }

    // ------------------------------------------------ Film poster: the leader counts down, then the sun or the moon rises on the name
    void Poster(double t) {
        const double cut = 1.5; int high_ = C("high"), low = C("low"), sun = C("sun"), rim = C("rim"); bool night = words.Length > 0 && words[0] == "night";
        if (t < cut) {
            int n = Math.Min(2, (int)(t / 0.5)); double k = t / 0.5 - n; int paper = Mix(back, C("ink"), 0.82), dark = Mix(back, C("ink"), 0.1); double R = h * 0.4, shake = Hash((int)(t * 12)) * 0.5 - 0.25; Fill(paper);
            Area(0, 0, w, h, (u, v) => Wrap(Math.Atan2(v - cy, u - cx) + Math.PI / 2) < k * Tau ? 0.24 : 0, dark);
            Stroke(0, cy, w, cy, 0.35, dark, 0.7); Stroke(cx, 0, cx, h, 0.35, dark, 0.7); Ring(cx, cy, R, 0.7, 0, Tau, dark, 1); Ring(cx, cy, R * 0.86, 0.45, 0, Tau, dark, 1);
            var d = extra[n]; double x = cx - d.Cols / 2.0 + 0.4, y = cy - d.Cap - 2 + shake; Area(x, y, x + d.Cols, y + d.Rows * 2, (u, v) => AtWord(d, u - x, v - y), dark);
            for (int i = 0; i < 5; i++) { int f = (int)(t * 14) * 9 + i; double sx = Hash(f) * w, sy = Hash(f + 31) * h; if (i < 1) Stroke(sx, 0, sx, h, 0.2, dark, 0.3); else Disc(sx, sy, 0.3 + 0.4 * Hash(f + 3), dark, 0.6); }
            return;
        }
        t -= cut; double up = Out(0.1, 2.3, t), land = h * 0.74, r = Math.Min(h * (night ? 0.2 : 0.36), w * 0.3), yS = land + r * 1.1 - (night ? land * 0.68 : r * 1.15) * up;
        Func<double, int> sky = v => Mix(high_, low, Clip(v / land));
        Area(0, 0, w, h, (u, v) => 1, (u, v) => sky(Math.Floor(v)) & 0xFEFEFE);
        if (night) for (int i = 0; i < 70; i++) { double x = Hash(i) * w, y = Hash(i + 300) * land * 0.9; if (Len(x - cx, y - yS) > r + 2) Disc(x, y, 0.28, 0xffffff, up * (0.35 + 0.35 * Math.Sin(t * 3 + i))); }
        Halo(cx, yS, r * 1.7, rim, 0.75); Area(cx - r - 1, yS - r - 1, cx + r + 1, yS + r + 1, (u, v) => {
            double a = Edge(Len(u - cx, v - yS) - r); if (night || a <= 0) return a; double q = (v - yS) / r; return q > 0.1 && Math.Sin((q - 0.1) * 26) > 1.15 - q ? 0 : a;      // a low sun is cut into stripes by the haze
        }, (u, v) => Mix(sun, rim, night ? 0.12 * Noise(u / 2, v / 2) : Clip((v - yS + r) / (2 * r))));
        // Two rows of hills. The name comes up from behind the first one.
        double y0 = Row(land - high * 0.62) + (high + 6) * (1 - Out(0.55, 1.9, t)), x0 = Math.Round(cx - wide / 2);
        Func<double, double, double, double> hill = (u, f, p) => 2.6 * Math.Sin(u / w * f + p) + 1.3 * Math.Sin(u / w * f * 2.7 + p * 3);
        Area(0, land - 6, w, h, (u, v) => Edge(land - 1 + hill(u, 7, 1) - v), Mix(back, low, 0.35));
        Name(x0 + 0.7, y0 + 0.7, back, back, 0.55, null); Name(x0, y0, C("white"), C("name"), 1, null);
        Area(0, land - 4, w, h, (u, v) => Edge(land + high * 0.52 + hill(u, 9, 4) * 0.5 - v), back);
        double bar = h * 0.5 * (1 - Out(0, 0.6, t)) + 3; Box(-1, -1, w + 2, bar + 1, back, 1); Box(-1, h - bar, w + 2, bar + 2, back, 1);
        SayMid(h - 6, string.Join(" ", new List<char>(hello.ToUpperInvariant()).ConvertAll(q => q.ToString()).ToArray()).Replace("   ", "   "), C("mid"), hello.Length * 2 < W - 6 ? S(1.9, 2.5, t) : 0);
        if (t < 0.25) { double f = 1 - t / 0.25; Area(0, 0, w, h, (u, v) => f * 0.9, C("white")); }
    }

    // ------------------------------------------------ Metro map: three lines are drawn, every letter is a stop
    void Metro(double t) {
        int red = C("main"), blue = C("two"), green = C("three"), black = C("ink"); double x0 = Math.Round(cx - wide / 2), y0 = Row(cy - high / 2 - 3), y = y0 + high + 5, q = 2, a = Math.Round(w * 0.1), b = Math.Round(w * 0.9); double top = Row(h * 0.24) + 1, low = Row(h - 7) + 1;
        double run = Out(0, 2.6, t);
        Track(new[] { a, -3, a, y - 14, a + 14 + q, y + q, b - 16, y + q, b - 16 + (low - y - q), low, w + 40, low }, (w * 1.5 + h) * Out(0.15, 2.1, t), q, blue);
        Track(new[] { w + 3, top, b, top, b - (y - q - top), y - q, x0 + wide * 0.2, y - q, x0 + wide * 0.2 - 3, y - q }, 0, q, green);
        double[] g3 = { w + 3, top, b + 4, top, b + 4, y - 8, b - 4 + q, y - q + q, b - 4 - (low - y), low, -3, low }; Track(g3, (w * 1.5 + h) * Out(0.3, 2.2, t), q, green);
        double[] front = Track(new[] { -3, y, w + 3, y }, (w + 6) * run, q, red);
        for (int i = 0; i < L.Count; i++) {
            var l = L[i]; if (l.W == null) continue; double m = x0 + l.X + l.Wide / 2, since = -1; for (double s = 0; s < 2.6; s += 0.02) if ((w + 6) * Out(0, 2.6, s) - 3 >= m) { since = t - s; break; }
            if (since < 0) continue; double p = Pop(0, 0.3, since), rise = Out(0.05, 0.5, since); Disc(m, y, 2.1 * p, black, 1); Disc(m, y, 1.35 * p, back, 1);
            Put(l, x0 + l.X, y0 + (high + 3) * (1 - rise), 1, 1, black, 1, (u, v) => v < y - 2.6 ? 1 : 0);
        }
        // Where two lines meet you can change.
        double c1 = Pop(1.0, 1.35, t); Card(a + 14 - 2.4 * c1 + 1, y - 2.2 * c1 + 0.9, 4.8 * c1, 4.4 * c1, 2.2 * c1, black, 1); Card(a + 14 - 1.6 * c1 + 1, y - 1.4 * c1 + 0.9, 3.2 * c1, 2.8 * c1, 1.4 * c1, back, 1);
        if (words.Length > 1) { Say((int)(top / 2), (int)a + 3, words[0], blue, S(1.3, 1.6, t)); Say((int)(low / 2) - 1, (int)(w * 0.3), words[1], green, S(1.6, 1.9, t)); }
        // The first train of the day.
        double e = t < 3.0 ? Out(1.7, 2.9, t) * 0.5 : 0.5 + In(3.3, 4.4, t) * 0.7, tx = -26 + (w + 52) * e; 
        if (t > 1.7) { Card(tx - 13, y - 1.9, 26, 3.8, 1.5, red, 1); for (int i = 0; i < 6; i++) Box(tx - 11 + i * 3.7, y - 0.95, 2.6, 1.5, 0xffffff, 1); }
        SayMid(h - 3, hello, C("soft"), S(2.6, 3.1, t));
    }

    // ------------------------------------------------ Prompt first: somebody types the name, and the dark lights up
    void Prompt(double t) {
        int main = C("main"), rain = C("rain"), fade = C("fade"), white = C("white"); double x0 = Math.Round(cx - wide / 2 + 3), y0 = Row(cy - high / 2 - 1); int typed = 0; double caret = x0, last = 0;
        for (int i = 0; i < L.Count; i++) { double at = 0.75 + i * 0.95 / Math.Max(6, L.Count - 1) + 0.04 * Hash(i + 3); if (t >= at) { typed = i + 1; last = at; caret = x0 + L[i].X + L[i].Wide + 1.2; } }
        const double enter = 2.15; double lit = Out(enter, enter + 1.3, t);
        if (t > enter) {
            double R = w * 0.75 * lit, y9 = cy; Area(0, 0, w, h, (u, v) => {
                u = Math.Floor(u) + 0.5; v = Math.Floor(v) + 0.5; double d = Len((u - cx) * 0.62, (v - y9)); double wave = Math.Exp(-Math.Pow((d - R) / 5, 2)) * (1 - lit) * 1.1, glow = d < R ? 0.42 * Math.Exp(-d * d / (h * h * 0.32)) * lit : 0;
                return Math.Min(0.75, (int)((wave + glow) * 90) / 90.0);
            }, (u, v) => Mix(rain, Mix(main, 0xff5fc4, 0.35), Clip(Math.Floor(u) / w)));
        }
        double e = Out(enter, enter + 0.55, t); if (e > 0) { double bw = (wide + 24) * e, bh = high + 9; Card(cx - bw / 2, cy - bh / 2, bw, bh, 2.5, C("panel"), 0.92); Frame(cx - bw / 2, cy - bh / 2, bw, bh, 2.5, 0.5, main, 1); }
        double sign = S(0.1, 0.3, t); Stroke(x0 - 8, cy - high * 0.24 - 1, x0 - 8 + high * 0.22, cy - 1, 0.9, main, sign); Stroke(x0 - 8 + high * 0.22, cy - 1, x0 - 8, cy + high * 0.24 - 1, 0.9, main, sign);
        for (int i = 0; i < typed; i++) { double fresh = 1 - S(0, 0.35, t - (0.75 + i * 0.95 / Math.Max(6, L.Count - 1))); Put(L[i], x0 + L[i].X, y0, 1, 1, Mix(Mix(white, fade, L[i].X / Math.Max(1, wide)), main, fresh * 0.7), 1, null); }
        bool on = t < enter ? t - last < 0.25 && typed > 0 || (int)(t / 0.27) % 2 == 0 : (int)((t - enter) / 0.45) % 2 == 0; if (on && t > 0.1) Box(Math.Round(caret + 0.4), y0, 1, high, main, 1);
        SayMid(cy + high / 2 + 7, hello, C("mid"), S(2.9, 3.4, t));
    }

    // ------------------------------------------------ Tiles: a wall of tiles turns over, and the name is on it
    void Tiles(double t) {
        double widest = 1; foreach (var l in L) widest = Math.Max(widest, l.Wide); int n = L.Count; double tw = Math.Floor(Math.Min(Math.Max(widest + 4, high * 1.45), (w - 4) / Math.Max(1, n))), th = Math.Max(high + 4, Row(tw * 0.8)), left = Math.Round(cx - n * tw / 2), top = Row(cy - high / 2) - (th - high) / 2;
        int[] set = { C("main"), C("good"), C("warn"), C("bad"), Mix(C("main"), 0x7a5cff, 0.7), Mix(C("line"), C("ink"), 0.2) }; int panel = C("panel"), line = C("line"); int over = (int)Math.Ceiling(left / tw), rows = (int)Math.Ceiling(top / th);
        for (int j = -rows; j <= rows; j++) for (int i = -over; i < n + over; i++) {
            bool word = j == 0 && i >= 0 && i < n; int id = (i + 60) * 31 + (j + 9) * 7; double start = 0.1 + 0.045 * (i + over) + 0.09 * (j + rows) + 0.12 * Hash(id), flip = Clip((t - start) / 0.42); if (flip <= 0) continue;
            double away = word ? 0 : S(2.5, 3.1, t - 0.05 * (over + n / 2.0 - Math.Abs(i - n / 2.0))), wideNow = Math.Abs(Math.Cos(flip * Math.PI)) * (1 - away), x = left + i * tw + tw / 2, y = top + j * th; int own = set[(int)(Hash(id + 5) * 5.99)];
            int face = flip < 0.5 ? Mix(line, C("mid"), 0.25) : word ? Mix(panel, own, Math.Max(0, 1 - Math.Max(0, t - 2.2 - i * 0.06) * 2.5)) : Mix(own, panel, S(0.9, 1.7, t - start) * 0.72);
            face = Mix(face, 0, 0.35 * Math.Sin(flip * Math.PI)); double tall = word ? th - 1 : (th - 1) * (1 - 0.6 * away); Card(x - (tw / 2 - 0.5) * wideNow, y + (th - tall) / 2, (tw - 1) * wideNow, tall, 0.9, face, 1);
            if (word && flip > 0.5) Put(L[i], Math.Round(x - L[i].Wide / 2), top + (th - high) / 2, wideNow, 1, C("white"), 1, null);
            else if (!word && flip > 0.5 && Hash(id + 11) > 0.45) { double m = y + th / 2; int pale = Mix(face, 0xffffff, 0.45), kindOf = (int)(Hash(id + 12) * 3); if (kindOf == 0) for (int k = 0; k < 3; k++) Box(x - tw * 0.28 * wideNow, m - 2 + k * 1.7, tw * (0.56 - 0.14 * k) * wideNow, 0.7, pale, 1); else if (kindOf == 1) Ring(x, m, th * 0.2 * wideNow, 0.7, -Math.PI / 2, Tau * (0.3 + 0.6 * Hash(id + 13)), pale, 1); else for (int k = 0; k < 4; k++) { double b = th * (0.12 + 0.35 * Hash(id + 20 + k)); Box(x + (k * 1.9 - 3.6) * wideNow, m + th * 0.22 - b, 1.2 * wideNow, b, pale, 1); } }
            if (word && L[i].W != null) Box(x - (tw / 2 - 2.2), top + th - 1.5, (tw - 4.4) * S(2.5 + i * 0.06, 2.9 + i * 0.06, t), 0.7, own, 1);
        }
        SayMid(top + th + 3, hello, C("soft"), S(3.2, 3.6, t));
    }

    // ------------------------------------------------ Case file: a torch finds the page, a black bar slides off the name, one red mark
    void Case(double t) {
        int dim = Mix(back, C("line"), 0.55), lit = C("fade"), white = C("white"); double x0 = Math.Round(cx - wide / 2), y0 = Row(cy - high / 2 - 1), L0 = Math.Round(Math.Max(3, w * 0.12)), R0 = w - L0, bar1 = y0 - 2, bar2 = y0 + high + 2;
        double go = S(0.55, 1.75, t), tx = L0 + (cx - L0) * go, ty = cy - 13 * Math.Cos(go * Math.PI * 1.5) * (1 - go), tr = (h * 0.24) * S(0.35, 0.6, t) + w * 0.75 * In(1.7, 2.35, t);
        Func<double, double, double> beam = (u, v) => { double d = Len((u - tx) * 0.92, v - ty) / Math.Max(0.1, tr); return d >= 1 ? 0 : Math.Min(1, (1 - d) * 3.2); };
        Area(0, 0, w, h, (u, v) => { u = Math.Floor(u); v = Math.Floor(v); return 0.22 * beam(u, v) * (1 - S(1.9, 2.5, t)); }, 0xdfe8ff);
        int id = 0; for (double y = 6; y < h - 4; y += 4) {
            if (y > bar1 - 3 && y < bar2 + 1) continue; double x = L0; int row = (int)(y / 4); double ends = R0 - 26 * Hash(row + 700);
            while (x < ends) {
                double ln = Math.Round(3 + 11 * Hash(id++)), xx = x; if (x + ln > R0) break; bool gone = Hash(id + 40) > 0.76; double p = Out(0, 0.35, t - 0.02 * row - (x - L0) / w * 0.5); 
                if (p > 0) Area(x, y, x + ln * p, y + (gone ? 2 : 1), (u, v) => u < xx + ln * p && v < y + (gone ? 2 : 1) ? 1 : 0, (u, v) => gone ? 0x000000 : Mix(dim, lit, 0.85 * beam(u, v) * (1 - 0.72 * S(2.0, 2.6, t)))); x += ln + 1;
            }
        }
        double off = In(2.2, 2.6, t), bx = x0 - 4, bw = wide + 8, edge = bx + bw * off; Name(x0, y0, white, C("ink"), 1, (u, v) => u < edge ? 1 : 0); if (off < 1) Box(edge, bar1, bw * (1 - off), bar2 - bar1, 0x000000, S(0.2, 0.5, t));
        // One red ring by hand. It misses its own start a little, as people do.
        double pen = S(2.85, 3.3, t) * (Tau + 0.55); if (pen > 0) Area(x0 - 14, y0 - 9, x0 + wide + 14, y0 + high + 9, (u, v) => {
            double ex = (u - cx) / (wide / 2 + 8), ey = (v - y0 - high / 2) / (high / 2 + 5), a = Wrap(Math.Atan2(ey, ex) + 2.3), best = 0;
            for (int k = 0; k < 2; k++) { double s = a + k * Tau; if (s > pen) break; double rr = 0.95 + 0.022 * s + 0.03 * Math.Sin(s * 2 + 1), th = 0.32 + 0.22 * Math.Sin(s * 1.4 + 0.6), d = Math.Abs(Len(ex, ey) - rr) * (high / 2 + 5) * (0.75 + 1.2 * Math.Abs(ex) * 0.6); best = Math.Max(best, Edge(d - th)); }
            return best;
        }, C("main"));
        if (words.Length > 0) Say(1, (int)L0, words[0], C("soft"), S(0.1, 0.4, t)); SayMid(h - 3, hello, C("soft"), S(3.3, 3.7, t));
    }

    // ------------------------------------------------ Morning paper: the front page spins in and lands
    void Paper(double t) {
        int black = C("ink"), soft = C("soft"), line = C("line"), red = C("main"), table = Mix(back, black, 0.86); const double land = 1.35; Fill(table);
        double k = Out(0, land, t), size = 0.03 + 0.97 * Math.Pow(k, 1.6), a = (1 - k) * -13, jolt = t > land ? Math.Exp(-(t - land) * 11) * Math.Sin((t - land) * 55) : 0, zoom = 1 + 0.03 * jolt + 0.9 * In(End - 0.75, End, t); size *= zoom; a += 0.02 * jolt;
        double pw = Math.Min(w * 0.92, Math.Max(wide + 16, h * 1.6)), ph = 2 * Row(h * 0.475), mid = Row(cy), ca = Math.Cos(a) / size, sa = Math.Sin(a) / size, R = Len(pw, ph) / 2 * size + 1, top = -ph / 2, nameY = top + 4, rule = nameY + high + 2, body = rule + 6, half = Math.Round(pw / 2 - 4), foot = ph / 2 - 2, pic = Math.Round(pw * 0.17);
        Func<double, double, int> page = (u, v) => {
            // The paper itself, seen from its middle.
            if (Math.Abs(u) > half) return back; double q = NameAt(u + wide / 2, v - nameY); if (q > 0) return Mix(back, black, q);
            if (v < nameY - 1 && v > nameY - 1.5 || v > rule && v < rule + 1 || v > rule + 4 && v < rule + 4.5) return black;
            if (v < body || v > foot) return back;
            if (Math.Abs(u) < pic && v < body + (foot - body) * 0.62) {
                // The photo of the day: a sunrise.
                double f = (v - body) / ((foot - body) * 0.62), sx = u / pic; if (Math.Abs(sx) > 0.985 || f < 0.03) return black;
                return f > 0.7 + 0.09 * Math.Sin(sx * 5) ? black : f > 0.6 + 0.07 * Math.Sin(sx * 4 + 2) ? Mix(back, black, 0.62) : Len(sx * pic, (f - 0.52) * (foot - body) * 0.62) < pic * 0.36 ? back : Mix(back, black, Math.Round((0.42 - 0.3 * f) * 14) / 14);
            }
            int col = u < -pic ? 0 : u > pic ? 2 : 1; double l = col == 0 ? -half : col == 1 ? -pic : pic + 2, r = col == 0 ? -pic - 2 : col == 1 ? pic : half, z = v - body; if (u < l || u > r) return Math.Abs(u - (col == 0 ? -pic - 1 : pic + 1)) < 0.1 ? line : back;
            if (col != 1 && z < 4) return z - 2 * Math.Floor(z / 2) < 1.25 && u < l + (r - l) * (z < 2 ? 0.92 : 0.62) ? (col == 2 ? red : black) : back;
            double at = z / 2; int n = (int)Math.Floor(at); return at - n < 0.5 && u < r - (n % 5 == 4 ? 0.5 : 0.09 * Hash(n + col * 40)) * (r - l) ? Mix(back, soft, 0.6) : back;
        };
        double sy = mid + 1.4 * size; Area(cx - R + 2, sy - R, cx + R + 2, sy + R, (u, v) => { double x = u - cx - 1.6 * size, y = v - sy, du = x * ca + y * sa, dv = y * ca - x * sa; return Math.Abs(du) < pw / 2 && Math.Abs(dv) < ph / 2 ? 0.55 : 0; }, 0);
        Area(cx - R, mid - R, cx + R, mid + R, (u, v) => { double x = u - cx, y = v - mid, du = Math.Abs(x * ca + y * sa) - pw / 2, dv = Math.Abs(y * ca - x * sa) - ph / 2; return Edge(Math.Max(du, dv) * size); }, (u, v) => { double x = u - cx, y = v - mid; return page(x * ca + y * sa, y * ca - x * sa); });
        double say = S(land + 0.35, land + 0.7, t) * (1 - S(End - 0.8, End - 0.65, t)); int row = (int)Math.Round((mid + rule + 2) / 2.0);
        if (words.Length > 0 && say > 0) { Say(row, (int)Math.Ceiling(cx - half), words[0], soft, say); if (hello.Length + words[0].Length + 4 < 2 * half) Say(row, (int)(cx + half) - hello.Length, hello, black, say); }
    }

    // ------------------------------------------------ Conversation: two messages, then the kit says who it is
    void Bubble(double x, double y, double wd, double hg, double grow, int c, bool left) {
        if (grow <= 0) return; double px_ = left ? x : x + wd, W2 = wd * grow, H2 = hg * grow, xx = left ? x : x + wd - W2, yy = y + hg - H2; Card(xx, yy, W2, H2, 2.2, c, 1);
        double s = left ? 1 : -1; for (int i = 0; i < 6; i++) Disc(px_ + s * (1.6 - i * 0.55), y + hg - 1.1 + i * 0.2, (1.3 - i * 0.18) * grow, c, 1);
    }
    void Talk(double t) {
        int main = C("main"), bubble = C("bubble"), ink_ = C("ink"), soft = C("soft"); string a = words.Length > 0 ? words[0] : "Hello.", b = words.Length > 1 ? words[1] : "Hi."; double most = Math.Max(wide + 14, 50), l = Math.Round(Math.Max(3, cx - most / 2 - 8)), r = Math.Min(w - 3, cx + most / 2 + 8);
        double up = S(2.0, 2.45, t), bh = high + 8, y3 = Row(cy - bh / 2 + 7), y1 = y3 - 17, y2 = y3 - 8.5 + 0.0, down = (1 - up) * 9; y1 = Math.Floor((y1 + down) / 2) * 2; y2 = Math.Floor((y2 + down) / 2) * 2;
        Action<double, double, double> dots = (x, y, s) => { for (int i = 0; i < 3; i++) Box(Math.Round(x) + i * 2, y - (Math.Sin(s * 9 - i * 0.9) > 0.35 ? 1 : 0), 1, 1, soft, 1); };
        bool said = t > 0.95; double w1 = said ? 12 + (a.Length + 6 - 12) * Out(0.95, 1.12, t) : 12; Bubble(l, y1, w1, 6, Pop(0.1, 0.35, t), bubble, true); if (t > 0.3 && !said) dots(l + 4, y1 + 3, t); if (t > 1.08) Say((int)(y1 / 2) + 1, (int)l + 3, a, ink_, S(1.08, 1.2, t));
        if (t > 1.45) { double w2 = b.Length + 6; Bubble(r - w2, y2, w2, 6, Pop(1.45, 1.7, t), main, false); Say((int)(y2 / 2) + 1, (int)(r - w2) + 3, b, back, S(1.62, 1.72, t)); }
        if (t > 2.3) {
            double grow = Pop(2.3, 2.6, t); bool name_ = t > 2.95; double w3 = name_ ? 14 + (wide + 10 - 14) * Pop(2.95, 3.25, t) : 14, h3 = name_ ? 6 + (bh - 6) * Pop(2.95, 3.25, t) : 6; Bubble(l, y3, w3, h3, grow, bubble, true); if (!name_ && t > 2.5) dots(l + 5, y3 + 3, t);
            for (int i = 0; i < L.Count; i++) { double p = Pop(3.08 + i * 0.045, 3.32 + i * 0.045, t); Put(L[i], l + 5 + L[i].X, y3 + 4 + 2 * (1 - p), p, p, Mix(ink_, main, L[i].X / Math.Max(1, wide) * 0.9), 1, null); }
            Say((int)((y3 + bh) / 2) + 1, (int)l + 2, hello, soft, S(3.6, 3.9, t));
        }
    }

    // ------------------------------------------------ Deck: the needle drops and the name comes in on the beat
    void Deck(double t) {
        int main = C("main"), end = C("end"), white = C("white"); const double drop = 1.3, beat = 0.46; double R = Math.Min(h * 0.37, w * 0.2), side = w * 0.26, rx = -R - 4 + (side + R + 4) * Out(0, 0.95, t), ry = cy - 3, turn = rx / R + Math.Max(0, t - 0.8) * 2.4, on = Clip((t - drop) / 0.1), since = t - drop, pulse = since < 0 ? 0 : Math.Exp(-(since % beat) * 7);
        Halo(rx, ry, R * 1.5 + 3 * pulse, main, on * (0.22 + 0.25 * pulse)); if (since > 0 && since < 0.7) Ring(rx, ry, R + since * 40, 0.9, 0, Tau, main, 0.8 * (1 - since / 0.7));
        Area(rx - R - 1, ry - R - 1, rx + R + 1, ry + R + 1, (u, v) => Edge(Len(u - rx, v - ry) - R), (u, v) => {
            double dx = u - rx, dy = v - ry, d = Len(dx, dy) / R; if (d < 0.05) return back; double a = Math.Atan2(dy, dx);
            if (d < 0.36) { double q = Wrap(a - turn); return d < 0.31 && d > 0.27 ? white : q < Math.PI ? main : Mix(main, end, 0.75); }
            if (d > 0.96) return 0x2c2c42; double shine = Math.Pow(Math.Abs(Math.Cos(a - 0.7)), 22); int groove = ((int)(d * 26) & 1) == 0 ? 0x191926 : 0x26263a; return Mix(groove, 0x8a8ab0, shine * 0.75);
        });
        // The arm
        double px0 = side + R + 5, py0 = ry - R + 2, swing = S(0.7, 1.2, t), ang = 1.62 + 0.42 * swing + 0.012 * Math.Sin(t * 9) * on, al = R * 1.35, ex = px0 + Math.Cos(ang) * al, ey = py0 + Math.Sin(ang) * al, seen = S(0.35, 0.65, t);
        Disc(px0, py0, 2.6, 0x3a3a52, seen); Stroke(px0, py0, ex, ey, 0.8, 0xc9c9e0, seen); Stroke(ex, ey, ex - 1.6, ey + 2.4, 1.7, white, seen); Disc(px0, py0, 1.1, 0xc9c9e0, seen);
        double nx = Math.Max(px0 + 7, w * 0.5), x0 = Math.Round(nx + Math.Max(0, (w - 5 - nx - wide) / 2)), y0 = Row(ry - high / 2 - 3);
        for (int i = 0; i < L.Count; i++) { double p = Pop(drop + 0.02 + i * beat / 4, drop + 0.26 + i * beat / 4, t); Put(L[i], x0 + L[i].X, y0 + 5 * (1 - p) - 0.8 * pulse * (t > drop + 1.6 ? 1 : 0), Math.Min(1.1, 0.4 + 0.6 * p), p, Mix(white, Mix(main, end, L[i].X / Math.Max(1, wide)), S(0.1, 0.8, since - i * beat / 4)), 1, null); }
        // Bars over the whole width, loud on the beat.
        int n = W / 3; double floor = h - 1; for (int i = 0; i < n; i++) { double u = (double)i / n, v = (0.35 + 0.65 * Math.Abs(Math.Sin(i * 0.9 + Math.Floor(Math.Max(0, since) / (beat / 2)) * 2.3))) * (0.35 + 0.65 * Math.Exp(-(Math.Max(0, since) % (beat / 2)) * 5)) * (0.5 + 0.5 * Math.Sin(u * Math.PI)) * h * 0.17 * on * S(0, 0.5, since); v = Math.Round(v * 4) / 4; Box(i * 3, floor + 1 - 0.75 - v, 2, 0.75 + v, Mix(main, end, u), 0.35 + 0.65 * on); }
        SayMid(y0 + high + 5, x0 + wide / 2, hello, C("soft"), S(drop + 1.5, drop + 1.9, t));
    }

    // ------------------------------------------------ Orbit: the letters circle as planets and fall into their places
    void Orbit(double t) {
        int main = C("main"), core = C("core"), white = C("white"), mid = C("mid"); double x0 = Math.Round(cx - wide / 2), y0 = Row(cy - high / 2); const double tilt = 0.34;
        for (int i = 0; i < 80; i++) Box(Math.Floor(Hash(i) * w) + 0.25, Math.Floor(Hash(i + 100) * h), 0.5, 1, Mix(back, white, 0.25 + 0.55 * Hash(i + 40)), S(0, 0.5, t - 0.3 * Hash(i + 3)));
        double calm = S(1.7, 2.9, t), sun = Pop(0.1, 0.6, t); Halo(cx, cy, 20 * sun + w * 0.2 * calm, Mix(core, main, 0.45), 0.7 * sun * (1 - 0.35 * calm)); Disc(cx, cy, (3.2 + 0.25 * Math.Sin(t * 6)) * sun * (1 - calm), Mix(white, main, 0.15), 1);
        int n = L.Count; var where = new double[n * 4];
        for (int i = 0; i < n; i++) {
            if (L[i].W == null) continue; double R = 13 + (w * 0.44 - 13) * i / Math.Max(1, n - 1), start = 0.25 + 0.09 * i, go = S(1.55 + 0.11 * i, 2.45 + 0.11 * i, t), seen = S(start, start + 0.3, t), speed = 5.2 * Math.Pow(14 / R, 0.75), a = i * 2.4 + speed * Math.Min(t, 2.2) * 0.9;
            Area(cx - R - 1, cy - R * tilt - 1, cx + R + 1, cy + R * tilt + 1, (u, v) => { double d = Len(u - cx, (v - cy) / tilt), k = Math.Abs(d - R) * (Math.Abs(v - cy) / tilt / Math.Max(1, d) * (tilt - 1) + 1); return k > 0.5 ? 0 : 0.5 * seen * (1 - go) * Edge(k - 0.12); }, Mix(core, main, 0.4));
            double ox = cx + Math.Cos(a) * R, oy = cy + Math.Sin(a) * R * tilt, lx = x0 + L[i].X + L[i].Wide / 2, ly = y0 + high / 2, x = ox + (lx - ox) * go, y = oy + (ly - oy) * go - Math.Sin(go * Math.PI) * 5; where[i * 4] = x; where[i * 4 + 1] = y; where[i * 4 + 2] = go; where[i * 4 + 3] = seen;
            if (go < 0.98) for (int k = 1; k < 14; k++) { double b = a - k * 0.055; double wx = cx + Math.Cos(b) * R, wy = cy + Math.Sin(b) * R * tilt; Disc(wx, wy, 0.75 * (1 - k / 14.0), main, 0.5 * seen * (1 - go) * (1 - k / 14.0)); }
        }
        for (int i = 0; i < n; i++) { if (L[i].W == null) continue; double go = where[i * 4 + 2], big = S(0.45, 1, go), ball = 1.25 + 0.4 * Math.Sin(i * 2.4 + t); int c = Mix(Mix(white, mid, 0.3), main, (double)i / n); Disc(where[i * 4], where[i * 4 + 1], ball * where[i * 4 + 3] * (1 - big), c, 1); Put(L[i], where[i * 4] - L[i].Wide / 2, where[i * 4 + 1] - high / 2, big, big, Mix(white, main, 0.75 * i / n), 1, null); }
        // One moon stays, in front of the name and behind it.
        double p2 = S(2.9, 3.5, t); if (p2 > 0) { double RX = wide / 2 + 9, RY = high / 2 + 3.5, m = -2.6 + (t - 2.9) * 1.9; for (int k = 0; k < 40; k++) { double b = m - k * 0.05, z = 1 - k / 40.0; Disc(cx + Math.Cos(b) * RX, cy + Math.Sin(b) * RY, 0.25 + 0.75 * z * z, k == 0 ? white : main, p2 * z * z); } }
        SayMid(cy + high / 2 + 9, hello, C("soft"), S(3.2, 3.7, t));
    }

    // ------------------------------------------------ Preview pane: seven coloured panes slide away, and you see what is inside
    void Pane(double t) {
        double x0 = Math.Round(cx - wide / 2), y0 = Row(cy - high / 2 - 1), each = w / 7; var hue = new int[7]; for (int i = 0; i < 7; i++) hue[i] = C("pane" + (i + 1)); Func<double, int> tint = x => { double k = Clip(x / w) * 7 - 0.5; int a = (int)Math.Max(0, Math.Min(6, Math.Floor(k))), b = Math.Min(6, a + 1); return Mix(hue[a], hue[b], k - a); };
        double glow = S(1.5, 2.3, t); Area(0, 0, w, h * 0.5, (u, v) => { u = Math.Floor(u); v = Math.Floor(v); return glow * Math.Max(0, 0.34 - v / h * 0.8 + 0.05 * Math.Sin(u / 9 + t * 1.5)); }, (u, v) => tint(Math.Floor(u)));
        for (int i = 0; i < L.Count; i++) { double p = Out(1.5 + 0.06 * i, 2.1 + 0.06 * i, t); int c = tint((L[i].X + L[i].Wide / 2) / Math.Max(1, wide) * w); Put(L[i], x0 + L[i].X, y0 + 3 * (1 - p), 1, 1, Mix(c, C("white"), 0.72 - 0.5 * S(2.2, 3.0, t - 0.06 * i)), p, null); }
        // A window is drawn around it.
        double f = S(2.3, 2.9, t), bw = (wide + 22) , bh = high + 13.5, bx = Math.Round(cx - bw / 2) + 0.25, by = y0 - 7.75; if (f > 0) { Area(bx - 1, by - 1, bx + bw + 1, by + bh + 1, (u, v) => { double d = Math.Abs(Round(u, v, bx, by, bw, bh, 1.8)) - 0.2; return d > 0.2 || Math.Abs(u - cx) > bw / 2 * f + 0.5 ? 0 : Edge(d); }, (u, v) => tint((u - bx) / bw * w)); Stroke(cx - bw / 2 * f, by + 4, cx + bw / 2 * f, by + 4, 0.3, C("line"), 1); for (int i = 0; i < 3; i++) Box(bx + 2.75 + i * 2, by + 1.75, 1, 1, C(i == 0 ? "bad" : i == 1 ? "warn" : "good"), S(2.7 + i * 0.07, 2.95 + i * 0.07, t)); }
        for (int i = 0; i < 7; i++) {
            double come = Out(0.05 + 0.07 * i, 0.6 + 0.07 * i, t), leave = In(1.1 + 0.07 * i, 1.6 + 0.07 * i, t); if (leave >= 1) continue; bool down = i % 2 == 1; double x = i * each, y = (down ? -1 : 1) * h * (1 - come) + (down ? 1 : -1) * h * leave * 1.02; int c = C("pane" + (i + 1));
            Box(x, y, each + 0.02, h, c, 1); Box(x + each - 0.5, y, 0.5, h, Mix(c, 0, 0.25), 1);
            // What a pane looks like: a heading and some lines.
            double u0 = Math.Round(x + each * 0.18), v0 = y + Row(h * 0.16); Box(u0, v0, Math.Round(each * 0.42), 2, Mix(c, 0xffffff, 0.6), 1); for (int k = 0; k < 5; k++) Box(u0, v0 + 5 + k * 3, Math.Round(each * (0.35 + 0.29 * Hash(i * 9 + k))), 1, Mix(c, 0, 0.28), 1); Card(u0, y + h * 0.68, each * 0.64, h * 0.16, 0.8, Mix(c, 0, 0.16), 1);
        }
        SayMid(by + bh + 2.5, hello, C("soft"), S(2.9, 3.4, t));
    }

    // ------------------------------------------------ Two panes: an old computer starts, and two blue panes snap together
    void Panes(double t) {
        const double go = 1.75; int white = C("white"), cyan = C("pick"), yellow = C("main"), grey = 0xb8b8b8; Fill(0x000000);
        for (int i = 0; i < words.Length; i++) {
            // Real lines about this PC. The last one is typed.
            double at = i == words.Length - 1 ? 1.0 : 0.12 + i * 0.2; string s = words[i]; if (i == words.Length - 1) { int n = s.IndexOf('>') + 1; int k = (int)Clip((t - at) / 0.0001) == 0 ? 0 : Math.Min(s.Length, n + (int)((t - at - 0.2) / 0.07)); s = t < at ? "" : s.Substring(0, Math.Max(n, k)); if (t > at && (int)(t / 0.2) % 2 == 0) s += "\u2588"; }
            if (t > at) Say(1 + i + (i == words.Length - 1 ? 1 : 0), 2, s, i == 0 ? white : grey, 1);
        }
        if (t < go) return; lines.Clear();
        double e = In(go, go + 0.38, t), back2 = t > go + 0.38 ? Math.Exp(-(t - go - 0.38) * 10) * Math.Abs(Math.Sin((t - go - 0.38) * 26)) * 3 : 0; int half = W / 2, shift = (int)Math.Round(half * (1 - e) + back2), tall = H - 2; const string k1 = "\u2554\u2550\u2557\u2551\u255A\u255D";
        Fill(0x000000); Box(-shift, 0, half, tall * 2, back, 1); Box(half + shift, 0, W - half, tall * 2, back, 1);
        int split = -1; for (int i = 0; i < L.Count; i++) if (L[i].W == null && (split < 0 || Math.Abs(L[i].X - wide / 2) < Math.Abs(L[split].X - wide / 2))) split = i;
        double y0 = Row(tall - high / 2 - 1), wipe = (t - go - 0.5) * 34; Func<double, double, double> seen = (u, v) => Math.Floor(v - y0 + 1) < wipe ? 1 : 0;
        // One word in each pane when the name has two. Square letters, as on an old screen.
        if (wipe > 0) { double aw = split < 0 ? wide : L[split].X - 1.6, bx0 = split < 0 ? 0 : L[split].X + L[split].Wide + 1.6; Area(0, y0 - 2, w, y0 + high + 5, (u, v) => {
            u = (Math.Floor(u) + 0.5); v = (Math.Floor(v) + 0.5); if (seen(u, v) == 0) return 0; double n; if (split < 0) n = u - (cx - wide / 2); else if (u < half) { n = u - (half / 2.0 - aw / 2); if (n > aw + 0.6) return 0; } else { n = u - (half + (W - half) / 2.0 - (wide - bx0) / 2) + bx0; if (n < bx0 - 0.6) return 0; }
            return NameAt(n, v - y0) + NameAt(n + 0.25, v - y0) + NameAt(n - 0.25, v - y0) > 1.2 ? 1 : 0; }, (u, v) => u < half || split < 0 ? yellow : white); }
        if (t > go + 0.6) { string[] f = { "Help", "Menu", "View", "Edit", "Copy", "Move", "MkDir", "Delete", "Setup", "Quit" }; int each = W / 10; for (int i = 0; i < 10; i++) { if (t < go + 0.6 + i * 0.03) break; Say(H - 1, i * each, (i + 1).ToString(), white, 1); Box(i * each + 2.5, h - 2, each - 3, 2, cyan, 1); Say(H - 1, i * each + 3, f[i].PadRight(Math.Max(5, each - 4)).Substring(0, Math.Max(1, Math.Min(each - 4, 8))), 0x000000, 1); } }
        after = () => { int ln = C("mid"); g.Box(0, -shift, tall, half, ln, k1); g.Box(0, half + shift, tall, W - half, ln, k1); if (e >= 1) { string a = " " + (words.Length > 2 ? words[2].Substring(0, 2) + "\\ " : "\\ "), b = " " + (words.Length > 2 ? words[2].Substring(0, 2) + "\\KIT " : "\\KIT "); g.Text(0, half / 2 - a.Length / 2, a, 0x000000, cyan); g.Text(0, half + (W - half) / 2 - b.Length / 2, b, ln); } };
        SayMid(y0 + high + 6, half / 2.0, hello, C("ink"), S(3.4, 3.7, t));
    }
    Action after;

    // ------------------------------------------------ one step
    // veil = how far the picture has faded into the page that comes next.
    public string Step(double t, bool whole, double veil, int next) {
        lines.Clear(); after = null; Fill(back);
        switch (kind) {
            case "ink": Ink(t); break; case "refined": Refined(t); break; case "poster": Poster(t); break; case "metro": Metro(t); break; case "prompt": Prompt(t); break; case "tiles": Tiles(t); break; case "case": Case(t); break;
            case "paper": Paper(t); break; case "talk": Talk(t); break; case "deck": Deck(t); break; case "orbit": Orbit(t); break; case "pane": Pane(t); break; case "panes": Panes(t); break;
        }
        g.Clear(back);
        System.Threading.Tasks.Parallel.For(0, H, () => new int[64], (r, s, d) => {
            for (int c = 0; c < W; c++) { for (int y = 0; y < 8; y++) Array.Copy(px, (r * 8 + y) * sw + c * 8, d, y * 8, 8); g.Fit(r, c, d); }
            return d;
        }, d => { });
        foreach (var l in lines) for (int i = 0; i < l.S.Length; i++) { int c = l.Col + i; if (c < 0 || c >= W || l.Row < 0 || l.Row >= H) continue; int b = px[(l.Row * 8 + 4) * sw + c * 8 + 4]; if (l.S[i] != ' ') g.Text(l.Row, c, l.S[i].ToString(), Mix(b, l.Ink, l.A), b); }
        if (after != null) after();
        if (veil > 0) g.Veil(next, veil);
        return g.Frame(whole);
    }
}
'@
