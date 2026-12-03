# Contributing

Discuss substantial changes in an issue before you write code. The project tracks issues in GitHub Issues for `micfre/healer-oom`. For pull requests, describe the change for the player and how you tested it.

## Run the offline tests

The repository has offline Lua suites and one luacheck run. The suites load the addon headless, in the order of the manifest, with the game services replaced by a simulation. Luacheck checks the addon code for accidental global variables.

Run every command from the repository root before you send a pull request. You need Lua 5.1 and luacheck. If your machine has neither, Docker runs the same work. The CI workflow runs these Docker commands on every push and pull request:

```sh
set -e; for suite in runtime simulation context manareader manamonitor announcer death resurrecting options manifest; do docker run --rm -v "$PWD:/w" -w /w nickblah/lua:5.1 lua "tests/$suite.lua"; done
docker run --rm -v "$PWD:/w" -w /w pipelinecomponents/luacheck luacheck dist/HealerOOM
```

The [test guide](tests/README.md) explains how to write a suite, the knobs of the simulated world, and how to add a fake.

## Test through the one seam

A test loads the addon the way the game loads it. It turns the knobs of the simulated world, fires game events, moves the clock, and types the slash commands. Then it asserts on what the player sees. Do not test the inside of a module. Take every expected value from the specification, as a literal.

Work test first. Write the failing test, then the code that passes it, one scenario at a time. Run the suites after each step.

## Stay inside the Lua 5.1 subset of the client

No `goto`, no integer division, no bitwise operators, and no `_ENV`. Luacheck does not catch these; the Lua 5.1 interpreter that runs the suites does, and only for a file that a suite loads. So every file of the manifest must stay in the load order that the shared loader runs, and the manifest suite must keep compiling every listed file.

The only globals are the namespace `HealerOOM`, the saved table `HealerOOMDB`, and the slash-command globals. Every other game service goes into the allow-list of `.luacheckrc` on purpose.

## Write original code

The addon is GPL-3.0-or-later. See [LICENSE](LICENSE). All code is original. The local `prior_art/` directory holds reference addons that are all rights reserved. Consult them for behaviour only. Copy no code, text, or asset from them. The [credits](CREDITS.md) record what was consulted.

## Commit

Use a conventional commit subject: `feat:`, `test:`, `chore:`, `docs:`, or `build:`. Name the ticket in the body of the commit, as `Part of #N`. Do not close a ticket from a commit.

## Write documents in plain English

Write every Markdown file in plain English: short sentences, active voice, and one idea per sentence. The rule lives in [AGENTS.md](AGENTS.md).
