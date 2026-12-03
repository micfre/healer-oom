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
-- A saved table and a setup function change that world.
local function world(saved, setup)
    local game = ADDON(setup)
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
-- refresh puts the boxes on the saved table, so a switch changed
-- elsewhere, as /oom off will change it, shows on the page.
game = world()
HealerOOM.SetSetting("enabled", false)
HealerOOM.SetSetting("announceInArenas", true)
page():OnRefresh()
assert(control(rowByLabel("Enabled"), "CheckButton"):GetChecked() == false, 'OnRefresh must show the master switch off')
assert(control(rowByLabel("Announce in arenas"), "CheckButton"):GetChecked() == true, 'OnRefresh must show the arena option on')
assert(HealerOOMDB.enabled == false and HealerOOMDB.announceInArenas == true, 'a refresh must write nothing')
print('ok - OnRefresh puts the check boxes on the saved table and writes nothing')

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
