-- The clock. The game's clock starts at zero when the client starts.
-- The suite moves it: game:Advance(seconds) runs every timer and ticker
-- that falls due, in order, and sets the clock to each due moment before
-- the callback runs. C_Timer.NewTicker, C_Timer.NewTimer, and
-- C_Timer.After work the way the client documents them: a callback gets
-- no arguments, and a handle can be cancelled.
return function(world)
    local clock = { now = 0, epoch = 1761955200, pending = {}, sequence = 0 }
    world.clock = clock

    function GetTime()
        return clock.now
    end

    function time()
        return clock.epoch + math.floor(clock.now)
    end

    local function schedule(delay, callback, interval, iterations)
        clock.sequence = clock.sequence + 1
        local entry = {
            start = clock.now,
            count = 1,
            due = clock.now + delay,
            callback = callback,
            interval = interval,
            left = iterations,
            sequence = clock.sequence,
        }
        clock.pending[#clock.pending + 1] = entry
        local handle = {}
        function handle:Cancel()
            entry.callback = nil
        end
        return handle
    end

    C_Timer = {}

    function C_Timer.NewTicker(interval, callback, iterations)
        -- No iteration count, or zero, means that the ticker never stops.
        assert(type(interval) == "number" and interval > 0, "NewTicker needs an interval above zero")
        local left = (iterations or 0) > 0 and iterations or nil
        return schedule(interval, callback, interval, left)
    end

    function C_Timer.NewTimer(duration, callback)
        return schedule(duration, callback, nil, 1)
    end

    function C_Timer.After(duration, callback)
        schedule(duration, callback, nil, 1)
    end

    function world:Advance(seconds)
        local target = clock.now + seconds
        while true do
            local next = nil
            for _, entry in ipairs(clock.pending) do
                if entry.callback and entry.due <= target + 1e-9 then
                    if not next or entry.due < next.due
                        or (entry.due == next.due and entry.sequence < next.sequence) then
                        next = entry
                    end
                end
            end
            if not next then break end
            clock.now = next.due
            local callback = next.callback
            if next.interval and (not next.left or next.left > 1) then
                if next.left then next.left = next.left - 1 end
                -- The due moments come from a count times the interval,
                -- so a long ticker does not drift on floating point.
                next.count = next.count + 1
                next.due = next.start + next.count * next.interval
            else
                next.callback = nil
            end
            callback()
        end
        clock.now = target
    end
end
