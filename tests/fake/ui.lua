-- Frames and text. CreateFrame gives a frame of the asked type, the way
-- the client does: a named frame becomes a global, a new frame starts
-- shown, and a frame keeps its parent and its template. The frame class
-- is game.Frame; a later ticket adds the methods its addon code needs.
-- The addon of this ticket touches frames for two things only: events
-- and the curve probe of a later ticket. So the fake stays small and
-- real: frames, font strings, tooltips with padding and width, scripts,
-- show and hide, alpha, and the protected answer.
--
-- The layout engine of the simulation computes a width from the text of
-- the font strings and the padding. game.layout.Width(frame) is the
-- function, and a suite may replace it. game.layout.secret makes every
-- computed width a secret, because the client can answer a secret width.
--
-- The printer records what the addon prints, whichever path it takes:
-- print, or DEFAULT_CHAT_FRAME:AddMessage. Each line keeps its time. The
-- progress lines of a suite, "ok - ...", pass through to the terminal.
return function(world)
    local Frame = {}
    Frame.__index = Frame
    world.Frame = Frame
    world.frames = {}
    world.printed = {}
    world.layout = { secret = false, charWidth = 7 }

    -- The aspects of the secret-value system that the methods below can
    -- set. An API that takes a secret marks its object with one of them.
    local ASPECT = { Text = 0x8, Shown = 0x20, Alpha = 0x80, MinimumWidth = 0x20000, Padding = 0x40000 }
    world.Aspect = ASPECT

    local function record(text, via)
        world.printed[#world.printed + 1] = { text = text, via = via, at = GetTime() }
    end

    -- The progress lines of a suite, "ok - ...", go to the terminal and
    -- not into the recorder, so that the recorder holds what the addon
    -- printed and nothing else.
    function print(...)
        local parts = {}
        for index = 1, select("#", ...) do
            parts[index] = tostring((select(index, ...)))
        end
        local text = table.concat(parts, "\t")
        if text:match("^ok %-") then
            io.write(text, "\n")
            return
        end
        record(text, "print")
    end

    function CreateFrame(frameType, name, parent, template)
        local frame = setmetatable({
            type = frameType or "Frame",
            name = name,
            parent = parent,
            template = template,
            children = {},
            fontStrings = {},
            scripts = {},
            events = {},
            aspects = {},
            shown = true,
            width = nil,
            height = nil,
            alpha = 1,
            padding = { right = 0, bottom = 0, left = 0, top = 0 },
            minimumWidth = 0,
            points = {},
        }, Frame)
        if name then _G[name] = frame end
        table.insert(world.frames, frame)
        if parent and parent.children then table.insert(parent.children, frame) end
        return frame
    end

    UIParent = CreateFrame("Frame", "UIParent")
    GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent, "GameTooltipTemplate")
    DEFAULT_CHAT_FRAME = CreateFrame("Frame", "DEFAULT_CHAT_FRAME")
    function DEFAULT_CHAT_FRAME:AddMessage(text)
        record(text, "chat frame")
    end

    function world:Printed()
        local texts = {}
        for index, line in ipairs(self.printed) do texts[index] = line.text end
        return texts
    end

    -- Scripts: one handler per script name, as the client keeps them.
    function Frame:SetScript(name, handler)
        self.scripts[name] = handler
    end

    function Frame:GetScript(name)
        return self.scripts[name]
    end

    -- A frame is visible when it is shown and its parent is visible.
    function Frame:Show()
        self.shown = true
    end

    function Frame:Hide()
        self.shown = false
    end

    function Frame:SetShown(shown)
        self.shown = shown and true or false
    end

    function Frame:IsShown()
        return self.shown
    end

    function Frame:IsVisible()
        local frame = self
        while frame do
            if not frame.shown then return false end
            frame = frame.parent
        end
        return true
    end

    function Frame:SetAlpha(alpha)
        self.alpha = alpha
    end

    function Frame:GetAlpha()
        return self.alpha
    end

    -- Only the SecureFrameTemplate makes a frame protected here.
    function Frame:IsProtected()
        local protected = self.template == "SecureFrameTemplate"
        return protected, protected
    end

    function Frame:SetWidth(width)
        self.width = width
    end

    function Frame:SetHeight(height)
        self.height = height
    end

    function Frame:SetSize(width, height)
        self.width, self.height = width, height
    end

    function Frame:GetHeight()
        return self.height or 0
    end

    function Frame:GetSize()
        return self:GetWidth(), self:GetHeight()
    end

    function Frame:SetPoint(point, relativeTo, relativePoint, x, y)
        self.points[#self.points + 1] = { point, relativeTo, relativePoint, x, y }
    end

    function Frame:ClearAllPoints()
        self.points = {}
    end

    -- The secret aspects. A method that takes a secret marks its frame.
    function Frame:HasSecretValues()
        return next(self.aspects) ~= nil
    end

    function Frame:HasSecretAspect(aspect)
        return self.aspects[aspect] == true
    end

    function Frame:HasAnySecretAspect()
        return self:HasSecretValues()
    end

    function Frame:SetToDefaults()
        self.aspects = {}
    end

    function Frame:markSecret(aspect)
        self.aspects[aspect] = true
        local parent = self.parent
        while parent do
            parent.aspects[aspect] = true
            parent = parent.parent
        end
    end

    -- The layout runs inside the game, so a frame that holds secrets
    -- still answers a plain width: that is the channel the curve probe
    -- relies on. The client can close it and answer a secret instead;
    -- game.layout.secret is that switch. A frame without a width of its
    -- own takes the width the layout engine computes. A hidden frame has
    -- no layout, so a hidden frame without a width of its own is zero.
    function Frame:GetWidth()
        local width = self.width
        if width == nil then
            if not self:IsShown() then
                width = 0
            else
                width = world.layout:Width(self)
            end
        end
        if world.layout.secret then return world.secret:Wrap(width) end
        return width
    end

    -- Font strings hold text. SetText takes a secret. From then on the
    -- client refuses GetText to addon code, because the text aspect is
    -- secret: the simulation raises on the read.
    local FontString = {}
    FontString.__index = FontString
    world.FontString = FontString

    function Frame:CreateFontString(name, layer, template)
        local field = setmetatable({
            type = "FontString", name = name, layer = layer, template = template,
            parent = self, text = nil, shown = true, aspects = {},
        }, FontString)
        self.fontStrings[#self.fontStrings + 1] = field
        table.insert(self.children, field)
        return field
    end

    function FontString:SetText(text)
        self.text = text
        if world.secret:Is(text) then
            self:markSecret(ASPECT.Text)
        end
    end

    function FontString:SetFormattedText(format, ...)
        self:SetText(string.format(format, ...))
    end

    function FontString:GetText()
        if self:HasSecretAspect(ASPECT.Text) then
            error("GetText is refused: the text of this font string is secret", 2)
        end
        return self.text
    end

    FontString.Show = Frame.Show
    FontString.Hide = Frame.Hide
    FontString.SetShown = Frame.SetShown
    FontString.IsShown = Frame.IsShown
    FontString.HasSecretValues = Frame.HasSecretValues
    FontString.HasSecretAspect = Frame.HasSecretAspect
    FontString.HasAnySecretAspect = Frame.HasAnySecretAspect
    FontString.SetToDefaults = Frame.SetToDefaults
    FontString.markSecret = Frame.markSecret

    function FontString:GetStringWidth()
        local text = self.text
        if text == nil then return 0 end
        return #tostring(world.secret:Plain(text)) * world.layout.charWidth
    end

    FontString.GetUnboundedStringWidth = FontString.GetStringWidth

    -- A font string is one line high: twelve units.
    function FontString:GetHeight()
        return 12
    end

    FontString.GetWidth = function(self)
        local width = self:GetStringWidth()
        if world.layout.secret then return world.secret:Wrap(width) end
        return width
    end

    -- The tooltip methods exist on GameTooltips only. The padding is
    -- right, bottom, left, top, in SetPadding and in GetPadding.
    local function tooltip(self)
        assert(self.type == "GameTooltip", self.type .. " has no tooltip methods")
    end

    function Frame:SetPadding(right, bottom, left, top)
        tooltip(self)
        self.padding = { right = right, bottom = bottom, left = left, top = top }
        for _, value in ipairs({ right, bottom, left, top }) do
            if world.secret:Is(value) then self:markSecret(ASPECT.Padding) end
        end
    end

    function Frame:GetPadding()
        tooltip(self)
        return self.padding.right, self.padding.bottom, self.padding.left, self.padding.top
    end

    function Frame:AddFontStrings(left, right)
        tooltip(self)
        self.fontStrings = {}
        if left then self.fontStrings[#self.fontStrings + 1] = left end
        if right then self.fontStrings[#self.fontStrings + 1] = right end
    end

    function Frame:SetMinimumWidth(width)
        tooltip(self)
        self.minimumWidth = width
        if world.secret:Is(width) then self:markSecret(ASPECT.MinimumWidth) end
    end

    function Frame:GetMinimumWidth()
        tooltip(self)
        return self.minimumWidth
    end

    -- The default layout engine: a frame is as wide as the text of its
    -- font strings, at charWidth a character, plus its left and right
    -- padding. The engine runs inside the game, so it may read a secret.
    function world.layout:Width(frame)
        local width = 0
        for _, field in ipairs(frame.fontStrings) do
            width = width + field:GetStringWidth()
        end
        return width + (frame.padding.left or 0) + (frame.padding.right or 0)
    end
end
