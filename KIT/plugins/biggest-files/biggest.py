"""Lists the biggest files and the kinds that take the most space. It only looks."""
import heapq
import os
import sys
import time

sys.path.insert(0, os.environ["KIT_TOOLS"])
import plugin_tools as kit

kit.title("Biggest files")
kit.say("Reads names and sizes only. Nothing is changed.", "dim")
folder = kit.ask_path(f"Which folder? Drag it here, or type one, such as {kit.DRIVE or 'C:'}\\", "folder")

kinds, top, count, total, closed = {}, [], 0, 0, 0
todo, shown = [folder], 0
while todo:
    try:
        with os.scandir(todo.pop()) as entries:
            for e in entries:
                try:
                    if e.is_symlink() or e.is_junction():
                        continue
                    if e.is_dir(follow_symlinks=False):
                        todo.append(e.path)
                        continue
                    n = e.stat(follow_symlinks=False).st_size
                except OSError:
                    closed += 1
                    continue
                count, total = count + 1, total + n
                ext = os.path.splitext(e.name)[1].lower() or "(no type)"
                kinds[ext] = kinds.get(ext, 0) + n
                (heapq.heappush if len(top) < 15 else heapq.heappushpop)(top, (n, e.path))
    except OSError:
        closed += 1  # a folder this user may not open
    if time.monotonic() - shown > 0.2:
        shown = time.monotonic()
        print(f"\r  Reading... {count} files, {kit.size(total)}\x1b[K", end="", flush=True)
print("\r\x1b[K")

room = kit.width() - 14
for n, path in sorted(top, reverse=True):
    name = os.path.relpath(path, folder)
    kit.say(f"{kit.size(n):>9}   {name if len(name) <= room else '...' + name[3 - room:]}")
kit.say()
best = sorted(kinds.items(), key=lambda k: -k[1])[:6]
kit.say("By kind:  " + "    ".join(f"{k} {kit.size(v)}" for k, v in best), "accent")
kit.say(f"{count} files, {kit.size(total)} in total." + (f" {closed} places could not be read." if closed else ""), "dim")
