-- The entry point of the addon: the addon table exists right after the
-- load, the addon starts with the defaults on a fresh login, a wrong
-- saved value falls back to its default, and nothing is sent or printed
-- while the addon loads. The addon loads through the one seam of the
-- project, the headless game simulation, and the suite reads what the
-- game hands back: the saved table and the recorders of the simulation.

-- The game hands every file of one addon the same private table. The
-- namespace must be that table and not a fresh one, because the game
-- also exposes it under the addon's name.
local game = dofile('tests/addon.lua')()
assert(type(HealerOOM) == 'table', 'the entry point must create the addon table')
assert(HealerOOM == game.namespace,
    'the addon table must be the private table that the game hands to every file')
print('ok - the addon table exists right after the load, as the namespace the game handed out')

-- The load itself says nothing: no chat line to the group, no line in
-- the player's chat frame, nothing in the client's output.
assert(#game.chat.sent == 0, 'the load must send no chat line')
assert(#game.printed == 0, 'the load must print no line')
print('ok - the load sends no chat line and prints no line')

-- A fresh install. Before ADDON_LOADED the game has handed over no
-- saved table. When the event comes for this addon, the table appears
-- with every setting at its default, and with nothing else in it. The
-- defaults below are the saved-data block of the specification.
local fresh = dofile('tests/addon.lua')()
assert(HealerOOMDB == nil, 'a fresh install has no saved table before ADDON_LOADED')
assert(fresh:Listens('ADDON_LOADED'), 'the addon must listen for ADDON_LOADED')
fresh:Fire('ADDON_LOADED', 'HealerOOM', false)
assert(type(HealerOOMDB) == 'table', 'ADDON_LOADED must create the saved table of a fresh install')
local DEFAULTS = {
    enabled = true,
    channel = "PARTY",
    customChannel = "",
    groupType = "PARTY",
    onlyInInstance = false,
    announceInArenas = false,
    announceLowMana = true,
    announceOutOfMana = true,
    announceDeath = true,
    announceResurrect = true,
    lowManaThreshold = 25,
    oomThreshold = 5,
    lowManaMessage = "Healer is low mana.",
    oomMessage = "Healer is OOM.",
    deathMessage = "Healer has died.",
    resurrectMessage = "Resurrecting %t.",
}
for key, value in pairs(DEFAULTS) do
    assert(HealerOOMDB[key] == value, 'a fresh install must start with ' .. key .. ' at its default')
end
local count = 0
for key in pairs(HealerOOMDB) do
    count = count + 1
    assert(DEFAULTS[key] ~= nil, 'the saved table must hold no key the specification does not name: ' .. key)
end
assert(count == 16, 'the saved table must hold the 16 settings of the specification, not ' .. count)
print('ok - a fresh install gets the 16 defaults of the specification on ADDON_LOADED')

-- ADDON_LOADED comes once for every addon. The addon acts on the event
-- for its own name only, and it acts on ADDON_LOADED, not later on
-- PLAYER_LOGIN: the saved table is ready then, and the options page
-- that a later ticket builds uses the same moment.
local other = dofile('tests/addon.lua')()
other:Fire('ADDON_LOADED', 'AnotherAddon', false)
assert(HealerOOMDB == nil, 'ADDON_LOADED for another addon must not touch the saved table')
other:Fire('PLAYER_LOGIN')
assert(HealerOOMDB == nil, 'PLAYER_LOGIN must not load the saved table')
other:Fire('ADDON_LOADED', 'HealerOOM', false)
assert(type(HealerOOMDB) == 'table', 'ADDON_LOADED for this addon must load the saved table')
print('ok - the saved table loads on ADDON_LOADED for the addon\'s own name only')

-- A session that was saved well keeps its values. The game hands the
-- same table back, and the addon fills it in place: the table the
-- player has is the table the addon keeps.
local saved = {
    enabled = false, channel = "RAID", customChannel = "healercd", groupType = "FULL_PARTY",
    onlyInInstance = true, announceInArenas = true, announceLowMana = false,
    announceOutOfMana = false, announceDeath = false, announceResurrect = false,
    lowManaThreshold = 30, oomThreshold = 3,
    lowManaMessage = "Mana is low.", oomMessage = "No mana.", deathMessage = "I am dead.",
    resurrectMessage = "Bringing back %t.",
}
local kept = dofile('tests/addon.lua')()
kept:Login(saved)
assert(HealerOOMDB == saved, 'the addon must keep the table the game handed over')
for key, value in pairs(saved) do
    assert(HealerOOMDB[key] == value, 'a valid saved value must survive the load: ' .. key)
end
print('ok - valid saved values survive the load, in the table the game handed over')

-- A wrong saved value falls back to its default, so that the addon
-- never starts broken. Each line below is one wrong saved value with
-- the default it must become. A new session loads each one.
local LOW_MANA, OOM, DIED, RESURRECT = "Healer is low mana.", "Healer is OOM.",
    "Healer has died.", "Resurrecting %t."
local WRONG = {
    { "enabled", "yes", true, "a switch of the wrong type" },
    { "enabled", 1, true, "a switch that is a number" },
    { "onlyInInstance", "true", false, "a switch that is a string" },
    { "announceInArenas", 0, false, "a switch that is a number" },
    { "channel", 5, "PARTY", "a channel of the wrong type" },
    { "channel", "SAY", "PARTY", "a channel the addon does not offer" },
    { "channel", "party", "PARTY", "a channel in another case" },
    { "groupType", "raid", "PARTY", "a group type in another case" },
    { "groupType", "SOLO", "PARTY", "an unknown group type" },
    { "groupType", {}, "PARTY", "a group type that is a table" },
    { "customChannel", 7, "", "a channel name of the wrong type" },
    { "customChannel", false, "", "a channel name that is a boolean" },
    { "lowManaThreshold", "25", 25, "a threshold of the wrong type" },
    { "lowManaThreshold", true, 25, "a threshold that is a boolean" },
    { "lowManaThreshold", 4, 25, "a threshold below the range" },
    { "lowManaThreshold", 55, 25, "a threshold above the range" },
    { "lowManaThreshold", 26, 25, "a threshold off the step of five" },
    { "lowManaThreshold", 25.5, 25, "a threshold that is not a whole number" },
    { "lowManaThreshold", 0 / 0, 25, "a threshold that is not a number" },
    { "oomThreshold", 0, 5, "an out-of-mana threshold below the range" },
    { "oomThreshold", 6, 5, "an out-of-mana threshold above the range" },
    { "oomThreshold", 2.5, 5, "an out-of-mana threshold that is not a whole number" },
    { "oomThreshold", "5", 5, "an out-of-mana threshold of the wrong type" },
    { "lowManaMessage", 42, LOW_MANA, "a message of the wrong type" },
    { "oomMessage", "", OOM, "an empty message" },
    { "deathMessage", "\n\r\n", DIED, "a message of line breaks only" },
    { "resurrectMessage", {}, RESURRECT, "a message that is a table" },
    { "lowManaMessage", false, LOW_MANA, "a message that is a boolean" },
}
for _, case in ipairs(WRONG) do
    local key, value, expected, why = case[1], case[2], case[3], case[4]
    local session = dofile('tests/addon.lua')()
    session:Login({ [key] = value })
    assert(HealerOOMDB[key] == expected, why .. ' must fall back to the default of ' .. key)
end
print('ok - a wrong saved value falls back to its default: wrong type, out of range, off the step, unknown value, empty message')

-- A message is a line for the chat, so the addon cleans a saved message
-- up: line breaks come out, and a long message is cut at 120 characters.
local cleaned = dofile('tests/addon.lua')()
cleaned:Login({
    lowManaMessage = "Healer is\nlow mana.",
    oomMessage = string.rep("x", 121),
    deathMessage = string.rep("y", 120),
    resurrectMessage = "Line one\r\nLine two %t.",
})
assert(HealerOOMDB.lowManaMessage == "Healer islow mana.", 'a line break must come out of a message')
assert(HealerOOMDB.resurrectMessage == "Line oneLine two %t.", 'a line break of two characters must come out as well')
assert(HealerOOMDB.oomMessage == string.rep("x", 120), 'a message of 121 characters must be cut at 120')
assert(HealerOOMDB.deathMessage == string.rep("y", 120), 'a message of 120 characters must stay as it is')
print('ok - a saved message loses its line breaks and is cut at 120 characters')

-- A key that the specification does not name stays as it is. The addon
-- migrates nothing from other addons, and it deletes nothing.
local legacy = { oldScale = 2, legacy = { nested = true } }
local session = dofile('tests/addon.lua')()
session:Login(legacy)
assert(HealerOOMDB.oldScale == 2 and HealerOOMDB.legacy.nested == true,
    'a key the specification does not name must stay in the saved table')
assert(HealerOOMDB.enabled == true, 'and the defaults still arrive around it')
print('ok - keys the specification does not name are left alone')
