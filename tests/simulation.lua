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

