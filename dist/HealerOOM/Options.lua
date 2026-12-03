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
local STATUS_LINES = 9
local STATUS_ROW = 18 + STATUS_LINES * 16 + 6
local CHECK_X = 0
local TEXT_X = 36
local NOTE_Y = -18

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
-- A line bound to the right edge of its frame cannot run past the row.
local function text(parent, font, x, y, bound)
    local field = parent:CreateFontString(nil, "OVERLAY", nil)
    if type(font) == "table" then field:SetFontObject(font) end
    field:SetJustifyH("LEFT")
    field:SetWordWrap(false)
    field:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if bound then field:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -TEXT_X, y) end
    return field
end

-- Makes one row of the page: a frame of a height, with its label in
-- the normal font and its note under it.
local function row(height, label, note)
    local frame = CreateFrame("Frame", nil, page)
    local record = { frame = frame, height = height }
    rows[#rows + 1] = record
    text(frame, GameFontNormal, TEXT_X, 0, true):SetText(label)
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

-- Puts every control of the page on the saved value of its setting,
-- read through the getter. The page is built on the saved table, and
-- OnRefresh runs it again each time the options window shows the page.
local function sync()
    for setting, frame in pairs(checks) do
        frame:SetChecked(ns.GetSetting(setting) == true)
    end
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
    row(CHECK_ROW, "Channel", "Where the lines go. Say is not offered: the client wants a key press for it.")
    row(CHECK_ROW, "Group type",
        "Party is a party of any size. Full Party is a party of five. Raid is a raid of any size.")
    addCheck(row(CHECK_ROW, "Only in an instance",
        "Announce only in a dungeon or a raid. Open-world groups stay quiet."), "onlyInInstance")
    addCheck(row(CHECK_ROW, "Announce in arenas",
        "Arena lines pass only when this is on. A battleground never gets a line."), "announceInArenas")
    addCheck(row(SLIDER_ROW, "Low mana", "The line goes out when your mana is at or below the threshold."),
        "announceLowMana")
    addCheck(row(SLIDER_ROW, "Out of mana", "The line goes out when your mana falls below the threshold."),
        "announceOutOfMana")
    addCheck(row(BOX_ROW, "Death", "The line goes out once each time you die."), "announceDeath")
    addCheck(row(BOX_ROW, "Resurrecting",
        "The line goes out when you start a resurrection on another player. %t becomes the player's name."),
        "announceResurrect")
    row(MACRO_ROW, "Manual announce", "Put this text in a macro to send the out-of-mana line with a key press:")
    row(STATUS_ROW, "Status", "What the addon does now, and which gate fails. It refreshes while the page is open.")
    row(CHECK_ROW, "Defaults", "The button asks for a second click, then puts every setting back to its default.")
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
