# The moving pictures of the whole themes, except Ink's. Extra parts of KitGrid (layout-grid.ps1), built together with it. layouts.ps1 loads this file.
# A scene can lie behind the page: it only paints places that are still empty, and gives letters a ground that fits.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$SceneCode = @'
public partial class KitGrid {
    // ------------------------------------------------ the page without its moving part
    public object Tag;      // what the theme wants to remember about this drawing
    char[] keptCh; int[] keptFg, keptBg;
    public void Save() { keptCh = (char[])ch.Clone(); keptFg = (int[])fg.Clone(); keptBg = (int[])bg.Clone(); }
    public void Load() { if (keptCh == null) return; Array.Copy(keptCh, ch, ch.Length); Array.Copy(keptFg, fg, fg.Length); Array.Copy(keptBg, bg, bg.Length); }
    public void Mid(int r, int c, int w, string s, int f) { Text(r, c + (w - s.Length) / 2, s, f, Keep); }

    // ------------------------------------------------ how a scene is painted
    // x and y count in half places: a place is 1 wide and 2 high, like in the mock-ups.
    static int Even(int c) { return c & 0xFCFCFC; }      // steps you cannot see, so a slow change does not repaint everything each time
    bool Free(int r, int c) { int at = At(r, c); return at >= 0 && bg[at] == Back; }
    void Under(int r, int c, int top, int low) {
        int at = At(r, c); if (at < 0 || bg[at] != Back) return; top = Even(top); low = Even(low);
        if (ch[at] == ' ') { ch[at] = Half; fg[at] = top; bg[at] = low; } else bg[at] = Even(Mix(top, low, 0.5));
    }
    void Fine8(int r, int c, double x, double y, Func<double, double, int> f) {
        // One place with 4 x 8 points, for edges.
        for (int j = 0; j < 8; j++) for (int i = 0; i < 4; i++) dots[j * 8 + i * 2] = dots[j * 8 + i * 2 + 1] = f(x + (i + 0.5) / 4, y + (j + 0.5) / 4);
        Fit(r, c, dots);
    }
    static double Wrap(double a) { while (a > Math.PI) a -= Tau; while (a < -Math.PI) a += Tau; return a; }

    // ------------------------------------------------ the reactor core
    public void Core(int row, int col, int rows, int cols, double t, int main, int deep, int hot) {
        double R = Math.Min(cols, rows * 2) / 2.0, cx = cols / 2.0, cy = rows; int mid = Mix(deep, main, 0.45), low = Mix(deep, main, 0.3), thin = Mix(deep, main, 0.5), back = Back;
        double turn = t * 0.25, beat = 0.9 + 0.1 * Math.Sin(t * 2.2);
        Func<double, double, int> f = (x, y) => {
            double dx = x - cx, dy = y - cy, d = Math.Sqrt(dx * dx + dy * dy) / R; if (d > 1) return back;
            if (d < 0.16) return hot; if (d < 0.3 * beat + 0.03) return Mix(hot, main, (d - 0.16) / 0.14);
            if (d > 0.38 && d < 0.46) return main;
            if (d > 0.55 && d < 0.7) return ((int)Math.Floor((Wrap(Math.Atan2(dy, dx) - turn) + 4) * 3) & 1) == 1 ? mid : back;
            if (d > 0.8 && d < 0.88) { double a = Wrap(Math.Atan2(dy, dx) + turn * 1.6); return a > -2.4 && a < 1 ? main : low; }
            if (d > 0.94) return ((int)Math.Floor((Wrap(Math.Atan2(dy, dx) - turn * 0.6) + 4) * 9) & 1) == 1 ? thin : back;
            return back;
        };
        for (int r = 0; r < rows; r++) for (int c = 0; c < cols; c++) if (Free(row + r, col + c)) Fine8(row + r, col + c, c, r * 2, f);
    }

    // ------------------------------------------------ behind Prompt first
    public void Rainfall(int row, int col, int rows, int cols, double t, int main, int light, int calmTop, int calmLow, int calmLeft, int calmRight) {
        // calm = a box, in places, where the rain is dim, so you can read what is there.
        int h = rows * 2, span = h + 20;
        for (int c = 0; c < cols; c += 2) {
            int s = c * 37 % 61, v = 11 + c * 13 % 14; double off = t * v + s * 3;
            for (int r = 0; r < rows; r++) {
                double dim = r >= calmTop && r <= calmLow && c >= calmLeft && c <= calmRight ? 0.22 : 0.8; int a = Back, b = Back;
                for (int k = 0; k < 2; k++) {
                    double l = Frac((r * 2 + k - off) / span) * span - (span - 20); if (l < 0) continue;
                    int p = Mix(Back, l > 18.5 ? light : main, l / 20 * dim); if (k == 0) a = p; else b = p;
                }
                if (a != Back || b != Back) Under(row + r, col + c, a, b);
            }
        }
    }
    public void Flow(int row, int col, int rows, int cols, double t, int a, int b, int c) {
        double kx = 110.0 / Math.Max(1, cols), ky = 60.0 / Math.Max(1, rows * 2);
        Func<double, double, int> f = (px, py) => {
            double x = px * kx, y = py * ky, u = 0.5 + 0.5 * Math.Sin(x / 26 + t * 0.5 + Math.Sin(y / 17 + t * 0.35)), v = 0.5 + 0.5 * Math.Sin(y / 21 - t * 0.4 + Math.Sin(x / 31 - t * 0.3));
            return Mix(Mix(a, b, u * 0.75), c, u * v * 0.5);
        };
        for (int r = 0; r < rows; r++) for (int q = 0; q < cols; q++) {
            int top = f(q, r * 2), low = f(q, r * 2 + 1), at = At(row + r, col + q); if (at < 0) continue;
            if (ch[at] != ' ' && bg[at] == Back) { top = Mix(top, a, 0.45); low = Mix(low, a, 0.45); }      // darker behind letters
            Under(row + r, col + q, top, low);
        }
    }

    // ------------------------------------------------ the sky of Film poster
    public void Sky(int row, int col, int rows, int cols, double t, string part, int high, int low, int sun, int rim) {
        // t = seconds since the page opened. The sun or moon moves to its place in about four of them.
        bool night = part == "night", rise = part == "sunrise"; double h = rows * 2, k = h / 36, ease = 1 - Math.Pow(1 - Math.Min(1, t / 4), 3), cx = cols / 2.0;
        double R = (night ? 12 : 25) * k, cy = (night ? 24 - 7 * ease : rise ? 58 - 24 * ease : 18 + 18 * ease) * k; if (R * 2 > cols * 0.9) R = cols * 0.45;
        double[][] spots = { new[] { -4.0, -3, 3 }, new[] { 4.0, 2, 2.4 }, new[] { -1.0, 6, 1.8 }, new[] { 5.0, -6, 1.6 } }; int crater = Mix(sun, 0x606070, 0.2);
        Func<double, double, int> f = (x, y) => {
            double dx = x - cx, dy = y - cy, d = Math.Sqrt(dx * dx + dy * dy);
            if (d < R) {
                if (!night) return Mix(sun, rim, (dy + R) / (2 * R));
                foreach (var s in spots) if (Math.Sqrt(Math.Pow(dx - s[0] * R / 12, 2) + Math.Pow(dy - s[1] * R / 12, 2)) < s[2] * R / 12) return crater;
                return sun;
            }
            int sky = Mix(high, low, Math.Min(1, y / h)); double glow = 9 * k;
            return d < R + glow ? Mix(rim, sky, (night ? 0.72 : 0.55) + (night ? 0.28 : 0.45) * (d - R) / glow) : sky;
        };
        for (int r = 0; r < rows; r++) for (int c = 0; c < cols; c++) {
            if (!Free(row + r, col + c)) continue;
            double dx = c + 0.5 - cx, dy = r * 2 + 1 - cy, d = Math.Sqrt(dx * dx + dy * dy); int at = At(row + r, col + c);
            if (ch[at] == ' ' && (Math.Abs(d - R) < 1.6 || (night && d < R))) { Fine8(row + r, col + c, c, r * 2, f); continue; }
            int a = f(c + 0.5, r * 2 + 0.5), b = f(c + 0.5, r * 2 + 1.5);
            if (night && d > R + 2) {
                if ((c * 73 + r * 302 + c * r * 2) % 197 == 0) a = Mix(a, 0xffffff, 0.55 + 0.45 * Math.Sin(t * 2 + c)); else if ((c * 73 + r * 302 + 151 + c * (r * 2 + 1)) % 197 == 0) b = Mix(b, 0xffffff, 0.55 + 0.45 * Math.Sin(t * 2 + c));
            }
            Under(row + r, col + c, a, b);
        }
    }

    // ------------------------------------------------ the record of Deck
    // A cover is one of three drawn ones, or 96 x 96 colours from a picture. u and v run from 0 to 1.
    static int Cover(string kind, int[] pic, double u, double v) {
        if (pic != null) { int x = Math.Max(0, Math.Min(95, (int)(u * 96))), y = Math.Max(0, Math.Min(95, (int)(v * 96))); return pic[y * 96 + x]; }
        switch (kind) {
            case "desert":
                if (Math.Sqrt(Math.Pow(u - 0.7, 2) + Math.Pow(v - 0.27, 2)) < 0.12) return 0xfff0c2;
                return v > 0.6 + 0.1 * Math.Sin(u * 7) ? 0x8f3b1b : v > 0.5 + 0.08 * Math.Sin(u * 5 + 2) ? 0xd9692c : Mix(0x2a7f8f, 0xf7c27a, v / 0.55);
            case "ocean":
                return v > 0.45 ? (Math.Sin(v * 60 + Math.Sin(u * 14) * 2) > 0.55 ? 0xbdf0f2 : Mix(0x1b8ea6, 0x062b45, (v - 0.45) / 0.55)) : Mix(0xf7e6c8, 0x8fd3d8, v / 0.45);
            default:
                if (v > 0.62) return Math.Abs(u - 0.5) < (v - 0.62) * 0.12 || Math.Abs(Math.Abs(u - 0.5) - (v - 0.6) * 1.3) < 0.025 ? 0xff4d8d : 0x1a0b2e;
                return Math.Sqrt(Math.Pow(u - 0.5, 2) + Math.Pow(v - 0.5, 2)) < 0.24 ? Mix(0xffd166, 0xff4d8d, (v - 0.26) / 0.36) : Mix(0x120826, 0x5a1f8a, v / 0.62);
        }
    }
    public void Record(int row, int col, int rows, int cols, double t, string kind, int[] pic, bool on, int main) {
        double R = Math.Min(cols, rows * 2) / 2.0, cx = cols / 2.0, cy = rows, a = t * 0.9, cs = Math.Cos(a), sn = Math.Sin(a), k = R / 17.5; int hole = Back;
        for (int r = 0; r < rows; r++) for (int c = 0; c < cols; c++) {
            double ox = c + 0.5 - cx, oy = r * 2 + 1 - cy; if (Math.Sqrt(ox * ox + oy * oy) > R + 1.6) continue;
            int at = At(row + r, col + c); if (at < 0) continue; int behind = bg[at];
            Fine8(row + r, col + c, c, r * 2, (x, y) => {
                double dx = x - cx, dy = y - cy, d = Math.Sqrt(dx * dx + dy * dy) / k; if (d > 17.5) return behind; if (d < 1.7) return hole;
                if (d < (on ? 12.5 : 6)) return on ? Cover(kind, pic, 0.5 + (dx * cs + dy * sn) / k / 25, 0.5 + (dy * cs - dx * sn) / k / 25) : main;
                return Math.Abs(Math.Sin(Math.Atan2(dy, dx) - 0.8)) < 0.12 ? 0x55556e : ((int)Math.Floor(d) & 1) == 1 ? 0x1d1d2b : 0x2c2c42;
            });
        }
    }
    public void Backdrop(int row, int col, int rows, int cols, string kind, int[] pic, int calmFrom) {
        // The cover behind the whole page. Darker from the row calmFrom, where the words are.
        double wide = Math.Max(cols, rows * 2 * 1.2), h = rows * 2;
        for (int r = 0; r < rows; r++) for (int c = 0; c < cols; c++) {
            double k = r >= calmFrom ? 0.22 : 0.42;
            Under(row + r, col + c, Mix(Back, Cover(kind, pic, (c + 0.5) / cols, (r * 2 + 0.5 + (wide - h) / 2) / wide), k), Mix(Back, Cover(kind, pic, (c + 0.5) / cols, (r * 2 + 1.5 + (wide - h) / 2) / wide), k));
        }
    }
    public void Bars(int r, int c, int w, double t, int from, int to) {
        for (int i = 0; i < w; i++) { double v = Math.Abs(Math.Sin(i * 0.45 + t * 3) + Math.Sin(i * 0.17 - t * 2)) * 3; Text(r, c + i, "\u2581\u2582\u2583\u2585\u2586\u2587\u2588"[Math.Min(6, (int)v)].ToString(), Mix(from, to, (double)i / w)); }
    }

    // ------------------------------------------------ the light at the top of Preview pane, and the train of Metro map
    public void Glow(int row, int col, int rows, int cols, double t, int main) {
        Func<double, double, int> f = (x, y) => Mix(Back, main, Math.Max(0, 0.75 - y * 9 / rows / 24 + 0.12 * Math.Sin(x / 9 + t * 1.5) + 0.1 * Math.Sin(x / 4 - t)) * Math.Min(1, (rows * 2 - y) / 6.0));
        for (int r = 0; r < rows; r++) for (int c = 0; c < cols; c++) Under(row + r, col + c, f(c, r * 2), f(c, r * 2 + 1));
    }
    public void Train(int r, int left, int right, double t, int main, int white) {
        int at = left - 10 + (int)(t * 14) % Math.Max(1, right - left + 40);
        for (int k = 0; k < 9; k++) { int q = at + k, i = At(r, q); if (q < left || q > right || i < 0 || ch[i] != '\u2501') continue; Text(r, q, k % 2 == 1 ? "\u25aa" : " ", white, main); }
    }
    // A picture as 96 x 96 colours, cut to its middle.
    public static int[] ReadCover(string file) {
        using (var img = Image.FromFile(file)) using (var b = new Bitmap(96, 96, PixelFormat.Format24bppRgb)) using (var g = Graphics.FromImage(b)) {
            int side = Math.Min(img.Width, img.Height); g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.DrawImage(img, new Rectangle(0, 0, 96, 96), new Rectangle((img.Width - side) / 2, (img.Height - side) / 2, side, side), GraphicsUnit.Pixel);
            var all = new int[96 * 96]; for (int y = 0; y < 96; y++) for (int x = 0; x < 96; x++) all[y * 96 + x] = b.GetPixel(x, y).ToArgb() & 0xFFFFFF; return all;
        }
    }
}
'@
