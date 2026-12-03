-- Death: "Healer has died." The DeathMonitor raises the death request on
-- PLAYER_DEAD and re-arms on PLAYER_ALIVE and PLAYER_UNGHOST, and the
-- line goes through the gates and the Announcer like every line. The
-- suite drives only what a player lives through: the life state of the
-- world, the events of the game, the clock, and the settings. It reads
-- the chat recorder and the printer.

local ADDON = dofile('tests/addon.lua')

-- A healer in a party of five in the open world, logged in at time zero.
-- The poll ticks at every half second from then.
local function world(saved, setup)
    local game = ADDON(setup)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login(saved)
    return game
end

-- A death, as the game tells it. The addon follows the events; the knobs
-- of the life state keep the world coherent with them.
local function die(game)
    game.player.dead = true
    game:Fire("PLAYER_DEAD")
end

-- The player is alive again: PLAYER_ALIVE, when a resurrect is accepted
-- before the release, and PLAYER_UNGHOST, when a ghost comes back.
local function revive(game, event)
    game.player.dead = false
    game.player.ghost = false
    game:Fire(event or "PLAYER_ALIVE")
end

-- The player releases to the graveyard: PLAYER_ALIVE, as a ghost.
local function release(game)
    game.player.dead = false
    game.player.ghost = true
    game:Fire("PLAYER_ALIVE")
end

local function unghost(game)
    game.player.ghost = false
    game:Fire("PLAYER_UNGHOST")
end

-- The group hears of the death once, on the first poll after it, in the
-- Party channel. The line does not come again while the player lies dead,
-- and nothing is printed to the player.
local game = world()
die(game)
assert(#game.chat.sent == 0, 'the line must wait for the poll')
game:Advance(0.5)
local sent = game.chat.sent
assert(#sent == 1, 'one death must send one line, not ' .. #sent)
assert(sent[1].text == "Healer has died." and sent[1].type == "PARTY" and sent[1].target == nil,
    'the line must be "Healer has died." in the Party channel, with no target')
assert(sent[1].at == 0.5, 'the line must go out on the first poll after the death, at 0.5')
game:Advance(60)
assert(#game.chat.sent == 1, 'the line must not come again while the player lies dead')
assert(#game.printed == 0, 'the addon must print nothing')
print('ok - the group hears of the death once, and not again while the player lies dead')

-- The line comes again after the player is alive and dies again. Each
-- death is reported.
game = world()
die(game)
game:Advance(0.5)
revive(game)
game:Advance(5)
die(game)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2, 'a second death must send a second line, not ' .. #sent .. ' lines')
assert(sent[2].text == "Healer has died." and sent[2].at == 6.0,
    'the second line must go out on the first poll after the second death, at 6.0')
revive(game)
game:Advance(5)
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 3 and game.chat.sent[3].at == 11.5, 'a third death must send a third line, at 11.5')
print('ok - the line comes again after the player is alive and dies again')

-- A ghost who comes back is alive too. The death announcement re-arms on
-- PLAYER_ALIVE, when the ghost rises, and on PLAYER_UNGHOST, when the
-- ghost returns; the next death is reported.
game = world()
die(game)
game:Advance(0.5)
release(game)
game:Advance(5)
unghost(game)
game:Advance(5)
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 2 and game.chat.sent[2].at == 11.0,
    'a death after a release and a return from the ghost must send the line again')
print('ok - the death announcement re-arms on PLAYER_ALIVE and on PLAYER_UNGHOST')

-- The line is the saved death message, and it goes to the channel of the
-- settings: Raid with the chat type RAID, and a custom channel by name.
game = world({ deathMessage = "I am dead." })
die(game)
game:Advance(0.5)
assert(game.chat.sent[1].text == "I am dead.", 'the line must be the saved death message')
game = world({ channel = "RAID", groupType = "RAID" })
game.group:SetRaid(8)
die(game)
game:Advance(0.5)
assert(game.chat.sent[1].text == "Healer has died." and game.chat.sent[1].type == "RAID",
    'the death line must go to the Raid channel in a raid')
game = world({ channel = "CUSTOM", customChannel = "healercd" })
game.chat:Join("healercd")
die(game)
game:Advance(0.5)
assert(game.chat.sent[1].type == "CHANNEL" and game.chat.sent[1].target == "healercd",
    'the death line must go to the custom channel, by name')
print('ok - the death line is the saved message, and it goes to the configured channel')

-- While the player is dead, no other line is sent, and the waiting lines
-- are cleared. The monitors of the mana and the resurrection lines come
-- with later tickets, so the suite raises their lines the way those
-- monitors will, through the request interface of the Announcer.
local game = world()
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
HealerOOM.Announcer.Request("LOW_MANA", "Healer is low mana.")
assert(#game.chat.sent == 1, 'the low mana line waits for its turn behind the out-of-mana line')
die(game)
local dropped = HealerOOM.Announcer.LastDrop()
assert(dropped ~= nil and dropped.kind == "LOW_MANA" and dropped.reason == "you are dead",
    'the death must clear the waiting line at once, with its reason')
game:Advance(10)
local sent = game.chat.sent
assert(#sent == 2 and sent[1].text == "Healer is OOM." and sent[2].text == "Healer has died.",
    'while the player is dead, only the death line may go out')
assert(sent[2].at == 3.5, 'the death line must wait for its turn, three seconds after the out-of-mana line')

-- A line raised while the player is dead is dropped on the next poll,
-- with its reason, and never sent.
HealerOOM.Announcer.Request("RESURRECT", "Resurrecting %t.")
game:Advance(0.5)
dropped = HealerOOM.Announcer.LastDrop()
assert(dropped.kind == "RESURRECT" and dropped.reason == "you are dead",
    'a line raised while the player is dead must be dropped with its reason')
game:Advance(10)
assert(#game.chat.sent == 2, 'no other line may go out while the player lies dead')

-- Once the player is alive again, the other lines go out again.
revive(game)
HealerOOM.Announcer.Request("RESURRECT", "Resurrecting %t.")
game:Advance(0.5)
assert(game.chat.sent[3] ~= nil and game.chat.sent[3].text == "Resurrecting %t.",
    'after the player is alive again, the other lines go out again')
print('ok - while the player is dead, no other line goes out, and the waiting lines are cleared')

-- No death line when any gate fails, and no line at all while the player
-- is on their own. Each row is one failing gate: the saved settings, the
-- knob, the number of the gate, and the reason that is kept for the
-- status block. Nothing is printed either way.
local CASES = {
    { "the master switch is off", { enabled = false }, nil, "the master switch is off" },
    { "the death announcement is off", { announceDeath = false }, nil, "the death announcement is off" },
    { "the player is on their own", {}, function(g) g.group:SetSolo() end, "you are not in a group" },
    { "a raid under the group type Party", {}, function(g) g.group:SetRaid(8) end,
        "the group type is Party, and you are in a raid" },
    { "a party under the group type Raid", { groupType = "RAID" }, nil,
        "the group type is Raid, and you are not in a raid" },
    { "a party of four under the group type Full Party", { groupType = "FULL_PARTY" }, function(g) g.group:SetParty(4) end,
        "the group type is Full Party, and the group does not have five members" },
    { "the role is TANK", {}, function(g) g.player.role = "TANK" end, "your assigned role is TANK, not Healer" },
    { "the role is DAMAGER", {}, function(g) g.player.role = "DAMAGER" end, "your assigned role is DAMAGER, not Healer" },
    { "the role is not set", {}, function(g) g.player.role = "NONE" end, "your assigned role is not set" },
    { "a battleground", {}, function(g) g.instance:Enter("pvp", "Warsong Gulch") end, "you are in a battleground" },
    { "an arena while the arena option is off", {}, function(g) g.instance:Enter("arena", "Nagrand Arena") end,
        "you are in an arena, and the arena option is off" },
    { "the open world under the only-in-instance option", { onlyInInstance = true }, nil,
        "the only-in-instance option is on, and you are not in an instance" },
    { "the Raid channel in a party", { channel = "RAID" }, nil,
        "the Raid channel is not available: you are not in a raid" },
    { "a custom channel the player is not in", { channel = "CUSTOM", customChannel = "healercd" }, nil,
        "the custom channel is not available: you are not in the channel healercd" },
    { "the chat lockdown", {}, function(g) g.chat.lockdown = true end,
        "the game blocks addon chat: the chat lockdown is on" },
    { "the restriction state activating", {}, function(g) g.chat.restriction = 1 end,
        "the game restricts addon chat: the restriction state is 1" },
    { "the game refuses the send", {}, function(g) g.chat.refuse = "blocked" end, "the game refused the send" },
}
for _, case in ipairs(CASES) do
    local game = world(case[2])
    if case[3] then case[3](game) end
    die(game)
    game:Advance(2)
    assert(#game.chat.sent == 0, 'no death line may go out when ' .. case[1] .. ', not ' .. #game.chat.sent)
    assert(#game.printed == 0 and #game.chat.addonSent == 0, 'nothing at all may go out when ' .. case[1])
    local dropped = HealerOOM.Announcer.LastDrop()
    assert(dropped ~= nil and dropped.kind == "DEATH" and dropped.reason == case[4] and dropped.at == 0.5,
        'the reason must be kept when ' .. case[1] .. ': "' .. case[4] .. '", not "' .. tostring(dropped and dropped.reason) .. '"')
end
print('ok - no death line when any gate fails, and the reason is kept for each')

-- The death line follows a role change without a reload. The role is read
-- at the first poll, again on ROLE_CHANGED_INFORM, on GROUP_ROSTER_UPDATE,
-- and on every poll.
local game = world()
game.player.role = "NONE"
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 0 and HealerOOM.Announcer.LastDrop().reason == "your assigned role is not set",
    'without a role, the death line is dropped, and the reason says so')
revive(game)
game:Advance(5)
game.player.role = "HEALER"
game:Fire("ROLE_CHANGED_INFORM", "Healer", "Healer", "NONE", "HEALER")
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].at == 6.0,
    'after the role becomes Healer, the next death sends the line, at 6.0')
revive(game)
game:Advance(5)
game.player.role = "TANK"
game:Fire("GROUP_ROSTER_UPDATE")
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 1 and HealerOOM.Announcer.LastDrop().reason == "your assigned role is TANK, not Healer",
    'after the role becomes TANK, the next death sends nothing, and the reason says so')
revive(game)
game:Advance(5)
game.player.role = "HEALER"
game:Advance(0.5)
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 2 and game.chat.sent[2].at == 17.5,
    'after a poll reads the role Healer again, the next death sends the line, at 17.5')
print('ok - the death line follows a role change without a reload')

-- A login while the player is already dead, as after a reload during a
-- death. No PLAYER_DEAD fires, and the game answers UnitIsDeadOrGhost.
-- The monitor starts dead and disarmed: gate 7 holds the other lines, and
-- no death line goes out, because it is the same death and the group
-- heard it. The death request path stays quiet: nothing is raised and
-- nothing is dropped. PLAYER_ALIVE re-arms the monitor, and the next
-- death sends the line again.
local game = ADDON()
game.player.role = "HEALER"
game.group:SetParty(5)
game.player.dead = true
game:Login()
assert(#game.chat.sent == 0, 'no death line may go out on a login while dead')
game:Advance(10)
assert(#game.chat.sent == 0 and #game.printed == 0 and HealerOOM.Announcer.LastDrop() == nil,
    'the death request path must stay quiet after a login while dead')
HealerOOM.Announcer.Request("RESURRECT", "Resurrecting %t.")
game:Advance(0.5)
local dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 0 and dropped ~= nil and dropped.kind == "RESURRECT" and dropped.reason == "you are dead",
    'gate 7 must hold the other lines while the player is dead after a login')
revive(game)
game:Advance(0.5)
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Healer has died." and game.chat.sent[1].at == 11.5,
    'after PLAYER_ALIVE, the next death must send the line again, at 11.5')

-- A ghost is dead to the game as well, and a ghost who logs in comes back
-- through PLAYER_UNGHOST.
game = ADDON()
game.player.role = "HEALER"
game.group:SetParty(5)
game.player.ghost = true
game:Login()
game:Advance(1)
assert(#game.chat.sent == 0, 'no death line may go out on a login as a ghost')
unghost(game)
game:Advance(0.5)
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].at == 2.0, 'after PLAYER_UNGHOST, the next death must send the line again, at 2.0')

-- An unreadable answer leaves the monitor armed, as before: a death
-- after the login sends the line without an event of life in between.
game = world(nil, function(w) w:RemoveApi("UnitIsDeadOrGhost") end)
die(game)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].at == 0.5,
    'when the game does not answer UnitIsDeadOrGhost at login, the monitor stays armed')
print('ok - a login while dead starts the monitor dead without a death line, and PLAYER_ALIVE re-arms it')
