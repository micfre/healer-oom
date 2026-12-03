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

-- Every file of the addon gets the addon's name and the same private
-- table from the game. Core puts its constants on that table, and a
-- later file sees them through its own varargs. The version constant
-- must match the manifest, because the page and the status command show
-- it next to the manifest.
local later = assert(loadstring("local ADDON_NAME, ns = ...; return ADDON_NAME, ns"))
local name, seen = later(game.addonName, game.namespace)
assert(name == "HealerOOM" and seen == HealerOOM, 'a later file must get the addon name and the namespace')
assert(seen.VERSION == "0.1.0", 'Core keeps the version on the namespace')
assert(seen.VERSION == GetAddOnMetadata("HealerOOM", "Version"), 'the version constant must match the manifest')
print('ok - a later file sees the namespace with the version constant, which matches the manifest')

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

-- The setters. Every change to a setting goes through the setter of
-- Core, which writes the saved table at once. A valid value lands as it
-- is; a wrong value becomes the default; and the setter answers what it
-- stored.
local changed = dofile('tests/addon.lua')()
changed:Login()
assert(HealerOOM.SetSetting("enabled", false) == false and HealerOOMDB.enabled == false,
    'a valid switch must be stored as it is')
assert(HealerOOM.SetSetting("enabled", "no") == true and HealerOOMDB.enabled == true,
    'a switch of the wrong type must become the default')
assert(HealerOOM.SetSetting("channel", "RAID") == "RAID" and HealerOOMDB.channel == "RAID",
    'a valid channel must be stored')
assert(HealerOOM.SetSetting("channel", "SAY") == "PARTY" and HealerOOMDB.channel == "PARTY",
    'a channel the addon does not offer must become the default')
assert(HealerOOM.SetSetting("groupType", "solo") == "PARTY", 'an unknown group type must become the default')
assert(HealerOOM.SetSetting("groupType", "FULL_PARTY") == "FULL_PARTY", 'a valid group type must be stored')
assert(HealerOOM.SetSetting("customChannel", "healercd") == "healercd", 'a channel name must be stored')
assert(HealerOOM.SetSetting("customChannel", 5) == "", 'a channel name of the wrong type must become the default')
assert(HealerOOM.SetSetting("lowManaThreshold", 30) == 30, 'a threshold on its step must be stored')
assert(HealerOOM.SetSetting("lowManaThreshold", 26) == 25, 'a threshold off its step must become the default')
assert(HealerOOM.SetSetting("oomThreshold", 3) == 3 and HealerOOM.SetSetting("oomThreshold", 7) == 5,
    'an out-of-mana threshold in range is stored, and one out of range becomes the default')
assert(HealerOOM.SetSetting("oomMessage", "No\nmana.") == "Nomana.", 'a setter cleans the line breaks out of a message')
assert(HealerOOM.SetSetting("deathMessage", string.rep("z", 130)) == string.rep("z", 120),
    'a setter cuts a message at 120 characters')
assert(HealerOOM.SetSetting("deathMessage", "") == "Healer has died.", 'an empty message becomes the default')
assert(HealerOOM.GetSetting("channel") == "PARTY" and HealerOOM.GetSetting("groupType") == "FULL_PARTY",
    'the getter answers what the setters stored')
HealerOOMDB.lowManaThreshold = 99
assert(HealerOOM.GetSetting("lowManaThreshold") == 25, 'the getter answers the default for a value that went wrong')
-- A switch that is off is a false value, and it must come back as false.
-- The master switch off must read back as off, or every gate would pass.
HealerOOM.SetSetting("enabled", false)
assert(HealerOOM.GetSetting("enabled") == false,
    'the getter must answer false for a switch that is off, not its default')
HealerOOM.SetSetting("announceDeath", false)
assert(HealerOOM.GetSetting("announceDeath") == false,
    'the getter must answer false for an announcement that is switched off')
HealerOOM.SetSetting("enabled", true)
assert(HealerOOM.SetSetting("nope", 1) == nil and HealerOOMDB.nope == nil, 'a setting that does not exist stores nothing')
assert(HealerOOM.GetSetting("nope") == nil, 'a setting that does not exist answers nil')
print('ok - the setters validate every kind of setting and write the saved table at once')

-- Before the saved table exists, the getter still answers the default,
-- and the setter makes the table.
local early = dofile('tests/addon.lua')()
assert(HealerOOM.GetSetting("enabled") == true, 'the getter answers the default before the load')
assert(HealerOOM.SetSetting("enabled", false) == false and type(HealerOOMDB) == "table",
    'the setter makes the saved table when the game has not handed one over')
print('ok - the getter and the setters work before the saved table exists')

-- The settings are account-wide: one table serves every character. A
-- second login that gets the table of the first login starts with what
-- the first one saved, which is what a reload and a second character do.
local first = dofile('tests/addon.lua')()
first:Login()
HealerOOM.SetSetting("enabled", false)
HealerOOM.SetSetting("lowManaMessage", "Mana is going.")
local carried = HealerOOMDB
local second = dofile('tests/addon.lua')()
second:Login(carried)
assert(HealerOOMDB == carried and HealerOOMDB.enabled == false and HealerOOMDB.lowManaMessage == "Mana is going.",
    'a second login must start with the settings of the first: the table is account-wide')
print('ok - the settings are account-wide: a second login starts with the table of the first')

-- Some events do not exist on a given build of the client, and the
-- client raises when addon code registers one. The addon registers
-- through protected calls, so a missing event costs that event and
-- nothing else: the files still load, and the addon runs.
local without = dofile('tests/addon.lua')(function(world) world:RemoveEvent("ADDON_LOADED") end)
assert(without:Listens("ADDON_LOADED") == false, 'the client refuses an event that its build lacks')
without:Login()
assert(HealerOOMDB == nil, 'a missing ADDON_LOADED costs the load of the saved table, and nothing else')
print('ok - the registration of an absent event raises nothing: the addon still loads')

-- The poll timer. Core owns it: one ticker at half a second that starts on
-- PLAYER_LOGIN, when the player is in the world, and hands each tick to the
-- modules that need one. A module registers a poller on the namespace. The
-- clock of the simulation moves the ticker, and the suite reads the ticks.
local polled = {}
local ticking = dofile('tests/addon.lua')()
HealerOOM.OnPoll(function(now) polled[#polled + 1] = now end)
ticking:Advance(2)
assert(#polled == 0, 'the poll must wait for PLAYER_LOGIN')
ticking:Login()
ticking:Advance(2)
assert(#polled == 4, 'the poll must tick every half second, not ' .. #polled)
-- The login happened at two seconds, so the ticks land at two and a half,
-- three, three and a half, and four.
assert(polled[1] == 2.5 and polled[2] == 3 and polled[3] == 3.5 and polled[4] == 4,
    'each poll must carry the time of its tick')
print('ok - the poll timer ticks every half second from PLAYER_LOGIN, and not before')

-- The timer API may be absent on a build. The addon reaches it through a
-- type check and a protected call, so the poll stays silent and the rest
-- of the addon still loads and runs.
for _, missing in ipairs({ "C_Timer.NewTicker", "C_Timer" }) do
    local quiet = dofile('tests/addon.lua')(function(world) world:RemoveApi(missing) end)
    local ticks = 0
    HealerOOM.OnPoll(function() ticks = ticks + 1 end)
    quiet:Login()
    quiet:Advance(5)
    assert(ticks == 0 and quiet:Listens('PLAYER_LOGIN'),
        'without ' .. missing .. ' the poll must stay silent, and the addon must still listen for PLAYER_LOGIN')
end
print('ok - a build without the timer API polls nothing and raises nothing')


