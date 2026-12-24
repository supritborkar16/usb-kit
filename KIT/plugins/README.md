# Plugins

A plugin is a small program that adds something to the kit. Open the Toolbox (**T**) and choose **Plugins**, or press
**Ctrl + Space** and type its name.

> **A plugin can do anything you can do on this PC:** read, change, delete and send your files. Turning one on is a choice,
> not protection, and the kit cannot check who really made it. Only turn on plugins from people you trust.

## Using them

- A new plugin is **off**. Its page shows what its maker says it does, what a quick look at the code finds, and **V** opens the code.
  Type `yes` to turn it on.
- If a plugin's files change after that, the kit turns it off and asks again. That also happens when you update it yourself.
- **S** makes a zip file of a plugin or a whole pack, in `KIT\plugins\_shared`. **A** adds one from a zip file. Adding never runs it.
- **X** takes one out. It is kept in `KIT\data\plugins\old`.

There is **no online store**. For now you share plugins by file: send the zip to a friend, who adds it with **A**.

## The ones that come with the kit

All four work without internet. They start off, like any other.

| Plugin | What it does |
|---|---|
| Biggest files | Shows what takes up the space in a folder. Reads only |
| File organiser (Student pack) | Sorts loose files into folders. Shows the plan first, never replaces a file, and can undo the last time |
| Image converter (Student pack) | JPG, PNG, GIF, BMP and TIFF, and smaller sizes. Saves copies, without the place and camera details |
| PDF and text stats (Student pack) | Words, pages and reading time of a PDF, Word or text file |

## Make your own

1. Copy the `_template` folder and give it a new name without `_` in front, for example `my-plugin`.
2. Change `plugin.json` and the script.
3. Open Plugins, look at it and type `yes`. After every change to the files you are asked again.

### plugin.json

| Name | Needed | What it is |
|---|---|---|
| `script` | yes | The file to run: a `.ps1` (PowerShell) or `.py` (Python) file in the same folder |
| `name` | | The name in the list, up to 26 letters |
| `about` | | One line, up to 60 letters |
| `does` | | Up to six short lines that finish the sentence "It ...". Be honest: people decide by these |
| `online` | | `true` if it uses the internet. If the code looks online and this says `false`, the page shows that in red |
| `author`, `version` | | Who made it, and which version |
| `words` | | Other words to find it with Ctrl + Space, with a `\|` between them |

### The script

It runs in the kit's window. These helpers give it the kit's colours, and make Esc go back:

```powershell
. "$env:KIT_TOOLS\plugin-tools.ps1"
Show-Title 'My plugin'
$name = Ask 'What is your name?'
Say "Hello $name" 'green'
```

```python
import os, sys
sys.path.insert(0, os.environ["KIT_TOOLS"])
import plugin_tools as kit

kit.title("My plugin")
kit.say("Hello " + kit.ask("What is your name?"), "green")
```

- PowerShell: `Show-Title`, `Say`, `Ask`, `Ask-Path`. Python: `title`, `say`, `ask`, `ask_path`, `size`, `cut`.
- Keep your own files in `$env:KIT_DATA` (Python: `kit.DATA`), never beside the script: a change there turns the plugin off.
- When the script ends, the kit waits for a key, so people can read the result.
- PowerShell scripts run in Windows PowerShell 5.1. Keep them plain ASCII.
- Python is the small one on the stick. It has no `pip` packages, and it cannot import a second file from your folder
  unless you add `os.environ["KIT_PLUGIN"]` to `sys.path`.

### Packs

A pack is a folder with a `pack.json` and several plugin folders in it. People can add it as one zip file, and still
turn on each plugin by itself.

```json
{ "name": "Student pack", "about": "Tidy files, change pictures, check an essay.", "author": "You" }
```

Folders that start with `_` are not shown. A plugin can hold up to 200 files and 50 MB.
