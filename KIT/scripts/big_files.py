"""Lists the 15 biggest files in a folder you choose. It only looks; it changes nothing."""
import os

folder = input("Folder to check: ").strip().strip('"')
if not os.path.isdir(folder):
    raise SystemExit(f"I can't find that folder: {folder}")

found = []
for root, _, names in os.walk(folder):
    for name in names:
        path = os.path.join(root, name)
        try:
            found.append((os.path.getsize(path), path))
        except OSError:
            pass  # no permission, or the file has just gone

for size, path in sorted(found, reverse=True)[:15]:
    print(f"{size / 1_048_576:10.1f} MB  {path}")
print(f"\n{len(found)} files checked.")
