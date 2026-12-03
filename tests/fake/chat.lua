-- Chat. C_ChatInfo.SendChatMessage is the one way to send a line to the
-- group, and the recorder game.chat.sent keeps every line that went
-- out: text, chat type, target, order, and time. The older global
-- SendChatMessage records the same way.
--
-- The knobs:
--   game.chat.lockdown      C_ChatInfo.InChatMessagingLockdown()
--   game.chat.restriction   C_RestrictedActions.GetAddOnRestrictionState(Enum.AddOnRestrictionType.Chat):
--                           0 Inactive, 1 Activating, 2 Active
--   game.chat.refuse        how the game refuses a send: "blocked" fires
--                           ADDON_ACTION_BLOCKED for this addon during the
--                           call, "forbidden" fires ADDON_ACTION_FORBIDDEN,
--                           "error" raises. false sends. A refused send
--                           leaves no line in the recorder.
--   game.chat.joined        the custom channels the player is in
--
-- The lockdown flag and the restriction state are answers, not
-- enforcement: the addon must drop its line itself, and the recorder
-- shows whether it did.
--
-- game:SentTexts() gives the texts of the sent lines, in order.
return function(world)
    local chat = {
        lockdown = false,
        restriction = 0,
        refuse = false,
        joined = {},
        nextChannelId = 1,
        sent = {},
        addonSent = {},
    }
    world.chat = chat

    Enum = {
        AddOnRestrictionType = {
            Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5,
        },
        AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 },
        LuaCurveType = { Linear = 0, Step = 1, Cosine = 2, Cubic = 3 },
        PowerType = { Mana = 0 },
    }

    local function record(text, chatType, target)
        local line = { text = text, type = chatType, target = target, at = GetTime(), n = #chat.sent + 1 }
        chat.sent[#chat.sent + 1] = line
        return line
    end

    C_ChatInfo = {}

    function C_ChatInfo.SendChatMessage(message, chatType, languageID, target)
        chatType = chatType or "SAY"
        local way = chat.refuse
        if way == "error" then
            error("C_ChatInfo.SendChatMessage: the game refused the send", 2)
        elseif way == "blocked" or way == "forbidden" then
            local event = way == "blocked" and "ADDON_ACTION_BLOCKED" or "ADDON_ACTION_FORBIDDEN"
            world:Fire(event, world.addonName, "C_ChatInfo.SendChatMessage")
            return
        end
        record(message, chatType, target)
    end

    SendChatMessage = C_ChatInfo.SendChatMessage

    -- The addon must never send addon messages; the recorder lets a
    -- suite prove it.
    function C_ChatInfo.SendAddonMessage(prefix, message, chatType, target)
        record(message, "ADDON:" .. tostring(chatType), target)
        chat.addonSent[#chat.addonSent + 1] = chat.sent[#chat.sent]
    end

    function C_ChatInfo.InChatMessagingLockdown()
        return chat.lockdown
    end

    -- GetChannelName answers the id of a channel by name, or the name of
    -- a channel by id. Zero means that the player is not in the channel.
    local function findChannel(name)
        for channelName, channel in pairs(chat.joined) do
            if channelName == name or channel.id == name then return channel end
        end
        return nil
    end

    function C_ChatInfo.GetChannelName(name)
        local channel = findChannel(name)
        if not channel then return 0, "" end
        return channel.id, channel.name
    end

    GetChannelName = C_ChatInfo.GetChannelName

    function chat:Join(name)
        local channel = findChannel(name)
        if not channel then
            channel = { id = self.nextChannelId, name = name }
            self.nextChannelId = self.nextChannelId + 1
            self.joined[name] = channel
        end
        return channel.id, channel.name
    end

    function chat:Leave(name)
        self.joined[name] = nil
    end

    function world:SentTexts()
        local texts = {}
        for index, line in ipairs(self.chat.sent) do texts[index] = line.text end
        return texts
    end

    C_RestrictedActions = {}

    function C_RestrictedActions.GetAddOnRestrictionState(restrictionType)
        if restrictionType == Enum.AddOnRestrictionType.Chat then return chat.restriction end
        return Enum.AddOnRestrictionState.Inactive
    end

    -- The trap the client documents: during ADDON_RESTRICTION_STATE_CHANGED
    -- this answer is always false, so the payload is the only source.
    function C_RestrictedActions.IsAddOnRestrictionActive(restrictionType)
        if world.furnace.dispatching == "ADDON_RESTRICTION_STATE_CHANGED" then return false end
        return restrictionType == Enum.AddOnRestrictionType.Chat
            and chat.restriction == Enum.AddOnRestrictionState.Active
    end
end
