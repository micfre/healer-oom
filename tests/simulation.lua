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

-- The simulation counts how often the game is asked for the player's
-- mana. Every UnitPower call for "player" and mana counts, and nothing
-- else does: not the maximum, not another unit, not another power type.
-- A suite reads the count before and after a window of polls, so it can
-- prove how many predicates the addon asked for.
local reads = game.mana.reads
UnitPower("player", 0)
UnitPower("player", 0)
UnitPowerMax("player", 0)
UnitPower("party1", 0)
UnitPower("target", 1)
assert(game.mana.reads == reads + 2, 'only a read of the player\'s mana counts, not ' .. (game.mana.reads - reads))
print('ok - the simulation counts the reads of the player\'s mana')

-- Curves. C_CurveUtil.CreateCurve makes a curve with no points,
-- SetType makes it a step curve, and AddPoint adds a point. A step
-- curve snaps: an input answers the value of the last point at or left
-- of it. So a step curve for "at or above a quarter of the bar" has
-- its step at 0.25, and an input of exactly 0.25 answers the high
-- value. The simulation counts the curves it made. Addon code may not
-- hand a secret to a curve: the client raises, and so does the
-- simulation.
game.mana.current, game.mana.max = 50000, 100000
local made = game.curves.made
local curve = C_CurveUtil.CreateCurve()
curve:SetType(Enum.LuaCurveType.Step)
curve:AddPoint(0, 1)
curve:AddPoint(0.25, 1111111)
assert(game.curves.made == made + 1, 'CreateCurve must count the curve it made')
assert(curve:Evaluate(0) == 1, 'at zero the curve answers the low value')
assert(curve:Evaluate(0.2499) == 1, 'just below the step the curve answers the low value')
assert(curve:Evaluate(0.25) == 1111111, 'at the step the curve answers the high value')
assert(curve:Evaluate(0.2501) == 1111111 and curve:Evaluate(1) == 1111111,
    'above the step, up to the whole bar, the curve answers the high value')
raises("a secret as the type", function() curve:SetType(game.secret:Wrap(1)) end)
raises("a secret as a point", function() curve:AddPoint(0, game.secret:Wrap(1)) end)
raises("a secret as the input", function() return curve:Evaluate(game.secret:Wrap(0.5)) end)
local empty = C_CurveUtil.CreateCurve()
empty:SetType(Enum.LuaCurveType.Step)
assert(empty:Evaluate(0.5) == 0, 'a curve with no point answers zero')
print('ok - a step curve answers the low value below its point and the high value from it on; a secret argument raises')

-- UnitPowerPercent with a curve evaluates the curve with the mana as a
-- fraction from 0 to 1, and the answer is a secret whenever the mana
-- is: the game did the comparison, not the addon. The percent is the
-- fraction as a plain number without a curve. game.mana.percentReads
-- counts every ask.
game.mana.secret = true
local asks = game.mana.percentReads
local answer = UnitPowerPercent("player", 0, false, curve)
assert(game.mana.percentReads == asks + 1, 'UnitPowerPercent must count the ask')
assert(issecretvalue(answer) and game.secret:Plain(answer) == 1111111,
    'at half the mana the curve answers its high value, as a secret')
game.mana.current = 20000
answer = UnitPowerPercent("player", 0, false, curve)
assert(issecretvalue(answer) and game.secret:Plain(answer) == 1,
    'at a fifth of the mana the curve answers its low value, as a secret')
raises("arithmetic on the curve answer", function() return answer + 0 end)
game.mana.secret = false
assert(UnitPowerPercent("player", 0, false, curve) == 1, 'with plain mana the answer is plain')
game.mana.current, game.mana.max = 50000, 100000
assert(UnitPowerPercent("player", 0) == 50, 'without a curve the answer is the percent')
print('ok - UnitPowerPercent evaluates a curve on the mana and answers a secret when the mana is secret')

-- The two table tests of the secret system answer for plain tables and
-- for tables that hold secrets.
assert(issecrettable({}) == false and canaccesstable({}) == true,
    'a plain table is not a secret table, and addon code may access it')
assert(issecrettable({ secret:Wrap(1) }) == false,
    'a table that holds a secret is still a plain table')
print('ok - issecrettable and canaccesstable answer for plain tables')

-- Frames. CreateFrame gives a frame of the asked type. A named frame is
-- a global, as in the client. A new frame starts shown, as in the
-- client, so a suite hides what should start hidden.
local probe = CreateFrame("Frame", "HealerOOMProbe", UIParent)
assert(probe.type == "Frame" and probe.name == "HealerOOMProbe" and probe.parent == UIParent,
    'a frame must keep its type, its name, and its parent')
assert(HealerOOMProbe == probe, 'a named frame must be a global')
assert(probe:IsShown() == true, 'a new frame must start shown')
probe:Hide()
assert(probe:IsShown() == false, 'Hide must hide a frame')
probe:SetShown(true)
assert(probe:IsShown() == true and probe:IsVisible() == true, 'SetShown must show a frame')
print('ok - CreateFrame makes a shown, named frame that is a global')

-- A protected tooltip is a GameTooltip with the SecureFrameTemplate. Its
-- IsProtected answers true, which the curve probe requires.
local tip = CreateFrame("GameTooltip", "HealerOOMProbeTip", UIParent, "SecureFrameTemplate")
assert(tip.type == "GameTooltip" and tip.template == "SecureFrameTemplate",
    'the frame must keep the GameTooltip type and the secure template')
assert(tip:IsProtected() == true, 'a frame on the SecureFrameTemplate must be protected')
assert(probe:IsProtected() == false, 'a plain frame is not protected')
tip:SetAlpha(0)
assert(tip:GetAlpha() == 0, 'SetAlpha must be read back by GetAlpha')
print('ok - a GameTooltip on SecureFrameTemplate is protected and takes an alpha')

-- Font strings hold text. SetText takes a secret, and from then on the
-- client refuses GetText to addon code: the text aspect is secret.
local left = tip:CreateFontString(nil, "OVERLAY", "GameTooltipText")
assert(left.type == "FontString" and left.parent == tip, 'a font string belongs to its frame')
left:SetText("50")
assert(left:GetText() == "50", 'GetText must read back plain text')
tip:AddFontStrings(left, nil)
assert(tip.fontStrings[1] == left, 'AddFontStrings must register the font strings of the tooltip')
local function raises(label, action)
    local ok = pcall(action)
    assert(not ok, label .. ' must raise')
end
left:SetText(game.secret:Wrap(50))
raises("GetText on secret text", function() return left:GetText() end)
assert(tip:HasSecretValues() == true, 'a frame that took a secret has secret values')
tip:SetToDefaults()
assert(tip:HasSecretValues() == false, 'SetToDefaults must clear the secret values')
print('ok - a font string takes a secret, and GetText is refused from then on')

-- The padding of a GameTooltip is right, bottom, left, top, in that
-- order, in SetPadding and in GetPadding.
tip:SetPadding(1, 2, 3, 4)
local right, bottom, left_, top = tip:GetPadding()
assert(right == 1 and bottom == 2 and left_ == 3 and top == 4,
    'GetPadding must answer right, bottom, left, top')
tip:SetMinimumWidth(50)
assert(tip:GetMinimumWidth() == 50, 'GetMinimumWidth must read back SetMinimumWidth')
print('ok - the padding of a GameTooltip is right, bottom, left, top')

-- The width. A frame that got SetWidth answers that width. Otherwise the
-- layout engine of the simulation computes it: the text of the font
-- strings at game.layout.charWidth a character, plus the left and the
-- right padding. A hidden frame has no layout and answers zero. A
-- switch, game.layout.secret, makes the computed widths secret, the way
-- the client can. A suite may replace game.layout.Width wholesale.
tip:Show()
game.layout.charWidth = 7
left:SetText("50")
assert(tip:GetWidth() == 18, 'the width must be the text (14) plus the left and right padding (4), not ' .. tostring(tip:GetWidth()))
tip:Hide()
assert(tip:GetWidth() == 0, 'a hidden frame has no layout: its width is zero')
tip:Show()
tip:SetWidth(100)
assert(tip:GetWidth() == 100, 'SetWidth must win over the computed width')
tip.width = nil
local own = game.layout.Width
game.layout.Width = function() return 42 end
assert(tip:GetWidth() == 42, 'a replaced game.layout.Width must be used')
game.layout.Width = own
game.layout.secret = true
local width = tip:GetWidth()
assert(issecretvalue(width) and game.secret:Plain(width) == 18,
    'the secret switch must make the width a secret that holds the computed width')
game.layout.secret = false
assert(tip:GetWidth() == 18, 'without the switch the width is a plain number')
print('ok - GetWidth answers SetWidth, else the layout engine; hidden is zero; a switch makes it secret')

-- The client may refuse a secret text on one frame and raise nothing:
-- the frame keeps its text, and the write does not take. The layout
-- channel needs a knob for that, because a reader that reads the width
-- of such a frame must not mistake the old text for the new one.
-- game.layout.keepText names the frames. A plain text is written as
-- usual, and a frame outside the table takes a secret text.
game.layout.keepText.HealerOOMProbeTip = true
left:SetText(game.secret:Wrap("1111"))
assert(game.secret:Plain(left.text) == "50", 'a frame that keeps its text must not take a secret text')
left:SetText("1111")
assert(game.secret:Plain(left.text) == "1111" and tip:GetWidth() == 32,
    'a frame that keeps its text must take a plain text as usual: 28 plus the padding of 4')
game.layout.keepText.HealerOOMProbeTip = nil
left:SetText(game.secret:Wrap("1111"))
assert(game.secret:Plain(left.text) == "1111", 'a frame outside keepText must take a secret text')
left:SetText("50")
assert(tip:GetWidth() == 18, 'and the width follows the text again')
print('ok - a frame in game.layout.keepText keeps its text when a secret is written to it')

-- A frame may answer a width that is not the one its text and its
-- padding make, as a font that only that frame uses would. The layout
-- engine has a knob for that too: game.layout.skew names the frame and
-- says how far off its computed width is.
game.layout.skew.HealerOOMProbeTip = 3
assert(tip:GetWidth() == 21, 'the skew of a frame must be added to its computed width: 18 plus 3')
game.layout.skew.HealerOOMProbeTip = nil
assert(tip:GetWidth() == 18, 'a frame outside skew answers the width of its text and padding again')
print('ok - a frame in game.layout.skew answers a width that far off')

-- The printer. What the addon prints is what the player reads in the
-- chat frame, whichever of the two paths the addon takes: print, or
-- DEFAULT_CHAT_FRAME:AddMessage. Each line is recorded with its time.
print("Healer OOM:", 42)
DEFAULT_CHAT_FRAME:AddMessage("Healer OOM: status")
assert(#game.printed == 2, 'the printer must record both paths, not ' .. #game.printed)
assert(game.printed[1].text == "Healer OOM:\t42" and game.printed[1].via == "print",
    'print joins its arguments with a tab, as in the client')
assert(game.printed[2].text == "Healer OOM: status" and game.printed[2].via == "chat frame",
    'AddMessage records the text of the line')
assert(game.printed[2].at == GetTime(), 'a printed line carries the time it was printed')
assert(table.concat(game:Printed(), "|") == "Healer OOM:\t42|Healer OOM: status",
    'game:Printed() must give the printed texts in order')
print('ok - the printer records print and DEFAULT_CHAT_FRAME:AddMessage, with their time')

-- The event furnace. A frame registers for a game event, and game:Fire
-- delivers the event to the frames that asked for it, in creation
-- order, with the frame and the payload. A frame that did not register
-- hears nothing. The addon is loaded in this session and may listen for
-- real events itself, so the event that nobody hears is a made-up one.
local first, second, third = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
local heard = {}
local function listener(label)
    return function(self, event, ...)
        heard[#heard + 1] = label .. ":" .. event .. ":" .. table.concat({ ... }, ",")
    end
end
first:RegisterEvent("SIM_DEAD")
second:RegisterEvent("SIM_DEAD")
second:RegisterEvent("SIM_ALIVE")
first:SetScript("OnEvent", listener("first"))
second:SetScript("OnEvent", listener("second"))
third:SetScript("OnEvent", listener("third"))
assert(game:Listens("SIM_DEAD") == true, 'an event that a frame registered is listened for')
assert(game:Listens("AN_EVENT_NO_FRAME_REGISTERS") == false, 'an event that no frame registered is not listened for')
assert(first:IsEventRegistered("SIM_DEAD") == true and first:IsEventRegistered("SIM_ALIVE") == false,
    'IsEventRegistered must answer per event')
game:Fire("SIM_DEAD")
assert(table.concat(heard, "|") == "first:SIM_DEAD:|second:SIM_DEAD:",
    'Fire must reach the frames that registered, in creation order, with frame and event')
heard = {}
game:Fire("SIM_ALIVE", "extra")
assert(table.concat(heard, "|") == "second:SIM_ALIVE:extra",
    'Fire must pass the payload on, and only to the frames that registered')
second:UnregisterEvent("SIM_DEAD")
heard = {}
game:Fire("SIM_DEAD")
assert(table.concat(heard, "|") == "first:SIM_DEAD:", 'UnregisterEvent must stop the delivery')
first:UnregisterAllEvents()
assert(game:Listens("SIM_DEAD") == false, 'UnregisterAllEvents must remove every registration')
print('ok - the furnace delivers an event to the frames that registered, in order, with the payload')

-- Unit events. RegisterUnitEvent limits the delivery to the units it
-- names; RegisterEvent hears every unit.
local caster = CreateFrame("Frame")
heard = {}
caster:SetScript("OnEvent", function(self, event, unit, cast) heard[#heard + 1] = unit end)
caster:RegisterUnitEvent("UNIT_SPELLCAST_START", "player", "target")
game:Fire("UNIT_SPELLCAST_START", "player", "cast-1")
game:Fire("UNIT_SPELLCAST_START", "party1", "cast-2")
game:Fire("UNIT_SPELLCAST_START", "target", "cast-3")
assert(table.concat(heard, ",") == "player,target", 'a unit event must reach the frame only for its units')
assert(game:UnitListens("UNIT_SPELLCAST_START", "target") == true
    and game:UnitListens("UNIT_SPELLCAST_START", "party1") == false,
    'UnitListens must answer per unit')
caster:RegisterEvent("UNIT_SPELLCAST_STOP")
heard = {}
game:Fire("UNIT_SPELLCAST_STOP", "party1")
assert(#heard == 1, 'RegisterEvent must hear a unit event for every unit')
print('ok - a unit event reaches a frame only for the units it registered')

-- Some events do not exist on a given build of the client, and the
-- client raises when addon code registers one. game:RemoveEvent makes
-- a registration raise, so a suite can prove that the addon registers
-- through a protected call.
game:RemoveEvent("SOME_EVENT_OF_ANOTHER_BUILD")
local ok = pcall(caster.RegisterEvent, caster, "SOME_EVENT_OF_ANOTHER_BUILD")
assert(ok == false, 'the registration of an absent event must raise')
assert(game:Listens("SOME_EVENT_OF_ANOTHER_BUILD") == false, 'an absent event is not registered')
game:RestoreEvent("SOME_EVENT_OF_ANOTHER_BUILD")
assert(pcall(caster.RegisterEvent, caster, "SOME_EVENT_OF_ANOTHER_BUILD") == true,
    'a restored event registers again')
-- An error in a handler must reach the suite, not vanish.
local broken = CreateFrame("Frame")
broken:RegisterEvent("PLAYER_ALIVE")
broken:SetScript("OnEvent", function() error("a broken handler") end)
local failed, err = pcall(function() game:Fire("PLAYER_ALIVE") end)
assert(failed == false and err:find("a broken handler", 1, true), 'an error in a handler must surface')
print('ok - an absent event raises on registration; an error in a handler surfaces')

-- The login. game:Login(saved) does what the client does around login:
-- it hands the saved table over, fires ADDON_LOADED for this addon with
-- its name, and then fires PLAYER_LOGIN.
local order = {}
local login = CreateFrame("Frame")
login:RegisterEvent("ADDON_LOADED")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(_, event, name) order[#order + 1] = event .. ":" .. tostring(name) end)
local saved = { enabled = false }
game:Login(saved)
assert(HealerOOMDB == saved, 'Login must hand the saved table over as the saved variable')
assert(table.concat(order, "|") == "ADDON_LOADED:HealerOOM|PLAYER_LOGIN:nil",
    'Login must fire ADDON_LOADED for this addon, then PLAYER_LOGIN')
game:Fire("ADDON_LOADED", "AnotherAddon", false)
assert(order[3] == "ADDON_LOADED:AnotherAddon", 'an ADDON_LOADED for another addon carries that name')
print('ok - Login hands the saved table over and fires ADDON_LOADED, then PLAYER_LOGIN')


-- The chat recorder. C_ChatInfo.SendChatMessage is the one way to send
-- a line to the group. The recorder keeps every line with its text, its
-- chat type, its target, its order, and its time. The call returns
-- nothing, and a missing chat type means SAY, as in the client.
C_ChatInfo.SendChatMessage("Healer has died.", "PARTY")
C_ChatInfo.SendChatMessage("Healer is OOM.", "CHANNEL", nil, "healercd")
assert(select("#", C_ChatInfo.SendChatMessage("Healer is low mana.", "RAID")) == 0,
    'SendChatMessage returns nothing, so a suite cannot learn a refusal from a return value')
C_ChatInfo.SendChatMessage("no type")
local sent = game.chat.sent
assert(#sent == 4, 'the recorder must keep every send, not ' .. #sent)
assert(sent[1].text == "Healer has died." and sent[1].type == "PARTY" and sent[1].target == nil and sent[1].n == 1,
    'a line keeps its text, its chat type, its target, and its order')
assert(sent[2].type == "CHANNEL" and sent[2].target == "healercd" and sent[2].n == 2,
    'a custom-channel line keeps the channel name as its target')
assert(sent[3].at == GetTime() and sent[3].n == 3, 'a line keeps the time of its send')
assert(sent[4].type == "SAY", 'a send without a chat type goes to SAY, as in the client')
assert(table.concat(game:SentTexts(), "|") == "Healer has died.|Healer is OOM.|Healer is low mana.|no type",
    'game:SentTexts() must give the texts in order')
print('ok - the chat recorder keeps text, chat type, target, order, and time of every send')

-- The lockdown flag and the chat restriction state are answers, not
-- enforcement: the addon must drop its line itself, and the recorder
-- shows whether it did.
game.chat.lockdown = true
assert(C_ChatInfo.InChatMessagingLockdown() == true, 'the lockdown knob must answer InChatMessagingLockdown')
local before = #game.chat.sent
C_ChatInfo.SendChatMessage("under lockdown", "PARTY")
assert(#game.chat.sent == before + 1, 'the fake does not enforce the lockdown; the addon must')
game.chat.lockdown = false
assert(C_ChatInfo.InChatMessagingLockdown() == false, 'the lockdown knob must answer false again')
game.chat.restriction = Enum.AddOnRestrictionState.Active
assert(C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType.Chat) == 2,
    'the restriction knob must answer for the chat restriction type')
assert(C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType.Combat) == 0,
    'the restriction knob is about chat only; other types answer Inactive')
assert(C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Chat) == true,
    'IsAddOnRestrictionActive must answer true for an active restriction')
assert(Enum.AddOnRestrictionType.Chat == 5 and Enum.AddOnRestrictionState.Inactive == 0
    and Enum.AddOnRestrictionState.Activating == 1 and Enum.AddOnRestrictionState.Active == 2,
    'the enums must carry the values of the client')
-- The trap the notes name: during ADDON_RESTRICTION_STATE_CHANGED the
-- active answer is always false, so the payload is the only source.
local activeDuring, payloadType, payloadState
local restriction = CreateFrame("Frame")
restriction:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
restriction:SetScript("OnEvent", function(_, _, kind, state)
    activeDuring = C_RestrictedActions.IsAddOnRestrictionActive(kind)
    payloadType, payloadState = kind, state
end)
game:Fire("ADDON_RESTRICTION_STATE_CHANGED", Enum.AddOnRestrictionType.Chat, Enum.AddOnRestrictionState.Active)
assert(activeDuring == false, 'IsAddOnRestrictionActive must answer false during the event')
assert(payloadType == 5 and payloadState == 2, 'the event must carry the type and the state')
game.chat.restriction = 0
print('ok - the lockdown and the restriction state answer their knobs, with the event trap')

-- Custom channels. GetChannelName answers the id of a channel the player
-- is in, and zero for a channel the player is not in.
local id, name = GetChannelName("healercd")
assert(id == 0 and name == "", 'a channel the player is not in answers zero')
id, name = game.chat:Join("healercd")
assert(type(id) == "number" and id > 0 and name == "healercd", 'Join must put the player in the channel')
assert(select(1, GetChannelName("healercd")) == id, 'GetChannelName must find the channel by name')
assert(select(2, GetChannelName(id)) == "healercd", 'GetChannelName must find the channel by id')
game.chat:Leave("healercd")
assert(select(1, GetChannelName("healercd")) == 0, 'Leave must take the player out of the channel')
print('ok - a custom channel answers its id when the player is in it, and zero otherwise')

-- A refused send. The game can refuse a send in two ways: it fires
-- ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN for the addon during
-- the call, or it raises. game.chat.refuse picks the way: "blocked",
-- "forbidden", or "error". A refused send leaves no line in the recorder.
local refusals = {}
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_ACTION_BLOCKED")
watcher:RegisterEvent("ADDON_ACTION_FORBIDDEN")
watcher:SetScript("OnEvent", function(_, event, addon, what)
    refusals[#refusals + 1] = event .. ":" .. tostring(addon) .. ":" .. tostring(what)
end)
for _, way in ipairs({ "blocked", "forbidden", "error" }) do
    game.chat.refuse = way
    local count = #game.chat.sent
    local failed, err = pcall(C_ChatInfo.SendChatMessage, "refused", "PARTY")
    if way == "error" then
        assert(failed == false, 'the "error" refusal must raise')
    else
        assert(failed == true, 'the "' .. way .. '" refusal must not raise')
    end
    assert(#game.chat.sent == count, 'a refused send must leave no line in the recorder')
end
assert(table.concat(refusals, "|") == "ADDON_ACTION_BLOCKED:HealerOOM:C_ChatInfo.SendChatMessage"
    .. "|ADDON_ACTION_FORBIDDEN:HealerOOM:C_ChatInfo.SendChatMessage",
    'a silent refusal must fire the event for this addon, naming the call')
game.chat.refuse = false
C_ChatInfo.SendChatMessage("after the refusal", "PARTY")
assert(game.chat.sent[#game.chat.sent].text == "after the refusal", 'a send goes through again when nothing refuses it')
print('ok - a refused send fires ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN, or raises, and records nothing')

-- The shape of the group. game.group sets the home group: solo, a party
-- of n, or a raid of n. GetNumGroupMembers counts players and takes no
-- pet argument on Forever, so pets never change the count.
game.group:SetParty(5)
assert(IsInGroup() == true and IsInRaid() == false and GetNumGroupMembers() == 5,
    'a party of five answers IsInGroup, not IsInRaid, and five members')
game.group.pets = 2
assert(GetNumGroupMembers() == 5, 'pets are not members: the count stays five')
game.group.pets = 0
assert(IsInGroup(LE_PARTY_CATEGORY_HOME) == true and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) == false,
    'a party formed in the world is the home group')
game.group:SetRaid(8)
assert(IsInRaid() == true and IsInGroup() == true and GetNumGroupMembers() == 8, 'a raid of eight answers IsInRaid')
game.group:SetSolo()
assert(IsInGroup() == false and IsInRaid() == false and GetNumGroupMembers() == 0, 'solo answers no group')
-- An instance group, as a dungeon finder makes it, exists on its own:
-- the player has no home group and still has five members.
game.group:SetInstance("party", 5)
assert(IsInGroup(LE_PARTY_CATEGORY_HOME) == false, 'the home group is still solo')
assert(IsInGroup(LE_PARTY_CATEGORY_INSTANCE) == true and IsInGroup() == true,
    'the no-argument IsInGroup answers for the instance group when there is one')
assert(GetNumGroupMembers() == 5 and IsInRaid() == false, 'the instance group counts, and it is not a raid')
game.group:SetInstance("raid", 3)
assert(IsInRaid() == true and IsInRaid(LE_PARTY_CATEGORY_HOME) == false,
    'an arena group is a raid to IsInRaid, and still no home raid')
game.group:LeaveInstance()
assert(IsInGroup() == false and IsInRaid() == false, 'leaving the instance group leaves the player solo')
print('ok - the group knobs answer IsInGroup, IsInRaid, and GetNumGroupMembers, with a home and an instance group')

-- The instance. game.instance:Enter(type, name) puts the player in an
-- instance of that type; game.instance:Leave() takes the player out.
game.instance:Enter("party", "The Deadmines")
local inInstance, instanceType = IsInInstance()
assert(inInstance == true and instanceType == "party", 'IsInInstance answers whether and what')
local info = { GetInstanceInfo() }
assert(info[1] == "The Deadmines" and info[2] == "party", 'GetInstanceInfo answers name and type first')
game.instance:Enter("pvp")
inInstance, instanceType = IsInInstance()
assert(inInstance == true and instanceType == "pvp", 'a battleground is an instance of type pvp')
game.instance:Enter("arena")
assert(select(2, IsInInstance()) == "arena", 'an arena is an instance of type arena')
game.instance:Leave()
inInstance, instanceType = IsInInstance()
assert(inInstance == false and instanceType == "none", 'out of the instance the type is none')
game.pvp.battleground = true
assert(C_PvP.IsBattleground() == true and C_PvP.IsArena() == false, 'the C_PvP knobs answer their own questions')
game.pvp.battleground, game.pvp.arena = false, true
assert(C_PvP.IsBattleground() == false and C_PvP.IsArena() == true, 'the arena knob answers IsArena')
game.pvp.arena = false
print('ok - the instance knobs answer IsInInstance, GetInstanceInfo, and C_PvP')

-- Role, life, and combat of the player.
game.player.role = "HEALER"
assert(UnitGroupRolesAssigned("player") == "HEALER", 'the role knob answers UnitGroupRolesAssigned')
game.player.dead = true
assert(UnitIsDeadOrGhost("player") == true and UnitIsDead("player") == true, 'dead answers the life questions')
game.player.dead, game.player.ghost = false, true
assert(UnitIsDeadOrGhost("player") == true and UnitIsGhost("player") == true, 'a ghost counts as dead or ghost')
game.player.ghost = false
assert(UnitIsDeadOrGhost("player") == false, 'alive answers false')
game.player.inCombat = true
assert(InCombatLockdown() == true and UnitAffectingCombat("player") == true, 'the combat knob answers both combat questions')
game.player.inCombat = false
assert(InCombatLockdown() == false, 'out of combat the lockdown is off')
print('ok - the role, life, and combat knobs answer their API')

-- Casts. While a unit casts, UnitCastingInfo answers the cast in
-- progress: the name of the spell first, and the cast ID and the spell
-- ID among the rest. A unit casts when its record has a casting field.
-- The name comes from the spellbook of the simulation, game.spells, by
-- spell ID. A casting record may carry a name of its own, and that name
-- may be a secret. A unit that does not cast, or that does not exist,
-- answers nothing.
assert(UnitCastingInfo("player") == nil, 'a unit that does not cast must answer nothing')
game.player.casting = { castID = "cast-1", spellID = 2006 }
local spellName, displayName, _, startTimeMs, endTimeMs, isTradeskill, castID, _, castingSpellID
    = UnitCastingInfo("player")
assert(spellName == "Resurrection" and displayName == "Resurrection",
    'the name of the cast must come from the spellbook, not ' .. tostring(spellName))
assert(type(startTimeMs) == "number" and type(endTimeMs) == "number" and isTradeskill == false,
    'the times must be numbers, and the cast is no tradeskill')
assert(castID == "cast-1" and castingSpellID == 2006,
    'the cast ID and the spell ID must come from the casting record')
game.player.casting.name = "Revive"
assert(UnitCastingInfo("player") == "Revive", 'a name of its own must win over the spellbook')
local hiddenName = game.secret:Wrap("Resurrection")
game.player.casting.name = hiddenName
assert(rawequal(UnitCastingInfo("player"), hiddenName) and issecretvalue(UnitCastingInfo("player")),
    'a secret name must come out as it is: the client can hide it')
game.units.party1 = { exists = true, casting = { castID = "cast-2", spellID = 777 } }
assert(UnitCastingInfo("party1") == nil,
    'a spell ID the spellbook does not know, on a record without a name, answers nothing')
game.units.party1 = nil
assert(UnitCastingInfo("party1") == nil, 'a unit that does not exist answers nothing')
game.player.casting = nil
assert(UnitCastingInfo("player") == nil, 'the cast over, the unit answers nothing again')
game.spells[777] = "Revive"
game.player.casting = { castID = "cast-3", spellID = 777 }
assert(UnitCastingInfo("player") == "Revive", 'a suite may add a spell to the spellbook, as a patch does')
game.player.casting = nil
game:RemoveApi("UnitCastingInfo")
assert(UnitCastingInfo == nil, 'RemoveApi must take UnitCastingInfo away')
game:RestoreApi("UnitCastingInfo")
assert(type(UnitCastingInfo) == "function", 'RestoreApi must bring UnitCastingInfo back')
print('ok - UnitCastingInfo answers the cast in progress, and its name comes from the spellbook')

-- Game messages. When a cast fails, the client shows a red message and
-- fires UI_ERROR_MESSAGE with the type of the error and its text.
-- GetGameMessageInfo answers the name of the global string behind a
-- type, and nothing for a type it does not know. The global string and
-- the LE_GAME_ERR number are the client's, so a suite fires the event
-- as the client does: game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA).
-- The number is a fact of the client, not of the addon: a suite may
-- move a type to another number, as a patch does, through
-- game.messages.errors.
assert(type(LE_GAME_ERR_OUT_OF_MANA) == "number" and type(ERR_OUT_OF_MANA) == "string",
    'the client must carry the number and the text of the out-of-mana error')
assert(LE_GAME_ERR_OUT_OF_MANA ~= LE_GAME_ERR_OUT_OF_RANGE and ERR_OUT_OF_MANA ~= ERR_OUT_OF_RANGE,
    'two errors must differ in their number and in their text')
local calls = game.messages.calls
assert(GetGameMessageInfo(LE_GAME_ERR_OUT_OF_MANA) == "ERR_OUT_OF_MANA",
    'GetGameMessageInfo must answer the name of the global string behind a type')
assert(GetGameMessageInfo(LE_GAME_ERR_OUT_OF_RANGE) == "ERR_OUT_OF_RANGE", 'and behind another type')
assert(game.messages.calls == calls + 2, 'the simulation must count the calls of GetGameMessageInfo')
assert(GetGameMessageInfo(1000) == nil, 'a type the client does not know answers nothing')
game.messages.errors[77] = { name = "ERR_OUT_OF_MANA", text = "Not enough mana" }
assert(GetGameMessageInfo(77) == "ERR_OUT_OF_MANA", 'a suite may move an error type to another number')
game.messages.errors[77] = nil
assert(GetGameMessageInfo(77) == nil, 'and take it away again')
game:RemoveApi("GetGameMessageInfo")
assert(GetGameMessageInfo == nil, 'RemoveApi must take GetGameMessageInfo away')
game:RestoreApi("GetGameMessageInfo")
assert(type(GetGameMessageInfo) == "function", 'RestoreApi must bring GetGameMessageInfo back')
game:RemoveApi("ERR_OUT_OF_MANA")
assert(ERR_OUT_OF_MANA == nil, 'RemoveApi must take a global string away')
game:RestoreApi("ERR_OUT_OF_MANA")
game:RemoveApi("LE_GAME_ERR_OUT_OF_MANA")
assert(LE_GAME_ERR_OUT_OF_MANA == nil, 'RemoveApi must take a global number away')
game:RestoreApi("LE_GAME_ERR_OUT_OF_MANA")
assert(type(LE_GAME_ERR_OUT_OF_MANA) == "number", 'RestoreApi must bring the number back')
print('ok - GetGameMessageInfo answers the name of an error type, and the globals can be taken away')

-- An API that may be absent. game:RemoveApi(name) takes a global or a
-- field of a global away, as a build without that API would;
-- game:RestoreApi(name) brings it back.
game:RemoveApi("C_PvP")
assert(C_PvP == nil, 'RemoveApi must take the global away')
game:RestoreApi("C_PvP")
assert(type(C_PvP) == "table" and C_PvP.IsArena ~= nil, 'RestoreApi must bring the global back')
game:RemoveApi("C_ChatInfo.InChatMessagingLockdown")
assert(C_ChatInfo.InChatMessagingLockdown == nil, 'RemoveApi must take a field away')
assert(C_ChatInfo.SendChatMessage ~= nil, 'the other functions of the table stay')
game:RestoreApi("C_ChatInfo.InChatMessagingLockdown")
assert(type(C_ChatInfo.InChatMessagingLockdown) == "function", 'RestoreApi must bring the field back')
print('ok - RemoveApi and RestoreApi take an absent API away and bring it back')

-- Slash commands. The client matches the typed word against every
-- SLASH_<KEY><n> global, without case, and runs the handler of that key
-- with the rest of the line. game:Slash(text) does the same.
SLASH_OOM1, SLASH_OOM2 = "/oom", "/healeroom"
local typed
SlashCmdList.OOM = function(rest) typed = rest end
game:Slash("/oom status")
assert(typed == "status", 'the rest of the line must reach the handler')
game:Slash("/OOM")
assert(typed == "", 'the typed word matches without case, and a bare command passes an empty rest')
game:Slash("  /healeroom   now  ")
assert(typed == "now", 'the second name of the key works, and the rest is trimmed')
typed = nil
assert(not pcall(function() game:Slash("/nothing") end), 'an unknown command must raise')
assert(typed == nil, 'an unknown command must reach no handler')
print('ok - game:Slash runs the handler of a slash command the way the client does')

-- Add-on metadata. GetAddOnMetadata answers from the manifest.
assert(GetAddOnMetadata("HealerOOM", "Version") == "0.1.0", 'the version comes from the manifest')
assert(GetAddOnMetadata("HealerOOM", "Title") == "Healer OOM", 'the title comes from the manifest')
assert(GetAddOnMetadata("HealerOOM", "Nope") == nil, 'an unknown field answers nil')
assert(GetAddOnMetadata("OtherAddon", "Version") == nil, 'another addon answers nil')
print('ok - GetAddOnMetadata answers from the manifest')

-- Show and hide fire the OnShow and OnHide scripts of a frame, once per
-- change, as the client does. A child that is shown in its own right
-- hears them too when its parent changes, because that is when it
-- becomes visible or stops being so. A frame that is created shown
-- hears nothing: no script exists on it yet.
local page = CreateFrame("Frame", "SimPage", UIParent)
page:Hide()
local shown, hidden = 0, 0
page:SetScript("OnShow", function() shown = shown + 1 end)
page:SetScript("OnHide", function() hidden = hidden + 1 end)
page:Show()
assert(shown == 1 and page:IsShown() == true and page:IsVisible() == true, 'Show must fire OnShow once')
page:Show()
assert(shown == 1, 'showing a shown frame must fire nothing')
page:Hide()
page:Hide()
assert(hidden == 1 and page:IsVisible() == false, 'Hide must fire OnHide once, and hiding a hidden frame nothing')
page:SetShown(true)
assert(shown == 2, 'SetShown(true) must fire OnShow')
page:SetShown(false)
assert(hidden == 2, 'SetShown(false) must fire OnHide')
local child = CreateFrame("Frame", nil, page)
local childShown, childHidden = 0, 0
child:SetScript("OnShow", function() childShown = childShown + 1 end)
child:SetScript("OnHide", function() childHidden = childHidden + 1 end)
page:Show()
assert(shown == 3 and childShown == 1, 'a shown child must hear OnShow when its parent is shown')
page:Hide()
assert(childHidden == 1, 'a shown child must hear OnHide when its parent is hidden')
print('ok - Show, Hide, and SetShown fire OnShow and OnHide, on the frame and on its shown children')

-- SetParent moves a frame from one parent to another. The options window
-- re-parents a canvas when it shows it and leaves it without a parent
-- when it hides it.
local holder = CreateFrame("Frame", "SimHolder", UIParent)
page:SetParent(holder)
assert(page.parent == holder and page:IsVisible() == false, 'SetParent must change the parent')
page:SetParent(nil)
assert(page.parent == nil and page:IsVisible() == false, 'a hidden frame stays invisible without a parent')
page:Show()
assert(page:IsVisible() == true, 'a shown frame without a parent is visible')
print('ok - SetParent moves a frame, and visibility follows the chain of parents')

-- The settings API is a spy. Every call is recorded with its arguments
-- and their count, in order. The registration of a canvas answers a
-- category with the id the client assigns, and the category answers its
-- id and its name. A knob makes one call raise, as the client does when
-- it refuses a call. The old interface-options functions are counted.
local refreshed = 0
page.OnRefresh = function() refreshed = refreshed + 1 end
local category = Settings.RegisterCanvasLayoutCategory(page, "Sim Page")
assert(type(category) == "table" and type(category:GetID()) == "number" and category:GetName() == "Sim Page",
    'RegisterCanvasLayoutCategory must answer a category with GetID and GetName')
Settings.RegisterAddOnCategory(category)
Settings.OpenToCategory(category:GetID())
Settings.OpenToCategory(category:GetID(), "Sim Element")
assert(Settings.GetCategory("Sim Page") == category, 'GetCategory must find a registered category by name')
assert(Settings.GetCategory("No Such Page") == nil, 'GetCategory must answer nil for an unknown name')
local calls = game.settings.calls
assert(calls[#calls - 3].name == "RegisterCanvasLayoutCategory" and calls[#calls - 3].args[1] == page
    and calls[#calls - 3].args[2] == "Sim Page" and calls[#calls - 3].count == 2,
    'the spy must record the registration of the canvas with the frame and the name')
assert(calls[#calls - 2].name == "RegisterAddOnCategory" and calls[#calls - 2].args[1] == category,
    'the spy must record the registration of the category')
assert(calls[#calls - 1].name == "OpenToCategory" and calls[#calls - 1].args[1] == category:GetID()
    and calls[#calls - 1].count == 1,
    'the spy must record OpenToCategory with the id and the count of its arguments')
assert(calls[#calls].name == "OpenToCategory" and calls[#calls].args[2] == "Sim Element" and calls[#calls].count == 2,
    'the spy must record a second argument of OpenToCategory')
assert(Settings.GetCategory("Sim Page"):GetID() ~= Settings.RegisterCanvasLayoutCategory(page, "Other Page"):GetID(),
    'each category must get its own id')
game.settings.fail = "RegisterAddOnCategory"
assert(not pcall(Settings.RegisterAddOnCategory, category), 'the fail knob must make a call raise')
game.settings.fail = nil
assert(pcall(Settings.RegisterAddOnCategory, category), 'and the call must go through again when the knob is off')
assert(game.settings.legacy == 0, 'the old interface-options functions start at zero calls')
InterfaceOptions_AddCategory(page)
assert(game.settings.legacy == 1, 'a call of an old interface-options function must be counted')
print('ok - the settings API is a spy: calls in order, a category with an id, a fail knob, and a count of the old functions')

-- The options window shows a canvas the way the client does: it
-- re-parents the frame to the canvas of the window, anchors it on all
-- sides, shows it, and calls OnRefresh. When the player leaves the
-- category, the frame loses its parent, its anchors, and its shown
-- state. game:ShowPage(frame) and game:HidePage(frame) do the same.
page:Hide()
page:SetPoint("TOPLEFT", 0, 0)
game:ShowPage(page)
assert(page.parent == game.settingsCanvas and page:IsShown() == true, 'ShowPage must re-parent and show the page')
assert(page.points[#page.points][1] == "ALL", 'ShowPage must anchor the page on all sides of the canvas')
assert(refreshed == 1, 'ShowPage must call OnRefresh once')
game:HidePage(page)
assert(page.parent == nil and page:IsShown() == false and #page.points == 0,
    'HidePage must take the parent, the anchors, and the shown state away')
print('ok - ShowPage and HidePage do what the options window does with a canvas')

-- A font string takes a colour, a font object, a wrap flag, a
-- justification, and a size of its own, and answers them back.
local field = page:CreateFontString(nil, "OVERLAY", nil)
field:SetTextColor(0.5, 0.5, 0.5, 1)
local r, g, b, a = field:GetTextColor()
assert(r == 0.5 and g == 0.5 and b == 0.5 and a == 1, 'GetTextColor must answer the colour SetTextColor took')
field:SetFontObject(GameFontNormal)
assert(field:GetFontObject() == GameFontNormal and type(GameFontHighlight) == "table",
    'SetFontObject must keep the font object, and the fonts of the client must exist')
field:SetWordWrap(false)
assert(field:GetWordWrap() == false, 'GetWordWrap must answer SetWordWrap')
field:SetJustifyH("LEFT")
assert(field:GetJustifyH() == "LEFT", 'GetJustifyH must answer SetJustifyH')
field:SetHeight(14)
assert(field:GetHeight() == 14, 'a font string with a height of its own must answer it, not one line')
field:SetText("hello")
assert(field:GetText() == "hello", 'SetText must keep the text')
field:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -8)
assert(field.points[1][1] == "TOPLEFT" and field.points[1][4] == 16 and field.points[1][5] == -8,
    'a font string must keep its anchors')
print('ok - a font string keeps its colour, its font, its wrap flag, and its size')

-- A template the build lacks makes CreateFrame raise, as the client
-- does for an unknown frame type. The templates the fakes know are
-- listed, and game:RemoveTemplate(name) takes one away for a scenario.
assert(pcall(CreateFrame, "Frame", nil, nil, "NoSuchTemplate") == false,
    'CreateFrame must raise for a template the build lacks')
assert(pcall(CreateFrame, "Frame", nil, nil, "UICheckButtonTemplate"), 'a known template must work')
game:RemoveTemplate("UICheckButtonTemplate")
assert(pcall(CreateFrame, "Frame", nil, nil, "UICheckButtonTemplate") == false, 'RemoveTemplate must make a template raise')
game:RestoreTemplate("UICheckButtonTemplate")
assert(pcall(CreateFrame, "Frame", nil, nil, "UICheckButtonTemplate"), 'RestoreTemplate must bring it back')
print('ok - CreateFrame raises for a template the build lacks, and a suite picks which')

-- The widgets of a row. A check box flips before OnClick runs, as the
-- client does it, and answers true or false. A button holds a text and
-- fires OnClick with the button clicked.
local check = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
local clicks = {}
check:SetScript("OnClick", function(self, button) clicks[#clicks + 1] = tostring(self:GetChecked()) .. ":" .. button end)
assert(check.type == "CheckButton" and check:GetChecked() == false, 'a new check box starts unchecked')
check:Click()
assert(check:GetChecked() == true and clicks[1] == "true:LeftButton", 'a click must flip the box before OnClick runs')
check:Click("RightButton")
assert(check:GetChecked() == false and clicks[2] == "false:RightButton", 'a second click must flip it back')
local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
local pressed = 0
button:SetText("Reset to defaults")
button:SetScript("OnClick", function() pressed = pressed + 1 end)
button:Click()
assert(button:GetText() == "Reset to defaults" and pressed == 1, 'a button must keep its text and fire OnClick')
print('ok - a check box flips before OnClick, and a button holds a text and fires OnClick')

-- A slider keeps its range, its step, and its thumb, and SetValue fires
-- OnValueChanged with the value it stored.
local slider = CreateFrame("Slider", nil, page)
slider:SetOrientation("HORIZONTAL")
slider:SetMinMaxValues(5, 50)
slider:SetValueStep(5)
slider:SetObeyStepOnDrag(true)
slider:SetThumbTexture("Interface\\Buttons\\SliderBar-Thumb")
local values = {}
slider:SetScript("OnValueChanged", function(_, value) values[#values + 1] = value end)
slider:SetValue(30)
assert(slider:GetValue() == 30 and values[1] == 30, 'SetValue must store the value and fire OnValueChanged with it')
slider:SetValue(60)
assert(slider:GetValue() == 50, 'a value above the maximum must come down to it')
slider:SetValue(2)
assert(slider:GetValue() == 5, 'a value below the minimum must come up to it')
assert(slider.min == 5 and slider.max == 50 and slider.step == 5 and slider.obeyStep == true
    and slider.orientation == "HORIZONTAL" and slider.thumb == "Interface\\Buttons\\SliderBar-Thumb",
    'a slider must keep its range, its step, its orientation, and its thumb')
assert(slider.template == nil, 'a slider made without a template has none')
local track = slider:CreateTexture(nil, "BACKGROUND")
track:SetAllPoints(slider)
track:SetColorTexture(0.3, 0.3, 0.3, 0.9)
assert(track.type == "Texture" and track.color[2] == 0.3 and track.points[1][1] == "ALL",
    'a texture must keep its colour and its anchors')
print('ok - a slider keeps its range and fires OnValueChanged; a texture keeps its colour')

-- An edit box fires OnTextChanged on SetText and on Type, cuts the text
-- at MaxLetters, keeps a colour, and fires the focus scripts.
local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
local changed, focus = {}, {}
box:SetScript("OnTextChanged", function(self) changed[#changed + 1] = self:GetText() end)
box:SetScript("OnEditFocusGained", function() focus[#focus + 1] = "gained" end)
box:SetScript("OnEditFocusLost", function() focus[#focus + 1] = "lost" end)
box:SetMaxLetters(5)
box:SetText("abcdefgh")
assert(box:GetText() == "abcde" and changed[1] == "abcde", 'SetText must cut the text at MaxLetters and fire OnTextChanged')
box:Type("x")
assert(box:GetText() == "abcde", 'typing at the limit must add nothing')
assert(box.maxLetters == 5 and box:HasText() == true, 'MaxLetters must be kept, and HasText must answer')
box:SetText("")
assert(box:HasText() == false and changed[#changed] == "", 'an empty box has no text')
box:SetTextColor(0.5, 0.5, 0.5, 1)
r, g, b, a = box:GetTextColor()
assert(r == 0.5 and g == 0.5 and b == 0.5 and a == 1, 'an edit box must keep its colour')
assert(box:HasFocus() == false, 'a new edit box has no focus')
box:SetFocus()
assert(box:HasFocus() == true and focus[1] == "gained", 'SetFocus must fire OnEditFocusGained')
box:ClearFocus()
assert(box:HasFocus() == false and focus[2] == "lost", 'ClearFocus must fire OnEditFocusLost')
print('ok - an edit box fires OnTextChanged, cuts at MaxLetters, and fires the focus scripts')

-- A drop-down button is an intrinsic type. SetupMenu keeps the
-- generator; the menu opens on a click and runs the generator against
-- a root description of the client's shape; a radio selects through
-- its callback, and the text of the button becomes the text of the
-- selected radio. A template the build lacks is the scenario of the
-- chain of templates the page tries.
local current = "PARTY"
local dropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
assert(dropdown.type == "DropdownButton" and dropdown.template == "WowStyle1DropdownTemplate",
    'a drop-down button must keep its type and its template')
local generated = 0
dropdown:SetupMenu(function(frame, root)
    generated = generated + 1
    assert(frame == dropdown, 'the generator must get the drop-down button')
    root:CreateRadio("Party", function(data) return current == data end, function(data) current = data end, "PARTY")
    root:CreateRadio("Raid", function(data) return current == data end, function(data) current = data end, "RAID")
end)
assert(type(dropdown.menuGenerator) == "function" and dropdown:IsMenuOpen() == false, 'SetupMenu must keep the generator')
-- The button is shown in its own right, so SetupMenu generated the menu
-- at once, as the client does; a click opens the menu and generates again.
assert(generated == 1 and dropdown:GetText() == "Party", 'a shown drop-down button must name the selected radio at once')
dropdown:Click()
assert(dropdown:IsMenuOpen() == true and generated == 2, 'a click must open the menu and run the generator again')
assert(#dropdown.menu.radios == 2 and dropdown.menu.radios[2].text == "Raid" and dropdown.menu.radios[2].data == "RAID",
    'the root description must keep the radios with their texts and their data')
dropdown.menu.radios[2]:Select()
assert(current == "RAID" and dropdown:GetText() == "Raid" and dropdown:IsMenuOpen() == false,
    'a selected radio must run its callback, set the text, and close the menu')
assert(dropdown.menu.radios[1].isSelected("PARTY") == false and dropdown.menu.radios[2].isSelected("RAID") == true,
    'the radios must answer whether they are selected')
dropdown:SetDefaultText("Pick one")
assert(dropdown:GetText() == "Raid", 'a selected radio wins over the default text')
-- A value that changes outside the menu reaches the button through
-- GenerateMenu, which builds the menu again and closes nothing.
current = "PARTY"
dropdown:GenerateMenu()
assert(dropdown:GetText() == "Party" and dropdown:IsMenuOpen() == false,
    'GenerateMenu must put the text on a selection that changed outside the menu')
game:RemoveTemplate("WowStyle1DropdownTemplate")
assert(pcall(CreateFrame, "DropdownButton", nil, page, "WowStyle1DropdownTemplate") == false,
    'the chain must find WowStyle1 gone when the build lacks it')
local second = CreateFrame("DropdownButton", nil, page, "WowStyle2DropdownTemplate")
assert(second.template == "WowStyle2DropdownTemplate", 'WowStyle2 must work when it is there')
game:RemoveTemplate("WowStyle2DropdownTemplate")
local bare = CreateFrame("DropdownButton", nil, page)
assert(bare.type == "DropdownButton" and bare.template == nil, 'a drop-down button without a template is still a DropdownButton')
game:RestoreTemplate("WowStyle1DropdownTemplate")
game:RestoreTemplate("WowStyle2DropdownTemplate")
print('ok - a drop-down button keeps its generator, opens a menu of radios, and shows the selected text')

-- The functions of the secret system are globals of the client, and
-- every session installs them again. A suite that takes one away in one
-- session, game:RemoveApi("issecretvalue"), gets it back in the next.
game:RemoveApi("issecretvalue")
assert(issecretvalue == nil, 'RemoveApi must take issecretvalue away')
local renewed = dofile('tests/addon.lua')()
assert(type(issecretvalue) == "function" and issecretvalue(renewed.secret:Wrap(1)) == true,
    'a new session must install the functions of the secret system again')
assert(type(hasanysecretvalues) == "function" and hasanysecretvalues(renewed.secret:Wrap(1)) == true,
    'and the rest of the secret system with them')
print('ok - a new session installs the functions of the secret system again')

-- A new session is a fresh client. The addon table and the saved table
-- of an earlier session are gone until the game hands them over again,
-- and every fake is a new one.
HealerOOM, HealerOOMDB = { stale = true }, { stale = true }
local again = dofile('tests/addon.lua')()
assert(HealerOOM == again.namespace and HealerOOM.stale == nil,
    'a new session must load the addon into a fresh namespace')
assert(HealerOOMDB == nil, 'a new session must start without a saved table')
assert(again ~= game and again.clock.now == 0 and #again.printed == 0,
    'a new session must have fresh recorders and a fresh clock')
print('ok - a new session is a fresh client')
