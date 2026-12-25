# Make your own theme

<img src="../../docs/themes.gif" width="100%" alt="All 17 themes, one after another">

A theme is one folder in `KIT\themes`. You only need a text editor.
Press **5** in the menu to see your themes, try their openings and choose one.

## Five-minute version

1. Copy the `_template` folder and give the copy a new name, for example `my-theme`.
2. Open `core.txt` in Notepad and draw something.
3. Open `theme.json` and change the name, words and colours.
4. Start the kit and press 5. (If the kit was already open, close it and start it again.)

If something is wrong, the menu says what to fix and uses the original look until then.

Only want another picture? Press **A** in the menu: the art library works with every theme, and you do not need a theme for it.

## The files

Only `theme.json` and one core file are needed. Everything else is optional.

| File | What it is | Size | If it is missing |
|---|---|---|---|
| `theme.json` | Name, words, colours | | The folder is not listed |
| `core.txt` | The moving picture on the left | 40 wide, 20 high | You are asked to add one |
| `title.txt` | The big title | 66 wide, 6 high | The name from Settings |
| `opening.txt` | The opening | 120 wide, 29 high | Your core appears line by line |
| `opening.wav` `closing.wav` `move.wav` `launch.wav` | Sounds | | The sounds of the set chosen in Settings |

**Animation:** write several pictures in one file, with a line of just `===` between them:

```
 (o_o)
===
 (-_-)
```

Art is centred for you, and anything too big is cut off. Save as UTF-8. Letters, symbols, box lines and blocks
(`│ ─ ╔ ░ ▒ ▓ █ ▀ ▄`) work well. Emoji take two spaces and push the line out of place, so avoid them.

## theme.json

You can leave out anything you do not want to change.

```json
{
  "name": "My Theme",
  "author": "Your name",
  "about": "One short line for the theme list",
  "header": "MY USB KIT",
  "tagline": "CARRY MY AI ANYWHERE",
  "status": "CORE ONLINE",
  "hello": "All systems online.",
  "goodbye": "Shutting down. Goodbye.",
  "coreMs": 150,
  "openingMs": 260,
  "colors": {
    "accent": "#5CFF7A",
    "text": "#C8F5CF",
    "dim": "#2F8A45",
    "highlight": "#FFD84A",
    "selected": "#0E3F1B",
    "title": ["#B6FF9A", "#1FD45A"],
    "art": ["#D8FFD0", "#22C05A"]
  }
}
```

- `hello` and `goodbye` are spoken when Voice is on. `hello` also needs Greeting to be on in Settings.
- `coreMs` and `openingMs` are how long each picture stays, in thousandths of a second.
- `selected` is the background of the chosen menu line, so keep it dark.
- `title` fades from left to right, `art` from top to bottom.
- Colour (C) on the Themes page repaints any theme in another colour, art included. Drawn art can set `"sparks": true` to
  leave colours far from its main one alone, like Reactor's orange sparks.

**Just want your own name on a built-in theme?** Copy its folder, add a `title.txt`, and change `theme.json`.
Its opening uses your title too. Big letters are easy to make with any "ASCII text generator" website.

## Sharing

Zip the folder and send it. To add someone else's theme, unzip it into `KIT\themes`.
Themes hold pictures, words and sounds only. The kit never runs anything from a theme folder, and it blocks
hidden terminal commands inside art files.

## Drawn themes (for people who code)

<table>
  <tr>
    <td align="center" width="25%"><img src="../../docs/themes/reactor.png" width="100%" alt="The Reactor theme"><br><b>Reactor</b></td>
    <td align="center" width="25%"><img src="../../docs/themes/sigil.png" width="100%" alt="The Sigil theme"><br><b>Sigil</b></td>
    <td align="center" width="25%"><img src="../../docs/themes/prism.png" width="100%" alt="The Prism theme"><br><b>Prism</b></td>
    <td align="center" width="25%"><img src="../../docs/themes/astrolabe.png" width="100%" alt="The Astrolabe theme"><br><b>Astrolabe</b></td>
  </tr>
</table>

Reactor, Sigil, Prism and Astrolabe are drawn by Python and saved as `.gz` files. Their source is in `tools\scenes`.

1. Copy `tools\scenes\sigil.py` to `tools\scenes\my_theme.py`. `core()` returns the colour of one point, and
   `opening()` returns a painter for one frame.
2. Run `python tools\make_art.py my_theme`. It needs Python 3.9 or newer and nothing else.
3. Add a `theme.json` to `KIT\themes\my_theme`.

`python tools\make_art.py my_theme --preview` saves pictures of the result in `tools\preview`.
If a folder has both a `.txt` and a `.gz` version, the `.txt` one is used.

## Whole themes (for people who code)

Ink, Film poster, Metro map and ten others also change the menu and every page. They are PowerShell, not a folder:

1. Add a row to `$Layouts` in `KIT\launcher\layouts.ps1`: name, words, colours and choices.
2. Write the function that draws its menu. `layout-more.ps1` and `layout-print.ps1` have examples. It must fit windows from 76 x 20.
3. Give it an opening: a scene in `opening-scenes.ps1` and a row in `$Openings` in `openings.ps1`. Without one, it opens with a short fade.
