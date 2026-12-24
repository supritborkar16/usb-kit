"""Counts words, sentences and pages in a PDF, Word or text file. Reads one file and changes nothing.
The PDF part is small and simple: it handles ordinary documents, and says so when it cannot read one."""
import base64
import collections
import os
import re
import sys
import zipfile
import zlib

sys.path.insert(0, os.environ["KIT_TOOLS"])
import plugin_tools as kit

MOST = 60 * 2**20  # a file made to unpack without end stops here
TEXT = {".txt", ".md", ".csv", ".rtf", ".html", ".htm", ".py", ".js", ".java", ".c", ".cpp", ".tex", ".srt", ".json", ".ps1", ""}
DULL = set("the a an and or but of to in on at for with from by as is are was were be been it its this that these those i you he she we they "
           "his her their our your my not no do does did has have had can could will would there which who what when where how than then so if "
           "into out up down about also more most some such only other over one two all any each may".split())


class Unreadable(Exception):
    pass


# ---------------------------------------------------------------- PDF
def inflate(data):
    d = zlib.decompressobj()
    try:
        return d.decompress(data, MOST)
    except zlib.error:
        return b""


def base64_85(data):
    try:
        return base64.a85decode(re.sub(rb"\s", b"", data.split(b"~>")[0]).removeprefix(b"<~"))
    except ValueError:
        return b""


class Pdf:
    def __init__(self, data):
        if b"%PDF" not in data[:1024]:
            raise Unreadable("This is not a real PDF file.")
        if re.search(rb"/Encrypt\s+\d+\s+\d+\s+R|/Encrypt\s*<<", data):
            raise Unreadable("This PDF is locked or encrypted, so its text cannot be read here.")
        self.objects, self.used = {}, 0
        for m in re.finditer(rb"(?<!\d)(\d+)\s+\d+\s+obj\b(.*?)\bendobj", data, re.S):
            self.objects[int(m[1])] = m[2]
        for body in list(self.objects.values()):
            if re.search(rb"/Type\s*/ObjStm", body[:600]):
                self.unpack(body)

    def unpack(self, body):
        """Newer PDFs keep many small objects together in one compressed one."""
        head, text = self.split(body)
        count, first = re.search(rb"/N\s+(\d+)", head), re.search(rb"/First\s+(\d+)", head)
        if not (text and count and first):
            return
        numbers = [int(x) for x in text[: int(first[1])].split()[: 2 * int(count[1])]]
        places = list(zip(numbers[::2], numbers[1::2]))
        for i, (number, start) in enumerate(places):
            end = places[i + 1][1] if i + 1 < len(places) else len(text)
            self.objects.setdefault(number, text[int(first[1]) + start : int(first[1]) + end])

    def split(self, body):
        """The part between << >> and the unpacked stream after it, if there is one."""
        m = re.search(rb"stream\r?\n", body)
        if not m:
            return body, b""
        head, raw = body[: m.start()], body[m.end() :]
        raw = raw[: raw.rfind(b"endstream")] if b"endstream" in raw else raw
        m = re.search(rb"/Filter\s*(\[.*?\]|/\w+)", head, re.S)
        for kind in re.findall(rb"/(\w+)", m[1]) if m else []:
            # Several kinds of packing can sit on top of each other.
            if kind in (b"FlateDecode", b"Fl"):
                raw = inflate(raw)
            elif kind in (b"ASCII85Decode", b"A85"):
                raw = base64_85(raw)
            elif kind in (b"ASCIIHexDecode", b"AHx"):
                h = re.sub(rb"[^0-9A-Fa-f]", b"", raw.split(b">")[0])
                raw = bytes.fromhex((h + b"0" * (len(h) % 2)).decode())
            else:
                return head, b""  # a picture or a rare kind of packing
            self.used += len(raw)
            if self.used > MOST * 4:
                raise Unreadable("This PDF is too large to read here.")
        return head, raw

    def follow(self, head, key):
        """The value of a key, looked up when it points to another object."""
        m = re.search(rb"/" + key + rb"(?![A-Za-z0-9])\s*(\d+)\s+\d+\s+R", head)
        if m:
            return self.objects.get(int(m[1]), b"")
        m = re.search(rb"/" + key + rb"(?![A-Za-z0-9])\s*(?=<<)", head)
        if not m:
            return b""
        depth, i = 0, m.end()
        while i < len(head) - 1:
            two = head[i : i + 2]
            if two in (b"<<", b">>"):
                depth += 1 if two == b"<<" else -1
                i += 2
                if not depth:
                    break
            else:
                i += 1
        return head[m.end() : i]

    def pages(self):
        """Pages in reading order, from the page tree."""
        root = next((o for o in self.objects.values() if re.search(rb"/Type\s*/Catalog", o[:2000])), b"")
        out, seen = [], set()

        def walk(number, above):
            if number in seen or number not in self.objects or len(seen) > 20000:
                return
            seen.add(number)
            head = self.objects[number]
            fonts = self.follow(head, b"Resources") or above
            kids = re.search(rb"/Kids\s*\[(.*?)\]", head, re.S)
            if kids:
                for k in re.findall(rb"(\d+)\s+\d+\s+R", kids[1]):
                    walk(int(k), fonts)
            elif re.search(rb"/Type\s*/Page(?!s)", head):
                out.append((head, fonts))

        m = re.search(rb"/Pages\s+(\d+)", root)
        if m:
            sys.setrecursionlimit(5000)
            walk(int(m[1]), b"")
        if not out:
            out = [(o, self.follow(o, b"Resources")) for _, o in sorted(self.objects.items()) if re.search(rb"/Type\s*/Page(?!s)", o[:4000])]
        return out

    def text_of(self, page, resources):
        fonts = {}
        for name, number in re.findall(rb"/([^\s/<>\[\]()]+)\s+(\d+)\s+\d+\s+R", self.follow(resources, b"Font")):
            fonts[name] = read_font(self, self.objects.get(int(number), b""))
        m = re.search(rb"/Contents\s*(\[.*?\]|\d+\s+\d+\s+R)", page, re.S)
        numbers = [int(x) for x in re.findall(rb"(\d+)\s+\d+\s+R", m[1])] if m else []
        if len(numbers) == 1 and self.objects.get(numbers[0], b"").strip().startswith(b"["):
            numbers = [int(x) for x in re.findall(rb"(\d+)\s+\d+\s+R", self.objects[numbers[0]])]
        stream = b"\n".join(self.split(self.objects.get(n, b""))[1] for n in numbers)
        return read_stream(stream, fonts)


def read_font(pdf, font):
    """How this font's codes turn into letters: (bytes per letter, table)."""
    wide = b"/Type0" in font or b"/Identity-H" in font
    table = {}
    m = re.search(rb"/ToUnicode\s+(\d+)", font)
    if m:
        cmap = pdf.split(pdf.objects.get(int(m[1]), b""))[1]

        def letters(h):
            return bytes.fromhex(h.decode()).decode("utf-16-be", "ignore") if len(h) % 4 == 0 else ""

        for block in re.findall(rb"beginbfchar(.*?)endbfchar", cmap, re.S):
            for a, b in re.findall(rb"<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>", block):
                table[int(a, 16)] = letters(b)
        for block in re.findall(rb"beginbfrange(.*?)endbfrange", cmap, re.S):
            for a, b, c, d in re.findall(rb"<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*(?:<([0-9A-Fa-f]+)>|\[(.*?)\])", block, re.S):
                lo, hi = int(a, 16), min(int(b, 16), int(a, 16) + 65535)
                if c:
                    start = letters(c)
                    if start:
                        for i in range(lo, hi + 1):
                            if ord(start[-1]) + i - lo < 0x110000:
                                table[i] = start[:-1] + chr(ord(start[-1]) + i - lo)
                else:
                    for i, x in enumerate(re.findall(rb"<([0-9A-Fa-f]+)>", d)):
                        table[lo + i] = letters(x)
        first = re.search(rb"begincodespacerange\s*<([0-9A-Fa-f]+)>", cmap)
        if first:
            wide = len(first[1]) > 2
    return wide, table


TOKEN = re.compile(rb"\((?:\\.|[^\\()]|\((?:\\.|[^\\()])*\))*\)|<[0-9A-Fa-f\s]*>|\[|\]|/[^\s/<>\[\]()]+|[-+]?\d*\.?\d+|[A-Za-z'\"*]+", re.S)
ESCAPE = {b"n": b"\n", b"r": b"\r", b"t": b"\t", b"b": b"", b"f": b"", b"\n": b"", b"\r": b""}


def read_stream(stream, fonts):
    out, font, stack, in_list, size, y = [], (False, {}), [], False, 1.0, None

    def show(raw):
        if raw[:1] == b"(":
            data = re.sub(rb"\\([0-7]{1,3}|.)", lambda m: bytes([int(m[1], 8) & 255]) if m[1][:1].isdigit() and m[1][:1] < b"8" else ESCAPE.get(m[1], m[1]), raw[1:-1], flags=re.S)
        else:
            h = re.sub(rb"\s", b"", raw[1:-1])
            data = bytes.fromhex((h + b"0" * (len(h) % 2)).decode())
        wide, table = font
        if wide:
            codes = [int.from_bytes(data[i : i + 2], "big") for i in range(0, len(data) - 1, 2)]
            out.append("".join(table.get(c, "") for c in codes))
        else:
            out.append("".join(table.get(c) or bytes([c]).decode("cp1252", "ignore") for c in data))

    for m in TOKEN.finditer(stream):
        t = m[0]
        if t[:1] in b"(<":
            stack.append(t)
        elif t == b"[":
            in_list, stack = True, []
        elif t == b"]":
            in_list = False
        elif t[:1] == b"/" or re.fullmatch(rb"[-+]?\d*\.?\d+", t):
            stack.append(t)
        else:
            nums = [float(x) for x in stack if x[:1] not in b"(</"]
            if t == b"Tf" and stack:
                font = next((fonts[x[1:]] for x in stack if x[:1] == b"/" and x[1:] in fonts), (False, {}))
                size = abs(nums[-1]) if nums else 1.0
            elif t in (b"Tj", b"'", b'"', b"TJ"):
                if t in (b"'", b'"'):
                    out.append("\n")
                for x in stack:
                    if x[:1] in b"(<":
                        show(x)
                    elif t == b"TJ" and x[:1] != b"/" and float(x) < -180:
                        out.append(" ")  # a wide gap between letters is a space
            elif t in (b"Td", b"TD") and len(nums) > 1:
                out.append("\n" if abs(nums[1]) > 0.3 * min(size, 1) else " ")
            elif t == b"T*":
                out.append("\n")
            elif t == b"Tm" and len(nums) > 5:
                out.append(" " if y is not None and abs(nums[5] - y) < 1 else "\n")
                y = nums[5]
            elif t == b"ET":
                out.append(" ")
            stack = []
    return "".join(out)


# ---------------------------------------------------------------- the other kinds
def read_docx(path):
    try:
        with zipfile.ZipFile(path) as z:
            info = z.getinfo("word/document.xml")
            if info.file_size > MOST:
                raise Unreadable("This Word file is too large to read here.")
            xml = z.read(info).decode("utf-8", "replace")
    except (KeyError, zipfile.BadZipFile):
        raise Unreadable("Word cannot have made this file, or it has a password.") from None
    xml = re.sub(r"<w:(tab|br|cr)\b[^>]*>", " ", re.sub(r"</w:p>", "\n\n", xml))
    text = re.sub(r"<w:(instrText|delText)\b.*?</w:\1>", "", xml, flags=re.S)
    import html
    return html.unescape(re.sub(r"<[^>]+>", "", text))


def read_plain(path):
    with open(path, "rb") as f:
        data = f.read(MOST)
    for mark, name in ((b"\xef\xbb\xbf", "utf-8-sig"), (b"\xff\xfe", "utf-16"), (b"\xfe\xff", "utf-16")):
        if data.startswith(mark):
            return data.decode(name, "replace")
    if b"\0" in data[:4000]:
        raise Unreadable("This does not look like a text file.")
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        return data.decode("cp1252", "replace")


def read_any(path):
    """The text, and the number of pages for a PDF."""
    ext = os.path.splitext(path)[1].lower()
    if ext == ".pdf":
        if os.path.getsize(path) > 200 * 2**20:
            raise Unreadable("This PDF is over 200 MB, which is too large to read here.")
        with open(path, "rb") as f:
            pdf = Pdf(f.read())
        pages = pdf.pages()
        return "\n\n".join(pdf.text_of(*p) for p in pages), len(pages)
    if ext == ".docx":
        return read_docx(path), None
    if ext not in TEXT:
        raise Unreadable("I can read PDF, Word (.docx) and text files. This is something else.")
    text = read_plain(path)
    if ext in (".html", ".htm"):
        text = re.sub(r"(?is)<(script|style)\b.*?</\1>|<[^>]+>", " ", text)
    return text, None


def count(text):
    words = re.findall(r"[^\W_]+(?:['\u2019-][^\W_]+)*", text)
    sentences = [s for s in re.split(r"(?<=[.!?])[\"'\u201d\u2019)]*\s+|\n\s*\n", text) if re.search(r"\w", s)]
    often = collections.Counter(w.lower() for w in words if len(w) > 2 and w.lower() not in DULL and not w.isdigit())
    return {"words": len(words), "characters": len(re.sub(r"\s+", " ", text).strip()), "sentences": len(sentences),
            "paragraphs": len([p for p in re.split(r"\n\s*\n", text) if re.search(r"\w", p)]), "often": often.most_common(8)}


def main():
    kit.title("PDF and text stats")
    kit.say("For PDF, Word (.docx) and text files. It reads the file and changes nothing.", "dim")
    path = kit.ask_path("Drag a file here and press Enter", "file")
    kit.say()
    try:
        text, pages = read_any(path)
    except Unreadable as why:
        kit.say(str(why), "highlight")
        return
    c = count(text)
    kit.say(kit.cut(os.path.basename(path), kit.width()), "accent")
    if pages is not None:
        kit.say(f"Pages        {pages}")
    if not c["words"]:
        kit.say("No text found. If it is a scan, the pages are pictures of text, and those cannot be counted here." if pages else "There are no words in it.", "highlight")
        return
    kit.say(f"Words        {c['words']:,}{'   (a PDF count can be a little off)' if pages is not None else ''}")
    kit.say(f"Characters   {c['characters']:,} with spaces")
    kit.say(f"Sentences    {c['sentences']:,}, about {c['words'] / max(1, c['sentences']):.0f} words each")
    if pages is None:
        kit.say(f"Paragraphs   {c['paragraphs']:,}")
    minutes = c["words"] / 230
    kit.say(f"To read      {'under a minute' if minutes < 1 else f'about {minutes:.0f} min'}, and about {max(1, round(c['words'] / 130))} min to say out loud")
    if c["often"]:
        kit.say("Used most    " + ", ".join(f"{w} {n}" for w, n in c["often"]))


if __name__ == "__main__":
    main()
