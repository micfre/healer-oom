-- Casts. While a unit casts a spell, the client answers UnitCastingInfo
-- with the cast in progress: the name of the spell first, and the cast
-- ID and the spell ID among the rest. A unit casts when its record has a
-- casting field, and the field is gone when the cast ends:
--
--   game.player.casting = { castID = "cast-1", spellID = 2006 }
--   game.player.casting = nil
--
-- The name comes from the spellbook of the simulation, game.spells, by
-- spell ID. The five resurrection spells are in it, at the IDs the
-- client uses. A suite adds a spell as a patch does:
-- game.spells[777] = "Revive". A casting record may carry a name of its
-- own, which wins over the spellbook, and that name may be a secret,
-- because the client can hide it:
-- { castID = "cast-2", spellID = 777, name = game.secret:Wrap("Revive") }.
-- A spell ID the spellbook does not know, on a record without a name of
-- its own, answers nothing: the client cannot name the spell.
--
-- The cast events are not made here. A suite fires them as the client
-- does, with the unit first:
--
--   game:Fire("UNIT_SPELLCAST_SENT", "player", "Tank", "cast-1", 2006)
--   game:Fire("UNIT_SPELLCAST_START", "player", "cast-1", 2006)
--   game:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 2006)
--
-- The fake does not follow the events. The suite keeps the casting field
-- and the events coherent, as it keeps the life state coherent with the
-- events of a death.
return function(world)
    world.spells = {
        [2006] = "Resurrection",
        [7328] = "Redemption",
        [2008] = "Ancestral Spirit",
        [20484] = "Rebirth",
        [50769] = "Revive",
    }

    -- UnitCastingInfo answers the cast in progress of a unit, or nothing
    -- when the unit does not exist or does not cast. The name and the
    -- display name come first, then the texture, the start and the end
    -- in milliseconds, the tradeskill flag, the cast ID, the interrupt
    -- flag, the spell ID, the cast bar, and the delay.
    function UnitCastingInfo(token)
        local found = world.units[token]
        local casting = found and found.exists and found.casting or nil
        if not casting then return nil end
        local name = casting.name
        if name == nil then name = world.spells[casting.spellID] end
        if name == nil then return nil end
        return name, name, 136244, 0, 10000, false, casting.castID, false, casting.spellID, nil, 0
    end
end
