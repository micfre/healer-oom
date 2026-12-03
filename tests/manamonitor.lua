-- Mana monitor: the module that turns the predicates of the mana reader
-- into episodes, and raises the low-mana and the out-of-mana requests.
-- The suite sets the mana of the simulated world, moves the clock, fires
-- the events of the game, and reads the chat recorder: the text, the
-- chat type, and the time of every line. The expected values come from
-- the specification: low mana at or below the low-mana threshold and
-- above zero, out of mana below its threshold and above zero, nothing at
-- exactly zero, once per episode, the re-arm at the threshold plus ten,
-- the same line at most once in thirty seconds, and any two lines three
-- seconds apart.

local ADDON = dofile('tests/addon.lua')

-- Every session of the suite, for the sweep at the end.
local SESSIONS = {}

-- A healer in a party of five in the open world, logged in at time zero.
-- The mana is plain, so strategy A answers the predicates. The maximum
-- is 100000, so one percent is 1000 points of mana. The poll ticks at
-- every half second from the login, and the first poll is at 0.5.
local function world(saved, setup)
    local game = ADDON(function(w)
        w.mana.secret = false
        if setup then setup(w) end
    end)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login(saved)
    SESSIONS[#SESSIONS + 1] = game
    return game
end

-- Sets the mana to a whole number of percent.
local function mana(game, percent)
    game.mana.current = percent * 1000
end

local LOW, OOM = "Healer is low mana.", "Healer is OOM."

-- Low mana fires when the mana is at or below the low-mana threshold,
-- 25 percent by default, and above zero. At 26 percent and above nothing
-- comes. From 25 down to 5 the group hears "Healer is low mana." on the
-- first poll, in the Party channel. The mana is already there at the
-- login, so the first poll is the crossing. The line never comes again
-- while the mana stays there: once per episode.
for _, percent in ipairs({ 100, 50, 26 }) do
    local game = world()
    mana(game, percent)
    game:Advance(2)
    assert(#game.chat.sent == 0, 'no line may come at ' .. percent .. ' percent')
end
for _, percent in ipairs({ 25, 24, 10, 5 }) do
    local game = world()
    mana(game, percent)
    game:Advance(0.5)
    local sent = game.chat.sent
    assert(#sent == 1 and sent[1].text == LOW and sent[1].type == "PARTY" and sent[1].target == nil,
        'at ' .. percent .. ' percent, the group must hear "Healer is low mana." in the Party channel, not ' .. #sent .. ' lines')
    assert(sent[1].at == 0.5, 'at ' .. percent .. ' percent, the line must come on the first poll, at 0.5')
    game:Advance(60)
    assert(#game.chat.sent == 1, 'at ' .. percent .. ' percent, the line must not come again while the mana stays')
    assert(#game.printed == 0, 'the addon must print nothing')
end
print('ok - low mana fires at or below 25 percent and above zero, once per episode')

-- Out of mana fires when the mana is below the out-of-mana threshold, 5
-- percent by default, and above zero. At exactly 5 percent only the low
-- mana line comes. A healer who is low and then runs dry hears both
-- lines: the low mana line, then the out-of-mana line, three seconds
-- after it. Neither line comes again while the mana stays.
local game = world()
mana(game, 20)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == LOW, 'at 20 percent, the low mana line comes first')
mana(game, 4)
game:Advance(0.5)
assert(#game.chat.sent == 1, 'the out-of-mana line must wait for the three seconds between any two lines')
game:Advance(3)
local sent = game.chat.sent
assert(#sent == 2 and sent[2].text == OOM and sent[2].type == "PARTY" and sent[2].at == 3.5,
    'at 4 percent, the group must hear "Healer is OOM." three seconds after the low mana line, at 3.5')
game:Advance(60)
assert(#game.chat.sent == 2, 'and neither line must come again while the mana stays')
print('ok - out of mana fires below 5 percent and above zero')

-- Exactly zero mana never sends a mana line. A talent change can set the
-- mana to zero, and that state is no news for the group. One point of
-- mana is above zero, even at zero percent, and sends the line.
game = world()
mana(game, 0)
game:Advance(60)
assert(#game.chat.sent == 0 and #game.printed == 0, 'no line may come at exactly zero mana')
game = world()
mana(game, 0)
game:Advance(1)
game.mana.current = 1
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == OOM and game.chat.sent[1].at == 1.5,
    'one point of mana is above zero: the group must hear "Healer is OOM." at 1.5')
print('ok - exactly zero mana never sends a mana line')

-- When one poll crosses both thresholds, only "Healer is OOM." is sent,
-- and the low mana threshold counts as announced for the episode. The
-- low mana line is never raised: nothing is dropped, and the last line
-- the Announcer dropped is still nothing.
game = world()
mana(game, 30)
game:Advance(1)
mana(game, 3)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == OOM and sent[1].at == 1.5,
    'a poll that crosses both thresholds must send only "Healer is OOM.", at 1.5, not ' .. #sent .. ' lines')
assert(HealerOOM.Announcer.LastDrop() == nil, 'the low mana line counts as announced and is never dropped')
game:Advance(60)
assert(#game.chat.sent == 1 and HealerOOM.Announcer.LastDrop() == nil,
    'and the low mana line must not come later for the same episode')
print('ok - a poll that crosses both thresholds sends only "Healer is OOM."')

-- The sweep over every session of the suite: no line went to Say or to
-- any chat type but the three channels, no addon message went out, and
-- nothing was printed.
for index, session in ipairs(SESSIONS) do
    for _, line in ipairs(session.chat.sent) do
        assert(line.type == "PARTY" or line.type == "RAID" or line.type == "CHANNEL",
            'session ' .. index .. ': a line went to ' .. tostring(line.type) .. ', which is not a channel of the addon')
    end
    assert(#session.chat.addonSent == 0, 'session ' .. index .. ': the addon must never send addon messages')
    assert(#session.printed == 0, 'session ' .. index .. ': the addon must print nothing')
end
print('ok - no line of the suite went to Say or to any other chat type, no addon message went out, nothing was printed')
