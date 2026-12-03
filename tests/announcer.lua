-- Announcer: the only module that sends chat. It holds one waiting
-- request per announcement kind, drops the requests that expired or that
-- are no longer true, picks the one with the highest priority, passes it
-- through Context, keeps three seconds between any two lines, and sends
-- it to the Party, the Raid, or the custom channel. A line that cannot
-- go out is dropped with a reason, never queued. The suite raises
-- requests the way the monitors of later tickets do, through the request
-- interface of the Announcer, moves the clock, and reads the chat
-- recorder: the text, the chat type, the target, the order, and the time
-- of every line.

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

-- Raises a request the way a monitor does: the kind of the announcement,
-- the line, and a check that answers whether the line is still true. A
-- request without a check stays true.
local function raise(kind, text, stillTrue)
    return HealerOOM.Announcer.Request(kind, text, stillTrue or function() return true end)
end

-- The last line the Announcer dropped: its kind, its reason, and its time.
local function lastDrop()
    return HealerOOM.Announcer.LastDrop()
end

-- A request goes out on the next poll. Nothing goes out before it, and
-- nothing is printed: the Announcer speaks to the group only.
local game = world()
assert(raise("DEATH", "Healer has died.") == true, 'a request must be taken')
assert(#game.chat.sent == 0, 'a request must wait for the poll')
game:Advance(0.5)
local sent = game.chat.sent
assert(#sent == 1, 'one request must send one line, not ' .. #sent)
assert(sent[1].text == "Healer has died." and sent[1].type == "PARTY" and sent[1].target == nil,
    'the line must go to the Party channel, with no target')
assert(sent[1].at == 0.5 and sent[1].n == 1, 'the line must go out on the first poll after the request')
assert(#game.printed == 0, 'the Announcer must print nothing')
print('ok - a request goes out on the next poll, to the Party channel, and nothing is printed')
