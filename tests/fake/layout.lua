-- The layout engine. Inside the game a frame finds its size from what
-- it holds, and the width of a GameTooltip is the text of its font
-- strings plus its left and right padding. The engine runs inside the
-- game, so it may read a secret: a font string that holds a secret text
-- still has a width. That is the layout channel the curve probe of the
-- mana reader relies on, and the client can close it.
--
-- GetWidth on a frame without a width of its own asks the engine. A
-- hidden frame has no layout, so its width is zero. A frame with a
-- width of its own, from SetWidth, answers that width and asks the
-- engine nothing.
--
-- The knobs:
--   game.layout.charWidth   the width of a character. Default 7.
--   game.layout.secret      true: every width comes back as a secret,
--                           as when the client closes the channel.
--                           Default false.
--   game.layout.keepText    the names of frames whose font strings keep
--                           their text when a secret text is written
--                           to them: the write raises nothing and does
--                           not take. A plain text is written as usual.
--                           Empty by default.
--   game.layout.skew        how far off the computed width of a frame
--                           is, by frame name: skew["HealerOOMProbe"]
--                           = 3 makes that frame 3 wider than its text
--                           and its padding, as a font that only that
--                           frame uses would. Empty by default.
return function(world)
    local Frame, FontString = world.Frame, world.FontString
    world.layout = { secret = false, charWidth = 7, keepText = {}, skew = {} }

    -- The width of a font string is its text at charWidth a character.
    -- The engine reads the text the way the game does, secret or not.
    function FontString:GetStringWidth()
        local text = self.text
        if text == nil then return 0 end
        return #tostring(world.secret:Plain(text)) * world.layout.charWidth
    end

    FontString.GetUnboundedStringWidth = FontString.GetStringWidth

    function FontString:GetWidth()
        local width = self:GetStringWidth()
        if world.layout.secret then return world.secret:Wrap(width) end
        return width
    end

    -- The width of a frame: the text of its font strings, plus its left
    -- and right padding. A hidden frame without a width of its own is
    -- zero. The secret switch wraps the answer, whatever its way.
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

    -- The engine itself: the text of the font strings, the padding, and
    -- the skew of the frame. A suite may replace this one function.
    function world.layout:Width(frame)
        local width = 0
        for _, field in ipairs(frame.fontStrings) do
            width = width + field:GetStringWidth()
        end
        return width + (frame.padding.left or 0) + (frame.padding.right or 0) + (self.skew[frame.name] or 0)
    end
end
