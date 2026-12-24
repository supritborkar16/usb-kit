# Draws a picture behind the menu in coloured blocks, two per character. It works in every window and needs nothing.
# backgrounds.ps1 loads this file. While a picture is on, Out-Raw in menu.ps1 sends everything through [KitCanvas]::Mix.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$CanvasCode = @'
using System; using System.Collections.Generic; using System.Drawing; using System.Drawing.Drawing2D; using System.Drawing.Imaging; using System.Text;
// A small copy of the screen. Pages print as they always did. Where they left the background open (code 49),
// the picture shows, and it is darker around words. Only the characters that changed go to the window.
public static class KitCanvas {
    const int Open = -1, Plain = -2, Unknown = -9;      // Open = the picture, Plain = the window's own colour
    class Page { public int W, H, R, C, Fg = Plain, Bg = Plain; public bool Wait; public int[] Ch, F, B; }
    static Page p; static int[] sc, sf, sb; static bool[] dirty; static bool wrap = true;
    static readonly Stack<Page> kept = new Stack<Page>();
    static Bitmap source; static double strength; static int[] top, low;
    static int lastR = -1, lastC = -1;

    public static void Load(string file, int percent) {
        using (var img = Image.FromFile(file)) {
            // Shrunk once. A few hundred dots are plenty for any window, and fast to fit again after a resize.
            double k = Math.Min(1, 640.0 / img.Width); int w = Math.Max(1, (int)(img.Width * k)), h = Math.Max(1, (int)(img.Height * k));
            var b = new Bitmap(w, h, PixelFormat.Format32bppArgb);
            using (var g = Graphics.FromImage(b)) { g.Clear(Color.Black); g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.DrawImage(img, 0, 0, w, h); }
            if (source != null) source.Dispose();
            source = b;
        }
        Dim(percent);
    }
    public static void Dim(int percent) { strength = Math.Max(0, Math.Min(100, percent)) / 100.0; if (p != null) { Fit(); Forget(); } }
    public static void Off() { p = null; kept.Clear(); if (source != null) source.Dispose(); source = null; wrap = true; }

    static void Fit() {
        // The picture fills the window. What does not fit is cut off evenly.
        int W = p.W, H = p.H * 2; top = new int[W * p.H]; low = new int[W * p.H];
        using (var b = new Bitmap(W, H, PixelFormat.Format32bppArgb)) {
            using (var g = Graphics.FromImage(b)) {
                double k = Math.Max((double)W / source.Width, (double)H / source.Height), w = W / k, h = H / k;
                g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.DrawImage(source, new Rectangle(0, 0, W, H), (float)((source.Width - w) / 2), (float)((source.Height - h) / 2), (float)w, (float)h, GraphicsUnit.Pixel);
            }
            var d = b.LockBits(new Rectangle(0, 0, W, H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb); var px = new int[W * H];
            System.Runtime.InteropServices.Marshal.Copy(d.Scan0, px, 0, px.Length); b.UnlockBits(d);
            for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
                int c = px[y * W + x], v = (int)((c >> 16 & 255) * strength) << 16 | (int)((c >> 8 & 255) * strength) << 8 | (int)((c & 255) * strength);
                if ((y & 1) == 0) top[y / 2 * W + x] = v; else low[y / 2 * W + x] = v;
            }
        }
    }
    static void Forget() { for (int i = 0; i < sc.Length; i++) sc[i] = Unknown; for (int i = 0; i < dirty.Length; i++) dirty[i] = true; }
    static Page New(int w, int h) { var n = new Page { W = w, H = h, Ch = new int[w * h], F = new int[w * h], B = new int[w * h] }; for (int i = 0; i < w * h; i++) { n.Ch[i] = ' '; n.F[i] = Plain; n.B[i] = Open; } return n; }
    static Page Sized(Page o, int w, int h) {
        var n = New(w, h); if (o == null) return n;
        for (int y = 0; y < Math.Min(h, o.H); y++) for (int x = 0; x < Math.Min(w, o.W); x++) { int a = y * w + x, b = y * o.W + x; n.Ch[a] = o.Ch[b]; n.F[a] = o.F[b]; n.B[a] = o.B[b]; }
        n.R = Math.Min(o.R, h - 1); n.C = Math.Min(o.C, w - 1); n.Fg = o.Fg; n.Bg = o.Bg; return n;
    }

    // ------------------------------------------------ what the page prints
    public static string Mix(string s) {
        if (source == null) return s;
        int w = Console.WindowWidth, h = Console.WindowHeight;
        if (p == null || p.W != w || p.H != h) { p = Sized(p, w, h); sc = new int[w * h]; sf = new int[w * h]; sb = new int[w * h]; dirty = new bool[h]; Fit(); Forget(); lastR = -1; }
        // The page may have moved the cursor itself, or run a program that did.
        int r = Console.CursorTop - Console.WindowTop, c = Console.CursorLeft;
        if (r != lastR || c != lastC) { p.R = Math.Max(0, Math.Min(h - 1, r)); p.C = c; p.Wait = false; }
        var o = new StringBuilder("\x1b[?2026h", 4096);
        for (int i = 0; i < s.Length; i++) {
            char a = s[i];
            if (a == '\x1b') i = Code(s, i, o);
            else if (a >= ' ') {
                int cp = a; if (char.IsHighSurrogate(a) && i + 1 < s.Length) cp = char.ConvertToUtf32(a, s[++i]);
                Put(cp, o);
            }
            else if (a == '\r') { p.C = 0; p.Wait = false; }
            else if (a == '\n') { p.C = 0; Down(o); }
            else if (a == '\b') { if (p.C > 0) p.C--; p.Wait = false; }
            else if (a == '\t') { p.C = Math.Min(p.W - 1, (p.C / 8 + 1) * 8); }
        }
        Flush(o);
        o.Append("\x1b[").Append(p.R + 1).Append(';').Append(p.C + 1).Append('H'); lastR = p.R; lastC = p.C;
        if (p.Fg == Plain && p.Bg == Plain) o.Append("\x1b[0m"); else { Ink(o, p.Fg, false); Ink(o, p.Bg == Open ? 0 : p.Bg, true); }
        return o.Append("\x1b[?2026l").ToString();
    }
    static bool Wide(int c) { return c >= 0x1100 && (c <= 0x115F || c >= 0x2E80 && c <= 0xA4CF || c >= 0xAC00 && c <= 0xD7A3 || c >= 0xF900 && c <= 0xFAFF || c >= 0xFE30 && c <= 0xFE6F || c >= 0xFF00 && c <= 0xFF60 || c >= 0x1F300 && c <= 0x1FAFF || c >= 0x20000); }
    static void Put(int cp, StringBuilder o) {
        int w = Wide(cp) ? 2 : 1;
        if (p.Wait || p.C + w > p.W) { if (!wrap) p.C = p.W - w; else { p.C = 0; Down(o); } p.Wait = false; }
        int i = p.R * p.W + p.C; p.Ch[i] = cp; p.F[i] = p.Fg; p.B[i] = p.Bg; dirty[p.R] = true;
        if (w == 2) { p.Ch[i + 1] = 0; p.F[i + 1] = p.Fg; p.B[i + 1] = p.Bg; }
        p.C += w; if (p.C >= p.W) { p.C = p.W - 1; p.Wait = true; }
    }
    static void Down(StringBuilder o) {
        p.Wait = false;
        if (p.R < p.H - 1) { p.R++; return; }
        // The window really scrolls, so older lines can still be read by scrolling up.
        Flush(o); o.Append("\x1b[0m\x1b[").Append(p.H).Append(";1H\n"); int W = p.W, n = W * (p.H - 1);
        foreach (var a in new[] { p.Ch, p.F, p.B, sc, sf, sb }) Array.Copy(a, W, a, 0, n);
        for (int x = n; x < n + W; x++) { p.Ch[x] = ' '; p.F[x] = Plain; p.B[x] = p.Bg; sc[x] = Unknown; }
        for (int y = 0; y < p.H; y++) dirty[y] = true;
    }
    static void Wipe(int from, int to) { for (int i = from; i < to; i++) { p.Ch[i] = ' '; p.F[i] = Plain; p.B[i] = p.Bg; } for (int y = from / p.W; y < p.H && y * p.W < to; y++) dirty[y] = true; }
    static int Code(string s, int i, StringBuilder o) {
        // One escape code. Returns where it ends.
        if (i + 1 >= s.Length) return i;
        if (s[i + 1] == ']') { int e = s.IndexOf('\a', i); if (e < 0) e = s.Length - 1; o.Append(s, i, e - i + 1); return e; }
        if (s[i + 1] != '[') return i + 1;
        int j = i + 2; bool own = j < s.Length && s[j] == '?'; if (own) j++;
        int n = 0, v = 0; bool any = false;
        for (; j < s.Length && s[j] < '@'; j++) { if (s[j] == ';') { if (n < 32) arg[n++] = v; v = 0; any = true; } else if (s[j] >= '0' && s[j] <= '9') { v = v * 10 + s[j] - '0'; any = true; } }
        if (any && n < 32) arg[n++] = v;
        if (j >= s.Length) return j;
        int a0 = n > 0 ? arg[0] : 0, one = Math.Max(1, a0), here = p.R * p.W + p.C, all = p.W * p.H;
        if (own) {
            if (a0 == 2026) return j;
            if (a0 == 7) wrap = s[j] == 'h';
            if (a0 == 1049) {
                Flush(o); o.Append(s, i, j - i + 1);
                if (s[j] == 'h') { kept.Push(p); p = Sized(p, p.W, p.H); for (int x = 0; x < all; x++) { p.Ch[x] = ' '; p.B[x] = Open; } }
                else if (kept.Count > 0) { var was = kept.Pop(); p = was.W == p.W && was.H == p.H ? was : Sized(was, p.W, p.H); }
                Forget(); return j;
            }
            o.Append(s, i, j - i + 1); return j;
        }
        switch (s[j]) {
            case 'm': Style(n); break;
            case 'H': case 'f': p.R = Math.Min(p.H, one) - 1; p.C = Math.Min(p.W, n > 1 ? Math.Max(1, arg[1]) : 1) - 1; p.Wait = false; break;
            case 'K': if (a0 == 0) Wipe(here, (p.R + 1) * p.W); else if (a0 == 1) Wipe(p.R * p.W, here + 1); else Wipe(p.R * p.W, (p.R + 1) * p.W); break;
            case 'J':
                if (a0 == 0) Wipe(here, all); else if (a0 == 1) Wipe(0, here + 1);
                else if (a0 == 2) { Wipe(0, all); Forget(); }      // a fresh page: nothing on the window is trusted
                else o.Append(s, i, j - i + 1);
                break;
            case 'A': p.R = Math.Max(0, p.R - one); break;
            case 'B': p.R = Math.Min(p.H - 1, p.R + one); break;
            case 'C': p.C = Math.Min(p.W - 1, p.C + one); break;
            case 'D': p.C = Math.Max(0, p.C - one); break;
            case 'G': p.C = Math.Min(p.W, one) - 1; break;
            default: o.Append(s, i, j - i + 1); break;
        }
        return j;
    }
    static readonly int[] arg = new int[32];
    static void Style(int n) {
        if (n == 0) { p.Fg = p.Bg = Plain; return; }
        for (int k = 0; k < n; k++) {
            int a = arg[k];
            if (a == 0) p.Fg = p.Bg = Plain; else if (a == 39) p.Fg = Plain; else if (a == 49) p.Bg = Open;
            else if ((a == 38 || a == 48) && k + 4 < n && arg[k + 1] == 2) { int v = arg[k + 2] << 16 | arg[k + 3] << 8 | arg[k + 4]; if (a == 38) p.Fg = v; else p.Bg = v; k += 4; }
        }
    }

    // ------------------------------------------------ what the window gets
    static int Cap(int c, double most) {
        int r = c >> 16 & 255, g = c >> 8 & 255, b = c & 255; double l = 0.3 * r + 0.59 * g + 0.11 * b;
        if (l <= most) return c; double k = most / l; return (int)(r * k) << 16 | (int)(g * k) << 8 | (int)(b * k);
    }
    static bool Word(int i) { int c = p.Ch[i]; return p.B[i] == Open && c != ' ' && c != 0x2580 && c != 0x2584 && c != 0x2588; }
    static int[] near = new int[0];
    static void Measure(int y) {
        // How far each place is from a word. Gaps between words count as words, so a line reads as one.
        int W = p.W, o = y * W, last = -99;
        for (int x = 0; x < W; x++) {
            if (Word(o + x)) { if (x - last <= 14) for (int q = last + 1; q < x; q++) near[o + q] = 0; near[o + x] = 0; last = x; } else near[o + x] = x - last;
        }
        last = 999; for (int x = W - 1; x >= 0; x--) { if (near[o + x] == 0) last = x; else near[o + x] = Math.Min(near[o + x], last - x); }
    }
    static void Flush(StringBuilder o) {
        int W = p.W, fg = Unknown, bg = Unknown; if (near.Length != W * p.H) { near = new int[W * p.H]; for (int y = 0; y < p.H; y++) Measure(y); }
        for (int y = 0; y < p.H; y++) if (dirty[y]) Measure(y);
        for (int y = 0; y < p.H; y++) {
            if (!dirty[y] && !(y > 0 && dirty[y - 1]) && !(y < p.H - 1 && dirty[y + 1])) continue;
            int at = -1;
            for (int x = 0; x < W; x++) {
                int i = y * W + x, c = p.Ch[i], f = p.F[i], b = p.B[i];
                if (c == 0) { if (at == x - 1) at = x; sc[i] = 0; continue; }      // the second half of a wide letter
                if (b == Open) {
                    int d = near[i]; if (d > 1 && y > 0 && y < p.H - 1) d = Math.Min(d, Math.Max(near[i - W], near[i + W]));      // an empty line between two lines of words
                    double most = d < 2 ? 40 : d < 11 ? 40 + 3 * d * d / 2.0 : 255;      // a soft edge
                    int t = Cap(top[i], most), l = Cap(low[i], most);
                    if (c == ' ') { b = l; if (t == l) f = t; else { c = 0x2580; f = t; } }
                    else if (c == 0x2580) b = l; else if (c == 0x2584) b = t;
                    else b = Cap(((t >> 16 & 255) + (l >> 16 & 255)) / 2 << 16 | ((t >> 8 & 255) + (l >> 8 & 255)) / 2 << 8 | ((t & 255) + (l & 255)) / 2, 40);
                } else if (c == ' ') f = 0;
                if (sc[i] == c && sf[i] == f && sb[i] == b) continue;
                sc[i] = c; sf[i] = f; sb[i] = b;
                if (at != x - 1 || x == 0) o.Append("\x1b[").Append(y + 1).Append(';').Append(x + 1).Append('H');
                if (b != bg) { Ink(o, b, true); bg = b; }
                if (f != fg && c != ' ') { Ink(o, f, false); fg = f; }
                if (c < 0x10000) o.Append((char)c); else o.Append(char.ConvertFromUtf32(c)); at = x;
            }
        }
        for (int y = 0; y < p.H; y++) dirty[y] = false;
    }
    static void Ink(StringBuilder o, int c, bool back) {
        if (c < 0) o.Append(back ? "\x1b[49m" : "\x1b[39m");
        else o.Append(back ? "\x1b[48;2;" : "\x1b[38;2;").Append(c >> 16 & 255).Append(';').Append(c >> 8 & 255).Append(';').Append(c & 255).Append('m');
    }
}
'@

$script:Canvas = $false; $script:CanvasFile = ''; $script:CanvasDim = -1
function Set-Canvas($file, $percent) {
    # Shows this picture behind everything from now on, or none. The page still has to be painted again.
    if (-not $file) { if ($script:Canvas) { [KitCanvas]::Off() }; $script:Canvas = $false; $script:CanvasFile = ''; return }
    if (-not ('KitCanvas' -as [type])) { Add-Type -TypeDefinition $CanvasCode -ReferencedAssemblies System.Drawing }
    if ($script:CanvasFile -ne $file) { [KitCanvas]::Load($file, $percent); $script:CanvasFile = $file }
    elseif ($script:CanvasDim -ne $percent) { [KitCanvas]::Dim($percent) }
    $script:CanvasDim = $percent; $script:Canvas = $true
}
