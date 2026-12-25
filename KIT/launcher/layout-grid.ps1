# The drawing engine for the looks and the rain: a grid of characters that prints only what changed. layouts.ps1 loads this file.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$GridCode = @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.Globalization; using System.Runtime.InteropServices; using System.Text;
public partial class KitGrid {
    // Rows and columns count from Top and Left, so a design can sit in the middle of any window.
    // Colours are 0xRRGGBB. See = the window's own background shows through. Keep = leave the colour that is there.
    public const int Keep = -1, See = -2;
    const char Half = '\u2580', Low = '\u2584';
    public readonly int W, H; public int Top, Left, Back;
    // To paint only a part of a page: where that part starts in the window.
    public int OutTop, OutLeft; public bool Part;
    char[] ch, oldCh; int[] fg, bg, oldFg, oldBg;
    public KitGrid(int w, int h, int top, int left) {
        W = w; H = h; Top = top; Left = left; int n = w * h;
        ch = new char[n]; oldCh = new char[n]; fg = new int[n]; bg = new int[n]; oldFg = new int[n]; oldBg = new int[n];
    }
    int At(int r, int c) { r += Top; c += Left; return r < 0 || c < 0 || r >= H || c >= W ? -1 : r * W + c; }
    public static int Mix(int a, int b, double t) {
        if (t <= 0 || b < 0) return a; if (t >= 1 || a < 0) return b;
        int r = a >> 16 & 255, g = a >> 8 & 255, l = a & 255;
        r += (int)Math.Round(((b >> 16 & 255) - r) * t); g += (int)Math.Round(((b >> 8 & 255) - g) * t); l += (int)Math.Round(((b & 255) - l) * t);
        return r << 16 | g << 8 | l;
    }

    // ------------------------------------------------ simple shapes
    public void Clear(int back) { Back = back; for (int i = 0; i < ch.Length; i++) { ch[i] = ' '; fg[i] = 0; bg[i] = back; } }
    public void Text(int r, int c, string s, int f) { Text(r, c, s, f, Keep); }
    public void Text(int r, int c, string s, int f, int b) {
        for (int k = 0; k < s.Length; k++) { int i = At(r, c + k); if (i < 0) continue; ch[i] = s[k]; fg[i] = f; if (b != Keep) bg[i] = b; }
    }
    public void End(int r, int c, string s, int f) { Text(r, c - s.Length, s, f, Keep); }
    public void Fill(int r, int c, int h, int w, int b) { for (int y = 0; y < h; y++) Text(r + y, c, new string(' ', w), 0, b); }
    public void Box(int r, int c, int h, int w, int f, string k) {
        // k = the six pieces: corner, line, corner, side, corner, corner
        string line = new string(k[1], w - 2);
        Text(r, c, k[0] + line + k[2], f); Text(r + h - 1, c, k[4] + line + k[5], f);
        for (int y = 1; y < h - 1; y++) { Text(r + y, c, k[3].ToString(), f); Text(r + y, c + w - 1, k[3].ToString(), f); }
    }
    public void Big(int r, int c, string[] rows, int from, int to) {
        for (int y = 0; y < rows.Length; y++) for (int x = 0; x < rows[y].Length; x++)
            if (rows[y][x] != ' ') Text(r + y, c + x, rows[y][x].ToString(), Mix(from, to, (double)x / rows[y].Length), Keep);
    }

    // ------------------------------------------------ fine drawing
    // Each character place is seen as 8 x 8 small dots. Of all the block characters the window can show, the one that
    // matches the dots best is printed, in two colours. The old console window only has halves; the others have eighths.
    public static bool Fine = true;
    static readonly ulong[] mask = new ulong[24]; static readonly char[] sign = new char[24];
    static KitGrid() {
        int n = 0; int[] order = { 4, 1, 2, 3, 5, 6, 7 };
        foreach (int k in order) {
            mask[n] = Shape((x, y) => y >= 8 - k); sign[n++] = (char)(0x2580 + k);
            mask[n] = Shape((x, y) => x < k); sign[n++] = (char)(0x2590 - k);
        }
        int[] four = { 4, 8, 1, 13, 9, 7, 11, 2, 6, 14 };      // quarters: 1 top left, 2 top right, 4 low left, 8 low right
        for (int i = 0; i < 10; i++) { int q = four[i]; mask[n] = Shape((x, y) => (q >> ((x < 4 ? 0 : 1) + (y < 4 ? 0 : 2)) & 1) == 1); sign[n++] = (char)(0x2596 + i); }
    }
    static ulong Shape(Func<int, int, bool> f) { ulong m = 0; for (int y = 0; y < 8; y++) for (int x = 0; x < 8; x++) if (f(x, y)) m |= 1UL << (y * 8 + x); return m; }
    public void Fit(int r, int c, int[] dots) {
        int at = At(r, c); if (at < 0) return;
        double R = 0, G = 0, B = 0; int first = dots[0]; bool flat = true;
        for (int i = 0; i < 64; i++) { int v = dots[i]; if (v != first) flat = false; R += v >> 16 & 255; G += v >> 8 & 255; B += v & 255; }
        if (flat) { ch[at] = ' '; bg[at] = first; return; }
        double best = (R * R + G * G + B * B) / 64 + 30; int pick = -1; double pr = 0, pg = 0, pb = 0; int pn = 0;
        for (int k = 0; k < (Fine ? 24 : 2); k++) {
            double r1 = 0, g1 = 0, b1 = 0; int n = 0; ulong m = mask[k];
            for (int i = 0; i < 64; i++) if ((m >> i & 1) != 0) { int v = dots[i]; r1 += v >> 16 & 255; g1 += v >> 8 & 255; b1 += v & 255; n++; }
            double r2 = R - r1, g2 = G - g1, b2 = B - b1, score = (r1 * r1 + g1 * g1 + b1 * b1) / n + (r2 * r2 + g2 * g2 + b2 * b2) / (64 - n);
            if (score > best) { best = score; pick = k; pr = r1; pg = g1; pb = b1; pn = n; }
        }
        if (pick < 0) { ch[at] = ' '; bg[at] = Rgb(R / 64, G / 64, B / 64); return; }
        ch[at] = sign[pick]; fg[at] = Rgb(pr / pn, pg / pn, pb / pn); pn = 64 - pn; bg[at] = Rgb((R - pr) / pn, (G - pg) / pn, (B - pb) / pn);
    }
    static int Rgb(double r, double g, double b) { return (int)(r + 0.5) << 16 | (int)(g + 0.5) << 8 | (int)(b + 0.5); }
    readonly int[] dots = new int[64];
    public void Word(KitWord w, int row, int col, int back, int from, int to, double p) {
        // p = how much of the word is written, from the left
        for (int r = 0; r < w.Rows; r++) for (int c = 0; c < w.Cols; c++) {
            bool any = false;
            for (int i = 0; i < 64; i++) {
                double x = c + (i & 7) / 8.0, v = w.At(c * 8 + (i & 7), r * 8 + (i >> 3)); if (v > 0) any = true;
                dots[i] = Mix(back, Mix(from, to, x / w.Cols), v * Step(x / w.Cols - 0.1, x / w.Cols, p * 1.1));
            }
            if (any) Fit(row + r, col + c, dots);
        }
    }

    public void Veil(int c, double t) { for (int i = 0; i < ch.Length; i++) { fg[i] = Mix(fg[i], c, t); bg[i] = Mix(bg[i], c, t); } }

    // ------------------------------------------------ to the screen
    static void Paint(StringBuilder sb, int c, bool back) {
        if (c < 0) sb.Append(back ? "\x1b[49m" : "\x1b[39m");
        else sb.Append(back ? "\x1b[48;2;" : "\x1b[38;2;").Append(c >> 16 & 255).Append(';').Append(c >> 8 & 255).Append(';').Append(c & 255).Append('m');
    }
    public string Frame(bool whole) {
        // The codes that turn the last frame into this one. Nothing changed = an empty string.
        var sb = new StringBuilder(); int f0 = -9, b0 = -9, next = -1, last = ch.Length - 1;
        for (int i = 0; i <= last; i++) {
            char k = ch[i]; int f = fg[i], b = bg[i];
            if (k == Half) { if (f == b) k = ' '; else if (f == See) { k = Low; f = b; b = See; } }
            if (k == ' ' || (i == last && !Part)) f = 0;
            if (!whole && k == oldCh[i] && f == oldFg[i] && b == oldBg[i]) continue;
            oldCh[i] = k; oldFg[i] = f; oldBg[i] = b;
            if (next != i || i % W == 0) { sb.Append("\x1b[").Append(i / W + 1 + OutTop).Append(';').Append(i % W + 1 + OutLeft).Append('H'); if (Part) f0 = b0 = -9; }
            if (b != b0) { Paint(sb, b, true); b0 = b; }
            if (k != ' ' && f != f0) { Paint(sb, f, false); f0 = f; }
            // Printing in the very last place would scroll the window, so that one is only coloured.
            if (i == last && !Part) sb.Append("\x1b[K"); else sb.Append(k);
            next = i + 1;
        }
        if (sb.Length == 0) return "";
        return "\x1b[?2026h\x1b[?25l" + sb + "\x1b[0m\x1b[?2026l";
    }

    // ------------------------------------------------ painted pictures
    static double Hash(int x, int y) { unchecked { int h = x * 374761393 + y * 668265263; h = (h ^ (h >> 13)) * 1274126177; return ((h ^ (h >> 16)) & 0xffff) / 65535.0; } }
    static double Noise(double x, double y) {
        int a = (int)Math.Floor(x), b = (int)Math.Floor(y); double u = x - a, v = y - b; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v);
        return (Hash(a, b) * (1 - u) + Hash(a + 1, b) * u) * (1 - v) + (Hash(a, b + 1) * (1 - u) + Hash(a + 1, b + 1) * u) * v;
    }
    static double Step(double a, double b, double x) { double t = Math.Max(0, Math.Min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); }
    // The logos that are shapes: how much ink there is at one point, 0 to 1. x and y run from -1 to 1.
    static double Logo(string kind, double x, double y, string[] bits) {
        double d = Math.Sqrt(x * x + y * y);
        switch (kind) {
            case "codex": {
                // Six round petals. Each one passes under the next, so they look woven.
                double v = 0;
                for (int i = 0; i < 6; i++) {
                    double a = i * Math.PI / 3 + 0.2, b = a + Math.PI / 3, r = 0.415;
                    double q = Math.Abs(Math.Sqrt(Math.Pow(x - 0.5 * Math.Cos(a), 2) + Math.Pow(y - 0.5 * Math.Sin(a), 2)) - r) - 0.05;
                    double over = Math.Sqrt(Math.Pow(x - 0.5 * Math.Cos(b), 2) + Math.Pow(y - 0.5 * Math.Sin(b), 2)) - r;
                    v = Math.Max(v, (1 - Step(-0.012, 0.012, q)) * Step(-0.07, -0.045, over));
                }
                return v;
            }
            case "opencode":
                if (Math.Abs(x) >= 0.66 || Math.Abs(y) >= 0.86) return 0;
                return Math.Abs(x) < 0.33 && Math.Abs(y) < 0.52 ? (y > -0.17 ? 0.3 : 0) : 1;
            case "grok": {
                double side = (x + y) * 0.7071, along = (x - y) * 0.7071;
                double w = 0.085 * (1 - Math.Pow(Math.Abs(along) / 1.22, 2.2)), slash = 1 - Step(w - 0.014, w + 0.014, Math.Abs(side));
                double ring = 1 - Step(0.088, 0.112, Math.Abs(d - 0.68)); if (Math.Abs(side) < 0.17) ring = 0;
                return Math.Max(ring, slash);
            }
            default: {
                if (bits == null) return 0;
                double w = bits[0].Length, h = bits.Length * 2.0, k = Math.Max(w, h) / 1.8, gx = x * k + w / 2, gy = (y * k + h / 2) / 2;
                return gx < 0 || gy < 0 || gx >= w || gy >= bits.Length ? 0 : bits[(int)gy][(int)gx] == '#' ? 1 : 0;
            }
        }
    }

    // ------------------------------------------------ moving pictures
    // A picture is painted on a sheet with 4 x 8 points for each character place, and Fit turns that into characters.
    // One step on the sheet is a quarter of a character wide. The drawings count in whole characters, like the mock-up.
    int[] sheet = new int[0]; int sw, sh;
    void Disc(double cx, double cy, double r, int colour) {
        cx *= 4; cy *= 4; r *= 4; int y1 = Math.Max(0, (int)Math.Ceiling(cy - r)), y2 = Math.Min(sh - 1, (int)Math.Floor(cy + r));
        for (int y = y1; y <= y2; y++) {
            double half = Math.Sqrt(r * r - (y - cy) * (y - cy)); int x1 = Math.Max(0, (int)Math.Ceiling(cx - half)), x2 = Math.Min(sw - 1, (int)Math.Floor(cx + half));
            for (int x = x1; x <= x2; x++) sheet[y * sw + x] = colour;
        }
    }
    static double Frac(double v) { return v - Math.Floor(v); }
    const double Tau = Math.PI * 2;
    public void Picture(string kind, int row, int col, int rows, int cols, double t, int paper, int ink, int seal, double p, string[] bits) {
        // t = seconds. p = how far it has appeared, 0 to 1.
        sw = cols * 4; sh = rows * 8; if (sheet.Length != sw * sh) sheet = new int[sw * sh];
        for (int i = 0; i < sheet.Length; i++) sheet[i] = paper;
        double w = cols, h = rows * 2, m = Math.Min(w, h); int grey = Mix(ink, paper, 0.38), pale = Mix(paper, ink, 0.14), blush = Mix(seal, paper, 0.33);
        switch (kind) {
            case "koi": {
                for (int r = 0; r < 3; r++) { double z = Frac(t * 0.16 + r / 3.0), R = m * 0.47 * z; int c = Mix(pale, paper, z); for (double a = 0; a < Tau; a += 0.4 / Math.Max(4, R)) Disc(w / 2 + Math.Cos(a) * R, h / 2 + Math.Sin(a) * R, 0.4, c); }
                for (int k = 0; k < 2; k++) {
                    double off = k * Math.PI; int body = k == 0 ? ink : seal, spot = k == 0 ? seal : paper, fin = k == 0 ? grey : blush;
                    for (double i = 44; i >= 0; i -= 0.5) {
                        double u = i / 44, a = off + t * 0.55 - u * 1.75, sway = Math.Sin(t * 5 - u * 7) * m * 0.028 * u, ca = Math.Cos(a), sa = Math.Sin(a);
                        double X = w / 2 + ca * m * (0.29 + 0.035 * Math.Sin(a * 3 + off)) + ca * sway, Y = h / 2 + sa * m * (0.29 + 0.035 * Math.Cos(a * 2 + off)) + sa * sway;
                        if (i == 12) foreach (int s in new[] { -1, 1 }) for (double j = 0; j < 7; j += 0.5) Disc(X + ca * s * (m * 0.05 + j * m * 0.012) + sa * j * m * 0.012, Y + sa * s * (m * 0.05 + j * m * 0.012) - ca * j * m * 0.012, m * 0.013, fin);
                        if (u > 0.74) { double q = (u - 0.74) * m * 0.3; foreach (int s in new[] { -1, 1 }) Disc(X + ca * s * q, Y + sa * s * q, m * 0.014, fin); }
                        else Disc(X, Y, m * (0.066 * Math.Sin(Math.PI * Math.Min(1, u * 0.95 + 0.22)) + 0.006), body);
                        if (i % 11 == 5 && u < 0.7) Disc(X, Y, m * 0.026, spot);
                    }
                }
                break;
            }
            case "dragon": {
                Func<double, double> px = v => w / 2 + Math.Sin(v) * m * 0.4, py = v => h / 2 + Math.Sin(v * 2 + 0.6) * m * 0.2 + Math.Cos(v * 0.7) * m * 0.13;
                for (double i = 110; i >= 0; i -= 0.5) {
                    double u = i / 110, v = t * 0.7 - u * 3.6, X = px(v), Y = py(v), r = m * (0.062 * Math.Pow(1 - u, 0.7) + 0.008);
                    if (i % 7 == 0 && u < 0.9) Disc(X, Y - r * 1.05, r * 0.55, seal);
                    Disc(X, Y, r, Mix(ink, grey, u));
                    if (i == 26 || i == 62) for (double j = 0; j < 6; j += 0.5) Disc(X + Math.Sin(t * 4 + i) * j * 0.8, Y + r + j * m * 0.012, m * 0.014, ink);
                }
                double x = px(t * 0.7), y = py(t * 0.7), dx = px(t * 0.7 + 0.12) - x, dy = py(t * 0.7 + 0.12) - y, l = Math.Sqrt(dx * dx + dy * dy); if (l > 0) { dx /= l; dy /= l; }
                for (double j = 0; j < 9; j += 0.5) Disc(x + dx * j * m * 0.012, y + dy * j * m * 0.012, m * (0.075 - j * 0.004), ink);
                foreach (int s in new[] { -1, 1 }) for (double j = 0; j < 9; j += 0.25) {
                    Disc(x - dx * j * m * 0.013 - dy * s * m * (0.04 + j * 0.006), y - dy * j * m * 0.013 + dx * s * m * (0.04 + j * 0.006), m * 0.012, grey);
                    Disc(x + dx * m * (0.1 + j * 0.004) - dy * s * j * m * 0.014, y + dy * m * (0.1 + j * 0.004) + dx * s * j * m * 0.014 + Math.Sin(t * 4 + j * 0.5) * m * 0.012, m * 0.008, seal);
                }
                Disc(x + dx * m * 0.035 + dy * m * 0.03, y + dy * m * 0.035 - dx * m * 0.03, m * 0.02, paper); Disc(x + dx * m * 0.04 + dy * m * 0.03, y + dy * m * 0.04 - dx * m * 0.03, m * 0.01, seal);
                break;
            }
            case "circle": {
                double R = m * 0.38, b = R * 0.15;
                for (int y = 0; y < sh; y++) for (int x = 0; x < sw; x++) {
                    double dx = (x + 0.5) / 4 - w / 2, dy = (y + 0.5) / 4 - h / 2, d = Math.Sqrt(dx * dx + dy * dy); if (Math.Abs(d - R) > b * 1.9) continue;
                    double a = Frac((Math.Atan2(dy, dx) - t * 0.8) / Tau) * Tau, off = d - R - R * 0.035 * Math.Sin(a * 5 + t * 2), k = b * (0.25 + 1.35 * a / Tau);
                    if (a <= 0.35 || Math.Abs(off) >= k) continue;
                    // The stroke starts dry, with hairs of the brush, and ends wet.
                    double u = a / Tau; if (u < 0.55 && Noise(off / b * 5 + 40, a * 3) < 0.42 * (1 - u / 0.55)) continue;
                    sheet[y * sw + x] = Mix(ink, grey, Math.Abs(off) / k * 0.8);
                }
                break;
            }
            case "mountains": {
                double cx = w * 0.66, cy = h * (0.3 + 0.03 * Math.Sin(t * 0.5)); Disc(cx, cy, h * 0.1, seal);
                double[][] ridge = { new[] { 0.56, 0.2, 0, 0.025 }, new[] { 0.7, 0.16, 1.7, 0.06 }, new[] { 0.86, 0.1, 3.1, 0.12 } }; int[] tone = { Mix(paper, ink, 0.29), grey, ink };
                for (int i = 0; i < 3; i++) for (int x = 0; x < sw; x++) {
                    double X = (double)x / sw + t * ridge[i][3], top = sh * (ridge[i][0] - ridge[i][1] * (0.5 + 0.3 * Math.Sin(X * 7 + ridge[i][2]) + 0.2 * Math.Sin(X * 17 + ridge[i][2] * 2)));
                    for (int y = Math.Max(0, (int)top); y < sh; y++) sheet[y * sw + x] = tone[i];
                }
                break;
            }
            case "sea": {
                Disc(w / 2, h * 0.32, h * 0.12, seal); double top = h * 0.56;
                for (int x = 0; x < sw; x++) {
                    double X = x / 4.0, edge = top + 2 * Math.Sin(X / 7 + t);
                    for (int y = Math.Max(0, (int)(edge * 4)); y < sh; y++) { double Y = y / 4.0; sheet[y * sw + x] = Math.Sin((Y - top) * 0.9 + 1.6 * Math.Sin(X / 7 + t * 1.2 + Y * 0.15)) > 0.1 ? Mix(grey, ink, (Y - top) / (h - top)) : paper; }
                }
                break;
            }
            case "claude": {
                double q = m * 0.4;
                for (int y = 0; y < sh; y++) for (int x = 0; x < sw; x++) {
                    double dx = (x + 0.5) / 4 - w / 2, dy = (y + 0.5) / 4 - h / 2, d = Math.Sqrt(dx * dx + dy * dy); if (d > q) continue;
                    double a = Math.Atan2(dy, dx) + t * 0.35, k = Math.Round(5.5 * a / Math.PI);
                    if (d < q * (0.78 + 0.22 * Math.Sin(t * 5 + k * Tau / 11)) && Math.Abs(Math.Sin(a * 5.5)) * d < q * 0.3) sheet[y * sw + x] = seal;
                }
                break;
            }
            default: {
                // The other logos: round ones turn, the rest sway a little.
                double q = m * 0.42, a = kind == "codex" ? -t * 0.35 : 0.13 * Math.Sin(t * 0.9), ca = Math.Cos(a) / q, sa = Math.Sin(a) / q;
                for (int y = 0; y < sh; y++) for (int x = 0; x < sw; x++) {
                    double dx = (x + 0.5) / 4 - w / 2, dy = (y + 0.5) / 4 - h / 2, v = Logo(kind, dx * ca - dy * sa, dx * sa + dy * ca, bits); if (v > 0) sheet[y * sw + x] = Mix(paper, seal, v);
                }
                break;
            }
        }
        for (int r = 0; r < rows; r++) for (int c = 0; c < cols; c++) {
            for (int y = 0; y < 8; y++) { int i = (r * 8 + y) * sw + c * 4; for (int x = 0; x < 4; x++) dots[y * 8 + x * 2] = dots[y * 8 + x * 2 + 1] = sheet[i + x]; }
            Fit(row + r, col + c, dots);
            int at = At(row + r, col + c); if (p < 1 && at >= 0) { fg[at] = Mix(paper, fg[at], p); bg[at] = Mix(paper, bg[at], p); }
        }
    }
}
public class KitWord {
    // A word in one of the PC's own fonts, as 8 x 8 small dots for each character place. The feet of the letters stand on a row.
    public readonly int Cols, Rows, Cap; readonly byte[] a;
    public double At(int x, int y) { return x < 0 || y < 0 || x >= Cols * 8 || y >= Rows * 8 ? 0 : a[y * Cols * 8 + x] / 255.0; }
    public KitWord(string s, string font, bool bold, int cap, int most, double gap) {
        FontFamily f; try { f = new FontFamily(font); } catch { f = FontFamily.GenericSansSerif; }
        FontStyle st = bold && f.IsStyleAvailable(FontStyle.Bold) ? FontStyle.Bold : f.IsStyleAvailable(FontStyle.Regular) ? FontStyle.Regular : FontStyle.Bold;
        const float em = 200; var fmt = new StringFormat(StringFormat.GenericTypographic); fmt.FormatFlags |= StringFormatFlags.MeasureTrailingSpaces;
        using (var all = new GraphicsPath(FillMode.Winding)) using (var tall = new GraphicsPath()) using (var one = new Bitmap(1, 1)) using (var g = Graphics.FromImage(one)) using (var fnt = new Font(f, em, st, GraphicsUnit.Pixel)) {
            float x = 0;
            foreach (char c in s) { all.AddString(c.ToString(), f, (int)st, em, new PointF(x, 0), fmt); x += g.MeasureString(c.ToString(), fnt, 9999, fmt).Width + (float)gap * em; }
            tall.AddString("H", f, (int)st, em, new PointF(0, 0), fmt);
            RectangleF h = tall.GetBounds(), b = all.GetBounds(); if (b.Width < 1) { Cols = 1; Rows = 1; a = new byte[64]; return; }
            while (cap > 1 && b.Width * cap * 16 / h.Height > most * 8) cap--;
            float scale = cap * 16 / h.Height; Cap = cap; Cols = (int)Math.Ceiling(b.Width * scale / 8) + 1; Rows = cap + 1 + (b.Bottom - h.Bottom > h.Height * 0.1 ? Math.Max(1, (int)Math.Ceiling((b.Bottom - h.Bottom) * scale / 16)) : 0);
            using (var m = new Matrix()) using (var big = new Bitmap(Cols * 16, Rows * 32, PixelFormat.Format32bppArgb)) using (var k = Graphics.FromImage(big)) {
                m.Scale(scale * 2, scale * 2); m.Translate(-b.Left, -h.Top + h.Height / cap); all.Transform(m);
                k.SmoothingMode = SmoothingMode.AntiAlias; k.FillPath(Brushes.Black, all);
                var d = big.LockBits(new Rectangle(0, 0, big.Width, big.Height), ImageLockMode.ReadOnly, big.PixelFormat); var raw = new byte[d.Stride * d.Height]; Marshal.Copy(d.Scan0, raw, 0, raw.Length); big.UnlockBits(d);
                a = new byte[Cols * Rows * 64];
                for (int py = 0; py < Rows * 8; py++) for (int px = 0; px < Cols * 8; px++) { int t = 0; for (int j = 0; j < 4; j++) for (int i = 0; i < 2; i++) t += raw[(py * 4 + j) * d.Stride + (px * 2 + i) * 4 + 3]; a[py * Cols * 8 + px] = (byte)(t / 8); }
            }
        }
    }
}
'@
$script:GridError = $null
function Start-Grid {
    # Builds the engine once, the first time it is needed. Some PCs do not allow it, and then the menu keeps its usual look.
    if ('KitRain' -as [type]) { return }
    if ($script:GridError) { throw $script:GridError }
    try { Add-Type -TypeDefinition ($GridCode + $RainCode + $SceneCode + $OpeningCode) -ReferencedAssemblies System.Drawing } catch { $script:GridError = 'This PC does not allow the drawing engine.'; throw $script:GridError }
    [KitGrid]::Fine = (Get-WindowKind) -ne 'old'
}
function Get-Ink($hex) { [Convert]::ToInt32($hex.Substring(1), 16) }
