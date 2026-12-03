# Healer OOM

Healer OOM is a small addon for World of Warcraft: Forever. It tells your group when you are low on mana, out of mana, dead, or resurrecting a player, so that you can keep healing.

The addon is open source under GPL-3.0-or-later. See [LICENSE](LICENSE).

## Status

The addon is under construction. This repository holds the foundation, the four lines, and the options page:

- The addon installs and loads on the Forever client, with the manifest of the specification.
- The addon keeps one set of settings for all characters of the account. Every setting starts at its default, and a wrong or old saved value falls back to its default.
- The addon sends "Healer is low mana." and "Healer is OOM." to the group when the healer's mana falls under its threshold, each once per episode, in combat and out of combat. It never reads the secret mana number to do it. It asks the game yes-or-no questions when the game shows the numbers, and it listens for a failed cast when the game hides them.
- The addon sends "Healer has died." to the group when a healer dies in a group that matches the group type, outside a battleground. Every gate of the specification stands between a line and the chat, and the Announcer is the one module that sends.
- The addon sends "Resurrecting <name>." to the group when the healer starts a resurrection cast on another player. The name comes from the cast. When the game hides the name, the line names the dead player who is the target, or it says "a group member". An interrupted cast sends no correction. A cast that ends before its line went out drops that line.
- The options page under Options, AddOns, Healer OOM shows every setting with a note, the status block, the Reset button, and the version. Every change applies at once.
- The `/oom` command comes with the next ticket.

The addon is not validated in the game. Nobody has run it in a Forever client yet.

## Install

Copy the folder `dist/HealerOOM` from this repository into the `Interface/AddOns` folder of your Forever client. The folder must stay named `HealerOOM`, because the game finds the addon by that name. There are no libraries and no other addons to install.

## Settings

The settings live in one account-wide saved table, `HealerOOMDB`. One set serves every character.

| Setting | Default |
| --- | --- |
| `enabled` | `true` |
| `channel` | `"PARTY"` |
| `customChannel` | `""` |
| `groupType` | `"PARTY"` |
| `onlyInInstance` | `false` |
| `announceInArenas` | `false` |
| `announceLowMana` | `true` |
| `announceOutOfMana` | `true` |
| `announceDeath` | `true` |
| `announceResurrect` | `true` |
| `lowManaThreshold` | `25` |
| `oomThreshold` | `5` |
| `lowManaMessage` | `"Healer is low mana."` |
| `oomMessage` | `"Healer is OOM."` |
| `deathMessage` | `"Healer has died."` |
| `resurrectMessage` | `"Resurrecting %t."` |

The options page is at Options, AddOns, Healer OOM. The `/oom` command comes with the next ticket.

## Run the tests

The offline suites and luacheck run in Docker, from the repository root:

```sh
set -e; for suite in runtime simulation context manareader manamonitor announcer death resurrecting options manifest; do docker run --rm -v "$PWD:/w" -w /w nickblah/lua:5.1 lua "tests/$suite.lua"; done
docker run --rm -v "$PWD:/w" -w /w pipelinecomponents/luacheck luacheck dist/HealerOOM
```

The [test guide](tests/README.md) explains the suites and the simulated game they run in.

## Documents

- [Contributing guide](CONTRIBUTING.md)
- [Credits](CREDITS.md)
- [Glossary](GLOSSARY.md)
- [Specification](docs/specs/healer-oom-0.1.0.md)
- [Decision records](docs/adr/)
- [Offline test guide](tests/README.md)

The installation guide and the validation record come with the records ticket.
