-- The instance. game.instance:Enter(type, name) puts the player in an
-- instance; game.instance:Leave() takes the player out. The type is one
-- of "none", "scenario", "party", "raid", "arena", and "pvp". The rest
-- of GetInstanceInfo comes from the fields of game.instance.
--
-- The PvP API has two knobs of its own, because the context gate reads
-- both the instance type and C_PvP: game.pvp.battleground and
-- game.pvp.arena.
return function(world)
    local instance = {
        type = "none",
        name = "",
        difficultyID = 0,
        difficultyName = "",
        maxPlayers = 0,
        dynamicDifficulty = 0,
        isDynamic = false,
        instanceID = 0,
        instanceGroupSize = 0,
        lfgDungeonID = 0,
        hasWorldTier = false,
    }
    world.instance = instance
    world.pvp = { battleground = false, arena = false, activeBattlefield = false }

    function instance:Enter(instanceType, name)
        self.type = instanceType
        self.name = name or ""
    end

    function instance:Leave()
        self.type = "none"
        self.name = ""
    end

    function IsInInstance()
        return instance.type ~= "none", instance.type
    end

    function GetInstanceInfo()
        return instance.name, instance.type, instance.difficultyID, instance.difficultyName,
            instance.maxPlayers, instance.dynamicDifficulty, instance.isDynamic, instance.instanceID,
            instance.instanceGroupSize, instance.lfgDungeonID, instance.hasWorldTier
    end

    C_PvP = {}

    function C_PvP.IsBattleground()
        return world.pvp.battleground
    end

    function C_PvP.IsArena()
        return world.pvp.arena
    end

    function C_PvP.IsActiveBattlefield()
        return world.pvp.activeBattlefield
    end
end
