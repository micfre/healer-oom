-- Commands: the chat commands of the addon. The player types /oom or its
-- second name /healeroom, and one handler runs the word that follows.
-- The suite types the commands the way the client does, without case and
-- with any spacing, and reads what the player sees: the printed lines,
-- the chat lines, the saved table, and the settings API calls. Every
-- printed line starts with "Healer OOM: " and carries one fact.

local ADDON = dofile('tests/addon.lua')

-- A healer in a party of five in the open world, logged in at time zero.
-- A saved table and a setup function change that world. The mana is
-- secret and the layout channel is open, as on the Forever client, so
-- strategy B is at work unless a scenario says otherwise.
local function world(saved, setup)
    local game = ADDON(setup)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login(saved)
    return game
end

-- The lines the addon printed, in order.
local function printed(game)
    return game:Printed()
end

-- The settings API calls with one name, in order.
local function callsNamed(game, name)
    local found = {}
    for _, call in ipairs(game.settings.calls) do
        if call.name == name then found[#found + 1] = call end
    end
    return found
end

-- One key, two names: the client keeps the typed words in the globals
-- SLASH_OOM1 and SLASH_OOM2 and the handler in SlashCmdList.OOM. The
-- bare command opens the page through Options, on the id of its
-- category, and nothing else happens.
local game = world()
assert(SLASH_OOM1 == "/oom", 'the first name of the command must be /oom')
assert(SLASH_OOM2 == "/healeroom", 'the second name of the command must be /healeroom')
assert(type(SlashCmdList.OOM) == "function", 'the two names must share the handler of the key OOM')
local category = callsNamed(game, "RegisterAddOnCategory")[1].args[1]
game:Slash("/oom")
local opened = callsNamed(game, "OpenToCategory")
assert(#opened == 1 and opened[1].args[1] == category:GetID() and opened[1].count == 1,
    'the bare command must open the page on the id of its category')
assert(#printed(game) == 0, 'the bare command must print nothing')
game:Slash("/healeroom")
opened = callsNamed(game, "OpenToCategory")
assert(#opened == 2 and opened[2].args[1] == category:GetID(),
    'the second name must open the page as the first name does')
assert(#game.chat.sent == 0, 'opening the page must send nothing to the group')
print('ok - one key answers both /oom and /healeroom, and the bare command opens the page on its category id')

-- on and off set the master switch at once, through the setter, and a
-- short line confirms what the player did. The word matches without
-- case and after extra spaces, and the second name behaves the same.
game = world()
game:Slash("/oom off")
assert(HealerOOMDB.enabled == false, 'the word off must set the master switch off at once')
assert(printed(game)[1] == "Healer OOM: the master switch is off.", 'off must confirm the master switch is off')
game:Slash("/OOM   ON")
assert(HealerOOMDB.enabled == true, 'the word on must set the master switch on, without case')
assert(printed(game)[2] == "Healer OOM: the master switch is on.", 'on must confirm the master switch is on')
game:Slash("/healeroom off")
assert(HealerOOMDB.enabled == false, 'the second name must set the master switch off as the first name does')
assert(printed(game)[3] == "Healer OOM: the master switch is off.", 'the second name must confirm as the first name does')
assert(#game.chat.sent == 0, 'the master switch words must send nothing to the group')
print('ok - on and off set the master switch at once, without case, under either name, and say so')

-- status prints every setting, one fact per line, then the role, the
-- group, and the instance from the facts of Context, then the first
-- failing gate. The command evaluates the out-of-mana announcement: the
-- manual announce's line and the one mana line that every strategy can
-- answer. On a fresh install in a party of five it names every default
-- and says that every gate passes.
local DEFAULT_STATUS = {
    "Healer OOM: master switch: on",
    "Healer OOM: channel: Party",
    "Healer OOM: custom channel: none",
    "Healer OOM: group type: Party",
    "Healer OOM: only in an instance: off",
    "Healer OOM: announce in arenas: off",
    "Healer OOM: low mana announcement: on",
    "Healer OOM: out of mana announcement: on",
    "Healer OOM: death announcement: on",
    "Healer OOM: resurrecting announcement: on",
    "Healer OOM: low mana threshold: 25%",
    "Healer OOM: out of mana threshold: 5%",
    'Healer OOM: low mana message: "Healer is low mana."',
    'Healer OOM: out of mana message: "Healer is OOM."',
    'Healer OOM: death message: "Healer has died."',
    'Healer OOM: resurrecting message: "Resurrecting %t."',
    "Healer OOM: role: Healer",
    "Healer OOM: group: a party of 5",
    "Healer OOM: instance: none",
    "Healer OOM: every gate passes: the lines can go out",
}
local function assertStatus(game, expected)
    local lines = printed(game)
    assert(#lines == #expected, 'the status command must print ' .. #expected .. ' lines, not ' .. #lines)
    for index, line in ipairs(expected) do
        assert(lines[index] == line, 'status line ' .. index .. ' must be "' .. line .. '", not "' .. tostring(lines[index]) .. '"')
    end
    for index, entry in ipairs(game.printed) do
        assert(entry.via == "chat frame", 'status line ' .. index .. ' must print through the chat frame')
        assert(entry.text:sub(1, 12) == "Healer OOM: ", 'every printed line must start with "Healer OOM: "')
    end
end

game = world()
game:Slash("/oom status")
assertStatus(game, DEFAULT_STATUS)
assert(#game.chat.sent == 0, 'the status command must send nothing to the group')
print('ok - status prints every setting, the facts of the world, and that every gate passes')

-- Every setting shows its saved value, read through the getter. The
-- channel names the custom channel, and every message keeps its quotes.
local CHANGED_STATUS = {
    "Healer OOM: master switch: on",
    "Healer OOM: channel: Custom",
    "Healer OOM: custom channel: healercd",
    "Healer OOM: group type: Full Party",
    "Healer OOM: only in an instance: on",
    "Healer OOM: announce in arenas: on",
    "Healer OOM: low mana announcement: off",
    "Healer OOM: out of mana announcement: on",
    "Healer OOM: death announcement: off",
    "Healer OOM: resurrecting announcement: off",
    "Healer OOM: low mana threshold: 45%",
    "Healer OOM: out of mana threshold: 2%",
    'Healer OOM: low mana message: "Low."',
    'Healer OOM: out of mana message: "OOM now."',
    'Healer OOM: death message: "Dead."',
    'Healer OOM: resurrecting message: "Rez %t."',
    "Healer OOM: role: Healer",
    "Healer OOM: group: a party of 5",
    "Healer OOM: instance: party",
    "Healer OOM: every gate passes: the lines can go out",
}
game = world({
    channel = "CUSTOM", customChannel = "healercd", groupType = "FULL_PARTY",
    onlyInInstance = true, announceInArenas = true,
    announceLowMana = false, announceOutOfMana = true, announceDeath = false, announceResurrect = false,
    lowManaThreshold = 45, oomThreshold = 2,
    lowManaMessage = "Low.", oomMessage = "OOM now.", deathMessage = "Dead.", resurrectMessage = "Rez %t.",
}, function(w)
    w.group:SetInstance("party", 5)
    w.instance:Enter("party", "The Deadmines")
end)
game.chat:Join("healercd")
game:Slash("/oom status")
assertStatus(game, CHANGED_STATUS)
print('ok - status shows every saved setting, the custom channel, and the messages')

-- The first failing gate comes from the ordered gates of Context, with
-- its own reason. Each row is one world, the gate that fails, and the
-- line the player reads. The command evaluates the out-of-mana line, so
-- gate 1 names the master switch or the out-of-mana switch.
local GATES = {
    { "the master switch is off", { enabled = false }, nil,
        "Healer OOM: first failing gate: 1, switches: the master switch is off" },
    { "the out-of-mana announcement is off", { announceOutOfMana = false }, nil,
        "Healer OOM: first failing gate: 1, switches: the out of mana announcement is off" },
    { "the player is on their own", nil, function(g) g.group:SetSolo() end,
        "Healer OOM: first failing gate: 2, group: you are not in a group" },
    { "the group type is Raid and the player is in a party", { groupType = "RAID" }, nil,
        "Healer OOM: first failing gate: 3, group type: the group type is Raid, and you are not in a raid" },
    { "the player is in a battleground", nil, function(g) g.instance:Enter("pvp", "Warsong Gulch") end,
        "Healer OOM: first failing gate: 5, battleground and arena: you are in a battleground" },
    { "the only-in-instance option is on in the open world", { onlyInInstance = true }, nil,
        "Healer OOM: first failing gate: 6, only in instance: the only-in-instance option is on, and you are not in an instance" },
    { "the player is dead", nil, function(g)
        g.player.dead = true
        g:Fire("PLAYER_DEAD")
    end, "Healer OOM: first failing gate: 7, alive: you are dead" },
    { "the chat lockdown is on", nil, function(g) g.chat.lockdown = true end,
        "Healer OOM: first failing gate: 8, channel: the game blocks addon chat: the chat lockdown is on" },
}
for _, entry in ipairs(GATES) do
    game = world(entry[2])
    if entry[3] then entry[3](game) end
    game:Slash("/oom status")
    assert(printed(game)[#printed(game)] == entry[4],
        'when ' .. entry[1] .. ', status must end with "' .. entry[4] .. '", not "' .. tostring(printed(game)[#printed(game)]) .. '"')
end
-- With no strategy at all, the out-of-mana line fails gate 9.
game = world(nil, function(w)
    w:RemoveApi("InCombatLockdown")
    w.mana.maxSecret = true
end)
game:Slash("/oom status")
assert(printed(game)[#printed(game)] == "Healer OOM: first failing gate: 9, mana reader: the mana cannot be read: no strategy works",
    'without a strategy, status must report gate 9 for the out-of-mana line')
print('ok - status reports the first failing gate of the out-of-mana line, with its reason')

-- A role that is not Healer says how to set it, as the status block of
-- the page does, and the gate names the role. The role line carries the
-- way to set the role in the group frames.
game = world()
game.player.role = "TANK"
game:Slash("/oom status")
local lines = printed(game)
assert(lines[17] == "Healer OOM: role: Tank. To let the lines go out, set your role to Healer in the group frames.",
    'a role that is not Healer must say how to set it, not "' .. tostring(lines[17]) .. '"')
assert(lines[#lines] == "Healer OOM: first failing gate: 4, role: your assigned role is TANK, not Healer",
    'the first failing gate must name the role that is not Healer')
game = world()
game.player.role = "NONE"
game:Slash("/oom status")
assert(printed(game)[17] == "Healer OOM: role: not set. To let the lines go out, set your role to Healer in the group frames.",
    'a role that is not set must say how to set it')
print('ok - a role that is not Healer says how to set it, in the role line and in the gate')

-- test sends one fixed line through the Announcer's Send, at once, and
-- skips the group, role, and instance gates: it works solo on a custom
-- channel and in a battleground, where the automatic lines are held.
-- The channel still applies, so the chat type and the target are the
-- channel's own.
local function sentLine(game)
    return game.chat.sent[1]
end
game = world()
game:Slash("/oom test")
local line = sentLine(game)
assert(line ~= nil and line.text == "Healer OOM test." and line.type == "PARTY" and line.target == nil,
    'test must send "Healer OOM test." to the Party channel with no target')
assert(line.at == 0 and #game.chat.sent == 1, 'test must send at once, not on a poll, and only once')
assert(printed(game)[1] == "Healer OOM: test line sent.", 'test must say that the line went out')

game = world({ channel = "RAID", groupType = "RAID" })
game.group:SetRaid(8)
game:Slash("/oom test")
line = sentLine(game)
assert(line.type == "RAID" and line.target == nil, 'test must send to the Raid channel with no target')

game = world({ channel = "CUSTOM", customChannel = "healercd" })
game.chat:Join("healercd")
game:Slash("/oom test")
line = sentLine(game)
assert(line.type == "CHANNEL" and line.target == "healercd", 'test must send to the custom channel by name')

game = world({ channel = "CUSTOM", customChannel = "healercd" })
game.chat:Join("healercd")
game.group:SetSolo()
game.player.role = "NONE"
game:Slash("/oom test")
assert(#game.chat.sent == 1 and sentLine(game).type == "CHANNEL",
    'test must send while the player is solo: the group and role gates are skipped')

game = world()
game.group:SetInstance("party", 5)
game.instance:Enter("pvp", "Warsong Gulch")
game.player.role = "NONE"
game:Slash("/oom test")
line = sentLine(game)
assert(line ~= nil and line.text == "Healer OOM test." and line.type == "PARTY",
    'test must send in a battleground: the group, role, and instance gates are skipped')
print('ok - test sends one fixed line at once, to the channel, solo and in a battleground')

-- test keeps the master switch, and it checks the channel and the send.
-- A line that cannot go out prints the reason and sends nothing. The
-- lockdown and the restriction state are not pre-checks: test attempts
-- the send and reports what the send answered, because the manual
-- announce exists for a key press under lockdown.
local REFUSALS = {
    { "the master switch is off", { enabled = false }, nil,
        "Healer OOM: test line not sent: the master switch is off." },
    { "the channel is not available", { channel = "RAID" }, nil,
        "Healer OOM: test line not sent: the Raid channel is not available: you are not in a raid." },
    { "the game refuses the send", nil, function(g) g.chat.refuse = "blocked" end,
        "Healer OOM: test line not sent: the game refused the send." },
    { "the game refuses the send and raises", nil, function(g) g.chat.refuse = "error" end,
        "Healer OOM: test line not sent: the game refused the send." },
}
for _, entry in ipairs(REFUSALS) do
    game = world(entry[2])
    if entry[3] then entry[3](game) end
    game:Slash("/oom test")
    assert(#game.chat.sent == 0, 'test must send nothing when ' .. entry[1])
    assert(printed(game)[1] == entry[4], 'when ' .. entry[1] .. ', test must print "' .. entry[4]
        .. '", not "' .. tostring(printed(game)[1]) .. '"')
end
game = world(nil, function(w) w:RemoveApi("C_ChatInfo.SendChatMessage") end)
game:Slash("/oom test")
assert(#game.chat.sent == 0 and printed(game)[1] == "Healer OOM: test line not sent: this client cannot send addon chat.",
    'test must print the reason when the client cannot send addon chat')

-- Under lockdown and with a chat restriction state above zero, test
-- still attempts the send and reports that it went out.
local ATTEMPTS = {
    { "the chat lockdown is on", function(g) g.chat.lockdown = true end },
    { "the restriction state is activating", function(g) g.chat.restriction = 1 end },
    { "the restriction state is active", function(g) g.chat.restriction = 2 end },
}
for _, entry in ipairs(ATTEMPTS) do
    game = world()
    entry[2](game)
    game:Slash("/oom test")
    assert(#game.chat.sent == 1 and sentLine(game).text == "Healer OOM test.",
        'test must attempt the send when ' .. entry[1])
    assert(printed(game)[1] == "Healer OOM: test line sent.", 'test must report the send when ' .. entry[1])
end
print('ok - test keeps the master switch, checks the channel, and attempts the send under lockdown')

-- now is the manual announce: it sends the saved out-of-mana message
-- through the same Send, at once, and names its kind so that the
-- automatic line keeps the 30-second gap. It keeps the master switch
-- and the out-of-mana switch, and it works solo on a custom channel and
-- in a battleground.
game = world()
game:Slash("/oom now")
line = sentLine(game)
assert(line ~= nil and line.text == "Healer is OOM." and line.type == "PARTY" and line.target == nil,
    'now must send the out-of-mana message to the Party channel with no target')
assert(line.at == 0 and #game.chat.sent == 1, 'now must send at once, not on a poll, and only once')
assert(printed(game)[1] == "Healer OOM: out-of-mana line sent.", 'now must say that the line went out')
game:Advance(10)
assert(#game.chat.sent == 1, 'now must not queue a second line')

game = world({ channel = "CUSTOM", customChannel = "healercd", oomMessage = "Mana gone." })
game.chat:Join("healercd")
game:Slash("/oom now")
line = sentLine(game)
assert(line.text == "Mana gone." and line.type == "CHANNEL" and line.target == "healercd",
    'now must send the saved message to the custom channel by name')

game = world({ channel = "RAID", groupType = "RAID" })
game.group:SetRaid(8)
game:Slash("/oom now")
line = sentLine(game)
assert(line.type == "RAID" and line.target == nil, 'now must send to the Raid channel with no target')

game = world({ channel = "CUSTOM", customChannel = "healercd" })
game.chat:Join("healercd")
game.group:SetSolo()
game.player.role = "NONE"
game:Slash("/oom now")
assert(#game.chat.sent == 1 and sentLine(game).type == "CHANNEL",
    'now must send while the player is solo: the group and role gates are skipped')

game = world()
game.group:SetInstance("party", 5)
game.instance:Enter("pvp", "Warsong Gulch")
game.player.role = "NONE"
game:Slash("/oom now")
assert(#game.chat.sent == 1 and sentLine(game).text == "Healer is OOM.",
    'now must send in a battleground: the group, role, and instance gates are skipped')
print('ok - now sends the saved out-of-mana message at once, to the channel, solo and in a battleground')

-- A manual announce starts the 30-second gap of the automatic line of
-- the same kind. A request raised right after it is dropped with the
-- repeat gap, so a player cannot make the automatic line repeat.
game = world()
game:Slash("/oom now")
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.", function() return true end)
game:Advance(0.5)
assert(#game.chat.sent == 1, 'the automatic line must not follow the manual announce at once')
assert(HealerOOM.Announcer.LastDrop().reason == "repeat gap: this line went out less than 30 seconds ago",
    'the manual announce must start the repeat gap of the automatic line')
print('ok - the manual announce starts the repeat gap of the out-of-mana line')

-- now prints the reason when it cannot send. The master switch and the
-- out-of-mana switch apply; the channel is checked; the game may refuse
-- the send. Under lockdown and under a restriction state it attempts the
-- send, and reports what the send answered.
local NOW_REFUSALS = {
    { "the master switch is off", { enabled = false }, nil,
        "Healer OOM: out-of-mana line not sent: the master switch is off." },
    { "the out-of-mana announcement is off", { announceOutOfMana = false }, nil,
        "Healer OOM: out-of-mana line not sent: the out of mana announcement is off." },
    { "the channel is not available", { channel = "RAID" }, nil,
        "Healer OOM: out-of-mana line not sent: the Raid channel is not available: you are not in a raid." },
    { "the game refuses the send", nil, function(g) g.chat.refuse = "forbidden" end,
        "Healer OOM: out-of-mana line not sent: the game refused the send." },
    { "the game refuses the send and raises", nil, function(g) g.chat.refuse = "error" end,
        "Healer OOM: out-of-mana line not sent: the game refused the send." },
}
for _, entry in ipairs(NOW_REFUSALS) do
    game = world(entry[2])
    if entry[3] then entry[3](game) end
    game:Slash("/oom now")
    assert(#game.chat.sent == 0, 'now must send nothing when ' .. entry[1])
    assert(printed(game)[1] == entry[4], 'when ' .. entry[1] .. ', now must print "' .. entry[4]
        .. '", not "' .. tostring(printed(game)[1]) .. '"')
end
for _, entry in ipairs(ATTEMPTS) do
    game = world()
    entry[2](game)
    game:Slash("/oom now")
    assert(#game.chat.sent == 1 and sentLine(game).text == "Healer is OOM.",
        'now must attempt the send when ' .. entry[1])
    assert(printed(game)[1] == "Healer OOM: out-of-mana line sent.", 'now must report the send when ' .. entry[1])
end
print('ok - now prints the reason when it cannot send, and attempts the send under lockdown')
