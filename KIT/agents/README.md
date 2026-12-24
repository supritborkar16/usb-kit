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
| `instructions` | | The file in `home` where it reads your instructions, such as `AGENTS.md`. AI memory needs this too |
| `files` | | Settings files to create in `home` the first time |
| `login`, `logout` | | Files in `home` that hold the sign-in, and the command that signs out. "Sign out" deletes these files |
| `account` | | What the user needs, shown in the menu |
| `signin` | | The words its program needs for signing in, for example `["login"]`. Without it, the kit opens the agent and lets it ask |
| `team` | | How it answers one request, for the Agent team. Without it, your own agent cannot join. See below |

You can use `{home}`, `{kit}` and `{tmp}` in `env`, `args` and `files`.

Smallest example, `KIT\agents\mine.json`:

```json
{
  "name": "My agent",
  "exe": "apps\\mine\\mine.exe"
}
```

## Let it join the Agent team

The Agent team (T, then G) gives an agent one request and reads its answer, without opening its window. `team` holds the options for that:

```json
"team": {
  "input": true,
  "base": ["run"],
  "ask": [],
  "read": ["--read-only"],
  "edit": ["--allow-edits"],
  "full": ["--allow-everything"]
}
```

These options are made up. Use the ones your program has.

- `base` is always used. One of the others is added: `ask` = answer only, `read` = also read the folder, `edit` = also change files in it,
  `full` = anything. Leave one out if the program cannot work that way.
- `"input": true` means the program reads the request from its standard input. Otherwise write `{file}` where it needs the path of a
  text file with the request.
- The agent cannot stop and ask in this mode. The user says yes once, after the plan, so choose careful options for `edit`.

An agent file starts a program on your PC. Only add files from people you trust.
