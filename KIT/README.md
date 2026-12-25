# My USB Kit

<p align="center">
  <img src="../docs/keys.svg" width="100%" alt="1 AI agent, 2 Vault, 3 Check, 4 Settings, 5 Themes, 6 Backup, T Toolbox, 0 Shut down">
</p>

**Jump to:** [Search](#find-anything-ctrl--space) · [Looks](#make-it-look-like-yours) · [Setup](#first-time-setup) · [PC backup](#pc-backup) · [AI agent](#the-ai-agent) · [Toolbox](#toolbox) · [Letter tools](#letter-tools) · [What stays on the PC](#what-stays-on-the-pc) · [Lost stick](#if-you-lose-the-stick) · [Problems](#if-something-does-not-work)

Plug in the stick, open it, and double-click `Start.bat`. Press a number, or use the arrow keys and Enter.
Any key skips the startup animation. **Esc** goes back from any page. On the main screen, press it twice to shut down.
**Ctrl + Space** opens a search box for everything in the kit.

| Key | What it does |
|---|---|
| 1 | AI agent: say what you want in your own words, such as "find the blood report I saved on this PC" |
| 2 | KeePassXC vault |
| 3 | System check: what is installed, and what stays on the PC |
| 4 | Settings: the agent and its access, theme, theme options, colour, customization, background, name on the front, animations, sound, the sound set (new or classic), voice, the greeting when it opens, and the check before the vault |
| 5 | Themes: 17 to choose from, each with its own options, or add your own (`KIT\themes\README.md`) |
| 6 | Backup: save this PC's files, app data and app list before a reset |
| 0 | Shut down |
| J | Jarvis: ask a question, and Claude's answer is shown and spoken |
| B | Briefing: a spoken summary of what you choose, from 23 things such as battery, missions, weather or news topics |
| D | Diagnose: check this PC for common problems. Claude can explain the result |
| A | Customization: your ASCII art library, and which pictures C shows. N adds art: drawn by Claude, from a picture, or from a website |
| C | Another picture on the main menu. K keeps it |
| L | Lockdown: close the kit's apps, clear the clipboard, lock Windows and sign out the AI agents |
| T | Toolbox: 21 more tools, listed below |

For Python, press Ctrl + Space and type `python` for your scripts and a prompt, or type the name of a script in `KIT\scripts`.

The status line tells you when something needs you, such as a late mission. The picture on the left turns red or amber for things
like a low battery or a full stick.

## Find anything: Ctrl + Space

<img src="../docs/search.gif" width="100%" alt="Typing in the search box">

Press **Ctrl + Space**, or **/** on a page where you are not typing. Type what you want, then press Enter.

- It finds tools, settings, themes, colours, backgrounds, agents, projects, missions, ideas, scripts, plugins and files on the stick.
  Small typing mistakes are fine.
- It also understands short sentences: "turn sound off", "remind me to finish the essay by friday", "how much space is left".
- Documents open. Any other file is only shown in its folder.
- The search runs on this PC, without AI. Your words are only sent if you choose a row that starts with "Ask".
- It works in the kit's own window only, not in the rest of Windows. It remembers what you opened last, not what you typed.

## Make it look like yours

All of this is in Settings (4). You see each choice before you keep it.

- **Theme** (5 on the main menu): point at one and the whole page shows it at once. Enter keeps it, Esc puts the old one back.
  Reactor, Astrolabe, Prism and Sigil share one menu, each with its own core. The others change the menu and every page.
- **Theme options:** press **O** on the main menu, or **Tab** on the Themes page. **C** on the main menu changes the first one straight away
  (**Tab** in Prompt first and Conversation, because there you type).
- **Opening:** every theme has its own, with its own sound: a drop of ink, a film countdown, a spinning newspaper. It is one of the theme options, where you can also pick purple rain. **P** on the Themes page plays it.

| | Theme | What it is | What you can choose |
|---|---|---|---|
| <img src="../docs/themes/ink.png" width="220" alt=""> | **Ink** | White paper, black ink, one red accent | The moving picture (C, K keeps it) and the two boxes (X) |
| <img src="../docs/themes/refined.png" width="220" alt=""> | **Reactor refined** | The core with more air | What stands at the top, and what you read under the core |
| <img src="../docs/themes/poster.png" width="220" alt=""> | **Film poster** | Sunrise, sunset or a moon | Follow the clock, or one sky |
| <img src="../docs/themes/metro.png" width="220" alt=""> | **Metro map** | Tools as stops on three lines | |
| <img src="../docs/themes/prompt.png" width="220" alt=""> | **Prompt first** | You just type to your agent | Purple rain, a gradient (four), or nothing behind it |
| <img src="../docs/themes/tiles.png" width="220" alt=""> | **Tiles** | Twelve tiles, your tasks and this PC | |
| <img src="../docs/themes/case.png" width="220" alt=""> | **Case file** | Cold and serious, with one red mark | |
| <img src="../docs/themes/paper.png" width="220" alt=""> | **Morning paper** | Your day as a front page | The headline: tasks, the time or your agent |
| <img src="../docs/themes/talk.png" width="220" alt=""> | **Conversation** | Every tool is a reply you can pick | The colours of six themes |
| <img src="../docs/themes/deck.png" width="220" alt=""> | **Deck** | A record that turns | The album, also your own pictures from `KIT\wallpapers`, and where the cover is |
| <img src="../docs/themes/orbit.png" width="220" alt=""> | **Orbit** | One thing in the middle | |
| <img src="../docs/themes/pane.png" width="220" alt=""> | **Preview pane** | What is inside, before you open it | |
| <img src="../docs/themes/panes.png" width="220" alt=""> | **Two panes** | The classic blue file manager | Ideas, tasks or the last things you did |

Every theme also has its own colour.

- **Colour:** press Enter to see 12 ready colours, or choose "+ Your own colour" and type a code like `#8A2BE2`. Every theme remembers its
  own colour. The same list opens with C on the Themes and Background pages.
- **Background:** black, glass or a picture. A **block picture** is drawn by the kit in coloured blocks and works in every window.
  Left / Right changes the strength and N adds a picture. Your pictures are kept in `KIT\wallpapers`.
- **Sharp pictures and more glass** need the kit's own window. Press G on the Background page to download it: Windows Terminal from
  Microsoft, about 12 MB, kept on the stick. **This download and window have not been tested yet.**

## First-time setup

1. **Firefox:** run `KIT\Setup.bat` and follow the Firefox steps. PortableApps.com does not allow scripts to
   download it, so you click Download yourself.
2. **Claude:** press 1 and sign in with your Claude subscription. You do this once. Claude Code needs internet.
3. **Vault:** press 2 and save the new vault as `KIT\data\vault\vault.kdbx`. Nobody can recover the master password.

`Setup.bat` also updates Claude Code and KeePassXC. Python's version is set at the top of `launcher\setup.ps1`.

## PC backup

<img src="../docs/backup.gif" width="100%" alt="Choosing what to save, the plan, and the backup running">

Press 6 before a PC is reset. It works without AI and without internet.

- **Choose:** 1 Essentials (not your documents), 2 Quickest, 3 Everything or 4 My choice. Enter ticks a row, O changes the order, F finds a file, A adds
  a folder.
- **Where:** D picks the drive. Do not save it on the drive that gets erased.
- **Start:** S shows the plan first. If it stops halfway, it can go on later. U brings the last backup up to date and copies only changes.
- **Get it back:** R, then choose the backup and the parts. Installing your apps again needs internet and asks first.
- **Left out:** Windows, installed programs, caches, passwords, sign-ins, private keys and OneDrive files that are only online.
- **No password:** whoever finds the stick can read a PC backup.
- It is new, and not yet tested with a full reset. Check your backup before you erase anything.

## The AI agent

Settings (4) has everything about it:

- **Agent:** Claude Code, Codex, OpenCode or Grok. Pick one, then choose "Download or update". OpenCode has free models
  and needs no account to start. On the stick, Codex takes about 600 MB and Grok about 700 MB. To add another agent, see `KIT\agents\README.md`.
- **Access:** "Look only" cannot change anything. "Ask first" checks with you before each change. "Full access" changes and
  deletes files without asking, and there is no undo.
- **Starts in:** the whole main drive, your user folder, or a folder you choose each time. It is a starting point, not a fence: the agent can look in other folders too.
- **Its instructions:** a text file with how it should talk and work. Every agent reads it.

**Signing in:** the first time something needs an agent, a sign-in screen lists the agents on your stick, with Claude on top.
Press Enter to sign in, and you carry on where you were. Your browser opens for this, and if it gives you a code, paste it in the kit.

- One sign-in works for the whole kit and stays on the stick, also on other PCs. The kit does not use the login of the PC you are on.
- Jarvis, ASCII art, Diagnose, Idea to plan and news topics work only with Claude. AI agent (1) and the Workshop work with every agent.
- You are signed out when you use Lockdown, put your things in the Locker (P), choose Sign out, or have "Stay signed in" turned off.
  A login can also run out by itself. Then the kit asks you to sign in again.

These limits are the agent's own rules, not a lock around it. What an agent reads, including private documents, is sent to the
company behind it. Only use it on a PC when the owner is OK with that.

## Toolbox

<img src="../docs/toolbox.gif" width="100%" alt="The Toolbox and the missions page">

Press T, then a letter.

| Key | Tool | What it does |
|---|---|---|
| W | Workshop | Your projects, with notes on where you stopped. Opens your agent in the project's folder |
| I | Idea to plan | Claude turns an idea into steps. It can then build a small starter in `KIT\projects` |
| P | Protocols | Opens what you need and starts a timer. The timer only speaks while the main screen is showing |
| V | Voice commands | Say the name of a tool to open it. Works on this PC, and nothing is recorded |
| A | AI memory | Notes about you and your work that every agent can share, if you allow it |
| X | Plugins | Small programs that add something to the kit. Four come with it, all off. See `KIT\plugins\README.md` |
| G | Agent team | A planner, a builder and a reviewer work on one task. Or two agents answer the same question |
| M | Missions | Tasks with dates, such as `fri`, `30 dec` or `+3`. The next two show on the main screen |
| S | Search all | Looks in ideas, plans, missions, notes, AI memory, scripts and your Workshop projects |
| U | Kit backup | One encrypted file on your own PC. R gets files back into a new folder |
| E | Safe eject | Closes the kit's apps and the menu, then ejects the stick |
| L | Last time | Shows where you stopped, and goes on from there. On another PC, "Welcome back" opens by itself |
| Q | PC check | Will the kit work on this PC? It can turn animations off for this PC only |
| D | Task folders | Put a piece of work in a folder, and let an agent finish it later |
| Y | Games | Snake, Tetris, 2048, Minesweeper and Pong, all offline |
| K | Locker | An encrypted box on the stick, for up to 200 MB at a time. P puts away your ideas, missions, plans, notes, AI memory, Last time, Workshop list and agent logins |
| C | Trust scan | A quick look at this PC: antivirus, firewall, updates and odd programs |
| H | Tamper check | Tells you if a program in the kit has changed since you saved its fingerprints |
| N | Network | Lists the devices on your Wi-Fi and marks new ones |
| F | File inspector | Shows what a file really is, without opening it |
| R | If it is lost | Makes a return card, and shows what to do if you lose the stick |

**Limits you should know:**

- **AI memory:** off for every agent until you turn it on with G. Then your notes go to the company behind that agent each time you open
  it from the kit. Notes marked private are left out. The files are plain text in `KIT\data\memory`, so an agent that may look through
  this whole PC could still open them. An agent can suggest notes, but only you can keep them.
- **Plugins:** a plugin can do anything you can do on this PC, whatever its page says. Turning one on is a choice, not protection. If its
  files change, the kit turns it off and asks again. There is no online store: you share plugins as zip files.
- **Agent team:** you say yes once, after the plan, and there is no undo. Copy or commit the folder first. Your words, and the files a team
  reads, go to the companies behind the agents. It does not get your AI memory.
- **Last time:** the list has names, folders and times, not what is in your files, and it stays on the stick. If you go on, the parts about
  that project go to the company behind your agent. S turns the recording off.
- **PC check:** it sends nothing and changes nothing. It starts programs only when you press T.
- **Trust scan:** green means "nothing obvious found". It does not mean "safe".
- **Tamper check:** it cannot fully protect you from someone who changes the kit itself, because they could change this check too.
  Write the seal down somewhere else. If you have real doubts, set the kit up again from a clean download. It covers plugins, but not your scripts, themes or protocols.
- **File inspector:** it is not a virus scan.
- **Network:** only scan a network you own.
- **Locker:** originals and locked files you delete can sometimes be recovered with special tools. Project folders, saved team answers, most agent chats
  and the Firefox profile are not put away.
- **Kit backup:** it leaves out agent logins and chats, the Firefox profile, projects, plugins, background pictures and saved team answers.
- **Passwords:** nobody can recover the password of the locker or a backup.
- **Not tried yet by a person:** Safe eject on a real stick, Voice commands with a microphone, and how the voices sound.
- **Not tested yet:** AI memory and Agent team with a real login, Codex, Grok and OpenCode reading your memory, "Welcome back" on a real
  second PC, and PC check on a really weak or blocked PC. The Codex and Grok commands for the Agent team have never been run.

A protocol is a small file in `KIT\protocols`. It can open websites, folders and documents, but it cannot run commands:

```json
{
  "name": "Study",
  "about": "Notes, one website and a 25 minute timer",
  "open": ["https://www.wikipedia.org"],
  "notes": "study.md",
  "minutes": 25,
  "say": "Study protocol. Good luck."
}
```

## Letter tools

- **Jarvis** needs Claude Code and your Claude login, whichever agent you chose in Settings. It can search the web, but it
  cannot see files or change anything. To talk, press Windows + H. That is Windows voice typing, which uses Microsoft's
  online service. Jarvis chats are not saved on the stick.
- **Briefing:** press C on its page to choose what it covers. Move with the arrow keys and tick with Enter or Space. F reads it first,
  A ticks everything except the web items, and Esc saves. Two items use the web: Weather (W sets the town, which is sent to
  open-meteo.com) and Your topics (T sets them; they need your Claude login and are sent to Anthropic).
  You can add your own facts to `KIT\launcher\facts.txt`.
- **Diagnose** only reads. Nothing is sent anywhere unless you press C, which sends the list on the screen to Anthropic.
- **ASCII art library:** press A. Space puts a picture in or takes it out of C, up to 5 at a time. Enter shows it on the main menu.
  N adds new art, and Delete removes your own. Art always takes the colours of your theme, and big art is made to fit.
- **ASCII art, drawn for you:** press A, N, then D and describe it, give a picture, or both. Claude draws it, and you can ask
  for changes. This needs your Claude login, and the picture is sent to Anthropic. Turning a picture straight into characters needs
  no login and stays on this PC.
- **ASCII art from a website:** press A, then N. Open a site from the list, copy a picture, come back and press Enter.
  It is saved as a text file in `KIT\art`, and you can put your own `.txt` files there too. An opening or a big title becomes a theme
  in `KIT\themes\art-<name>` instead. Keep the artist's initials in the picture. Art from websites still belongs to
  the artist, so both folders are left out of Git. Ask the artist before you share one.
- **Art you saved before the library:** it used to be a whole theme. The kit moves it to the library the next time it starts, and keeps
  the old theme folder in `KIT\art\_old-themes`.
- **Lockdown** waits three seconds, and any key stops it. It signs you out on purpose, so you sign in to your agents again afterwards. Unsaved work in the kit's apps is lost. It does not clear the older
  items in Windows clipboard history (Windows + V).

## Removing the stick

Close Claude, Firefox and KeePassXC, press 0, then use **Eject** in Windows. Safe eject (T, then E) does all of this for you,
but nobody has tried it on a real stick yet.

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
- files you take out of the Locker, backups, and the "If I lose my USB stick" checklist

## If you lose the stick

- **Vault, locker and Kit backups (T, U):** encrypted. They are as safe as their passwords.
- **Not encrypted:** PC backups (6), task folders, your agent logins (if you stay signed in), their chats, ideas, missions, notes,
  AI memory, Last time, saved team answers, projects and the Firefox profile.
  Sign out of all devices in the account settings of each agent you used, and change any passwords saved in Firefox.
- On PCs you do not trust, turn off "Stay signed in" and do not open the vault. Malware there could read what you type.
- Make a backup now and then (T, then U), and a return card (T, then R).

## If something does not work

- **"... is missing":** run `KIT\Setup.bat`.
- **Nothing opens, or scripts are blocked:** the PC's owner does not allow programs from USB sticks. The kit cannot get around that.
- **KeePassXC asks for a Microsoft file:** install `KIT\apps\KeePassXC\vc_redist.x64.exe` (needs admin rights).
- **Claude takes long to open:** this is normal. It is a 300 MB program and took about 50 seconds from this stick in testing.
- **Slow or flickering:** turn off animations in Settings.
- **You only see a plain list:** make the window bigger, at least 120 by 29 characters.
- **Not sure what works on this PC:** press T, then Q.
- **Ctrl + Space does nothing:** press / instead, on a page where you are not typing.
- **Voice commands hear nothing:** in Windows Settings, open Privacy and security > Microphone.
- **You chose glass, but the window is solid:** outside the kit's own window, glass depends on the terminal. Blur also turns off when Energy
  Saver is on, or when Transparency effects are off in Windows Settings.
- **"Stay signed in" is off, but the window was closed while Claude was open:** the login is removed the next time the kit starts.
