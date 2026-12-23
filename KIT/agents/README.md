# Add your own AI agent

Each agent is one `.json` file in `KIT\agents`. Copy one, change it, and it appears under Settings > Agent.
The program must run in a terminal on Windows.

| Name | Needed | What it is |
|---|---|---|
| `name` | yes | The name shown in the menu |
| `exe` | yes | The program, from the `KIT` folder, for example `apps\\mine\\mine.exe`. In JSON, write `\\` for each `\` |
| `home` | | Its own folder in `KIT\data`. If you leave it out: `data\<file name>` |
| `env` | | Environment variables that make it keep its files on the stick |
| `ignore` | | Variables to hide from it, such as API keys saved on the PC |
| `args` | | Options it always gets |
| `access` | | Options (`args`) and variables (`env`) for `look`, `ask` and `full`. The menu warns you if a level is missing |
| `prompt` | | How to pass your request. `["{prompt}"]` if you leave it out |
| `instructions` | | The file in `home` where it reads your instructions, such as `AGENTS.md` |
| `files` | | Settings files to create in `home` the first time |
| `login`, `logout` | | Files in `home` that hold the sign-in, and the command that signs out. "Sign out" deletes these files |
| `account` | | What the user needs, shown in the menu |

You can use `{home}`, `{kit}` and `{tmp}` in `env`, `args` and `files`.

Smallest example, `KIT\agents\mine.json`:

```json
{
  "name": "My agent",
  "exe": "apps\\mine\\mine.exe"
}
```

An agent file starts a program on your PC. Only add files from people you trust.
