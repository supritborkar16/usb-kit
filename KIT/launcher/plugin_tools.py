"""Helpers for plugins written in Python. Start your script with:

    import os, sys
    sys.path.insert(0, os.environ["KIT_TOOLS"])
    import plugin_tools as kit

Esc anywhere in kit.ask leaves the plugin."""
import os
import re
import shutil
import sys

_all = os.environ.get("KIT_COLOURS", "").split("|") + [""] * 7  # the last three only come from a whole theme
_c = _all[:4]
_c = _c if all(_c) else ["0;210;255", "190;225;240", "0;140;200", "255;176;32"]
COLOURS = {name: f"\x1b[38;2;{rgb}m" for name, rgb in zip(("accent", "text", "dim", "highlight"), _c)}
COLOURS.update({name: f"\x1b[38;2;{own or usual}m" for name, own, usual in zip(("white", "red", "green"), _all[4:7], ("255;255;255", "255;80;80", "60;255;170"))})
DATA = os.environ.get("KIT_DATA") or os.getcwd()  # keep your plugin's own files here
DRIVE = os.environ.get("KIT_DRIVE", "")
KIT = os.environ.get("KIT_DIR", "")

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except AttributeError:
    pass


def _colours_on():
    """PowerShell switches colour codes off in the old console before it starts a program."""
    try:
        import ctypes
        k = ctypes.windll.kernel32
        k.GetStdHandle.restype = ctypes.c_void_p
        h, mode = ctypes.c_void_p(k.GetStdHandle(-11)), ctypes.c_ulong()
        if k.GetConsoleMode(h, ctypes.byref(mode)):
            k.SetConsoleMode(h, mode.value | 4)
    except (ImportError, AttributeError, OSError):
        pass


_colours_on()


def clean(text):
    """File names and text from elsewhere may hold control codes. They never reach the screen."""
    return re.sub(r"[\x00-\x1f\x7f-\x9f]", " ", str(text))


def cut(text, n):
    text = clean(text)
    return text if len(text) <= n else text[: n - 3] + "..."


def width():
    return max(40, min(110, shutil.get_terminal_size((100, 30)).columns - 4))


def say(text="", colour="text"):
    print(f"  {COLOURS[colour]}{clean(text)}{COLOURS['text']}", flush=True)


def title(text):
    black = os.environ.get("KIT_BLACK") or "0"
    print(f"\x1b[{black}m\x1b[2J\x1b[3J\x1b[H\n  {COLOURS['dim']}{chr(0x2500) * 3} {COLOURS['accent']}{clean(text).upper()}     "
          f"{COLOURS['highlight']}Esc{COLOURS['dim']} = back\n\n  {chr(0x2500) * min(60, width())}{COLOURS['text']}\n", flush=True)


def leave():
    """Back to the kit at once. A normal end waits for a key first, so the result can be read."""
    sys.stdout.flush()
    sys.exit(100)


def ask(question):
    print(f"\n  {COLOURS['highlight']}{question}\n  {COLOURS['accent']}> {COLOURS['white']}", end="", flush=True)
    if not sys.stdin.isatty():
        return sys.stdin.readline().strip()
    import msvcrt
    text = ""
    while True:
        ch = msvcrt.getwch()
        if ch == "\x1b":
            print(COLOURS["text"])
            leave()
        if ch == "\x03":
            raise KeyboardInterrupt
        if ch in "\r\n":
            print(COLOURS["text"], flush=True)
            return text.strip()
        if ch in "\x00\xe0":  # an arrow or function key comes as two
            # The letter a-grave has the same code as the first half of an arrow key.
            if ch == "\xe0" and not msvcrt.kbhit():
                text += ch
                print(ch, end="", flush=True)
                continue
            msvcrt.getwch()
            continue
        if ch == "\b":
            if text:
                text = text[:-1]
                print("\b \b", end="", flush=True)
        elif ch >= " ":
            text += ch
            print(ch, end="", flush=True)


def ask_path(question, kind="any"):
    """A file or folder that exists. Dragging one into the window works. kind: any, file or folder."""
    good = {"any": os.path.exists, "file": os.path.isfile, "folder": os.path.isdir}[kind]
    while True:
        path = ask(question).lstrip("&").strip().strip("\"'")
        if path and good(path):
            return os.path.abspath(path)
        if path:
            say(f"I can't find that {'file or folder' if kind == 'any' else kind}: {path}", "red")


def size(n):
    return f"{n / 2**30:.1f} GB" if n >= 2**30 else f"{n / 2**20:.1f} MB" if n >= 2**20 else f"{max(1, n // 1024) if n else 0} KB"
