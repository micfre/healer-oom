-- Commands: the chat commands of the addon. The player types /oom or its
-- second name /healeroom, and one handler runs the word that follows.
-- The suite types the commands the way the client does, without case and
-- with any spacing, and reads what the player sees: the printed lines,
-- the chat lines, the saved table, and the settings API calls. Every
-- printed line starts with "Healer OOM: " and carries one fact.

local ADDON = dofile('tests/addon.lua')

-- A healer in a party of five in the open world, logged in at time zero.
-- A saved table and a setup function change that world. The mana is
-- secret and the layout channel is open, as on the Forever client, so
-- strategy B is at work unless a scenario says otherwise.
local function world(saved, setup)
    local game = ADDON(setup)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login(saved)
    return game
end

-- The lines the addon printed, in order.
local function printed(game)
    return game:Printed()
end

-- The settings API calls with one name, in order.
local function callsNamed(game, name)
    local found = {}
    for _, call in ipairs(game.settings.calls) do
        if call.name == name then found[#found + 1] = call end
    end
    return found
end

-- One key, two names: the client keeps the typed words in the globals
-- SLASH_OOM1 and SLASH_OOM2 and the handler in SlashCmdList.OOM. The
-- bare command opens the page through Options, on the id of its
-- category, and nothing else happens.
local game = world()
assert(SLASH_OOM1 == "/oom", 'the first name of the command must be /oom')
assert(SLASH_OOM2 == "/healeroom", 'the second name of the command must be /healeroom')
assert(type(SlashCmdList.OOM) == "function", 'the two names must share the handler of the key OOM')
local category = callsNamed(game, "RegisterAddOnCategory")[1].args[1]
game:Slash("/oom")
local opened = callsNamed(game, "OpenToCategory")
assert(#opened == 1 and opened[1].args[1] == category:GetID() and opened[1].count == 1,
    'the bare command must open the page on the id of its category')
assert(#printed(game) == 0, 'the bare command must print nothing')
game:Slash("/healeroom")
opened = callsNamed(game, "OpenToCategory")
assert(#opened == 2 and opened[2].args[1] == category:GetID(),
    'the second name must open the page as the first name does')
assert(#game.chat.sent == 0, 'opening the page must send nothing to the group')
print('ok - one key answers both /oom and /healeroom, and the bare command opens the page on its category id')

-- on and off set the master switch at once, through the setter, and a
-- short line confirms what the player did. The word matches without
-- case and after extra spaces, and the second name behaves the same.
game = world()
game:Slash("/oom off")
assert(HealerOOMDB.enabled == false, 'the word off must set the master switch off at once')
assert(printed(game)[1] == "Healer OOM: the master switch is off.", 'off must confirm the master switch is off')
game:Slash("/OOM   ON")
assert(HealerOOMDB.enabled == true, 'the word on must set the master switch on, without case')
assert(printed(game)[2] == "Healer OOM: the master switch is on.", 'on must confirm the master switch is on')
game:Slash("/healeroom off")
assert(HealerOOMDB.enabled == false, 'the second name must set the master switch off as the first name does')
assert(printed(game)[3] == "Healer OOM: the master switch is off.", 'the second name must confirm as the first name does')
assert(#game.chat.sent == 0, 'the master switch words must send nothing to the group')
print('ok - on and off set the master switch at once, without case, under either name, and say so')
