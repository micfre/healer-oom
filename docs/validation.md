# Validation record

Status:

- Offline verification: done. Eleven Lua suites and one luacheck run pass in Docker. The CI workflow runs them on every push and pull request. The commands are in [.github/workflows/ci.yml](../.github/workflows/ci.yml).
- In-client validation: not done. Nobody has run the addon in the Forever client. The addon is not a validated release until a person runs the checklist below and records the results.

Nothing in this record has been validated in the client yet.

## What the offline suites cover

| Suite | What it covers |
| --- | --- |
| `runtime.lua` | The addon table, the defaults after a fresh login, the fallback to the default for a wrong saved value, the setters, the account-wide table, the quiet load, and the poll timer. |
| `simulation.lua` | The headless game simulation itself: secrets, the clock, frames, the layout engine, the curves, the event furnace, the chat recorder, the group, the instance, the game messages, the cast in progress, the absent APIs, slash commands, add-on metadata, the count of the mana reads, the settings spy, the show and hide scripts, and the widgets of the options page. |
| `context.lua` | Every gate in order, the first failing gate, the three group types as exact matches, the role as the only healer test, the battleground and arena rules, the only-in-instance option, the channel, the lockdown, the alive gate, and gate 9 with and without an answer from the mana reader. |
| `manareader.lua` | Strategy A when the numbers pass the guard, every predicate at its boundary, strategy B through the curve probe when the layout channel verifies, strategy C by name, by text, and by number, only in combat, once in 60 seconds, the re-test after combat, the state line, the answer for gate 9, the exact percent while the page is shown, the output of the probe command for every strategy state, and that no path touches a secret number. |
| `manamonitor.lua` | Low mana at or below the threshold and above zero, out of mana below its threshold and above zero, nothing at exactly zero, the double crossing, the re-arm at the threshold plus ten, the same line at most once in 30 seconds, three seconds between any two lines, the drop of a waiting line, combat, gate 9, how many predicates a poll asks, the line from a failed cast under strategy C, and the curve probe under strategy B. |
| `announcer.lua` | The routing to Party, Raid, and a custom channel, the three-second spacing, the drop of a line that is too old or no longer true, with the reason its check names, the drop with a reason on an unavailable channel, under lockdown, with the restriction state above zero, and on a refused send, the priority by pairs and with all four lines waiting, the call-back on send, the repeat gap of a mana line, and that Say is never used. |
| `death.lua` | The death line once per death, again after the player is alive, the suppression and the clearing of the other lines while dead, and no line when any gate fails. |
| `resurrecting.lua` | The record at cast sent and the line at cast start within two seconds, the spell ID list and the name fallback, the target change after the cast sent, the hidden recipient with the dead player who is the target or "a group member", the self-resurrect that is not on the list, the end of a cast that sends no correction, the waiting line dropped when its cast ends inside the wait, a line for every cast start, `%t` at every occurrence and in no other message, and the cast events of another unit. |
| `options.lua` | The registration through the settings API, with the retry on `PLAYER_LOGIN`; the rows in the order of the specification, each with its note; the saved values shown; every control writing through the setters; the drop-downs through the menu utility; the name box only for a custom channel; the sliders; the message boxes with the grey hint; the status block for each failing gate; the exact percent only while the page is shown; the two-click reset; the macro text; and the version. |
| `commands.lua` | `/oom` and `/healeroom` as one command, the bare command opening the page, on, off, status, test, probe, now, help, and the unknown word. |
| `manifest.lua` | Every directive of the specification, the one saved variable, no icon, no dependency, the file order, no stray file, and that only the Announcer mentions the chat-send API. |

## What the offline suites cannot show

- They cannot show that the Forever client accepts the curve probe, or that `GetWidth()` on a protected tooltip stays a plain number.
- They cannot show that a Party or Raid line reaches the group inside an instance.
- They cannot show how the page looks.
- They cannot show the arena instance type on Forever.
- They cannot show whether a macro may send under a chat lockdown.
- They cannot show how a talent change, a death, or a drink behaves in the real client.

## The in-client checklist

Run these checks on the Forever client, interface 16001. Write the result under each item and link a screenshot. Leave the box unchecked until the check passes. Add screenshots under `docs/validation/`.

### IC-1. The probe command in the open world

- [ ] Checked and passed.

1. Stand in the open world, outside a group.
2. Type `/oom probe`.
3. Read the strategy, state, verified line, calibration widths, and last reading.

Expected: the command prints one fact per line. A strategy is named, or the line says that no strategy works and why.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-2. The probe command in a dungeon

- [ ] Checked and passed.

1. Join a dungeon group and enter the dungeon.
2. Type `/oom probe`.
3. Read the strategy, state, verified line, calibration widths, and last reading.

Expected: the probe answers as it does in the open world. Note whether the strategy changes inside the dungeon.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-3. A Party line in the open world

- [ ] Checked and passed.

1. Set the channel to Party.
2. Join a party in the open world.
3. Type `/oom test`.

Expected: every party member sees "Healer OOM test." in party chat.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-4. A Party line in a dungeon

- [ ] Checked and passed.

1. Set the channel to Party.
2. Join a dungeon-finder party of five and enter the dungeon.
3. Type `/oom test`.

Expected: every party member sees the test line in party chat inside the instance.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-5. A Raid line

- [ ] Checked and passed.

1. Set the channel to Raid.
2. Join a raid.
3. Type `/oom status` and read the channel line.
4. Type `/oom test`.

Expected: `/oom status` says that the Raid channel is available. Every raid member sees the test line in raid chat.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-6. The role change from none to Healer

- [ ] Checked and passed.

1. Join a group with your assigned role set to none.
2. Type `/oom status`. Read the role line and the first failing gate.
3. Set your role to Healer in the group frames.
4. Type `/oom status` again without a reload.

Expected: the first status says "role: not set" and names gate 4. The second status says "role: Healer" and gate 4 passes. No reload is needed.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-7. The arena instance type

- [ ] Checked and passed.

1. Enter an arena.
2. Type `/oom status` and read the instance type.
3. Turn the arena option on and off, and type `/oom status` again.

Expected: the addon names the arena through the instance type or the PvP API. Gate 5 fails when the arena option is off and passes when it is on. Record the actual instance type that Forever reports.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-8. The manual announce from a macro under lockdown

- [ ] Checked and passed.

1. Make a macro with the text `/oom now`.
2. Wait for a moment when the game blocks addon chat.
3. Press the macro.

Expected: the addon prints "out-of-mana line sent." or "out-of-mana line not sent: the game refused the send." A sent line reaches the chosen channel. Record which answer the client gives under lockdown.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-9. The recipient of a resurrection in combat

- [ ] Checked and passed.

1. Join a group with a dead player.
2. In combat, start a resurrection on that dead player.
3. Change your target during the cast.

Expected: the group sees "Resurrecting <name>." with the dead player's name, not the new target's name.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-10. The talent change that sets the mana to zero

- [ ] Checked and passed.

1. Join a group as a healer and make the mana lines ready.
2. Change talents so that the game sets your mana to zero.
3. Watch the chat and the status block.

Expected: no low-mana or out-of-mana line goes out at exactly zero mana.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-11. The death and resurrection cycle

- [ ] Checked and passed.

1. Join a group and die.
2. Read the chat.
3. Accept a resurrection or release and rejoin the living.
4. Die again.

Expected: the death line goes out once for the first death. It does not repeat while you lie dead or when you are alive again. A second death sends a second line.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-12. The re-arm after drinking

- [ ] Checked and passed.

1. Spend mana until the low-mana line goes out.
2. Drink until your mana is more than ten points above the low-mana threshold.
3. Spend mana below the threshold again.

Expected: the second crossing sends a second low-mana line. The line waits for the 30-second repeat gap when the second crossing comes sooner.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-13. The saved settings after a reload and on a second character

- [ ] Checked and passed.

1. Change several settings on the page.
2. Type `/reload`.
3. Open the page again and read the settings.
4. Log in on a second character of the same account and open the page.

Expected: every change survives the reload and applies to the second character. The settings are account-wide.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-14. The page that opens from the command

- [ ] Checked and passed.

1. Type `/oom`.
2. Type `/healeroom`.

Expected: both commands open the page under Options, AddOns, Healer OOM.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-15. The addon appears under Combat in the addon list

- [ ] Checked and passed.

1. Open the addon list at character select or in the game.
2. Find Healer OOM.

Expected: the addon is listed under the Combat category and can be enabled.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

### IC-16. The zero-mana rule under strategy C

- [ ] Checked and passed.

1. Reach strategy C, so that `/oom probe` names strategy C.
2. Change talents so that the game sets your mana to zero.
3. Fail a cast for lack of mana.
4. Read the state line and `/oom probe`.

Expected: the state line says "strategy C: failed casts only; the zero-mana rule does not apply". The out-of-mana line may go out, because strategy C cannot check the zero-mana rule. A second heard cast within 60 seconds does not send another line. This is the accepted limit of strategy C.

Result:

Screenshot: none yet. Add it under `docs/validation/` and link it here.

## Known limits

- Strategy C cannot check the zero-mana rule. The 60-second cap bounds it, and the state line says so.
- The arena instance type on Forever is not confirmed. The addon reads both the instance type and the PvP API, so either answer is enough.
- The curve probe is not a path that the game documents. The game may close it. Strategy A, strategy C, the status block, and the probe command are the way back.
- A Raid line from addon code is untested on the live realms. A Party line is known to work in the open world and inside a dungeon.
