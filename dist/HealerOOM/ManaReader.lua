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
--   B  the curve probe. It comes with its own ticket and takes its
--      place here, between A and C.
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
-- counts as hidden. Every game function is reached through a type check
-- and a protected call, so a build without it costs that answer and
-- nothing else.
--
-- The self-test. The reader walks the list and picks the first strategy
-- that is available. It does so on PLAYER_LOGIN and again when the
-- player leaves combat, PLAYER_REGEN_ENABLED, because a patch or a realm
-- rule can change what the game hides. The status block and the probe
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
-- it is a number that is not NaN, and nil otherwise.
local function plainNumber(value)
    if hidden(value) then return nil end
    if type(value) ~= "number" or value ~= value then return nil end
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
-- reads the global and holds no number of its own.
local OUT_OF_MANA = "ERR_OUT_OF_MANA"

local function isOutOfMana(errorType, message)
    if hidden(errorType) then errorType = nil end
    if hidden(message) then message = nil end
    -- The two globals go through the guard as well: a type check cannot
    -- tell a hidden value from a plain one, and a comparison with a
    -- hidden value raises.
    local text, number = ERR_OUT_OF_MANA, LE_GAME_ERR_OUT_OF_MANA
    if hidden(text) then text = nil end
    if hidden(number) then number = nil end
    if type(GetGameMessageInfo) == "function" and type(errorType) == "number" then
        local name = ask(GetGameMessageInfo, errorType)
        if not hidden(name) and type(name) == "string" then
            return name == OUT_OF_MANA
        end
    end
    if type(text) == "string" and type(message) == "string" then
        return message == text
    end
    if type(number) == "number" and type(errorType) == "number" then
        return errorType == number
    end
    return false
end

-- The first of the three ways to know the error that this client has,
-- or nil when it has none. A hidden global is no way.
local function wayToKnow()
    if type(GetGameMessageInfo) == "function" then return "GetGameMessageInfo" end
    local text, number = ERR_OUT_OF_MANA, LE_GAME_ERR_OUT_OF_MANA
    if not hidden(text) and type(text) == "string" then return "ERR_OUT_OF_MANA" end
    if not hidden(number) and type(number) == "number" then return "LE_GAME_ERR_OUT_OF_MANA" end
    return nil
end

-- Strategy C needs the guard, the combat question, and one way to know
-- the error.
function strategyC.available()
    if guard() == nil then return false end
    if type(ask(InCombatLockdown)) ~= "boolean" then return false end
    return wayToKnow() ~= nil
end

-- The message of the moment. The combat question is asked here and
-- nowhere else, because only this moment matters.
local function hearCast(errorType, message)
    if current ~= strategyC then return end
    local inCombat = ask(InCombatLockdown)
    if hidden(inCombat) then return end
    if inCombat ~= true then return end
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
    if guard() == nil then return "the client has no secret guard" end
    if type(InCombatLockdown) ~= "function" then return "the client has no combat question" end
    if type(ask(InCombatLockdown)) ~= "boolean" then return "the game does not say whether you are in combat" end
    return "the client has no way to name the error"
end

-- The strategies in the order of the preference: A, then B, then C.
-- Strategy B takes its place between A and C when its ticket comes.
local STRATEGIES = {
    strategyA,
    strategyC,
}

-- The self-test: the first available strategy is the one at work.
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

-- What the reader found: the strategy at work, whether it is verified,
-- and a state line for the status block and the probe command. With no
-- strategy, the line says that the mana cannot be read, and detail says
-- what was wrong with each one.
function Reader.Status()
    if not tested then
        return { strategy = nil, verified = false, state = "the mana reader has not tested itself yet", detail = nil }
    end
    if current == nil then
        return {
            strategy = nil, verified = false,
            state = "no strategy works: the mana cannot be read",
            detail = table.concat(failures, "; "),
        }
    end
    return { strategy = current.name, verified = current.verified(), state = current.state(), detail = nil }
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
