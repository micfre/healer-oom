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
