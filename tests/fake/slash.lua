-- Slash commands. The client keeps the handlers in SlashCmdList, keyed
-- by the command's key, and the typed words in the globals
-- SLASH_<KEY><n>. A typed word matches without case, and the handler of
-- the key runs with the rest of the line. game:Slash(text) does the
-- same for a suite, so a suite types "/oom status" and reads what the
-- handler did.
return function(world)
    SlashCmdList = {}

    function world:Slash(text)
        local word, rest = text:match("^%s*/(%S+)%s*(.-)%s*$")
        assert(word, "the suite types whole commands: " .. tostring(text))
        local typed = "/" .. word:lower()
        for key, handler in pairs(SlashCmdList) do
            for index = 1, 100 do
                local name = _G["SLASH_" .. key .. index]
                if name == nil then break end
                if type(name) == "string" and name:lower() == typed then
                    return handler(rest)
                end
            end
        end
        error("no slash command is registered for " .. typed, 2)
    end
end
