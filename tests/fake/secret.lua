-- Secret values. The Forever client hides some values from addon code:
-- the player's mana, the name of a unit that is not in the group, and
-- more. Addon code may store a secret, pass it on, and put it into
-- text. It may not do arithmetic on a secret, compare it with a value of
-- the same type, look inside it, call it, measure it, or loop over it.
-- The client raises at once when addon code tries.
--
-- A secret is an empty table with a private metatable. The plain value
-- sits in a weak table that only the simulation reads: the suite makes a
-- secret with game.secret:Wrap(value) and reads one with
-- game.secret:Plain(value).
--
-- The overrides of type, tostring, and the rest are installed once per
-- process, not once per session: a second session must not capture the
-- override of the first as its "original", or every call walks a chain
-- that doubles with each session. The functions of the secret system,
-- issecretvalue and the rest, are globals of the client, and every
-- session installs them again, so game:RemoveApi on one of them lasts
-- one session. A secret stays a secret across the sessions of one
-- suite, which is what a suite expects.
--
-- What plain Lua 5.1 cannot trap: `secret == plainValue` answers false,
-- `#secret` answers 0, and a secret as a table key works. The client
-- raises on all three. The simulation documents the gap here instead of
-- pretending to close it.
return function(world)
    local KEY = "__HEALEROOM_SIMULATION_SECRETS__"
    local state = rawget(_G, KEY)

    if not state then
        local lua = {
            type = type, tostring = tostring, tonumber = tonumber,
            pairs = pairs, ipairs = ipairs, next = next,
            format = string.format,
        }
        state = {
            tag = {},
            plain = setmetatable({}, { __mode = "k" }),
            lua = lua,
        }
        rawset(_G, KEY, state)
        local tag, plain = state.tag, state.plain

        local function isSecret(value)
            return lua.type(value) == "table" and getmetatable(value) == tag
        end

        local function peek(value)
            if isSecret(value) then return plain[value] end
            return value
        end

        local function wrap(value)
            local secret = setmetatable({}, tag)
            plain[secret] = value
            return secret
        end

        local function text(value)
            return lua.tostring(peek(value))
        end

        -- The level follows Lua's error(): 1 is the function that says it,
        -- 2 is the one that called that function, and so on. A metamethod
        -- passes 3, so that the message names the line of addon code that
        -- tried the operation.
        local function deny(what, level)
            error("secret value: " .. what .. " is not allowed", level)
        end

        local function forbidden(what)
            return function() deny(what, 3) end
        end

        for _, operation in ipairs({ "add", "sub", "mul", "div", "mod", "pow", "unm" }) do
            tag["__" .. operation] = forbidden("arithmetic")
        end
        tag.__lt = forbidden("a comparison")
        tag.__le = forbidden("a comparison")
        tag.__eq = forbidden("a comparison")
        tag.__index = forbidden("a field access")
        tag.__newindex = forbidden("a field assignment")
        tag.__call = forbidden("a call")
        tag.__len = forbidden("the length operator")
        -- The C library reaches __tostring where the overridden tostring
        -- cannot: table.concat, for example. The client lets the text out
        -- as a secret; a Lua string cannot be secret, so the simulation
        -- raises.
        tag.__tostring = forbidden("tostring through the C library")
        tag.__concat = function(left, right)
            return wrap(text(left) .. text(right))
        end

        -- The client answers the real type of a secret, and it lets the
        -- text out as a secret string.
        function type(value)
            if isSecret(value) then return lua.type(plain[value]) end
            return lua.type(value)
        end

        function tostring(value)
            if isSecret(value) then return wrap(text(value)) end
            return lua.tostring(value)
        end

        function tonumber(value)
            if isSecret(value) then deny("tonumber", 2) end
            return lua.tonumber(value)
        end

        function pairs(value)
            if isSecret(value) then deny("pairs", 2) end
            return lua.pairs(value)
        end

        function ipairs(value)
            if isSecret(value) then deny("ipairs", 2) end
            return lua.ipairs(value)
        end

        function next(value)
            if isSecret(value) then deny("next", 2) end
            return lua.next(value)
        end

        string.format = function(format, ...)
            local count, arguments, any = select("#", ...), {}, false
            for index = 1, count do
                local value = select(index, ...)
                if isSecret(value) then
                    any = true
                    value = peek(value)
                end
                arguments[index] = value
            end
            local result = lua.format(peek(format), unpack(arguments))
            if any then return wrap(result) end
            return result
        end

        state.isSecret = isSecret
    end

    local isSecret = state.isSecret

    -- The functions of the secret system are globals of the client, and
    -- every session installs them again: a suite that takes one away in
    -- one session, game:RemoveApi, gets it back in the next. The
    -- overrides of type, tostring, and the rest above stay once per
    -- process, because each one keeps the original it replaces.
    function issecretvalue(value)
        return isSecret(value)
    end

    function canaccessvalue(value)
        return not isSecret(value)
    end

    -- The client keeps a flag on a table whose fields would all come
    -- out as secrets. The simulation never sets that flag: a table
    -- that holds a secret is still a plain table.
    function issecrettable()
        return false
    end

    function canaccesstable()
        return true
    end

    function hasanysecretvalues(...)
        for index = 1, select("#", ...) do
            if isSecret((select(index, ...))) then return true end
        end
        return false
    end

    local tag, plain, luaType = state.tag, state.plain, state.lua.type
    world.secret = {}
    function world.secret:Wrap(value)
        local secret = setmetatable({}, tag)
        plain[secret] = value
        return secret
    end
    -- The original type() answers "table" for a secret; the overridden
    -- one answers the real type behind it, as the client does.
    function world.secret:Is(value)
        return luaType(value) == "table" and getmetatable(value) == tag
    end
    function world.secret:Plain(value)
        if self:Is(value) then return plain[value] end
        return value
    end
end
