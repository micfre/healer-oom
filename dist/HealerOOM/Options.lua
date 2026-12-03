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
local STATUS_ROW = 18 + STATUS_LINES * 16 + 6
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

-- Names the saved value of a drop-down: the button builds its menu
-- again, which puts the label on the selection, and a text shows the
-- name of the value.
local function showDropdown(entry)
    if entry.button ~= nil then
        if type(entry.button.GenerateMenu) == "function" then
            pcall(entry.button.GenerateMenu, entry.button)
        end
    elseif entry.text ~= nil then
        local value = ns.GetSetting(entry.setting)
        for _, choice in ipairs(entry.choices) do
            if choice[2] == value then entry.text:SetText(choice[1]) return end
        end
        entry.text:SetText("")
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
    row(STATUS_ROW, "Status", "What the addon does now, and which gate fails. It refreshes while the page is open.")
    local defaults = row(BUTTON_ROW, "Defaults",
        "The button asks for a second click, then puts every setting back to its default.")
    local shown = text(defaults.frame, GameFontHighlight)
    shown:SetText("Version " .. version())
    shown:SetPoint("LEFT", defaults.frame, "TOPLEFT", TEXT_X + 132, BUTTON_Y - 11)
    layout()
    sync()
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
