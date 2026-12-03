-- ResMonitor of Healer OOM: the module that raises the resurrecting
-- announcement when a resurrection cast on another player starts.
--
-- The game tells the story in two events, both for the player unit.
-- UNIT_SPELLCAST_SENT fires when the cast goes out, and it carries the
-- recipient, the cast ID, and the spell ID. UNIT_SPELLCAST_START fires
-- when the cast bar appears, with the cast ID and the spell ID. The
-- monitor records the cast when it is sent and raises the line when the
-- cast starts, when the cast ID and the spell ID are the ones it
-- recorded and not more than two seconds passed since. So the line
-- names the player the game named at cast sent, and a later change of
-- the target cannot change it. The client fires the two events moments
-- apart; the two seconds are the limit the specification sets.
--
-- The end of a cast. Five events end a cast of the player: a stop, an
-- interrupt, a failure, a quiet failure, and a success. Each one ends
-- the cast it names. No line goes out for an ended cast: an interrupted
-- resurrection sends no correction, and the next cast start sends a
-- new line, as every cast start does.
--
-- The check on a waiting line. A line that waits for its turn is
-- checked again before it goes out, as every line is. The resurrecting
-- line is still true while the cast that raised it is the cast in
-- progress. The monitor holds that cast from its start until an end
-- event names it. So a cast that ends inside the wait drops the waiting
-- line on the next tick, with the reason, and the group never reads
-- "Resurrecting" of a cast that is over. A press on another spell
-- during the cast does not end the line: the client sends that cast
-- and fails it at once, and the end event names the other cast.
--
-- The spells. A resurrection is known by its spell ID. The list holds
-- the five of the specification: Resurrection, Redemption, Ancestral
-- Spirit, Rebirth, and Revive. The names of the same five are the
-- fallback for an ID that is not on the list: when the cast starts, the
-- client names the cast in progress, UnitCastingInfo("player"), and the
-- name is compared with the five. A self-resurrect spell is not on the
-- list and has none of the names, so it never announces.
--
-- The guard. The recipient may be a value the game hides. A hidden
-- value is never compared, looked into, or branched on. The secret
-- guard of the client, issecretvalue behind a type check and a
-- protected call, says whether a value is hidden, and that is the only
-- question asked of it. What cannot be proven plain counts as hidden: a
-- missing guard, a failed call, or an answer that is not a boolean.
-- The cast ID and the spell ID go through the same guard before they
-- are compared, so a comparison never touches a hidden value.
--
-- The name for %t. A recipient the addon can read as a name is the
-- name: the recipient of the cast, as the game gave it at cast sent. A
-- recipient that is no name, hidden or not, hands the question to the
-- current target at the moment the cast starts. The name of the target
-- is used when the target is a dead player at that moment and the game
-- shows its name. Otherwise "a group member" replaces %t. So the group
-- hears of the resurrection either way, and nobody is named on a
-- guess. The three questions to the game go through type checks and
-- protected calls, and the name of the target goes through the guard,
-- because the client can hide the name of a unit.
--
-- %t is replaced by the name, at every occurrence, in the resurrecting
-- message only. This module is the one place that does it.

local _, ns = ...

-- Calls a game function through a type check and a protected call, and
-- answers its first value, or nil when the function is absent, when it
-- raises, or when it answers nothing.
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return value
end

-- Whether the guard says a value is hidden. This is the one place a
-- value the game may hide is examined, and it examines nothing but the
-- answer of the guard.
local function hidden(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, answer = pcall(issecretvalue, value)
    if not ok or type(answer) ~= "boolean" then return true end
    return answer
end

-- The value itself when the guard says it is plain, and nil otherwise.
local function plain(value)
    if hidden(value) then return nil end
    return value
end

-- The cast the player sent and that did not start yet: the recipient,
-- the cast ID, the spell ID, and the moment the cast was sent. The
-- recipient is kept as the game gave it, hidden or not, because a
-- secret may be stored; nothing asks a question of it before the cast
-- starts.
local record = nil

-- The cast in progress: the plain cast ID of the last cast that started
-- for the player, from its start until an end event names it. It is nil
-- when no cast is proven to be in progress.
local inProgress = nil

-- The time between the cast sent and the cast start, in seconds.
local WINDOW = 2.0

-- The resurrection spells, by spell ID: Resurrection, Redemption,
-- Ancestral Spirit, Rebirth, and Revive. The self-resurrect spells are
-- not among them, so a self-resurrect never announces.
local SPELLS = {
    [2006] = true,
    [7328] = true,
    [2008] = true,
    [20484] = true,
    [50769] = true,
}

-- The same five spells by name, for an ID that is not on the list.
local NAMES = {
    Resurrection = true,
    Redemption = true,
    ["Ancestral Spirit"] = true,
    Rebirth = true,
    Revive = true,
}

-- Whether the spell of a cast is a resurrection: by its ID when the ID
-- is on the list, and otherwise by the name the client gives the cast in
-- progress at this moment, UnitCastingInfo("player"). The name goes
-- through the guard, and a hidden name is no name: it is never compared.
local function isResurrection(spellID)
    if SPELLS[spellID] == true then return true end
    local name = ask(UnitCastingInfo, "player")
    if hidden(name) then return false end
    return type(name) == "string" and NAMES[name] == true
end

-- A plain text: the value itself when the guard says it is plain and it
-- is a string with text in it, and nil otherwise.
local function plainText(value)
    if hidden(value) then return nil end
    if type(value) ~= "string" or value == "" then return nil end
    return value
end

-- The name of the current target when the target is a dead player and
-- the game shows its name, and nil otherwise. Each question goes to the
-- game through a type check and a protected call, and the name goes
-- through the guard.
local function targetName()
    if ask(UnitIsPlayer, "target") ~= true then return nil end
    if ask(UnitIsDeadOrGhost, "target") ~= true then return nil end
    return plainText(ask(UnitName, "target"))
end

-- Raises the line with the name in place of %t. The request carries the
-- check of a waiting line: the line is still true while the cast that
-- raised it is the cast in progress, and the check answers false with
-- the reason once an end event ended that cast.
local function raise(recipient, castID)
    local name = plainText(recipient)
    if name == nil then name = targetName() or "a group member" end
    local text = ns.GetSetting("resurrectMessage"):gsub("%%t", function() return name end)
    ns.Announcer.Request("RESURRECT", text, function()
        if inProgress == castID then return true end
        return false, "the cast has ended"
    end)
end

-- The player sent a cast. The record is the cast of the moment: a cast
-- sent always replaces the one before, and a cast whose ID or spell ID
-- is not plain leaves no record, because nothing could match it later.
local function onCastSent(recipient, castID, spellID)
    record = nil
    local id, spell = plain(castID), plain(spellID)
    if type(id) ~= "string" or type(spell) ~= "number" then return end
    record = { recipient = recipient, castID = id, spellID = spell, at = GetTime() }
end

-- The player started a cast. The record has served its purpose: no
-- other start belongs to the cast it kept. The cast in progress is the
-- cast that started now, and the line goes out when the cast is the one
-- that was sent.
local function onCastStarted(castID, spellID)
    local sent = record
    record = nil
    inProgress = plain(castID)
    if sent == nil then return end
    if GetTime() - sent.at > WINDOW then return end
    if inProgress ~= sent.castID or plain(spellID) ~= sent.spellID then return end
    if not isResurrection(sent.spellID) then return end
    raise(sent.recipient, sent.castID)
end

-- Whether an end event ends a held cast: it names the cast, or its cast
-- ID is hidden, and then the monitor cannot tell which cast ended.
local function ends(heldID, id)
    return id == nil or heldID == nil or heldID == id
end

-- A cast of the player ended, however it ended. The event ends the cast
-- it names, so it takes the record of a cast that was sent and the
-- cast in progress when the cast ID is theirs. A hidden cast ID ends
-- both, because a line is kept only while its cast is proven to be in
-- progress. Nothing goes out.
local function onCastEnded(castID)
    local id = plain(castID)
    if record and ends(record.castID, id) then record = nil end
    if ends(inProgress, id) then inProgress = nil end
end

-- The events that end a cast. Each one ends the cast it names, so a
-- cast that ended leaves nothing that a later start could match, and
-- the waiting line of that cast is dropped. No line goes out for an
-- ended cast: an interrupted resurrection sends no correction.
local ENDS_CAST = {
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_FAILED_QUIET = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
}

-- Some events do not exist on a given build of the client, so every
-- registration goes through a protected call. The cast events are unit
-- events, and the frame registers for the player unit only: the cast of
-- another unit never reaches the monitor.
local CAST_EVENTS = { "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START" }
for event in pairs(ENDS_CAST) do CAST_EVENTS[#CAST_EVENTS + 1] = event end
local events = CreateFrame("Frame")
for _, event in ipairs(CAST_EVENTS) do
    pcall(events.RegisterUnitEvent, events, event, "player")
end
events:SetScript("OnEvent", function(_, event, unit, first, second, third)
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SENT" then
        onCastSent(first, second, third)
    elseif event == "UNIT_SPELLCAST_START" then
        onCastStarted(first, second)
    elseif ENDS_CAST[event] then
        onCastEnded(first)
    end
end)
