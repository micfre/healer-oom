-- The event furnace. A frame registers for a game event with
-- RegisterEvent, or for the events of certain units with
-- RegisterUnitEvent. game:Fire(event, ...) delivers the event the way
-- the client does: to every frame that registered for it, in creation
-- order, with the frame, the event, and the payload. The handler is the
-- OnEvent script of the frame. An error in a handler reaches the suite.
--
-- Some events do not exist on a given build of the client, and the
-- client raises when addon code registers one. game:RemoveEvent(name)
-- makes a registration of that event raise, so a suite can prove that
-- the addon registers through a protected call. game:RestoreEvent(name)
-- brings the event back.
--
-- game:Login(saved) does what the client does around a login: it hands
-- the saved table over as the saved variable, fires ADDON_LOADED for
-- this addon with its name, and then fires PLAYER_LOGIN.
return function(world)
    local furnace = { absent = {}, dispatching = nil }
    world.furnace = furnace
    local Frame = world.Frame

    local function guard(event)
        if furnace.absent[event] then
            error("attempt to register unknown event '" .. tostring(event) .. "'", 3)
        end
    end

    function Frame:RegisterEvent(event)
        guard(event)
        local registration = self.events[event]
        if not registration then
            registration = { all = false, units = {} }
            self.events[event] = registration
        end
        registration.all = true
    end

    function Frame:RegisterUnitEvent(event, ...)
        guard(event)
        local registration = self.events[event]
        if not registration then
            registration = { all = false, units = {} }
            self.events[event] = registration
        end
        for index = 1, select("#", ...) do
            registration.units[(select(index, ...))] = true
        end
    end

    function Frame:UnregisterEvent(event)
        self.events[event] = nil
    end

    function Frame:UnregisterAllEvents()
        self.events = {}
    end

    function Frame:IsEventRegistered(event)
        return self.events[event] ~= nil
    end

    local function wants(frame, event, unit)
        local registration = frame.events[event]
        if not registration then return false end
        if registration.all then return true end
        return registration.units[unit] == true
    end

    function world:Fire(event, ...)
        local unit = (...)
        local dispatching = furnace.dispatching
        furnace.dispatching = event
        for _, frame in ipairs(self.frames) do
            if wants(frame, event, unit) then
                local handler = frame.scripts.OnEvent
                if handler then handler(frame, event, ...) end
            end
        end
        furnace.dispatching = dispatching
    end

    function world:Listens(event)
        for _, frame in ipairs(self.frames) do
            if frame.events[event] then return true end
        end
        return false
    end

    function world:UnitListens(event, unit)
        for _, frame in ipairs(self.frames) do
            if wants(frame, event, unit) then return true end
        end
        return false
    end

    function world:RemoveEvent(event)
        furnace.absent[event] = true
    end

    function world:RestoreEvent(event)
        furnace.absent[event] = nil
    end

    function world:Login(saved)
        if saved ~= nil then _G[self.savedName] = saved end
        self:Fire("ADDON_LOADED", self.addonName, false)
        self:Fire("PLAYER_LOGIN")
    end
end
