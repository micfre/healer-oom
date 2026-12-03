-- Units: the player, the target, and the other units of the group. Each
-- unit is one record under game.units, keyed by its unit token. Two are
-- there from the start: game.player (the token "player") and game.target
-- (the token "target"). A suite makes another unit by giving its record,
-- for example game.units.party1 = { exists = true, name = "Tank" }.
--
-- The knobs of a unit record:
--   name       UnitName(unit): unitName, unitServer. The value comes out
--              as it is stored, so a suite hides a name with
--              name = game.secret:Wrap("Tank").
--   role       UnitGroupRolesAssigned(unit): "HEALER", "TANK", "DAMAGER", or "NONE"
--   dead       UnitIsDead(unit): the life state
--   ghost      UnitIsGhost(unit)
--   inCombat   UnitAffectingCombat(unit); on the player also InCombatLockdown()
--
-- The player's mana sits in game.mana, because it is the secret the
-- whole addon deals with. On Forever, UnitPower for the player comes
-- back as a secret, even out of combat, while UnitPowerMax for the
-- player is normally plain.
--   current    UnitPower("player", 0)
--   max        UnitPowerMax("player", 0)
--   secret     true: the mana comes out as a secret. The default.
--   maxSecret  true: the maximum comes out as a secret. Off by default.
--   hasMana    UnitHasPowerType("player", 0). The default is true.
--   reads      How often the game was asked for the player's mana, by
--              UnitPower("player", 0). The simulation counts, so a suite
--              can prove how many predicates the addon asked for.
--   percentReads  How often the game was asked for the mana in percent,
--              by UnitPowerPercent("player", 0), with or without a curve.
--              Under strategy B a predicate is one such ask.
return function(world)
    local function record(token)
        return {
            token = token,
            exists = true,
            name = token,
            server = nil,
            isPlayer = true,
            dead = false,
            ghost = false,
            inCombat = false,
            role = "NONE",
            mana = 0,
            maxMana = 0,
        }
    end

    world.units = {}
    world.units.player = record("player")
    world.player = world.units.player
    world.player.name = "Healer"
    world.units.target = record("target")
    world.target = world.units.target
    world.target.exists = false
    world.target.name = "Target"

    world.mana = { secret = true, maxSecret = false, hasMana = true, current = 50000, max = 100000, reads = 0, percentReads = 0 }

    local function unit(token)
        local found = world.units[token]
        if not found then
            found = record(token)
            found.exists = false
            world.units[token] = found
        end
        return found
    end

    local function isPlayerMana(token, powerType)
        return token == "player" and (powerType == nil or powerType == 0 or powerType == "MANA")
    end

    function UnitExists(token)
        return unit(token).exists
    end

    function UnitName(token)
        local found = unit(token)
        if not found.exists then return nil end
        return found.name, found.server
    end

    function UnitIsPlayer(token)
        local found = unit(token)
        return found.exists and found.isPlayer or false
    end

    function UnitIsUnit(first, second)
        return unit(first) == unit(second)
    end

    function UnitIsDead(token)
        local found = unit(token)
        return found.exists and (found.dead or found.ghost) or false
    end

    function UnitIsGhost(token)
        local found = unit(token)
        return found.exists and found.ghost or false
    end

    function UnitIsDeadOrGhost(token)
        return UnitIsDead(token)
    end

    function UnitAffectingCombat(token)
        local found = unit(token)
        return found.exists and found.inCombat or false
    end

    function InCombatLockdown()
        return world.player.inCombat
    end

    function UnitGroupRolesAssigned(token)
        local found = unit(token)
        if not found.exists then return "NONE" end
        return found.role
    end

    function UnitHasPowerType(token, powerType)
        if isPlayerMana(token, powerType) then return world.mana.hasMana end
        return true
    end

    function UnitPowerType(token)
        return 0, "MANA", 0, 0.55, 1
    end

    function UnitPower(token, powerType)
        if isPlayerMana(token, powerType) then
            world.mana.reads = world.mana.reads + 1
            local value = world.mana.current
            if world.mana.secret then return world.secret:Wrap(value) end
            return value
        end
        return unit(token).mana
    end

    function UnitPowerMax(token, powerType)
        if isPlayerMana(token, powerType) then
            local value = world.mana.max
            if world.mana.maxSecret then return world.secret:Wrap(value) end
            return value
        end
        return unit(token).maxMana
    end

    -- UnitPowerPercent(unit, powerType, unmodified, curve) answers the
    -- mana in percent. A curve takes the percent as a fraction from 0
    -- to 1 and answers in its place: the game evaluated the curve on
    -- the mana, so the answer is a secret whenever the mana is. The
    -- curve fake makes the curves.
    function UnitPowerPercent(token, powerType, unmodified, curve)
        if not isPlayerMana(token, powerType) then return 0 end
        world.mana.percentReads = world.mana.percentReads + 1
        local fraction = world.mana.current / world.mana.max
        local value = fraction * 100
        if curve ~= nil then value = curve:Evaluate(fraction) end
        if world.mana.secret then return world.secret:Wrap(value) end
        return value
    end
end
