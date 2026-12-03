# Installation

Healer OOM 0.1.0 runs on the Forever client only. The interface number is 16001. The addon needs no libraries and no other addons.

## Install the addon

1. Close the game.
2. Find the folder of your Forever client.
3. Open `Interface/AddOns` inside that folder.
4. Copy the folder `dist/HealerOOM` from this repository into `Interface/AddOns`.
5. Keep the folder name `HealerOOM`. The game finds the addon by that name. The manifest must sit at `Interface/AddOns/HealerOOM/HealerOOM.toc`.
6. Start the game and log in.
7. Open the addon list. Make sure that Healer OOM is enabled and appears under Combat.

There is no build step, no zip, and no release page. The folder in the repository is the addon.

## Open the page

Use one of these ways:

- Press Escape, choose Options, then AddOns, then Healer OOM.
- Type `/oom`.
- Type `/healeroom`.

Both commands open the same page.

## Use the command

The command has two names: `/oom` and `/healeroom`. The word after the command picks the action. The word ignores case.

| Command | What it does |
| --- | --- |
| `/oom` | Opens the options page. |
| `/oom on` | Turns the master switch on. |
| `/oom off` | Turns the master switch off. |
| `/oom status` | Prints every setting, the facts of the world, and the first failing gate. |
| `/oom test` | Sends "Healer OOM test." to the chosen channel. |
| `/oom probe` | Tests the mana reader and prints its strategy, calibration widths, and last reading. |
| `/oom now` | Sends the out-of-mana message at once. Use it in a macro. |
| `/oom help` | Lists the words. |

An unknown word prints a hint to type `/oom help`.

## Make the manual announce macro

1. Open the macro window.
2. Make a macro with the text `/oom now`.
3. Put the macro on an action bar.
4. Press it when you need the out-of-mana line.

The page shows the same text in its Manual announce row.

## Update or remove the addon

- To update, close the game and replace the folder `Interface/AddOns/HealerOOM` with the new one. Keep the folder name.
- To remove the addon, close the game and delete the folder `Interface/AddOns/HealerOOM`.

## Run the offline suites and luacheck

The repository has offline Lua suites and one luacheck run. They run in Docker, so you do not need Lua or luacheck on your machine. Run every command from the repository root.

```sh
set -e; for suite in runtime simulation context manareader manamonitor announcer death resurrecting options commands manifest; do docker run --rm -v "$PWD:/w" -w /w nickblah/lua:5.1 lua "tests/$suite.lua"; done
docker run --rm -v "$PWD:/w" -w /w pipelinecomponents/luacheck luacheck dist/HealerOOM
```

The loop starts with `set -e`, so it stops at the first failing suite. The CI workflow runs the same commands.

The [test guide](../tests/README.md) explains the suites and the simulated game. The [validation record](validation.md) lists the checks that still need the real client.
