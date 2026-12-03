-- ManaReader of Healer OOM: the module that answers yes-or-no questions
-- about the player's mana without reading a secret number.
--
-- On the Forever client the mana of the player comes back from the game
-- as a secret value, even out of combat. Addon code may store a secret,
-- pass it on, and put it into text. It may not do arithmetic on it,
-- compare it, or branch on it. So the reader never asks "how much mana":
-- it asks the game yes-or-no questions, the predicates, and the rest of
-- the addon works with the answers:
--
--   AtLeast(percent)   is the mana at or above percent percent? The
--                      percent is the floor of 100 times the mana over
--                      the maximum mana.
--   AboveZero()        is the mana above zero?
--
-- Each predicate answers true, false, or nil when the reader has no
-- answer. A nil is never a false: the addon never guesses.
--
-- The strategies. A strategy is one way to find an answer. The reader
-- keeps them in one ordered list, and the first that is available is the
-- one at work. Every strategy has the same shape: a name, whether it is
-- available, the answers to the three questions, and what it reports
-- about itself. So a new strategy is one entry in the list, at its
-- place in the preference:
--
--   A  the plain numbers. UnitPower("player", 0) and
--      UnitPowerMax("player", 0) are used when both pass the secret
--      guard, and the predicates are plain arithmetic. This is the
--      strategy of a realm that shows the numbers.
--   B  the curve probe. The game compares the mana with a step curve,
--      and the addon reads the answer through the layout of a
--      protected tooltip frame. The design is at the strategy.
--   C  the failed cast. The game says "out of mana" when a cast fails
--      for mana. C answers the out-of-mana question from that, and
--      nothing else.
--
-- The preference is A, then B, then C. The list is STRATEGIES below. A
-- new strategy is one more table of the same shape, at its place.
--
-- The guard. Every value the game may hide goes through the secret guard
-- before any arithmetic: issecretvalue, behind a type check and a
-- protected call. A value is used only when the guard says it is plain.
-- A missing guard, a failed call, or an answer that is not a boolean
-- counts as hidden. Strategy C touches nothing the game may hide: the
-- type and the text of the message, the name that GetGameMessageInfo
-- gives, the two globals, and the answer of the combat question. So C
-- keeps its type checks and its protected calls, and needs no guard. On
-- a client without the guard, strategy A and strategy B are out, because
-- neither can prove a number plain, and strategy C is at work. Every
-- game function is reached through a type check and a protected call, so
-- a build without it costs that answer and nothing else.
--
-- The self-test. The reader walks the list and picks the first strategy
-- that is available. It does so on PLAYER_LOGIN and again when the
-- player leaves combat, PLAYER_REGEN_ENABLED, because a patch or a realm
-- rule can change what the game hides. It does so on request as well:
-- the probe command calls SelfTest(). The status block and the probe
-- command read what the reader found: the strategy at work, whether it
-- is verified, and a state line.
--
-- The exact percent. The status block shows the exact percent of the
-- mana. It is a binary search over the "at or above" predicate, at most
-- seven questions for the whole range from 0 to 100. It costs reads, so
-- it runs only while the options page is shown: the page turns a switch
-- on and off, and the reader runs one search per poll while the switch
-- is on. That is two per second, under the four the specification
-- allows.
--
-- Context asks this module for gate 9: whether the reader has an answer
-- for a mana line.

local _, ns = ...

local Reader = {}
ns.ManaReader = Reader

-- Calls a game function through a type check and a protected call, and
-- answers its first value, or nil when the function is absent, when it
-- raises, or when it answers nothing.
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return value
end

-- The secret guard of the client: the function itself, or nil on a
-- client that has none.
local function guard()
    if type(issecretvalue) ~= "function" then return nil end
    return issecretvalue
end

-- Whether the guard says a value is hidden. What cannot be proven plain
-- counts as hidden: a missing guard, a failed call, or an answer that is
-- not a boolean. This is the one place a value the game may hide is
-- examined, and it examines nothing but the answer of the guard.
local function hidden(value)
    local check = guard()
    if check == nil then return true end
    local ok, answer = pcall(check, value)
    if not ok or type(answer) ~= "boolean" then return true end
    return answer
end

-- A plain number: the value itself when the guard says it is plain and
-- it is a number that is not NaN, and nil with the reason otherwise.
-- Strategy A asks only for the number. Strategy B keeps the reason for
-- its report.
local function plainNumber(value)
    if hidden(value) then return nil, "hidden" end
    if type(value) ~= "number" or value ~= value then return nil, "not a number" end
    return value
end

-- The strategy at work, chosen by the self-test; whether the self-test
-- ran; and what it found wrong with each strategy it passed over, for a
-- report with facts.
local current = nil
local tested = false
local failures = {}

-- Strategy A, the plain numbers. Both numbers go through the guard on
-- every read, so a value that turns secret costs the answer and raises
-- nothing.
local strategyA = {
    name = "A",
}

-- The two numbers of the moment, or nil when either is hidden, absent,
-- or unusable. A maximum that is not above zero cannot make a percent.
function strategyA.numbers()
    local mana = plainNumber(ask(UnitPower, "player", 0))
    local maximum = plainNumber(ask(UnitPowerMax, "player", 0))
    if mana == nil or maximum == nil then return nil end
    if maximum <= 0 then return nil end
    return mana, maximum
end

function strategyA.available()
    return strategyA.numbers() ~= nil
end

-- "At or above n percent" is "100 times the mana is at or above n times
-- the maximum". The percent is a floor, so a mana just below n percent
-- is below it here too. The product form keeps whole numbers whole.
function strategyA.atLeast(percent)
    local mana, maximum = strategyA.numbers()
    if mana == nil then return nil end
    return mana * 100 >= percent * maximum
end

function strategyA.aboveZero()
    local mana = strategyA.numbers()
    if mana == nil then return nil end
    return mana > 0
end

-- Strategy A hears no failed cast.
function strategyA.failedCast()
    return false
end

function strategyA.verified()
    return true
end

function strategyA.state()
    return "strategy A: the game shows the mana numbers"
end

-- What keeps strategy A from working, in a few words, for the report.
-- A client without the function is not a client that hides the mana.
function strategyA.why()
    if guard() == nil then return "the client has no secret guard" end
    if type(UnitPower) ~= "function" then return "the client has no UnitPower" end
    if type(UnitPowerMax) ~= "function" then return "the client has no UnitPowerMax" end
    local mana = plainNumber(ask(UnitPower, "player", 0))
    local maximum = plainNumber(ask(UnitPowerMax, "player", 0))
    if mana == nil then return "the mana is hidden" end
    if maximum == nil then return "the maximum mana is hidden" end
    return "the maximum mana is not above zero"
end

-- Strategy B, the curve probe.
--
-- The question goes to the game, and the answer comes back through
-- the layout of a frame. Addon code never sees a number of the mana.
--
-- The curve. One step curve per predicate, made once and kept. The
-- curve takes the mana as a fraction of the bar, from 0 to 1, and
-- answers NO_VALUE below a point of the bar and YES_VALUE from that
-- point on: the step point is the threshold, with YES_VALUE on its
-- right, so a mana of exactly the threshold answers yes. The curve of
-- "above zero" has its point far below one point of mana.
-- UnitPowerPercent evaluates the curve with the mana, and the result
-- is a secret number that the game computed. A curve is checked when
-- it is made, with plain numbers just below, at, and just above its
-- point, because the client may step somewhere else.
--
-- What is written. The answer frame is a protected tooltip, shown at
-- alpha 0. Its font string takes the secret through
-- SetFormattedText("%d", result): the game formats the number, and
-- the addon only passes it on. NO_VALUE has one digit, the MARKER has
-- four, and YES_VALUE has seven, so the three texts have widths of
-- their own. The right padding carries the phase bit: PADDING plus
-- PHASE_STEP for the phase one.
--
-- What is read back. The width of the answer frame, a plain number:
-- the text plus the padding. Calibration measured that width for each
-- text in each phase with plain numbers, six widths in all. A width
-- decodes to the one text whose calibrated width is within TOLERANCE,
-- and to nothing when two texts are that near or none is.
--
-- The phase bit. Every probe flips the phase. A frame that did not
-- take the write still shows the other phase. Its width is near no
-- width of the current phase, because calibration requires the six
-- widths to differ pairwise by more than the tolerance. So a stale
-- frame cannot answer.
--
-- The marker. Before the secret is written, the frame is set to the
-- marker with the phase of the probe, and the width of the marker must
-- come back. So the frame holds a text that is no answer, and the
-- channel answers as it did at the calibration. A secret write that
-- does not take, with or without an error, leaves the marker where it
-- is, and the width decodes to the marker: the reading is unverified
-- and the predicate answers nothing. The text the frame held before
-- can never be read as the answer of this probe.
--
-- The echo frame. A second protected tooltip acknowledges each probe.
-- After the reading is decoded, the decoded answer goes back into the
-- echo frame as a plain number, with the same phase, and the width of
-- the echo frame must be the width the calibration measured for that
-- answer in that phase. So the layout still maps the decoded answer
-- to the width the decode assumed. A mismatch, or a width that cannot
-- be read, marks the reading unverified: the predicate answers nothing,
-- and the state line says that the last reading is not verified, until
-- a probe is acknowledged again. The echo frame holds a stale text
-- only with the other phase, so a stale echo never matches.
--
-- Calibration. Out of combat, with plain numbers. The maximum mana
-- must be a plain number above zero, because the game makes the
-- fraction from it. On each frame the widths must be plain numbers
-- above zero that differ pairwise by more than the tolerance: six on
-- the answer frame and four on the echo frame. The reader then probes
-- once with the curve in the middle of the range, and the reading must
-- come back. A failure at any step marks B unavailable for this test,
-- with the reason, and the reader falls back to the next strategy. The
-- next test, after combat or on request, tries again: a calibration
-- made before combat is kept in combat.
local NO_VALUE = 1
local MARKER = 1111
local YES_VALUE = 1111111
local PADDING = 12
local PHASE_STEP = 150
local TOLERANCE = 0.5
local ANY_MANA = 0.000000001     -- a billionth of the bar, below one point of any pool of mana
local CHECK_PERCENT = 50         -- the curve the self-test probes with
local ANSWER_FRAME = "HealerOOMManaAnswer"
local ECHO_FRAME = "HealerOOMManaEcho"

-- The texts of the frames, with their values. The answer frame takes
-- all three. The echo frame takes the two answers.
local CODES = { "marker", "no", "yes" }
local ECHO_CODES = { "no", "yes" }
local VALUES = { marker = MARKER, no = NO_VALUE, yes = YES_VALUE }

local strategyB = {
    name = "B",
    reason = nil,        -- what kept B from working at its last test
    widths = nil,        -- the calibrated widths of the two frames, one row per phase each
    curves = {},         -- one step curve per point of the bar, or the reason of one that failed
    answer = nil,        -- the answer frame: its frame and its font string
    echo = nil,          -- the echo frame: its frame and its font string
    phase = 1,           -- the phase of the last probe
    proved = false,      -- the last probe came back, decoded, and was acknowledged
    lastReading = nil,   -- the last probe: its answer, whether it is verified, the reason, and the time
}

-- Whether the player is in combat. An answer that is not true is not
-- combat: an absent function, a raise, or another value.
local function inCombat()
    return ask(InCombatLockdown) == true
end

-- The width of a frame, a plain number above zero, or nil with the
-- reason when it is unreadable: the frame is not shown, the game answers
-- nothing, the width is hidden, it is not a number, or it is not above
-- zero. This is the one read of the probe, and the guard stands in it.
local function widthOf(frame)
    if ask(frame.IsShown, frame) ~= true then return nil, "the frame is not shown" end
    local answered = ask(frame.GetWidth, frame)
    if answered == nil then return nil, "the game answers no width" end
    local width, trouble = plainNumber(answered)
    if width == nil then return nil, "the width is " .. trouble end
    if width <= 0 then return nil, "the width is not above zero" end
    return width
end

-- Writes a value, secret or plain, as the text of a probe frame, with
-- the padding of a phase, and answers the width of the frame, or nil
-- with the reason when the width is unreadable.
local function write(probeFrame, value, phase)
    local frame, text = probeFrame.frame, probeFrame.text
    pcall(frame.SetPadding, frame, PADDING + phase * PHASE_STEP, 0, 0, 0)
    pcall(text.SetFormattedText, text, "%d", value)
    return widthOf(frame)
end

-- Decodes the width of the answer frame against the calibrated widths
-- of its phase: the one text whose width is within the tolerance, or
-- nil when two texts are that near or none is.
local function decode(width, row)
    local found = nil
    for _, code in ipairs(CODES) do
        if math.abs(width - row[code]) <= TOLERANCE then
            if found ~= nil then return nil end
            found = code
        end
    end
    return found
end

-- Whether a curve steps where it should, on plain numbers: NO_VALUE
-- just below its point, YES_VALUE at the point and just above it.
local function stepsAt(curve, at)
    local below = plainNumber(ask(curve.Evaluate, curve, at - at / 1000))
    local atPoint = plainNumber(ask(curve.Evaluate, curve, at))
    local above = plainNumber(ask(curve.Evaluate, curve, at + at / 1000))
    return below == NO_VALUE and atPoint == YES_VALUE and above == YES_VALUE
end

-- Makes one step curve: NO_VALUE from the start of the bar up to a
-- point, YES_VALUE from that point on. Answers the curve, or nil and
-- the reason. The curve keeps no secret: its points are plain, and
-- the game evaluates it on the secret mana inside UnitPowerPercent.
-- Every API is reached through a type check and a protected call, and
-- the curve is checked on plain numbers before it is used.
local function stepCurve(at)
    if type(C_CurveUtil) ~= "table" or type(C_CurveUtil.CreateCurve) ~= "function" then
        return nil, "the client has no C_CurveUtil"
    end
    if type(Enum) ~= "table" or type(Enum.LuaCurveType) ~= "table" then
        return nil, "the client has no curve types"
    end
    local ok, curve = pcall(C_CurveUtil.CreateCurve)
    if not ok or curve == nil then
        return nil, "the client makes no curve"
    end
    if not pcall(curve.SetType, curve, Enum.LuaCurveType.Step) then
        return nil, "the client makes no step curve"
    end
    if not pcall(curve.AddPoint, curve, 0, NO_VALUE) or not pcall(curve.AddPoint, curve, at, YES_VALUE) then
        return nil, "the curve takes no points"
    end
    if not stepsAt(curve, at) then
        return nil, "the curve does not step where it should"
    end
    return curve
end

-- The step curve of a point of the bar, made on the first ask and kept:
-- one curve per predicate. A curve that failed is not made again: its
-- reason is kept in its place and comes back with every ask for it.
local function curveAt(at)
    local curve = strategyB.curves[at]
    if curve == nil then
        local reason
        curve, reason = stepCurve(at)
        strategyB.curves[at] = curve or reason
        if curve == nil then return nil, reason end
    end
    if type(curve) == "string" then return nil, curve end
    return curve
end

-- Makes a probe frame: a protected tooltip with one font string, shown
-- at alpha 0 and anchored off the screen, so that it takes no mouse.
-- Answers the frame and its font string, or nil when the client cannot
-- make one that is protected. The calls after the creation are out of
-- combat: a calibration makes the frames, never a probe.
local function makeFrame(name)
    if type(CreateFrame) ~= "function" then return nil end
    if type(UIParent) ~= "table" and type(UIParent) ~= "userdata" then return nil end
    local ok, frame = pcall(CreateFrame, "GameTooltip", name, UIParent, "SecureFrameTemplate")
    if not ok or frame == nil then return nil end
    if ask(frame.IsProtected, frame) ~= true then return nil end
    local made, text = pcall(frame.CreateFontString, frame, nil, "OVERLAY", "GameTooltipText")
    if not made or text == nil then return nil end
    pcall(frame.AddFontStrings, frame, text, nil)
    pcall(frame.ClearAllPoints, frame)
    pcall(frame.SetPoint, frame, "TOPLEFT", UIParent, "TOPLEFT", -200, 200)
    pcall(frame.SetAlpha, frame, 0)
    pcall(frame.Show, frame)
    return { frame = frame, text = text }
end

-- Measures the widths of a probe frame for its texts, in each phase,
-- and checks that they can be told apart. Answers one row of widths per
-- phase, or nil and the reason.
local function measure(probeFrame, codes)
    local rows, every = {}, {}
    for phase = 0, 1 do
        local row, trouble = {}, nil
        for _, code in ipairs(codes) do
            local width, why = write(probeFrame, VALUES[code], phase)
            row[code], trouble = width, why
            if width == nil then break end
        end
        if trouble ~= nil then return nil, "a width cannot be read: " .. trouble end
        rows[phase + 1] = row
        for _, code in ipairs(codes) do every[#every + 1] = row[code] end
    end
    for first = 1, #every do
        for second = first + 1, #every do
            if math.abs(every[first] - every[second]) <= TOLERANCE then
                return nil, "the widths cannot be told apart"
            end
        end
    end
    return rows
end

-- Calibration: out of combat, with plain numbers. Makes the two frames
-- once, shows them at alpha 0 again, and measures the texts on each.
-- Answers true, or false with the reason. A calibration starts over: a
-- probe must prove B again.
local function calibrate()
    strategyB.widths = nil
    strategyB.proved = false
    if strategyB.answer == nil then strategyB.answer = makeFrame(ANSWER_FRAME) end
    if strategyB.echo == nil then strategyB.echo = makeFrame(ECHO_FRAME) end
    if strategyB.answer == nil or strategyB.echo == nil then
        strategyB.reason = "the client makes no protected tooltip"
        return false
    end
    local frames = { strategyB.answer, strategyB.echo }
    for _, probeFrame in ipairs(frames) do
        pcall(probeFrame.frame.SetAlpha, probeFrame.frame, 0)
        pcall(probeFrame.frame.Show, probeFrame.frame)
    end
    local answer, trouble = measure(strategyB.answer, CODES)
    if answer == nil then
        strategyB.reason = trouble
        return false
    end
    local echo
    echo, trouble = measure(strategyB.echo, ECHO_CODES)
    if echo == nil then
        strategyB.reason = trouble
        return false
    end
    strategyB.widths = { answer = answer, echo = echo }
    return true
end

-- Ends a probe with its answer and, when the reading is unverified, the
-- reason. The reading is kept for the report, and B is verified by a
-- probe that came back and by nothing else.
local function finish(answer, reason)
    strategyB.lastReading = { answer = answer, verified = reason == nil, reason = reason, at = GetTime() }
    strategyB.proved = reason == nil
    return answer
end

-- One probe, in three steps. First the marker: the answer frame is set
-- to the marker with the next phase, and its width must be the
-- calibrated width of the marker. Then the secret: the curve evaluates
-- on the mana, the result goes to the frame, and the width is decoded.
-- The marker again means that the write did not take. Then the echo:
-- the decoded answer goes back into the echo frame, and its width must
-- be the calibrated one. Answers true, false, or nil when the reading
-- is unverified, with the reason in the last reading.
local function probe(curve)
    if strategyB.answer == nil or strategyB.echo == nil or strategyB.widths == nil then
        return finish(nil, "the curve probe is not calibrated")
    end
    local phase = 1 - strategyB.phase
    strategyB.phase = phase
    local row, echoRow = strategyB.widths.answer[phase + 1], strategyB.widths.echo[phase + 1]
    local marker, trouble = write(strategyB.answer, MARKER, phase)
    if marker == nil then return finish(nil, "the answer frame: " .. trouble) end
    if math.abs(marker - row.marker) > TOLERANCE then
        return finish(nil, "the answer frame does not show the marker")
    end
    local result = ask(UnitPowerPercent, "player", 0, false, curve)
    if type(result) ~= "number" then return finish(nil, "the game answers no percent") end
    local width
    width, trouble = write(strategyB.answer, result, phase)
    if width == nil then return finish(nil, "the answer frame: " .. trouble) end
    local code = decode(width, row)
    if code == "marker" then
        return finish(nil, "the answer frame kept the marker: the write did not take")
    end
    if code == nil then
        return finish(nil, "the answer frame answers a width near none of its calibrated widths")
    end
    local echoed
    echoed, trouble = write(strategyB.echo, VALUES[code], phase)
    if echoed == nil then return finish(nil, "the echo frame: " .. trouble) end
    if math.abs(echoed - echoRow[code]) > TOLERANCE then
        return finish(nil, "the echo frame does not answer the width of " .. code)
    end
    return finish(code == "yes", nil)
end

-- Tests strategy B: the guard, the maximum mana, the calibration out of
-- combat, and one probe with the curve in the middle of the range. The
-- reason says what kept B from working.
local function testB()
    strategyB.reason = nil
    if guard() == nil then
        strategyB.reason = "the client has no secret guard"
        return
    end
    local maximum = plainNumber(ask(UnitPowerMax, "player", 0))
    if maximum == nil then
        strategyB.reason = "the maximum mana is hidden"
        return
    end
    if maximum <= 0 then
        strategyB.reason = "the maximum mana is not above zero"
        return
    end
    -- Nothing is calibrated in combat. A calibration made before
    -- combat is kept.
    if inCombat() then
        if strategyB.widths == nil then
            strategyB.reason = "the calibration waits for the end of combat"
            return
        end
    elseif not calibrate() then
        return
    end
    local curve, trouble = curveAt(CHECK_PERCENT / 100)
    if curve == nil then
        strategyB.reason = trouble
        return
    end
    if probe(curve) == nil then
        strategyB.reason = "a probe does not come back: " .. strategyB.lastReading.reason
        return
    end
end

function strategyB.available()
    testB()
    return strategyB.reason == nil
end

-- "At or above n percent" asks the curve of n. A whole number from 1
-- to 100 has a curve. Zero is under every mana and no mana is over the
-- whole bar, so those two need no curve, as under strategy A. A percent
-- that is not a whole number has no curve and no answer.
function strategyB.atLeast(percent)
    if type(percent) ~= "number" or percent ~= math.floor(percent) then
        return nil
    end
    if percent <= 0 then return true end
    if percent > 100 then return false end
    local curve, trouble = curveAt(percent / 100)
    if curve == nil then return finish(nil, trouble) end
    return probe(curve)
end

function strategyB.aboveZero()
    local curve, trouble = curveAt(ANY_MANA)
    if curve == nil then return finish(nil, trouble) end
    return probe(curve)
end

-- Strategy B hears no failed cast.
function strategyB.failedCast()
    return false
end

-- Strategy B is verified by its last probe: the self-test runs one, so
-- B is at work only when a probe came back, and a probe that did not
-- come back leaves the state line saying so.
function strategyB.verified()
    return strategyB.proved
end

function strategyB.state()
    if strategyB.proved then return "strategy B: the curve probe is verified" end
    return "strategy B: the curve probe is at work, but its last reading is not verified"
end

-- The calibrated widths as data for the report: one row per frame and
-- per phase, the answer frame first, with a width by the name of each
-- text. Nil without a calibration. The status block and the probe
-- command print them.
function strategyB.calibration()
    local widths = strategyB.widths
    if widths == nil then return nil end
    local rows = {}
    for phase = 0, 1 do
        local row = widths.answer[phase + 1]
        rows[#rows + 1] = { frame = "answer", phase = phase, marker = row.marker, no = row.no, yes = row.yes }
    end
    for phase = 0, 1 do
        local row = widths.echo[phase + 1]
        rows[#rows + 1] = { frame = "echo", phase = phase, no = row.no, yes = row.yes }
    end
    return rows
end

-- The last reading of a probe: the answer, whether it is verified, the
-- reason when it is not, and the time of the probe.
function strategyB.reading()
    return strategyB.lastReading
end

function strategyB.why()
    return strategyB.reason or "the curve probe does not work"
end

-- Strategy C, the failed cast. The game fires UI_ERROR_MESSAGE when a
-- cast fails, with the type of the error and the text of the message.
-- A cast that fails for mana is the one sign of "out of mana" a client
-- gives without showing a number. The reader hears it only while
-- strategy C is at work, only in combat, and at most once in sixty
-- seconds. The combat question is asked at the moment of the message,
-- as the specification decides, so no extra event is needed. One heard
-- cast is one answer, and the monitor takes it: TakeFailedCast() answers
-- true once per heard cast.
--
-- Strategy C answers the out-of-mana question and nothing else. It
-- cannot see the mana, so it cannot check the zero-mana rule either:
-- a talent change that sets the mana to zero, followed by a failed
-- cast, would send the line. That is accepted and documented; the
-- sixty-second cap bounds it, and the state line says it.
local SIXTY_SECONDS = 60.0

local strategyC = {
    name = "C",
    fresh = false,        -- a heard cast that nobody took yet
    lastAnswerAt = nil,   -- the time of the last heard cast
    heard = false,        -- a cast was heard this session
}

-- Whether an error message says that a cast failed for mana. Three ways,
-- in this order, and each is the fallback for the one before it: the
-- name that GetGameMessageInfo gives the type, the global text, and the
-- global number. A name that names another error ends the question: the
-- fallbacks are for a client that cannot answer, not for a second
-- opinion. The number of a type moves between patches, so the reader
-- reads the global and holds no number of its own. Nothing here can be
-- hidden, so every value keeps its type check and needs no guard.
local OUT_OF_MANA = "ERR_OUT_OF_MANA"

local function isOutOfMana(errorType, message)
    if type(GetGameMessageInfo) == "function" and type(errorType) == "number" then
        local name = ask(GetGameMessageInfo, errorType)
        if type(name) == "string" then
            return name == OUT_OF_MANA
        end
    end
    if type(ERR_OUT_OF_MANA) == "string" and type(message) == "string" then
        return message == ERR_OUT_OF_MANA
    end
    if type(LE_GAME_ERR_OUT_OF_MANA) == "number" and type(errorType) == "number" then
        return errorType == LE_GAME_ERR_OUT_OF_MANA
    end
    return false
end

-- The first of the three ways to know the error that this client has,
-- or nil when it has none.
local function wayToKnow()
    if type(GetGameMessageInfo) == "function" then return "GetGameMessageInfo" end
    if type(ERR_OUT_OF_MANA) == "string" then return "ERR_OUT_OF_MANA" end
    if type(LE_GAME_ERR_OUT_OF_MANA) == "number" then return "LE_GAME_ERR_OUT_OF_MANA" end
    return nil
end

-- Strategy C needs the combat question and one way to know the error.
-- It touches nothing the game may hide, so it needs no guard: on a
-- client without the guard, strategy A is out and strategy C is at work.
function strategyC.available()
    if type(ask(InCombatLockdown)) ~= "boolean" then return false end
    return wayToKnow() ~= nil
end

-- The message of the moment. The combat question is asked here and
-- nowhere else, because only this moment matters. An answer that is
-- not true is not combat: an absent function, a raise, or another value.
local function hearCast(errorType, message)
    if current ~= strategyC then return end
    if ask(InCombatLockdown) ~= true then return end
    if not isOutOfMana(errorType, message) then return end
    local now = GetTime()
    if strategyC.lastAnswerAt ~= nil and now - strategyC.lastAnswerAt < SIXTY_SECONDS then return end
    strategyC.lastAnswerAt = now
    strategyC.fresh = true
    strategyC.heard = true
end

-- Strategy C answers no predicate.
function strategyC.atLeast()
    return nil
end

function strategyC.aboveZero()
    return nil
end

-- The answer of one heard cast, taken by the first caller.
function strategyC.failedCast()
    local answer = strategyC.fresh
    strategyC.fresh = false
    return answer
end

-- Strategy C is verified by a heard cast and by nothing else.
function strategyC.verified()
    return strategyC.heard
end

function strategyC.state()
    return "strategy C: failed casts only; the zero-mana rule does not apply"
end

-- What keeps strategy C from working, in a few words, for the report.
function strategyC.why()
    if type(InCombatLockdown) ~= "function" then return "the client has no combat question" end
    if type(ask(InCombatLockdown)) ~= "boolean" then return "the game does not say whether you are in combat" end
    return "the client has no way to name the error"
end

-- The strategies in the order of the preference: A, then B, then C.
local STRATEGIES = {
    strategyA,
    strategyB,
    strategyC,
}

-- The self-test: the first available strategy is the one at work. The
-- reader runs it at login, when the player leaves combat, and on
-- request: the probe command calls this function.
function Reader.SelfTest()
    tested = true
    current = nil
    failures = {}
    for _, strategy in ipairs(STRATEGIES) do
        if strategy.available() then
            current = strategy
            return
        end
        failures[#failures + 1] = strategy.name .. ": " .. strategy.why()
    end
end

-- What the reader found, for the status block and the probe command:
-- the strategy at work, whether it is verified, and a state line. With
-- no strategy, the line says that the mana cannot be read, and detail
-- says what was wrong with each one. Strategy B adds its two facts:
-- the calibration, the plain widths it measured, one row per frame and
-- per phase, and its last reading. The other strategies have neither.
function Reader.Status()
    local report = { strategy = nil, verified = false, state = nil, detail = nil, calibration = nil, reading = nil }
    if not tested then
        report.state = "the mana reader has not tested itself yet"
        return report
    end
    if current == nil then
        report.state = "no strategy works: the mana cannot be read"
        report.detail = table.concat(failures, "; ")
        return report
    end
    report.strategy = current.name
    report.verified = current.verified()
    report.state = current.state()
    if current == strategyB then
        report.calibration = strategyB.calibration()
        report.reading = strategyB.reading()
    end
    return report
end

-- Gate 9 for one announcement kind: does the reader have an answer for
-- that line? A line that is not a mana line needs no answer. Strategy C
-- answers the out-of-mana line only.
function Reader.HasAnswer(kind)
    if kind ~= "LOW_MANA" and kind ~= "OUT_OF_MANA" then return true end
    if not tested then return false, "the mana reader has not tested itself yet" end
    if current == nil then return false, "the mana cannot be read: no strategy works" end
    if kind == "LOW_MANA" and current == strategyC then
        return false, "strategy C sees failed casts only: the low mana line has no answer"
    end
    return true
end

-- The predicates, answered by the strategy at work, or nil.
function Reader.AtLeast(percent)
    if current == nil then return nil end
    return current.atLeast(percent)
end

function Reader.AboveZero()
    if current == nil then return nil end
    return current.aboveZero()
end

-- The answer of a heard failed cast: true once per cast that strategy C
-- heard, and false from every other strategy. The monitor asks on every
-- poll, so the answer reaches it on the poll after the cast.
function Reader.TakeFailedCast()
    if current == nil then return false end
    return current.failedCast() == true
end

-- The exact percent. The options page turns the switch on when it is
-- shown and off when it is hidden. While the switch is on, the reader
-- runs one search per poll and keeps the answer; while it is off,
-- nothing is searched and there is no answer.
local pageShown = false
local percent = nil

-- One binary search over the "at or above" predicate: the largest whole
-- percent the mana still reaches. The range from 0 to 100 takes six or
-- seven questions. A predicate without an answer ends the search
-- without one.
local function search()
    local low, high = 0, 100
    while low < high do
        local middle = math.ceil((low + high) / 2)
        local answer = Reader.AtLeast(middle)
        if answer == true then
            low = middle
        elseif answer == false then
            high = middle - 1
        else
            return nil
        end
    end
    return low
end

-- The options page calls this on show and on hide.
function Reader.SetPageShown(shown)
    pageShown = shown == true
end

-- The exact percent of the last search, or nil while the page is hidden
-- or when the strategy at work cannot answer.
function Reader.ExactPercent()
    if not pageShown then return nil end
    return percent
end

ns.OnPoll(function()
    if not pageShown then return end
    percent = search()
end)

-- The reader tests itself at login and when the player leaves combat.
-- Some events do not exist on a given build of the client, so every
-- registration goes through a protected call: without the event, the
-- reader keeps the strategy it has.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
pcall(events.RegisterEvent, events, "UI_ERROR_MESSAGE")
events:SetScript("OnEvent", function(_, event, errorType, message)
    if event == "PLAYER_LOGIN" or event == "PLAYER_REGEN_ENABLED" then
        Reader.SelfTest()
    elseif event == "UI_ERROR_MESSAGE" then
        hearCast(errorType, message)
    end
end)
