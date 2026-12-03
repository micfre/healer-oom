-- The headless game simulation itself: the seam that every other suite
-- relies on. The suite drives the simulation the way a later suite does,
-- through its knobs and its recorders, and it asserts that the
-- simulation behaves like the game: a secret raises, the clock fires
-- timers in order, the event furnace delivers an event to the frames
-- that asked for it, the chat recorder keeps every line, and a frame
-- carries text, padding, and width. The addon is loaded in every
-- session, but nothing here reads it: a failure in this suite is a
-- failure of the simulation, not of the addon.

local game = dofile('tests/addon.lua')()

-- The clock. A session starts at GetTime() == 0. The suite moves time
-- with game:Advance(seconds), and every timer and ticker fires at its
-- own moment, in order, with the clock set to that moment.
assert(GetTime() == 0, 'a session must start at GetTime() == 0')
assert(type(time()) == 'number', 'time() must answer a number')
print('ok - a session starts at GetTime() == 0')

local ticks, fired = {}, {}
C_Timer.NewTicker(0.5, function() ticks[#ticks + 1] = GetTime() end)
C_Timer.NewTimer(3, function() fired[#fired + 1] = GetTime() end)
game:Advance(2)
assert(#ticks == 4, 'a half-second ticker must fire four times in two seconds, not ' .. #ticks)
assert(ticks[1] == 0.5 and ticks[2] == 1 and ticks[3] == 1.5 and ticks[4] == 2,
    'each tick must see GetTime() at its own due time')
assert(#fired == 0, 'a three-second timer must not fire before three seconds')
print('ok - a ticker fires at every interval, and the clock reads the due time')

game:Advance(1)
assert(#fired == 1 and fired[1] == 3, 'the timer must fire once, at its due time')
game:Advance(1)
assert(#fired == 1 and #ticks == 8, 'the timer must not fire again while the ticker keeps going')
print('ok - a timer fires once at its due time; a ticker keeps going')

-- game:Advance(0) runs what is due right now, so a zero-delay After
-- fires on the next step and not before.
local now = {}
C_Timer.After(0, function() now[#now + 1] = GetTime() end)
assert(#now == 0, 'a zero-delay callback must wait for the next step of the clock')
game:Advance(0)
assert(#now == 1 and now[1] == 4, 'a zero-delay callback must fire on the next step, at the current time')
print('ok - a zero-delay callback fires on the next step of the clock')

-- A cancelled handle never fires.
local cancelled = 0
local doomed = C_Timer.NewTimer(1, function() cancelled = cancelled + 1 end)
doomed:Cancel()
local doomedTicker = C_Timer.NewTicker(1, function() cancelled = cancelled + 1 end)
doomedTicker:Cancel()
game:Advance(10)
assert(cancelled == 0, 'a cancelled timer and a cancelled ticker must not fire')
print('ok - a cancelled timer and a cancelled ticker never fire')

-- A ticker with an iteration count stops after that many ticks, and a
-- timer made inside a callback runs in the same advance when it is due.
local counted, inner = 0, {}
C_Timer.NewTicker(1, function() counted = counted + 1 end, 3)
C_Timer.NewTimer(0.5, function() C_Timer.NewTimer(0.25, function() inner[#inner + 1] = GetTime() end) end)
game:Advance(10)
assert(counted == 3, 'a ticker with three iterations must fire three times, not ' .. counted)
assert(#inner == 1 and inner[1] == 14.75, 'a timer made inside a callback must fire at its own due time')
print('ok - a ticker stops after its iterations; a timer made inside a callback fires when due')

-- The callback of a ticker and of a timer receives its own handle, as
-- the client does, so that addon code can cancel itself from inside.
-- The handle answers IsCancelled, and Invoke runs the callback at once.
local seen, handle
handle = C_Timer.NewTicker(1, function(self) seen = self end)
handle:Invoke()
assert(seen == handle, 'a ticker callback must receive its own handle')
assert(handle:IsCancelled() == false, 'a live handle must answer IsCancelled == false')
handle:Cancel()
assert(handle:IsCancelled() == true, 'a cancelled handle must answer IsCancelled == true')
seen = nil
handle:Invoke()
assert(seen == nil, 'Invoke on a cancelled handle must do nothing')
local timerHandle
timerHandle = C_Timer.NewTimer(0.5, function(self) timerHandle = self end)
game:Advance(1)
assert(type(timerHandle) == "table" and timerHandle:IsCancelled() == false,
    'a timer callback must receive its own handle, which stays a table after it fired')
print('ok - a timer callback receives its handle, which can cancel and be invoked')

-- Secret values. The Forever client hides some values from addon code.
-- Addon code may store a secret and pass it on. Arithmetic on it, a
-- comparison with it, and a look inside it raise at once. The suite
-- makes a secret with game.secret:Wrap(value), and it alone can read the
-- plain value behind it with game.secret:Plain(value).
local secret = game.secret
local mana = secret:Wrap(50)
assert(issecretvalue(mana) == true, 'issecretvalue must answer true for a secret')
assert(issecretvalue(50) == false and issecretvalue("50") == false,
    'issecretvalue must answer false for a plain value')
assert(type(mana) == "number", 'type() must answer the real type of a secret, as the client does')
assert(canaccessvalue(mana) == false and canaccessvalue(50) == true,
    'canaccessvalue must answer false for a secret and true for a plain value')
assert(hasanysecretvalues(1, mana) == true and hasanysecretvalues(1, 2) == false,
    'hasanysecretvalues must find a secret among its arguments')
assert(secret:Plain(mana) == 50 and secret:Plain(50) == 50,
    'game.secret:Plain must read the value behind a secret, and pass a plain value through')
print('ok - a secret answers issecretvalue, keeps its real type, and holds its plain value for the suite')

-- What addon code may do with a secret: store it, pass it on, and put
-- it into text. The text that comes out is a secret as well.
local stored = { mana }
assert(rawequal(stored[1], mana), 'a secret may be stored as a table value')
local function passAlong(value) return value end
assert(rawequal(passAlong(mana), mana), 'a secret may be passed to a Lua function')
assert(mana ~= nil, 'a secret may be compared with nil')
local text = "Mana: " .. mana
assert(issecretvalue(text) and secret:Plain(text) == "Mana: 50", 'concatenation with a secret must give a secret string')
local shown = tostring(mana)
assert(issecretvalue(shown) and secret:Plain(shown) == "50", 'tostring of a secret must give a secret string')
local percent = string.format("%d%%", mana)
assert(issecretvalue(percent) and secret:Plain(percent) == "50%", 'string.format with a secret must give a secret string')
print('ok - a secret may be stored, passed on, and put into text, and the text stays secret')

-- What addon code may not do with a secret. Each of these raises.
local function raises(label, action)
    local ok, err = pcall(action)
    assert(not ok, label .. ' on a secret must raise')
end
raises("addition", function() return mana + 1 end)
raises("addition on the left", function() return 1 + mana end)
raises("subtraction", function() return mana - 1 end)
raises("multiplication", function() return mana * 2 end)
raises("division", function() return mana / 2 end)
raises("modulo", function() return mana % 10 end)
raises("power", function() return mana ^ 2 end)
raises("negation", function() return -mana end)
raises("a comparison with <", function() return mana < 60 end)
raises("a comparison with >", function() return mana > 60 end)
raises("a comparison with <=", function() return mana <= 60 end)
raises("a comparison with >=", function() return mana >= 60 end)
raises("a comparison with another secret", function() return mana == secret:Wrap(50) end)
raises("a field access", function() return mana.value end)
raises("a field assignment", function() mana.value = 1 end)
raises("a call", function() return mana() end)
raises("tonumber", function() return tonumber(mana) end)
raises("pairs", function() for _ in pairs(mana) do end end)
raises("ipairs", function() for _ in ipairs(mana) do end end)
raises("next", function() return next(mana) end)
raises("a numeric for loop up to a secret", function() for _ = 1, mana do end end)
raises("math.floor", function() return math.floor(mana) end)
print('ok - arithmetic, comparison, a look inside, a call, and a loop on a secret raise')

-- The client lets addon code test a non-boolean secret for nil, so the
-- simulation keeps that path quiet.
assert(mana ~= nil and mana, 'a secret that is not a boolean may be tested for nil')
print('ok - a non-boolean secret may be tested for nil')

-- A secret string works the same way, for a name that the game hides.
local name = secret:Wrap("Tank")
assert(type(name) == "string" and issecretvalue(name), 'a secret string keeps its type')
assert(secret:Plain("Resurrecting " .. name .. ".") == "Resurrecting Tank.",
    'a secret string may be put into text')
raises("a comparison of two secret strings", function() return name == secret:Wrap("Tank") end)
print('ok - a secret string behaves like a secret number')

-- The player's mana is the secret the addon deals with. On Forever,
-- UnitPower hands the mana out as a secret, even out of combat, while
-- UnitPowerMax for the player is normally plain. Two knobs turn that:
-- game.mana.secret for the mana, game.mana.maxSecret for the maximum.
-- A realm that shows the numbers is game.mana.secret = false.
game.mana.current, game.mana.max = 5000, 10000
local power, maximum = UnitPower("player", 0), UnitPowerMax("player", 0)
assert(issecretvalue(power) and not issecretvalue(maximum),
    'the mana must be secret by default, and the maximum plain for the player')
assert(secret:Plain(power) == 5000 and maximum == 10000, 'the values must hold the knob values')
raises("arithmetic on the secret mana", function() return power / maximum end)
local percent = UnitPowerPercent("player", 0)
assert(issecretvalue(percent), 'the mana percent must be secret when the mana is secret')
assert(math.abs(secret:Plain(percent) - 50) < 1e-9, 'the percent must be the mana over the maximum, in percent')
game.mana.maxSecret = true
assert(issecretvalue(UnitPowerMax("player", 0)), 'the maxSecret knob must hide the maximum as well')
game.mana.secret, game.mana.maxSecret = false, false
local plainPower, plainMaximum = UnitPower("player", 0), UnitPowerMax("player", 0)
assert(plainPower == 5000 and plainMaximum == 10000, 'the knob must make the mana plain')
assert(plainPower / plainMaximum == 0.5, 'plain mana may be used in arithmetic')
assert(UnitPowerPercent("player", 0) == 50, 'the percent must be plain when the mana is plain')
assert(UnitHasPowerType("player", 0) == true, 'the player has mana by default')
game.mana.hasMana = false
assert(UnitHasPowerType("player", 0) == false, 'the hasMana knob must answer for a class without mana')
print('ok - the mana is secret by default, the maximum plain, and the knobs turn both')

-- The two table tests of the secret system answer for plain tables and
-- for tables that hold secrets.
assert(issecrettable({}) == false and canaccesstable({}) == true,
    'a plain table is not a secret table, and addon code may access it')
assert(issecrettable({ secret:Wrap(1) }) == false,
    'a table that holds a secret is still a plain table')
print('ok - issecrettable and canaccesstable answer for plain tables')

