# Healer OOM 0.1.0: specification

Status: published as [issue #1](https://github.com/micfre/healer-oom/issues/1) with the label `ready-for-agent`. The work is broken into tickets #2 to #9. This copy is the reference that the tickets cite.

Terms in this document:

- Announcement: one of the four things the addon can report to the group: low mana, out of mana, death, and resurrecting.
- Line: the text that goes to the chat for one announcement.
- Gate: a condition that must be true before any line is sent. Every line passes all gates.
- Group type: the setting that picks the group situations in which the addon announces: Party, Full Party, or Raid.
- Channel: the chat destination: Party, Raid, or a custom channel.
- Episode: the time from a threshold crossing until the mana recovers past the re-arm point. A threshold announces once per episode.
- Re-arm point: the mana level at which a threshold can announce again. It is the threshold plus 10 points.
- Mana reader: the module that answers yes-or-no questions about the player's mana without reading a secret number.
- Predicate: a yes-or-no question about mana, such as "is the mana at or above 26 percent?".
- Strategy A, B, C: the three ways the mana reader finds an answer.
- Curve probe: strategy B. The game compares the mana with a step curve, and the addon reads the result through the layout of a protected tooltip frame.
- Mana monitor: the module that turns predicates into low-mana and out-of-mana episodes.
- Announcer: the module that queues, spaces, checks, and sends lines. It is the only module that sends chat.
- Context: the module that evaluates the gates.
- Status block: the part of the options page that says what the addon does and which gate fails.
- Manual announce: the command `/oom now`. It sends the out-of-mana line when the player presses a macro.
- Secret value: a value that the game hides from addon code. Addon code may pass it on, but it may not do arithmetic on it, compare it, or branch on it.

## Problem Statement

I heal in a group in World of Warcraft: Forever. When I run out of mana, die, or start a resurrection, my group does not know until I type it. Typing takes my attention away from healing.

Forever makes this hard for an addon. The game hides my own mana from addon code as a secret value, even outside combat. The game requires a key press for some chat types and refuses addon chat in some places. The old specialization functions do not exist on this client.

The addon "Stand and Announce (Healer)" shows that the announcements are possible. But it is closed, it is large, and it brings a minimap button and many alerts that I do not want. "Full Mana Forever" announces mana only, and it cannot see percentages. I want one small addon that does four things well and that I can read and change.

## Solution

Healer OOM is a small, open addon for the Forever client. It sends four lines to my group: "Healer is low mana.", "Healer is OOM.", "Healer has died.", and "Resurrecting %t.".

I reach every setting through the game's own options: Options, AddOns, Healer OOM. The page looks like the LayerSwap page: one row per setting, with a short note under each. There is no minimap button. The command is `/oom`.

The addon announces only when I am in a group, my assigned role is Healer, the group matches my chosen group type, and I am not in a battleground. One set of settings serves all my characters.

The mana reader is new code. It asks the game yes-or-no questions about my mana and reads the answers through the layout of a protected tooltip frame. If that path ever closes, the addon falls back to what the game documents, and the status block says what happens.

## User Stories

1. As a healer, I want to install one folder, so that the addon works without libraries or other addons.
2. As a healer, I want the addon to start enabled with all four announcements on, so that it works the first time I join a group.
3. As a healer, I want no minimap button, so that my minimap stays clean.
4. As a healer, I want no message in my chat frame when the addon loads, so that my chat stays quiet.
5. As a healer, I want all settings in the game's options under AddOns, so that I find them in the place I know.
6. As a healer, I want the addon to run on the Forever client only, so that it is tested on one client.
7. As a healer, I want the group to see "Healer is low mana." when my mana reaches my low-mana threshold, so that the group can slow down before I am empty.
8. As a healer, I want to set the low-mana threshold from 5 to 50 percent in steps of 5, so that it fits my class and my style.
9. As a healer, I want the low-mana threshold at 25 percent by default, so that I do not have to set it first.
10. As a healer, I want the group to see "Healer is OOM." when my mana falls below my out-of-mana threshold, so that the group knows I cannot heal.
11. As a healer, I want to set the out-of-mana threshold from 1 to 5 percent, so that it fits my cheapest heal.
12. As a healer, I want the out-of-mana threshold at 5 percent by default, so that the line comes at one to four percent.
13. As a healer, I want no mana line when my mana is exactly zero, so that a talent change does not send a false alarm.
14. As a healer, I want only "Healer is OOM." when my mana crosses both thresholds at once, so that the group gets one clear line.
15. As a healer, I want each line once per episode, so that the chat does not repeat.
16. As a healer, I want a threshold to announce again after my mana recovers 10 points above it, so that a second dry spell is reported.
17. As a healer, I want at least 30 seconds between two sends of the same line, so that a bouncing mana bar does not spam.
18. As a healer, I want at least 3 seconds between any two lines, so that the chat stays readable.
19. As a healer, I want a waiting line to be dropped when it is no longer true, so that nobody reads an old alarm.
20. As a healer, I want mana lines in combat and out of combat, so that the group also knows after a fight.
21. As a group member, I want to see the healer's low-mana line, so that I use my own cooldowns in time.
22. As a group member, I want to see the healer's out-of-mana line, so that I stop pulling.
23. As a healer, I want "Healer has died." when I die, so that the group knows at once.
24. As a healer, I want the death line once per death, so that it does not repeat while I lie dead.
25. As a healer, I want the death line to come again after I am alive and die again, so that each death is reported.
26. As a healer, I want no other line while I am dead, so that a dead healer's mana is not announced.
27. As a raid leader, I want the healer's death line, so that I can arrange a battle resurrection.
28. As a healer, I want "Resurrecting <name>." when I start a resurrection on another player, so that the player knows to wait.
29. As a healer, I want the name of the player I resurrect even when I change my target during the cast, so that the line is right.
30. As a healer, I want the addon to know the resurrection spells of all healing classes, so that it works for each of my healers.
31. As a healer, I want no line when I resurrect myself, so that the group hears only about other players.
32. As a healer, I want a line that says "a group member" when the game hides the name, so that the line still goes out.
33. As a healer, I want no "cancelled" line when my cast is interrupted, so that the chat stays short.
34. As a healer, I want a new line each time I start a resurrection, so that a second attempt is heard.
35. As a dead player, I want to see the resurrection line with my name, so that I do not release.
36. As a healer, I want announcements only when I am in a group, so that nobody sees them when I play alone.
37. As a healer, I want to choose the group type Party, so that the addon speaks in a party of any size and stays quiet in a raid.
38. As a healer, I want to choose the group type Full Party, so that the addon speaks only in a party of five.
39. As a healer, I want to choose the group type Raid, so that the addon speaks only in a raid.
40. As a healer, I want Party as the default group type, so that a dungeon group works at once.
41. As a healer, I want an option to announce only inside a dungeon or raid, so that open-world groups stay quiet.
42. As a healer, I want that option off by default, so that open-world groups hear the lines.
43. As a healer, I want no line in a battleground, ever, so that strangers never see the lines.
44. As a healer, I want a separate option for arenas, off by default, so that I can choose.
45. As a healer, I want announcements only when my assigned role is Healer, so that a damage role never sends healer lines.
46. As a healer, I want the role to be the only test, so that my talents and my class do not matter.
47. As a healer whose role is not set, I want the status block to tell me how to set it, so that I know why nothing comes.
48. As a healer, I want the role check to follow a role change at once, so that a new role works without a reload.
49. As a group member, I want lines only from a player whose role is Healer, so that I can trust the lines.
50. As a healer, I want Party as the default channel, so that my group sees the lines.
51. As a healer, I want Raid as a channel, so that a whole raid sees the lines.
52. As a healer, I want a custom channel with a name I type, so that a private channel can get the lines.
53. As a healer, I want a dropped line and a reason when the channel is not there, so that I know why nothing came.
54. As a healer, I want a dropped line and a reason when the game blocks addon chat, so that I am not surprised.
55. As a healer, I want no Say channel, so that I do not pick a channel that needs a key press.
56. As a healer, I want the reason in the status block, so that I can fix it without a forum post.
57. As a healer, I want to change each of the four messages, so that the lines sound like me.
58. As a healer, I want the default message back when I clear a box, so that I cannot lose a line.
59. As a healer, I want the default as a grey hint in an empty box, so that I know what comes.
60. As a healer, I want `%t` in my resurrection message to become the player's name, so that the line names the player.
61. As a healer, I want `%t` replaced every time it appears, so that my message works as I wrote it.
62. As a healer, I want line breaks removed and a limit of 120 characters, so that the line fits the chat.
63. As a group member, I want short plain lines, so that I read them fast.
64. As a healer, I want the page to look like the LayerSwap page, so that it feels like the rest of my addons.
65. As a healer, I want a master switch, so that I can turn everything off with one click.
66. As a healer, I want a note under each row, so that I know what a setting does.
67. As a healer, I want a channel drop-down and a name box that appears only for a custom channel, so that the page stays short.
68. As a healer, I want a group-type drop-down, so that I pick one of three.
69. As a healer, I want four check boxes, one per announcement, so that I pick what is sent.
70. As a healer, I want a slider for each threshold with its value in percent, so that I see the number.
71. As a healer, I want a message box under each announcement, so that the text sits next to its switch.
72. As a healer, I want a status block that says what the addon does and which gate fails, so that I can fix a problem myself.
73. As a healer, I want my exact mana percent in the status block, so that I can compare it with my mana bar.
74. As a healer, I want the page to read my settings from the saved table, so that it shows what is saved.
75. As a healer, I want every change to apply at once, so that I do not reload.
76. As a healer, I want a Reset button that asks for a second click, so that a stray click changes nothing.
77. As a healer, I want the version on the page, so that I can report it.
78. As a healer, I want the page to open from `/oom`, so that I reach it fast.
79. As a healer, I want the page to show the macro text `/oom now`, so that I can copy it into a macro.
80. As a healer, I want `/oom now` to send my out-of-mana message at once, so that I can send it with a key press when the game blocks addon chat.
81. As a healer, I want `/oom now` to print the reason when it cannot send, so that I am not left guessing.
82. As a healer, I want `/oom` and `/healeroom`, so that the command works even when another addon takes `/oom`.
83. As a healer, I want `/oom on` and `/oom off`, so that I can switch without the page.
84. As a healer, I want `/oom status` to print my settings and the first failing gate, so that I can check fast.
85. As a healer, I want `/oom test` to send one test line, so that I can check the channel in the game.
86. As a healer, I want `/oom probe` to print how the mana reader works on my client, so that I can report a problem with facts.
87. As a healer, I want `/oom help`, so that I see the commands.
88. As a healer, I want a hint toward help when I type an unknown word, so that I find the right one.
89. As a healer, I want the addon to know my mana without seeing the number, so that it works on Forever.
90. As a healer, I want the addon to use the plain mana number when the game shows it, so that it works on realms that allow it.
91. As a healer, I want the out-of-mana line from a failed cast when the main path is closed, so that the most important line still comes.
92. As a healer, I want death and resurrection lines even when the mana cannot be read, so that the addon is never dead.
93. As a healer, I want the status block to say which strategy is at work, so that I know what to expect.
94. As a healer, I want the addon to check its mana path at login and again when I leave combat, so that it recovers after a patch.
95. As a healer, I want little work per poll, so that my frame rate stays.
96. As a healer with several healers, I want one set of settings for all my characters, so that I set it once.
97. As a healer, I want my settings to survive a reload and a logout, so that I set them once.
98. As a healer, I want a wrong or old saved value to fall back to its default, so that the addon never starts broken.
99. As a maintainer, I want all code original, so that the project is clean under its license.
100. As a maintainer, I want a record that nothing was copied, so that the credits file is honest.
101. As a maintainer, I want offline Lua 5.1 tests through one seam, so that I find errors before I enter the game.
102. As a maintainer, I want continuous integration that runs the suites and luacheck in Docker, so that a bad commit never lands.
103. As a maintainer, I want the project under GPL-3.0-or-later on a public GitHub repository, so that anyone can read it.
104. As a maintainer, I want a validation checklist, so that the in-game checks are written down.
105. As a maintainer, I want a glossary and decision records, so that the terms and the reasons are kept.
106. As a contributor, I want plain English documents, so that I understand the project.
107. As a contributor, I want the local reference copies outside git, so that their licences stay untouched.

## Implementation Decisions

Target and packaging:

- The addon targets the Forever client. The interface number is 16001. Other clients are not supported and not detected.
- The installable folder is named `HealerOOM`. It is tracked in the repository under the distribution folder, the same way as Efficient Quests. There is no build step, no zip, and no release workflow.
- The manifest carries these directives: Title "Healer OOM", Author "micfre", Category "Combat", Version "0.1.0", Notes "Announces low mana, out of mana, death and resurrection to your group. /oom", and one saved variable, `HealerOOMDB`. There is no icon texture.
- The namespace is `HealerOOM`. Every file gets the same private namespace from the manifest's first vararg, the way the game hands it out.
- The code stays inside the Lua 5.1 subset of the client: no `goto`, no integer division, no bitwise operators, no `_ENV`. The only globals are the namespace, the saved variable, and the slash-command registration.

Announcement rules:

- Low mana fires when the percent is at or below the low-mana threshold and the mana is above zero. The percent is the floor of 100 times the mana over the maximum mana.
- Out of mana fires when the percent is below the out-of-mana threshold and the mana is above zero.
- Exactly zero mana never sends a mana line. The reason is a talent change, which can set the mana to zero. That state is no news for the group.
- When one poll crosses both thresholds, only the out-of-mana line is sent, and the low-mana threshold counts as announced for this episode.
- Each threshold announces once per episode. An episode starts when the threshold is crossed and ends when the mana reaches the re-arm point, the threshold plus 10 points, capped at 100.
- The same line is sent at most once in 30 seconds. Any two lines are at least 3 seconds apart.
- A line that waits for its turn is checked again before it is sent. It is dropped when it is no longer true or when it waited longer than 3 seconds.
- Mana lines are sent in combat and out of combat.
- Death sends once per death. The death announcement re-arms when the player is alive again. While the player is dead, the other announcements are suppressed and their waiting lines are cleared.
- Resurrecting is sent when a resurrection cast on another player starts. Every cast start sends again. An interrupted cast sends no correction.
- Priority when several lines wait: death first, then out of mana, then resurrecting, then low mana.

Gates, in this order. A line is sent only when every gate passes at the moment of sending:

1. The master switch is on, and the announcement's own switch is on.
2. The player is in a group. The home group is used: `IsInGroup()`.
3. The group matches the group type. The match is exact. Party means a party that is not a raid, of any size. Full Party means a party that is not a raid and has exactly five members, counted without pets. Raid means the player is in a raid, of any size.
4. The assigned role of the player is Healer: `UnitGroupRolesAssigned("player")` returns "HEALER". This is the only healer test. No class and no talent is read. The role is read again on every poll and on `ROLE_CHANGED_INFORM` and `GROUP_ROSTER_UPDATE`.
5. The player is not in a battleground. A battleground is an instance whose type is "pvp", or for which `C_PvP.IsBattleground()` returns true. An arena is an instance whose type is "arena", or for which `C_PvP.IsArena()` returns true. Arena lines pass only when the arena option is on.
6. When the "only in instance" option is on, the player is in an instance that is not a battleground and not an arena, unless the arena option is on.
7. The player is alive, except for the death line.
8. The channel is available, and the game does not block addon chat.
9. For mana lines, the mana reader has an answer.

Channel:

- The channel is Party, Raid, or Custom. Party is the default. Say is not offered because the client requires a key press for it.
- Party sends with the chat type PARTY. Raid sends with RAID and needs the player to be in a raid. Custom sends with the chat type CHANNEL to the saved channel name and needs the player to be in that channel. In a raid, PARTY reaches the player's subgroup, and the addon relies on that.
- A line is dropped, never queued, when the channel is not available, when `C_ChatInfo.InChatMessagingLockdown()` is true, when the restriction state for chat is above zero, or when the game refuses the send. The reason is kept for the status block and the status command.
- The Announcer is the only module that calls `C_ChatInfo.SendChatMessage`. The test command and the manual announce use the same send function. They skip the group, role, and instance gates, but not the channel and lockdown checks.

Messages:

- Each announcement has its own message. The defaults are "Healer is low mana.", "Healer is OOM.", "Healer has died.", and "Resurrecting %t.".
- A message is at most 120 characters. Line breaks are removed. An empty message falls back to its default, and the page shows the default as a grey hint in an empty box.
- `%t` is replaced by the player's name, at every occurrence, in the resurrection message only. No other wildcard exists.
- The name comes from the cast: `UNIT_SPELLCAST_SENT` for the player unit carries the recipient. When that value is hidden, the current target's name is used only when the target is a dead player at that moment. Otherwise the text "a group member" replaces `%t`.

Resurrection detection:

- The resurrection spells are known by spell ID: Resurrection 2006, Redemption 7328, Ancestral Spirit 2008, Rebirth 20484, and Revive 50769. The spell names are a fallback when the ID is not on the list.
- `UNIT_SPELLCAST_SENT` for the player unit records the recipient, the cast ID, and the spell ID. `UNIT_SPELLCAST_START` for the player unit, with the same cast ID and spell ID within 2 seconds, raises the announcement. The recipient is captured at that moment, so a later target change cannot change the line.
- Self-resurrection spells are not on the list, so they never announce.
- Cast stop, interrupt, failure, and success clear the record. No correction line is sent.

Mana reader. The reader answers predicates. It never reads a secret number:

- Strategy A, direct. `UnitPower("player", 0)` and `UnitPowerMax("player", 0)` are used when both pass the secret guard. Predicates are then plain arithmetic. This covers realms that show the numbers.
- Strategy B, curve probe, the primary path. For each predicate there is one step curve from `C_CurveUtil`, made once and kept. The reader passes the curve to `UnitPowerPercent` for the player's mana. The result is a secret number that the game computed. The reader writes it as text into a font string of a protected tooltip frame, sets the frame's padding to a value that carries a phase bit, reads the frame's width, and decodes the width against widths that it measured with plain numbers. A second protected tooltip frame acknowledges each probe, and the read-back must match. The encoding and the handshake are original work.
- Calibration runs out of combat with plain numbers. The widths for the answers must differ by more than a tolerance. When a width comes back as a secret, or when the answers cannot be told apart, strategy B is marked unavailable.
- Strategy C, failed cast. `UI_ERROR_MESSAGE` fires when a cast fails for mana. `GetGameMessageInfo` maps the error type to the name `ERR_OUT_OF_MANA`, with the global text and `LE_GAME_ERR_OUT_OF_MANA` as fallbacks. Strategy C is used only when A and B are unavailable, only in combat, and only for the out-of-mana line, at most once in 60 seconds.
- The reader tests itself at login, again when the player leaves combat, and on the probe command. While no strategy works, the death and resurrection lines still go out, and the status block says that the mana cannot be read.
- The predicates are: "mana at or above (L+1) percent", "mana at or above D percent", "mana above zero", and, while an episode is active, the two re-arm predicates. "Mana above zero" uses a curve whose threshold is below one point of mana. The monitor asks only for the predicates it needs.
- The addon polls every 0.5 seconds. The exact percent is a binary search over the "at or above" predicate. It runs only while the options page is shown, at most four times per second.
- Every value that the game may hide goes through a guard first. The addon never does arithmetic on, compares, or branches on a value that may be secret. Every API that the Forever documentation lists without a guarantee, or that may be absent, is reached through a type check and a protected call.

Modules. The module names are the names of their source files in the addon folder:

- Core owns the namespace, the constants, the saved table, the setters that validate every setting, and the poll timer. It loads and validates the saved table on `ADDON_LOADED`. A wrong value falls back to its default. There is no migration from other addons.
- Context evaluates the gates. It answers "may this line go out, and if not, why". It also gives the status block and the status command the list of gates with their results.
- ManaReader prepares and runs the three strategies and answers the predicates and the exact percent. It reports which strategy is active and whether it is verified.
- ManaMonitor turns the predicates into episodes and raises low-mana and out-of-mana requests. Each request carries a check that says whether it is still true.
- DeathMonitor raises the death request on `PLAYER_DEAD` and re-arms on `PLAYER_ALIVE` and `PLAYER_UNGHOST`. It answers whether the player is dead.
- ResMonitor raises the resurrecting request at cast start, with the captured name.
- Announcer holds one waiting request per announcement kind. Each tick it drops the expired and the no-longer-true requests, picks the one with the highest priority, passes it through Context, checks the 3-second spacing, and sends it. It records the reason of every dropped line. It offers the test send and the manual announce.
- Options builds the page on `ADDON_LOADED`, registers it, refreshes it from the saved table, and writes every change through the setters of Core.
- Commands registers `/oom` and `/healeroom` and runs the words.

Options page mechanics:

- The page registers through the modern settings API: `Settings.RegisterCanvasLayoutCategory` with the name "Healer OOM", then `Settings.RegisterAddOnCategory`. The command opens it with `Settings.OpenToCategory` on the category's ID. The old interface-options functions are not used on this client.
- The page is a canvas of hand-built rows in the LayerSwap style. A check row is a check box, a label, and one line of note in the normal font. A slider row is a label, the value in percent, one line of note, and a slider without a Blizzard template. The two drop-downs are drop-down buttons on the client's modern template, filled through the client's menu utility, and their labels show the current value.
- The rows, from top to bottom: the master switch; the channel drop-down with the channel name box for a custom channel; the group-type drop-down; the only-in-instance switch; the announce-in-arenas switch; the four announcement rows, each with its switch, its message box, and for the two mana rows its slider; the manual announce row with the macro text `/oom now`; the status block; the Reset button and the version.
- The status block shows the mana reader's strategy and state, the exact percent, the role, the group type and size, the instance type, the channel, and the first failing gate. When the role is not Healer, it says how to set the role in the group frames.
- Reset asks for a second click within 5 seconds. The second click puts every setting back to its default.
- Every change applies at once. Nothing needs a reload.

Commands:

- `/oom` with no word opens the options page. `/healeroom` is the same command.
- `on` and `off` set the master switch. `status` prints the settings and the first failing gate. `test` sends "Healer OOM test." to the channel. `probe` prints the strategy, the calibration widths, and the last reading of the mana reader. `now` sends the out-of-mana message. `help` lists the words. An unknown word points at help.
- The manual announce is made for a macro. The page shows the text `/oom now` for that purpose. There is no key-binding file.

Saved data. One account-wide table, `HealerOOMDB`, with these fields and defaults:

```
enabled = true
channel = "PARTY"            -- "PARTY" | "RAID" | "CUSTOM"
customChannel = ""
groupType = "PARTY"          -- "PARTY" | "FULL_PARTY" | "RAID"
onlyInInstance = false
announceInArenas = false
announceLowMana = true
announceOutOfMana = true
announceDeath = true
announceResurrect = true
lowManaThreshold = 25        -- 5 to 50, in steps of 5
oomThreshold = 5             -- 1 to 5
lowManaMessage = "Healer is low mana."
oomMessage = "Healer is OOM."
deathMessage = "Healer has died."
resurrectMessage = "Resurrecting %t."
```

Events the addon registers: `ADDON_LOADED`, `PLAYER_LOGIN`, `PLAYER_DEAD`, `PLAYER_ALIVE`, `PLAYER_UNGHOST`, `PLAYER_REGEN_ENABLED`, `UNIT_SPELLCAST_SENT`, `UNIT_SPELLCAST_START`, `UNIT_SPELLCAST_STOP`, `UNIT_SPELLCAST_INTERRUPTED`, `UNIT_SPELLCAST_FAILED`, `UNIT_SPELLCAST_FAILED_QUIET`, `UNIT_SPELLCAST_SUCCEEDED`, `UI_ERROR_MESSAGE`, `ROLE_CHANGED_INFORM`, `GROUP_ROSTER_UPDATE`, `ADDON_RESTRICTION_STATE_CHANGED`. Each registration goes through a protected call, because some events may be absent on a given build.

Repository, licence, and records:

- The repository mirrors Efficient Quests: the installable folder under the distribution folder, offline Lua 5.1 suites in a tests folder with a shared loader and fakes of the game services, a luacheck configuration with the Lua 5.1 standard and a list of allowed globals, a continuous integration workflow that runs the suites and luacheck in Docker, a `.gitattributes` with LF for Lua, Markdown, and manifest files, and a `.gitignore` that keeps the local reference copies, build output, and tooling folders out of git.
- The licence is GPL-3.0-or-later. The credits file records that nothing was copied, and that Stand and Announce and LayerSwap were consulted for behaviour only. Both are all rights reserved, so no code, text, or asset comes from them.
- The repository is public on GitHub under the owner's account, on the `main` branch, with conventional commit subjects.
- The documents are the readme, the contribution guide, the glossary, the credits file, the agent instructions, this specification, an installation guide, a validation record, and the agent documents for the issue tracker and the triage labels. Every Markdown file is written in plain English: short sentences, active voice, one idea per sentence.
- Four decision records are added. The first records the options page through the modern settings API with canvas rows. The second records the curve-probe mana reader with the documented fallbacks. The third records the healer detection by assigned role only. The fourth records the channel and group-type rules: no Say, custom kept, exact group-type match, and drop instead of queue.
- The addon is English only. Strings live in the code, and there is no locale layer.

## Testing Decisions

A good test inspects behavior that a player or a maintainer can see. It does not test how the code reaches that behavior. It must keep passing when the code inside a module changes but the behavior stays the same.

The project uses one seam: the headless game simulation. A test loads the addon the way the game loads it, in the order of the manifest, with only the game services replaced. The test then turns the knobs of the simulated world, fires game events, advances the clock, types the slash commands, and clicks the options page. It asserts on what the player sees.

The knobs of the simulated world: the player's mana, which the fake returns as a secret-tagged value on which arithmetic raises and for which `issecretvalue` is true; the shape of the group; the assigned role; the instance type; the availability of each channel; the chat lockdown flag; the life state; the combat state; and the clock.

The fake layout engine computes the width of a protected tooltip frame from the text of its font strings and its padding, so the curve probe can run headless. A switch makes the widths secret, so the tests can close the probe and watch the fallback.

The assertions: the exact chat lines that the addon sends, with text, chat type, target, order, and timing; the lines that the status, probe, and help commands print; the contents of the saved table; what the options page shows, including the text of the status block; and the registration and open calls to the settings API.

These behaviors need tests, one suite each:

- Runtime: the addon table, the defaults after a fresh login, the fallback to defaults for a wrong saved value, and the account-wide table.
- Context: every gate in order, the three group types as exact matches, the role gate with each role value, the battleground and arena rules, the only-in-instance option, the channel availability, the lockdown, and the alive gate.
- Mana reader: strategy A when the numbers pass the guard, strategy B when the layout channel verifies, strategy C when both are unavailable, the calibration failure that marks B unavailable, every predicate at its boundary, the exact percent while the page is shown, the re-test after combat, and the output of the probe command.
- Mana monitor: the low-mana and out-of-mana triggers, the zero rule, the double crossing, the re-arm at the threshold plus 10, the 30-second repeat gap, and the lines in and out of combat.
- Announcer: the priority order, the 3-second spacing, the drop of a line that is no longer true or too old, the drop with a reason on an unavailable channel, on lockdown, and on a refused send, the custom channel routing, and that no other module sends chat.
- Death: once per death, the re-arm when alive again, the suppression of the other lines while dead, and the cleared waiting lines.
- Resurrecting: the record at cast sent, the line at cast start, the spell ID list and the name fallback, the target change after the start, the hidden recipient with the dead-player fallback and the "a group member" fallback, the ignored self-resurrection, the interrupt without a correction, and the line for each new cast.
- Options: the page in the settings API, the rows in their order, the saved values shown, every control writing through the setters, the drop-downs through the menu utility, the name box only for a custom channel, the status block text for each failing gate, the exact percent while the page is shown, the two-click reset, and the macro text on the page.
- Commands: `/oom` and `/healeroom` as one command, the bare command opening the page, on, off, status, test, probe, now, help, and the unknown word.
- Manifest: the interface number, the title, the author, the category, the version, the saved variable, the order of the files, and the absence of stray files.

The existing suites of Efficient Quests are the prior art: the shared loader that runs the manifest order, the runtime, commands, options, and manifest suites, the widget fake, and the Docker commands of the continuous integration workflow. The new suites follow that pattern. Luacheck checks the addon code for accidental global variables against the Lua 5.1 standard.

The tests do not show that the Forever client accepts the curve probe, that it delivers a line to Party or Raid chat inside an instance, or how the page looks. The validation record holds the in-game checklist for these: the probe command in the open world and in a dungeon, a Party line in both, a Raid line, the role change from none to Healer, the arena instance type, the manual announce from a macro under lockdown, the recipient of a resurrection in combat, the talent change that sets the mana to zero, the death and resurrection cycle, the re-arm after drinking, the saved settings after a reload and on a second character, and the page that opens from the command. The record also holds screenshots of the page.

## Out of Scope

- A minimap button, an AddOn compartment entry, and a message in the chat frame at login.
- A Say channel, a Yell channel, an instance channel, and whispers.
- Mana recovered, drinking, aggro, low health, loss of control, cooldown used, and cooldown ready announcements. These are the extra alerts of Stand and Announce.
- A mana percent or any other wildcard in a message, and a message that shows the current percent.
- Healing detection by talents or by class. Talent trees are not read.
- Profiles per character, an import of settings from other addons, and a migration of old keys.
- A key-binding file, sounds, screen effects, a mana bar, and anything that draws on the screen besides the options page.
- Any action on the world: the addon never casts, targets, changes a role, or joins a channel.
- Other languages and a locale layer.
- Other clients than Forever.
- A build step, a zip, a release workflow, and publication on CurseForge or Wago.
- The breakdown of this work into tickets, and the order of the work. Both come later.
- A performance profile beyond the rule that the poll reads only the predicates it needs.

## Further Notes

- The curve probe is not a path that the game documents. The game may close it. The addon is built so that this closes one feature and not the addon: strategy A, strategy C, the status block, and the probe command are the way back.
- A Raid line from addon code is untested on the live realms at the time of writing. A Party line is known to work in the open world and inside a dungeon.
- The addon is not validated in the Forever client. This specification covers the behavior. The validation record tracks the in-game checks.
- The macro path for the manual announce exists because a key press is the one thing the client always accepts. Whether a macro may send under lockdown is one of the checks in the validation record.
- The arena instance type on Forever is not confirmed. The context gate reads both the instance type and the PvP API, so either answer is enough.
- This specification is published as a GitHub issue with the label `ready-for-agent`. A copy lives in the documents folder of the repository with a status line that names the issue.

