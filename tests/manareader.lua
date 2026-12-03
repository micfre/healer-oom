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

-- Closes the layout channel of the world: every width comes back as a
-- secret, so the curve probe cannot work. With the mana secret too,
-- strategy C is the strategy at work.
local function closed(w)
    w.layout.secret = true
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

-- Strategy A needs both numbers plain. When either is hidden, absent,
-- or not a number, strategy A is not at work. Strategy B takes over
-- when it can: it needs the maximum mana plain and above zero, because
-- the game makes the fraction from it, and nothing else from the
-- numbers. Otherwise strategy C takes its place, and no predicate has
-- an answer. The secret still sits in the world, so a reader that
-- touched it would raise here. Each row: the case, its setup, and the
-- strategy at work when the layout channel verifies. With the channel
-- closed, strategy C is at work in every case.
local HIDDEN = {
    { "the mana is secret", function(w) w.mana.secret = true end, "B" },
    { "the maximum is secret", function(w) w.mana.maxSecret = true end, "C" },
    { "the maximum is zero", function(w) w.mana.max = 0 end, "C" },
    { "the mana is not a number", function(w) w.mana.current = "many" end, "C" },
    { "the maximum is not a number", function(w) w.mana.max = "much" end, "C" },
    { "the game has no UnitPower", function(w) w:RemoveApi("UnitPower") end, "B" },
    { "the game has no UnitPowerMax", function(w) w:RemoveApi("UnitPowerMax") end, "C" },
}
for _, case in ipairs(HIDDEN) do
    local session = world(function(w)
        w.mana.secret = false
        closed(w)
        case[2](w)
    end)
    local status = reader().Status()
    assert(status.strategy == "C", 'with the layout channel closed, strategy C must take over when ' .. case[1] .. ', not ' .. tostring(status.strategy))
    assert(status.verified == false, 'nothing is verified when ' .. case[1])
    assert(reader().AtLeast(26) == nil and reader().AtLeast(5) == nil and reader().AboveZero() == nil,
        'no predicate may have an answer when ' .. case[1] .. ' and the channel is closed')
    session:Advance(10)
    assert(#session.chat.sent == 0, 'no line may go out when ' .. case[1] .. ' and the channel is closed')
    session = world(function(w)
        w.mana.secret = false
        case[2](w)
    end)
    status = reader().Status()
    assert(status.strategy == case[3], 'with the layout channel open, strategy ' .. case[3] .. ' must be at work when '
        .. case[1] .. ', not ' .. tostring(status.strategy))
    if case[3] == "B" then
        assert(reader().AtLeast(26) == true and reader().AtLeast(5) == true and reader().AboveZero() == true,
            'under strategy B, the predicates must answer when ' .. case[1])
        session:Advance(10)
        assert(#session.chat.sent == 0, 'at half mana under strategy B, no line may go out when ' .. case[1])
    else
        assert(reader().AtLeast(26) == nil and reader().AtLeast(5) == nil and reader().AboveZero() == nil,
            'no predicate may have an answer when ' .. case[1])
    end
end
print('ok - strategy A needs both numbers plain; otherwise B takes over when it can, and C otherwise')

-- The guard itself may be absent. Without it nothing can be proven
-- plain, so strategy A is out, even when the numbers are plain, and
-- so is strategy B, which cannot read a width without it. Strategy C
-- touches nothing the game may hide: the type and the text of the
-- message, the name, the two globals, and the combat answer. So C is
-- at work as usual, and a failed cast in combat still sends the line.
-- No predicate has an answer.
game = world(function(w)
    w.mana.secret = false
    w:RemoveApi("issecretvalue")
    w.player.inCombat = true
end)
local status = reader().Status()
assert(status.strategy == "C" and status.verified == false,
    'without the secret guard, strategy C must be at work, not ' .. tostring(status.strategy))
assert(reader().AtLeast(26) == nil and reader().AboveZero() == nil,
    'without the secret guard, no predicate has an answer, even with plain numbers')
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Healer is OOM." and game.chat.sent[1].at == 0.5,
    'without the secret guard, a failed cast in combat must still send the line, at 0.5')
-- The report names the guard as what keeps strategies A and B out. The
-- detail is written when no strategy works, so the combat question goes
-- too.
game = world(function(w)
    w:RemoveApi("issecretvalue")
    w:RemoveApi("InCombatLockdown")
end)
status = reader().Status()
assert(status.strategy == nil and status.detail ~= nil
    and status.detail:find("A: the client has no secret guard", 1, true) ~= nil
    and status.detail:find("B: the client has no secret guard", 1, true) ~= nil
    and status.detail:find("C: the client has no combat question", 1, true) ~= nil,
    'without the guard and the combat question, the detail must name all three, not "' .. tostring(status.detail) .. '"')
print('ok - without the secret guard, strategy A is out and strategy C works as usual')

-- With the mana secret and the layout channel closed, strategy C is at
-- work: no predicate has an answer, and nothing raises. The secret
-- still sits in the world, so a reader that touched it would fail here:
-- at the login, over ten seconds of polls, and under the questions of
-- the monitor.
game = world(closed)
assert(reader().Status().strategy == "C", 'with the mana secret and the layout channel closed, strategy C is at work')
assert(reader().AtLeast(26) == nil and reader().AtLeast(5) == nil and reader().AboveZero() == nil,
    'under strategy C, no predicate has an answer')
game:Advance(10)
assert(#game.chat.sent == 0 and #game.printed == 0, 'with the mana secret and the channel closed, nothing goes out and nothing is printed')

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

-- Strategy B, the curve probe. On the Forever client the mana is
-- secret, so the reader asks the game yes-or-no questions: one step
-- curve per predicate, handed to UnitPowerPercent, and the secret
-- answer read back through the width of a protected tooltip frame.
-- The layout channel of the simulation verifies by default. The
-- reader tests itself on PLAYER_LOGIN, and strategy B is at work right
-- after the login, before the first poll: it answers both mana lines,
-- and every predicate answers correctly at its boundary from the
-- secret mana alone. The reader never touches the secret: a reader
-- that did arithmetic on it, compared it, or branched on it would
-- raise here.
game = world()
assert(game.mana.secret == true, 'the mana is secret in this world')
status = reader().Status()
assert(status.strategy == "B",
    'with secret mana and a verifying layout channel, strategy B must be the strategy at work, not ' .. tostring(status.strategy))
assert(status.verified == true, 'strategy B is verified by the probe of its self-test')
assert(status.state == "strategy B: the curve probe is verified",
    'the state line of strategy B must say what it sees, not "' .. tostring(status.state) .. '"')
assert(reader().HasAnswer("LOW_MANA") == true and reader().HasAnswer("OUT_OF_MANA") == true,
    'under strategy B, both mana lines have an answer')
for _, row in ipairs(BOUNDARIES) do
    game.mana.current = row[2]
    local answer = reader().AtLeast(row[1])
    assert(answer == row[3], 'at ' .. row[2] .. ' mana, "at or above ' .. row[1] .. ' percent" must answer '
        .. tostring(row[3]) .. ' under strategy B, not ' .. tostring(answer))
end
game.mana.current = 0
assert(reader().AboveZero() == false, 'no mana at all is not above zero')
game.mana.current = 1
assert(reader().AboveZero() == true, 'one point of mana is above zero, at zero percent')
game.mana.current = 100000
assert(reader().AboveZero() == true, 'full mana is above zero')
print('ok - strategy B is at work with secret mana and a verifying layout channel, and every predicate answers at its boundary')

-- The answers follow the mana under strategy B too, and nothing of the
-- secret leaks: a poll at a low mana sends the line a plain-number
-- reader would send, and nothing else.
game.mana.current = 20000
assert(reader().AtLeast(26) == false and reader().AtLeast(5) == true, 'at 20 percent, low but not out of mana')
game.mana.current = 40000
assert(reader().AtLeast(26) == true, 'at 40 percent, the mana is at or above 26 percent again')
game.mana.current = 2000
assert(reader().AtLeast(5) == false and reader().AtLeast(1) == true, 'at 2 percent, out of mana but above one percent')
game:Advance(10)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Healer is OOM." and game.chat.sent[1].at == 0.5,
    'under strategy B, the group must hear the out-of-mana line at 2 percent once, at 0.5, and nothing else')
print('ok - the answers follow the mana under strategy B, and the group hears the line')

-- One curve per predicate, made once and kept. The simulation counts
-- the curves made. The self-test probes with the curve in the middle of
-- the range, so one curve exists right after the login. Twenty polls at
-- half mana ask the two thresholds on every poll and make two curves
-- more, on the first poll only. A search for the exact percent at half
-- mana asks six percents, and five of them are new. At one percent the
-- monitor asks "above zero" and then the two re-arm points: three
-- curves more. The test after combat makes none. The count stays where
-- it is for every poll after that.
game = world()
assert(game.curves.made == 1, 'the self-test must make one curve, for its own probe, not ' .. game.curves.made)
game:Advance(10)
assert(game.curves.made == 3, 'twenty polls at half mana must make exactly two curves more, one per threshold, not ' .. game.curves.made)
reader().SetPageShown(true)
game:Advance(0.5)
assert(reader().ExactPercent() == 50 and game.curves.made == 8,
    'one search at half mana must bring the count to eight curves, not ' .. game.curves.made)
reader().SetPageShown(false)
game.mana.current = 1000
game:Advance(0.5)
assert(game.curves.made == 9, 'the crossing at one percent must make one curve more, for "above zero", not ' .. game.curves.made)
game:Advance(0.5)
assert(game.curves.made == 11, 'and the poll after it must make two more, for the re-arm points, not ' .. game.curves.made)
game:Advance(10)
assert(game.curves.made == 11, 'twenty more polls must make no curve, not ' .. game.curves.made)
game.player.inCombat = true
game:Fire("PLAYER_REGEN_DISABLED")
game.player.inCombat = false
game:Fire("PLAYER_REGEN_ENABLED")
assert(game.curves.made == 11 and reader().Status().strategy == "B",
    'the test after combat must make no curve and keep strategy B at work, not ' .. game.curves.made .. ' curves')
print('ok - one curve per predicate is made once and kept, across polls and across the test after combat')

-- Calibration refuses widths that cannot be told apart. With a character
-- width of zero every text is as wide as no text, so the marker, the
-- "no", and the "yes" of a phase measure the same and B is unavailable.
-- The report says why. The probe command asks for a test through
-- SelfTest() on the namespace: when the widths can be told apart again,
-- the request brings strategy B back. With no combat question strategy
-- C cannot take over, so the report has no strategy until then.
game = world(function(w)
    w.layout.charWidth = 0
    w:RemoveApi("InCombatLockdown")
end)
status = reader().Status()
assert(status.strategy == nil,
    'widths that cannot be told apart must mark strategy B unavailable, not ' .. tostring(status.strategy))
assert(status.detail ~= nil and status.detail:find("B: the widths cannot be told apart", 1, true) ~= nil,
    'the report must say that the widths cannot be told apart, not "' .. tostring(status.detail) .. '"')
assert(reader().AtLeast(26) == nil, 'and no predicate may have an answer while the widths cannot be told apart')
game.layout.charWidth = 7
reader().SelfTest()
status = reader().Status()
assert(status.strategy == "B" and status.verified == true,
    'a request must test strategy B again, and it must recover when the widths can be told apart, not '
        .. tostring(status.strategy))
assert(reader().AtLeast(26) == true, 'and the predicates must answer again')
print('ok - widths that cannot be told apart mark B unavailable, and a request brings it back')

-- B is tested again when the player leaves combat, and it recovers when
-- the layout channel reopens. The channel is closed at the login, so C
-- is at work; the start of combat tests nothing. The reopen alone
-- changes nothing: the test after combat finds B again.
game = world(closed)
assert(reader().Status().strategy == "C", 'with the layout channel closed at the login, strategy C is at work')
game.layout.secret = false
game.player.inCombat = true
game:Fire("PLAYER_REGEN_DISABLED")
assert(reader().Status().strategy == "C", 'the start of combat must not test the strategies again')
game.player.inCombat = false
game:Fire("PLAYER_REGEN_ENABLED")
status = reader().Status()
assert(status.strategy == "B" and status.verified == true,
    'the test after combat must find strategy B again when the layout channel reopens, not ' .. tostring(status.strategy))
assert(reader().AtLeast(26) == true and reader().AboveZero() == true, 'and the predicates must answer again')
print('ok - the test after combat brings strategy B back when the layout channel reopens')

-- Before every probe the answer frame is set to a marker, a text that
-- is no answer, and the width of the marker must come back before the
-- secret is written. The client may refuse a secret text on a frame
-- and raise nothing, and the layout engine has a knob for that. Such a
-- write leaves the marker in place, and the reading is unverified: the
-- predicate answers nothing, never the text the frame held before, the
-- reader says that its last reading is not verified, and no line goes
-- out. A frame that takes the secret again answers again.
game = world()
game.layout.keepText.HealerOOMManaAnswer = true
game.mana.current = 20000
assert(reader().AtLeast(26) == nil,
    'a secret write that does not take must answer nothing, never the text the frame held before')
status = reader().Status()
assert(status.strategy == "B" and status.verified == false
    and status.state == "strategy B: the curve probe is at work, but its last reading is not verified",
    'an unverified reading must show in the report, not "' .. tostring(status.state) .. '"')
assert(reader().AtLeast(5) == nil and reader().AboveZero() == nil, 'and every reading after it is unverified too')
game:Advance(10)
assert(#game.chat.sent == 0, 'no mana line may go out while the readings are unverified, even at 20 percent')
game.layout.keepText.HealerOOMManaAnswer = nil
assert(reader().AtLeast(26) == false, 'a frame that takes the secret again answers again')
assert(reader().Status().verified == true and reader().Status().state == "strategy B: the curve probe is verified",
    'and the reader is verified again')
print('ok - a secret write that does not take leaves the marker, and the reading is unverified')

-- A second protected tooltip, the echo frame, acknowledges each probe.
-- After the reading is decoded, the answer goes back into the echo
-- frame as a plain number, with the same phase, and the width of the
-- echo frame must be the width the calibration measured for that
-- answer. So the layout still maps the decoded answer to the width the
-- decode assumed. A mismatch marks the reading unverified: the
-- predicate answers nothing, and the reader says so, until a probe is
-- acknowledged again. Three ways to fail: the echo frame is off by a
-- skew, it is hidden, and the answer frame is off by a skew, so that
-- the marker does not come back. The calibration after combat shows a
-- hidden frame again.
game = world()
game.mana.current = 50000
assert(reader().AtLeast(26) == true and reader().Status().verified == true, 'at half mana the predicate answers, acknowledged')
game.layout.skew.HealerOOMManaEcho = 3
assert(reader().AtLeast(26) == nil, 'a reading whose echo does not come back must answer nothing')
assert(reader().Status().verified == false, 'and the reader is not verified')
game.layout.skew.HealerOOMManaEcho = nil
assert(reader().AtLeast(26) == true and reader().Status().verified == true,
    'an echo frame that answers again acknowledges the reading again')
HealerOOMManaEcho:Hide()
assert(reader().AtLeast(26) == nil and reader().Status().verified == false,
    'a hidden echo frame has no width, so it acknowledges nothing')
-- The calibration after combat shows both frames again.
game.player.inCombat = true
game:Fire("PLAYER_REGEN_DISABLED")
game.player.inCombat = false
game:Fire("PLAYER_REGEN_ENABLED")
assert(HealerOOMManaEcho:IsShown() and reader().AtLeast(26) == true and reader().Status().verified == true,
    'the calibration after combat must show the echo frame again, and acknowledge the reading')
game.layout.skew.HealerOOMManaAnswer = 3
assert(reader().AtLeast(26) == nil and reader().Status().verified == false,
    'an answer frame off by a skew does not show the marker, so the reading is unverified')
game.layout.skew.HealerOOMManaAnswer = nil
assert(reader().AtLeast(26) == true and reader().Status().verified == true, 'and the reading is acknowledged again')
-- Nothing went out on the way, at half mana.
assert(#game.chat.sent == 0, 'no line may go out while the readings are unverified, at half mana')
print('ok - the echo frame acknowledges each probe, and a mismatch marks the reading unverified')

-- The report of the reader, for the status block and the probe command
-- of later tickets, carries what strategy B measured and what it read
-- last. The calibration lists the plain widths, one row per frame and
-- per phase. Each width is the text of a code at seven a digit, plus
-- the padding of its phase: 12 in phase zero and 162 in phase one. So
-- the marker is 28 plus the padding, "no" is 7 plus it, and "yes" is
-- 49 plus it. The last reading says what it answered, whether it was
-- verified, why it was not, and when it came. A strategy that is not B
-- reports neither.
game = world()
status = reader().Status()
local calibration = status.calibration
assert(type(calibration) == "table" and #calibration == 4, 'the report must list four rows of calibration, two frames in two phases')
assert(calibration[1].frame == "answer" and calibration[1].phase == 0
    and calibration[1].marker == 40 and calibration[1].no == 19 and calibration[1].yes == 61,
    'the answer frame in phase zero measures marker 40, no 19, and yes 61')
assert(calibration[2].frame == "answer" and calibration[2].phase == 1
    and calibration[2].marker == 190 and calibration[2].no == 169 and calibration[2].yes == 211,
    'the answer frame in phase one measures marker 190, no 169, and yes 211')
assert(calibration[3].frame == "echo" and calibration[3].phase == 0 and calibration[3].no == 19 and calibration[3].yes == 61,
    'the echo frame in phase zero measures no 19 and yes 61')
assert(calibration[4].frame == "echo" and calibration[4].phase == 1 and calibration[4].no == 169 and calibration[4].yes == 211,
    'the echo frame in phase one measures no 169 and yes 211')
local reading = status.reading
assert(reading.answer == true and reading.verified == true and reading.reason == nil and reading.at == 0,
    'the last reading right after the login is the probe of the self-test: yes at half mana, verified, at time zero')
game.mana.current = 20000
assert(reader().AtLeast(26) == false, 'at 20 percent the predicate answers no')
reading = reader().Status().reading
assert(reading.answer == false and reading.verified == true and reading.reason == nil,
    'and the last reading says no, verified')
game.layout.skew.HealerOOMManaEcho = 3
assert(reader().AtLeast(26) == nil, 'an echo that does not come back answers nothing')
reading = reader().Status().reading
assert(reading.answer == nil and reading.verified == false and reading.reason == "the echo frame does not answer the width of no",
    'and the last reading says why: not verified, ' .. tostring(reading.reason))
game.layout.skew.HealerOOMManaEcho = nil
game.layout.keepText.HealerOOMManaAnswer = true
assert(reader().AtLeast(5) == nil, 'a secret write that does not take answers nothing')
reading = reader().Status().reading
assert(reading.answer == nil and reading.verified == false and reading.reason == "the answer frame kept the marker: the write did not take",
    'and the last reading names the marker, not "' .. tostring(reading.reason) .. '"')
game.layout.keepText.HealerOOMManaAnswer = nil
game.layout.skew.HealerOOMManaAnswer = 3
assert(reader().AtLeast(5) == nil, 'an answer frame that does not show the marker answers nothing')
reading = reader().Status().reading
assert(reading.answer == nil and reading.verified == false and reading.reason == "the answer frame does not show the marker",
    'and the last reading says that the marker did not come back, not "' .. tostring(reading.reason) .. '"')
game.layout.skew.HealerOOMManaAnswer = nil
assert(reader().AtLeast(5) == true and reader().Status().reading.verified == true, 'and a good probe reads yes again, verified')
-- Under strategy A and under strategy C the report has neither.
game = world(function(w) w.mana.secret = false end)
status = reader().Status()
assert(status.strategy == "A" and status.calibration == nil and status.reading == nil,
    'under strategy A the report carries no calibration and no reading')
game = world(closed)
status = reader().Status()
assert(status.strategy == "C" and status.calibration == nil and status.reading == nil,
    'and under strategy C it carries neither')
print('ok - the report of strategy B carries its calibration widths and its last reading')

-- Strategy C, the failed cast. The game fires UI_ERROR_MESSAGE when a
-- cast fails, with the type of the error and its text. Under strategy C
-- the reader hears the out-of-mana error, and only that one, and hands
-- the monitor one answer per heard cast: TakeFailedCast() answers true
-- once, and false until the next heard cast.
--
-- Strategy C is used only when strategy A is unavailable. With plain
-- numbers at work, a failed cast changes nothing.
local game = world(function(w)
    w.mana.secret = false
    w.player.inCombat = true
end)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == false, 'under strategy A, a failed cast is not an answer')
assert(reader().Status().strategy == "A", 'under strategy A, a failed cast changes nothing')
print('ok - strategy C is used only when strategy A is unavailable')

-- Strategy C is used only in combat. The reader asks the game whether
-- the player is in combat at the moment of the message. Out of combat,
-- the same message is not an answer.
game = world(closed)
assert(reader().Status().strategy == "C", 'with the mana secret and the layout channel closed, strategy C is at work')
assert(game:Listens("UI_ERROR_MESSAGE"), 'the reader must listen for UI_ERROR_MESSAGE')
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == false, 'out of combat, a failed cast is not an answer')
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == true, 'in combat, a failed cast for mana is an answer')
assert(reader().TakeFailedCast() == false, 'and one cast is one answer')
game:Advance(60)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == true, 'a cast sixty seconds later is another answer')
print('ok - strategy C is used only in combat, read at the moment of the message')

-- Strategy C answers at most once in 60 seconds. A failed cast that
-- comes sooner is not an answer, even when the last one was taken.
game = world(closed)
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == true, 'the first failed cast is an answer')
game:Advance(59.5)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == false, 'a failed cast 59.5 seconds later is not an answer')
game:Advance(0.5)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == true, 'a failed cast 60 seconds later is an answer again')
-- A failed cast that is not taken does not extend the gap.
game:Advance(10)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == false, 'ten seconds after an answer, a cast is not an answer')
game:Advance(50)
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == true, 'sixty seconds after the last answer, a cast is an answer')
print('ok - strategy C answers at most once in 60 seconds')

-- The error is recognised by name. GetGameMessageInfo maps the type of
-- the message to the name of its global string, ERR_OUT_OF_MANA. The
-- name alone is enough: the number of the type is not the global number
-- and the text may say anything.
game = world(closed)
game.player.inCombat = true
game.messages.errors[77] = { name = "ERR_OUT_OF_MANA", text = "Not enough mana" }
game:Fire("UI_ERROR_MESSAGE", 77, "Not enough mana")
assert(reader().TakeFailedCast() == true, 'the name of the error type must be the first way to know it')
game:Advance(60)
game:Fire("UI_ERROR_MESSAGE", 77, "whatever the client says")
assert(reader().TakeFailedCast() == true, 'the name alone must be enough: neither the number nor the text matches')
print('ok - strategy C knows the error by the name GetGameMessageInfo gives its type')

-- A failed cast for another reason is not an answer. The name decides,
-- whatever the text says.
game = world(closed)
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_RANGE, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == false, 'an out-of-range error is not an answer, even with the mana text')
-- And an error that none of the three ways knows is not an answer.
game:Fire("UI_ERROR_MESSAGE", 1000, ERR_OUT_OF_RANGE)
assert(reader().TakeFailedCast() == false, 'a type without a name, a text that is not the one, and a number that is not the one is no answer')
print('ok - strategy C answers only to the out-of-mana error')

-- The global text is the fallback when GetGameMessageInfo cannot answer:
-- a build without the function, a function that raises, or a type it
-- knows nothing about.
for _, case in ipairs({
    { "a build without GetGameMessageInfo", function(w) w:RemoveApi("GetGameMessageInfo") end },
    { "a GetGameMessageInfo that raises", function() GetGameMessageInfo = function() error("not ready") end end },
    { "a type GetGameMessageInfo does not know", function(w) w.messages.errors[15] = nil end },
}) do
    local session = world(function(w)
        closed(w)
        case[2](w)
    end)
    session.player.inCombat = true
    session:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
    assert(reader().TakeFailedCast() == true, 'the global text must be the fallback when ' .. case[1])
    assert(session:Listens("UI_ERROR_MESSAGE"), 'the reader must keep listening when ' .. case[1])
end
print('ok - the global text ERR_OUT_OF_MANA is the fallback for the name')

-- The global number is the last fallback, when neither the name nor the
-- text can answer. The reader reads the global and holds no number of
-- its own, so a patch that moves the type moves the answer with it.
game = world(function(w)
    closed(w)
    w:RemoveApi("GetGameMessageInfo")
    w:RemoveApi("ERR_OUT_OF_MANA")
end)
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", 15, "Not enough mana")
assert(reader().TakeFailedCast() == true, 'the global number must be the last fallback')
game:Advance(60)
LE_GAME_ERR_OUT_OF_MANA = 77
game:Fire("UI_ERROR_MESSAGE", 15, "Not enough mana")
assert(reader().TakeFailedCast() == false, 'the old number must stop working when the global moves')
game:Fire("UI_ERROR_MESSAGE", 77, "Not enough mana")
assert(reader().TakeFailedCast() == true, 'and the new number must work')
print('ok - the global number LE_GAME_ERR_OUT_OF_MANA is the last fallback')

-- A payload of the wrong type raises nothing. It is no answer when no
-- way can read it, and the name needs only the type.
game = world(closed)
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", "fifteen", 42)
assert(reader().TakeFailedCast() == false, 'a type that is not a number and a text that is not a string are no answer')
game:Fire("UI_ERROR_MESSAGE")
assert(reader().TakeFailedCast() == false, 'a message without a payload is no answer')
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, 42)
assert(reader().TakeFailedCast() == true, 'the name needs only the type, so a text of the wrong type costs nothing')
print('ok - strategy C raises nothing on a payload of the wrong type')

-- What strategy C reports. It answers the out-of-mana question and
-- nothing else: no predicate has an answer under it, the low mana line
-- has none either, and the zero-mana rule cannot be checked. The state
-- line says both. Strategy C is verified only by a failed cast: the
-- path is wired, but nothing proves it until the game says the word.
game = world(closed)
local status = reader().Status()
assert(status.strategy == "C" and status.verified == false, 'strategy C is at work, and not verified before a failed cast')
assert(status.state == "strategy C: failed casts only; the zero-mana rule does not apply",
    'the state line of strategy C must say what it sees, not "' .. tostring(status.state) .. '"')
assert(reader().HasAnswer("OUT_OF_MANA") == true, 'strategy C answers the out-of-mana line')
local has, reason = reader().HasAnswer("LOW_MANA")
assert(has == false and reason == "strategy C sees failed casts only: the low mana line has no answer",
    'strategy C does not answer the low mana line, and the reason must say so, not "' .. tostring(reason) .. '"')
assert(reader().AtLeast(26) == nil and reader().AtLeast(5) == nil and reader().AboveZero() == nil,
    'under strategy C, no predicate has an answer')
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().Status().verified == true, 'a heard failed cast verifies strategy C')
print('ok - strategy C answers the out-of-mana line only, and its state line says so')

-- Strategy C needs the combat question and one way to know the error. A
-- build without InCombatLockdown has no strategy C, and with the mana
-- secret and the layout channel closed no strategy at all: the reader
-- reports no answer, with the reason of each strategy it passed over.
local WITHOUT = {
    { "no InCombatLockdown", function(w) w:RemoveApi("InCombatLockdown") end },
    { "no way to know the error", function(w)
        w:RemoveApi("GetGameMessageInfo")
        w:RemoveApi("ERR_OUT_OF_MANA")
        w:RemoveApi("LE_GAME_ERR_OUT_OF_MANA")
    end },
}
for _, case in ipairs(WITHOUT) do
    local session = world(function(w)
        closed(w)
        case[2](w)
    end)
    local status = reader().Status()
    assert(status.strategy == nil and status.verified == false,
        'with the mana secret, the layout channel closed, and ' .. case[1] .. ', no strategy is at work')
    assert(status.state == "no strategy works: the mana cannot be read",
        'the state line must say that the mana cannot be read when ' .. case[1])
    assert(status.detail ~= nil and status.detail:find("A: the mana is hidden", 1, true) ~= nil,
        'the detail must say why strategy A is out when ' .. case[1] .. ', not "' .. tostring(status.detail) .. '"')
    assert(status.detail ~= nil and status.detail:find("B: a width cannot be read: the width is hidden", 1, true) ~= nil,
        'the detail must say why strategy B is out when the channel is closed, not "' .. tostring(status.detail) .. '"')
    assert(status.detail ~= nil and status.detail:find("C: ", 1, true) ~= nil,
        'the detail must say why strategy C is out when ' .. case[1] .. ', not "' .. tostring(status.detail) .. '"')
    local has, why = reader().HasAnswer("OUT_OF_MANA")
    assert(has == false and why == "the mana cannot be read: no strategy works",
        'the out-of-mana line must have no answer when ' .. case[1])
    has, why = reader().HasAnswer("LOW_MANA")
    assert(has == false and why == "the mana cannot be read: no strategy works",
        'and the low mana line must have no answer when ' .. case[1])
    session.player.inCombat = true
    session:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
    assert(reader().TakeFailedCast() == false, 'a failed cast is no answer when ' .. case[1])
end
print('ok - with no strategy available the reader reports no answer, and says why')

-- The detail of the report names the fact a bug report needs. A client
-- without the function is not a client that hides the mana. The detail
-- is written when no strategy works, so the combat question goes too.
game = world(function(w)
    w.mana.secret = false
    closed(w)
    w:RemoveApi("UnitPower")
    w:RemoveApi("InCombatLockdown")
end)
local detail = reader().Status().detail
assert(detail ~= nil and detail:find("A: the client has no UnitPower", 1, true) ~= nil,
    'without UnitPower, the detail must say so, not "' .. tostring(detail) .. '"')
game = world(function(w)
    w.mana.secret = false
    closed(w)
    w.mana.max = 0
    w:RemoveApi("InCombatLockdown")
end)
detail = reader().Status().detail
assert(detail ~= nil and detail:find("A: the maximum mana is not above zero", 1, true) ~= nil,
    'with a maximum of zero, the detail must say so, not "' .. tostring(detail) .. '"')
print('ok - the detail of the report names what keeps each strategy from working')

-- The combat question is read through a type check and a protected call.
-- A function that raises costs the answer and nothing else.
game = world(closed)
game.player.inCombat = true
InCombatLockdown = function() error("not ready") end
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
assert(reader().TakeFailedCast() == false, 'a raising InCombatLockdown answers nothing')

-- The reader tests itself again when the player leaves combat, as a
-- patch or a realm rule can change what the game hides. It tests on
-- PLAYER_REGEN_ENABLED and on no other moment: not on a poll, and not
-- when combat starts.
game = world(closed)
assert(reader().Status().strategy == "C", 'with the mana secret and the layout channel closed at the login, strategy C is at work')
assert(game:Listens("PLAYER_REGEN_ENABLED"), 'the reader must listen for PLAYER_REGEN_ENABLED')
game.mana.secret = false
game:Advance(10)
assert(reader().Status().strategy == "C", 'a poll must not test the strategies again')
game.player.inCombat = true
game:Fire("PLAYER_REGEN_DISABLED")
assert(reader().Status().strategy == "C", 'the start of combat must not test the strategies again')
game.player.inCombat = false
game:Fire("PLAYER_REGEN_ENABLED")
assert(reader().Status().strategy == "A", 'leaving combat must test the strategies again, and find strategy A')
assert(reader().AtLeast(26) == true, 'and the predicates answer again')
print('ok - the reader tests itself again when the player leaves combat')

-- The other way round: strategy A at work, the mana turns secret, and
-- the test after combat moves on, to the next strategy that works. With
-- the layout channel closed that is strategy C. Until then the guard
-- holds: the predicates answer nothing and nothing raises.
game = world(function(w)
    w.mana.secret = false
    closed(w)
end)
game.mana.secret = true
game:Advance(10)
assert(reader().Status().strategy == "A" and reader().AtLeast(26) == nil,
    'until the next test, strategy A stays at work and answers nothing')
game.player.inCombat = true
game:Fire("PLAYER_REGEN_DISABLED")
game.player.inCombat = false
game:Fire("PLAYER_REGEN_ENABLED")
assert(reader().Status().strategy == "C", 'the test after combat must find strategy C')
assert(game.printed and #game.printed == 0 and #game.chat.sent == 0, 'and nothing went out or was printed on the way')
print('ok - after combat the reader moves from strategy A to strategy C when the mana turns secret')

-- The event may be absent on a build. The addon loads, strategy A keeps
-- working, and the test after combat simply does not come.
game = world(function(w)
    w.mana.secret = false
    w:RemoveEvent("PLAYER_REGEN_ENABLED")
end)
assert(game:Listens("PLAYER_REGEN_ENABLED") == false, 'the client refuses an event that its build lacks')
assert(reader().Status().strategy == "A" and reader().AtLeast(26) == true, 'without the event, strategy A works as before')
game.mana.secret = true
game.player.inCombat = true
game:Fire("PLAYER_REGEN_DISABLED")
game.player.inCombat = false
game:Fire("PLAYER_REGEN_ENABLED")
assert(reader().Status().strategy == "A" and reader().AtLeast(26) == nil, 'without the event, no test comes, and the guard still holds')
print('ok - a build without PLAYER_REGEN_ENABLED loads, and the reader keeps its strategy')

-- With no strategy available the reader reports no answer, and the
-- death line still goes out: the addon is never dead. The mana is
-- secret, the layout channel is closed, and the client has no combat
-- question. A failed cast is no answer, and nothing raises.
game = world(function(w)
    closed(w)
    w:RemoveApi("InCombatLockdown")
end)
assert(reader().Status().strategy == nil, 'with the mana secret, the channel closed, and no combat question, no strategy is at work')
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game.player.dead = true
game:Fire("PLAYER_DEAD")
game:Advance(0.5)
local sent = game.chat.sent
assert(#sent == 1 and sent[1].text == "Healer has died." and sent[1].at == 0.5,
    'with no strategy, the group must still hear of the death, at 0.5')
assert(reader().TakeFailedCast() == false, 'and a failed cast is still no answer')
game:Advance(10)
assert(#game.chat.sent == 1 and #game.printed == 0, 'and nothing else goes out')
print('ok - with no strategy available the reader reports no answer, and the death line still goes out')

-- The exact percent. It is a binary search over the "at or above"
-- predicate, and it costs reads, so it runs only while the options page
-- is shown. The page turns a switch on and off. While the switch is off,
-- nothing is searched: a poll asks only what the monitor asks, which is
-- the two thresholds while no episode is active. One search over 0 to
-- 100 takes at most seven questions; 50 is the first question of the
-- search, so at 50 percent it takes six. That is one search per poll,
-- two a second, under the four the specification allows.
local game = world(function(w) w.mana.secret = false end)
local function reads(during)
    local before = game.mana.reads
    game:Advance(during)
    return game.mana.reads - before
end
assert(reader().ExactPercent() == nil, 'while the page is hidden, there is no exact percent')
assert(reads(5) == 20, 'with the page hidden, ten polls must ask the two thresholds each, 20 reads, and run no search')
reader().SetPageShown(true)
assert(reader().ExactPercent() == nil, 'the switch alone computes nothing: the next poll searches')
assert(reads(0.5) == 8, 'a poll with the page shown at 50 percent asks the two thresholds and one search of six: 8 reads')
assert(reader().ExactPercent() == 50, 'at 50000 of 100000 mana, the exact percent is 50')
assert(reads(5) == 80, 'and one search runs per poll, never more: ten polls ask 80 reads')

-- The exact percent is the floor of 100 times the mana over the maximum
-- mana. Each row is a mana with that floor, written out. The search
-- finds it on the poll after the mana changed.
local PERCENTS = {
    { 12345, 12 }, { 99999, 99 }, { 100000, 100 }, { 1, 0 }, { 0, 0 },
    { 25999, 25 }, { 26000, 26 }, { 5000, 5 }, { 4999, 4 }, { 999, 0 }, { 1000, 1 },
    { 33000, 33 }, { 50000, 50 },
}
for _, row in ipairs(PERCENTS) do
    game.mana.current = row[1]
    reads(0.5)
    local found = reader().ExactPercent()
    assert(found == row[2], 'at ' .. row[1] .. ' of 100000 mana, the exact percent must be ' .. row[2] .. ', not ' .. tostring(found))
end
-- The count of a search is a fact of the reader. The monitor asks its
-- own predicates, and one more on a poll where an episode starts or
-- ends. So the count is taken on a settled poll, where the monitor asks
-- two: at 33 percent the search needs its seventh question, and at 50
-- percent it needs six.
game.mana.current = 33000
reads(1)
assert(reads(0.5) == 9, 'at 33000 mana, a settled poll asks the two predicates of the monitor and one search of seven: 9 reads')
game.mana.current = 50000
reads(1)
assert(reads(0.5) == 8, 'at 50000 mana, a settled poll asks the two predicates of the monitor and one search of six: 8 reads')
-- The same over a spread of mana values, by the rule of the
-- specification itself.
for current = 0, 100000, 7919 do
    game.mana.current = current
    game:Advance(0.5)
    assert(reader().ExactPercent() == math.floor(100 * current / 100000),
        'at ' .. current .. ' mana, the exact percent must be the floor of 100 times the mana over the maximum')
end

-- The switch off ends the search at once: no percent, and no read
-- beyond the two thresholds per poll.
reader().SetPageShown(false)
assert(reader().ExactPercent() == nil, 'with the switch off, there is no exact percent')
assert(reads(5) == 20, 'with the switch off, ten polls must ask the two thresholds each again, 20 reads')
print('ok - the exact percent is a binary search that runs only while the page-shown switch is on')

-- Under strategy C no predicate has an answer, so there is no exact
-- percent, and the switch changes nothing. The mana is secret and the
-- layout channel is closed. The self-test at the login probed strategy
-- A once through the guard and found the mana hidden; from then on no
-- poll reads the mana, with the page shown or not.
game = world(closed)
game.player.inCombat = true
local probing = game.mana.reads
reader().SetPageShown(true)
game:Advance(5)
assert(reader().ExactPercent() == nil, 'under strategy C, there is no exact percent')
assert(game.mana.reads == probing and game.mana.percentReads == 0,
    'under strategy C, no poll may read the mana, with the page shown or not')
print('ok - under strategy C there is no exact percent, and no poll reads the mana')

-- The probe command prints the report of the reader: the strategy,
-- whether it is verified, why each strategy is out when none works, the
-- calibration widths of the curve probe, and the last reading. One fact
-- per line. Each scenario is one strategy state, and the command is
-- typed the way the player types it.
local function probeLines()
    local lines = {}
    for index, entry in ipairs(game.printed) do lines[index] = entry.text end
    return lines
end
local function assertProbe(expected)
    local lines = probeLines()
    assert(#lines == #expected, 'probe must print ' .. #expected .. ' lines, not ' .. #lines)
    for index, line in ipairs(expected) do
        assert(lines[index] == line, 'probe line ' .. index .. ' must be "' .. line .. '", not "' .. tostring(lines[index]) .. '"')
    end
end

-- Strategy A: the game shows the mana numbers. The curve probe has no
-- calibration and no reading.
game = world(function(w) w.mana.secret = false end)
game:Slash("/oom probe")
assertProbe({
    "Healer OOM: strategy: A",
    "Healer OOM: state: strategy A: the game shows the mana numbers",
    "Healer OOM: verified: yes",
    "Healer OOM: calibration: none",
    "Healer OOM: last reading: none",
})
print('ok - the probe command reports strategy A, with no calibration and no last reading')

-- Strategy B, verified: four rows of calibration widths, two frames in
-- two phases, and the reading of the self-test probe.
game = world()
game:Slash("/oom probe")
assertProbe({
    "Healer OOM: strategy: B",
    "Healer OOM: state: strategy B: the curve probe is verified",
    "Healer OOM: verified: yes",
    "Healer OOM: calibration: answer phase 0: marker 40, no 19, yes 61",
    "Healer OOM: calibration: answer phase 1: marker 190, no 169, yes 211",
    "Healer OOM: calibration: echo phase 0: no 19, yes 61",
    "Healer OOM: calibration: echo phase 1: no 169, yes 211",
    "Healer OOM: last reading: yes, verified, at 0",
})
print('ok - the probe command reports strategy B verified, with its calibration widths and last reading')

-- B unavailable: the layout channel is closed, so strategy C takes over.
game = world(function(w) w.layout.secret = true end)
game:Slash("/oom probe")
assertProbe({
    "Healer OOM: strategy: C",
    "Healer OOM: state: strategy C: failed casts only; the zero-mana rule does not apply",
    "Healer OOM: verified: no",
    "Healer OOM: calibration: none",
    "Healer OOM: last reading: none",
})
print('ok - the probe command reports strategy C when the curve probe cannot read a width')

-- Strategy C, verified by a failed cast it heard in combat.
game = world(function(w) w.layout.secret = true end)
game.player.inCombat = true
game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
game:Slash("/oom probe")
assertProbe({
    "Healer OOM: strategy: C",
    "Healer OOM: state: strategy C: failed casts only; the zero-mana rule does not apply",
    "Healer OOM: verified: yes",
    "Healer OOM: calibration: none",
    "Healer OOM: last reading: none",
})
print('ok - the probe command reports strategy C verified after a failed cast')

-- No strategy: the reader says why each one is out, on its own line.
game = world(function(w)
    w:RemoveApi("InCombatLockdown")
    w.mana.maxSecret = true
end)
game:Slash("/oom probe")
assertProbe({
    "Healer OOM: strategy: none",
    "Healer OOM: state: no strategy works: the mana cannot be read",
    "Healer OOM: verified: no",
    "Healer OOM: detail: A: the mana is hidden; B: the maximum mana is hidden; C: the client has no combat question",
    "Healer OOM: calibration: none",
    "Healer OOM: last reading: none",
})
print('ok - the probe command reports that no strategy works, with the reason of each')
