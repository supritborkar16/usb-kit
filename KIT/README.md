# My USB Kit

Plug in the stick, open it, and double-click `Start.bat`. Press a number, or use the arrow keys and Enter.
Any key skips the startup animation.

| Key | What it does |
|---|---|
| 1 | Claude Code in a folder you choose: open, scan, find or explain |
| 2 | Firefox Portable |
| 3 | KeePassXC vault |
| 4 | Python: run a script from `KIT\scripts`, or open a prompt |
| 5 / 6 | Save an idea / search ideas (kept in `KIT\ideas\ideas.md`) |
| 7 | System check: what is installed, and what stays on the PC |
| 8 | Settings: stay signed in, animations, sound, voice |
| 0 | Shut down |

## First-time setup

1. **Firefox:** run `KIT\Setup.bat` and follow the Firefox steps. PortableApps.com does not allow scripts to
   download it, so you click Download yourself.
2. **Claude:** press 1 and sign in with your Claude subscription. Claude Code needs internet.
3. **Vault:** press 3 and save the new vault as `KIT\data\vault\vault.kdbx`. Nobody can recover the master password.

`Setup.bat` also updates Claude Code and KeePassXC. Python's version is set at the top of `launcher\setup.ps1`.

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
- Claude Code: its settings, login and history were on the stick in testing, but its documentation says a
  `child-logs` folder can still appear in `%USERPROFILE%\.claude`
- Firefox Portable: not tested yet. Its profile is designed to stay on the stick

**Left by you:**
- anything you download, save, or let Claude create or change on that PC
- your claude.ai sign-in, if you signed in using that PC's own browser. Paste the sign-in link into the
  Firefox on this stick instead, or sign out of claude.ai afterwards
- anything you copied to the clipboard, until it is replaced

## If you lose the stick

- **Vault:** encrypted. It is as safe as your master password.
- **Not encrypted:** the Claude login (if you stay signed in), Claude history, ideas and the Firefox profile.
  Sign out of all devices in your Claude account settings, and change any passwords saved in Firefox.
- On PCs you do not trust, turn off "Stay signed in" and do not open the vault. Malware there could read what you type.
- Keep a backup copy of `KIT\data\vault` and `KIT\ideas` somewhere else.

## If something does not work

- **"... is missing":** run `KIT\Setup.bat`.
- **Nothing opens, or scripts are blocked:** the PC's owner does not allow programs from USB sticks. The kit cannot get around that.
- **KeePassXC asks for a Microsoft file:** install `KIT\apps\KeePassXC\vc_redist.x64.exe` (needs admin rights).
- **Claude takes long to open:** this is normal. It is a 300 MB program and took about 50 seconds from this stick in testing.
- **Slow or flickering:** turn off animations in Settings.
- **"Stay signed in" is off, but the window was closed while Claude was open:** the login is removed the next time the kit starts.
