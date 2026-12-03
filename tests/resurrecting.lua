-- Resurrecting: "Resurrecting <name>." The ResMonitor raises the
-- resurrecting request when a resurrection cast on another player
-- starts, with the recipient the game named when the cast was sent, and
-- the line goes through the gates and the Announcer like every line.
-- The suite drives only what a player lives through: the cast events of
-- the game, the target, the clock, and the settings. It reads the chat
-- recorder and the printer.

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

-- Resurrection, the priest's resurrection spell, as the client knows it.
local RESURRECTION = 2006

-- The client tells a cast in events, with the unit first.
-- UNIT_SPELLCAST_SENT carries the recipient, then the cast ID and the
-- spell ID; UNIT_SPELLCAST_START carries the cast ID and the spell ID.
-- The addon follows the events; the casting field keeps UnitCastingInfo
-- coherent with them.
local function castSent(game, recipient, castID, spellID)
    game.player.casting = { castID = castID, spellID = spellID }
    game:Fire("UNIT_SPELLCAST_SENT", "player", recipient, castID, spellID)
end

local function castStarted(game, castID, spellID)
    game:Fire("UNIT_SPELLCAST_START", "player", castID, spellID)
end

-- A resurrection cast on a player, from the sent cast to the start.
local function resurrect(game, recipient, castID, spellID)
    castID, spellID = castID or "cast-1", spellID or RESURRECTION
    castSent(game, recipient, castID, spellID)
    castStarted(game, castID, spellID)
end

-- The group hears of the resurrection on the first poll after the cast
-- starts: "Resurrecting Tank." in the Party channel, with the recipient
-- the game named when the cast was sent. Nothing is printed.
local game = world()
resurrect(game, "Tank")
assert(#game.chat.sent == 0, 'the line must wait for the poll')
game:Advance(0.5)
local sent = game.chat.sent
assert(#sent == 1, 'one cast must send one line, not ' .. #sent)
assert(sent[1].text == "Resurrecting Tank." and sent[1].type == "PARTY" and sent[1].target == nil,
    'the line must be "Resurrecting Tank." in the Party channel, with no target')
assert(sent[1].at == 0.5, 'the line must go out on the first poll after the cast start, at 0.5')
assert(#game.printed == 0, 'the addon must print nothing')
print('ok - the group hears "Resurrecting Tank." when a resurrection cast starts')

-- The cast events of another unit are ignored. A party member resurrects
-- too, and the addon of the healer says nothing about it.
game = world()
game.units.party1 = { exists = true, casting = { castID = "cast-9", spellID = RESURRECTION } }
game:Fire("UNIT_SPELLCAST_SENT", "party1", "Tank", "cast-9", RESURRECTION)
game:Fire("UNIT_SPELLCAST_START", "party1", "cast-9", RESURRECTION)
game:Fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "cast-9", RESURRECTION)
game:Advance(1)
assert(#game.chat.sent == 0, 'the cast of another unit must send nothing')
print('ok - the cast events of another unit send nothing')

-- A cast start raises the line only for the cast that was sent: the same
-- cast ID and the same spell ID, and not more than two seconds later.
-- The client fires the two events moments apart; the two seconds are the
-- limit the specification sets. Each row is one cast start that does not
-- match the record, and nothing goes out.
local UNMATCHED = {
    { "a cast start with another cast ID", function(g)
        castSent(g, "Tank", "cast-1", RESURRECTION)
        castStarted(g, "cast-2", RESURRECTION)
    end },
    { "a cast start with another spell ID", function(g)
        castSent(g, "Tank", "cast-1", RESURRECTION)
        castStarted(g, "cast-1", 2061)
    end },
    { "a cast start that no cast sent came before", function(g)
        castStarted(g, "cast-1", RESURRECTION)
    end },
    { "a cast start two seconds and a half after the cast was sent", function(g)
        castSent(g, "Tank", "cast-1", RESURRECTION)
        g:Advance(2.5)
        castStarted(g, "cast-1", RESURRECTION)
    end },
}
for _, case in ipairs(UNMATCHED) do
    local game = world()
    case[2](game)
    game:Advance(10)
    assert(#game.chat.sent == 0 and #game.printed == 0,
        'nothing may go out for ' .. case[1] .. ', not ' .. #game.chat.sent .. ' lines')
end
print('ok - a cast start with another cast ID or spell ID, after two seconds, or without a cast sent, sends nothing')

-- A hidden cast ID or spell ID is no cast the monitor can match: the
-- guard says it is hidden, and a hidden value is never compared. The
-- simulation cannot raise on a comparison of a secret with a plain
-- value, as its guide says, so this scenario depends on the guard in
-- the code; it proves the outcome, that nothing goes out and nothing
-- raises, for a hidden value in either event.
for _, case in ipairs({
    { "a hidden cast ID at the cast sent", function(g)
        castSent(g, "Tank", g.secret:Wrap("cast-1"), RESURRECTION)
        castStarted(g, "cast-1", RESURRECTION)
    end },
    { "a hidden spell ID at the cast sent", function(g)
        castSent(g, "Tank", "cast-1", g.secret:Wrap(RESURRECTION))
        castStarted(g, "cast-1", RESURRECTION)
    end },
    { "a hidden cast ID at the cast start", function(g)
        castSent(g, "Tank", "cast-1", RESURRECTION)
        castStarted(g, g.secret:Wrap("cast-1"), RESURRECTION)
    end },
    { "a hidden spell ID at the cast start", function(g)
        castSent(g, "Tank", "cast-1", RESURRECTION)
        castStarted(g, "cast-1", g.secret:Wrap(RESURRECTION))
    end },
}) do
    local game = world()
    case[2](game)
    game:Advance(1)
    assert(#game.chat.sent == 0, 'nothing may go out for ' .. case[1])
end
print('ok - a hidden cast ID or spell ID sends nothing and raises nothing')

-- The resurrection spells are known by spell ID. Each of the five sends
-- the line on its own: the client need not name the cast, because the
-- ID is on the list.
local RESURRECTION_SPELLS = {
    { 2006, "Resurrection" }, { 7328, "Redemption" }, { 2008, "Ancestral Spirit" },
    { 20484, "Rebirth" }, { 50769, "Revive" },
}
for _, spell in ipairs(RESURRECTION_SPELLS) do
    local game = world()
    castSent(game, "Tank", "cast-1", spell[1])
    game.player.casting = nil
    castStarted(game, "cast-1", spell[1])
    game:Advance(0.5)
    local sent = game.chat.sent
    assert(#sent == 1 and sent[1].text == "Resurrecting Tank.",
        spell[2] .. ' (' .. spell[1] .. ') must send "Resurrecting Tank." by its ID alone, not ' .. #sent .. ' lines')
end
print('ok - every resurrection spell on the list announces by its spell ID')

-- A spell that is not on the list never announces by its ID, whatever
-- the client names it: a heal, a buff, and a name that holds the word
-- of a resurrection spell. The last row is a self-resurrect, cast on
-- the healer: its spell is not on the list, so the group hears nothing
-- of it, as the specification says.
for _, spell in ipairs({
    { 2061, "Flash Heal", "Tank" },
    { 21562, "Power Word: Fortitude", "Tank" },
    { 20707, "Soulstone Resurrection", "Healer" },
    { 20608, "Reincarnation", "Healer" },
}) do
    local game = world()
    game.spells[spell[1]] = spell[2]
    resurrect(game, spell[3], "cast-1", spell[1])
    game:Advance(2)
    assert(#game.chat.sent == 0,
        spell[2] .. ' (' .. spell[1] .. ') is not on the list and must send nothing, not ' .. #game.chat.sent .. ' lines')
end
print('ok - a spell that is not on the list announces nothing, and a self-resurrect is not on the list')

-- The spell names are the fallback for an ID that is not on the list.
-- When the cast starts, the client names the cast in progress,
-- UnitCastingInfo("player"), and one of the five names makes the cast a
-- resurrection. Each row is one name of the list, on an ID the addon
-- does not know. The ID decides first: a listed spell announces under
-- any name the client gives it.
for _, spell in ipairs(RESURRECTION_SPELLS) do
    local game = world()
    game.spells[12345] = spell[2]
    resurrect(game, "Tank", "cast-1", 12345)
    game:Advance(0.5)
    local sent = game.chat.sent
    assert(#sent == 1 and sent[1].text == "Resurrecting Tank.",
        'an ID not on the list must announce when the client names the cast "' .. spell[2] .. '", not ' .. #sent .. ' lines')
end
game = world()
game.spells[RESURRECTION] = "Auferstehung"
resurrect(game, "Tank")
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Tank.",
    'a spell on the list must announce under any name the client gives it')
print('ok - a spell ID that is not on the list announces when the client names the cast with one of the five names')

-- The name fallback needs a name the addon may read. An ID that is not
-- on the list announces nothing when the client does not name the cast,
-- when the client hides the name, when UnitCastingInfo raises, and on a
-- build without UnitCastingInfo. On such a build the list still works:
-- the five IDs need no name.
local game = world()
castSent(game, "Tank", "cast-1", 12345)
game.spells[12345] = "Revive"
game.player.casting = nil
castStarted(game, "cast-1", 12345)
game:Advance(1)
assert(#game.chat.sent == 0, 'an ID not on the list must announce nothing when the client does not name the cast')

game = world()
game.player.casting = { castID = "cast-1", spellID = 12345, name = game.secret:Wrap("Revive") }
game:Fire("UNIT_SPELLCAST_SENT", "player", "Tank", "cast-1", 12345)
game:Fire("UNIT_SPELLCAST_START", "player", "cast-1", 12345)
game:Advance(1)
assert(#game.chat.sent == 0, 'a hidden spell name is no name: the ID not on the list must announce nothing')

game = world()
local casting = UnitCastingInfo
UnitCastingInfo = function() error("UnitCastingInfo: the client refused") end
resurrect(game, "Tank", "cast-1", 12345)
game:Advance(1)
assert(#game.chat.sent == 0, 'a raising UnitCastingInfo must cost the name and nothing else: nothing may go out')
UnitCastingInfo = casting
resurrect(game, "Tank", "cast-2", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].at == 1.5, 'and the list must still send the line, on the next poll')

game = world(nil, function(w) w:RemoveApi("UnitCastingInfo") end)
resurrect(game, "Tank", "cast-1", 12345)
game:Advance(1)
assert(#game.chat.sent == 0, 'a build without UnitCastingInfo announces nothing for an ID not on the list')
resurrect(game, "Tank", "cast-2", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Tank.",
    'a build without UnitCastingInfo still announces the spells on the list')
print('ok - the name fallback needs a plain name from UnitCastingInfo; without it the list still works')

-- A target change does not change the line. The recipient is the one the
-- game named when the cast was sent. The healer turns from the dead
-- player to a living one between the cast start and the line, and the
-- line still names the dead player. The turn happens between the cast
-- sent and the cast start as well, and the line names the same player.
-- The next resurrection, of the other player, names that one.
local game = world()
game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, true, "Tank"
resurrect(game, "Tank")
game.target.name, game.target.dead = "Rogue", false
game:Advance(0.5)
local sent = game.chat.sent
assert(#sent == 1 and sent[1].text == "Resurrecting Tank.",
    'a target change after the cast start must not change the line: "Resurrecting Tank.", not "' .. tostring(sent[1] and sent[1].text) .. '"')
game = world()
game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, true, "Tank"
castSent(game, "Tank", "cast-1", RESURRECTION)
game.target.name, game.target.dead = "Rogue", false
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
assert(game.chat.sent[1] ~= nil and game.chat.sent[1].text == "Resurrecting Tank.",
    'a target change between the cast sent and the cast start must not change the line')
game.target.name, game.target.dead = "Rogue", true
resurrect(game, "Rogue", "cast-2", RESURRECTION)
game:Advance(3)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "Resurrecting Rogue." and sent[2].at == 3.5,
    'the next resurrection names its own recipient, three seconds after the first line')
print('ok - a target change after the cast sent does not change the line, and the next cast names its own recipient')

-- A cast start exactly two seconds after the cast was sent is still the
-- cast that was sent: the limit is two seconds, and the line goes out.
game = world()
castSent(game, "Tank", "cast-1", RESURRECTION)
game:Advance(2)
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == "Resurrecting Tank." and sent[1].at == 2.5,
    'a cast start exactly two seconds after the cast was sent must send the line, at 2.5')
print('ok - a cast start exactly two seconds after the cast was sent still sends the line')

-- A hidden recipient never goes into the line. The client can hide the
-- recipient of a cast, as a conditional secret. The monitor asks the
-- secret guard about it, and nothing else. When it is hidden, the
-- monitor looks at the current target when the cast starts: the name of
-- the target is used when the target is a dead player at that moment
-- and the game shows its name. Otherwise "a group member" replaces %t.
-- The line goes out either way: the group still hears that a
-- resurrection starts. Each row is one target at the cast start.
local HIDDEN_RECIPIENT = {
    { "a dead player who is the target", "Resurrecting Rogue.", function(target)
        target.exists, target.isPlayer, target.dead, target.name = true, true, true, "Rogue"
    end },
    { "a living player who is the target", "Resurrecting a group member.", function(target)
        target.exists, target.isPlayer, target.dead, target.name = true, true, false, "Rogue"
    end },
    { "no target", "Resurrecting a group member.", function(target) end },
    { "a dead creature who is the target", "Resurrecting a group member.", function(target)
        target.exists, target.isPlayer, target.dead, target.name = true, false, true, "Skeleton"
    end },
    { "a dead player whose name the game hides", "Resurrecting a group member.", function(target, game)
        target.exists, target.isPlayer, target.dead = true, true, true
        target.name = game.secret:Wrap("Rogue")
    end },
}
for _, case in ipairs(HIDDEN_RECIPIENT) do
    local game = world()
    case[3](game.target, game)
    resurrect(game, game.secret:Wrap("Tank"))
    game:Advance(0.5)
    local sent = game.chat.sent
    assert(#sent == 1 and sent[1].text == case[2],
        'with a hidden recipient and ' .. case[1] .. ', the line must be "' .. case[2] .. '", not ' .. #sent .. ' lines')
end
print('ok - a hidden recipient names the dead player who is the target, or "a group member"')

-- A recipient that is no name, absent or empty, is no name for the line
-- either. It hands the question to the target the way a hidden
-- recipient does, and "a group member" replaces %t when the target is
-- no dead player. The line never shows an empty name.
game = world()
game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, true, "Rogue"
castSent(game, nil, "cast-1", RESURRECTION)
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Rogue.",
    'an absent recipient must hand the question to the target, and the dead player who is the target is named')
game = world()
castSent(game, "", "cast-1", RESURRECTION)
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting a group member.",
    'an empty recipient must not go into the line: "a group member" replaces %t')
print('ok - a recipient that is absent or empty names the target or a group member, never an empty name')

-- "At that moment" is the cast start. The target is a dead player when
-- the cast starts and living when the line goes out: the line keeps the
-- name. The target is living when the cast is sent and dead when the
-- cast starts: the line has the name.
game = world()
game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, true, "Rogue"
resurrect(game, game.secret:Wrap("Tank"))
game.target.dead = false
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Rogue.",
    'the target is looked at when the cast starts: a target living by the line does not change it')
game = world()
game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, false, "Rogue"
castSent(game, game.secret:Wrap("Tank"), "cast-1", RESURRECTION)
game.target.dead = true
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Rogue.",
    'the target is looked at when the cast starts, not when the cast was sent')
print('ok - the target is looked at when the cast starts')

-- The target rule asks the game three things: whether the target is a
-- player, whether it is dead, and its name. Each goes through a type
-- check and a protected call. A build without one of them, or a client
-- that raises on the call, leaves the rule without an answer, and "a
-- group member" replaces %t: the addon never guesses. The line still
-- goes out, because the resurrection is news either way.
local TARGET_APIS = { "UnitIsPlayer", "UnitIsDeadOrGhost", "UnitName" }
local function namesNobody(game, when)
    game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, true, "Rogue"
    resurrect(game, game.secret:Wrap("Tank"))
    game:Advance(0.5)
    assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting a group member.",
        'when ' .. when .. ', a hidden recipient must name a group member, and the line must still go out')
end
for _, api in ipairs(TARGET_APIS) do
    namesNobody(world(nil, function(w) w:RemoveApi(api) end), 'the build has no ' .. api)
end
for _, api in ipairs(TARGET_APIS) do
    local game = world()
    local original = _G[api]
    _G[api] = function() error(api .. ": the client refused") end
    namesNobody(game, api .. ' raises')
    _G[api] = original
end
print('ok - the target rule asks the game through type checks and protected calls, and names nobody without an answer')

-- A build without the secret guard proves no value plain. The guard is
-- the only way to know a cast ID, a spell ID, or a recipient, so no
-- cast is recorded there and no resurrecting line goes out. Nothing
-- raises. The death line needs no guard and still goes out: the addon
-- is not dead as a whole.
game = world(nil, function(w) w:RemoveApi("issecretvalue") end)
game.target.exists, game.target.isPlayer, game.target.dead, game.target.name = true, true, true, "Rogue"
resurrect(game, "Tank")
game:Advance(1)
assert(#game.chat.sent == 0 and #game.printed == 0,
    'a build without the secret guard must send no resurrecting line: nothing is proven plain there')
game.player.dead = true
game:Fire("PLAYER_DEAD")
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Healer has died.",
    'the death line needs no guard and must still go out')
print('ok - a build without the secret guard sends no resurrecting line, and the death line still goes out')

-- A cast that stops, is interrupted, or fails before it starts leaves no
-- record behind. Each of the five events that end a cast clears the
-- record. The client never starts a cast that it ended, so the record
-- only must not outlive the cast: a start that carries the cast ID and
-- the spell ID of the ended cast, within two seconds, finds no record
-- and sends nothing. The payload of the five events is the unit, the
-- cast ID, and the spell ID; the interrupt carries the interrupter
-- after them.
local ENDING_EVENTS = {
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_SUCCEEDED",
}
local function castEnded(game, event, castID, spellID)
    game.player.casting = nil
    if event == "UNIT_SPELLCAST_INTERRUPTED" then
        game:Fire(event, "player", castID, spellID, "Enemy-1")
    else
        game:Fire(event, "player", castID, spellID)
    end
end
for _, event in ipairs(ENDING_EVENTS) do
    local game = world()
    castSent(game, "Tank", "cast-1", RESURRECTION)
    castEnded(game, event, "cast-1", RESURRECTION)
    game:Advance(1)
    castStarted(game, "cast-1", RESURRECTION)
    game:Advance(1)
    assert(#game.chat.sent == 0,
        event .. ' must clear the record: the start after it must send nothing, not ' .. #game.chat.sent .. ' lines')
end
print('ok - stop, interrupt, failure, and success clear the record')

-- The end of another unit's cast clears nothing. The record of the
-- player's cast stays, and the start of that cast sends the line.
game = world()
castSent(game, "Tank", "cast-1", RESURRECTION)
game.units.party1 = { exists = true }
game:Fire("UNIT_SPELLCAST_STOP", "party1", "cast-9", RESURRECTION)
game:Advance(1)
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Tank." and game.chat.sent[1].at == 1.5,
    'the end of another unit\'s cast must not clear the record of the player\'s cast')
print('ok - the end of another unit\'s cast clears nothing')

-- An end event ends the cast it names. The end of another cast of the
-- player leaves the record of the cast that was sent, and the start of
-- that cast sends the line.
game = world()
castSent(game, "Tank", "cast-1", RESURRECTION)
castEnded(game, "UNIT_SPELLCAST_SUCCEEDED", "cast-9", 2061)
game:Advance(1)
castStarted(game, "cast-1", RESURRECTION)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Tank." and game.chat.sent[1].at == 1.5,
    'the end of another cast must not clear the record of the cast that was sent')
print('ok - the end of another cast of the player clears nothing')

-- A build without one of the cast events still loads, because every
-- registration goes through a protected call. The other events stay
-- registered, and a resurrection still sends its line.
game = world(nil, function(w) w:RemoveEvent("UNIT_SPELLCAST_INTERRUPTED") end)
assert(game:Listens("UNIT_SPELLCAST_INTERRUPTED") == false, 'the client must refuse the event that its build lacks')
assert(game:Listens("UNIT_SPELLCAST_SENT") and game:Listens("UNIT_SPELLCAST_START")
    and game:Listens("UNIT_SPELLCAST_STOP") and game:Listens("UNIT_SPELLCAST_FAILED")
    and game:Listens("UNIT_SPELLCAST_FAILED_QUIET") and game:Listens("UNIT_SPELLCAST_SUCCEEDED"),
    'every other cast event must stay registered')
resurrect(game, "Tank")
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Tank.",
    'a build without the interrupt event must still send the resurrecting line')
print('ok - a build without one of the cast events still loads and still sends the line')

-- No correction line is ever sent. The group hears of the resurrection
-- when the cast starts, and when the cast then ends, however it ends,
-- the chat stays as it was: one line per cast, nothing printed, and no
-- addon message. Each row is one of the five events that end a cast,
-- after the line went out.
for _, event in ipairs(ENDING_EVENTS) do
    local game = world()
    resurrect(game, "Tank", "cast-1")
    game:Advance(1)
    assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Resurrecting Tank.",
        'the group must hear of the resurrection before ' .. event)
    castEnded(game, event, "cast-1", RESURRECTION)
    game:Advance(60)
    assert(#game.chat.sent == 1 and #game.printed == 0 and #game.chat.addonSent == 0,
        event .. ' must send no correction: the chat must hold the one line, not ' .. #game.chat.sent)
end
print('ok - stop, interrupt, failure, and success send no correction line')

-- Every cast start sends again. The monitor keeps no episode and no
-- memory of an earlier line, so a second attempt is heard: the first
-- line goes out, the first cast is interrupted, and the second, a
-- second and a half after the first, sends its line three seconds
-- after the first, as the spacing of the Announcer wants. A third cast
-- after the second succeeded sends a third line. Each line names the
-- player of its own cast.
game = world()
resurrect(game, "Tank", "cast-1")
game:Advance(1)
castEnded(game, "UNIT_SPELLCAST_INTERRUPTED", "cast-1", RESURRECTION)
game:Advance(0.5)
resurrect(game, "Rogue", "cast-2")
game:Advance(3.5)
castEnded(game, "UNIT_SPELLCAST_SUCCEEDED", "cast-2", RESURRECTION)
resurrect(game, "Mage", "cast-3")
game:Advance(3.0)
sent = game.chat.sent
local EXPECTED = { { "Resurrecting Tank.", 0.5 }, { "Resurrecting Rogue.", 3.5 }, { "Resurrecting Mage.", 6.5 } }
assert(#sent == #EXPECTED, 'three casts must send three lines, not ' .. #sent)
for index, line in ipairs(EXPECTED) do
    assert(sent[index].text == line[1] and sent[index].at == line[2],
        'line ' .. index .. ' must be "' .. line[1] .. '" at ' .. line[2] .. ', not "' .. tostring(sent[index].text)
            .. '" at ' .. tostring(sent[index].at))
end
print('ok - a new cast start sends again, three seconds after the last line')

-- The repeat gap is for mana lines. The same resurrecting line goes out
-- for every cast, and thirty seconds do not hold it: five resurrections
-- in a row, three seconds apart, are five lines in twelve and a half
-- seconds. The spacing of three seconds between any two lines holds.
-- Each cast succeeds after its line went out.
game = world()
local ATTEMPTS = {
    { "Tank", 0.5 }, { "Tank", 3.5 }, { "Tank", 6.5 }, { "Tank", 9.5 }, { "Tank", 12.5 },
}
for index, attempt in ipairs(ATTEMPTS) do
    resurrect(game, attempt[1], "cast-" .. index)
    game:Advance(1)
    castEnded(game, "UNIT_SPELLCAST_SUCCEEDED", "cast-" .. index, RESURRECTION)
    game:Advance(2)
end
sent = game.chat.sent
assert(#sent == 5, 'five casts must send five lines in thirty seconds, not ' .. #sent)
for index, attempt in ipairs(ATTEMPTS) do
    assert(sent[index].text == "Resurrecting " .. attempt[1] .. "." and sent[index].at == attempt[2],
        'line ' .. index .. ' must go out at ' .. attempt[2] .. ', not at ' .. tostring(sent[index].at))
end
assert(HealerOOM.Announcer.LastDrop() == nil, 'no resurrecting line may be held by the repeat gap')
print('ok - the 30-second repeat gap does not hold the resurrecting line')

-- A resurrection request clears no waiting line. Only the death request
-- clears the waiting lines, because no other line goes out while the
-- player is dead. Here the out-of-mana line goes out first, and the low
-- mana line, raised through the request interface of the Announcer as
-- the death suite does, waits behind it. The mana is plain, so that
-- gate 9 passes for both mana lines and only the queue decides. A
-- resurrection cast starts a moment later. The cast drops nothing: the
-- low mana line is still in the queue. The resurrecting line has the
-- higher priority and goes out next, three seconds after the
-- out-of-mana line. The low mana line is dropped on the poll after
-- that, as too old, with that reason and at that time, as any line that
-- waited is.
game = world(nil, function(w) w.mana.secret = false end)
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
HealerOOM.Announcer.Request("LOW_MANA", "Healer is low mana.")
resurrect(game, "Tank")
assert(HealerOOM.Announcer.LastDrop() == nil, 'a resurrection request must drop no waiting line')
game:Advance(3.0)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "Resurrecting Tank." and sent[2].at == 3.5,
    'the resurrecting line must go out three seconds after the out-of-mana line, at 3.5')
game:Advance(0.5)
local dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 2 and dropped ~= nil and dropped.kind == "LOW_MANA"
    and dropped.reason == "it waited longer than three seconds" and dropped.at == 4.0,
    'the low mana line must stay in the queue until it is too old, and be dropped at 4.0')
print('ok - a resurrection request clears no waiting line')

-- A waiting resurrecting line is checked again before it goes out, as
-- every line is. The line is still true while the cast that raised it
-- is the cast in progress. Here the out-of-mana line goes out first,
-- the resurrection cast starts behind it, and the cast ends inside the
-- wait, however it ends. On the next tick the line is dropped with its
-- reason, and nothing is sent later: no line, and no correction. Each
-- row is one of the five events that end a cast.
for _, event in ipairs(ENDING_EVENTS) do
    local game = world(nil, function(w) w.mana.secret = false end)
    HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.")
    game:Advance(0.5)
    resurrect(game, "Tank", "cast-1")
    assert(#game.chat.sent == 1, 'the resurrecting line must wait behind the out-of-mana line, before ' .. event)
    castEnded(game, event, "cast-1", RESURRECTION)
    game:Advance(0.5)
    local dropped = HealerOOM.Announcer.LastDrop()
    assert(#game.chat.sent == 1 and dropped ~= nil and dropped.kind == "RESURRECT"
        and dropped.text == "Resurrecting Tank." and dropped.reason == "the cast has ended" and dropped.at == 1.0,
        'a waiting resurrecting line whose cast ended by ' .. event .. ' must be dropped on the next tick, with the reason, not "'
            .. tostring(dropped and dropped.reason) .. '"')
    game:Advance(60)
    assert(#game.chat.sent == 1 and #game.printed == 0 and #game.chat.addonSent == 0,
        'after ' .. event .. ' ended the cast, nothing may be sent later: no line and no correction')
end
print('ok - a waiting resurrecting line is dropped with "the cast has ended" when its cast ends inside the wait')

-- The same wait with the cast still in progress sends the line three
-- seconds after the out-of-mana line, at 3.5, as today: the group
-- hears of the resurrection while the cast runs, and nothing is
-- dropped.
game = world(nil, function(w) w.mana.secret = false end)
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
resurrect(game, "Tank", "cast-1")
game:Advance(3.0)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "Resurrecting Tank." and sent[2].at == 3.5,
    'a waiting resurrecting line whose cast is still in progress must go out at 3.5, not ' .. tostring(sent[2] and sent[2].at))
assert(HealerOOM.Announcer.LastDrop() == nil, 'nothing may be dropped while the cast is in progress')

-- A press on another spell during the wait does not end the line. The
-- client sends that cast and fails it at once, and the end event names
-- the other cast. The resurrection is still the cast in progress, and
-- its line goes out at 3.5.
game = world(nil, function(w) w.mana.secret = false end)
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
resurrect(game, "Tank", "cast-1")
castSent(game, "Rogue", "cast-2", 2061)
castEnded(game, "UNIT_SPELLCAST_FAILED_QUIET", "cast-2", 2061)
game.player.casting = { castID = "cast-1", spellID = RESURRECTION }
game:Advance(3.0)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "Resurrecting Tank." and sent[2].at == 3.5,
    'the end of another cast must not drop the waiting line of the cast in progress')
print('ok - a waiting resurrecting line goes out at the 3-second mark while its cast is in progress')

-- An end event whose cast ID the game hides ends the cast in progress
-- as well. The monitor cannot tell which cast ended, and a line is kept
-- only while its cast is proven to be in progress.
game = world(nil, function(w) w.mana.secret = false end)
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
resurrect(game, "Tank", "cast-1")
castEnded(game, "UNIT_SPELLCAST_STOP", game.secret:Wrap("cast-1"), RESURRECTION)
game:Advance(0.5)
dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 1 and dropped ~= nil and dropped.kind == "RESURRECT" and dropped.reason == "the cast has ended",
    'a hidden cast ID on an end event must end the cast in progress, and drop the waiting line')
print('ok - a hidden cast ID on an end event ends the cast in progress')

-- %t is replaced at every occurrence, in the resurrecting message only,
-- and no other wildcard exists. A saved resurrecting message may name
-- the player as often as it likes: every %t becomes the name. The rest
-- of the text stays as it is saved, per cent signs and all.
game = world({ resurrectMessage = "%t, %t, %t: here I come. Resurrecting %t. 100% sure, %s." })
resurrect(game, "Tank")
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Tank, Tank, Tank: here I come. Resurrecting Tank. 100% sure, %s.",
    'every %t of the resurrecting message must become the name, and the rest of the text must stay, not "'
        .. tostring(game.chat.sent[1] and game.chat.sent[1].text) .. '"')
game = world({ resurrectMessage = "Raising %t, yes %t!" })
resurrect(game, game.secret:Wrap("Tank"))
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Raising a group member, yes a group member!",
    '"a group member" must replace every %t when nobody can be named')
print('ok - %t is replaced at every occurrence of the resurrecting message, and no other wildcard exists')

-- The other three messages keep a %t as text: the death line and the
-- two mana lines never name anybody. The mana is plain here, so
-- strategy A answers the mana lines: the healer is at 20 percent, then
-- at 2, and then dies.
game = world({ deathMessage = "Healer has died. %t", lowManaMessage = "%t is low mana.", oomMessage = "%t is OOM." },
    function(w) w.mana.secret = false end)
game.mana.current = 20000
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == "%t is low mana.", 'the low mana message must keep its %t as text')
game.mana.current = 2000
game:Advance(3.0)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "%t is OOM." and sent[2].at == 3.5, 'the out-of-mana message must keep its %t as text')
game.player.dead = true
game:Fire("PLAYER_DEAD")
game:Advance(3.0)
sent = game.chat.sent
assert(#sent == 3 and sent[3].text == "Healer has died. %t" and sent[3].at == 6.5, 'the death message must keep its %t as text')
print('ok - %t stays as text in the death message and in the two mana messages')
