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

-- Closes the layout channel of the world: every width comes back as a
-- secret, so the curve probe cannot work. With the mana secret too,
-- strategy C is the strategy at work.
local function closed(w)
    w.layout.secret = true
end

-- Sets the mana to a whole number of percent.
local function mana(game, percent)
    game.mana.current = percent * 1000
end

-- The strategy of the mana reader at work in the session, the way the
-- status block reads it.
local function strategyAtWork()
    return HealerOOM.ManaReader.Status().strategy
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

-- A line that waits for its turn is checked again, and dropped when it is
-- no longer true. The low mana line goes out at 0.5. The mana drops
-- below the out-of-mana threshold at 1.0, and that line waits for the
-- three seconds. The healer drinks at 1.5: the line is dropped on that
-- poll, and never sent.
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 4)
game:Advance(0.5)
assert(#game.chat.sent == 1, 'the out-of-mana line waits for the three seconds between two lines')
mana(game, 60)
game:Advance(0.5)
local dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 1 and dropped.kind == "OUT_OF_MANA" and dropped.reason == "it is no longer true" and dropped.at == 1.5,
    'a waiting line must be dropped on the first poll after it stopped being true, at 1.5')
game:Advance(10)
assert(#game.chat.sent == 1, 'and it must never go out')
-- The zero rule holds for a waiting line too: the mana falls to exactly
-- zero while the line waits, and the line is dropped.
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 4)
game:Advance(0.5)
mana(game, 0)
game:Advance(0.5)
dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 1 and dropped.kind == "OUT_OF_MANA" and dropped.reason == "it is no longer true" and dropped.at == 1.5,
    'a waiting line must be dropped when the mana reaches exactly zero, at 1.5')
game:Advance(10)
assert(#game.chat.sent == 1, 'and it must never go out at zero mana')
print('ok - a waiting mana line is dropped when it is no longer true, or when the mana reaches zero')

-- The lines go out in combat and out of combat.
for _, inCombat in ipairs({ false, true }) do
    local game = world()
    game.player.inCombat = inCombat
    mana(game, 20)
    game:Advance(0.5)
    mana(game, 4)
    game:Advance(3)
    local sent = game.chat.sent
    assert(#sent == 2 and sent[1].text == LOW and sent[1].at == 0.5 and sent[2].text == OOM and sent[2].at == 3.5,
        'in combat = ' .. tostring(inCombat) .. ', both lines must go out, at 0.5 and at 3.5')
end
print('ok - the mana lines go out in combat and out of combat')

-- The lines are the saved messages, and they go to the channel of the
-- settings: Raid with the chat type RAID, and a custom channel by name.
game = world({ lowManaMessage = "Mana is going.", oomMessage = "No mana." })
mana(game, 20)
game:Advance(0.5)
mana(game, 4)
game:Advance(3)
assert(game.chat.sent[1].text == "Mana is going." and game.chat.sent[2].text == "No mana.",
    'the lines must be the saved messages')
game = world({ channel = "RAID", groupType = "RAID" })
game.group:SetRaid(8)
mana(game, 3)
game:Advance(0.5)
assert(game.chat.sent[1].text == OOM and game.chat.sent[1].type == "RAID" and game.chat.sent[1].target == nil,
    'the out-of-mana line must go to the Raid channel in a raid')
game = world({ channel = "CUSTOM", customChannel = "healercd" })
game.chat:Join("healercd")
mana(game, 20)
game:Advance(0.5)
assert(game.chat.sent[1].type == "CHANNEL" and game.chat.sent[1].target == "healercd",
    'the low mana line must go to the custom channel, by name')
print('ok - the lines are the saved messages, and they go to the configured channel')

-- A mana line is dropped with a reason when the reader has no answer:
-- gate 9. The monitor raises nothing then, because no predicate answers.
-- A mana line that reaches the Announcer all the same, as the manual
-- announce can, is dropped on its poll with the reason of the gate. The
-- death line still goes out. The mana is secret, the layout channel is
-- closed, and the client has no combat question: no strategy works.
game = world(nil, function(w)
    w.mana.secret = true
    closed(w)
    w:RemoveApi("InCombatLockdown")
end)
mana(game, 20)
game:Advance(2)
assert(#game.chat.sent == 0 and HealerOOM.Announcer.LastDrop() == nil, 'with no answer, the monitor raises nothing, and nothing is dropped')
HealerOOM.Announcer.Request("LOW_MANA", LOW)
HealerOOM.Announcer.Request("OUT_OF_MANA", OOM)
game:Advance(0.5)
dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 0 and dropped.kind == "LOW_MANA" and dropped.text == LOW and dropped.at == 0.5 + 2,
    'a mana line without an answer must be dropped, not sent')
assert(dropped.reason == "the mana cannot be read: no strategy works",
    'the reason must be the one of gate 9, not "' .. tostring(dropped.reason) .. '"')
game.player.dead = true
game:Fire("PLAYER_DEAD")
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Healer has died." and game.chat.sent[1].at == 3.0,
    'and the death line still goes out, at 3.0')
-- Under strategy C the out-of-mana line has an answer and the low mana
-- line has none.
game = world(nil, function(w)
    w.mana.secret = true
    closed(w)
end)
HealerOOM.Announcer.Request("LOW_MANA", LOW)
game:Advance(0.5)
dropped = HealerOOM.Announcer.LastDrop()
assert(#game.chat.sent == 0 and dropped.kind == "LOW_MANA"
    and dropped.reason == "strategy C sees failed casts only: the low mana line has no answer",
    'under strategy C, a low mana line must be dropped with the reason of gate 9, not "' .. tostring(dropped.reason) .. '"')
HealerOOM.Announcer.Request("OUT_OF_MANA", OOM)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == OOM and game.chat.sent[1].at == 1.0,
    'under strategy C, the out-of-mana line has an answer and goes out, at 1.0')
print('ok - a mana line is dropped with a reason when the reader has no answer')

-- The poll asks only for the predicates it needs. The simulation counts
-- the reads of the mana, and under strategy A a read is a predicate. A
-- poll with no active episode asks the two thresholds and nothing else.
-- A poll with an active episode asks its re-arm point and the threshold
-- of the other episode, and the threshold of the active episode never.
-- With both episodes active, a poll asks the two re-arm points and no
-- threshold. "Above zero" is asked only when a threshold is crossed.
-- A line that waits for the gap costs two more on every poll: the check
-- of the waiting line. So a poll with no active episode asks fewer
-- predicates than one with.
local function readsPerPoll(game, polls)
    local before = game.mana.reads
    game:Advance(0.5 * polls)
    return (game.mana.reads - before) / polls
end
game = world()
mana(game, 50)
game:Advance(0.5)
assert(readsPerPoll(game, 10) == 2, 'no episode: a poll must ask the two thresholds, two reads')
game = world()
mana(game, 20)
game:Advance(0.5)
assert(readsPerPoll(game, 10) == 2, 'the low mana episode active: a poll must ask its re-arm point and the out-of-mana threshold, two reads')
game = world()
mana(game, 3)
game:Advance(0.5)
assert(readsPerPoll(game, 10) == 2, 'both episodes active: a poll must ask the two re-arm points, two reads')
game = world()
mana(game, 20)
game:Advance(0.5)
mana(game, 40)
game:Advance(0.5)
mana(game, 20)
game:Advance(1.5)
local waiting = readsPerPoll(game, 10)
assert(waiting == 4, 'an episode that waits for the gap: a poll must ask four, two for the monitor and two for the check of the line, not ' .. waiting)
assert(2 < waiting, 'a poll with no active episode must ask fewer predicates than one with')
-- The poll that crosses one threshold asks three for the monitor, and
-- the line it raises is checked once before it goes out: five reads.
game = world()
mana(game, 20)
local before = game.mana.reads
game:Advance(0.5)
assert(game.mana.reads - before == 5, 'the crossing poll must ask five reads, not ' .. (game.mana.reads - before))
print('ok - a poll asks only for the predicates it needs')

-- Under strategy C the group hears "Healer is OOM." after a failed cast,
-- on the poll after the message, and only in combat. The mana is secret
-- and the layout channel is closed, so the knobs of the mana mean
-- nothing here: no low mana line ever comes, and the zero-mana rule
-- cannot be checked. The monitor raises the line once per heard cast,
-- and the reader hears one cast in sixty seconds, so that is the rhythm
-- of the lines.
game = world(nil, function(w)
    w.mana.secret = true
    closed(w)
end)
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(#game.chat.sent == 0, 'the line must wait for the poll')
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == OOM and sent[1].type == "PARTY" and sent[1].at == 0.5,
    'a failed cast in combat must send "Healer is OOM." on the next poll, at 0.5')
game:Advance(30)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game:Advance(30)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2 and sent[2].at == 61.0,
    'a cast thirty seconds after the first is not heard, and one sixty seconds after it is: the next line comes at 61.0')
game.player.inCombat = false
game:Advance(60)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game.mana.current = 1000
game:Advance(30)
assert(#game.chat.sent == 2, 'out of combat a failed cast sends nothing, and no low mana line ever comes under strategy C')
assert(#game.printed == 0, 'the addon must print nothing')
print('ok - under strategy C a failed cast in combat sends "Healer is OOM." on the next poll')

-- The line from a failed cast waits its turn like any other line.
-- Nothing can check it later, so it carries no check and stays true for
-- the life of the request. A failed cast right after another line waits
-- for the three seconds between two lines and goes out at the
-- three-second mark. Nothing is dropped: the limit of the Announcer on a
-- waiting line, three seconds, is what handles staleness.
game = world(nil, function(w)
    w.mana.secret = true
    closed(w)
end)
game.player.inCombat = true
HealerOOM.Announcer.Request("RESURRECT", "Resurrecting %t.")
game:Advance(0.5)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game:Advance(2.5)
assert(#game.chat.sent == 1 and HealerOOM.Announcer.LastDrop() == nil,
    'the out-of-mana line must wait for the three seconds between two lines, and nothing must be dropped')
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == OOM and sent[2].at == 3.5,
    'and the line must go out at the three-second mark, at 3.5, not be lost')
game:Advance(10)
assert(#game.chat.sent == 2 and HealerOOM.Announcer.LastDrop() == nil, 'and once is once')
print('ok - under strategy C the line from a failed cast waits its turn and goes out at the 3-second mark')

-- Under strategy B the curve probe answers the predicates, and the lines
-- follow the mana as under strategy A. The mana is secret and the layout
-- channel is open. The simulation counts the asks for the mana in
-- percent, and under strategy B a predicate is one ask. The poll that
-- crosses the low-mana threshold asks three for the monitor and two for
-- the check of the line, and a poll after it asks two.
game = world(nil, function(w) w.mana.secret = true end)
assert(strategyAtWork() == "B", 'with the mana secret and the layout channel open, strategy B must answer the monitor')
mana(game, 20)
local asks = game.mana.percentReads
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == LOW and sent[1].at == 0.5,
    'under strategy B at 20 percent, the group must hear "Healer is low mana." on the first poll, at 0.5')
assert(game.mana.percentReads - asks == 5,
    'under strategy B, the crossing poll must ask five predicates, not ' .. (game.mana.percentReads - asks))
asks = game.mana.percentReads
game:Advance(0.5)
assert(game.mana.percentReads - asks == 2, 'and the poll after it must ask two, the re-arm point and the other threshold')
assert(#game.chat.sent == 1, 'and once is once under strategy B too')
print('ok - under strategy B the curve probe answers the monitor, and a poll asks only the predicates it needs')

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
