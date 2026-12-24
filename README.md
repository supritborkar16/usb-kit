<h1 align="center">USB Kit</h1>

<p align="center"><b>Your AI, browser, passwords and scripts on one USB stick.</b></p>

<p align="center">
  <img src="docs/startup.gif" width="100%" alt="USB Kit starting up: a star field, the core igniting, then the menu">
</p>

<p align="center">
  <a href="https://github.com/supritborkar16/usb-kit/archive/refs/heads/main.zip"><img src="docs/button-download.svg" height="44" alt="Download ZIP"></a>
  <a href="#see-the-screens"><img src="docs/button-screens.svg" height="44" alt="See the screens"></a>
  <a href="#set-it-up"><img src="docs/button-setup.svg" height="44" alt="Set it up"></a>
  <a href="#stay-safe"><img src="docs/button-safety.svg" height="44" alt="Stay safe"></a>
</p>

## See the screens

Click any screen to see it full size.

<table>
  <tr>
    <td width="50%"><img src="docs/claude.gif" width="100%" alt="Claude Code screen: choosing a folder, then asking Claude to scan and explain it"><br><b>Ask AI about any folder</b></td>
    <td width="50%"><img src="docs/python.gif" width="100%" alt="Python screen: running a script that lists the biggest files in a folder"><br><b>Run your own scripts</b></td>
  </tr>
  <tr>
    <td><img src="docs/ideas.gif" width="100%" alt="Ideas screen: saving an idea, then searching for the word usb"><br><b>Save an idea, find it later</b></td>
    <td><img src="docs/check.gif" width="100%" alt="System check screen: installed apps, and what stays on the PC"><br><b>See what stays on the PC</b></td>
  </tr>
  <tr>
    <td><img src="docs/settings.gif" width="100%" alt="Settings screen: switching animations, sound and voice on and off"><br><b>Turn effects on or off</b></td>
    <td><img src="docs/shutdown.gif" width="100%" alt="Shutdown animation: the core collapses into a line of light"><br><b>Shut down in style</b></td>
  </tr>
</table>

Keys **2** and **3** open Firefox and the KeePassXC password vault in their own windows.

## Set it up

<p align="center">
  <img src="docs/setup.svg" width="100%" alt="1: download the ZIP and extract it. 2: copy Start.bat and the KIT folder to the stick, side by side. 3: run KIT\Setup.bat to download the apps. 4: open Start.bat.">
</p>

You need 64-bit Windows 10 or 11, a stick with 2 GB free, and internet.

<details>
<summary><b>Show the steps in words</b></summary>
<br>

1. Download the ZIP with the button above and extract it, or use Git:

   ```
   git clone https://github.com/supritborkar16/usb-kit.git
   ```

2. Copy `Start.bat` and the `KIT` folder to the stick, next to each other.
3. Run `KIT\Setup.bat` on the stick. It downloads Claude Code, KeePassXC and Python from their official sources and checks
   each file against its published SHA-256.
4. For Firefox (optional), Setup opens the PortableApps.com page and shows the folder to install into. You click Download
   yourself, because that site does not allow scripts to do it.
5. Double-click `Start.bat`. Press **1** to sign in to Claude, which needs an account that includes Claude Code. Press **3** to
   create a vault, and save it as `KIT\data\vault\vault.kdbx`.

To update Claude Code and KeePassXC later, run `KIT\Setup.bat` again.

**More tools on letter keys:** **J** asks Claude a question and speaks the answer, **B** gives a briefing, **D** checks the PC for
problems, **A** draws ASCII art or adds some from a website, and **L** locks everything down. **T** opens the Toolbox:
your tasks with their dates, and one search across your ideas, tasks and scripts. The [kit guide](KIT/README.md) explains each one.

**Prefer another AI?** Open Settings (**8**), choose Codex, OpenCode or Grok, then "Download or update". There you also set how
much it may do: look only, ask first, or full access. You can [add your own agent](KIT/agents/README.md) too. Whatever an agent
reads is sent to the company behind it.

</details>

<details>
<summary><b>Windows says "protected your PC"</b></summary>
<br>

The `.bat` files came from the internet and are not signed. They are short text files, so you can read them first. Then choose
**More info > Run anyway**.

</details>

<details>
<summary><b>Add your own scripts</b></summary>
<br>

Put any `.py` file in `KIT\scripts` and it appears when you press **4**. The kit uses the small "embeddable" Python, which does
not include `pip`.

</details>

## Stay safe

<p align="center">
  <img src="docs/safety.svg" width="100%" alt="If you lose the stick, your password vault is locked, but the Claude login and history, saved ideas and Firefox profile are readable by whoever finds it. The PC still remembers that a stick was plugged in, which programs ran, and anything you save there.">
</p>

<details>
<summary><b>Using a PC you do not trust</b></summary>
<br>

Turn off "Stay signed in" in Settings, and do not open the vault there. Malware on that PC could read what you type.

</details>

<details>
<summary><b>Sharing or forking your kit</b></summary>
<br>

`.gitignore` keeps `KIT/data`, `KIT/ideas` and `KIT/apps` out of Git. Your own files in `KIT/scripts` are *not* ignored, so
check them before you push.

</details>

The [kit guide](KIT/README.md) covers what each app leaves behind, what to do if you lose the stick, and how to fix common problems.

## Look inside

<details>
<summary><b>What each file does</b></summary>
<br>

| Path | What it is |
|---|---|
| `Start.bat` | Starts the menu from any drive letter |
| `KIT/Setup.bat`, `KIT/launcher/setup.ps1` | Download and check the apps |
| `KIT/launcher/menu.ps1` | The menu |
| `KIT/themes/` | The looks: animations, colours and sounds. [Make your own](KIT/themes/README.md) |
| `KIT/scripts/` | Python scripts for key 4 |

These folders appear on your stick and are never committed: `KIT/apps` (programs), `KIT/data` (settings, Claude login, missions, vault)
and `KIT/ideas`.

</details>

<details>
<summary><b>License</b></summary>
<br>

The code, art and sounds here are under the [MIT License](LICENSE). Claude Code, Firefox, KeePassXC and Python are not included
and have their own licenses and terms. This is an independent project, not affiliated with or endorsed by their makers.

</details>
