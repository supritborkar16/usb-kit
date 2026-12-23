"""Renders the drawn themes into KIT/themes. Only needed when changing a drawn theme's look.

    python tools/make_art.py                     every scene
    python tools/make_art.py sigil               one scene
    python tools/make_art.py sigil --preview     no rendering: pictures of the finished theme, in tools/preview

A scene is tools/scenes/<name>.py. It becomes KIT/themes/<name>, which also needs a theme.json.
Themes made of plain text files do not need this script; see KIT/themes/README.md.
"""
import importlib
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))      # the stick's Python does not do this by itself

import artkit                      # noqa: E402

if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.startswith("-")]
    known = sorted(p.stem for p in (HERE / "scenes").glob("*.py"))
    for name in names or known:
        if name not in known:
            sys.exit(f"There is no scene called {name}. Scenes: {', '.join(known)}")
        folder = artkit.THEMES / name
        print(name)
        if "--preview" in sys.argv:
            out = HERE / "preview"
            out.mkdir(exist_ok=True)
            artkit.preview(folder / "opening.gz", out / f"{name}-opening.png", range(4, 125, 8), 4)
            artkit.preview(folder / "core.gz", out / f"{name}-core.png", (0, 20, 40), 3)
            print(f"  {out}")
            continue
        scene = importlib.import_module("scenes." + name)
        if hasattr(scene, "build"):
            scene.build(folder)
        else:
            artkit.build(name, folder)
