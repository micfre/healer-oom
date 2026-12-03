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

-- Every session of the suite, for the sweep at the end.
local SESSIONS = {}

-- A healer in a party of five in the open world, logged in at time zero.
-- The poll ticks at every half second from then. The mana is plain, so
-- strategy A answers both mana lines and gate 9 passes for them: this
-- suite is about the queue, not about the mana reader.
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

-- Raises a request the way a monitor does: the kind of the announcement,
-- the line, a check that answers whether the line is still true, and a
-- function to call when the line went out. A request without a check
-- stays true, and one without the function hears nothing.
local function raise(kind, text, stillTrue, onSent)
    return HealerOOM.Announcer.Request(kind, text, stillTrue or function() return true end, onSent)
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

-- Routing. The channel of the settings picks the chat type. Raid sends
-- with RAID and no target. A custom channel sends with CHANNEL and the
-- channel name as the target. Party reaches the subgroup of a raid, so
-- it stays PARTY in a raid.
local game = world({ channel = "RAID", groupType = "RAID" })
game.group:SetRaid(8)
raise("DEATH", "Healer has died.")
game:Advance(0.5)
assert(game.chat.sent[1].type == "RAID" and game.chat.sent[1].target == nil,
    'the Raid channel must send with the chat type RAID and no target')

game = world({ channel = "CUSTOM", customChannel = "healercd" })
game.chat:Join("healercd")
raise("DEATH", "Healer has died.")
game:Advance(0.5)
assert(game.chat.sent[1].type == "CHANNEL" and game.chat.sent[1].target == "healercd",
    'a custom channel must send with the chat type CHANNEL and the channel name as the target')

game = world({ groupType = "RAID" })
game.group:SetRaid(8)
raise("DEATH", "Healer has died.")
game:Advance(0.5)
assert(game.chat.sent[1].type == "PARTY", 'the Party channel must stay PARTY in a raid, where it reaches the subgroup')
print('ok - the channel routes the line to Party, to Raid, or to the custom channel by name')

-- Say is never used. The client defaults a missing chat type to Say, and
-- the specification offers no Say channel: a saved Say falls back to
-- Party, and no line of this suite goes anywhere but the three channels.
game = world({ channel = "SAY" })
raise("DEATH", "Healer has died.")
game:Advance(0.5)
assert(game.chat.sent[1].type == "PARTY", 'a saved Say channel must fall back to Party, and never to Say')
print('ok - Say is never used: a saved Say falls back to Party')

-- At least three seconds between any two lines. A line raised right after
-- a send waits for its turn. The polls at 1.0, 1.5, 2.0, 2.5, and 3.0
-- come too early for it; the poll at 3.5 is the first that may send.
local game = world()
raise("DEATH", "Healer has died.")
game:Advance(0.5)
raise("OUT_OF_MANA", "Healer is OOM.")
game:Advance(3.0)
local sent = game.chat.sent
assert(#sent == 2, 'the second line must wait and then go out: two lines, not ' .. #sent)
assert(sent[1].text == "Healer has died." and sent[1].at == 0.5, 'the first line goes out at 0.5')
assert(sent[2].text == "Healer is OOM." and sent[2].at == 3.5,
    'the second line must go out three seconds after the first, at 3.5, not at ' .. tostring(sent[2].at))
print('ok - at least three seconds pass between any two lines')

-- A waiting line is dropped when it waited longer than three seconds.
-- Two mana lines are raised together: the out-of-mana line goes first,
-- the low mana line waits behind it, and on the poll at 3.5 it has
-- waited 3.5 seconds. It is dropped, and it never comes.
game = world()
raise("LOW_MANA", "Healer is low mana.")
raise("OUT_OF_MANA", "Healer is OOM.")
game:Advance(10)
sent = game.chat.sent
assert(#sent == 1 and sent[1].text == "Healer is OOM.", 'a line that waited longer than three seconds must never go out')
local dropped = lastDrop()
assert(dropped ~= nil and dropped.kind == "LOW_MANA" and dropped.reason == "it waited longer than three seconds",
    'the drop of the old line must be recorded with its reason')
assert(dropped.at == 3.5, 'the old line must be dropped on the first poll after its three seconds, at 3.5')
print('ok - a waiting line is dropped when it waited longer than three seconds')

-- A waiting line is dropped when it is no longer true. The line is
-- checked on every poll, and again right before it would go out.
game = world()
raise("DEATH", "Healer has died.")
game:Advance(0.5)
local oom = true
raise("OUT_OF_MANA", "Healer is OOM.", function() return oom end)
game:Advance(0.5)
assert(#game.chat.sent == 1, 'the second line waits for its turn on the poll at 1.0')
oom = false
game:Advance(10)
assert(#game.chat.sent == 1, 'a line that is no longer true must not go out')
dropped = lastDrop()
assert(dropped.kind == "OUT_OF_MANA" and dropped.reason == "it is no longer true" and dropped.at == 1.5,
    'the line must be dropped on the first poll after it stopped being true, at 1.5')
local game = world()
raise("RESURRECT", "Resurrecting %t.", function() return false end)
game:Advance(10)
assert(#game.chat.sent == 0, 'a line that is not true on the first poll must not go out')
assert(lastDrop().reason == "it is no longer true" and lastDrop().at == 0.5,
    'the line must be dropped on the first poll, with its reason')
print('ok - a waiting line is dropped when it is no longer true')

-- A check may name the reason. A monitor knows why its line stopped
-- being true, and the reason of the last dropped line is kept for the
-- status block: the check answers false and the reason. A check that
-- answers false alone leaves the reason of the Announcer.
game = world()
raise("DEATH", "Healer has died.")
game:Advance(0.5)
raise("RESURRECT", "Resurrecting %t.", function() return false, "the cast has ended" end)
game:Advance(0.5)
assert(#game.chat.sent == 1 and lastDrop().kind == "RESURRECT"
    and lastDrop().reason == "the cast has ended" and lastDrop().at == 1.0,
    'a check that answers false with a reason must have that reason kept, not "' .. tostring(lastDrop().reason) .. '"')
raise("LOW_MANA", "Healer is low mana.", function() return false end)
game:Advance(0.5)
assert(#game.chat.sent == 1 and lastDrop().kind == "LOW_MANA" and lastDrop().reason == "it is no longer true",
    'a check that answers false alone must leave the reason of the Announcer')
print('ok - a check may name the reason of its dropped line, and the Announcer keeps it')

-- Priority when several lines wait: death first, then out of mana, then
-- resurrecting, then low mana. Each row is one pair, written with the
-- lower priority first so that the order of raising decides nothing. A
-- pair with the death line raises it first, because a death line that
-- arrives later clears the other line, as the death suite shows. Both
-- lines of a pair wait for the same turn, at 3.5. The one with the
-- higher priority goes out, and the other is too old on the next poll.
local TEXT = {
    DEATH = "Healer has died.",
    OUT_OF_MANA = "Healer is OOM.",
    RESURRECT = "Resurrecting %t.",
    LOW_MANA = "Healer is low mana.",
}
local PAIRS = {
    { "LOW_MANA", "OUT_OF_MANA", "OUT_OF_MANA" },
    { "RESURRECT", "OUT_OF_MANA", "OUT_OF_MANA" },
    { "LOW_MANA", "RESURRECT", "RESURRECT" },
    { "OUT_OF_MANA", "DEATH", "DEATH" },
    { "RESURRECT", "DEATH", "DEATH" },
    { "LOW_MANA", "DEATH", "DEATH" },
}
for _, pair in ipairs(PAIRS) do
    local game = world()
    raise("DEATH", TEXT.DEATH)
    game:Advance(0.5)
    if pair[2] == "DEATH" then
        raise("DEATH", TEXT.DEATH)
        raise(pair[1], TEXT[pair[1]])
    else
        raise(pair[1], TEXT[pair[1]])
        raise(pair[2], TEXT[pair[2]])
    end
    game:Advance(3.0)
    local sent = game.chat.sent
    assert(#sent == 2 and sent[2].text == TEXT[pair[3]] and sent[2].at == 3.5,
        'between ' .. pair[1] .. ' and ' .. pair[2] .. ', the ' .. pair[3] .. ' line must go out first, at 3.5')
    game:Advance(0.5)
    assert(#game.chat.sent == 2 and lastDrop().reason == "it waited longer than three seconds",
        'the other line of the pair must then be dropped as too old')
end
print('ok - the priority is death, then out of mana, then resurrecting, then low mana')

-- The four lines together, end to end. Every monitor exists now, so all
-- four announcements can wait in the queue at once. The four requests
-- come in the same tick. The death line goes first, because a death
-- line that arrives later clears the others, as the death suite shows.
-- The other three come after it, from the lowest priority to the
-- highest, and each is raised again on every poll while it waits, the
-- way a monitor does while its episode lasts. So no line is dropped as
-- too old, and only the priority decides the order: death at 0.5, then
-- out of mana at 3.5, then resurrecting at 6.5, then low mana at 9.5.
-- Any two lines are three seconds apart, and nothing is dropped.
game = world()
local pending = { LOW_MANA = true, RESURRECT = true, OUT_OF_MANA = true }
local function keepWaiting()
    for kind in pairs(pending) do
        raise(kind, TEXT[kind], nil, function() pending[kind] = nil end)
    end
end
raise("DEATH", TEXT.DEATH)
keepWaiting()
HealerOOM.OnPoll(keepWaiting)
game:Advance(10)
sent = game.chat.sent
local ORDER = { "Healer has died.", "Healer is OOM.", "Resurrecting %t.", "Healer is low mana." }
assert(#sent == 4, 'four waiting lines must go out as four lines, not ' .. #sent)
for index, text in ipairs(ORDER) do
    assert(sent[index].text == text and sent[index].at == 0.5 + 3 * (index - 1),
        'line ' .. index .. ' must be "' .. text .. '" at ' .. (0.5 + 3 * (index - 1)) .. ', not "'
            .. tostring(sent[index].text) .. '" at ' .. tostring(sent[index].at))
end
assert(lastDrop() == nil and next(pending) == nil,
    'no line may be dropped when all four wait: the order must come from the priority alone')
print('ok - with all four lines waiting, death goes first, then out of mana, then resurrecting, then low mana')

-- A line is dropped, never queued, with a recorded reason when the channel
-- is not available, under lockdown, with the restriction state above zero,
-- or when the game refuses the send. The lockdown and the restriction
-- state are answers of the simulation, not enforcement: the recorder
-- shows that the addon dropped its line itself. Each row is one reason,
-- with the saved settings, the knob, and how the knob goes back to
-- normal. After the drop the world heals, the clock runs, and a new
-- request goes out on the next poll: the dropped line never came back,
-- and the Announcer still works.
local DROPS = {
    { "the channel is not available",
        { channel = "RAID" }, function() end,
        "the Raid channel is not available: you are not in a raid",
        function(g) HealerOOM.SetSetting("channel", "PARTY") end },
    { "the chat lockdown is on",
        {}, function(g) g.chat.lockdown = true end,
        "the game blocks addon chat: the chat lockdown is on",
        function(g) g.chat.lockdown = false end },
    { "the restriction state is activating",
        {}, function(g) g.chat.restriction = 1 end,
        "the game restricts addon chat: the restriction state is 1",
        function(g) g.chat.restriction = 0 end },
    { "the restriction state is active",
        {}, function(g) g.chat.restriction = 2 end,
        "the game restricts addon chat: the restriction state is 2",
        function(g) g.chat.restriction = 0 end },
    { "the game refuses the send and fires the blocked event",
        {}, function(g) g.chat.refuse = "blocked" end,
        "the game refused the send",
        function(g) g.chat.refuse = false end },
    { "the game refuses the send and fires the forbidden event",
        {}, function(g) g.chat.refuse = "forbidden" end,
        "the game refused the send",
        function(g) g.chat.refuse = false end },
    { "the game refuses the send and raises",
        {}, function(g) g.chat.refuse = "error" end,
        "the game refused the send",
        function(g) g.chat.refuse = false end },
}
for _, case in ipairs(DROPS) do
    local game = world(case[2])
    case[3](game)
    raise("DEATH", "Healer has died.")
    game:Advance(0.5)
    assert(#game.chat.sent == 0, 'a line must not go out when ' .. case[1])
    local dropped = lastDrop()
    assert(dropped ~= nil and dropped.kind == "DEATH" and dropped.text == "Healer has died.",
        'the drop must be recorded with its kind and its line, when ' .. case[1])
    assert(dropped.reason == case[4] and dropped.at == 0.5,
        'the drop must carry the reason "' .. case[4] .. '" at 0.5, when ' .. case[1] .. ', not "'
            .. tostring(dropped.reason) .. '"')
    case[5](game)
    game:Advance(10)
    assert(#game.chat.sent == 0, 'a dropped line is never queued again: nothing may come when ' .. case[1])
    raise("DEATH", "Healer has died.")
    game:Advance(0.5)
    assert(#game.chat.sent == 1 and game.chat.sent[1].at == 11.0,
        'after the world heals, a new request must go out on the next poll, when ' .. case[1])
end
print('ok - a line is dropped, never queued, with a reason: no channel, lockdown, restriction, refused send')

-- A build without the chat-send function drops the line with a reason, and
-- sends again when the function comes back. The lockdown check stays, so
-- gate 8 passes and the send itself is what fails.
local game = world(nil, function(w) w:RemoveApi("C_ChatInfo.SendChatMessage") end)
raise("DEATH", "Healer has died.")
game:Advance(0.5)
assert(#game.chat.sent == 0 and lastDrop().reason == "this client cannot send addon chat",
    'a missing chat-send function must drop the line with its reason, not "' .. tostring(lastDrop().reason) .. '"')
game:RestoreApi("C_ChatInfo.SendChatMessage")
raise("DEATH", "Healer has died.")
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].at == 1.0, 'the line goes out again once the function is back')
print('ok - a missing chat-send function drops the line with a reason')

-- A monitor hears when its line went out. The fourth argument of a
-- request is a function the Announcer calls when it sends the line, and
-- only then: a line that waits has not been heard, and a line that is
-- dropped never calls it. So "announced" means sent, never requested.
local game = world()
local heard = 0
raise("DEATH", "Healer has died.", nil, function() heard = heard + 1 end)
assert(heard == 0, 'a line that waits is not announced')
game:Advance(0.5)
assert(heard == 1, 'the monitor must hear that its line went out')
game:Advance(10)
assert(heard == 1, 'and once is once')
local dropped = world({ enabled = false })
heard = 0
raise("DEATH", "Healer has died.", nil, function() heard = heard + 1 end)
dropped:Advance(2)
assert(heard == 0 and lastDrop() ~= nil, 'a line that is dropped is never announced')
print('ok - a request can hear when its line went out, and a dropped line never hears it')

-- The same mana line goes out at most once in thirty seconds. A request
-- for that line inside the gap is dropped on its poll with the reason,
-- never queued. The first request after the gap goes out on its poll.
-- The line went out at 0.5; a request at 29.5 is still inside the gap on
-- the poll at 30.0, and a request at 30.0 goes out on the poll at 30.5.
local game = world()
raise("LOW_MANA", "Healer is low mana.")
game:Advance(0.5)
raise("LOW_MANA", "Healer is low mana.")
game:Advance(0.5)
local sent = game.chat.sent
local dropped = lastDrop()
assert(#sent == 1 and dropped ~= nil and dropped.kind == "LOW_MANA" and dropped.text == "Healer is low mana.",
    'a mana line inside its gap must not go out')
assert(dropped.reason == "repeat gap: this line went out less than 30 seconds ago" and dropped.at == 1.0,
    'the drop must carry the repeat gap as its reason, at 1.0, not "' .. tostring(dropped.reason) .. '" at ' .. tostring(dropped.at))
game:Advance(28.5)
raise("LOW_MANA", "Healer is low mana.")
game:Advance(0.5)
assert(#game.chat.sent == 1 and lastDrop().at == 30.0, 'a request at 29.5 is still inside the gap on the poll at 30.0')
raise("LOW_MANA", "Healer is low mana.")
game:Advance(0.5)
sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "Healer is low mana." and sent[2].at == 30.5,
    'the first request after the gap must go out on its poll, at 30.5')
print('ok - the same mana line goes out at most once in 30 seconds')

-- The gap is for one line only. The other mana line, and the lines that
-- are not mana lines, are not held by it: each death is reported. The
-- three seconds between any two lines still hold.
local game = world()
raise("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
raise("LOW_MANA", "Healer is low mana.")
game:Advance(3.0)
local sent = game.chat.sent
assert(#sent == 2 and sent[2].text == "Healer is low mana." and sent[2].at == 3.5,
    'the gap of the out-of-mana line must not hold the low mana line')
raise("DEATH", "Healer has died.")
game:Advance(3.0)
raise("DEATH", "Healer has died.")
game:Advance(3.0)
assert(#game.chat.sent == 4 and game.chat.sent[4].text == "Healer has died.",
    'the gap must not hold the death line: each death is reported')
print('ok - the repeat gap holds a mana line only, never another line')

-- The gap counts every send of the line, whoever asked for it. A send
-- that names the kind of its line, as the manual announce will, starts
-- the gap for the automatic line of the same kind.
local game = world()
HealerOOM.Announcer.Send("Healer is OOM.", "OUT_OF_MANA")
raise("OUT_OF_MANA", "Healer is OOM.")
game:Advance(0.5)
assert(#game.chat.sent == 1 and lastDrop().reason == "repeat gap: this line went out less than 30 seconds ago",
    'a send of the out-of-mana line that names its kind must start the gap for the automatic one')
print('ok - a send that names its kind starts the repeat gap')

-- The sweep over every session of the suite: no line went to Say or to
-- any chat type but the three channels, and no addon message went out.
for index, session in ipairs(SESSIONS) do
    for _, line in ipairs(session.chat.sent) do
        assert(line.type == "PARTY" or line.type == "RAID" or line.type == "CHANNEL",
            'session ' .. index .. ': a line went to ' .. tostring(line.type) .. ', which is not a channel of the addon')
        assert(line.text ~= "" and line.text ~= nil, 'session ' .. index .. ': an empty line went out')
    end
    assert(#session.chat.addonSent == 0, 'session ' .. index .. ': the addon must never send addon messages')
end
print('ok - no line of the suite went to Say or to any other chat type, and no addon message went out')
