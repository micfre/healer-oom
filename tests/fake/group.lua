-- The group. The player can be in two groups at once: the home group,
-- made in the world by invites, and the instance group, made by the
-- dungeon finder or a battleground. Each has a kind and a size. The
-- size counts players only.
--
--   game.group:SetSolo()              no home group
--   game.group:SetParty(n)            a home party of n players
--   game.group:SetRaid(n)             a home raid of n players
--   game.group:SetInstance(kind, n)   an instance group of kind "party" or "raid"
--   game.group:LeaveInstance()
--   game.group.pets                   the pets around; they never count
--
-- IsInGroup() and IsInRaid() without an argument answer for the
-- instance group when there is one, and for the home group otherwise.
-- With LE_PARTY_CATEGORY_HOME or LE_PARTY_CATEGORY_INSTANCE they answer
-- for that group. GetNumGroupMembers() counts players and takes no pet
-- argument on Forever.
return function(world)
    local group = {
        home = { kind = "solo", size = 0 },
        instance = { kind = "none", size = 0 },
        pets = 0,
    }
    world.group = group

    LE_PARTY_CATEGORY_HOME = 1
    LE_PARTY_CATEGORY_INSTANCE = 2

    function group:SetSolo()
        self.home = { kind = "solo", size = 0 }
    end

    function group:SetParty(size)
        self.home = { kind = "party", size = size }
    end

    function group:SetRaid(size)
        self.home = { kind = "raid", size = size }
    end

    function group:SetInstance(kind, size)
        self.instance = { kind = kind, size = size }
    end

    function group:LeaveInstance()
        self.instance = { kind = "none", size = 0 }
    end

    -- The group the no-argument forms answer for.
    local function current()
        if group.instance.kind ~= "none" then return group.instance end
        return group.home
    end

    local function asked(category)
        if category == LE_PARTY_CATEGORY_HOME then return group.home end
        if category == LE_PARTY_CATEGORY_INSTANCE then return group.instance end
        return current()
    end

    function IsInGroup(category)
        local shape = asked(category)
        return shape.kind ~= "solo" and shape.kind ~= "none"
    end

    -- IsInRaid answers true for an arena as well, because the game
    -- makes an arena group a raid.
    function IsInRaid(category)
        return asked(category).kind == "raid"
    end

    function GetNumGroupMembers(category)
        return asked(category).size
    end
end
