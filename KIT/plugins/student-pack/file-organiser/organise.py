"""Sorts the loose files in one folder into folders by kind or by month.
It shows the plan first, never replaces a file, and writes down every move so it can be undone."""
import datetime
import json
import os
import stat
import sys

sys.path.insert(0, os.environ["KIT_TOOLS"])
import plugin_tools as kit

KINDS = {
    "Pictures": "jpg jpeg png gif bmp webp heic tif tiff svg raw psd",
    "Documents": "pdf doc docx odt rtf txt md epub pages",
    "Slides and sheets": "ppt pptx odp key xls xlsx ods csv tsv",
    "Music": "mp3 wav flac m4a aac ogg wma",
    "Videos": "mp4 mkv mov avi webm wmv m4v",
    "Zip files": "zip rar 7z tar gz iso",
    "Programs": "exe msi msix appx apk jar bat cmd",
    "Code": "py js ts html css java c cpp h cs php rb go rs ps1 sh json xml yml yaml sql ipynb",
}
KIND_OF = {ext: name for name, exts in KINDS.items() for ext in exts.split()}
LEAVE = {"desktop.ini", "thumbs.db", "autorun.inf"}
UNFINISHED = {".crdownload", ".part", ".partial", ".download", ".tmp", ".lnk", ".url"}
LOGS = os.path.join(kit.DATA, "moves")


def why_not(folder):
    """Folders where moving things could break Windows, a program or this kit."""
    here = os.path.normcase(os.path.realpath(folder)).rstrip("\\")
    if len(here) <= 2:
        return "That is a whole drive. Choose a folder on it."
    for name in ("SystemRoot", "ProgramFiles", "ProgramFiles(x86)", "ProgramData", "APPDATA", "LOCALAPPDATA"):
        root = os.environ.get(name)
        if root and (here + "\\").startswith(os.path.normcase(os.path.realpath(root)) + "\\"):
            return "That folder belongs to Windows or to a program."
    if here == os.path.normcase(os.path.realpath(os.path.expanduser("~"))):
        return "That is your whole user folder. Choose one inside it, such as Downloads."
    if kit.KIT and (here + "\\").startswith(os.path.normcase(os.path.realpath(kit.KIT)) + "\\"):
        return "That folder is part of the kit."
    if any(os.path.exists(os.path.join(folder, x)) for x in (".git", "package.json", "pyvenv.cfg")):
        return "That looks like a project. Moving its files would break it."
    return ""


def make_plan(folder, by_month):
    plan, left = [], 0
    with os.scandir(folder) as entries:
        for e in sorted(entries, key=lambda x: x.name.lower()):
            if not e.is_file(follow_symlinks=False):
                continue
            info = e.stat(follow_symlinks=False)
            ext = os.path.splitext(e.name)[1].lower()
            hidden = info.st_file_attributes & (stat.FILE_ATTRIBUTE_HIDDEN | stat.FILE_ATTRIBUTE_SYSTEM)
            if hidden or e.name.lower() in LEAVE or ext in UNFINISHED or e.name.startswith("~$"):
                left += 1
                continue
            to = datetime.date.fromtimestamp(info.st_mtime).strftime("%Y-%m") if by_month else KIND_OF.get(ext[1:], "Other")
            plan.append((e.name, to))
    return plan, left


def free_name(folder, name):
    base, ext = os.path.splitext(name)
    n, new = 2, name
    while os.path.lexists(os.path.join(folder, new)):
        new = f"{base} ({n}){ext}"
        n += 1
    return new


def show_plan(plan, every=False):
    groups = {}
    for name, to in plan:
        groups.setdefault(to, []).append(name)
    for to in sorted(groups):
        names = groups[to]
        kit.say(f"{to}\\  {len(names)} file{'s' if len(names) != 1 else ''}", "accent")
        if every:
            for name in names:
                kit.say(f"    {kit.cut(name, kit.width() - 6)}")
        else:
            kit.say(f"    {kit.cut(', '.join(names[:4]) + (' ...' if len(names) > 4 else ''), kit.width() - 6)}", "dim")


def stick(path):
    """A path on the stick is kept without its drive letter, which changes from PC to PC."""
    return "{drive}" + path[len(kit.DRIVE):] if kit.DRIVE and path.lower().startswith(kit.DRIVE.lower() + "\\") else path


def unstick(path):
    return path.replace("{drive}", kit.DRIVE, 1) if path.startswith("{drive}") else path


def do_plan(folder, plan):
    os.makedirs(LOGS, exist_ok=True)
    log = os.path.join(LOGS, datetime.datetime.now().strftime("%Y%m%d-%H%M%S") + ".jsonl")
    moved, bad = 0, []
    with open(log, "w", encoding="utf-8") as f:
        def note(**what):
            # On the disk before the file moves, so pulling the stick out cannot lose the way back.
            f.write(json.dumps(what, ensure_ascii=False) + "\n")
            f.flush()
            os.fsync(f.fileno())

        note(folder=stick(folder))
        for to in sorted({t for _, t in plan}):
            if not os.path.isdir(os.path.join(folder, to)):
                try:
                    os.mkdir(os.path.join(folder, to))
                    note(made=to)
                except OSError as err:
                    bad.append(f"{to}: {err.strerror}")
        for name, to in plan:
            new = free_name(os.path.join(folder, to), name)
            note(name=name, to=os.path.join(to, new))
            try:
                os.rename(os.path.join(folder, name), os.path.join(folder, to, new))  # on Windows this never replaces a file
                moved += 1
            except OSError as err:
                bad.append(f"{name}: {err.strerror}")
    return moved, bad


def last_log():
    names = sorted(n for n in os.listdir(LOGS) if n.endswith(".jsonl")) if os.path.isdir(LOGS) else []
    return os.path.join(LOGS, names[-1]) if names else None


def read_log(path):
    folder, made, moves = "", [], []
    with open(path, encoding="utf-8") as f:
        for line in f:
            try:
                x = json.loads(line)
            except ValueError:
                continue  # the stick was pulled out in the middle of this line
            if "folder" in x:
                folder = unstick(x["folder"])
            elif "made" in x:
                made.append(x["made"])
            elif "name" in x:
                moves.append((x["name"], x["to"]))
    return folder, made, moves


def undo(path):
    folder, made, moves = read_log(path)
    back, bad = 0, []
    for name, to in reversed(moves):
        now, was = os.path.join(folder, to), os.path.join(folder, name)
        if not os.path.lexists(now):
            if not os.path.lexists(was):
                bad.append(f"{name}: it is not in {os.path.dirname(to)} any more")
            continue
        if os.path.lexists(was):
            bad.append(f"{name}: there is a new file with that name")
            continue
        try:
            os.rename(now, was)
            back += 1
        except OSError as err:
            bad.append(f"{name}: {err.strerror}")
    for d in made:
        try:
            os.rmdir(os.path.join(folder, d))  # only works on an empty folder
        except OSError:
            pass
    os.replace(path, path + (".partly-undone" if bad else ".undone"))
    return folder, back, bad


def show_bad(bad):
    for line in bad[:8]:
        kit.say(f"Left alone  {line}", "highlight")
    if len(bad) > 8:
        kit.say(f"... and {len(bad) - 8} more", "dim")


def main():
    kit.title("File organiser")
    kit.say("Sorts the loose files in one folder. Folders inside it are left alone.")
    kit.say("You see the plan first. Nothing moves until you type yes.", "dim")
    log = last_log()
    if log:
        folder, _, moves = read_log(log)
        kit.say()
        kit.say(f"Last time: {len(moves)} files in {folder}", "accent")
    while True:
        folder = kit.ask(("U = undo last time     or drag" if log else "Drag") + " a folder here and press Enter").lstrip("&").strip().strip("\"'")
        if folder.lower() == "u" and log:
            folder, back, bad = undo(log)
            kit.say()
            kit.say(f"{back} files are back in {folder}", "green")
            show_bad(bad)
            return
        if not os.path.isdir(folder):
            if folder:
                kit.say(f"I can't find that folder: {folder}", "red")
            continue
        folder = os.path.abspath(folder)
        no = why_not(folder)
        if not no:
            break
        kit.say(no, "red")
    by_month = kit.ask("Enter = sort by kind, such as Pictures     2 = sort by month, such as 2026-12") == "2"
    plan, left = make_plan(folder, by_month)
    kit.title("The plan")
    kit.say(folder, "dim")
    kit.say()
    if not plan:
        kit.say("There are no loose files to sort here.")
        return
    show_plan(plan)
    if left:
        kit.say(f"{left} left where they are: shortcuts, hidden files and unfinished downloads.", "dim")
    while True:
        answer = kit.ask(f"Type yes to move {len(plan)} files     A = show every file     Esc = change nothing").lower()
        if answer == "a":
            show_plan(plan, every=True)
        elif answer == "yes":
            break
        else:
            kit.say("Nothing was moved.", "dim")
    moved, bad = do_plan(folder, plan)
    kit.say(f"{moved} files moved. To undo it, open this again and press U.", "green")
    show_bad(bad)


if __name__ == "__main__":
    main()
