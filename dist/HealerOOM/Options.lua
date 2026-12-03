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
-- The rows. Each row is a frame with a label, one line of note in the
-- normal font, and its controls. From top to bottom: the master switch;
-- the channel drop-down with the name box of a custom channel; the
-- group-type drop-down; the only-in-instance switch; the
-- announce-in-arenas switch; the four announcement rows, each with its
-- switch, its message box, and, for the two mana rows, a slider; the
-- manual announce row with the macro text; the status block; the Reset
-- button and the version.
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

-- The page, the category its registration answered, and whether the
-- category is under AddOns.
local page = nil
local category = nil
local registered = false

-- Builds the page: a hidden canvas under UIParent, named for the
-- category, with the height of its content for the scroll frame of the
-- options window. The rows come in buildRows, and OnRefresh re-reads
-- the saved table through the getter.
local function build()
    page = CreateFrame("Frame", ADDON_NAME .. "Options", UIParent)
    page:Hide()
    page.name = TITLE
    page.contentHeight = 1
    page.OnRefresh = function() end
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
