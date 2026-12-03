# Offline tests

The offline suites run the addon without the game. They load the addon the way the game loads it. They turn the knobs of a simulated world, fire game events, and move the clock. They type slash commands and read what the addon did. Run every command from the repository root.

## Run the suites and luacheck

You need Lua 5.1 and luacheck. If your machine has neither, Docker runs the same work. These are the commands of the CI workflow, with the two images the CI workflow uses:

```sh
docker run --rm -v "$PWD:/w" -w /w nickblah/lua:5.1 lua tests/runtime.lua
```

Every suite and luacheck in one command:

```sh
set -e; for suite in runtime simulation context manareader manamonitor announcer death resurrecting options commands manifest; do docker run --rm -v "$PWD:/w" -w /w nickblah/lua:5.1 lua "tests/$suite.lua"; done
docker run --rm -v "$PWD:/w" -w /w pipelinecomponents/luacheck luacheck dist/HealerOOM
```

The local shell does not stop at the first failure, so the loop starts with `set -e`. GitHub Actions stops by itself.

Luacheck reads `.luacheckrc` at the repository root. It checks the addon code in `dist/HealerOOM/` with the Lua 5.1 standard and a list of allowed globals. A global that the list does not name fails the build. The tests are not checked by luacheck.

Luacheck does **not** enforce the Lua 5.1 syntax. It accepts `//`, bitwise operators, and `goto` under `std = "lua51"`. Only the Lua 5.1 interpreter catches them. So two rules hold for every ticket. The shared loader must load every file of the manifest. And the manifest suite must fail when a listed file does not compile. Keep both true when you add a file.

## The suites

| Suite | What it covers |
| --- | --- |
| `runtime.lua` | The entry point: the addon table, the defaults after a fresh login, the fallback to the default for a wrong saved value, the setters, the account-wide table, the quiet load, and the poll timer. |
| `simulation.lua` | The headless game simulation itself: secrets, the clock, frames, the layout engine, the curves, the event furnace, the chat recorder, the group, the instance, the game messages, the cast in progress, the absent APIs, slash commands, add-on metadata, the count of the reads of the mana, the settings spy, the show and hide scripts, and the widgets of the options page. A failure here is a failure of the simulation, not of the addon. |
| `context.lua` | The gates: every gate in the order of the specification, the first failing gate, the three group types as exact matches, the role as the only healer test, the battleground and arena rules, the only-in-instance option, the channel, the lockdown, the alive gate, and gate 9 with and without an answer from the mana reader. |
| `manareader.lua` | The mana reader: strategy A when the numbers pass the guard, every predicate at its boundary, strategy B through the curve probe when the layout channel verifies, strategy C by name, by text, and by number, only in combat, once in 60 seconds, the re-test after combat, the state line and the answer for gate 9, the exact percent while the page-shown switch is on, the output of the probe command for every strategy state, and that no path touches a secret number. |
| `manamonitor.lua` | The mana lines: low mana at or below the threshold and above zero, out of mana below its threshold and above zero, nothing at exactly zero, the double crossing, the re-arm at the threshold plus ten, the same line at most once in 30 seconds, three seconds between any two lines, the drop of a waiting line, combat, gate 9, how many predicates a poll asks, the line from a failed cast under strategy C, and the curve probe under strategy B. |
| `announcer.lua` | The queue and the send: the routing to Party, Raid, and a custom channel, the three-second spacing, the drop of a line that is too old or no longer true, with the reason its check names, the drop with a reason on an unavailable channel, under lockdown, with the restriction state above zero, and on a refused send, the priority by pairs and with all four lines waiting, the call-back on send, the repeat gap of a mana line, and that Say is never used. |
| `death.lua` | The death line: once per death, again after the player is alive, the suppression and the clearing of the other lines while dead, and no line when any gate fails. |
| `resurrecting.lua` | The resurrecting line: the record at cast sent and the line at cast start within two seconds, the spell ID list and the name fallback, the target change after the cast sent, the hidden recipient with the dead player who is the target or "a group member", the self-resurrect that is not on the list, the end of a cast that sends no correction, the waiting line dropped when its cast ends inside the wait, a line for every cast start, `%t` at every occurrence and in no other message, and the cast events of another unit. |
| `options.lua` | The options page: the registration through the settings API, with the retry on PLAYER_LOGIN; the rows in the order of the specification, each with its note; the saved values shown; every control writing through the setters; the drop-downs through the menu utility; the name box only for a custom channel; the sliders; the message boxes with the grey hint; the status block for each failing gate; the exact percent only while the page is shown; the two-click reset; the macro text; and the version. |
| `commands.lua` | The chat commands: `/oom` and `/healeroom` as one command, the bare command opening the page, on, off, status, test, probe, now, help, and the unknown word. |
| `manifest.lua` | The shipped folder: every directive of the specification, the one saved variable, no icon, no dependency, the file order, no stray file, and that only the Announcer mentions the chat-send API. |

Later tickets add their suites to the list in the CI workflow, to this table, and to the loop above.

## How to write a suite

A suite is a plain Lua script. It starts with a comment that says what the suite covers. Then it starts a session, drives it, and asserts on what the player would see. One scenario is one `assert` with a plain-English message, then one line of progress:

```lua
local game = dofile('tests/addon.lua')()
game.player.role = "HEALER"
game.group:SetParty(5)
game:Login()
game:Fire("PLAYER_DEAD")
game:Advance(0.5)   -- the Announcer sends on the next poll
assert(game.chat.sent[1].text == "Healer has died.", 'the group must hear of the death')
print('ok - the group hears of the death')
```

The rules of a good test come from the specification:

- Assert on what the player sees: the lines the addon sends, the lines it prints, the saved table, what the options page shows. Do not reach into a module.
- Take every expected value from the specification. Write it as a literal. Never compute it the way the code computes it.
- One scenario, one idea. A new session is cheap: `dofile('tests/addon.lua')()` starts one, and every scenario can have its own.

`print` is faked. A line that starts with `ok - ` goes to the terminal. Any other printed line goes into the printer of the session, because it is what the addon printed. To debug a suite, write to the terminal with `io.write` or `io.stderr:write`.

## The one seam: the headless game simulation

The project tests through one seam. `tests/addon.lua` starts a simulated client session:

```lua
local game = dofile('tests/addon.lua')()
```

The session does what the client does at a login, in order:

1. It installs the fakes of the game services. One file under `tests/fake/` fakes one service.
2. It starts fresh. The addon table and the saved table of an earlier session are gone.
3. It runs every file of the manifest, in manifest order. Each file gets the addon name as its first vararg and the same private table as its second.

The returned `game` is the handle of the session. It holds the knobs of the world and the recorders of what the addon did.

A scenario that needs a knob, a missing event, or a missing API **during the load** passes a setup function. It runs after the fakes and before the addon files:

```lua
local game = dofile('tests/addon.lua')(function(world) world:RemoveEvent("ADDON_LOADED") end)
```

### Log in and hand the saved table over

The game hands the saved variables over when `ADDON_LOADED` fires. Before that, `HealerOOMDB` is nil.

```lua
local game = dofile('tests/addon.lua')()
HealerOOMDB = { enabled = false }   -- a saved session; leave it out for a fresh install
game:Login()                         -- fires ADDON_LOADED for HealerOOM, then PLAYER_LOGIN
```

`game:Login(saved)` also takes the table as an argument: `game:Login({ enabled = false })` sets `HealerOOMDB` and then fires the two events. Read `HealerOOMDB` after the login to see what the addon made of it. The addon fills the table in place, so the table you passed is the table you read.

### Fire events

```lua
game:Fire("ADDON_LOADED", "HealerOOM", false)
game:Fire("UNIT_SPELLCAST_START", "player", "cast-1", 2006)
```

`game:Fire(event, ...)` delivers the event to every frame that registered for it, in creation order, with the frame, the event, and the payload. A unit event reaches a frame that used `RegisterUnitEvent` only for the units it named. An error in a handler reaches the suite.

The addon is loaded in every session, and it listens for the events of the specification: `ADDON_LOADED`, `PLAYER_LOGIN`, `PLAYER_DEAD`, `PLAYER_ALIVE`, `PLAYER_UNGHOST`, `PLAYER_REGEN_ENABLED`, `UI_ERROR_MESSAGE`, `ROLE_CHANGED_INFORM`, `GROUP_ROSTER_UPDATE`, and the seven cast events, from `UNIT_SPELLCAST_SENT` to `UNIT_SPELLCAST_SUCCEEDED`. So `game:Listens` answers for the addon too, and a scenario about the furnace alone uses event names of its own, as `simulation.lua` does.

| Call | Answer |
| --- | --- |
| `game:Listens(event)` | True when any frame registered for the event. |
| `game:UnitListens(event, unit)` | True when any frame would receive the event for that unit. |
| `game:RemoveEvent(event)` | The client raises when addon code registers the event, as on a build that lacks it. |
| `game:RestoreEvent(event)` | The event registers again. |

Use `RemoveEvent` to prove that the addon registers through a protected call. Pass it in the setup function, so that the addon loads without the event.

### Move the clock

```lua
game:Advance(3.5)
```

The session starts at `GetTime() == 0`. `game:Advance(seconds)` runs every timer and ticker that falls due, in order, and sets the clock to each due moment before the callback runs. `C_Timer.NewTicker(interval, callback, iterations)`, `C_Timer.NewTimer(duration, callback)`, and `C_Timer.After(duration, callback)` exist. The callback of a ticker and of a timer receives its handle, with `Cancel()`, `IsCancelled()`, and `Invoke()`. The clock also drives `time()`.

The addon has one ticker of its own. It polls every 0.5 seconds from `PLAYER_LOGIN`, and the Announcer sends on a poll, never between two: a request raised at any moment goes out on the next poll, when the gates pass and three seconds passed since the last line. So a scenario advances the clock by at least half a second before it reads the recorder, and it writes the time it expects as a literal. When the login happens at time zero, the polls fall on the half seconds: 0.5, 1.0, 1.5, and so on.

The modules receive a poll in the order in which their files load: Context, the ManaReader, the ManaMonitor, and the Announcer. So in one poll the monitor raises its line before the Announcer looks at the queue.

### Read what the addon sent and printed

```lua
game.chat.sent[1]      -- { text = "Healer has died.", type = "PARTY", target = nil, at = 0.5, n = 1 }
game:SentTexts()       -- the texts, in order
game.printed[1]        -- { text = "Healer OOM: status", via = "chat frame", at = 0.5 }
game:Printed()         -- the printed texts, in order
```

`game.chat.sent` keeps every call of `C_ChatInfo.SendChatMessage`: the text, the chat type, the target for a custom channel, the order, and the time. `game.printed` keeps every line of `print` and of `DEFAULT_CHAT_FRAME:AddMessage`, with the path it took and the time. `game.chat.addonSent` keeps any addon message, which the addon must never send.

### The secrets

On the Forever client, the mana of the player comes back as a secret value, even out of combat. Addon code may store a secret, pass it on, and put it into text. It may not do arithmetic on it, compare it with a value of its own type, look inside it, call it, or loop over it.

```lua
local name = game.secret:Wrap("Tank")   -- a secret that holds "Tank"
game.secret:Plain(name)                 -- "Tank"; the suite alone may read it
game.secret:Is(name)                    -- true; issecretvalue(name) is true as well
```

A secret raises on arithmetic and on every order comparison: `<`, `>`, `<=`, and `>=`. It raises on `==` with another secret, on a field access, on a call, and on `tonumber`. It raises on `pairs`, `ipairs`, and `next`, and on a numeric `for` up to it.

`type()` answers the real type of a secret. `tostring`, `..`, and `string.format` give a secret text. A truth test is allowed, as the client allows it for a secret that is not a boolean.

Three things stay silent in plain Lua 5.1, and the client raises on all three. `secret == plainValue` answers false. `#secret` answers 0. And a secret works as a table key. The fakes cannot close that gap. Write addon code that never does the three. Say so in the suite when a scenario depends on it.

### The knobs

Each knob is a field of `game`. Set it, then fire the event or advance the clock that makes the addon look.

**Mana** (`game.mana`, in `tests/fake/unit.lua`)

| Knob | Default | Meaning |
| --- | --- | --- |
| `current` | 50000 | `UnitPower("player", 0)` |
| `max` | 100000 | `UnitPowerMax("player", 0)` |
| `secret` | `true` | The mana comes out as a secret. `false` gives a plain number, as on a realm that shows it: strategy A. |
| `maxSecret` | `false` | The maximum comes out as a secret. On Forever the maximum of the player is normally plain. |
| `hasMana` | `true` | `UnitHasPowerType("player", 0)` |
| `reads` | `0` | How often the addon asked for the player's mana, by `UnitPower("player", 0)`. Read it before and after a window of polls to prove how many predicates the addon asked for. |
| `percentReads` | `0` | How often the addon asked for the mana in percent, by `UnitPowerPercent("player", 0)`, with or without a curve. Under strategy B a predicate is one such ask. |

`UnitPowerPercent("player", 0)` answers the mana in percent, secret when the mana is secret. A curve as the fourth argument takes the percent as a fraction from 0 to 1 and answers in its place, secret as well: the game evaluated the curve on the mana. `C_CurveUtil` and `Enum.LuaCurveType` come from the curve fake, in `tests/fake/curve.lua`. A step curve snaps: an input answers the value of the last point at or left of it, so a point is the boundary of its two values. Addon code may not hand a secret to a curve, so `SetType`, `AddPoint`, and `Evaluate` raise on a secret argument. `game.curves.made` counts the curves made, and `game.curves.all` lists them, so a suite can prove one curve per predicate.

The mana reader tests itself on `PLAYER_LOGIN`, so a scenario that needs strategy A sets `secret` to `false` before the login, in the setup function of the session. A secret mana is the default. Under it strategy B is at work when the layout channel answers plain widths, which is the default of the simulation. Strategy C is at work when the channel is closed:

```lua
local game = dofile('tests/addon.lua')(function(world) world.layout.secret = true end)
```

**The player, the target, and other units** (`game.player`, `game.target`, `game.units.<token>`, in `tests/fake/unit.lua`)

| Field | Default | Meaning |
| --- | --- | --- |
| `role` | `"NONE"` | `UnitGroupRolesAssigned`: `"HEALER"`, `"TANK"`, `"DAMAGER"`, or `"NONE"`. |
| `dead`, `ghost` | `false` | `UnitIsDead`, `UnitIsGhost`, `UnitIsDeadOrGhost`: the life state. The addon follows the events `PLAYER_DEAD`, `PLAYER_ALIVE`, and `PLAYER_UNGHOST`, and reads the life state once, on `PLAYER_LOGIN`, to learn whether the player was already dead. Set the knobs to keep the world coherent with the events a scenario fires. |
| `inCombat` | `false` | `InCombatLockdown()` and `UnitAffectingCombat`: the combat state. |
| `name` | `"Healer"` | `UnitName`. Store `game.secret:Wrap("Tank")` to hide a name. |
| `exists`, `isPlayer` | `true` | `UnitExists`, `UnitIsPlayer`. `game.target.exists` is `false` until a scenario gives a target. |

Make another unit with `game.units.party1 = { exists = true, name = "Tank" }`.

The resurrecting line looks at `game.target` when the client hides the recipient of a cast. The target is named only when it exists, is a player, and is dead or a ghost, and when `name` is plain. Otherwise the line says "a group member".

**The group** (`game.group`, in `tests/fake/group.lua`)

| Call or field | Meaning |
| --- | --- |
| `game.group:SetSolo()` | No home group. |
| `game.group:SetParty(n)` | A home party of `n` players. |
| `game.group:SetRaid(n)` | A home raid of `n` players. |
| `game.group:SetInstance(kind, n)` | An instance group, as a dungeon finder or a battleground makes it: `"party"` or `"raid"`. |
| `game.group:LeaveInstance()` | The instance group ends. |
| `game.group.pets` | The pets around. They never count: `GetNumGroupMembers()` has no pet argument on Forever and counts players. |

`IsInGroup()` and `IsInRaid()` without an argument answer for the instance group when there is one, and for the home group otherwise. With `LE_PARTY_CATEGORY_HOME` or `LE_PARTY_CATEGORY_INSTANCE` they answer for that group. An arena group is a raid to `IsInRaid()`.

**The instance** (`game.instance`, `game.pvp`, in `tests/fake/instance.lua`)

| Call or field | Meaning |
| --- | --- |
| `game.instance:Enter(type, name)` | The player enters an instance of a type: `"party"`, `"raid"`, `"pvp"`, `"arena"`, or `"scenario"`. |
| `game.instance:Leave()` | The player is in the open world: type `"none"`. |
| `game.pvp.battleground` | `C_PvP.IsBattleground()`. Default `false`. |
| `game.pvp.arena` | `C_PvP.IsArena()`. Default `false`. |

`IsInInstance()` answers whether, and the type. `GetInstanceInfo()` answers the fields of `game.instance`, with the name and the type first.

**Chat** (`game.chat`, in `tests/fake/chat.lua`)

| Knob | Default | Meaning |
| --- | --- | --- |
| `lockdown` | `false` | `C_ChatInfo.InChatMessagingLockdown()`. |
| `restriction` | `0` | `C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType.Chat)`: `0` Inactive, `1` Activating, `2` Active. |
| `refuse` | `false` | How the game refuses a send: `"blocked"` fires `ADDON_ACTION_BLOCKED` for this addon during the call, `"forbidden"` fires `ADDON_ACTION_FORBIDDEN`, `"error"` raises. A refused send leaves no line in the recorder. |
| `joined` | `{}` | The custom channels the player is in. `game.chat:Join("healercd")` and `game.chat:Leave("healercd")` change it. |

The lockdown and the restriction state are answers, not enforcement. The addon must drop its line itself, and the recorder shows whether it did. `GetChannelName(name)` answers the id of a channel, and `0` when the player is not in it.

`Enum.AddOnRestrictionType.Chat` is `5`, and `Enum.AddOnRestrictionState` is `Inactive = 0`, `Activating = 1`, `Active = 2`. During `ADDON_RESTRICTION_STATE_CHANGED`, `C_RestrictedActions.IsAddOnRestrictionActive()` answers `false`, as the client documents: use the payload of the event.

**Casts** (`game.units.<token>.casting`, `game.spells`, in `tests/fake/cast.lua`)

While a unit casts a spell, `UnitCastingInfo(token)` answers the cast in progress: the name of the spell first, and the cast ID and the spell ID among the rest. A unit casts when its record has a `casting` field, and the field is gone when the cast ends.

| Knob | Meaning |
| --- | --- |
| `game.player.casting = { castID = "cast-1", spellID = 2006 }` | The unit casts. `UnitCastingInfo` answers `"Resurrection"` for this record, because the spellbook names the spell at that ID. `nil` answers nothing. |
| `casting.name` | A name of the record's own. It wins over the spellbook, and it may be a secret: `game.secret:Wrap("Revive")`. |
| `game.spells[777] = "Revive"` | The spellbook of the simulation, by spell ID. The five resurrection spells sit at the IDs of the client: 2006, 7328, 2008, 20484, and 50769. A spell the book does not know answers no name. |

The fake does not follow the cast events. A suite fires them as the client does, with the unit first, and keeps the `casting` field coherent with them. `UNIT_SPELLCAST_SENT` carries the recipient, then the cast ID and the spell ID. `UNIT_SPELLCAST_START`, `UNIT_SPELLCAST_STOP`, `UNIT_SPELLCAST_INTERRUPTED`, `UNIT_SPELLCAST_FAILED`, `UNIT_SPELLCAST_FAILED_QUIET`, and `UNIT_SPELLCAST_SUCCEEDED` carry the cast ID and the spell ID. The client can hide the recipient, so a suite hides it with `game.secret:Wrap("Tank")`.

**The game messages** (`game.messages`, in `tests/fake/messages.lua`)

When a cast fails, the client fires `UI_ERROR_MESSAGE` with the type of the error and its text. `GetGameMessageInfo` answers the name of the global string behind a type, and nothing for a type it does not know. The global strings and the `LE_GAME_ERR` numbers are globals of the session.

| Knob | Meaning |
| --- | --- |
| `game.messages.errors` | The error types the client knows, by number: `{ name = "ERR_OUT_OF_MANA", text = "Not enough mana" }`. A suite adds or moves a type, as a patch does. |
| `game.messages.calls` | How often `GetGameMessageInfo` was asked. |

A suite fires the event as the client does:

```lua
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
```

The numbers and the texts are facts of the client, not of the addon. The addon reads the globals and holds no number of its own. `game:RemoveApi("GetGameMessageInfo")`, `game:RemoveApi("ERR_OUT_OF_MANA")`, and `game:RemoveApi("LE_GAME_ERR_OUT_OF_MANA")` take the ways to know the error away, one by one.

**An API that a build may lack**

```lua
game:RemoveApi("C_PvP")
game:RemoveApi("C_ChatInfo.InChatMessagingLockdown")
game:RestoreApi("C_PvP")
```

### Frames and the layout engine

`CreateFrame` makes a frame of the asked type. A named frame becomes a global, as in the client. A new frame starts shown. The frame class is `game.Frame`; add a method there when addon code needs one.

```lua
local tip = CreateFrame("GameTooltip", "HealerOOMProbe", UIParent, "SecureFrameTemplate")
tip:IsProtected()                 -- true: the frame is on the secure template
local text = tip:CreateFontString(nil, "OVERLAY", "GameTooltipText")
text:SetText(game.secret:Wrap(50)) -- the text takes a secret
text:GetText()                     -- raises from then on: the client refuses the read
tip:SetPadding(1, 2, 3, 4)         -- right, bottom, left, top
tip:GetPadding()                   -- 1, 2, 3, 4
tip:Show()                         -- a hidden frame has no layout
tip:GetWidth()                     -- the width the layout engine computes
```

The layout engine is its own fake, in `tests/fake/layout.lua`. It computes the width of a frame from the text of its font strings and its padding. `game.layout.Width(frame)` is the function, and a suite may replace it. `game.layout.charWidth` is the width of a character. `game.layout.secret = true` makes every width a secret, which is how the client closes the layout channel: the curve probe of the mana reader cannot work then. A frame with `SetWidth` answers that width. A hidden frame without a width of its own answers `0`.

| Knob | Default | Meaning |
| --- | --- | --- |
| `game.layout.charWidth` | `7` | The width of a character of every text. `0` makes every text as wide as no text, so the widths of two texts cannot be told apart. |
| `game.layout.secret` | `false` | Every width comes back as a secret. The client closed the layout channel. |
| `game.layout.keepText` | `{}` | The names of frames whose font strings keep their text when a secret text is written to them. The write raises nothing and does not take. A plain text is written as usual. |
| `game.layout.skew` | `{}` | How far off the computed width of a frame is, by frame name. A font that only that frame uses would do that. |

The mana reader makes two protected tooltips. `HealerOOMManaAnswer` carries the reading of the curve probe, and `HealerOOMManaEcho` acknowledges it. A suite that needs a fault on one of them names it in a knob:

```lua
game.layout.keepText.HealerOOMManaAnswer = true   -- the frame keeps the marker
game.layout.skew.HealerOOMManaEcho = 3            -- the echo answers a width that is 3 off
```

A frame that took a secret has `HasSecretValues() == true`, and `SetToDefaults()` clears it.

`Show()`, `Hide()`, and `SetShown(flag)` fire the `OnShow` and `OnHide` scripts of a frame, once per change. A child that is shown in its own right hears them too when its parent changes. A frame that is created shown hears nothing. `SetParent(frame)` moves a frame from one parent to another, and `IsVisible()` follows the chain of parents.

A template the build lacks makes `CreateFrame` raise, as the client does for an unknown frame type. The templates the fakes know are in `game.templates`. `game:RemoveTemplate(name)` takes one away for a scenario, and `game:RestoreTemplate(name)` brings it back. The options service adds the widget templates to the list: `UICheckButtonTemplate`, `UIPanelButtonTemplate`, `InputBoxTemplate`, `WowStyle1DropdownTemplate`, and `WowStyle2DropdownTemplate`.

A font string keeps its colour (`SetTextColor`, `GetTextColor`), its font object (`SetFontObject`, `GetFontObject`), its wrap flag, its justification, and a height or a width of its own. The fonts of the client exist as plain tables: `GameFontNormal`, `GameFontHighlight`, `GameFontNormalLarge`, and `GameFontHighlightSmall`. So a suite can ask which font a text uses.

### The options page

The page of the addon is a canvas that the game registers through the settings API. `game:ShowPage(frame)` does what the options window does when the player opens the category: it re-parents the frame to `game.settingsCanvas`, anchors it on all sides, shows it, and calls `OnRefresh`. `game:HidePage(frame)` does what leaving the category does: the frame loses its parent, its anchors, and its shown state. The page is the global `HealerOOMOptions`.

**The settings API** (`game.settings`, in `tests/fake/options.lua`)

| Field or call | Meaning |
| --- | --- |
| `game.settings.calls` | Every call of the settings API, in order: `{ name, args, count, at }`. `name` is the function, `args` the arguments, `count` how many were passed, and `at` the time. |
| `game.settings.categories` | The categories registered under AddOns. |
| `game.settings.fail` | The name of one function that raises, as the client does when it refuses a call. `nil` sends every call through. |
| `game.settings.legacy` | How often one of the old interface-options functions was called. The functions exist and count. The addon must leave the count at zero. |

`Settings.RegisterCanvasLayoutCategory(frame, name)` answers a category with `GetID()` and `GetName()`, and each category gets its own id. `Settings.RegisterAddOnCategory(category)`, `Settings.OpenToCategory(id, element)`, and `Settings.GetCategory(name)` record their call. `game:RemoveApi("Settings")` takes the whole API away for a session, as a build without it would.

**The widgets** (`tests/fake/options.lua`)

A frame of a widget type gets the methods of that widget. A suite finds the rows as the player reads them: the row frames are the children of the page, in order, and each row holds its texts and its controls.

| Widget | Calls of a suite |
| --- | --- |
| Check box | `check:Click()` flips the box first and fires `OnClick` after, as the client does. `GetChecked()` answers `true` or `false`. |
| Button | `button:GetText()`; `button:Click()` fires `OnClick`. |
| Slider | `slider:SetValue(value)` stores the value inside the range and fires `OnValueChanged(self, value)`. The fields `min`, `max`, `step`, `orientation`, and `thumb` answer what the page set. |
| Edit box | `box:SetText(text)` and `box:Type(text)` fire `OnTextChanged(self)`. `SetMaxLetters(n)` cuts every text at `n` letters. `GetTextColor()` answers the colour. `box:SetFocus()` and `box:ClearFocus()` fire `OnEditFocusGained` and `OnEditFocusLost`. |
| Drop-down button | `dropdown:Click()` opens the menu and runs the generator of `SetupMenu`. The menu is `dropdown.menu`: `radios` and `buttons`, each with `text`, `data`, `isSelected`, and `setSelected` or `callback`. `radio:Select()` runs the callback, makes the text of the button the text of the radio, and closes the menu. `dropdown:GenerateMenu()` builds the menu again and puts the text on the selection, as the client asks for after a change made outside the menu. `GetText()` answers the text of the selected radio, or the text of `SetDefaultText`. |
| Texture | `frame:CreateTexture(name, layer)`; `SetColorTexture`, `SetTexture`, `SetAllPoints`, `SetPoint`, `SetSize`. |

### Type slash commands

```lua
game:Slash("/oom status")
```

`SlashCmdList` exists in every session. `game:Slash(text)` matches the typed word against every `SLASH_<KEY><n>` global, without case, and runs the handler of the key with the rest of the line, as the client does. An unknown command raises.

### The surfaces on the namespace

The player sees a line in the chat, a printed line, or the page. A few answers of the addon are read through the namespace, because a suite wants the answer itself rather than the face the player sees. Each is a public surface with one shape:

| Call | Answer |
| --- | --- |
| `HealerOOM.Context.Evaluate(kind)` | The answer of Context for one announcement kind, a key of `HealerOOM.ANNOUNCEMENTS`: `allowed`, `firstFailing`, `reason`, the list `gates` of `{ n, name, ok, reason }` in the order of the specification, and the facts `role`, `groupSize`, `instanceType`, and `channel`. A gate's `ok` is `true` or `false`, and it carries its reason when it is `false`. |
| `HealerOOM.Context.ChannelAvailable()` | Whether the channel of the settings can be used, and the reason when it cannot. |
| `HealerOOM.Announcer.Request(kind, text, stillTrue, onSent)` | Raises a line the way a monitor does: the kind, the line, a function that answers whether the line is still true, and a function to call when the line went out. The last two are optional. The check answers `true` while the line is true. It answers `false` when the line is no longer true, and it may name the reason as its second value. The Announcer keeps that reason for the dropped line, and without one the reason is "it is no longer true". It answers whether the request was taken. A suite calls it when it needs a waiting line of a kind whose monitor does not raise one. |
| `HealerOOM.Announcer.Send(text, kind)` | Sends one line the way the manual announce will. The kind is optional, and a send that names it starts the 30-second repeat gap of that line. |
| `HealerOOM.Announcer.LastDrop()` | The last dropped line: `{ kind, text, reason, at }`, or `nil` when nothing was dropped. The status block and the status command read it. |
| `HealerOOM.ManaReader.Status()` | What the reader found when it last tested itself: `{ strategy, verified, state, detail }`. The strategy is `"A"`, `"B"`, `"C"`, or `nil` when none works. The state line is one short sentence for the status block and the probe command. The detail says why each strategy is out when none works, and is `nil` otherwise. |
| `HealerOOM.ManaReader.HasAnswer(kind)` | Gate 9 for one line: `true`, or `false` and the reason. |
| `HealerOOM.ManaReader.AtLeast(percent)` | Is the mana at or above a whole percent? `true`, `false`, or `nil` when the reader has no answer. |
| `HealerOOM.ManaReader.AboveZero()` | Is the mana above zero? `true`, `false`, or `nil`. |
| `HealerOOM.ManaReader.TakeFailedCast()` | `true` once for each failed cast that strategy C heard, and `false` from every other call. |
| `HealerOOM.ManaReader.SetPageShown(shown)` | Turns the switch of the exact percent. The options page calls it on show and on hide, and a suite calls it directly. |
| `HealerOOM.ManaReader.ExactPercent()` | The exact percent of the last search while the switch is on, or `nil` while it is off or when the strategy cannot answer. One search runs per poll while the switch is on. |
| `HealerOOM.ManaReader.SelfTest()` | Tests the strategies again and picks the first that is available. The reader does so at login and after combat; the probe command calls it. |
| `HealerOOM.Options.Open()` | Opens the options page through `Settings.OpenToCategory` on the numeric id of its category. Answers whether the call went through. The bare command calls it. |
| `HealerOOM.OnPoll(poller)` | Registers a function that receives every poll, with the time of the tick. The modules of the addon register theirs this way. |

The answer of Context is the one place that knows a gate failed; the recorder only knows that no line came. So the context suite reads the answer, and the death suite reads the recorder.

### Add-on metadata

`GetAddOnMetadata("HealerOOM", "Version")` answers from the manifest.

## Add a fake, a suite, or a file

- **A fake.** Put it in its own file under `tests/fake/`, grouped by game service, and list the file in `tests/fake/order.lua`. The loader never changes. A service may use what the services before it installed. Never copy a fake into a suite.
- **A suite.** Add `tests/<name>.lua`, add its name to the loop in `.github/workflows/ci.yml`, to the loop at the top of this file, and to the table of suites.
- **An addon file.** Add it to the manifest and to `FILES` in `tests/manifest.lua`, at its place in the order. The loader finds it by itself. A file that uses the addon name starts with `local ADDON_NAME, ns = ...`. A file that does not use the name writes `local _, ns = ...`, because luacheck reports an unused variable.

## What the tests cannot show

These tests run without the game. They do not show that the Forever client accepts the curve probe. They do not show that a line reaches Party or Raid chat inside an instance. And they do not show how the page looks.

Where the API notes say "likely" or "unknown", the fake follows the most likely signature. The addon must still reach that API through a type check and a protected call. The validation record holds the in-game checks.
