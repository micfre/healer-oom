-- Game messages. When a cast fails, the client shows a red message and
-- fires UI_ERROR_MESSAGE with two values: the type of the error, which
-- is a number, and the text of the message. GetGameMessageInfo answers
-- the name of the global string behind a type, such as
-- "ERR_OUT_OF_MANA", and nothing for a type it does not know. The global
-- strings and the LE_GAME_ERR numbers are globals of the client.
--
-- The knobs:
--   game.messages.errors   the error types the client knows, by number:
--                          { name = "ERR_OUT_OF_MANA", text = "Not enough mana" }.
--                          A suite adds or moves a type, as a patch does.
--   game.messages.calls    how often GetGameMessageInfo was asked.
--
-- A suite fires the event as the client does:
--   game:Fire("UI_ERROR_MESSAGE", LE_GAME_ERR_OUT_OF_MANA, ERR_OUT_OF_MANA)
--
-- The numbers and the texts are facts of the client, not of the addon.
-- The addon reads the globals and never holds a number of its own.
return function(world)
    local messages = {
        errors = {
            [15] = { name = "ERR_OUT_OF_MANA", text = "Not enough mana" },
            [3] = { name = "ERR_OUT_OF_RANGE", text = "Out of range" },
            [58] = { name = "ERR_BADATTACKPOS", text = "You are too far away!" },
        },
        calls = 0,
    }
    world.messages = messages

    LE_GAME_ERR_OUT_OF_MANA = 15
    LE_GAME_ERR_OUT_OF_RANGE = 3
    ERR_OUT_OF_MANA = "Not enough mana"
    ERR_OUT_OF_RANGE = "Out of range"

    -- The name first, then the optional sound and voice, and nothing at
    -- all for a type the client does not know.
    function GetGameMessageInfo(index)
        messages.calls = messages.calls + 1
        local known = messages.errors[index]
        if known == nil then return end
        return known.name, known.sound, known.voice
    end
end
