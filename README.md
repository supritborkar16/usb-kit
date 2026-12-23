# USB Kit

**Carry your AI, browser, passwords and scripts on one USB stick.**

Plug it into a Windows PC, double-click `Start.bat`, and an animated terminal menu opens. The apps run
from the stick, so there is nothing to install on the PC.

![Four moments from the startup animation: the star field, the ignition, the core, and the USB KIT title](docs/startup.png)

## What is in the menu

| Key | Option | What it does |
|---|---|---|
| 1 | Claude Code | Opens AI in a folder you choose: scan it, find a file, or explain one |
| 2 | Browser | Firefox Portable with your own profile |
| 3 | Vault | KeePassXC password vault |
| 4 | Python | Runs your scripts, or opens a Python prompt |
| 5 / 6 | Ideas | Saves an idea with the date and time / searches old ones |
| 7 | System check | Shows what is installed and what stays on the PC |
| 8 | Settings | Stay signed in, animations, sound, voice |
| 0 | Shut down | Closes the menu |

## What you need

- Windows 10 or 11, 64-bit
- A USB stick with at least 2 GB free. A fast USB 3 stick helps a lot
- Internet for the setup, and whenever you use Claude Code
- A Claude account that includes Claude Code, only if you want option 1

## Set it up

1. **Get the files.** On this page, click **Code > Download ZIP** and extract it. Or use Git:

   ```
   git clone https://github.com/supritborkar16/usb-kit.git
   ```

2. **Copy them to the stick.** `Start.bat` and the `KIT` folder must sit next to each other:

   ```
   E:\
   |-- Start.bat
   `-- KIT\
   ```

3. **Download the apps.** Run `KIT\Setup.bat` on the stick. It downloads about 400 MB: Claude Code, KeePassXC
   and Python from their official sources. Each file is checked against its published SHA-256.
4. **Add Firefox (optional).** Setup opens the PortableApps.com page and shows the folder to install into. You click
   Download yourself, because that site does not allow scripts to do it.
5. **Start it.** Double-click `Start.bat`.
6. **Sign in and make a vault.** Press 1 to sign in to Claude. Press 3 to create a vault, and save it as
   `KIT\data\vault\vault.kdbx`.

If Windows shows a blue "protected your PC" box, it is because the `.bat` files came from the internet and are not signed.
They are short text files, so you can read them first. Then choose **More info > Run anyway**.

To update Claude Code and KeePassXC later, run `KIT\Setup.bat` again.

## Add your own scripts

Put any `.py` file in `KIT\scripts` and it appears under option 4. `big_files.py` is there as an example: it lists the
15 biggest files in a folder. The kit uses the small "embeddable" Python, which does not include `pip`.

## Privacy and safety

- **The kit is portable, not invisible.** Windows still records that a USB stick was plugged in and which programs ran.
- **Only the vault is encrypted.** If you lose the stick, whoever finds it can read your Claude login, Claude history, ideas
  and Firefox profile.
- **Be careful on PCs you do not trust.** Turn off "Stay signed in" and do not open the vault there.
- **Do not upload your own stick.** `.gitignore` keeps `KIT/data`, `KIT/ideas` and `KIT/apps` out of Git. Your own files
  in `KIT/scripts` are *not* ignored, so check them before you push a fork.

The [kit guide](KIT/README.md) lists exactly what stays on a PC, what to do if you lose the stick, and how to fix common problems.

## What is in this repo

| Path | What it is |
|---|---|
| `Start.bat` | Starts the menu from any drive letter |
| `KIT/Setup.bat`, `KIT/launcher/setup.ps1` | Download and check the apps |
| `KIT/launcher/menu.ps1` | The menu |
| `KIT/launcher/art/` | The animations and sounds the menu uses |
| `KIT/scripts/` | Python scripts for option 4 |

These folders appear on your stick and are never committed: `KIT/apps` (downloaded programs), `KIT/data` (settings, Claude login,
vault) and `KIT/ideas`.

## License

The code, art and sounds in this repo are under the [MIT License](LICENSE).

Claude Code, Firefox, KeePassXC and Python are not included here and have their own licenses and terms.
This is an independent project and is not affiliated with or endorsed by their makers.
