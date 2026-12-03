-- Core of Healer OOM: the entry point of the addon. It creates the
-- namespace, keeps the constants and the defaults of the settings,
-- validates every setting through one function, loads and validates
-- the saved table when the addon loads, and owns the poll timer. Every
-- later module hangs off what Core prepares.

-- The game hands every file of one addon the addon's name as the first
-- vararg and the same private table as the second. That table is the
-- namespace. Core also exposes it under the addon's name, which is how
-- the game, the saved variable, and the slash key all spell it.
local ADDON_NAME, ns = ...
HealerOOM = ns

ns.VERSION = "0.1.0"

-- The account-wide saved table, HealerOOMDB in the manifest: the
-- settings of the addon, one set for all characters of the account.
-- These are the defaults; a missing setting starts at its default, and
-- so does a wrong one.
ns.DEFAULTS = {
    enabled = true,
    channel = "PARTY",            -- "PARTY" | "RAID" | "CUSTOM"
    customChannel = "",
    groupType = "PARTY",          -- "PARTY" | "FULL_PARTY" | "RAID"
    onlyInInstance = false,
    announceInArenas = false,
    announceLowMana = true,
    announceOutOfMana = true,
    announceDeath = true,
    announceResurrect = true,
    lowManaThreshold = 25,        -- 5 to 50, in steps of 5
    oomThreshold = 5,             -- 1 to 5
    lowManaMessage = "Healer is low mana.",
    oomMessage = "Healer is OOM.",
    deathMessage = "Healer has died.",
    resurrectMessage = "Resurrecting %t.",
}

-- The rules of the settings. A value that breaks its rule falls back to
-- the default of its setting.
ns.MESSAGE_LIMIT = 120
ns.CHANNELS = { PARTY = true, RAID = true, CUSTOM = true }
ns.GROUP_TYPES = { PARTY = true, FULL_PARTY = true, RAID = true }
ns.LOW_MANA_THRESHOLD = { min = 5, max = 50, step = 5 }
ns.OOM_THRESHOLD = { min = 1, max = 5, step = 1 }

-- The four announcements the addon can report to the group, keyed by
-- their kind. Each names its switch and its message in the saved table,
-- and whether it is a mana line. The priority is the order in which
-- waiting lines go out: death first, then out of mana, then
-- resurrecting, then low mana.
ns.ANNOUNCEMENTS = {
    DEATH = {
        kind = "DEATH", name = "death", priority = 1, mana = false,
        switch = "announceDeath", message = "deathMessage",
    },
    OUT_OF_MANA = {
        kind = "OUT_OF_MANA", name = "out of mana", priority = 2, mana = true,
        switch = "announceOutOfMana", message = "oomMessage",
    },
    RESURRECT = {
        kind = "RESURRECT", name = "resurrecting", priority = 3, mana = false,
        switch = "announceResurrect", message = "resurrectMessage",
    },
    LOW_MANA = {
        kind = "LOW_MANA", name = "low mana", priority = 4, mana = true,
        switch = "announceLowMana", message = "lowManaMessage",
    },
}
local SWITCHES = {
    enabled = true,
    onlyInInstance = true,
    announceInArenas = true,
    announceLowMana = true,
    announceOutOfMana = true,
    announceDeath = true,
    announceResurrect = true,
}
local MESSAGES = {
    lowManaMessage = true,
    oomMessage = true,
    deathMessage = true,
    resurrectMessage = true,
}

local function isSwitch(value)
    return value == true or value == false
end

local function isOneOf(value, allowed)
    return type(value) == "string" and allowed[value] == true
end

local function isWholeNumber(value)
    return type(value) == "number" and value == value and value == math.floor(value)
end

local function inRange(value, range)
    if not isWholeNumber(value) then return false end
    if value < range.min or value > range.max then return false end
    return (value - range.min) % range.step == 0
end

-- A message is one line for the chat. Line breaks come out, and the
-- line is cut at the limit. The result is empty when there is no text.
function ns.NormalizeMessage(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[\r\n]", "")
    return text:sub(1, ns.MESSAGE_LIMIT)
end

-- The value to store for a setting: the value itself when it is valid,
-- the default when it is not, and nil for a setting that does not
-- exist. One function serves the load of the saved table and every
-- setter, so the two can never drift apart.
local function cleanedSetting(key, value)
    local default = ns.DEFAULTS[key]
    if default == nil then return nil end
    if SWITCHES[key] then
        if isSwitch(value) then return value end
    elseif key == "channel" then
        if isOneOf(value, ns.CHANNELS) then return value end
    elseif key == "groupType" then
        if isOneOf(value, ns.GROUP_TYPES) then return value end
    elseif key == "customChannel" then
        if type(value) == "string" then return value end
    elseif key == "lowManaThreshold" then
        if inRange(value, ns.LOW_MANA_THRESHOLD) then return value end
    elseif key == "oomThreshold" then
        if inRange(value, ns.OOM_THRESHOLD) then return value end
    elseif MESSAGES[key] then
        local text = ns.NormalizeMessage(value)
        if text ~= "" then return text end
    end
    return default
end

-- The saved table the game hands over on ADDON_LOADED. A missing table,
-- or one that is not a table, starts as an empty one.
local function savedTable()
    if type(HealerOOMDB) ~= "table" then HealerOOMDB = {} end
    return HealerOOMDB
end

-- Every setting of the saved table goes through the rule, in place. A
-- key that the addon does not know stays as it is: there is no
-- migration, and nothing of the player is deleted.
local function loadSavedTable()
    local saved = savedTable()
    for key in pairs(ns.DEFAULTS) do
        saved[key] = cleanedSetting(key, saved[key])
    end
end

-- The setters. A setter stores a valid value and answers it; a wrong
-- value becomes the default of the setting. A setting that does not
-- exist stores nothing and answers nil. The getter answers the stored
-- value through the same rule, so it never answers a wrong value. A
-- switch that is off is a false value, so the getter reads the field on
-- its own and not through "and ... or", which would turn false into nil.
function ns.SetSetting(key, value)
    local cleaned = cleanedSetting(key, value)
    if cleaned == nil then return nil end
    savedTable()[key] = cleaned
    return cleaned
end

function ns.GetSetting(key)
    local saved = HealerOOMDB
    local value = nil
    if type(saved) == "table" then value = saved[key] end
    return cleanedSetting(key, value)
end

-- The poll timer. Core owns it. A module that needs a tick registers a
-- poller here, and Core hands every tick to the pollers in the order in
-- which they registered. The ticker starts on PLAYER_LOGIN, when the
-- player is in the world, and runs for the rest of the session. The
-- addon polls every half second, as the specification fixes it.
ns.POLL_INTERVAL = 0.5
local pollers = {}

function ns.OnPoll(poller)
    pollers[#pollers + 1] = poller
end

local function poll()
    local now = GetTime()
    for _, poller in ipairs(pollers) do
        poller(now)
    end
end

-- The timer API is reached through a type check and a protected call. On
-- a build without it the addon does not poll, and nothing else changes.
local function startPoll()
    if type(C_Timer) ~= "table" or type(C_Timer.NewTicker) ~= "function" then return end
    pcall(C_Timer.NewTicker, ns.POLL_INTERVAL, poll)
end

-- The one event frame of Core. Some events do not exist on a given
-- build of the client, and the client raises on an unknown event, so
-- every registration goes through a protected call.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "ADDON_LOADED")
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, addOnName)
    if event == "ADDON_LOADED" and addOnName == ADDON_NAME then
        loadSavedTable()
    elseif event == "PLAYER_LOGIN" then
        startPoll()
    end
end)
