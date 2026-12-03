-- An API that may be absent. The Forever documentation lists some APIs
-- without a guarantee, and the addon must reach those through a type
-- check and a protected call. game:RemoveApi(name) takes a global, or a
-- field of a global written as "Table.field", away, as a build without
-- that API would; game:RestoreApi(name) brings it back. The snapshot
-- is taken when this service installs, before the addon loads, so it
-- holds every fake of the session.
return function(world)
    local globals, fields = {}, {}
    for name, value in pairs(_G) do
        globals[name] = value
        if type(value) == "table" then
            local copy = {}
            for key, member in pairs(value) do copy[key] = member end
            fields[name] = copy
        end
    end

    local function place(path)
        local owner, field = path:match("^([%w_]+)%.([%w_]+)$")
        if owner then return assert(_G[owner], "no global " .. owner), field, fields[owner] end
        return _G, path, globals
    end

    function world:RemoveApi(path)
        local owner, field = place(path)
        owner[field] = nil
    end

    function world:RestoreApi(path)
        local owner, field, snapshot = place(path)
        owner[field] = snapshot[field]
    end
end
