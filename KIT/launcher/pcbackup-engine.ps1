# The part of PC backup that looks, copies and checks. pcbackup.ps1 loads this file.
# It only reads from the PC: nothing there is changed, moved or deleted. A restore never writes over a file without a choice.
# Every file is copied under a temporary name, read back from the drive, compared by SHA-256, and only then noted in files.tsv.
# So a line in files.tsv means: this file is really there. A run that stopped goes on after the last line.
# Keep this file plain ASCII: PowerShell 5.1 misreads other characters without a BOM.

$PcCode = @'
using System; using System.IO; using System.Text; using System.Threading; using System.Collections.Generic;
using System.ComponentModel; using System.Runtime.InteropServices; using System.Security.Cryptography; using System.Text.RegularExpressions;
using Microsoft.Win32.SafeHandles;

public class KitPcFile { public KitPcRoot Root; public string Rel; public long Size, Time; public uint Attr; }
public class KitPcNote { public string Part, Path, Why, Kind; }      // fail, cloud, secret, again, link
public class KitPcRoot {
    public string Id, Path; public string[] Only, Not; public bool Must, Peek, Strict;      // Strict: also leaves out whatever sounds like a sign-in
    public long Bytes, Count, NeedBytes, NeedFiles, TooBig; public volatile bool Off;      // Off: another ticked row saves these files already
    internal Dictionary<int, bool> In = new Dictionary<int, bool>();
}
public class KitPcPart {
    public string Id, Name; public List<KitPcRoot> Roots = new List<KitPcRoot>();
    public List<KitPcFile> Files = new List<KitPcFile>(); public List<KitPcFile> Empty = new List<KitPcFile>(); public List<KitPcNote> Notes = new List<KitPcNote>();
    public long Bytes, Count, NeedBytes, NeedFiles, TooBig; public volatile bool Done, Planned, Cancel; public string Error;
    public long GoBytes, GoCount; public string Inside; public readonly int No = Interlocked.Increment(ref Last); static int Last;
    HashSet<string> names; internal bool Has(string path) {
        if (names == null) { HashSet<string> n = new HashSet<string>(StringComparer.OrdinalIgnoreCase); foreach (KitPcFile f in Files) n.Add(f.Root.Path.TrimEnd('\\') + "\\" + f.Rel); names = n; }
        return names.Contains(path); }
}
public class KitPcItem { public int Line; public string Root, Rel, Sha, Target, Why; public long Size, Time; public uint Attr; public bool Folder; public int State; public char Choice = 'S'; }
public class KitPcError : Exception { public int Code; public bool There; public KitPcError(int c, bool there) : base("" + c) { Code = c; There = there; } }
public class KitPcSay : Exception { public bool Again; public string Kind = "fail"; public KitPcSay(string s, bool again) : base(s) { Again = again; } }
public class KitPcHalt : Exception { }

public class KitPcRun {
    public volatile bool Stop, Finished; public string State = "running", Error, Now = "", PartNow = ""; public int PartNo;
    public long Bytes, Files, Total, TotalFiles, Copied, CopiedBytes, Old, Same, Both, Replaced, Left; public List<KitPcNote> Notes = new List<KitPcNote>();
    internal byte[] Buf = new byte[1 << 20];
}

public static class KitPc {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Find {
        public uint Attr; public uint CL, CH, AL, AH, WL, WH; public uint SizeH, SizeL, Tag, R1;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string Alt; }
    [StructLayout(LayoutKind.Sequential)] struct Info { public uint Attr, CL, CH, AL, AH, WL, WH, SizeH, SizeL;
        public long Size { get { return ((long)SizeH << 32) | SizeL; } } public long Time { get { return ((long)WH << 32) | WL; } } public long Made { get { return ((long)CH << 32) | CL; } } }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr FindFirstFileExW(string p, int level, out Find d, int op, IntPtr f, int flags);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool FindNextFileW(IntPtr h, out Find d);
    [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern SafeFileHandle CreateFileW(string p, uint access, uint share, IntPtr s, uint how, uint flags, IntPtr t);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetFileAttributesExW(string p, int level, out Info d);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool SetFileAttributesW(string p, uint a);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool MoveFileExW(string a, string b, uint f);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool DeleteFileW(string p);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateDirectoryW(string p, IntPtr s);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetDiskFreeSpaceExW(string p, out ulong mine, out ulong total, out ulong free);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetVolumePathNameW(string p, StringBuilder r, int n);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool GetVolumeInformationW(string p, StringBuilder n, int nn, out uint serial, out uint max, out uint flags, StringBuilder fs, int nf);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetFileTime(SafeFileHandle h, ref long made, IntPtr used, ref long wrote);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool ReadFile(SafeFileHandle h, IntPtr buf, int n, out int got, IntPtr o);
    [DllImport("kernel32.dll")] static extern IntPtr VirtualAlloc(IntPtr a, IntPtr n, uint t, uint p);
    [DllImport("kernel32.dll")] static extern bool VirtualFree(IntPtr a, IntPtr n, uint t);
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint f);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHGetKnownFolderPath([MarshalAs(UnmanagedType.LPStruct)] Guid id, uint f, IntPtr t, out IntPtr p);

    // ---------------------------------------------------------------- small helpers
    const uint CLOUD = 0x1000 | 0x40000 | 0x400000;      // offline, or opening it makes Windows download it
    static string Long(string p) { return p.StartsWith("\\\\?\\") ? p : p.StartsWith("\\\\") ? "\\\\?\\UNC\\" + p.Substring(2) : "\\\\?\\" + p; }      // no 260 character limit
    static string Join(string a, string b) { return b.Length == 0 ? a : a.EndsWith("\\") ? a + b : a + "\\" + b; }
    static bool Get(string p, out Info i) { return GetFileAttributesExW(Long(p), 0, out i); }
    public static bool Exists(string p) { Info i; return Get(p, out i); }
    public static string KnownFolder(string id) { IntPtr p; if (SHGetKnownFolderPath(new Guid(id), 0x4000, IntPtr.Zero, out p) != 0) return null; try { return Marshal.PtrToStringUni(p); } finally { Marshal.FreeCoTaskMem(p); } }
    public static string Volume(string p) { StringBuilder s = new StringBuilder(1000); return GetVolumePathNameW(p, s, 1000) ? s.ToString() : ""; }
    public static string Format(string p) { StringBuilder s = new StringBuilder(100); uint a, b, c; return GetVolumeInformationW(Volume(p), null, 0, out a, out b, out c, s, 100) ? s.ToString() : ""; }
    public static long Size(string p) { ulong a, b, c; return GetDiskFreeSpaceExW(Volume(p), out a, out b, out c) ? (long)b : -1; }
    public static long Free(string p) { ulong a, b, c; return GetDiskFreeSpaceExW(Volume(p), out a, out b, out c) ? (long)a : -1; }
    static void MakeDir(string p, bool there) {
        Info i; if (Get(p, out i)) { if ((i.Attr & 16) != 0) return; throw new KitPcSay("a file has the name of the folder it belongs in", false); }
        int at = p.TrimEnd('\\').LastIndexOf('\\'); if (at > 2 && !(p.StartsWith("\\\\") && p.IndexOf('\\', 2) == at)) MakeDir(p.Substring(0, at), there);
        if (!CreateDirectoryW(Long(p), IntPtr.Zero)) { int e = Marshal.GetLastWin32Error(); if (e != 183) throw new KitPcError(e, there); }
    }
    static string Plain(KitPcError x) {
        switch (x.Code) {
            case 32: case 33: return x.There ? "the file there is open in another program" : "open in another program: close that program and run this again";
            case 5: return x.There ? "Windows does not allow writing it there" : "Windows does not allow reading it";
            case 2: case 3: return x.There ? "the folder for it could not be found" : "it was gone when its turn came";
            case 39: case 112: return "no room left on that drive";
            case 123: return "that drive does not allow this name";
            case 206: return "the name is too long for that drive";
            case 223: return "bigger than 4 GB, and that drive (FAT32) cannot hold such files";
            case 23: case 1117: case 1127: return "the disk could not be read or written there: it may be failing";
            case 225: case 226: return "the virus scanner blocked it";
            case 80: case 183: return "a file with that name appeared in the meantime";
            default: return (x.Code >= 350 && x.Code <= 405) ? "OneDrive did not hand it over" : new Win32Exception(x.Code).Message;
        }
    }
    static string Hex(byte[] b) { StringBuilder s = new StringBuilder(64); foreach (byte x in b) s.Append(x.ToString("x2")); return s.ToString(); }

    // ---------------------------------------------------------------- what is left out
    static readonly HashSet<string> Again = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "node_modules", "__pycache__", ".cache", ".npm", ".nuget", ".gradle", ".tox", ".mypy_cache", ".pytest_cache", ".ruff_cache", ".next", ".nuxt", ".parcel-cache", ".turbo", "$RECYCLE.BIN", "System Volume Information" };
    static readonly HashSet<string> AppCache = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { "Temp", "Cache", "Caches", "Code Cache", "GPUCache", "CachedData", "INetCache", "ShaderCache", "D3DSCache", "CrashDumps",
        "DawnGraphiteCache", "DawnWebGPUCache", "GrShaderCache", "GraphiteDawnCache", "GPUPersistentCache", "CacheStorage", "Crashpad", "Crash Reports", "component_crx_cache" };
    static readonly Regex SignIn = new Regex("token|credential|session|oauth|secret|passw|passkey|auth|vault|login|cookie|wallet|private|leveldb|^(local storage|indexeddb|network|partitions|webstorage|tdata)$|\\.(key|pem|kdbx?)$", RegexOptions.IgnoreCase);
    static readonly HashSet<string> SecretDir = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { ".gnupg", ".aws", ".azure" };
    static readonly HashSet<string> SecretFile = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { ".credentials.json", ".claude.json", "auth.json", "oauth_creds.json", ".git-credentials", ".netrc", "_netrc", ".npmrc", ".pypirc", ".env",
        "login data", "login data for account", "cookies", "cookies-journal", "web data", "key3.db", "key4.db", "logins.json", "logins-backup.json", "signons.sqlite", "cookies.sqlite", "cookies.sqlite-wal", "sessionstore.jsonlz4", "credentials.db", "access_tokens.db", "hosts.yml" };
    static readonly Regex Token = new Regex("extraheader|://[^/\\s:@\"]+:[^@/\\s\"]+@|gh[pousr]_\\w{20}|github_pat_\\w{20}|\\bsk-[\\w-]{20}|AKIA[0-9A-Z]{16}|xox[abpr]-|PRIVATE KEY|(password|passwd|secret|token|api_?key)[\"']?\\s*[:=]\\s*[\"']?[^\\s\"'$<{]{8}", RegexOptions.IgnoreCase);
    static string Head(string p, int n) {
        try { using (SafeFileHandle h = CreateFileW(Long(p), 0x80000000, 7, IntPtr.Zero, 3, 0x100000, IntPtr.Zero)) { if (h.IsInvalid) return ""; using (FileStream f = new FileStream(h, FileAccess.Read, 1)) { byte[] b = new byte[n]; int k = 0, g; while (k < n && (g = f.Read(b, k, n - k)) > 0) k += g; return Encoding.UTF8.GetString(b, 0, k); } } } catch (IOException) { return ""; }
    }
    static string Secret(KitPcRoot r, string full, string name, long size, uint attr) {
        string n = name.ToLowerInvariant(), dir = Path.GetDirectoryName(full).ToLowerInvariant();
        if (n == "hosts.yml" ? dir.EndsWith("github cli") || dir.EndsWith("\\gh") : SecretFile.Contains(n)) return n == ".env" ? "keys and passwords of a project" : "a saved sign-in or password";
        if (n.StartsWith("opencode.db") || (n == "config.json" && dir.EndsWith("\\.docker")) || (n == "config" && dir.EndsWith("\\.kube"))) return "a saved sign-in or password";
        if (n.StartsWith(".env.") && !Regex.IsMatch(n, "example|sample|template|dist$")) return "keys and passwords of a project";
        if (n.EndsWith(".ppk") || n.EndsWith(".pfx") || n.EndsWith(".p12")) return "a private key";
        if (r.Strict && SignIn.IsMatch(n)) return "sounds like a saved sign-in";
        if ((attr & CLOUD) != 0) return null;
        bool git = dir.Contains("\\.git\\") || dir.EndsWith("\\.git");
        if (git) return n == "config" && Token.IsMatch(Head(full, 65536)) ? "a password is written in it" : null;
        string ext = Path.GetExtension(n);
        if (size > 0 && size <= 65536 && (ext == "" || ext == ".pem" || ext == ".key" || dir.EndsWith("\\.ssh"))) { string h = Head(full, 300); if (h.Contains("PRIVATE KEY") || h.Contains("PuTTY-User-Key-File")) return "a private key"; }
        if (r.Peek && size < 4000000 && Token.IsMatch(Head(full, (int)size))) return "a password or key seems to be written in it";
        return null;
    }

    public static string WhyNot(string p) {      // why this file is never saved, or nothing
        Info i; if (!Get(p, out i)) return "it is not there any more"; if ((i.Attr & 16) != 0) return null;
        string w = Secret(new KitPcRoot(), p, Path.GetFileName(p), i.Size, i.Attr); return w ?? ((i.Attr & CLOUD) != 0 ? "it is only online (OneDrive), not on this PC" : null);
    }

    // ---------------------------------------------------------------- looking
    static readonly object Gate = new object();
    static string listFile; static DateTime listTime; static Dictionary<string, KitPcItem> listOld;
    public static void StartScan(KitPcPart part, string[] avoid, string backup, bool fat) {      // one at a time. With a backup it also counts what is new since then.
        Thread t = new Thread(delegate() { lock (Gate) {
            if (!part.Cancel) try { Scan(part, avoid); } catch (Exception x) { part.Error = x.Message; }
            part.Done = true; if (part.Cancel) return;
            try {
                string f = Path.Combine(backup, "files.tsv"); DateTime when = File.GetLastWriteTimeUtc(f);
                if (listFile != f || listTime != when) { listOld = Load(f); listFile = f; listTime = when; }
                PlanOne(part, listOld, backup, fat);
            } catch (Exception) { }
        } });
        t.IsBackground = true; t.Start();
    }
    static bool Wanted(string name, string[] only) { foreach (string o in only) if (o.StartsWith("*") ? name.EndsWith(o.Substring(1), StringComparison.OrdinalIgnoreCase) : o.EndsWith("*") ? name.StartsWith(o.Substring(0, o.Length - 1), StringComparison.OrdinalIgnoreCase) : name.Equals(o, StringComparison.OrdinalIgnoreCase)) return true; return false; }
    static void Note(KitPcPart p, string path, string why, string kind) { p.Notes.Add(new KitPcNote { Part = p.Name, Path = path, Why = why, Kind = kind }); }
    public static void Scan(KitPcPart part, string[] avoid) {
        foreach (KitPcRoot r in part.Roots) {
            Stack<string> todo = new Stack<string>(); todo.Push("");
            while (todo.Count > 0) {
                if (part.Cancel) return;
                string rel = todo.Pop(), dir = Join(r.Path, rel); Find d; int err;
                List<Find> list = new List<Find>();
                IntPtr h = FindFirstFileExW(Long(Join(dir, "*")), 1, out d, 0, IntPtr.Zero, 2);
                if (h == (IntPtr)(-1)) {
                    err = Marshal.GetLastWin32Error();
                    if (err == 2 && Exists(dir)) continue;      // the top of an empty drive
                    if (rel != "" || r.Must || err != 3 && err != 2) Note(part, dir, err == 3 || err == 2 ? "this folder was not found" : "folder: " + Plain(new KitPcError(err, false)), "fail");
                    continue;
                }
                try { do { if (d.Name != "." && d.Name != "..") list.Add(d); } while (FindNextFileW(h, out d)); err = Marshal.GetLastWin32Error(); } finally { FindClose(h); }
                if (err != 18) Note(part, dir, "folder: only partly read. " + Plain(new KitPcError(err, false)), "fail");
                if (r.Only == null) {      // files that say what this folder is
                    string skip = null, kind = null;
                    foreach (Find f in list) if ((f.Attr & 16) == 0) {
                        if (f.Name.Equals("pyvenv.cfg", StringComparison.OrdinalIgnoreCase) || f.Name == "CACHEDIR.TAG") { skip = "can be made or downloaded again"; kind = "again"; }
                        if (f.Name.Equals("key4.db", StringComparison.OrdinalIgnoreCase) || f.Name.Equals("Local State", StringComparison.OrdinalIgnoreCase)) { skip = "the folder of a browser or app, with its sign-ins"; kind = "secret"; }
                    }
                    if (skip != null) { Note(part, dir, skip, kind); continue; }
                }
                bool any = false, app = dir.IndexOf("\\AppData\\", StringComparison.OrdinalIgnoreCase) >= 0 || dir.EndsWith("\\AppData", StringComparison.OrdinalIgnoreCase);
                foreach (Find f in list) {
                    string name = f.Name, full = Join(dir, name), sub = Join(rel, name); if (rel == "") sub = name; bool folder = (f.Attr & 16) != 0;
                    if (rel == "" && r.Not != null && Wanted(name, r.Not)) continue;
                    if (r.Only != null && (folder || !Wanted(name, r.Only))) continue;
                    bool own = false; foreach (string a in avoid) if (full.Equals(a, StringComparison.OrdinalIgnoreCase)) own = true;
                    if (own) { Note(part, full, "the backups themselves", "again"); continue; }
                    if ((f.Attr & 0x400) != 0 && (f.Tag == 0xA000000C || f.Tag == 0xA0000003)) { if ((f.Attr & 6) != 6) Note(part, full, "only a link to another place", "link"); continue; }
                    any = true;
                    if (folder) {
                        if (Again.Contains(name) || app && AppCache.Contains(name)) Note(part, full, "can be made or downloaded again", "again");
                        else if (SecretDir.Contains(name) || r.Strict && SignIn.IsMatch(name) || app && dir.EndsWith("\\Microsoft", StringComparison.OrdinalIgnoreCase) && Regex.IsMatch(name, "^(Protect|Credentials|Vault)$", RegexOptions.IgnoreCase)) Note(part, full, "saved keys or passwords", "secret");
                        else todo.Push(sub);
                        continue;
                    }
                    long size = ((long)f.SizeH << 32) | f.SizeL;
                    if (name.Equals("desktop.ini", StringComparison.OrdinalIgnoreCase) || name.Equals("Thumbs.db", StringComparison.OrdinalIgnoreCase) || name.StartsWith("~$") || rel == "" && name.StartsWith("ntuser.", StringComparison.OrdinalIgnoreCase)) continue;
                    string why = Secret(r, full, name, size, f.Attr);
                    if (why != null) { Note(part, full, why, "secret"); continue; }
                    if ((f.Attr & CLOUD) != 0) { Note(part, full, "only online (OneDrive), not on this PC", "cloud"); continue; }
                    part.Files.Add(new KitPcFile { Root = r, Rel = sub, Size = size, Time = ((long)f.WH << 32) | f.WL, Attr = f.Attr }); part.Bytes += size; part.Count++; r.Bytes += size; r.Count++;
                }
                if (!any && rel != "" && r.Only == null) part.Empty.Add(new KitPcFile { Root = r, Rel = rel });
            }
        }
    }

    // ---------------------------------------------------------------- files.tsv, one line for each file that is safely there
    static bool Good(string rel) { if (rel.Length == 0 || rel.IndexOfAny(new char[] { ':', '/', '\0' }) >= 0) return false; foreach (string s in rel.Split('\\')) if (s == "" || s == "." || s == "..") return false; return true; }
    static string Key(string root, string rel) { return (root + "\\" + rel).ToUpperInvariant(); }
    public static Dictionary<string, KitPcItem> Load(string file) {
        Dictionary<string, KitPcItem> all = new Dictionary<string, KitPcItem>(); if (!File.Exists(file)) return all;
        using (StreamReader r = new StreamReader(new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite), new UTF8Encoding(false))) {
            string l; int n = 0; while ((l = r.ReadLine()) != null) {
                string[] f = l.Split('\t'); KitPcItem i = new KitPcItem { Line = n++ };      // a line that is not whole is no proof, so it does not count
                if (f.Length == 3 && f[0] == "D" && Good(f[1]) && Good(f[2])) { i.Root = f[1]; i.Rel = f[2]; i.Folder = true; }
                else if (f.Length == 7 && f[0] == "S" && f[6].Length == 64 && Good(f[1]) && Good(f[2]) && long.TryParse(f[3], out i.Size) && long.TryParse(f[4], out i.Time) && uint.TryParse(f[5], out i.Attr)) { i.Root = f[1]; i.Rel = f[2]; i.Sha = f[6]; }
                else continue;
                all[Key(i.Root, i.Rel)] = i;
            }
        }
        return all;
    }
    static string Place(string backup, string root, string rel) { return Join(Join(Join(backup, "files"), root), rel); }
    static bool There(string backup, KitPcItem i) { Info a; return Get(Place(backup, i.Root, i.Rel), out a) && (a.Attr & 16) == 0 && a.Size == i.Size; }
    static bool Kept(Dictionary<string, KitPcItem> old, string backup, KitPcFile f) { KitPcItem i; return old.TryGetValue(Key(f.Root.Id, f.Rel), out i) && !i.Folder && i.Size == f.Size && i.Time == f.Time && There(backup, i); }
    public static void Plan(KitPcPart[] parts, string backup, bool fat) {      // what still has to be copied
        Dictionary<string, KitPcItem> old = Load(Path.Combine(backup, "files.tsv"));
        foreach (KitPcPart p in parts) PlanOne(p, old, backup, fat);
        Cover(parts, null);
    }
    static void PlanOne(KitPcPart p, Dictionary<string, KitPcItem> old, string backup, bool fat) {
        foreach (KitPcRoot r in p.Roots) r.NeedBytes = r.NeedFiles = r.TooBig = 0;
        foreach (KitPcFile f in p.Files) { if (p.Cancel) return; KitPcRoot r = f.Root; if (fat && f.Size > 4294967295L) { r.TooBig++; continue; } if (Kept(old, backup, f)) continue; r.NeedFiles++; r.NeedBytes += (f.Size + 65535) / 65536 * 65536; }
        p.Planned = true;
    }
    static string Dir(string p) { return p.TrimEnd('\\') + "\\"; }
    static bool Covers(KitPcPart big, KitPcPart p, KitPcRoot r) {
        // True when every file of this folder is also saved by a wider folder of another part.
        string at = Dir(r.Path); bool wide = false;
        foreach (KitPcRoot b in big.Roots) if (b.Only == null && at.StartsWith(Dir(b.Path), StringComparison.OrdinalIgnoreCase) && (at.Length > Dir(b.Path).Length || r.Only != null)) wide = true;
        if (!wide || !big.Done || !p.Done) return false;
        bool yes; if (r.In.TryGetValue(big.No, out yes)) return yes;
        yes = r.Count > 0; if (yes) foreach (KitPcFile f in p.Files) if (f.Root == r && !big.Has(at + f.Rel)) { yes = false; break; }
        r.In[big.No] = yes; return yes;
    }
    public static bool Holds(KitPcPart big, KitPcPart p, KitPcRoot r) { return big != p && Covers(big, p, r); }      // only asks: does the other row have every file of this folder too
    public static void Cover(KitPcPart[] parts, bool[] on) {      // no file is saved twice. Sets what each part really adds. Without "on" it only adds up.
        for (int i = 0; i < parts.Length; i++) {
            KitPcPart p = parts[i]; long gb = 0, gc = 0, nb = 0, nf = 0, tb = 0; string name = null; bool all = p.Roots.Count > 0;
            foreach (KitPcRoot r in p.Roots) {
                bool off = on == null && r.Off; if (on != null && on[i]) for (int k = 0; k < parts.Length && !off; k++) if (k != i && on[k] && Covers(parts[k], p, r)) { off = true; name = parts[k].Name; }
                r.Off = off; if (off) continue; if (r.Count > 0) all = false;
                gb += r.Bytes; gc += r.Count; nb += p.Planned ? r.NeedBytes : r.Bytes; nf += p.Planned ? r.NeedFiles : r.Count; tb += r.TooBig;
            }
            p.GoBytes = gb; p.GoCount = gc; p.NeedBytes = nb; p.NeedFiles = nf; p.TooBig = tb; p.Inside = all ? name : null;
        }
    }

    // ---------------------------------------------------------------- copying one file
    static SafeFileHandle Open(string p, uint access, uint share, uint how, uint flags, bool there) { SafeFileHandle h = CreateFileW(Long(p), access, share, IntPtr.Zero, how, flags, IntPtr.Zero); if (h.IsInvalid) throw new KitPcError(Marshal.GetLastWin32Error(), there); return h; }
    static string Read(KitPcRun run, string p, bool there, bool raw) {
        // raw goes past the memory of Windows, so it really comes from the drive.
        SafeFileHandle h = null; IntPtr mem = VirtualAlloc(IntPtr.Zero, (IntPtr)(1 << 20), 0x3000, 4); if (mem == IntPtr.Zero) throw new OutOfMemoryException();
        try {
            if (raw) { h = CreateFileW(Long(p), 0x80000000, 7, IntPtr.Zero, 3, 0x20000000, IntPtr.Zero); if (h.IsInvalid) h = null; }
            if (h == null) h = Open(p, 0x80000000, 7, 3, 0x8100000, there);
            using (SHA256 sha = SHA256.Create()) {
                byte[] b = new byte[1 << 20]; int got;
                while (true) {
                    if (run != null && run.Stop) throw new KitPcHalt();
                    if (!ReadFile(h, mem, 1 << 20, out got, IntPtr.Zero)) { int e = Marshal.GetLastWin32Error(); if (e == 38) break; throw new KitPcError(e, there); }
                    if (got == 0) break; Marshal.Copy(mem, b, 0, got); sha.TransformBlock(b, 0, got, null, 0);
                }
                sha.TransformFinalBlock(b, 0, 0); return Hex(sha.Hash);
            }
        } finally { if (h != null) h.Dispose(); VirtualFree(mem, IntPtr.Zero, 0x8000); }
    }
    public static string Hash(string p) { return Read(null, p, false, false); }
    static KitPcItem CopyOne(KitPcRun run, string from, string tmp, string to, string want, bool over, uint attr) {
        // want = the SHA-256 it must have. Without over, a file that is already there stops it, even one that appeared a moment ago.
        Info a, z; if (!Get(from, out a)) throw new KitPcError(Marshal.GetLastWin32Error(), false);
        if ((a.Attr & CLOUD) != 0) throw new KitPcSay("only online (OneDrive), not on this PC", false) { Kind = "cloud" };
        long before = run.Bytes, total = 0; string sum; bool done = false;
        try {
            using (SafeFileHandle hi = Open(from, 0x80000000, 7, 3, 0x8100000, false)) using (SafeFileHandle ho = Open(tmp, 0x40000000, 0, 2, 128, true))
            using (FileStream fi = new FileStream(hi, FileAccess.Read, 1)) using (FileStream fo = new FileStream(ho, FileAccess.Write, 1)) using (SHA256 sha = SHA256.Create()) {
                while (true) {
                    if (run.Stop) throw new KitPcHalt();
                    int n; try { n = fi.Read(run.Buf, 0, run.Buf.Length); } catch (IOException x) { throw new KitPcError(x.HResult & 0xffff, false); }
                    if (n == 0) break; sha.TransformBlock(run.Buf, 0, n, null, 0);
                    try { fo.Write(run.Buf, 0, n); } catch (IOException x) { throw new KitPcError(x.HResult & 0xffff, true); }
                    total += n; run.Bytes += n;
                }
                sha.TransformFinalBlock(run.Buf, 0, 0); sum = Hex(sha.Hash);
                long made = a.Made, wrote = a.Time; SetFileTime(ho, ref made, IntPtr.Zero, ref wrote);
                try { fo.Flush(true); } catch (IOException x) { throw new KitPcError(x.HResult & 0xffff, true); }
            }
            if (!Get(from, out z) || z.Size != total || z.Time != a.Time) throw new KitPcSay("it changed while it was being copied", true);
            if (want != null && sum != want) throw new KitPcSay("the copy in the backup is damaged, so it was not used", false);
            if (Read(run, tmp, true, true) != sum) throw new KitPcSay("the copy was not the same as the original: that drive may be failing", true);
            Info t; if (over && Get(to, out t) && (t.Attr & 7) != 0) SetFileAttributesW(Long(to), 128);
            if (!MoveFileExW(Long(tmp), Long(to), over ? 9u : 8u)) throw new KitPcError(Marshal.GetLastWin32Error(), true);
            done = true; if ((attr & 7) != 0) SetFileAttributesW(Long(to), attr & 0x27);
            return new KitPcItem { Size = total, Time = a.Time, Attr = a.Attr & 0x27, Sha = sum };
        } finally { if (!done) { run.Bytes = before; DeleteFileW(Long(tmp)); } }
    }
    static string Try(KitPcRun run, string from, string tmp, string to, string want, bool over, uint attr, out KitPcItem made, out string kind) {
        made = null; kind = "fail"; string why = "";
        for (int n = 0; n < 2; n++) {
            try { made = CopyOne(run, from, tmp, to, want, over, attr); return null; }
            catch (KitPcSay x) { why = x.Message; kind = x.Kind; if (!x.Again) break; }
            catch (KitPcError x) { why = Plain(x); break; }
            catch (IOException x) { why = x.Message; break; }
        }
        return why;
    }
    public static double[] Measure(string dir) {
        // How fast this drive writes and reads back: bytes in a second, and seconds for each small file. Its test files are removed again.
        MakeDir(dir, true); string p = Join(dir, "~speed.tmp"), q = Join(dir, "~speed2.tmp"); byte[] b = new byte[1 << 20]; new Random().NextBytes(b);
        System.Diagnostics.Stopwatch c = System.Diagnostics.Stopwatch.StartNew(); long n = 0;
        try {
            using (FileStream f = new FileStream(Open(p, 0x40000000, 0, 2, 0x80000080, true), FileAccess.Write, 1)) { while (n < 16 && c.ElapsedMilliseconds < 4000) { f.Write(b, 0, b.Length); n++; } f.Flush(true); }
            Read(null, p, true, true); double speed = n * 1048576.0 / Math.Max(0.001, c.Elapsed.TotalSeconds);
            c.Restart(); int k = 0; for (; k < 20 && c.ElapsedMilliseconds < 3000; k++) { using (FileStream f = new FileStream(Open(q, 0x40000000, 0, 2, 128, true), FileAccess.Write, 1)) { f.Write(b, 0, 4096); f.Flush(true); } Read(null, q, true, true); MoveFileExW(Long(q), Long(p), 9); }
            return new double[] { speed, c.Elapsed.TotalSeconds / k };
        } catch (KitPcError x) { throw new IOException(Plain(x)); } finally { DeleteFileW(Long(p)); DeleteFileW(Long(q)); }
    }

    // ---------------------------------------------------------------- the backup
    static void Start(KitPcRun run, ThreadStart work) {
        Thread t = new Thread(delegate() {
            SetThreadExecutionState(0x80000001);      // the PC does not go to sleep while this runs
            try { work(); if (run.State == "running") run.State = "done"; } catch (KitPcHalt) { run.State = "stopped"; }
            catch (KitPcError x) { run.State = "error"; run.Error = Plain(x); } catch (Exception x) { run.State = "error"; run.Error = x.Message; }
            SetThreadExecutionState(0x80000000); run.Finished = true;
        }); t.IsBackground = true; t.Start();
    }
    static void Bad(KitPcRun run, string part, string path, string why, string kind) { lock (run.Notes) run.Notes.Add(new KitPcNote { Part = part, Path = path, Why = why, Kind = kind }); }
    public static KitPcRun Backup(KitPcPart[] parts, string backup, bool fat, long keepFree) {
        KitPcRun run = new KitPcRun(); foreach (KitPcPart p in parts) foreach (KitPcRoot r in p.Roots) if (!r.Off) { run.Total += r.Bytes; run.TotalFiles += r.Count; }
        Start(run, delegate() {
            string list = Path.Combine(backup, "files.tsv"), tmp = Path.Combine(backup, "~copying.tmp");
            Dictionary<string, KitPcItem> old = Load(list); HashSet<string> seen = new HashSet<string>(), dirs = new HashSet<string>(); Thread.Sleep(1);
            using (FileStream log = new FileStream(list, FileMode.Append, FileAccess.Write, FileShare.Read)) {
                byte[] nl = Encoding.ASCII.GetBytes("\r\n"); log.Write(nl, 0, 2);      // in case the last line was cut off
                int saved = Environment.TickCount;
                try {
                    foreach (KitPcPart p in parts) {
                        run.PartNo++; run.PartNow = p.Name;
                        foreach (KitPcFile f in p.Files) {
                            if (run.Stop) throw new KitPcHalt(); if (f.Root.Off) continue;
                            string from = Join(f.Root.Path, f.Rel), key = Key(f.Root.Id, f.Rel), to = Place(backup, f.Root.Id, f.Rel), kind, why; KitPcItem made; run.Now = from; run.Files++; long start = run.Bytes;
                            if (!seen.Add(key)) { Bad(run, p.Name, from, "another file has the same name, apart from capital letters", "fail"); run.Bytes = start + f.Size; continue; }
                            if (Kept(old, backup, f)) { run.Old++; run.Bytes = start + f.Size; continue; }
                            if (fat && f.Size > 4294967295L) { Bad(run, p.Name, from, "bigger than 4 GB, and that drive (FAT32) cannot hold such files", "fail"); run.Bytes = start + f.Size; continue; }
                            long free = Free(backup);
                            if (free >= 0 && free < f.Size + keepFree) why = "no room left on that drive";
                            else {
                                int at = to.LastIndexOf('\\'); string dir = to.Substring(0, at); kind = "fail"; made = null;
                                try { if (!dirs.Contains(dir)) { MakeDir(dir, true); dirs.Add(dir); } why = Try(run, from, tmp, to, null, true, 0, out made, out kind); }
                                catch (KitPcError x) { why = Plain(x); } catch (KitPcSay x) { why = x.Message; }
                                if (why == null) {
                                    byte[] line = new UTF8Encoding(false).GetBytes("S\t" + f.Root.Id + "\t" + f.Rel + "\t" + made.Size + "\t" + made.Time + "\t" + made.Attr + "\t" + made.Sha + "\r\n");
                                    log.Write(line, 0, line.Length); run.Copied++; run.CopiedBytes += made.Size; run.Bytes = start + f.Size;
                                    if (Environment.TickCount - saved > 1500 || Environment.TickCount < saved) { log.Flush(true); saved = Environment.TickCount; }
                                    continue;
                                }
                                if (kind == "cloud") { Bad(run, p.Name, from, why, kind); run.Bytes = start + f.Size; continue; }
                            }
                            if (!Directory.Exists(backup)) { run.State = "gone"; return; }
                            Bad(run, p.Name, from, why, "fail"); run.Bytes = start + f.Size;
                        }
                        foreach (KitPcFile f in p.Empty) {
                            if (f.Root.Off) continue;
                            try { MakeDir(Place(backup, f.Root.Id, f.Rel), true); byte[] line = new UTF8Encoding(false).GetBytes("D\t" + f.Root.Id + "\t" + f.Rel + "\r\n"); log.Write(line, 0, line.Length); }
                            catch (KitPcError x) { Bad(run, p.Name, Join(f.Root.Path, f.Rel), "empty folder: " + Plain(x), "fail"); } catch (KitPcSay x) { Bad(run, p.Name, Join(f.Root.Path, f.Rel), "empty folder: " + x.Message, "fail"); }
                        }
                    }
                } finally { try { log.Flush(true); } catch (IOException) { if (!Directory.Exists(backup)) run.State = "gone"; else throw; } }
            }
            // The last check: every file that should be there is in the list and has the right size.
            run.PartNow = "Last check"; Dictionary<string, KitPcItem> now = Load(list); HashSet<string> told = new HashSet<string>(); foreach (KitPcNote n in run.Notes) told.Add(n.Path);
            foreach (KitPcPart p in parts) foreach (KitPcFile f in p.Files) { if (f.Root.Off) continue; string from = Join(f.Root.Path, f.Rel); KitPcItem i; run.Now = from; if (run.Stop) throw new KitPcHalt();
                if (!told.Contains(from) && !(now.TryGetValue(Key(f.Root.Id, f.Rel), out i) && There(backup, i))) Bad(run, p.Name, from, "it was copied but is not there now: that drive may be failing", "fail"); }
        });
        return run;
    }

    // ---------------------------------------------------------------- the restore
    // State of an item: 0 not on this PC, 1 the same file is there, 2 a different file is there, 3 cannot be restored (Why)
    public static KitPcRun Compare(KitPcItem[] items, string backup) {
        KitPcRun run = new KitPcRun(); foreach (KitPcItem i in items) { run.Total += i.Size; run.TotalFiles++; }
        Start(run, delegate() {
            foreach (KitPcItem i in items) {
                if (run.Stop) throw new KitPcHalt();
                run.Files++; run.Now = i.Target; Info a; i.Why = null; bool there = Get(i.Target, out a);
                if (i.Folder) i.State = there ? 1 : 0;
                else if (!There(backup, i)) { i.State = 3; i.Why = "it is missing from the backup, or has the wrong size there"; }
                else if (!there) i.State = 0;
                else if ((a.Attr & 16) != 0) { i.State = 3; i.Why = "a folder with that name is there"; }
                else if (a.Size != i.Size) i.State = 2;
                else if ((a.Attr & CLOUD) != 0) i.State = a.Time == i.Time ? 1 : 2;      // reading it would download it
                else { try { i.State = Read(run, i.Target, true, false) == i.Sha ? 1 : 2; } catch (KitPcError) { i.State = 2; } }
                run.Bytes += i.Size;
            }
        });
        return run;
    }
    static string Beside(KitPcItem i) {
        int dot = i.Target.LastIndexOf('.'), cut = i.Target.LastIndexOf('\\'); if (dot <= cut + 1) dot = i.Target.Length;
        for (int n = 1; ; n++) {
            string p = i.Target.Substring(0, dot) + (n == 1 ? " (from backup)" : " (from backup " + n + ")") + i.Target.Substring(dot); Info a;
            if (!Get(p, out a)) return p;
            if ((a.Attr & (16 | CLOUD)) == 0 && a.Size == i.Size) try { if (Hash(p) == i.Sha) return null; } catch (KitPcError) { }      // kept beside it by an earlier run
        }
    }
    public static KitPcRun Restore(KitPcItem[] items, string backup, long keepFree) {
        KitPcRun run = new KitPcRun(); foreach (KitPcItem i in items) { run.Total += i.Size; run.TotalFiles++; }
        Start(run, delegate() {
            foreach (KitPcItem i in items) {
                if (run.Stop) throw new KitPcHalt();
                run.Files++; run.Now = i.Target; run.PartNow = i.Root; long start = run.Bytes;
                try {
                    if (i.Folder) { if (i.State == 0) MakeDir(i.Target, true); continue; }
                    if (i.State == 1) { run.Same++; continue; }
                    if (i.State == 3) { Bad(run, i.Root, i.Target, i.Why, "fail"); continue; }
                    if (i.State == 2 && i.Choice != 'B' && i.Choice != 'R') { run.Left++; Bad(run, i.Root, i.Target, "you chose to keep the file on this PC", "kept"); continue; }
                    string to = i.Target; bool over = i.State == 2 && i.Choice == 'R';
                    if (i.State == 2 && i.Choice == 'B') { to = Beside(i); if (to == null) { run.Same++; continue; } }
                    int at = to.LastIndexOf('\\'); string dir = to.Substring(0, at); MakeDir(dir, true);
                    long free = Free(dir); if (free >= 0 && free < i.Size + keepFree) { Bad(run, i.Root, i.Target, "no room left on that drive", "fail"); continue; }
                    KitPcItem made; string kind, why = Try(run, Place(backup, i.Root, i.Rel), Join(dir, "~kit-restore.tmp"), to, i.Sha, over, i.Attr, out made, out kind);
                    if (why != null) { if (!Directory.Exists(backup)) { run.State = "gone"; return; } Bad(run, i.Root, i.Target, why, "fail"); continue; }
                    run.Copied++; run.CopiedBytes += i.Size; if (over) run.Replaced++; else if (i.State == 2) run.Both++;
                } catch (KitPcError x) { Bad(run, i.Root, i.Target, Plain(x), "fail"); } catch (KitPcSay x) { Bad(run, i.Root, i.Target, x.Message, "fail"); }
                finally { if (!run.Stop) run.Bytes = start + i.Size; }
            }
        });
        return run;
    }

    // ---------------------------------------------------------------- finding files by name
    internal class Entry { public string Name; public uint Attr, Tag; public long Size; public bool Folder { get { return (Attr & 16) != 0; } } public bool Cloud { get { return (Attr & CLOUD) != 0; } } public bool Link { get { return (Attr & 0x400) != 0 && (Tag == 0xA000000C || Tag == 0xA0000003); } } }
    internal static List<Entry> List(string dir) {
        List<Entry> list = new List<Entry>(); Find d; IntPtr h = FindFirstFileExW(Long(Join(dir, "*")), 1, out d, 0, IntPtr.Zero, 2); if (h == (IntPtr)(-1)) return list;
        try { do { if (d.Name != "." && d.Name != "..") list.Add(new Entry { Name = d.Name, Attr = d.Attr, Tag = d.Tag, Size = ((long)d.SizeH << 32) | d.SizeL }); } while (FindNextFileW(h, out d)); } finally { FindClose(h); }
        return list;
    }
    internal static bool Skip(string name) { return Again.Contains(name); }
}

public class KitPcCounts {
    // Counts what is in backups from their own lists, on another thread, so no page has to wait. It only reads files.tsv.
    public volatile bool Done; Dictionary<string, Dictionary<string, long[]>> all = new Dictionary<string, Dictionary<string, long[]>>(StringComparer.OrdinalIgnoreCase);
    public KitPcCounts(string[] dirs) {
        Thread t = new Thread(delegate() {
            foreach (string d in dirs) {
                Dictionary<string, long[]> m = new Dictionary<string, long[]>(StringComparer.OrdinalIgnoreCase);
                try { foreach (KitPcItem i in KitPc.Load(System.IO.Path.Combine(d, "files.tsv")).Values) { if (i.Folder) continue; long[] c; if (!m.TryGetValue(i.Root, out c)) m[i.Root] = c = new long[2]; c[0]++; c[1] += i.Size; } } catch (Exception) { }
                lock (all) all[d] = m;
            }
            Done = true;
        }); t.IsBackground = true; t.Start();
    }
    public bool Has(string dir) { lock (all) return all.ContainsKey(dir); }
    public long[] Of(string dir, string root) { lock (all) { Dictionary<string, long[]> m; long[] c; return all.TryGetValue(dir, out m) && m.TryGetValue(root, out c) ? c : new long[2]; } }
    public long[] Sum(string dir) { long[] n = new long[2]; lock (all) { Dictionary<string, long[]> m; if (all.TryGetValue(dir, out m)) foreach (long[] c in m.Values) { n[0] += c[0]; n[1] += c[1]; } } return n; }
}
public class KitPcNode {
    public KitPcNode Up; public string Name; public long Size; public bool Folder;
    public string Path { get { if (Up == null) return Name; StringBuilder s = new StringBuilder(Name); for (KitPcNode n = Up; n != null; n = n.Up) { if (!n.Name.EndsWith("\\")) s.Insert(0, '\\'); s.Insert(0, n.Name); } return s.ToString(); } }
}
public class KitPcSearch {
    // Two threads: one reads the names on this PC once, the other compares them with what is typed. Nothing is opened.
    // hits: names that start with what was typed, names that have it, and names with only the separate words.
    List<KitPcNode> all = new List<KitPcNode>(); List<KitPcNode>[] hits = new List<KitPcNode>[] { new List<KitPcNode>(), new List<KitPcNode>(), new List<KitPcNode>() }; int count; string[] words = new string[0]; string text = ""; int at, turn; bool path;
    volatile bool quit; public volatile bool Pause, Done; public volatile int Read; public DateTime Born = DateTime.Now; public const int Max = 1000;
    public KitPcSearch(string[] roots, string[] not, string[] last) {
        HashSet<string> no = new HashSet<string>(not, StringComparer.OrdinalIgnoreCase), late = new HashSet<string>(last, StringComparer.OrdinalIgnoreCase);
        Thread w = new Thread(delegate() { try { Walk(roots, no, late); } catch (Exception) { } Done = true; }) { IsBackground = true, Priority = ThreadPriority.BelowNormal }; w.Start();
        Thread m = new Thread(Match) { IsBackground = true }; m.Start();
    }
    public void Quit() { quit = true; }
    public void Ask(string s) { lock (hits) { text = s.Trim(); path = text.IndexOf('\\') >= 0; words = path ? new string[] { text } : text.Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries); foreach (List<KitPcNode> h in hits) h.Clear(); count = 0; at = 0; turn++; } Pause = false; }
    public KitPcNode[] Hits() { lock (hits) { List<KitPcNode> l = new List<KitPcNode>(count); foreach (List<KitPcNode> h in hits) l.AddRange(h); return l.ToArray(); } }
    public bool Busy { get { if (Pause || quit) return false; int n; lock (all) n = all.Count; lock (hits) return words.Length > 0 && count < Max && (!Done || at < n); } }
    void Walk(string[] roots, HashSet<string> no, HashSet<string> late) {
        Queue<KitPcNode> now = new Queue<KitPcNode>(), later = new Queue<KitPcNode>(); HashSet<string> seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (string r in roots) (now.Count == 0 ? now : later).Enqueue(new KitPcNode { Name = r, Folder = true });
        while (now.Count + later.Count > 0) {
            while (Pause && !quit) Thread.Sleep(40); if (quit) return;
            KitPcNode d = now.Count > 0 ? now.Dequeue() : later.Dequeue(); string dir = d.Path; if (!seen.Add(dir)) continue;
            List<KitPcNode> add = new List<KitPcNode>(); long sum = 0;
            foreach (KitPc.Entry e in KitPc.List(dir)) {
                if (e.Link || KitPc.Skip(e.Name)) continue; string full = dir.TrimEnd('\\') + "\\" + e.Name; if (no.Contains(full)) continue;
                KitPcNode n = new KitPcNode { Up = d, Name = e.Name, Folder = e.Folder, Size = e.Folder || e.Cloud ? 0 : e.Size }; add.Add(n); sum += n.Size;
                if (e.Folder) (late.Contains(e.Name) || e.Name.StartsWith(".") ? later : now).Enqueue(n);
            }
            for (KitPcNode u = d; u != null && sum > 0; u = u.Up) u.Size += sum;
            lock (all) all.AddRange(add); Read += add.Count;
        }
    }
    void Match() {
        while (!quit) {
            string[] w; int from, t; bool p; string q; lock (hits) { w = words; from = at; t = turn; p = path; q = text; if (count >= Max) w = new string[0]; }
            List<KitPcNode> some = null; if (w.Length > 0 && !Pause) lock (all) if (from < all.Count) some = all.GetRange(from, Math.Min(4000, all.Count - from));
            if (some == null) { Thread.Sleep(25); continue; }
            List<KitPcNode>[] good = new List<KitPcNode>[] { new List<KitPcNode>(), new List<KitPcNode>(), new List<KitPcNode>() }; int n0 = 0;
            foreach (KitPcNode n in some) { string s = p ? n.Path : n.Name; bool ok = true; foreach (string x in w) if (s.IndexOf(x, StringComparison.OrdinalIgnoreCase) < 0) { ok = false; break; } if (!ok) continue; int k = n.Name.IndexOf(q, StringComparison.OrdinalIgnoreCase); good[k == 0 ? 0 : k > 0 ? 1 : 2].Add(n); if (++n0 >= Max) break; }
            lock (hits) if (t == turn) { for (int k = 0; k < 3; k++) hits[k].AddRange(good[k]); count += n0; at = from + some.Count; }
        }
    }
}
public class KitPcMarks {
    // Looks for note folders by the folder their app keeps inside them, such as .obsidian. Names only.
    public volatile bool Done; public List<string> Found = new List<string>();
    public KitPcMarks(string[] roots, string[] marks, int deep) {
        Thread t = new Thread(delegate() { try {
            HashSet<string> m = new HashSet<string>(marks, StringComparer.OrdinalIgnoreCase), seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase); Queue<KeyValuePair<string, int>> todo = new Queue<KeyValuePair<string, int>>();
            foreach (string r in roots) todo.Enqueue(new KeyValuePair<string, int>(r.TrimEnd('\\'), 0));
            while (todo.Count > 0) { KeyValuePair<string, int> d = todo.Dequeue(); if (!seen.Add(d.Key)) continue; List<string> sub = new List<string>(); bool hit = false;
                foreach (KitPc.Entry e in KitPc.List(d.Key)) { if (!e.Folder) continue; if (m.Contains(e.Name)) hit = true; else if (!e.Link && e.Name[0] != '.' && !e.Name.Equals("AppData", StringComparison.OrdinalIgnoreCase) && !KitPc.Skip(e.Name)) sub.Add(d.Key + "\\" + e.Name); }
                if (hit) Found.Add(d.Key); else if (d.Value < deep) foreach (string s in sub) todo.Enqueue(new KeyValuePair<string, int>(s, d.Value + 1)); }
        } catch (Exception) { } Done = true; }); t.IsBackground = true; t.Start();
    }
}
'@

function Start-PcEngine {
    # Built once, the first time it is needed.
    if ('KitPc' -as [type]) { return }
    try { Add-Type -TypeDefinition $PcCode } catch { throw "PC backup cannot start here: this PC does not let the kit build its copy program. $($_.Exception.Message)" }
}
