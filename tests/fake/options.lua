-- The options page. The page of the addon is a canvas that the game
-- registers through the modern settings API, and it is built from the
-- widgets of the client: check boxes, sliders, edit boxes, drop-down
-- buttons, and buttons. This service fakes what the page needs. It
-- layers the widgets on the frames of the ui service: CreateFrame is
-- wrapped, and a frame of a widget type gets the methods of that widget.
--
-- The settings API is a spy, not a simulation of the options window.
-- Every call is recorded in game.settings.calls, in order, with its
-- arguments and their count: { name, args, count, at }. The registration
-- of a canvas answers a category with GetID and GetName, and each
-- category gets its own id. game.settings.categories holds the
-- categories registered under AddOns. game.settings.fail names one call
-- that raises, as the client does when it refuses a call. The old
-- interface-options functions exist and count their calls in
-- game.settings.legacy, so a suite can prove that the addon never
-- calls them.
--
-- game:ShowPage(frame) does what the options window does with a canvas
-- when the player opens its category: it re-parents the frame to the
-- settings canvas, anchors it on all sides, shows it, and calls
-- OnRefresh. game:HidePage(frame) does what leaving the category does:
-- the frame loses its parent, its anchors, and its shown state.
--
-- The widgets:
--   Button          SetText/GetText, RegisterForClicks, Click(button)
--                   fires OnClick(self, button); the font objects are kept
--   CheckButton     as a Button, and GetChecked answers true or false.
--                   Click() flips the box first and fires OnClick after,
--                   as the client does
--   Slider          SetMinMaxValues, SetValueStep, SetObeyStepOnDrag,
--                   SetOrientation, SetThumbTexture, SetValue fires
--                   OnValueChanged(self, value) with the value stored,
--                   which stays inside the range; min, max, step,
--                   orientation, and thumb are fields
--   EditBox         SetText fires OnTextChanged(self), Type(text)
--                   appends, SetMaxLetters cuts every text, the colour
--                   is kept, SetFocus and ClearFocus fire
--                   OnEditFocusGained and OnEditFocusLost, HasFocus
--   DropdownButton  as a Button; SetupMenu keeps the generator in
--                   menuGenerator; Click() opens the menu and runs the
--                   generator against a root description of the client's
--                   shape, kept in dropdown.menu: radios and buttons,
--                   each with text, data, isSelected, and setSelected or
--                   callback. radio:Select() runs setSelected(data), makes
--                   the text of the button the text of the radio, and
--                   closes the menu. When the button is shown, the menu is
--                   generated and the text comes from the selected radio,
--                   or from SetDefaultText. GenerateMenu builds the menu
--                   again for a value that changed outside the menu.
--                   IsMenuOpen, OpenMenu, CloseMenu, and GetText are
--                   there for a suite
--   Texture         CreateTexture on a frame; SetTexture, SetAtlas,
--                   SetColorTexture, SetAllPoints, SetPoint, SetSize
return function(world)
    local Frame = world.Frame

    -- The fonts of the client. The page sets them by object; the fake
    -- keeps a plain table for each, so a suite can ask which font a
    -- text uses.
    GameFontNormal = {}
    GameFontHighlight = {}
    GameFontNormalLarge = {}
    GameFontHighlightSmall = {}

    for _, name in ipairs({
        "UICheckButtonTemplate", "UIPanelButtonTemplate", "InputBoxTemplate",
        "WowStyle1DropdownTemplate", "WowStyle2DropdownTemplate",
    }) do
        world.templates[name] = true
    end

    -- The settings canvas of the options window, and the two calls a
    -- suite makes to show and hide a page the way the window does.
    world.settingsCanvas = CreateFrame("Frame", "HealerOOMSimSettingsCanvas", UIParent)
    world.settingsCanvas:Hide()

    function world:ShowPage(frame)
        self.settingsCanvas:Show()
        frame:SetParent(self.settingsCanvas)
        frame:ClearAllPoints()
        frame:SetAllPoints(self.settingsCanvas)
        frame:Show()
        if frame.OnRefresh then frame:OnRefresh() end
    end

    function world:HidePage(frame)
        frame:SetParent(nil)
        frame:ClearAllPoints()
        frame:Hide()
    end

    -- The settings API.
    local settings = { calls = {}, categories = {}, nextId = 1, legacy = 0, fail = nil }
    world.settings = settings

    local function record(name, ...)
        settings.calls[#settings.calls + 1] = {
            name = name, args = { ... }, count = select("#", ...), at = GetTime(),
        }
    end

    local function refused(name)
        if settings.fail == name then
            error("Settings." .. name .. ": the client refused the call", 3)
        end
    end

    Settings = {}

    function Settings.RegisterCanvasLayoutCategory(...)
        local frame, name = ...
        record("RegisterCanvasLayoutCategory", ...)
        refused("RegisterCanvasLayoutCategory")
        local category = { id = settings.nextId, name = name, frame = frame }
        settings.nextId = settings.nextId + 1
        function category:GetID() return self.id end
        function category:GetName() return self.name end
        return category
    end

    function Settings.RegisterAddOnCategory(...)
        local category = ...
        record("RegisterAddOnCategory", ...)
        refused("RegisterAddOnCategory")
        settings.categories[#settings.categories + 1] = category
    end

    function Settings.OpenToCategory(...)
        record("OpenToCategory", ...)
        refused("OpenToCategory")
    end

    function Settings.GetCategory(name)
        for _, category in ipairs(settings.categories) do
            if category.name == name then return category end
        end
        return nil
    end

    -- The old interface-options functions. They exist, as on a client
    -- that still ships them, and they count.
    for _, name in ipairs({
        "InterfaceOptions_AddCategory", "InterfaceOptionsFrame_OpenToCategory",
        "InterfaceOptions_OpenToCategory", "InterfaceOptionsFrame_OpenToCategory",
    }) do
        _G[name] = function() settings.legacy = settings.legacy + 1 end
    end

    -- The widgets. CreateFrame is wrapped: a frame of a widget type
    -- gets the methods of that widget, in the order of the list, so a
    -- CheckButton is a Button first.
    local function button(frame)
        function frame:SetText(text) self.text = text end
        function frame:GetText() return self.text end
        function frame:RegisterForClicks(...) self.clicks = { ... } end
        function frame:Click(mouseButton)
            local handler = self.scripts.OnClick
            if handler then handler(self, mouseButton or "LeftButton") end
        end
        function frame:SetNormalFontObject(font) self.normalFont = font end
        function frame:SetHighlightFontObject(font) self.highlightFont = font end
        function frame:SetDisabledFontObject(font) self.disabledFont = font end
    end

    local function checkButton(frame)
        frame.checked = false
        function frame:SetChecked(checked) self.checked = checked and true or false end
        function frame:GetChecked() return self.checked end
        -- The client flips the box before OnClick runs.
        function frame:Click(mouseButton)
            self.checked = not self.checked
            local handler = self.scripts.OnClick
            if handler then handler(self, mouseButton or "LeftButton") end
        end
    end

    local function slider(frame)
        function frame:SetMinMaxValues(min, max) self.min, self.max = min, max end
        function frame:GetMinMaxValues() return self.min, self.max end
        function frame:SetValueStep(step) self.step = step end
        function frame:SetObeyStepOnDrag(obey) self.obeyStep = obey end
        function frame:SetOrientation(orientation) self.orientation = orientation end
        function frame:SetThumbTexture(texture) self.thumb = texture end
        function frame:GetThumbTexture() return self.thumb end
        function frame:SetValue(value)
            if self.min and value < self.min then value = self.min end
            if self.max and value > self.max then value = self.max end
            self.value = value
            local handler = self.scripts.OnValueChanged
            if handler then handler(self, value) end
        end
        function frame:GetValue() return self.value end
    end

    local function editBox(frame)
        frame.focused = false
        frame.color = { 1, 1, 1, 1 }
        local function limit(self, text)
            if type(text) ~= "string" then text = "" end
            if self.maxLetters then text = text:sub(1, self.maxLetters) end
            return text
        end
        function frame:SetMaxLetters(count) self.maxLetters = count end
        function frame:GetMaxLetters() return self.maxLetters end
        function frame:SetText(text)
            self.text = limit(self, text)
            local handler = self.scripts.OnTextChanged
            if handler then handler(self) end
        end
        function frame:GetText() return self.text end
        function frame:HasText() return type(self.text) == "string" and self.text ~= "" end
        function frame:Type(more) self:SetText((self.text or "") .. more) end
        function frame:SetTextColor(r, g, b, a) self.color = { r, g, b, a } end
        function frame:GetTextColor() return self.color[1], self.color[2], self.color[3], self.color[4] end
        function frame:HasFocus() return self.focused end
        function frame:SetFocus()
            if self.focused then return end
            self.focused = true
            local handler = self.scripts.OnEditFocusGained
            if handler then handler(self) end
        end
        function frame:ClearFocus()
            if not self.focused then return end
            self.focused = false
            local handler = self.scripts.OnEditFocusLost
            if handler then handler(self) end
        end
        function frame:HighlightText() self.highlighted = true end
    end

    -- The text of the button comes from the selected radio, as the
    -- client derives it, or from the default text.
    local function selection(self)
        local text = nil
        for _, radio in ipairs((self.menu and self.menu.radios) or {}) do
            if radio.isSelected(radio.data) then text = radio.text break end
        end
        self.text = text
    end

    local function generate(button)
        if not button.menuGenerator then return end
        local root = { radios = {}, buttons = {}, checkboxes = {} }
        function root:CreateRadio(text, isSelected, setSelected, data)
            local radio = { text = text, isSelected = isSelected, setSelected = setSelected, data = data }
            -- A selected radio runs its callback, the button shows its
            -- text, and the menu closes.
            function radio:Select()
                setSelected(data)
                selection(button)
                button.menuOpen = false
            end
            self.radios[#self.radios + 1] = radio
            return radio
        end
        function root:CreateButton(text, callback, data)
            local entry = { text = text, callback = callback, data = data }
            function entry:Select()
                callback(data)
                button.menuOpen = false
            end
            self.buttons[#self.buttons + 1] = entry
            return entry
        end
        function root:CreateCheckbox(text, isSelected, setSelected, data)
            local entry = { text = text, isSelected = isSelected, setSelected = setSelected, data = data }
            self.checkboxes[#self.checkboxes + 1] = entry
            return entry
        end
        function root:CreateTitle(text) self.title = text end
        function root:CreateDivider() self.divider = true end
        function root:SetGridMode(mode) self.gridMode = mode end
        button.menu = root
        button.menuGenerator(button, root)
    end

    local function dropdownButton(frame)
        frame.menuOpen = false
        function frame:SetupMenu(generator)
            assert(type(generator) == "function", "SetupMenu needs a generator function")
            self.menuGenerator = generator
            -- The client generates the menu at once when the button is
            -- shown, so that the text names the selection.
            if self:IsShown() then generate(self) selection(self) end
        end
        function frame:SetDefaultText(text) self.defaultText = text end
        function frame:GetDefaultText() return self.defaultText end
        function frame:OpenMenu() generate(self) self.menuOpen = true end
        function frame:CloseMenu() self.menuOpen = false end
        function frame:IsMenuOpen() return self.menuOpen == true end
        function frame:GetText() return self.text or self.defaultText end
        function frame:Click() self:OpenMenu() end
        -- The page calls GenerateMenu when the saved value changed
        -- outside the menu: the menu is built again and the text names
        -- the selection, as the mixin of the client does.
        function frame:GenerateMenu() generate(self) selection(self) end
        frame.hooks.OnShow = function(self)
            generate(self)
            selection(self)
        end
    end

    local function texture(parent, name, layer)
        local drawing = {
            type = "Texture", name = name, layer = layer, parent = parent,
            points = {}, color = { 1, 1, 1, 1 },
        }
        function drawing:SetTexture(path) self.path = path end
        function drawing:GetTexture() return self.path end
        function drawing:SetAtlas(atlas) self.atlas = atlas end
        function drawing:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
        function drawing:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
        function drawing:SetPoint(point, relativeTo, relativePoint, x, y)
            self.points[#self.points + 1] = { point, relativeTo, relativePoint, x, y }
        end
        function drawing:SetAllPoints(relativeTo) self.points[#self.points + 1] = { "ALL", relativeTo } end
        function drawing:SetSize(width, height) self.width, self.height = width, height end
        function drawing:SetWidth(width) self.width = width end
        function drawing:SetHeight(height) self.height = height end
        function drawing:Show() self.shown = true end
        function drawing:Hide() self.shown = false end
        return drawing
    end
    function Frame:CreateTexture(name, layer, template)
        local drawing = texture(self, name, layer or "ARTWORK")
        drawing.template = template
        table.insert(self.children, drawing)
        return drawing
    end

    local WIDGETS = {
        Button = { button },
        CheckButton = { button, checkButton },
        DropdownButton = { button, dropdownButton },
        Slider = { slider },
        EditBox = { editBox },
    }

    local createFrame = CreateFrame
    CreateFrame = function(frameType, name, parent, template)
        local frame = createFrame(frameType, name, parent, template)
        for _, setup in ipairs(WIDGETS[frameType] or {}) do setup(frame) end
        return frame
    end
end
