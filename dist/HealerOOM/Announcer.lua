-- The Announcer of Healer OOM: the only module that sends chat. Every
-- line of the addon goes through here, and no other file mentions the
-- chat-send API of the game.
--
-- The request interface. A monitor raises a line with one call:
--
--   ns.Announcer.Request(kind, text, stillTrue)
--
--   kind       the announcement, a key of ns.ANNOUNCEMENTS
--   text       the line, as the group will read it
--   stillTrue  a function that answers whether the line is still true;
--              nil means that it stays true
--
-- The Announcer holds one waiting request per announcement kind. A
-- request for a kind that already waits replaces it. The death line is
-- first among equals: when it arrives, it clears every other waiting
-- line, because no other line goes out while the player is dead.
--
-- The poll. Core hands the Announcer every tick, and on each tick the
-- Announcer, in this order:
--   1. drops the requests that waited longer than three seconds,
--   2. drops the requests that are no longer true,
--   3. picks the waiting request with the highest priority: death, then
--      out of mana, then resurrecting, then low mana,
--   4. passes it through Context, and drops it with the reason of the
--      first gate that fails,
--   5. sends it when at least three seconds passed since the last line,
--      and otherwise leaves it waiting for the next tick.
-- A line that is dropped is never queued again. The reason of the last
-- dropped line is kept for the status block and the status command.
--
-- The send. Announcer.Send(text) is the one function that reaches the
-- chat-send API. It answers true when the line went out, or false and a
-- reason when it did not: the channel is not available, this client has
-- no chat send, or the game refused the send. The automatic path calls
-- it after the gates passed. The manual announce and the test command
-- of a later ticket call the same function: the channel check is theirs
-- too, while the lockdown and the restriction state are the business of
-- gate 8 and are not repeated here. The send runs inside a protected
-- call, and a refusal is detected through the error or through the
-- ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN event for this add-on
-- during the call.

local ADDON_NAME, ns = ...

local Context = ns.Context

local Announcer = {}
ns.Announcer = Announcer

-- The rules of the queue, in seconds.
local SPACING = 3.0
local WAIT_LIMIT = 3.0

-- The waiting requests, by kind, and what the Announcer remembers.
local waiting = {}
local lastSentAt = nil
local lastDrop = nil

local function drop(request, reason)
    waiting[request.kind] = nil
    lastDrop = { kind = request.kind, text = request.text, reason = reason, at = GetTime() }
end

-- Takes a request. A request without a kind the addon knows, or without
-- text, is not taken. The death line clears every other waiting line
-- with the reason: while the player is dead, no other line goes out.
function Announcer.Request(kind, text, stillTrue)
    if ns.ANNOUNCEMENTS[kind] == nil then return false end
    if type(text) ~= "string" or text == "" then return false end
    waiting[kind] = { kind = kind, text = text, stillTrue = stillTrue, at = GetTime() }
    if kind == "DEATH" then
        for _, other in pairs(waiting) do
            if other.kind ~= "DEATH" then drop(other, "you are dead") end
        end
    end
    return true
end

-- The last dropped line: { kind, text, reason, at }, or nil when nothing
-- was dropped. The status block and the status command read it.
function Announcer.LastDrop()
    return lastDrop
end

-- The game refuses a send in two ways: it raises, or it fires an event
-- for the add-on during the call and answers nothing. The events are
-- registered through protected calls, as every event is.
local refused = false
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "ADDON_ACTION_BLOCKED")
pcall(events.RegisterEvent, events, "ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, addOnName)
    if addOnName == ADDON_NAME and (event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN") then
        refused = true
    end
end)

-- Sends one line to the channel of the settings. The chat type is always
-- passed, because the client defaults it to Say. Say is never used.
function Announcer.Send(text)
    local available, reason = Context.ChannelAvailable()
    if not available then return false, reason end
    local channel = ns.GetSetting("channel")
    local chatType, target = "PARTY", nil
    if channel == "RAID" then
        chatType = "RAID"
    elseif channel == "CUSTOM" then
        chatType, target = "CHANNEL", ns.GetSetting("customChannel")
    end
    local sendChat = nil
    if type(C_ChatInfo) == "table" then sendChat = C_ChatInfo.SendChatMessage end
    if type(sendChat) ~= "function" then return false, "this client cannot send addon chat" end
    refused = false
    local ok = pcall(sendChat, text, chatType, nil, target)
    if not ok or refused then return false, "the game refused the send" end
    lastSentAt = GetTime()
    return true
end

-- The waiting request with the highest priority, or nil when nothing
-- waits.
local function pick()
    local chosen = nil
    for _, request in pairs(waiting) do
        if chosen == nil or ns.ANNOUNCEMENTS[request.kind].priority < ns.ANNOUNCEMENTS[chosen.kind].priority then
            chosen = request
        end
    end
    return chosen
end

-- One poll.
local function tick(now)
    for _, request in pairs(waiting) do
        if now - request.at > WAIT_LIMIT then
            drop(request, "it waited longer than three seconds")
        elseif request.stillTrue and not request.stillTrue() then
            drop(request, "it is no longer true")
        end
    end
    while true do
        local request = pick()
        if request == nil then return end
        local answer = Context.Evaluate(request.kind)
        if not answer.allowed then
            drop(request, answer.reason)
        else
            if lastSentAt and now - lastSentAt < SPACING then return end
            local sent, reason = Announcer.Send(request.text)
            if sent then
                waiting[request.kind] = nil
            else
                drop(request, reason)
            end
            return
        end
    end
end

ns.OnPoll(tick)
