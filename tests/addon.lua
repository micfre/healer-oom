-- Shared loader for the Lua suites: the headless game simulation.
--
-- One call starts a new simulated client session and returns it:
--
--   local game = dofile('tests/addon.lua')()
--
-- An optional function runs between the fakes and the addon files:
--
--   local game = dofile('tests/addon.lua')(function(world) world:RemoveEvent("X") end)
--
-- A session installs the fakes of the game services first. One file
-- under tests/fake fakes one service, and tests/fake/order.lua lists
-- those files, so a new fake needs no change here. Then the loader runs
-- every file the manifest lists, in manifest order, the way the game
-- loads an addon: each file gets the addon's name as its first vararg
-- and the same private table as its second.
--
-- The game hands the saved variables over when ADDON_LOADED fires, so a
-- fresh session has no saved table and no addon table. A suite that
-- needs a saved table sets HealerOOMDB before it fires ADDON_LOADED;
-- game:Login(saved) does both. Every suite stays runnable on its own
-- from the repository root.

local FOLDER = "HealerOOM"
local ADDON_DIR = "dist/" .. FOLDER
local MANIFEST = ADDON_DIR .. "/" .. FOLDER .. ".toc"

-- The manifest as the game reads it: the directives, keyed by their
-- lowercase field name, and the loadable files in order.
local function readManifest()
    local directives, files = {}, {}
    for line in io.lines(MANIFEST) do
        local field, value = line:match("^##%s*([%w%-]+):%s*(.-)%s*$")
        if field then
            directives[field:lower()] = value
        else
            local file = line:match("^%s*(.-)%s*$")
            if file ~= "" and not file:match("^#") then files[#files + 1] = file end
        end
    end
    return directives, files
end

-- An optional setup runs after the fakes are in place and before the
-- addon files load, for a scenario that needs a knob, a missing event,
-- or a missing API during the load itself:
--   dofile('tests/addon.lua')(function(world) world:RemoveEvent("X") end)
local function newSession(setup)
    local world = {}
    local directives, files = readManifest()
    world.addonName = FOLDER
    world.savedName = (directives.savedvariables or ""):match("[%w_]+")
    world.directives = directives
    world.files = files

    -- A fresh session: nothing of an earlier one survives. The addon
    -- table is gone, and so is every saved variable, until the game
    -- hands them over again.
    _G[world.addonName] = nil
    for _, directive in ipairs({ "savedvariables", "savedvariablespercharacter" }) do
        for name in (directives[directive] or ""):gmatch("[%w_]+") do
            _G[name] = nil
        end
    end

    -- The game services first, then the addon files, so that a file
    -- sees the fakes as it loads.
    for _, service in ipairs(dofile("tests/fake/order.lua")) do
        dofile("tests/fake/" .. service .. ".lua")(world)
    end

    if setup then setup(world) end

    local namespace = {}
    world.namespace = namespace
    for _, file in ipairs(files) do
        local chunk, err = loadfile(ADDON_DIR .. "/" .. file)
        assert(chunk, "the addon file " .. file .. " must compile on Lua 5.1: " .. tostring(err))
        chunk(world.addonName, namespace)
    end
    return world
end

-- The module is callable, so a suite starts a session with one call,
-- and it carries the paths for the suites that read the manifest.
return setmetatable({ ADDON_DIR = ADDON_DIR, MANIFEST = MANIFEST }, {
    __call = function(_, setup) return newSession(setup) end,
})
