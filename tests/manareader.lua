-- Mana reader: the module that answers yes-or-no questions about the
-- player's mana without reading a secret number. The suite turns the
-- knobs of the simulated world, the mana, the combat state, and the
-- events of the game, and reads the answers of the reader the way the
-- mana monitor, the status block, and the probe command read them:
-- through the namespace. On the Forever client the mana comes back as a
-- secret on which arithmetic raises, so a reader that touched a secret
-- number fails the suite at once.

local ADDON = dofile('tests/addon.lua')

-- A healer in a party of five in the open world, logged in at time zero.
-- The poll ticks at every half second from then.
local function world(setup)
    local game = ADDON(setup)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login()
    return game
end

local function reader()
    return HealerOOM.ManaReader
end

-- Strategy A is at work when both numbers pass the secret guard. The
-- reader tests itself on PLAYER_LOGIN: the strategy is known right after
-- the login, before the first poll. It reports which strategy is at
-- work, that it is verified, and a state line. Both mana lines have an
-- answer.
local game = ADDON()
game.mana.secret = false
assert(reader().Status().strategy == nil, 'before the login, no strategy is at work')
game:Login()
local status = reader().Status()
assert(status.strategy == "A", 'plain numbers must make strategy A the strategy at work, not ' .. tostring(status.strategy))
assert(status.verified == true, 'strategy A is verified when the numbers were read')
assert(status.state == "strategy A: the game shows the mana numbers",
    'the state line of strategy A must say what it sees, not "' .. tostring(status.state) .. '"')
assert(reader().HasAnswer("LOW_MANA") == true and reader().HasAnswer("OUT_OF_MANA") == true,
    'under strategy A, both mana lines have an answer')
assert(reader().HasAnswer("DEATH") == true, 'a line that is not a mana line needs no answer')
print('ok - strategy A is at work when both numbers pass the secret guard, tested on PLAYER_LOGIN')

-- Every predicate answers correctly at its boundary. The percent is the
-- floor of 100 times the mana over the maximum mana. With a maximum of
-- 100000, one percent is 1000 points of mana. Each row is one question:
-- the percent asked, the mana, and the answer of "at or above".
local BOUNDARIES = {
    { 26, 24000, false }, { 26, 25000, false }, { 26, 25999, false },
    { 26, 26000, true }, { 26, 27000, true },
    { 5, 3000, false }, { 5, 4000, false }, { 5, 4999, false },
    { 5, 5000, true }, { 5, 6000, true },
    { 35, 34000, false }, { 35, 34999, false }, { 35, 35000, true }, { 35, 36000, true },
    { 15, 14000, false }, { 15, 14999, false }, { 15, 15000, true }, { 15, 16000, true },
    { 1, 0, false }, { 1, 999, false }, { 1, 1000, true }, { 1, 1001, true },
    { 100, 99000, false }, { 100, 99999, false }, { 100, 100000, true },
    { 0, 0, true },
}
game = world(function(w) w.mana.secret = false end)
for _, row in ipairs(BOUNDARIES) do
    game.mana.current = row[2]
    local answer = reader().AtLeast(row[1])
    assert(answer == row[3], 'at ' .. row[2] .. ' mana, "at or above ' .. row[1] .. ' percent" must answer '
        .. tostring(row[3]) .. ', not ' .. tostring(answer))
end
-- "Above zero" is about the mana, not the percent: one point of mana is
-- zero percent and still above zero.
game.mana.current = 0
assert(reader().AboveZero() == false, 'no mana at all is not above zero')
game.mana.current = 1
assert(reader().AboveZero() == true, 'one point of mana is above zero, at zero percent')
game.mana.current = 100000
assert(reader().AboveZero() == true, 'full mana is above zero')
print('ok - every predicate of strategy A answers correctly at its boundary')

-- The answers follow the mana. Nothing is kept from an earlier read.
game.mana.current = 20000
assert(reader().AtLeast(26) == false and reader().AtLeast(5) == true, 'at 20 percent, low but not out of mana')
game.mana.current = 40000
assert(reader().AtLeast(26) == true, 'at 40 percent, the mana is at or above 26 percent again')
game.mana.current = 2000
assert(reader().AtLeast(5) == false and reader().AtLeast(1) == true, 'at 2 percent, out of mana but above one percent')
print('ok - the answers follow the mana')

-- Strategy A needs both numbers plain. When either is hidden, absent, or
-- not a number, strategy A is not at work and no predicate has an
-- answer. The secret still sits in the world, so a reader that touched
-- it would raise here.
local HIDDEN = {
    { "the mana is secret", function(w) w.mana.secret = true end },
    { "the maximum is secret", function(w) w.mana.maxSecret = true end },
    { "the maximum is zero", function(w) w.mana.max = 0 end },
    { "the mana is not a number", function(w) w.mana.current = "many" end },
    { "the maximum is not a number", function(w) w.mana.max = "much" end },
    { "the game has no UnitPower", function(w) w:RemoveApi("UnitPower") end },
    { "the game has no UnitPowerMax", function(w) w:RemoveApi("UnitPowerMax") end },
}
for _, case in ipairs(HIDDEN) do
    local session = world(function(w)
        w.mana.secret = false
        case[2](w)
    end)
    local status = reader().Status()
    assert(status.strategy ~= "A", 'strategy A must not be at work when ' .. case[1])
    assert(status.verified == false, 'nothing is verified when ' .. case[1])
    assert(reader().AtLeast(26) == nil and reader().AtLeast(5) == nil and reader().AboveZero() == nil,
        'no predicate may have an answer when ' .. case[1])
    session:Advance(10)
    assert(#session.chat.sent == 0, 'no line may go out when ' .. case[1])
end
print('ok - strategy A needs both numbers plain, and answers nothing otherwise')

-- The guard itself may be absent. Without it, nothing can be proven
-- plain, and the reader has no strategy at all.
game = world(function(w) w:RemoveApi("issecretvalue") end)
game.mana.secret = false
assert(reader().Status().strategy == nil, 'without the secret guard, no strategy is at work')
assert(reader().AtLeast(26) == nil, 'without the secret guard, no predicate has an answer')
print('ok - without the secret guard, no strategy is at work')

-- Strategy A never touches a secret number. The mana is secret by
-- default, so the world of every login is the one that must stay quiet:
-- the login, ten seconds of polls, and the questions of the monitor.
game = world()
assert(reader().AtLeast(26) == nil and reader().AtLeast(5) == nil and reader().AboveZero() == nil,
    'with the mana secret, no predicate has an answer')
game:Advance(10)
assert(#game.chat.sent == 0 and #game.printed == 0, 'with the mana secret, nothing goes out and nothing is printed')

-- The mana can turn secret while strategy A is at work, as on a realm
-- that changes its rule. The guard stands before every arithmetic, so
-- the predicates answer nothing from then on, and nothing raises.
game = world(function(w) w.mana.secret = false end)
assert(reader().AtLeast(26) == true, 'at 50 percent of plain mana, the predicate answers')
game.mana.secret = true
assert(reader().AtLeast(26) == nil and reader().AboveZero() == nil, 'a secret mana answers nothing, even under strategy A')
game.mana.secret, game.mana.maxSecret = false, true
assert(reader().AtLeast(26) == nil and reader().AboveZero() == nil, 'a secret maximum answers nothing, even under strategy A')
game:Advance(10)
assert(#game.chat.sent == 0, 'nothing goes out while the numbers are hidden')
print('ok - strategy A never touches a secret number: a hidden value answers nothing and raises nothing')

-- The mana APIs are reached through a type check and a protected call.
-- A function that raises costs the answer and nothing else.
game = world(function(w) w.mana.secret = false end)
UnitPower = function() error("UnitPower is not ready") end
assert(reader().AtLeast(26) == nil, 'a raising UnitPower answers nothing')
assert(reader().AtLeast(26) == nil, 'and asks again without harm')
print('ok - a game function that raises costs the answer and nothing else')
