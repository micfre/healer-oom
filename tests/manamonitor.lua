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

-- Each threshold announces once per episode, and again when the mana
-- reaches the re-arm point, the threshold plus ten, and crosses again.
-- The re-arm point of the low-mana threshold of 25 is 35. Inside the
-- episode the line stays quiet, however the mana moves, and the quiet
-- is the episode and not the thirty-second gap: the gap is long over.
-- At exactly 35 the episode ends, and the next crossing sends the line.
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 30)
game:Advance(30)
mana(game, 20)
game:Advance(2)
assert(#game.chat.sent == 1, 'the low mana line must not come again inside the episode, at 32.5')
mana(game, 34)
game:Advance(1)
mana(game, 20)
game:Advance(2)
assert(#game.chat.sent == 1, '34 is below the re-arm point: the episode goes on')
mana(game, 35)
game:Advance(0.5)
mana(game, 20)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == LOW and sent[2].at == 36.5,
    'after the mana reached 35, the next crossing must send the line again, at 36.5')
print('ok - the low mana threshold re-arms at the threshold plus ten, and announces again at the next crossing')

-- The out-of-mana threshold re-arms the same way, at 5 plus ten, which
-- is 15.
game = world()
mana(game, 4)
game:Advance(0.5)
mana(game, 14)
game:Advance(31)
mana(game, 4)
game:Advance(1)
assert(#game.chat.sent == 1, '14 is below the re-arm point of 15: the out-of-mana line must not come again, at 32.5')
mana(game, 15)
game:Advance(0.5)
mana(game, 4)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == OOM and sent[2].at == 33.5,
    'after the mana reached 15, the next crossing must send the out-of-mana line again, at 33.5')
print('ok - the out-of-mana threshold re-arms at the threshold plus ten')

-- The two episodes are separate. A dip below the out-of-mana threshold
-- inside a low-mana episode sends the out-of-mana line and nothing
-- else. Each episode goes on until its own re-arm point: a second dip
-- inside the out-of-mana episode sends nothing, and the low-mana
-- episode outlasts it, through 30 percent, until the mana reaches 35.
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 4)
game:Advance(3.5)
sent = game.chat.sent
assert(#sent == 2 and sent[1].text == LOW and sent[1].at == 0.5 and sent[2].text == OOM and sent[2].at == 3.5,
    'the low mana line comes at 0.5 and the out-of-mana line at 3.5')
mana(game, 10)
game:Advance(2)
mana(game, 4)
game:Advance(2)
assert(#game.chat.sent == 2, 'a second dip inside the out-of-mana episode, at 6.0, must send nothing')
mana(game, 20)
game:Advance(2)
mana(game, 30)
game:Advance(2)
mana(game, 24)
game:Advance(2)
assert(#game.chat.sent == 2, 'a new dip below 25 at 12.0 is still the low-mana episode: nothing until the mana reaches 35')
mana(game, 35)
game:Advance(17.5)
mana(game, 24)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 3 and sent[3].text == LOW and sent[3].at == 32.0,
    'after the mana reached 35, the next dip must send the low mana line again, at 32.0')
print('ok - the two episodes are separate, and each ends at its own re-arm point')

-- The re-arm point follows the thresholds of the settings. With the
-- low-mana threshold at 50 and the out-of-mana threshold at 1, the
-- re-arm points are 60 and 11. Half a percent is below the threshold of
-- 1, and exactly one percent is not.
game = world({ lowManaThreshold = 50, oomThreshold = 1 })
mana(game, 45)
game:Advance(0.5)
mana(game, 55)
game:Advance(31)
mana(game, 45)
game:Advance(1)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == LOW, 'with the threshold at 50, the episode goes on until 60')
mana(game, 60)
game:Advance(0.5)
mana(game, 45)
game:Advance(0.5)
assert(#game.chat.sent == 2 and game.chat.sent[2].text == LOW and game.chat.sent[2].at == 33.5,
    'after 60, the next crossing sends the line, at 33.5')
game:Advance(3)
game.mana.current = 500
game:Advance(0.5)
assert(#game.chat.sent == 3 and game.chat.sent[3].text == OOM and game.chat.sent[3].at == 37.0,
    'half a percent is below the out-of-mana threshold of 1: the line comes at 37.0')
game.mana.current = 1000
game:Advance(2)
game.mana.current = 11000
game:Advance(0.5)
game.mana.current = 1000
game:Advance(2)
assert(#game.chat.sent == 3 and HealerOOM.Announcer.LastDrop() == nil,
    'exactly one percent is not below the threshold, and the episode ends at 11 and not before')
print('ok - the re-arm point follows the thresholds of the settings')

-- "Announced" means sent. An episode that is active and not yet sent
-- keeps raising its line on every poll, and the Announcer drops it with
-- the reason while the thirty-second gap lasts. So a second episode
-- that starts inside the gap is not lost: re-arm at the threshold plus
-- ten and cross again within thirty seconds gives exactly one more
-- line, at the thirty-second mark.
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 40)
game:Advance(1)
mana(game, 20)
game:Advance(1.5)
local dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 1, 'the second episode starts inside the gap: no line yet')
assert(dropped ~= nil and dropped.kind == "LOW_MANA" and dropped.text == LOW,
    'the line of the second episode must be dropped, not queued')
assert(dropped.reason == "repeat gap: this line went out less than 30 seconds ago" and dropped.at == 3.0,
    'and raised again on every poll: the last drop is on the last poll, at 3.0, not ' .. tostring(dropped.at))
game:Advance(27)
dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 1 and dropped.at == 30.0
    and dropped.reason == "repeat gap: this line went out less than 30 seconds ago",
    'the line must stay dropped until the gap is over: the poll at 30.0 is still inside it')
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == LOW and sent[2].at == 30.5,
    'the first poll after the gap must send the line, at 30.5: exactly one more line')
game:Advance(30)
assert(#game.chat.sent == 2, 'and once sent, the episode has had its line')
print('ok - re-arm and cross again within 30 seconds gives exactly one more line, at the 30-second mark')

-- When the mana recovers past the re-arm point while the line waits for
-- the gap, the episode ends, and the line never goes out.
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 40)
game:Advance(0.5)
mana(game, 20)
game:Advance(1)
assert(#game.chat.sent == 1 and HealerOOM.Announcer.LastDrop().at == 2.0, 'the second episode is held by the gap at 2.0')
mana(game, 40)
game:Advance(30)
assert(#game.chat.sent == 1, 'the mana recovered past the re-arm point: the held line must never go out')
print('ok - a held line never goes out when its episode ends')

-- A line held back by a gate goes out when the gate opens. The chat
-- lockdown drops the line on every poll with its reason, and the monitor
-- raises it again, so the group hears it on the first poll after the
-- lockdown ends, while the mana is still low.
game = world()
mana(game, 20)
game.chat.lockdown = true
game:Advance(5)
dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 0 and dropped.reason == "the game blocks addon chat: the chat lockdown is on" and dropped.at == 5.0,
    'under the lockdown, the line must be dropped on every poll with the reason of the gate')
game.chat.lockdown = false
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == LOW and sent[1].at == 5.5,
    'the line must go out on the first poll after the lockdown ends, at 5.5')
game:Advance(5)
assert(#game.chat.sent == 1 and HealerOOM.Announcer.LastDrop().at == 5.0,
    'and the episode is announced: nothing is raised or dropped after the line went out')
print('ok - a line held back by a gate goes out when the gate opens')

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
