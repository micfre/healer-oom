# Healer OOM

Healer OOM is a small addon for World of Warcraft: Forever. It tells your group when you are low on mana, out of mana, dead, or resurrecting a player, so that you can keep healing.

The addon is open source under GPL-3.0-or-later. See [LICENSE](LICENSE).

## What it does

- It sends four lines to your group: "Healer is low mana.", "Healer is OOM.", "Healer has died.", and "Resurrecting <name>.".
- Low mana fires at or below the low-mana threshold. Out of mana fires below its own threshold. Exactly zero mana never sends a mana line.
- Each threshold announces once per episode. The episode ends when the mana reaches the threshold plus ten points.
- The same line waits at least 30 seconds before it goes out again. Any two lines are at least 3 seconds apart.
- A waiting line is dropped when it is no longer true or when it waits longer than 3 seconds.
- Death sends once per death. While you are dead, the other lines are suppressed.
- Resurrecting sends when you start a resurrection on another player. The line keeps the name from the start of the cast.
- The addon speaks only in a group, only when your assigned role is Healer, and only when the group matches your chosen group type. It never speaks in a battleground.
- One set of settings serves every character on the account.
- The addon reads no secret mana number. It asks the game yes-or-no questions and falls back through three strategies when a path closes.
- The options page sits under Options, AddOns, Healer OOM. There is no minimap button and no message at login.

The addon is not validated in the game. Nobody has run it in a Forever client yet. See the [validation record](docs/validation.md).

## Install

Copy the folder `dist/HealerOOM` into the `Interface/AddOns` folder of your Forever client. Keep the folder name `HealerOOM`, because the game finds the addon by that name. There are no libraries and no other addons to install.

The [installation guide](docs/installation.md) has the full steps, the command, and the macro.

## Commands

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

## Settings

The settings live in one account-wide saved table, `HealerOOMDB`. A value that breaks its rule falls back to its default.

| Setting | Default | Rule or meaning |
| --- | --- | --- |
| `enabled` | `true` | The master switch. Every announcement is off when it is off. |
| `channel` | `"PARTY"` | `"PARTY"`, `"RAID"`, or `"CUSTOM"`. Say is not offered. |
| `customChannel` | `""` | The name of the custom channel. The addon needs you to be in it. |
| `groupType` | `"PARTY"` | `"PARTY"` is a party of any size. `"FULL_PARTY"` is a party of exactly five. `"RAID"` is a raid of any size. |
| `onlyInInstance` | `false` | Announce only in a dungeon or a raid. Open-world groups stay quiet. |
| `announceInArenas` | `false` | Arena lines pass only when this is on. A battleground never gets a line. |
| `announceLowMana` | `true` | The low-mana line is on. |
| `announceOutOfMana` | `true` | The out-of-mana line is on. |
| `announceDeath` | `true` | The death line is on. |
| `announceResurrect` | `true` | The resurrecting line is on. |
| `lowManaThreshold` | `25` | 5 to 50, in steps of 5. |
| `oomThreshold` | `5` | 1 to 5. The line comes at one to four percent. |
| `lowManaMessage` | `"Healer is low mana."` | The low-mana line. |
| `oomMessage` | `"Healer is OOM."` | The out-of-mana line. |
| `deathMessage` | `"Healer has died."` | The death line. |
| `resurrectMessage` | `"Resurrecting %t."` | The resurrecting line. `%t` becomes the player's name, at every occurrence. |

A message is at most 120 characters. Line breaks are removed. An empty message falls back to its default, and the page shows the default as a grey hint.

## Run the tests

The offline suites and luacheck run in Docker, from the repository root:

```sh
set -e; for suite in runtime simulation context manareader manamonitor announcer death resurrecting options commands manifest; do docker run --rm -v "$PWD:/w" -w /w nickblah/lua:5.1 lua "tests/$suite.lua"; done
docker run --rm -v "$PWD:/w" -w /w pipelinecomponents/luacheck luacheck dist/HealerOOM
```

The [test guide](tests/README.md) explains the suites and the simulated game. The [contribution guide](CONTRIBUTING.md) explains the seam and the commit convention.

## Documents

- [Installation guide](docs/installation.md)
- [Validation record](docs/validation.md)
- [Decision records](docs/adr/)
- [Specification](docs/specs/healer-oom-0.1.0.md)
- [Contributing guide](CONTRIBUTING.md)
- [Credits](CREDITS.md)
- [Glossary](GLOSSARY.md)
- [Offline test guide](tests/README.md)
