-- DeathMonitor of Healer OOM: the module that knows whether the player
-- is dead and raises the death announcement.
--
-- The game tells the story in three events. PLAYER_DEAD fires when the
-- player dies. PLAYER_ALIVE fires when the player accepts a resurrect or
-- releases to the graveyard. PLAYER_UNGHOST fires when a ghost is alive
-- again. The death announcement re-arms when the player is alive again,
-- so each death is reported once: a PLAYER_DEAD raises the request, and
-- nothing raises again until one of the other two events came.
--
-- The request goes to the Announcer with the saved death message and with
-- a check that the player is still dead. So a line that waits for its
-- turn is dropped when the player is back before the line went out.
--
-- Context asks this module for gate 7: whether the player is dead.

local _, ns = ...

local DeathMonitor = {
    dead = false,
    armed = true,
}
ns.DeathMonitor = DeathMonitor

-- Whether the player is dead: from PLAYER_DEAD until PLAYER_ALIVE or
-- PLAYER_UNGHOST.
function DeathMonitor.IsDead()
    return DeathMonitor.dead
end

local function raiseDeath()
    DeathMonitor.armed = false
    ns.Announcer.Request("DEATH", ns.GetSetting("deathMessage"), DeathMonitor.IsDead)
end

-- Some events do not exist on a given build of the client, so every
-- registration goes through a protected call.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_DEAD")
pcall(events.RegisterEvent, events, "PLAYER_ALIVE")
pcall(events.RegisterEvent, events, "PLAYER_UNGHOST")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_DEAD" then
        DeathMonitor.dead = true
        if DeathMonitor.armed then raiseDeath() end
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        DeathMonitor.dead = false
        DeathMonitor.armed = true
    end
end)
