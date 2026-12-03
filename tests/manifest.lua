-- Packaging checks for the shipped addon. The game client reads the
-- manifest to learn what the addon is and which files to load, in which
-- order, so these assertions read the manifest text and the folder it
-- ships in. No game service is needed for that.

-- The addon folder and its manifest, as the shared loader sees them.
local loader = dofile('tests/addon.lua')
local ADDON_DIR = loader.ADDON_DIR
local MANIFEST = loader.MANIFEST

-- The directives the specification fixes, with their exact values. A
-- change to the manifest changes this table and nothing else here.
local DIRECTIVES = {
    interface = "16001",
    title = "Healer OOM",
    notes = "Announces low mana, out of mana, death and resurrection to your group. /oom",
    version = "0.1.0",
    author = "micfre",
    category = "Combat",
}

-- The files the manifest lists, in load order. A ticket that adds a file
-- adds its name here, at its place in the order, and the manifest.
local FILES = {
    "Core.lua",
    "Context.lua",
    "ManaReader.lua",
    "ManaMonitor.lua",
    "DeathMonitor.lua",
    "ResMonitor.lua",
    "Announcer.lua",
    "Options.lua",
    "Commands.lua",
}

local function readAll(path)
    local parts = {}
    for line in io.lines(path) do
        parts[#parts + 1] = line
        parts[#parts + 1] = "\n"
    end
    return table.concat(parts)
end

local function splitNames(value)
    local names = {}
    for name in (value or ""):gmatch("[^,]+") do
        names[name:match("^%s*(.-)%s*$")] = true
    end
    return names
end

-- Every file below the addon folder, as the installer would copy them.
-- The shell lists them; plain Lua 5.1 has no directory function.
local function shippedFiles()
    local listing = assert(io.popen("find " .. ADDON_DIR .. " -type f | sort"),
        "this suite needs io.popen to list the addon folder")
    local paths = {}
    for path in listing:lines() do
        paths[#paths + 1] = path
    end
    listing:close()
    return paths
end

local manifestText = readAll(MANIFEST)

local fields = {}
for line in manifestText:gmatch("[^\n]+") do
    local field, value = line:match("^##%s*([%w%-]+):%s*(.-)%s*$")
    if field then fields[field:lower()] = value end
end

for field, expected in pairs(DIRECTIVES) do
    assert(fields[field] == expected,
        "the manifest must declare ## " .. field .. ": " .. expected)
end
print("ok - manifest declares the interface number, title, notes, version, author, and category")

-- One set of settings for the whole account: the account-wide table, and
-- no table per character.
local saved = splitNames(fields["savedvariables"])
local savedPerCharacter = splitNames(fields["savedvariablespercharacter"])
assert(saved["HealerOOMDB"] and next(saved, "HealerOOMDB") == nil,
    "HealerOOMDB must be the only saved variable")
assert(next(savedPerCharacter) == nil,
    "the settings are account-wide: the manifest must declare no SavedVariablesPerCharacter")
print("ok - HealerOOMDB is the one saved variable, and it is account-wide")

assert(fields["icontexture"] == nil and fields["iconatlas"] == nil,
    "the addon ships no icon: the manifest must declare no IconTexture and no IconAtlas")
print("ok - the manifest declares no icon")

assert(fields["dependencies"] == nil and fields["requireddeps"] == nil,
    "the addon works without libraries and other addons: it must require no dependency")
print("ok - the manifest requires no other addon")

-- The manifest lists the files in load order, and the order is the one
-- the modules depend on: Core first.
local listed = {}
for line in manifestText:gmatch("[^\n]+") do
    local file = line:match("^%s*(.-)%s*$")
    if file ~= "" and not file:match("^#") then listed[#listed + 1] = file end
end
assert(#listed == #FILES, "the manifest must list " .. #FILES .. " files, not " .. #listed)
for index, file in ipairs(FILES) do
    assert(listed[index] == file, "file " .. index .. " in the manifest must be " .. file
        .. ", not " .. tostring(listed[index]))
end
assert(listed[1] == "Core.lua", "Core.lua must load first: every later module hangs off it")
print("ok - the manifest lists the files in load order, with Core.lua first")

for _, file in ipairs(listed) do
    assert(not file:find("\\", 1, true), "manifest paths must use forward slashes: " .. file)
    assert(file:match("%.lua$"), "only Lua files may be listed: " .. file)
    local chunk, err = loadfile(ADDON_DIR .. "/" .. file)
    assert(chunk, "a listed file must exist and must compile on Lua 5.1: " .. file .. ": " .. tostring(err))
end
print("ok - every listed file exists and compiles on the Lua 5.1 interpreter")

-- The Announcer is the only module that sends chat. Every file of the
-- manifest is scanned for the chat-send API of the game, comments
-- included, so the name cannot slip into another module.
local sender = nil
for _, file in ipairs(listed) do
    local text = readAll(ADDON_DIR .. "/" .. file)
    if text:find("SendChatMessage", 1, true) then
        assert(file == "Announcer.lua",
            "only the Announcer may mention the chat-send API of the game, not " .. file)
        sender = file
    end
end
assert(sender == "Announcer.lua", "the Announcer must be the one file that mentions the chat-send API")
print("ok - only the Announcer mentions the chat-send API")

-- The ManaReader is the only module that asks the game for the mana or
-- listens for a failed cast. The mana comes back as a secret value, and
-- the reader is where every value goes through the guard. The curve
-- probe runs there too: it is the only module that makes a curve and
-- the only one that pads a tooltip. Every file is scanned for the
-- names of those services, comments included, so a read cannot slip
-- into another module.
local READER_APIS = {
    "UnitPower", "UnitPowerMax", "UnitPowerPercent",
    "GetGameMessageInfo", "UI_ERROR_MESSAGE", "InCombatLockdown",
    "C_CurveUtil", "SetPadding",
}
for _, api in ipairs(READER_APIS) do
    for _, file in ipairs(listed) do
        local text = readAll(ADDON_DIR .. "/" .. file)
        assert(not text:find(api, 1, true) or file == "ManaReader.lua",
            "only the ManaReader may mention " .. api .. ", not " .. file)
    end
end
print("ok - only the ManaReader mentions the services of the mana")

-- The secret guard is mentioned by two modules only, each for the one
-- value the game may hide that it deals with: the ManaReader proves the
-- mana numbers plain, and the ResMonitor asks whether the recipient of
-- a cast is hidden. No other module touches a value the game may hide,
-- so no other module asks the guard.
for _, file in ipairs(listed) do
    local text = readAll(ADDON_DIR .. "/" .. file)
    assert(not text:find("issecretvalue", 1, true) or file == "ManaReader.lua" or file == "ResMonitor.lua",
        "only the ManaReader and the ResMonitor may mention the secret guard, not " .. file)
end
print("ok - only the ManaReader and the ResMonitor mention the secret guard")

-- The installer copies the whole folder. So the folder holds the
-- manifest and the listed files, and nothing else: no leftover file, no
-- library, no image. The count check also catches a listed file that is
-- missing.
local shipped = shippedFiles()
assert(#shipped == #FILES + 1, "the addon folder must hold the manifest and " .. #FILES
    .. " files, but it holds " .. #shipped .. " files")
for _, path in ipairs(shipped) do
    local relative = path:sub(#ADDON_DIR + 2)
    local expected = relative == "HealerOOM.toc"
    for _, file in ipairs(FILES) do
        if file == relative then expected = true end
    end
    assert(expected, "a file that the manifest does not list sits in the addon folder: " .. relative)
end
print("ok - the addon folder holds the manifest and the listed files, and nothing else")
