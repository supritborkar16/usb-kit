# My USB Kit

Plug in the stick, open it, and double-click `Start.bat`. Press a number, or use the arrow keys and Enter.
Any key skips the startup animation. **Esc** goes back from any page. On the main screen, press it twice to shut down.
To leave an AI agent and come back to the menu, type `/exit`. In Claude Code, a line at the bottom reminds you.

| Key | What it does |
|---|---|
| 1 | AI agent: say what you want in your own words, such as "find the blood report I saved on this PC" |
| 2 | Firefox Portable |
| 3 | KeePassXC vault |
| 4 | Python: run a script from `KIT\scripts`, or open a prompt |
| 5 / 6 | Save an idea / search ideas (kept in `KIT\ideas\ideas.md`) |
| 7 | System check: what is installed, and what stays on the PC |
| 8 | Settings: choose the agent and its access, theme, background, animations, sound, voice |
| 9 | Themes: change the look and the opening, or add your own (`KIT\themes\README.md`) |
| 0 | Shut down |
| J | Jarvis: ask a question, and Claude's answer is shown and spoken |
| B | Briefing: a spoken summary of the battery, space, network and your latest idea |
| D | Diagnose: check this PC for common problems. Claude can explain the result |
| A | ASCII art: have Claude draw something, turn a picture into art, or add art from a website |
| L | Lockdown: close the kit's apps, clear the clipboard, lock Windows and sign out the AI agents |
| T | Toolbox: missions, and one search across your ideas, tasks and scripts |

## First-time setup

1. **Firefox:** run `KIT\Setup.bat` and follow the Firefox steps. PortableApps.com does not allow scripts to
   download it, so you click Download yourself.
2. **Claude:** press 1 and sign in with your Claude subscription. Claude Code needs internet.
3. **Vault:** press 3 and save the new vault as `KIT\data\vault\vault.kdbx`. Nobody can recover the master password.

`Setup.bat` also updates Claude Code and KeePassXC. Python's version is set at the top of `launcher\setup.ps1`.

## The AI agent

Settings (8) has everything about it:

- **Agent:** Claude Code, Codex, OpenCode or Grok. Pick one, then choose "Download or update". OpenCode has free models
  and needs no account to start. On the stick, Codex takes about 600 MB and Grok about 700 MB. To add another agent, see `KIT\agents\README.md`.
- **Access:** "Look only" cannot change anything. "Ask first" checks with you before each change. "Full access" changes and
  deletes files without asking, and there is no undo.
- **Starts in:** the whole main drive, your user folder, or a folder you choose each time. It is a starting point, not a fence: the agent can look in other folders too.
- **Its instructions:** a text file with how it should talk and work. Every agent reads it.

These limits are the agent's own rules, not a lock around it. What an agent reads, including private documents, is sent to the
company behind it. Only use it on a PC when the owner is OK with that.

## Toolbox

Press T, then a letter.

- **M, Missions:** tasks with dates, such as `fri`, `30 dec` or `+3`. The next two show on the main screen, late ones in red.
  They are kept in `KIT\data\missions.json`.
- **S, Search all:** looks in your ideas, your missions and the files in `KIT\scripts`. It shows a file in its folder and never
  opens it. The search runs on this PC and sends nothing.

## Letter tools

- **Jarvis** needs Claude Code and your Claude login, whichever agent you chose in Settings. It can search the web, but it
  cannot see files or change anything. To talk, press Windows + H. That is Windows voice typing, which uses Microsoft's
  online service. Jarvis chats are not saved on the stick.
- **Diagnose** only reads. Nothing is sent anywhere unless you press C, which sends the list on the screen to Anthropic.
- **ASCII art, drawn for you:** press D and describe it, give a picture, or both. Claude draws it and picks colours, and you can ask
  for changes. This needs your Claude login, and the picture is sent to Anthropic. Turning a picture straight into characters needs
  no login and stays on this PC.
- **ASCII art from a website:** open a site from the list, copy a picture, come back and press Enter. Art that is too big for the menu
  is redrawn smaller. It becomes a new look under Themes (9),
  in a folder called `KIT\themes\art-<name>`. Keep the artist's initials in the picture. Art from websites still belongs to
  the artist, so those folders are left out of Git. Ask the artist before you share one.
- **Lockdown** waits three seconds, and any key stops it. Unsaved work in the kit's apps is lost. It does not clear the older
  items in Windows clipboard history (Windows + V).

## Removing the stick

Close Claude, Firefox and KeePassXC, press 0, then use **Eject** in Windows.

## What stays on the PC

**Always, and the kit cannot prevent it.** Windows keeps its own records:
- that this USB stick was plugged in, and when
- the names and paths of programs that ran (for example Prefetch and similar histories)
- folders and files you opened through Windows, in its recent lists
- PowerShell and security logs, if the PC's owner has turned them on

**Left by the apps:**
- KeePassXC: a tiny lock file, `%TEMP%\keepassxc-<user>.lock`, with no passwords in it
- PowerShell: its own cache files in `%LOCALAPPDATA%\Microsoft\Windows\PowerShell`
- Codex and Grok: up to the sign-in screen, their files were on the stick in testing. Not tested after signing in
- OpenCode: its settings, login and chats were on the stick in testing. It also uses `%TEMP%\opencode`
- Claude Code: its settings, login and history were on the stick in testing, but its documentation says a
  `child-logs` folder can still appear in `%USERPROFILE%\.claude`
- Firefox Portable: not tested yet. Its profile is designed to stay on the stick

**Left by you:**
- anything you download, save, or let an agent create or change on that PC
- your claude.ai sign-in, if you signed in using that PC's own browser. Paste the sign-in link into the
  Firefox on this stick instead, or sign out of claude.ai afterwards
- anything you copied to the clipboard, until it is replaced

## If you lose the stick

- **Vault:** encrypted. It is as safe as your master password.
- **Not encrypted:** your agent logins (if you stay signed in), their chats, ideas, missions and the Firefox profile.
  Sign out of all devices in the account settings of each agent you used, and change any passwords saved in Firefox.
- On PCs you do not trust, turn off "Stay signed in" and do not open the vault. Malware there could read what you type.
- Keep a backup copy of `KIT\data\vault` and `KIT\ideas` somewhere else.

## If something does not work

- **"... is missing":** run `KIT\Setup.bat`.
- **Nothing opens, or scripts are blocked:** the PC's owner does not allow programs from USB sticks. The kit cannot get around that.
- **KeePassXC asks for a Microsoft file:** install `KIT\apps\KeePassXC\vc_redist.x64.exe` (needs admin rights).
- **Claude takes long to open:** this is normal. It is a 300 MB program and took about 50 seconds from this stick in testing.
- **Slow or flickering:** turn off animations in Settings.
- **Transparent background is on, but the window is solid:** the kit shows whatever background the terminal has. In Windows
  Terminal, open Settings > Command Prompt > Appearance, set Background opacity to about 70% and turn acrylic off. `Start.bat`
  windows use the Command Prompt profile. Acrylic (the blur) goes solid when Energy Saver is on or another window is in front.
- **"Stay signed in" is off, but the window was closed while Claude was open:** the login is removed the next time the kit starts.
