-- Options of Healer OOM: the options page. The player reaches every
-- setting through Options, AddOns, Healer OOM, and the page is a canvas
-- of hand-built rows that the game registers through its modern
-- settings API.
--
-- The registration. The page is one frame, parented to UIParent and
-- hidden. On ADDON_LOADED, for this addon, the page is built and
-- registered: Settings.RegisterCanvasLayoutCategory(page, "Healer OOM")
-- answers a category, and Settings.RegisterAddOnCategory(category) puts
-- it under AddOns. The old interface-options functions are not used on
-- this client. The settings API may not be there when the addon loads,
-- and the client may refuse a call, so every call goes through a type
-- check and a protected call, and PLAYER_LOGIN tries once more what did
-- not go through. The options window does the rest: it re-parents the
-- page to its canvas, shows it, hides it when the player leaves the
-- category, and calls OnRefresh each time it shows the page.
--
-- The rows. Each row is a frame with a label and one line of note in
-- the normal font. From top to bottom: the master switch; the channel
-- drop-down with the name box of a custom channel; the group-type
-- drop-down; the only-in-instance switch; the announce-in-arenas
-- switch; the four announcement rows, each with its switch, its message
-- box, and, for the two mana rows, a slider; the manual announce row
-- with the macro text; the status block; the Reset button and the
-- version.
--
-- The settings. The page shows the saved table and writes every change
-- through the setters of Core, so a wrong value falls back to its
-- default and every change applies at once. Nothing needs a reload. The
-- page never writes the saved table itself.
--
-- The status block. While the page is shown, the whole block refreshes
-- on every poll, and the mana reader searches for the exact percent: the
-- page turns the switch of the reader on when it is shown and off when
-- it is hidden, so nothing is computed while the page is hidden.

local ADDON_NAME, ns = ...

local Options = {}
ns.Options = Options

-- The name of the page in the options window.
local TITLE = "Healer OOM"

-- The layout of the page, in pixels. A row is a frame across the page,
-- inset from both sides, with the height of its content. The label sits
-- at the top-left of the row and the note one line under it, the way
-- the LayerSwap page reads. A check row is one check box, a label, and
-- one line of note. The rows that carry more keep it under the note.
local INSET = 16
local GAP = 8
local CHECK_ROW = 36
local BOX_ROW = 62
local SLIDER_ROW = 86
local MACRO_ROW = 58
local BUTTON_Y = -38
local BUTTON_ROW = 66
local STATUS_LINES = 9
local STATUS_PITCH = 30
local STATUS_ROW = 18 + STATUS_LINES * STATUS_PITCH + 6
local CHECK_X = 0
local TEXT_X = 36
local NOTE_Y = -18
local SLIDER_Y = -64
local SLIDER_WIDTH = 200
local SLIDER_HEIGHT = 16
local BOX_Y = -38
local BOX_WIDTH = 300
local BOX_HEIGHT = 20
local BOX_X = 100
local DROPDOWN_WIDTH = 130
local DROPDOWN_HEIGHT = 24

-- The choices of the two drop-downs, in the order the menu offers them:
-- the text of the radio and the value it stores. The channel never
-- offers Say: the client wants a key press for it.
local CHANNELS = {
    { "Party", "PARTY" }, { "Raid", "RAID" }, { "Custom", "CUSTOM" },
}
local GROUP_TYPES = {
    { "Party", "PARTY" }, { "Full Party", "FULL_PARTY" }, { "Raid", "RAID" },
}

-- What the roles of the game are called on the page.
local ROLE_NAMES = { HEALER = "Healer", TANK = "Tank", DAMAGER = "Damager", NONE = "not set" }

-- The announcements in the order of their priority, for the status block.
local KINDS = { "DEATH", "OUT_OF_MANA", "RESURRECT", "LOW_MANA" }

-- The lines of the status block, in order.
local READER, EXACT, ROLE, GROUP_TYPE, GROUP, INSTANCE, CHANNEL, GATE, DROPPED = 1, 2, 3, 4, 5, 6, 7, 8, 9

-- The atlas of the thumb of the client's own sliders. The slider is
-- built by hand, without a Blizzard template, and takes the same thumb.
local THUMB = "Minimal_SliderBar_Button"

-- The colours of the text of a message box: grey for the hint, which is
-- the default standing in for an empty message, and white for a message
-- of the player's own.
local HINT_RED, HINT_GREEN, HINT_BLUE = 0.5, 0.5, 0.5
local OWN_RED, OWN_GREEN, OWN_BLUE = 1, 1, 1

-- The manual announce, as the player puts it in a macro.
local MACRO_TEXT = "/oom now"

-- The Reset button. The first click asks, and a second click within
-- five seconds restores every default. The button says what it waits
-- for, then what it did.
local RESET_TEXT = "Reset to defaults"
local RESET_ASK = "Click again to reset"
local RESET_DONE = "Settings reset"
local RESET_WINDOW = 5
local RESET_DONE_FOR = 3

-- The version of the addon: the manifest answers through
-- GetAddOnMetadata, behind a type check and a protected call. A client
-- that does not answer, or answers nothing usable, gets the constant of
-- Core.
local function version()
    if type(GetAddOnMetadata) == "function" then
        local ok, value = pcall(GetAddOnMetadata, ADDON_NAME, "Version")
        if ok and type(value) == "string" and value ~= "" then return value end
    end
    return ns.VERSION
end

-- The page, the category its registration answered, and whether the
-- category is under AddOns.
local page = nil
local category = nil
local registered = false

-- The rows of the page, from top to bottom, each with its frame and
-- the height of its content.
local rows = {}

-- The check boxes of the page, by setting.
local checks = {}

-- The sliders of the page, by setting: the slider, the text of its
-- value, and a flag that keeps the slider quiet while the page puts it
-- on a value.
local sliders = {}

-- The message boxes of the page, by setting: the box, and flags for
-- the hint it shows and for the moments the page sets its text.
local boxes = {}

-- The drop-downs of the page, by setting: the button of the drop-down,
-- or a text when the build has no drop-down button, and the choices.
local dropdowns = {}

-- The name box of a custom channel: the row it sits on, the box, its
-- label, and a flag for the moments the page sets its text.
local channelName = nil

-- The Reset button, and the moment its first click armed it. A click
-- within the window of the first one restores the defaults.
local resetButton = nil
local resetArmedAt = nil

-- The texts of the status block, in the order of its lines.
local statusLines = {}

-- Makes a frame of a widget type on the first template the build has,
-- through protected calls: a template the build lacks makes CreateFrame
-- raise, as it does for an unknown frame type. The widget types are
-- intrinsic to the client, so the frame without a template is the last
-- resort. When even that fails, the answer is nil and the page goes on
-- without the control.
local function create(frameType, parent, ...)
    for index = 1, select("#", ...) do
        local ok, frame = pcall(CreateFrame, frameType, nil, parent, (select(index, ...)))
        if ok and type(frame) == "table" then return frame end
    end
    local ok, frame = pcall(CreateFrame, frameType, nil, parent)
    if ok then return frame end
    return nil
end

-- Lays the rows out from the top of the page, one under the other, and
-- tells the scroll frame of the options window how far the content
-- reaches.
local function layout()
    local down = INSET
    for _, row in ipairs(rows) do
        local frame = row.frame
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", page, "TOPLEFT", INSET, -down)
        frame:SetPoint("TOPRIGHT", page, "TOPRIGHT", -INSET, -down)
        frame:SetHeight(row.height)
        down = down + row.height + GAP
    end
    page.contentHeight = down
end

-- A line of text on a frame, in a font of the client, one line high.
-- With a place, the line sits there, and a line bound to the right
-- edge of its frame cannot run past the row.
local function text(parent, font, x, y, bound)
    local field = parent:CreateFontString(nil, "OVERLAY", nil)
    if type(font) == "table" then field:SetFontObject(font) end
    field:SetJustifyH("LEFT")
    field:SetWordWrap(false)
    if x ~= nil then field:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
    if bound then field:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -TEXT_X, y) end
    return field
end

-- Makes one row of the page: a frame of a height, with its label in
-- the normal font and its note under it. The record keeps the frame,
-- the height, and the label, for the controls that sit by the label.
local function row(height, label, note)
    local frame = CreateFrame("Frame", nil, page)
    local record = { frame = frame, height = height }
    rows[#rows + 1] = record
    record.label = text(frame, GameFontNormal, TEXT_X, 0, true)
    record.label:SetText(label)
    text(frame, GameFontHighlight, TEXT_X, NOTE_Y, true):SetText(note)
    return record
end

-- Puts the client's own check box for a switch on a row, at the left
-- of the row. The client flips the box before OnClick runs, so the
-- handler reads the box and writes that value through the setter. The
-- setter answers what it stored, and the box follows that answer.
local function addCheck(record, setting)
    local frame = create("CheckButton", record.frame, "UICheckButtonTemplate")
    if frame == nil then return end
    frame:SetPoint("TOPLEFT", record.frame, "TOPLEFT", CHECK_X, 0)
    frame:SetScript("OnClick", function(self)
        local stored = ns.SetSetting(setting, self:GetChecked())
        self:SetChecked(stored == true)
    end)
    checks[setting] = frame
end

-- Shows a threshold on its slider and in its value text, in percent.
-- The slider is quiet while the page sets it, so setting it writes
-- nothing back.
local function showThreshold(entry, value)
    entry.quiet = true
    entry.slider:SetValue(value)
    entry.quiet = false
    entry.value:SetText(value .. "%")
end

-- Puts a hand-built slider for a threshold on a row, under its note:
-- a horizontal slider without a Blizzard template, with a grey track
-- and the thumb of the client's own sliders. The value shows in
-- percent next to the label. A drag writes through the setter, and the
-- slider and the text take what the setter stored, so a wrong value
-- falls back to the default of its setting.
local function addSlider(record, setting, range)
    local frame = create("Slider", record.frame)
    if frame == nil then return end
    frame:SetOrientation("HORIZONTAL")
    frame:SetMinMaxValues(range.min, range.max)
    frame:SetValueStep(range.step)
    frame:SetObeyStepOnDrag(true)
    frame:SetPoint("TOPLEFT", record.frame, "TOPLEFT", TEXT_X, SLIDER_Y)
    frame:SetSize(SLIDER_WIDTH, SLIDER_HEIGHT)
    local track = frame:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -6)
    track:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 6)
    track:SetColorTexture(0.3, 0.3, 0.3, 0.9)
    frame:SetThumbTexture(THUMB)

    local entry = { slider = frame, quiet = false }
    entry.value = text(record.frame, GameFontHighlight)
    entry.value:SetPoint("LEFT", record.label, "RIGHT", 8, 0)
    frame:SetScript("OnValueChanged", function(_, value)
        if entry.quiet then return end
        showThreshold(entry, ns.SetSetting(setting, value))
    end)
    sliders[setting] = entry
end

-- Shows a saved message in its box. The default is the hint of an empty
-- box and comes in grey; a message of the player's own is text and
-- comes in white. The box is quiet while the page sets its text, so
-- showing a message writes nothing back.
local function showMessage(entry, message)
    entry.hint = message == ns.DEFAULTS[entry.setting]
    entry.quiet = true
    entry.box:SetText(message)
    entry.quiet = false
    if entry.hint then
        entry.box:SetTextColor(HINT_RED, HINT_GREEN, HINT_BLUE, 1)
    else
        entry.box:SetTextColor(OWN_RED, OWN_GREEN, OWN_BLUE, 1)
    end
end

-- Puts the message box of an announcement on a row, under its note,
-- with a label at its left. The client cuts the text at the limit of
-- letters, which is the limit of a line. Every change writes through
-- the setter, which takes the line breaks out and puts the default in
-- the place of an empty message. A box that shows the hint is empty:
-- focus empties it for real, so the typing starts fresh. When the focus
-- leaves, the box shows the saved message again.
local function addMessage(record, setting)
    local frame = create("EditBox", record.frame, "InputBoxTemplate")
    if frame == nil then return end
    frame:SetPoint("TOPLEFT", record.frame, "TOPLEFT", BOX_X, BOX_Y)
    frame:SetSize(BOX_WIDTH, BOX_HEIGHT)
    frame:SetMaxLetters(ns.MESSAGE_LIMIT)
    text(record.frame, GameFontHighlight, TEXT_X, BOX_Y + 3):SetText("Message")

    local entry = { box = frame, setting = setting, quiet = false, hint = false }
    frame:SetScript("OnEditFocusGained", function(self)
        if not entry.hint then return end
        entry.hint = false
        entry.quiet = true
        self:SetText("")
        entry.quiet = false
        self:SetTextColor(OWN_RED, OWN_GREEN, OWN_BLUE, 1)
    end)
    frame:SetScript("OnTextChanged", function(self)
        if entry.quiet then return end
        ns.SetSetting(setting, self:GetText())
    end)
    frame:SetScript("OnEditFocusLost", function()
        showMessage(entry, ns.GetSetting(setting))
    end)
    boxes[setting] = entry
end

-- Makes an announcement row: its switch, its message box, and, for a
-- mana line, the slider of its threshold.
local function announcement(kind, label, note, threshold, range)
    local info = ns.ANNOUNCEMENTS[kind]
    local record = row(threshold ~= nil and SLIDER_ROW or BOX_ROW, label, note)
    addCheck(record, info.switch)
    addMessage(record, info.message)
    if threshold ~= nil then addSlider(record, threshold, range) end
end

-- Puts the name box of a custom channel on the channel row, under the
-- note, with its label. Every change writes through the setter.
local function addChannelName(record)
    local entry = { record = record, quiet = false }
    entry.label = text(record.frame, GameFontHighlight, TEXT_X, BOX_Y + 3)
    entry.label:SetText("Channel name")
    local frame = create("EditBox", record.frame, "InputBoxTemplate")
    if frame ~= nil then
        frame:SetPoint("TOPLEFT", record.frame, "TOPLEFT", BOX_X, BOX_Y)
        frame:SetSize(BOX_WIDTH, BOX_HEIGHT)
        frame:SetScript("OnTextChanged", function(self)
            if entry.quiet then return end
            ns.SetSetting("customChannel", self:GetText())
        end)
        entry.box = frame
    end
    channelName = entry
end

-- Shows the name box only for the Custom channel, on the saved name,
-- and gives the channel row the height of what it shows. The rows under
-- it move up and down with that, so the page stays short.
local function syncChannelName()
    if channelName == nil then return end
    local custom = ns.GetSetting("channel") == "CUSTOM"
    channelName.quiet = true
    if channelName.box ~= nil then
        channelName.box:SetText(ns.GetSetting("customChannel"))
        channelName.box:SetShown(custom)
    end
    channelName.quiet = false
    channelName.label:SetShown(custom)
    local height = custom and BOX_ROW or CHECK_ROW
    if channelName.record.height ~= height then
        channelName.record.height = height
        layout()
    end
end

-- Calls a game function through a type check and a protected call, and
-- answers its first value, or nil when the function is absent, when it
-- raises, or when it answers nothing.
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return value
end

-- The text of a value among the choices of a drop-down, or "unknown"
-- for a value that is not there.
local function nameOf(choices, value)
    for _, choice in ipairs(choices) do
        if choice[2] == value then return choice[1] end
    end
    return "unknown"
end

-- Names the saved value of a drop-down: the button builds its menu
-- again, which puts the label on the selection, and a text shows the
-- name of the value.
local function showDropdown(entry)
    if entry.button ~= nil then
        if type(entry.button.GenerateMenu) == "function" then
            pcall(entry.button.GenerateMenu, entry.button)
        end
    elseif entry.text ~= nil then
        entry.text:SetText(nameOf(entry.choices, ns.GetSetting(entry.setting)))
    end
end

-- Puts a drop-down on a row, next to its label: a drop-down button on
-- the first modern template the build has, filled through the menu
-- utility of the client. The generator makes one radio per choice. A
-- radio answers whether it is the saved value, and picking one writes
-- the value through the setter. The label of the button names the saved
-- value; when the value changes outside the menu, the page builds the
-- menu again, as the client asks for. A build without the drop-down
-- button keeps the label as a text.
local function addDropdown(record, setting, choices)
    local entry = { setting = setting, choices = choices }
    local button = create("DropdownButton", record.frame, "WowStyle1DropdownTemplate", "WowStyle2DropdownTemplate")
    if button ~= nil then
        button:SetPoint("LEFT", record.label, "RIGHT", 8, 0)
        button:SetSize(DROPDOWN_WIDTH, DROPDOWN_HEIGHT)
        local function isSelected(data)
            return ns.GetSetting(setting) == data
        end
        local function setSelected(data)
            ns.SetSetting(setting, data)
            showDropdown(entry)
            syncChannelName()
        end
        button:SetupMenu(function(_, root)
            for _, choice in ipairs(choices) do
                root:CreateRadio(choice[1], isSelected, setSelected, choice[2])
            end
        end)
        entry.button = button
    else
        entry.text = text(record.frame, GameFontHighlight)
        entry.text:SetPoint("LEFT", record.label, "RIGHT", 8, 0)
    end
    dropdowns[setting] = entry
end

-- Puts every control of the page on the saved value of its setting,
-- read through the getter. The page is built on the saved table, and
-- OnRefresh runs it again each time the options window shows the page.
local function sync()
    for setting, frame in pairs(checks) do
        frame:SetChecked(ns.GetSetting(setting) == true)
    end
    for setting, entry in pairs(sliders) do
        showThreshold(entry, ns.GetSetting(setting))
    end
    for setting, entry in pairs(boxes) do
        showMessage(entry, ns.GetSetting(setting))
    end
    for _, entry in pairs(dropdowns) do
        showDropdown(entry)
    end
    syncChannelName()
end

-- The first gate that fails, over the announcements that are switched
-- on. Each of them goes through Context. The smallest number of a gate
-- that fails for one of them is the one reported, with the reason of
-- the first announcement that fails it, so that a gate about the world
-- comes before a gate about one line. An announcement the player
-- switched off is not waited for and does not count. The facts of the
-- moment, which are the same for every line, come back in facts.
local function firstFailing(facts)
    local Context = ns.Context
    if type(Context) ~= "table" or type(Context.Evaluate) ~= "function" then return "unknown" end
    local on = {}
    for _, kind in ipairs(KINDS) do
        if ns.GetSetting(ns.ANNOUNCEMENTS[kind].switch) == true then on[#on + 1] = kind end
    end
    if #on == 0 then return "1, switches: every announcement is off" end
    local first = nil
    for _, kind in ipairs(on) do
        local answer = Context.Evaluate(kind)
        facts.role, facts.groupSize, facts.instanceType = answer.role, answer.groupSize, answer.instanceType
        local number = answer.firstFailing
        if number ~= nil and (first == nil or number < first.number) then
            first = { number = number, name = answer.gates[number].name, reason = answer.reason }
        end
    end
    if first == nil then return nil end
    return first.number .. ", " .. first.name .. ": " .. first.reason
end

-- The role line. A player whose role is not Healer reads how to set it.
local function roleLine(role)
    local line = "Role: " .. (ROLE_NAMES[role] or "unknown")
    if role ~= "HEALER" then
        line = line .. ". To let the lines go out, set your role to Healer in the group frames."
    end
    return line
end

-- The group line: the shape of the group of the moment and its size.
local function groupLine(size)
    if ask(IsInGroup) ~= true then return "Group: none" end
    local shape = "a party"
    if ask(IsInRaid) == true then shape = "a raid" end
    if type(size) == "number" then return "Group: " .. shape .. " of " .. size end
    return "Group: " .. shape
end

-- The channel line names the channel of the settings, and the name of
-- a custom channel with it.
local function channelLine()
    local channel = ns.GetSetting("channel")
    if channel == "CUSTOM" then
        return "Channel: Custom (" .. ns.GetSetting("customChannel") .. ")"
    end
    return "Channel: " .. nameOf(CHANNELS, channel)
end

-- The line of the last dropped line: its text and the reason the
-- Announcer kept. Nothing dropped is said as well.
local function droppedLine()
    local announcer = ns.Announcer
    if type(announcer) ~= "table" or type(announcer.LastDrop) ~= "function" then
        return "Last dropped line: not loaded"
    end
    local dropped = announcer.LastDrop()
    if type(dropped) ~= "table" then return "Last dropped line: none" end
    return 'Last dropped line: "' .. tostring(dropped.text) .. '": ' .. tostring(dropped.reason)
end

-- Turns the switch of the exact percent in the mana reader. While the
-- page is shown, the reader searches for the exact percent on every
-- poll; while the page is hidden, nothing is searched.
local function setPageShown(shown)
    local reader = ns.ManaReader
    if type(reader) == "table" and type(reader.SetPageShown) == "function" then
        reader.SetPageShown(shown)
    end
end

-- Writes the status block from what the modules answer: the mana
-- reader, Context, and the Announcer. A module that is missing costs
-- its line and nothing else. The page calls this when it is shown and
-- on every poll while it is shown, and never while it is hidden.
local function refreshStatus()
    local facts = {}
    local failing = firstFailing(facts)

    local state, detail, percent = "not loaded", nil, nil
    local reader = ns.ManaReader
    if type(reader) == "table" and type(reader.Status) == "function" then
        local status = reader.Status()
        state, detail = status.state, status.detail
    end
    if type(reader) == "table" and type(reader.ExactPercent) == "function" then
        percent = reader.ExactPercent()
    end
    local line = "Mana reader: " .. tostring(state)
    if detail ~= nil then line = line .. " (" .. tostring(detail) .. ")" end
    statusLines[READER]:SetText(line)
    line = "Exact mana: no answer"
    if type(percent) == "number" then line = "Exact mana: " .. percent .. "%" end
    statusLines[EXACT]:SetText(line)
    statusLines[ROLE]:SetText(roleLine(facts.role))
    statusLines[GROUP_TYPE]:SetText("Group type: " .. nameOf(GROUP_TYPES, ns.GetSetting("groupType")))
    statusLines[GROUP]:SetText(groupLine(facts.groupSize))
    local instance = facts.instanceType
    statusLines[INSTANCE]:SetText("Instance type: " .. (type(instance) == "string" and instance or "unknown"))
    statusLines[CHANNEL]:SetText(channelLine())
    if failing == nil then
        statusLines[GATE]:SetText("Every gate passes: the lines can go out")
    else
        statusLines[GATE]:SetText("First failing gate: " .. failing)
    end
    statusLines[DROPPED]:SetText(droppedLine())
end

-- Calls a one-shot timer through a type check and a protected call. A
-- build without the timer keeps the Reset button working: the late
-- click is told by the clock, and only the label stays as it was.
local function after(seconds, callback)
    if type(C_Timer) ~= "table" or type(C_Timer.After) ~= "function" then return end
    pcall(C_Timer.After, seconds, callback)
end

-- Puts the defaults back through the setters of Core, so a value that
-- breaks its rule still falls back to its default, and shows them on
-- the page at once. The status block follows when the page is shown.
local function applyDefaults()
    for key in pairs(ns.DEFAULTS) do
        ns.SetSetting(key, ns.DEFAULTS[key])
    end
    sync()
    if page ~= nil and page:IsShown() then refreshStatus() end
end

-- The button label, when the build made a button.
local function resetLabel(label)
    if resetButton ~= nil then resetButton:SetText(label) end
end

-- A click on Reset: the first asks and arms the button; a second click
-- within five seconds restores every default. A click after that only
-- asks again. A timer puts the label back, and the same click checks
-- the clock, so the window holds on a build without the timer.
local function clickReset()
    local now = GetTime()
    if resetArmedAt ~= nil and now - resetArmedAt <= RESET_WINDOW then
        resetArmedAt = nil
        applyDefaults()
        resetLabel(RESET_DONE)
        after(RESET_DONE_FOR, function()
            if resetArmedAt == nil and resetButton ~= nil and resetButton:GetText() == RESET_DONE then
                resetLabel(RESET_TEXT)
            end
        end)
        return
    end
    local armedAt = now
    resetArmedAt = armedAt
    resetLabel(RESET_ASK)
    after(RESET_WINDOW, function()
        if resetArmedAt ~= armedAt then return end
        resetArmedAt = nil
        if resetButton ~= nil and resetButton:GetText() == RESET_ASK then resetLabel(RESET_TEXT) end
    end)
end

-- Builds the page: a hidden canvas under UIParent, named for the
-- category, with the height of its content for the scroll frame of
-- the options window. The rows come in the order of the specification,
-- and OnRefresh re-reads the saved table through the getter.
local function build()
    page = CreateFrame("Frame", ADDON_NAME .. "Options", UIParent)
    page:Hide()
    page.name = TITLE
    page.contentHeight = 1
    page.OnRefresh = sync

    addCheck(row(CHECK_ROW, "Enabled", "The master switch. Every announcement is off when it is off."), "enabled")
    local channel = row(CHECK_ROW, "Channel",
        "Where the lines go. Say is not offered: the client wants a key press for it.")
    addDropdown(channel, "channel", CHANNELS)
    addChannelName(channel)
    local group = row(CHECK_ROW, "Group type",
        "Party is a party of any size. Full Party is a party of five. Raid is a raid of any size.")
    addDropdown(group, "groupType", GROUP_TYPES)
    addCheck(row(CHECK_ROW, "Only in an instance",
        "Announce only in a dungeon or a raid. Open-world groups stay quiet."), "onlyInInstance")
    addCheck(row(CHECK_ROW, "Announce in arenas",
        "Arena lines pass only when this is on. A battleground never gets a line."), "announceInArenas")
    announcement("LOW_MANA", "Low mana", "The line goes out when your mana is at or below the threshold.",
        "lowManaThreshold", ns.LOW_MANA_THRESHOLD)
    announcement("OUT_OF_MANA", "Out of mana", "The line goes out when your mana falls below the threshold.",
        "oomThreshold", ns.OOM_THRESHOLD)
    announcement("DEATH", "Death", "The line goes out once each time you die.")
    announcement("RESURRECT", "Resurrecting",
        "The line goes out when you start a resurrection on another player. %t becomes the player's name.")
    local manual = row(MACRO_ROW, "Manual announce",
        "Put this text in a macro to send the out-of-mana line with a key press:")
    text(manual.frame, GameFontHighlight, TEXT_X, BOX_Y):SetText(MACRO_TEXT)
    local status = row(STATUS_ROW, "Status",
        "What the addon does now, and which gate fails. It refreshes while the page is open.")
    for index = 1, STATUS_LINES do
        local y = NOTE_Y - STATUS_PITCH * index
        local field = text(status.frame, GameFontHighlight, TEXT_X, y, true)
        field:SetWordWrap(true)
        field:SetHeight(STATUS_PITCH - 4)
        statusLines[index] = field
    end
    local defaults = row(BUTTON_ROW, "Defaults",
        "The button asks for a second click, then puts every setting back to its default.")
    resetButton = create("Button", defaults.frame, "UIPanelButtonTemplate")
    if resetButton ~= nil then
        resetButton:SetPoint("TOPLEFT", defaults.frame, "TOPLEFT", TEXT_X, BUTTON_Y)
        resetButton:SetSize(130, 22)
        resetButton:SetText(RESET_TEXT)
        resetButton:SetScript("OnClick", clickReset)
    end
    local shown = text(defaults.frame, GameFontHighlight)
    shown:SetText("Version " .. version())
    shown:SetPoint("LEFT", defaults.frame, "TOPLEFT", TEXT_X + 142, BUTTON_Y - 11)
    layout()
    sync()

    page.OnRefresh = function()
        sync()
        refreshStatus()
    end
    page:SetScript("OnShow", function()
        setPageShown(true)
        refreshStatus()
    end)
    page:SetScript("OnHide", function() setPageShown(false) end)
end

-- Registers the page. The canvas category is made once: a second
-- attempt after a refused add-on registration must not make a second
-- category. Answers whether the category is under AddOns.
local function register()
    local settings = Settings
    if type(settings) ~= "table" then return false end
    if category == nil then
        if type(settings.RegisterCanvasLayoutCategory) ~= "function" then return false end
        local ok, answered = pcall(settings.RegisterCanvasLayoutCategory, page, TITLE)
        if not ok or type(answered) ~= "table" then return false end
        category = answered
    end
    if type(settings.RegisterAddOnCategory) ~= "function" then return false end
    registered = pcall(settings.RegisterAddOnCategory, category)
    return registered
end

-- Builds the page once and registers it once.
local function setup()
    if page == nil then build() end
    if not registered then register() end
end

-- Opens the page, for the command. Settings.OpenToCategory takes the
-- numeric id of the category, not the category and not its name.
-- Answers whether the call went through. Without the settings API, or
-- without a category, the page cannot be opened and nothing raises.
function Options.Open()
    local settings = Settings
    if type(settings) ~= "table" or type(settings.OpenToCategory) ~= "function" then return false end
    if type(category) ~= "table" or type(category.GetID) ~= "function" then return false end
    local ok, id = pcall(category.GetID, category)
    if not ok or type(id) ~= "number" then return false end
    return pcall(settings.OpenToCategory, id)
end

-- The page is built and registered on ADDON_LOADED, for this addon, and
-- once more on PLAYER_LOGIN when the first attempt did not go through.
-- Some events do not exist on a given build of the client, and the
-- client raises on an unknown event, so every registration goes through
-- a protected call.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "ADDON_LOADED")
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, addOnName)
    if event == "ADDON_LOADED" and addOnName == ADDON_NAME then
        setup()
    elseif event == "PLAYER_LOGIN" then
        setup()
    end
end)

-- The status block follows the world while the page is shown: it is
-- written again on every poll. While the page is hidden, nothing is
-- computed for it.
ns.OnPoll(function()
    if page ~= nil and page:IsShown() then refreshStatus() end
end)
