-- Options: the page. The player reaches every setting through Options,
-- AddOns, Healer OOM, on a canvas of hand-built rows. The suite does what
-- the client does with that canvas and what a player does with it: it
-- shows the page the way the options window does, clicks the boxes,
-- drags the sliders, types in the boxes, picks from the drop-downs, and
-- clicks Reset. It asserts on what the player sees: the settings API
-- calls, the rows in their order, the state of every control, the text
-- of the status block, and the saved table.

local ADDON = dofile('tests/addon.lua')

-- A healer in a party of five in the open world, logged in at time zero.
-- A saved table and a setup function change that world. The layout
-- channel is closed by default, as on a realm that answers a secret
-- width: the curve probe cannot work, so strategy C is at work, and a
-- scenario that wants another strategy opens the channel in its setup.
local function world(saved, setup)
    local game = ADDON(function(w)
        w.layout.secret = true
        if setup then setup(w) end
    end)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login(saved)
    return game
end

-- The page, which the client knows by its global name.
local function page()
    return HealerOOMOptions
end

-- The row frames of the page, in the order the player reads them.
local function rows()
    local found = {}
    for _, child in ipairs(page().children) do
        if child.type == "Frame" then found[#found + 1] = child end
    end
    return found
end

-- The first row whose font strings show the label.
local function rowByLabel(label)
    for _, row in ipairs(rows()) do
        for _, child in ipairs(row.children) do
            if child.type == "FontString" and child:GetText() == label then return row end
        end
    end
    return nil
end

-- The children of a row of one widget type.
local function controls(row, kind)
    local found = {}
    for _, child in ipairs(row.children) do
        if child.type == kind then found[#found + 1] = child end
    end
    return found
end

local function control(row, kind)
    return controls(row, kind)[1]
end

-- Whether a row shows a text, as a font string or as the text of a
-- button.
local function showsText(row, text)
    for _, child in ipairs(row.children) do
        if child.type == "FontString" and child:GetText() == text then return true end
        if (child.type == "Button" or child.type == "DropdownButton") and child:GetText() == text then return true end
    end
    return false
end

-- The texts of the font strings of a row, in order.
local function texts(row)
    local found = {}
    for _, child in ipairs(row.children) do
        if child.type == "FontString" then found[#found + 1] = child:GetText() end
    end
    return found
end

-- The names of the settings API calls, in order.
local function calls(game)
    local names = {}
    for index, call in ipairs(game.settings.calls) do names[index] = call.name end
    return names
end

-- The calls with one name, in order.
local function callsNamed(game, name)
    local found = {}
    for _, call in ipairs(game.settings.calls) do
        if call.name == name then found[#found + 1] = call end
    end
    return found
end

-- A player clicks a check box.
local function click(check)
    check:Click()
end

-- A player drags a slider to a value.
local function drag(slider, value)
    slider:SetValue(value)
end

-- A player types in a box, or clears it.
local function enter(box, text)
    box:SetText(text)
end

-- A player opens a drop-down and picks the entry with a data.
local function pick(dropdown, data)
    dropdown:Click()
    assert(dropdown:IsMenuOpen(), 'the menu of the drop-down must open on a click')
    for _, radio in ipairs(dropdown.menu.radios) do
        if radio.data == data then radio:Select() return end
    end
    error('the drop-down does not offer ' .. tostring(data))
end

-- Before the addon loads its saved table, nothing is registered. The
-- page comes with ADDON_LOADED, for this addon only, as the saved table
-- does.
local game = ADDON()
assert(type(game.settings.calls) == "table" and #game.settings.calls == 0, 'a fresh session registers no category')
game:Fire("ADDON_LOADED", "AnotherAddon", false)
assert(#game.settings.calls == 0, 'ADDON_LOADED for another addon must not register the page')
assert(game:Listens("ADDON_LOADED"), 'the addon must listen for ADDON_LOADED')
print('ok - the page is not registered before ADDON_LOADED comes for this addon')

-- The page registers through the modern settings API: first the canvas
-- layout category with the name "Healer OOM", then the category under
-- AddOns. The page is a frame parented to UIParent, hidden until the
-- options window shows it, named for the category, with the height of
-- its content for the scroll frame of the window, and with OnRefresh
-- for the window to call. The old interface-options functions are never
-- called.
game:Fire("ADDON_LOADED", "HealerOOM", false)
local registrations = calls(game)
assert(#registrations == 2 and registrations[1] == "RegisterCanvasLayoutCategory"
    and registrations[2] == "RegisterAddOnCategory",
    'the page must register the canvas category and then the add-on category, not ' .. table.concat(registrations, ","))
local canvas = callsNamed(game, "RegisterCanvasLayoutCategory")[1]
assert(canvas.args[1] == page() and canvas.args[2] == "Healer OOM",
    'the canvas category must be the page under the name "Healer OOM"')
local addonCategory = callsNamed(game, "RegisterAddOnCategory")[1]
local category = addonCategory.args[1]
assert(type(category) == "table" and type(category:GetID()) == "number",
    'the registration of the canvas must answer a category with a numeric id')
assert(type(page()) == "table" and page().type == "Frame", 'the page must be a frame')
assert(page().parent == UIParent, 'the page must be parented to UIParent')
assert(page():IsShown() == false, 'the page must start hidden')
assert(page().name == "Healer OOM", 'the page must carry the name of the category')
assert(type(page().contentHeight) == "number" and page().contentHeight > 0,
    'the page must tell the scroll frame the height of its content')
assert(type(page().OnRefresh) == "function", 'the page must offer OnRefresh to the options window')
assert(game.settings.legacy == 0, 'the old interface-options functions must never be called')
assert(#game.settings.categories == 1 and game.settings.categories[1] == category,
    'the category must be the one category registered under AddOns')
print('ok - the page registers through RegisterCanvasLayoutCategory and RegisterAddOnCategory on ADDON_LOADED')

-- The registration happens once. PLAYER_LOGIN, which comes right after,
-- registers nothing again.
game:Fire("PLAYER_LOGIN")
assert(#game.settings.calls == 2, 'PLAYER_LOGIN must not register the page again')
game:Fire("PLAYER_LOGIN")
assert(#game.settings.calls == 2, 'a second PLAYER_LOGIN must not register the page again either')
print('ok - the page registers once')

-- The settings API may not be there when the addon loads. Then the page
-- waits and registers once on PLAYER_LOGIN, behind a protected call.
-- The page itself exists from ADDON_LOADED on.
game = ADDON(function(w) w:RemoveApi("Settings") end)
game:Fire("ADDON_LOADED", "HealerOOM", false)
assert(type(page()) == "table" and #game.settings.calls == 0,
    'without the settings API, ADDON_LOADED must build the page and register nothing')
game:RestoreApi("Settings")
game:Fire("PLAYER_LOGIN")
assert(table.concat(calls(game), ",") == "RegisterCanvasLayoutCategory,RegisterAddOnCategory",
    'PLAYER_LOGIN must register the page once the settings API is there, not ' .. table.concat(calls(game), ","))
print('ok - without the settings API at ADDON_LOADED, the page registers on PLAYER_LOGIN')

-- A registration the client refuses raises nothing and costs the
-- category and nothing else: the page exists, the addon runs, and the
-- retry on PLAYER_LOGIN tries again behind its protected call.
game = ADDON(function(w) w.settings.fail = "RegisterCanvasLayoutCategory" end)
game:Fire("ADDON_LOADED", "HealerOOM", false)
assert(type(page()) == "table" and page():IsShown() == false, 'a refused registration must leave the page built')
assert(#callsNamed(game, "RegisterAddOnCategory") == 0,
    'a refused canvas registration must not register the add-on category')
game.settings.fail = nil
game:Fire("PLAYER_LOGIN")
assert(#callsNamed(game, "RegisterCanvasLayoutCategory") == 2 and #callsNamed(game, "RegisterAddOnCategory") == 1,
    'PLAYER_LOGIN must try the registration again, and it must go through')
print('ok - a refused registration raises nothing, and PLAYER_LOGIN tries it again')

-- No file of the addon names an old interface-options function or a
-- minimap button, comments included, and no frame of the session hangs
-- on the minimap or carries its name.
local source = {}
for line in io.lines('dist/HealerOOM/Options.lua') do source[#source + 1] = line end
local text = table.concat(source, "\n")
assert(not text:find("InterfaceOptions", 1, true), 'Options.lua must not mention the old interface-options functions')
assert(not text:find("Minimap", 1, true) and not text:find("LibDBIcon", 1, true),
    'Options.lua must not mention a minimap button')
for _, frame in ipairs(game.frames) do
    local named = frame.name and frame.name:lower() or ""
    assert(not named:find("minimap", 1, true), 'no frame may be named after the minimap: ' .. tostring(frame.name))
    assert(frame.parent == nil or frame.parent ~= Minimap, 'no frame may hang on the minimap: ' .. tostring(frame.name))
end
print('ok - there is no minimap button, and the old interface-options functions are not named')

-- The command opens the page with the id of its category. The page
-- offers the call for the command, and it passes the id and nothing
-- else: Settings.OpenToCategory takes the numeric id of a category, not
-- the category and not its name.
game = world()
local category = callsNamed(game, "RegisterAddOnCategory")[1].args[1]
assert(HealerOOM.Options.Open() == true, 'Options.Open must open the page')
local opened = callsNamed(game, "OpenToCategory")[1]
assert(opened.args[1] == category:GetID() and opened.count == 1,
    'the page must open on the numeric id of its category, with no other argument')
game = ADDON(function(w) w:RemoveApi("Settings") end)
game:Fire("ADDON_LOADED", "HealerOOM", false)
game:Fire("PLAYER_LOGIN")
assert(HealerOOM.Options.Open() == false and #callsNamed(game, "OpenToCategory") == 0,
    'without the settings API, opening the page must answer false and call nothing')
print('ok - the page opens on the id of its category, and without the settings API it opens nothing')

-- The rows of the page, from top to bottom, in the order of the
-- specification: the master switch; the channel; the group type; the
-- only-in-instance switch; the announce-in-arenas switch; the four
-- announcement rows, the two mana rows first; the manual announce; the
-- status block; the Reset button with the version. Each row carries its
-- label in the normal font and one line of note under it, in the font
-- the LayerSwap page uses for its notes.
local ROWS = {
    { "Enabled", "The master switch. Every announcement is off when it is off." },
    { "Channel", "Where the lines go. Say is not offered: the client wants a key press for it." },
    { "Group type", "Party is a party of any size. Full Party is a party of five. Raid is a raid of any size." },
    { "Only in an instance", "Announce only in a dungeon or a raid. Open-world groups stay quiet." },
    { "Announce in arenas", "Arena lines pass only when this is on. A battleground never gets a line." },
    { "Low mana", "The line goes out when your mana is at or below the threshold." },
    { "Out of mana", "The line goes out when your mana falls below the threshold." },
    { "Death", "The line goes out once each time you die." },
    { "Resurrecting", "The line goes out when you start a resurrection on another player. %t becomes the player's name." },
    { "Manual announce", "Put this text in a macro to send the out-of-mana line with a key press:" },
    { "Status", "What the addon does now, and which gate fails. It refreshes while the page is open." },
    { "Defaults", "The button asks for a second click, then puts every setting back to its default." },
}
game = world()
local found = rows()
assert(#found == #ROWS, 'the page must have ' .. #ROWS .. ' rows, not ' .. #found)
for index, entry in ipairs(ROWS) do
    local row = found[index]
    local lines = controls(row, "FontString")
    assert(lines[1] and lines[1]:GetText() == entry[1],
        'row ' .. index .. ' must be labelled "' .. entry[1] .. '", not "' .. tostring(lines[1] and lines[1]:GetText()) .. '"')
    assert(lines[2] and lines[2]:GetText() == entry[2],
        'the note under "' .. entry[1] .. '" must say "' .. entry[2] .. '"')
    assert(lines[1]:GetFontObject() == GameFontNormal, 'the label of "' .. entry[1] .. '" must be in the normal font')
    assert(lines[2]:GetFontObject() == GameFontHighlight,
        'the note under "' .. entry[1] .. '" must be in the highlighted font, as the LayerSwap page reads')
end
-- Every row sits inside the page, from the top down, and the page tells
-- the scroll frame of the options window how far its content reaches.
local height = page().contentHeight
assert(height >= 12 * 36, 'the content of the page must reach below twelve rows, not ' .. tostring(height))
for _, row in ipairs(found) do
    assert(row.parent == page(), 'every row must be a child of the page')
    assert(#row.points == 2 and row.points[1][1] == "TOPLEFT" and row.points[2][1] == "TOPRIGHT",
        'a row must be anchored to the left and the right of the page')
end
print('ok - the rows appear in the order of the specification, each with its label and its note')

-- The check boxes. Seven rows carry one: the master switch, the two
-- options, and the four announcement switches. Each is the client's own
-- check box. It shows the saved value, and a click writes the flipped
-- value through the setter of Core at once.
local CHECK_ROWS = {
    { "Enabled", "enabled", false, true },
    { "Only in an instance", "onlyInInstance", true, false },
    { "Announce in arenas", "announceInArenas", true, false },
    { "Low mana", "announceLowMana", false, true },
    { "Out of mana", "announceOutOfMana", false, true },
    { "Death", "announceDeath", false, true },
    { "Resurrecting", "announceResurrect", false, true },
}
game = world({
    enabled = false, onlyInInstance = true, announceInArenas = true,
    announceLowMana = false, announceOutOfMana = false, announceDeath = false, announceResurrect = false,
})
for _, entry in ipairs(CHECK_ROWS) do
    local check = control(rowByLabel(entry[1]), "CheckButton")
    assert(check ~= nil, 'the row "' .. entry[1] .. '" must carry a check box')
    assert(check.template == "UICheckButtonTemplate", 'the check box of "' .. entry[1] .. '" must be the client\'s own')
    assert(check:GetChecked() == entry[3],
        'the check box of "' .. entry[1] .. '" must show the saved value ' .. tostring(entry[3]))
    check:Click()
    assert(HealerOOMDB[entry[2]] == entry[4],
        'a click on "' .. entry[1] .. '" must store ' .. tostring(entry[4]) .. ' through the setter, at once')
    assert(check:GetChecked() == entry[4], 'the check box of "' .. entry[1] .. '" must follow what the setter stored')
end
assert(#game.settings.calls == 2, 'a click must register nothing again')
print('ok - every check box shows the saved value, and a click writes through the setter at once')

-- A fresh install shows the defaults: the master switch on, the two
-- options off, and the four announcements on.
local FRESH_BOXES = {
    { "Enabled", true }, { "Only in an instance", false }, { "Announce in arenas", false },
    { "Low mana", true }, { "Out of mana", true }, { "Death", true }, { "Resurrecting", true },
}
game = world()
for _, entry in ipairs(FRESH_BOXES) do
    assert(control(rowByLabel(entry[1]), "CheckButton"):GetChecked() == entry[2],
        'on a fresh install, "' .. entry[1] .. '" must be ' .. tostring(entry[2]))
end
-- A wrong saved value never reaches the page: the default stood in
-- before the page was built.
game = world({ enabled = "yes", onlyInInstance = 1, announceDeath = nil })
assert(control(rowByLabel("Enabled"), "CheckButton"):GetChecked() == true, 'a wrong saved switch must show its default, true')
assert(control(rowByLabel("Only in an instance"), "CheckButton"):GetChecked() == false, 'a wrong saved option must show its default, false')
assert(control(rowByLabel("Death"), "CheckButton"):GetChecked() == true, 'a missing saved switch must show its default, true')
print('ok - a fresh install shows the defaults on the check boxes, and a wrong saved value shows its default')

-- The options window calls OnRefresh each time it shows the page. The
-- refresh puts every control on the saved table, so a value changed
-- elsewhere, as /oom off will change it, shows on the page.
game = world()
HealerOOM.SetSetting("enabled", false)
HealerOOM.SetSetting("announceInArenas", true)
HealerOOM.SetSetting("lowManaThreshold", 45)
HealerOOM.SetSetting("oomThreshold", 2)
HealerOOM.SetSetting("deathMessage", "Down.")
HealerOOM.SetSetting("channel", "CUSTOM")
HealerOOM.SetSetting("customChannel", "healercd")
page():OnRefresh()
assert(control(rowByLabel("Enabled"), "CheckButton"):GetChecked() == false, 'OnRefresh must show the master switch off')
assert(control(rowByLabel("Announce in arenas"), "CheckButton"):GetChecked() == true, 'OnRefresh must show the arena option on')
assert(control(rowByLabel("Low mana"), "Slider"):GetValue() == 45 and showsText(rowByLabel("Low mana"), "45%"),
    'OnRefresh must show the saved low-mana threshold and its percent')
assert(control(rowByLabel("Out of mana"), "Slider"):GetValue() == 2 and showsText(rowByLabel("Out of mana"), "2%"),
    'OnRefresh must show the saved out-of-mana threshold and its percent')
assert(control(rowByLabel("Death"), "EditBox"):GetText() == "Down.",
    'OnRefresh must show the saved death message')
assert(control(rowByLabel("Channel"), "DropdownButton"):GetText() == "Custom",
    'OnRefresh must name the saved channel on its drop-down')
assert(control(rowByLabel("Channel"), "EditBox"):IsShown() == true
    and control(rowByLabel("Channel"), "EditBox"):GetText() == "healercd",
    'OnRefresh must show the saved name of the custom channel')
assert(HealerOOMDB.enabled == false and HealerOOMDB.announceInArenas == true
    and HealerOOMDB.lowManaThreshold == 45 and HealerOOMDB.oomThreshold == 2
    and HealerOOMDB.deathMessage == "Down." and HealerOOMDB.channel == "CUSTOM"
    and HealerOOMDB.customChannel == "healercd", 'a refresh must write nothing')
print('ok - OnRefresh puts every control on the saved table and writes nothing')

-- A build that cannot make a check box loses the boxes and nothing
-- else: the page builds with its rows and registers as usual, and the
-- setting keeps its saved value.
game = ADDON(function(w)
    local original = CreateFrame
    CreateFrame = function(kind, ...)
        if kind == "CheckButton" then error("unknown frame type 'CheckButton'", 2) end
        return original(kind, ...)
    end
end)
game:Login({ enabled = false })
assert(control(rowByLabel("Enabled"), "CheckButton") == nil, 'a build without the check box type must get no check box')
assert(#rows() == #ROWS and table.concat(calls(game), ",") == "RegisterCanvasLayoutCategory,RegisterAddOnCategory",
    'a build without the check box type must still get the rows and the registration')
assert(HealerOOMDB.enabled == false, 'a build without the check box type must leave the saved table alone')
print('ok - a build that cannot make a check box loses the boxes and nothing else')

-- The sliders. The two mana rows carry one: the low-mana threshold
-- from 5 to 50 in steps of 5, and the out-of-mana threshold from 1 to
-- 5. Each is a hand-built slider without a Blizzard template: a track,
-- a thumb, and OnValueChanged. The value shows in percent next to the
-- label. A drag writes through the setter, and the slider takes what
-- the setter stored, so a wrong value falls back to the default.
game = world({ lowManaThreshold = 30, oomThreshold = 3 })
local lowRow, oomRow = rowByLabel("Low mana"), rowByLabel("Out of mana")
local low, oom = control(lowRow, "Slider"), control(oomRow, "Slider")
assert(low ~= nil and oom ~= nil, 'the two mana rows must carry a slider')
assert(control(rowByLabel("Death"), "Slider") == nil and control(rowByLabel("Resurrecting"), "Slider") == nil,
    'the death and the resurrecting row must carry no slider')
assert(low.template == nil and oom.template == nil, 'a slider must not use a Blizzard template')
assert(low.orientation == "HORIZONTAL" and low.min == 5 and low.max == 50 and low.step == 5 and low.obeyStep == true,
    'the low-mana slider must run from 5 to 50 in steps of 5, not '
        .. tostring(low.min) .. " to " .. tostring(low.max) .. " in steps of " .. tostring(low.step))
assert(oom.orientation == "HORIZONTAL" and oom.min == 1 and oom.max == 5 and oom.step == 1 and oom.obeyStep == true,
    'the out-of-mana slider must run from 1 to 5, not '
        .. tostring(oom.min) .. " to " .. tostring(oom.max) .. " in steps of " .. tostring(oom.step))
assert(low.thumb ~= nil and oom.thumb ~= nil, 'a hand-built slider must have a thumb')
assert(low:GetValue() == 30 and oom:GetValue() == 3, 'the sliders must show the saved thresholds')
assert(showsText(lowRow, "30%") and showsText(oomRow, "3%"), 'the thresholds must show in percent')
drag(low, 35)
assert(HealerOOMDB.lowManaThreshold == 35 and low:GetValue() == 35 and showsText(lowRow, "35%"),
    'a drag of the low-mana slider to 35 must store 35 and show 35%')
drag(oom, 1)
assert(HealerOOMDB.oomThreshold == 1 and oom:GetValue() == 1 and showsText(oomRow, "1%"),
    'a drag of the out-of-mana slider to 1 must store 1 and show 1%')
drag(low, 27)
assert(HealerOOMDB.lowManaThreshold == 25 and low:GetValue() == 25 and showsText(lowRow, "25%"),
    '27 is off the steps: the default 25 must come back, on the slider and in the saved table')
drag(oom, 2.5)
assert(HealerOOMDB.oomThreshold == 5 and oom:GetValue() == 5 and showsText(oomRow, "5%"),
    '2.5 is off the steps: the default 5 must come back, on the slider and in the saved table')
-- A wrong saved value never reaches the page either.
game = world({ lowManaThreshold = 100, oomThreshold = 0 })
assert(control(rowByLabel("Low mana"), "Slider"):GetValue() == 25, 'a saved threshold out of range must show the default 25')
assert(control(rowByLabel("Out of mana"), "Slider"):GetValue() == 5, 'a saved threshold of zero must show the default 5')
print('ok - the sliders run over their ranges without a template, show the percent, and write through the setter')

-- A threshold change applies at once. With the mana at 30 percent and
-- the low-mana threshold at 25, no line comes. The player opens the
-- page and drags the threshold to 35, and the line goes out on the
-- next poll, without a reload.
game = world(nil, function(w) w.mana.secret = false end)
game.mana.current = 30000
game:Advance(1)
assert(#game.chat.sent == 0, 'at 30 percent and a threshold of 25, no line may come')
game:ShowPage(page())
drag(control(rowByLabel("Low mana"), "Slider"), 35)
game:Advance(0.5)
assert(#game.chat.sent == 1 and game.chat.sent[1].text == "Healer is low mana." and game.chat.sent[1].at == 1.5,
    'the new threshold must apply on the next poll: the line must go out at 1.5')
print('ok - a threshold change takes effect on the next poll, without a reload')

-- The message boxes. Each announcement row carries one, under its note.
-- The box holds at most 120 letters. It shows the saved message: the
-- default comes in grey, as the hint of an empty box, and a message of
-- the player's own comes in the normal colour. Every change writes
-- through the setter, which takes the line breaks out, and an empty
-- message falls back to the default.
local MESSAGE_ROWS = {
    { "Low mana", "lowManaMessage", "Healer is low mana." },
    { "Out of mana", "oomMessage", "Healer is OOM." },
    { "Death", "deathMessage", "Healer has died." },
    { "Resurrecting", "resurrectMessage", "Resurrecting %t." },
}
local function grey(box)
    local r, g, b = box:GetTextColor()
    return r == 0.5 and g == 0.5 and b == 0.5
end
local function white(box)
    local r, g, b = box:GetTextColor()
    return r == 1 and g == 1 and b == 1
end
game = world()
for _, entry in ipairs(MESSAGE_ROWS) do
    local box = control(rowByLabel(entry[1]), "EditBox")
    assert(box ~= nil, 'the row "' .. entry[1] .. '" must carry a message box')
    assert(box:GetMaxLetters() == 120, 'the message box of "' .. entry[1] .. '" must hold at most 120 letters')
    assert(box:GetText() == entry[3], 'the message box of "' .. entry[1] .. '" must show the default, not "' .. tostring(box:GetText()) .. '"')
    assert(grey(box), 'the default must come in grey, as the hint of an empty box')
end
game = world({ lowManaMessage = "Mana is short.", deathMessage = "I am down." })
assert(control(rowByLabel("Low mana"), "EditBox"):GetText() == "Mana is short."
    and white(control(rowByLabel("Low mana"), "EditBox")),
    'a message of the player\'s own must show in the normal colour')
assert(control(rowByLabel("Death"), "EditBox"):GetText() == "I am down."
    and white(control(rowByLabel("Death"), "EditBox")),
    'the second message of the player\'s own must show in the normal colour too')
assert(control(rowByLabel("Out of mana"), "EditBox"):GetText() == "Healer is OOM."
    and grey(control(rowByLabel("Out of mana"), "EditBox")),
    'an announcement the player did not change keeps the grey hint')
-- A wrong saved value never reaches the page: Core put the default in
-- its place, and a long message was cut at the limit.
game = world({ oomMessage = "", lowManaMessage = string.rep("y", 130) })
assert(control(rowByLabel("Out of mana"), "EditBox"):GetText() == "Healer is OOM."
    and grey(control(rowByLabel("Out of mana"), "EditBox")), 'a saved empty message must show its default')
assert(control(rowByLabel("Low mana"), "EditBox"):GetText() == string.rep("y", 120),
    'a saved message over the limit must show its first 120 letters')
print('ok - every announcement row carries a message box, and the default shows in grey as the hint')

-- A player types. Focusing a box that shows the hint empties it, so
-- the typing starts fresh. Each letter writes through the setter at
-- once. The limit of the client stops the text at 120 letters, and the
-- saved message never runs past it. The other boxes keep their hints.
game = world()
local box = control(rowByLabel("Death"), "EditBox")
box:SetFocus()
assert(box:GetText() == "" and HealerOOMDB.deathMessage == "Healer has died.",
    'focusing a box that shows the hint must empty it, and the default must stay saved')
box:Type("I")
assert(box:GetText() == "I" and HealerOOMDB.deathMessage == "I" and white(box),
    'each letter must write through the setter at once')
box:Type(string.rep("x", 130))
assert(box:GetText() == "I" .. string.rep("x", 119) and HealerOOMDB.deathMessage == "I" .. string.rep("x", 119),
    'the text must stop at 120 letters, on the page and in the saved table')
box:ClearFocus()
assert(box:GetText() == "I" .. string.rep("x", 119) and white(box),
    'a message of the player\'s own must stay after the focus leaves')
assert(control(rowByLabel("Resurrecting"), "EditBox"):GetText() == "Resurrecting %t."
    and grey(control(rowByLabel("Resurrecting"), "EditBox")), 'typing in one box must leave the others alone')
print('ok - typing writes through the setter letter by letter and stops at 120 letters')

-- Line breaks come out, through the setter. The box then shows the
-- line that will go out.
game = world()
box = control(rowByLabel("Low mana"), "EditBox")
box:SetFocus()
enter(box, "Line one\nLine two.")
assert(HealerOOMDB.lowManaMessage == "Line oneLine two.",
    'the line break must come out through the setter, not "' .. HealerOOMDB.lowManaMessage .. '"')
box:ClearFocus()
assert(box:GetText() == "Line oneLine two.", 'the box must show the line that will go out')
-- An empty message falls back to the default, and the default comes
-- back as the grey hint once the box is left.
box:SetFocus()
enter(box, "")
assert(HealerOOMDB.lowManaMessage == "Healer is low mana.", 'an empty message must fall back to the default')
box:ClearFocus()
assert(box:GetText() == "Healer is low mana." and grey(box),
    'a cleared and left box must show the default again, in grey')
print('ok - line breaks come out, and an empty message falls back to the default and its grey hint')

-- The drop-downs. The channel and the group type are drop-down buttons
-- on the modern template of the client. They are filled through the
-- menu utility of the client: SetupMenu keeps a generator, and the
-- generator fills the root description with one radio per choice. A
-- click opens the menu, a radio writes its value through the setter,
-- and the label of the button names the value. Say is not offered.
local function choicesOf(dropdown)
    local found = {}
    for _, radio in ipairs(dropdown.menu.radios) do found[radio.data] = radio.text end
    return found
end
game = world()
local channel = control(rowByLabel("Channel"), "DropdownButton")
local groupType = control(rowByLabel("Group type"), "DropdownButton")
assert(channel ~= nil and groupType ~= nil, 'the channel and the group type must be drop-down buttons')
assert(channel.template == "WowStyle1DropdownTemplate" and groupType.template == "WowStyle1DropdownTemplate",
    'the drop-downs must sit on the first modern template of the client')
assert(channel:GetText() == "Party" and groupType:GetText() == "Party",
    'the labels must name the saved values, not "' .. tostring(channel:GetText()) .. '"')
channel:Click()
assert(channel:IsMenuOpen() == true, 'a click must open the menu of the drop-down')
local offered = choicesOf(channel)
assert(offered.PARTY == "Party" and offered.RAID == "Raid" and offered.CUSTOM == "Custom",
    'the channel must offer Party, Raid, and Custom')
assert(offered.SAY == nil and offered.YELL == nil and offered.INSTANCE == nil and offered.WHISPER == nil,
    'Say, and every other chat type, must not be offered')
assert(#channel.menu.radios == 3, 'the channel must offer three choices and no more')
channel.menu.radios[3]:Select()
assert(HealerOOMDB.channel == "CUSTOM" and channel:GetText() == "Custom" and channel:IsMenuOpen() == false,
    'the Custom radio must store CUSTOM, name it on the button, and close the menu')
assert(channel.menu.radios[1].isSelected("PARTY") == false and channel.menu.radios[3].isSelected("CUSTOM") == true,
    'the radios must answer whether they are the saved value')
groupType:Click()
offered = choicesOf(groupType)
assert(offered.PARTY == "Party" and offered.FULL_PARTY == "Full Party" and offered.RAID == "Raid"
    and #groupType.menu.radios == 3, 'the group type must offer Party, Full Party, and Raid')
groupType.menu.radios[2]:Select()
assert(HealerOOMDB.groupType == "FULL_PARTY" and groupType:GetText() == "Full Party",
    'the Full Party radio must store FULL_PARTY and name it on the button')
-- The saved values show on the page, and a wrong one never does.
game = world({ channel = "RAID", groupType = "RAID" })
assert(control(rowByLabel("Channel"), "DropdownButton"):GetText() == "Raid"
    and control(rowByLabel("Group type"), "DropdownButton"):GetText() == "Raid",
    'the drop-downs must show the saved values')
game = world({ channel = "SAY", groupType = "TEAM" })
assert(control(rowByLabel("Channel"), "DropdownButton"):GetText() == "Party"
    and control(rowByLabel("Group type"), "DropdownButton"):GetText() == "Party",
    'a wrong saved value must show its default on the drop-downs')
-- A change made outside the page reaches the labels when the options
-- window refreshes the page.
HealerOOM.SetSetting("groupType", "FULL_PARTY")
page():OnRefresh()
assert(control(rowByLabel("Group type"), "DropdownButton"):GetText() == "Full Party",
    'OnRefresh must put the label on the saved value again')
print('ok - the drop-downs are on the modern template, filled through the menu utility, and name the saved value')

-- The template chain. A template the build lacks makes CreateFrame
-- raise, so the page takes the second modern template, and then a
-- drop-down button without a template, which always works because the
-- type is intrinsic. The menu works the same on each.
game = ADDON(function(w) w:RemoveTemplate("WowStyle1DropdownTemplate") end)
game:Login()
channel = control(rowByLabel("Channel"), "DropdownButton")
assert(channel.template == "WowStyle2DropdownTemplate", 'without the first template, the drop-down must take the second')
pick(channel, "RAID")
assert(HealerOOMDB.channel == "RAID" and channel:GetText() == "Raid", 'the second template must work as the first')
game = ADDON(function(w)
    w:RemoveTemplate("WowStyle1DropdownTemplate")
    w:RemoveTemplate("WowStyle2DropdownTemplate")
end)
game:Login()
channel = control(rowByLabel("Channel"), "DropdownButton")
assert(channel ~= nil and channel.template == nil, 'without both templates, the drop-down must come without one')
assert(channel:GetText() == "Party", 'a template-less drop-down must still name the saved value')
pick(channel, "CUSTOM")
assert(HealerOOMDB.channel == "CUSTOM" and channel:GetText() == "Custom", 'a template-less drop-down must still pick')
-- A build that cannot make a drop-down button at all loses the control
-- and nothing else: the row still names the saved value, as text.
game = ADDON(function(w)
    local original = CreateFrame
    CreateFrame = function(kind, ...)
        if kind == "DropdownButton" then error("unknown frame type 'DropdownButton'", 2) end
        return original(kind, ...)
    end
end)
game:Login({ channel = "RAID", groupType = "FULL_PARTY" })
assert(control(rowByLabel("Channel"), "DropdownButton") == nil, 'a build without the drop-down type must get no drop-down')
assert(showsText(rowByLabel("Channel"), "Raid") and showsText(rowByLabel("Group type"), "Full Party"),
    'without a drop-down button, the rows must still name the saved values')
print('ok - the drop-downs take the first template the build has, down to none, and work on each')

-- The name box of a custom channel is there only for the Custom
-- channel, so the page stays short. It shows the saved name, and every
-- change writes through the setter.
local function lineNamed(row, label)
    for _, line in ipairs(controls(row, "FontString")) do
        if line:GetText() == label then return line end
    end
    return nil
end
game = world()
local channelRow = rowByLabel("Channel")
local nameBox = control(channelRow, "EditBox")
assert(nameBox ~= nil, 'the channel row must carry the name box of a custom channel')
assert(nameBox:IsShown() == false, 'the name box must be hidden while the channel is Party')
assert(lineNamed(channelRow, "Channel name") ~= nil and lineNamed(channelRow, "Channel name"):IsShown() == false,
    'the label of the name box must be hidden while the channel is Party')
local short = page().contentHeight
game = world({ channel = "CUSTOM", customChannel = "healercd" })
channelRow = rowByLabel("Channel")
nameBox = control(channelRow, "EditBox")
assert(nameBox:IsShown() == true and nameBox:GetText() == "healercd",
    'for the Custom channel, the name box must show and hold the saved name')
assert(lineNamed(channelRow, "Channel name"):IsShown() == true, 'for the Custom channel, the label of the name box must show')
assert(page().contentHeight > short, 'the channel row must grow only when the name box shows')
game = world()
channelRow = rowByLabel("Channel")
nameBox = control(channelRow, "EditBox")
pick(control(channelRow, "DropdownButton"), "CUSTOM")
assert(nameBox:IsShown() == true and nameBox:GetText() == "", 'picking Custom must show the name box, empty')
enter(nameBox, "healercd")
assert(HealerOOMDB.customChannel == "healercd", 'the name of the custom channel must write through the setter')
enter(nameBox, "")
assert(HealerOOMDB.customChannel == "", 'an empty name must store an empty name')
pick(control(channelRow, "DropdownButton"), "RAID")
assert(nameBox:IsShown() == false, 'picking another channel must hide the name box again')
assert(page().contentHeight == short, 'and the channel row must be short again')
print('ok - the name box of a custom channel shows only for the Custom channel and writes through the setter')

-- The manual announce row shows the text of the macro, so that the
-- player can copy it. The last row shows the version, so that the
-- player can report it. The version comes from the manifest through
-- GetAddOnMetadata. Without an answer, the constant of Core stands in.
game = world()
assert(showsText(rowByLabel("Manual announce"), "/oom now"), 'the manual announce row must show the macro text /oom now')
assert(showsText(rowByLabel("Defaults"), "Version 0.1.0"), 'the page must show the version of the manifest')
game = ADDON(function()
    GetAddOnMetadata = function(_, field) if field == "Version" then return "9.9.9" end end
end)
game:Login()
assert(showsText(rowByLabel("Defaults"), "Version 9.9.9"),
    'the page must show the version that GetAddOnMetadata answers')
local NO_ANSWER = {
    { "a build without GetAddOnMetadata", function(w) w:RemoveApi("GetAddOnMetadata") end },
    { "a GetAddOnMetadata that raises", function() GetAddOnMetadata = function() error("not ready") end end },
    { "a GetAddOnMetadata that answers nothing", function() GetAddOnMetadata = function() end end },
    { "a GetAddOnMetadata that answers a number", function() GetAddOnMetadata = function() return 7 end end },
    { "a GetAddOnMetadata that answers an empty string", function() GetAddOnMetadata = function() return "" end end },
}
for _, case in ipairs(NO_ANSWER) do
    game = ADDON(case[2])
    game:Login()
    assert(showsText(rowByLabel("Defaults"), "Version 0.1.0"),
        'with ' .. case[1] .. ', the page must show the version constant of Core')
end
print('ok - the page shows the macro text and the version, from the manifest or from Core')

-- The Reset button. The first click only asks, and changes nothing. A
-- second click within five seconds puts every setting back to its
-- default through the setter of Core, and the page shows the defaults
-- again at once. The button says that it is armed, and that the reset
-- happened.
local CHANGED = {
    enabled = false, channel = "CUSTOM", customChannel = "healercd", groupType = "RAID",
    onlyInInstance = true, announceInArenas = true,
    announceLowMana = false, announceOutOfMana = false, announceDeath = false, announceResurrect = false,
    lowManaThreshold = 50, oomThreshold = 1,
    lowManaMessage = "Low.", oomMessage = "OOM.", deathMessage = "Dead.", resurrectMessage = "Rez %t.",
}
game = world(CHANGED)
local resetRow = rowByLabel("Defaults")
local resetButton = control(resetRow, "Button")
assert(resetButton ~= nil, 'the Defaults row must carry the Reset button')
assert(resetButton.template == "UIPanelButtonTemplate", 'the Reset button must be the client\'s own button')
assert(resetButton:GetText() == "Reset to defaults", 'the Reset button must offer to reset to defaults')
resetButton:Click()
assert(resetButton:GetText() == "Click again to reset", 'the first click must ask for a second click')
for key, value in pairs(CHANGED) do
    assert(HealerOOMDB[key] == value, 'the first click must change nothing: ' .. key .. ' must stay ' .. tostring(value))
end
-- A second click within the five seconds restores every default. The
-- spy proves that every setting goes back through the setter of Core,
-- and the page shows what the setters stored.
local seen = {}
local original = HealerOOM.SetSetting
HealerOOM.SetSetting = function(key, value)
    seen[key] = value
    return original(key, value)
end
game:Advance(4.5)
resetButton:Click()
HealerOOM.SetSetting = original
for key, value in pairs(HealerOOM.DEFAULTS) do
    assert(seen[key] == value, 'the second click must put ' .. key .. ' back through the setter')
    assert(HealerOOMDB[key] == value, 'the second click must store the default of ' .. key)
end
assert(control(rowByLabel("Enabled"), "CheckButton"):GetChecked() == true, 'the page must show the master switch on again')
assert(control(rowByLabel("Only in an instance"), "CheckButton"):GetChecked() == false, 'the page must show the option off again')
assert(control(rowByLabel("Channel"), "DropdownButton"):GetText() == "Party", 'the page must show the Party channel again')
assert(control(rowByLabel("Group type"), "DropdownButton"):GetText() == "Party", 'the page must show the Party group type again')
assert(control(rowByLabel("Low mana"), "Slider"):GetValue() == 25 and showsText(rowByLabel("Low mana"), "25%"),
    'the page must show the low-mana threshold at 25 percent again')
assert(control(rowByLabel("Out of mana"), "Slider"):GetValue() == 5 and showsText(rowByLabel("Out of mana"), "5%"),
    'the page must show the out-of-mana threshold at 5 percent again')
assert(control(rowByLabel("Death"), "EditBox"):GetText() == "Healer has died."
    and grey(control(rowByLabel("Death"), "EditBox")), 'the page must show the default death message as the grey hint again')
assert(control(rowByLabel("Channel"), "EditBox"):IsShown() == false, 'the page must hide the name box of the custom channel again')
assert(resetButton:GetText() == "Settings reset", 'the button must say that the settings were reset')
print('ok - the first Reset click asks, and a second click within five seconds restores every default through the setter')

-- A second click after five seconds only asks again. It restores
-- nothing, and the button goes back to its first label on its own. A
-- click within five seconds of that late one then resets.
game = world()
resetButton = control(rowByLabel("Defaults"), "Button")
resetButton:Click()
HealerOOM.SetSetting("enabled", false)
game:Advance(5.5)
assert(resetButton:GetText() == "Reset to defaults", 'after five seconds, the Reset button must stop asking')
resetButton:Click()
assert(resetButton:GetText() == "Click again to reset", 'a late click must only ask again')
assert(HealerOOMDB.enabled == false, 'a late click must restore nothing')
game:Advance(1)
resetButton:Click()
assert(HealerOOMDB.enabled == true and resetButton:GetText() == "Settings reset",
    'the click after a late one must reset, because the late click armed the button again')
print('ok - a Reset click after five seconds only asks again and restores nothing')

-- The status block. While the page is shown, it says what the addon does
-- and which gate fails. Its lines are the texts of the Status row under
-- its label and its note. Each scenario opens the page the way the
-- options window does and reads the block the way the player does.
local function statusLines()
    local found = texts(rowByLabel("Status"))
    local lines = {}
    for index = 3, #found do lines[#lines + 1] = found[index] end
    return lines
end
local function statusLine(prefix)
    for _, line in ipairs(statusLines()) do
        if line:sub(1, #prefix) == prefix then return line end
    end
    return nil
end
local function assertLine(prefix, expected)
    local line = statusLine(prefix)
    assert(line == expected, 'the status block must say "' .. expected .. '", not "' .. tostring(line) .. '"')
end

-- A healer in a party of five in the open world, on a client that hides
-- the mana and closes the layout channel: strategy C is at work, every
-- gate passes for three of the four lines, and the low mana line has no
-- answer.
game = world()
game:ShowPage(page())
assertLine("Mana reader: ", "Mana reader: strategy C: failed casts only; the zero-mana rule does not apply")
assertLine("Role: ", "Role: Healer")
assertLine("Group type: ", "Group type: Party")
assertLine("Group: ", "Group: a party of 5")
assertLine("Instance type: ", "Instance type: none")
assertLine("Channel: ", "Channel: Party")
assertLine("First failing gate: ",
    "First failing gate: 9, mana reader: strategy C sees failed casts only: the low mana line has no answer")
-- With the low mana announcement off, that line is not waited for, and
-- every gate passes for the lines that are on.
game = world({ announceLowMana = false })
game:ShowPage(page())
assert(statusLine("First failing gate: ") == nil, 'no line may be reported when every gate passes')
assertLine("Every gate passes: ", "Every gate passes: the lines can go out")
-- On a client that shows the mana numbers, strategy A is at work and
-- every gate passes for all four lines.
game = world(nil, function(w) w.mana.secret = false end)
game:ShowPage(page())
assertLine("Mana reader: ", "Mana reader: strategy A: the game shows the mana numbers")
assertLine("Every gate passes: ", "Every gate passes: the lines can go out")
-- With no strategy at all, the reader says why, and both mana lines
-- fail gate 9. The maximum is hidden too, so that strategy B reports
-- the one reason and not the failure of a probe.
game = world(nil, function(w)
    w:RemoveApi("InCombatLockdown")
    w.mana.maxSecret = true
end)
game:ShowPage(page())
assertLine("Mana reader: ",
    "Mana reader: no strategy works: the mana cannot be read (A: the mana is hidden; B: the maximum mana is hidden; C: the client has no combat question)")
assertLine("First failing gate: ", "First failing gate: 9, mana reader: the mana cannot be read: no strategy works")
print('ok - the status block names the strategy and the state of the mana reader, and the gate that fails')

-- The first failing gate, for each gate of the specification, with its
-- reason. Each row is one world: what it changes, the gate that fails,
-- and the line the player reads. The reasons are the reasons of
-- Context.
local GATE_WORLDS = {
    { "the master switch is off", { enabled = false }, nil,
        "First failing gate: 1, switches: the master switch is off" },
    { "the player is on their own", nil, function(g) g.group:SetSolo() end,
        "First failing gate: 2, group: you are not in a group" },
    { "the group type is Raid and the player is in a party", { groupType = "RAID" }, nil,
        "First failing gate: 3, group type: the group type is Raid, and you are not in a raid" },
    { "the role is Tank", nil, function(g) g.player.role = "TANK" end,
        "First failing gate: 4, role: your assigned role is TANK, not Healer" },
    { "the player is in a battleground", nil, function(g) g.instance:Enter("pvp", "Warsong Gulch") end,
        "First failing gate: 5, battleground and arena: you are in a battleground" },
    { "the only-in-instance option is on in the open world", { onlyInInstance = true }, nil,
        "First failing gate: 6, only in instance: the only-in-instance option is on, and you are not in an instance" },
    { "the player is dead", nil, function(g)
        g.player.dead = true
        g:Fire("PLAYER_DEAD")
    end, "First failing gate: 7, alive: you are dead" },
    { "the chat lockdown is on", nil, function(g) g.chat.lockdown = true end,
        "First failing gate: 8, channel: the game blocks addon chat: the chat lockdown is on" },
}
for _, entry in ipairs(GATE_WORLDS) do
    game = world(entry[2])
    if entry[3] then entry[3](game) end
    game:ShowPage(page())
    assertLine("First failing gate: ", entry[4])
end
-- Every announcement off is a gate that fails too: nothing is waited for.
game = world({
    announceLowMana = false, announceOutOfMana = false, announceDeath = false, announceResurrect = false,
})
game:ShowPage(page())
assertLine("First failing gate: ", "First failing gate: 1, switches: every announcement is off")
-- An announcement that is off is not reported: with the low mana line
-- off under strategy C, the other lines all pass.
game = world({ announceLowMana = false })
game.player.role = "DAMAGER"
game:ShowPage(page())
assertLine("First failing gate: ", "First failing gate: 4, role: your assigned role is DAMAGER, not Healer")
print('ok - the status block names the first failing gate, for each gate, with its reason')

-- The role line. A role that is not Healer comes with the way to set
-- it, because that is why nothing comes.
local HOW_TO = ". To let the lines go out, set your role to Healer in the group frames."
local ROLES = {
    { "HEALER", "Role: Healer" },
    { "NONE", "Role: not set" .. HOW_TO },
    { "TANK", "Role: Tank" .. HOW_TO },
    { "DAMAGER", "Role: Damager" .. HOW_TO },
}
for _, entry in ipairs(ROLES) do
    game = world()
    game.player.role = entry[1]
    game:ShowPage(page())
    assertLine("Role: ", entry[2])
end
-- The other facts: the group type of the settings, the shape and the
-- size of the group, the instance type, and the channel.
local FACTS = {
    { "a raid of eight under Full Party", { groupType = "FULL_PARTY" }, function(g) g.group:SetRaid(8) end,
        "Group type: Full Party", "Group: a raid of 8" },
    { "a party of two under Raid", { groupType = "RAID" }, function(g) g.group:SetParty(2) end,
        "Group type: Raid", "Group: a party of 2" },
    { "no group", nil, function(g) g.group:SetSolo() end, "Group type: Party", "Group: none" },
}
for _, entry in ipairs(FACTS) do
    game = world(entry[2])
    entry[3](game)
    game:ShowPage(page())
    assertLine("Group type: ", entry[4])
    assertLine("Group: ", entry[5])
end
local PLACES = {
    { "the open world", function(g) g.instance:Leave() end, "Instance type: none" },
    { "a dungeon", function(g) g.instance:Enter("party", "The Deadmines") end, "Instance type: party" },
    { "a raid instance", function(g) g.instance:Enter("raid", "Molten Core") end, "Instance type: raid" },
    { "an arena", function(g) g.instance:Enter("arena", "Nagrand Arena") end, "Instance type: arena" },
    { "a battleground", function(g) g.instance:Enter("pvp", "Warsong Gulch") end, "Instance type: pvp" },
}
for _, entry in ipairs(PLACES) do
    game = world()
    entry[2](game)
    game:ShowPage(page())
    assertLine("Instance type: ", entry[3])
end
game = world({ channel = "RAID", groupType = "RAID" })
game.group:SetRaid(8)
game:ShowPage(page())
assertLine("Channel: ", "Channel: Raid")
game = world({ channel = "CUSTOM", customChannel = "healercd" })
game:ShowPage(page())
assertLine("Channel: ", "Channel: Custom (healercd)")
print('ok - the status block names the role, with the way to set it, the group, the instance, and the channel')

-- The block follows the world while the page is shown: it is written
-- again on every poll, and not only when the page opens. A role change
-- shows on the next poll. While the page is hidden, nothing is written:
-- the block keeps its last text until the page is shown again.
game = world()
game:ShowPage(page())
assertLine("Role: ", "Role: Healer")
game.player.role = "TANK"
game:Advance(0.5)
assertLine("Role: ", "Role: Tank" .. HOW_TO)
assertLine("First failing gate: ", "First failing gate: 4, role: your assigned role is TANK, not Healer")
game:HidePage(page())
game.player.role = "HEALER"
game:Advance(2)
assertLine("Role: ", "Role: Tank" .. HOW_TO)
assertLine("First failing gate: ", "First failing gate: 4, role: your assigned role is TANK, not Healer")
game:ShowPage(page())
assertLine("Role: ", "Role: Healer")
assertLine("First failing gate: ",
    "First failing gate: 9, mana reader: strategy C sees failed casts only: the low mana line has no answer")
print('ok - the status block refreshes on every poll while the page is shown, and not while it is hidden')

-- The exact percent. The line shows the exact mana in percent, by the
-- binary search of the mana reader, and it is computed only while the
-- page is shown: the page turns the switch of the reader on when it is
-- shown and off when it is hidden. One search runs per poll, two a
-- second, under the four the specification allows. The count of the
-- reads of the mana shows what was asked: with the page hidden, ten
-- polls ask the two thresholds only, 20 reads; with the page shown at
-- 50 percent, a poll asks the two thresholds and one search of six
-- questions, 8 reads.
game = world(nil, function(w) w.mana.secret = false end)
local function reads(during)
    local before = game.mana.reads
    game:Advance(during)
    return game.mana.reads - before
end
assert(reads(5) == 20, 'with the page hidden, ten polls must run no search: 20 reads, not ' .. reads(0))
game:ShowPage(page())
assertLine("Exact mana: ", "Exact mana: no answer")
assert(reads(0.5) == 8, 'the first poll with the page shown must run one search: 8 reads, not ' .. reads(0))
assertLine("Exact mana: ", "Exact mana: 50%")
assert(reads(5) == 80, 'then one search per poll and never more: ten polls ask 80 reads, not ' .. reads(0))
-- The percent is the floor of 100 times the mana over the maximum, and
-- the line follows the mana on the next poll. The maximum is 100000.
local PERCENTS = {
    { 12345, "Exact mana: 12%" }, { 99999, "Exact mana: 99%" }, { 100000, "Exact mana: 100%" },
    { 1, "Exact mana: 0%" }, { 0, "Exact mana: 0%" }, { 25999, "Exact mana: 25%" },
    { 26000, "Exact mana: 26%" }, { 33000, "Exact mana: 33%" },
}
for _, entry in ipairs(PERCENTS) do
    game.mana.current = entry[1]
    game:Advance(1)
    assertLine("Exact mana: ", entry[2])
end
-- Hidden again, the search stops at once: no read beyond the predicates
-- of the monitor.
game:HidePage(page())
assert(reads(5) == 20, 'with the page hidden again, no search may run: 20 reads in ten polls, not ' .. reads(0))
-- Under strategy C no predicate has an answer, so there is no exact
-- percent, and the page shown reads nothing.
game = world()
game:ShowPage(page())
local probing = game.mana.reads
game:Advance(5)
assertLine("Exact mana: ", "Exact mana: no answer")
assert(game.mana.reads == probing, 'under strategy C, the page shown must read nothing')
print('ok - the exact percent shows only while the page is shown, one search per poll')

-- The last dropped line. When the Announcer drops a line, the status
-- block shows the line and the reason, so that the player can fix the
-- cause without a forum post. The block shows the last drop of the
-- session, and it says so when nothing was dropped.
game = world()
game:ShowPage(page())
assertLine("Last dropped line: ", "Last dropped line: none")
-- A line that waits while the chat lockdown is on is dropped with the
-- reason of gate 8 on the next poll, and the block shows it on that
-- poll.
game = world()
game.chat.lockdown = true
game:ShowPage(page())
HealerOOM.Announcer.Request("DEATH", "Healer has died.")
assertLine("Last dropped line: ", "Last dropped line: none")
game:Advance(0.5)
assert(#game.chat.sent == 0, 'no line may go out under the chat lockdown')
assertLine("Last dropped line: ",
    'Last dropped line: "Healer has died.": the game blocks addon chat: the chat lockdown is on')
-- A waiting line that is no longer true is dropped with that reason,
-- and a later drop replaces the earlier one on the block.
game = world()
game:ShowPage(page())
HealerOOM.Announcer.Request("OUT_OF_MANA", "Healer is OOM.", function() return false end)
game:Advance(0.5)
assertLine("Last dropped line: ", 'Last dropped line: "Healer is OOM.": it is no longer true')
HealerOOM.Announcer.Request("RESURRECT", "Resurrecting %t.", nil, nil)
game.chat.lockdown = true
game:Advance(0.5)
assertLine("Last dropped line: ",
    'Last dropped line: "Resurrecting %t.": the game blocks addon chat: the chat lockdown is on')
print('ok - the status block shows the last dropped line with its reason')
