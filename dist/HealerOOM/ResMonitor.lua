-- ResMonitor of Healer OOM: the module that raises the resurrecting
-- announcement when a resurrection cast on another player starts.
--
-- The game tells the story in two events, both for the player unit.
-- UNIT_SPELLCAST_SENT fires when the cast goes out, and it carries the
-- recipient. UNIT_SPELLCAST_START fires when the cast bar appears. The
-- monitor keeps the recipient when the cast is sent and raises the line
-- when the cast starts. So the line names the player the game named at
-- cast sent, and a later change of the target cannot change it.
--
-- %t is replaced by the name, at every occurrence, in the resurrecting
-- message only. This module is the one place that does it.

local _, ns = ...

-- The recipient of the cast the player sent, waiting for its start.
local recipient = nil

-- Raises the line with the name in place of %t.
local function raise(name)
    local text = ns.GetSetting("resurrectMessage"):gsub("%%t", function() return name end)
    ns.Announcer.Request("RESURRECT", text)
end

-- Some events do not exist on a given build of the client, so every
-- registration goes through a protected call. The cast events are unit
-- events, and the frame registers for the player unit only: the cast of
-- another unit never reaches the monitor.
local events = CreateFrame("Frame")
pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SENT", "player")
pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_START", "player")
events:SetScript("OnEvent", function(_, event, unit, first)
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SENT" then
        recipient = first
    elseif event == "UNIT_SPELLCAST_START" and recipient ~= nil then
        raise(recipient)
    end
end)
