-- Context of Healer OOM: the module that evaluates the gates. A line is
-- sent only when every gate passes at the moment of sending, and Context
-- answers that question for one announcement: "may this line go out, and
-- if not, why". The Announcer asks before it sends. The status block and
-- the status command of later tickets read the same answer, because it
-- also gives the list of the gates with their results, in the order of
-- the specification, and the first gate that fails.
--
-- The gates, in this order:
--   1. The master switch is on, and the announcement's own switch is on.
--   2. The player is in a group: IsInGroup().
--   3. The group matches the group type. The match is exact. Party is a
--      party that is not a raid, of any size. Full Party is a party that
--      is not a raid with exactly five members. Raid is a raid of any
--      size.
--   4. The assigned role of the player is Healer. This is the only
--      healer test: no class and no talent is read.
--   5. The player is not in a battleground. An arena passes only when
--      the arena option is on.
--   6. When the only-in-instance option is on, the player is in an
--      instance that is not a battleground and not an arena, unless the
--      arena option is on.
--   7. The player is alive, except for the death line.
--   8. The channel is available, and the game does not block addon chat.
--   9. For mana lines, the mana reader has an answer.
--
-- Two rules hold for every gate. The group functions are called without
-- an argument, as the specification quotes them: they answer for the
-- instance group when there is one, so a dungeon-finder group works, and
-- gate 5 handles arenas and battlegrounds. And every game function is
-- reached through a type check and a protected call: an answer that does
-- not come, or that is not of the asked type, fails the gate, and the
-- reason says that the game did not answer. The addon never guesses.

local _, ns = ...

local Context = {}
ns.Context = Context

-- Calls a game function through a type check and a protected call, and
-- answers its first two values, or nil when the function is absent, when
-- it raises, or when it answers nothing.
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, first, second = pcall(fn, ...)
    if not ok then return nil end
    return first, second
end

-- Asks C_PvP one question by the name of its function.
local function pvpSays(field)
    local api = nil
    if type(C_PvP) == "table" then api = C_PvP[field] end
    return ask(api) == true
end

-- The assigned role of the player. The role is read at first use, again
-- on every poll, and again when the game reports a role change or a new
-- group roster. So a role change works without a reload.
local role, roleRead = nil, false

local function readRole()
    local value = ask(UnitGroupRolesAssigned, "player")
    role = nil
    if type(value) == "string" then role = value end
    roleRead = true
end

local function currentRole()
    if not roleRead then readRole() end
    return role
end

-- Gate 1. The master switch is on, and the announcement's own switch is
-- on.
local function gateSwitches(announcement)
    if ns.GetSetting("enabled") ~= true then
        return false, "the master switch is off"
    end
    if ns.GetSetting(announcement.switch) ~= true then
        return false, "the " .. announcement.name .. " announcement is off"
    end
    return true
end

-- Gate 2. The player is in a group.
local function gateGroup()
    local inGroup = ask(IsInGroup)
    if inGroup == true then return true end
    if inGroup == false then return false, "you are not in a group" end
    return false, "the game does not say whether you are in a group"
end

local GROUP_TYPE_NAMES = { PARTY = "Party", FULL_PARTY = "Full Party", RAID = "Raid" }

-- Gate 3. The group matches the group type, and the match is exact. A
-- raid is a raid of any size. A party is a group that is not a raid; the
-- Full Party type wants exactly five members in it. Pets never count:
-- GetNumGroupMembers counts players.
local function gateGroupType(_, facts)
    local groupType = ns.GetSetting("groupType")
    local raid = ask(IsInRaid)
    if type(raid) ~= "boolean" then
        return false, "the game does not say whether you are in a raid"
    end
    if groupType == "RAID" then
        if not raid then
            return false, "the group type is Raid, and you are not in a raid"
        end
    else
        if raid then
            return false, "the group type is " .. GROUP_TYPE_NAMES[groupType] .. ", and you are in a raid"
        end
        if groupType == "FULL_PARTY" then
            if type(facts.groupSize) ~= "number" then
                return false, "the game does not say how many members the group has"
            end
            if facts.groupSize ~= 5 then
                return false, "the group type is Full Party, and the group does not have five members"
            end
        end
    end
    return true
end

-- Gate 4. The assigned role of the player is Healer. This is the only
-- healer test: no class and no talent is read. The role comes from the
-- facts, which were read at this moment or refreshed by an event.
local function gateRole(_, facts)
    local assigned = facts.role
    if assigned == "HEALER" then return true end
    if assigned == nil then return false, "the game does not answer your role" end
    if assigned == "NONE" then return false, "your assigned role is not set" end
    return false, "your assigned role is " .. assigned .. ", not Healer"
end

-- Gate 5. The player is not in a battleground. A battleground is an
-- instance whose type is "pvp", or one that C_PvP names; either answer is
-- enough. An arena is an instance whose type is "arena", or one that C_PvP
-- names, and it passes only when the arena option is on.
local function gateInstance(_, facts)
    if not facts.instanceKnown then
        return false, "the game does not say whether you are in a battleground"
    end
    if facts.inBattleground then return false, "you are in a battleground" end
    if facts.inArena and ns.GetSetting("announceInArenas") ~= true then
        return false, "you are in an arena, and the arena option is off"
    end
    return true
end

-- Gate 6. When the only-in-instance option is on, the player is in an
-- instance that is not a battleground and not an arena, unless the arena
-- option is on.
local function gateOnlyInInstance(_, facts)
    if ns.GetSetting("onlyInInstance") ~= true then return true end
    if facts.inInstance ~= true then
        return false, "the only-in-instance option is on, and you are not in an instance"
    end
    if facts.inBattleground then
        return false, "the only-in-instance option is on, and you are in a battleground"
    end
    if facts.inArena and ns.GetSetting("announceInArenas") ~= true then
        return false, "the only-in-instance option is on, and you are in an arena"
    end
    return true
end

-- Gate 7. The player is alive, except for the death line. The
-- DeathMonitor knows whether the player is dead, from the events of the
-- game.
local function gateAlive(announcement)
    if announcement.kind == "DEATH" then return true end
    local monitor = ns.DeathMonitor
    if monitor ~= nil and monitor.IsDead() then return false, "you are dead" end
    return true
end

-- The instance of the moment: whether the player is in one and of which
-- type, from IsInInstance, and whether C_PvP names a battleground or an
-- arena. Either source can answer on its own.
local function instanceFacts(facts)
    local inInstance, instanceType = ask(IsInInstance)
    if type(inInstance) ~= "boolean" then inInstance = nil end
    if type(instanceType) ~= "string" then instanceType = nil end
    facts.inInstance = inInstance
    facts.instanceType = instanceType
    facts.instanceKnown = inInstance ~= nil or type(C_PvP) == "table"
    local byType = inInstance == true and instanceType == "pvp"
    facts.inBattleground = byType or pvpSays("IsBattleground")
    local arenaByType = inInstance == true and instanceType == "arena"
    facts.inArena = arenaByType or pvpSays("IsArena")
end

-- The channel of the settings, and whether it can be used now. Party
-- needs a group, and reaches the subgroup in a raid. Raid needs a raid.
-- Custom needs membership in the named channel. The answer carries the
-- reason when the channel cannot be used, also when the game does not
-- answer the question.
function Context.ChannelAvailable()
    local channel = ns.GetSetting("channel")
    if channel == "RAID" then
        local raid = ask(IsInRaid)
        if raid ~= true then
            if raid == false then return false, "the Raid channel is not available: you are not in a raid" end
            return false, "the Raid channel is not available: the game does not say whether you are in a raid"
        end
    elseif channel == "CUSTOM" then
        local name = ns.GetSetting("customChannel")
        if name == "" then
            return false, "the custom channel is not available: it has no name"
        end
        local id = ask(GetChannelName, name)
        if type(id) ~= "number" or id <= 0 then
            return false, "the custom channel is not available: you are not in the channel " .. name
        end
    else
        local inGroup = ask(IsInGroup)
        if inGroup ~= true then
            if inGroup == false then return false, "the Party channel is not available: you are not in a group" end
            return false, "the Party channel is not available: the game does not say whether you are in a group"
        end
    end
    return true
end

-- Gate 8. The channel is available, and the game does not block addon
-- chat: the chat lockdown is off, and the restriction state for chat is
-- zero. A check that the client cannot make fails the gate, and the
-- reason says so: the addon never guesses.
local function gateChannel()
    local available, reason = Context.ChannelAvailable()
    if not available then return false, reason end

    local lockdown = nil
    if type(C_ChatInfo) == "table" then lockdown = C_ChatInfo.InChatMessagingLockdown end
    local blocked = ask(lockdown)
    if blocked == true then return false, "the game blocks addon chat: the chat lockdown is on" end
    if blocked ~= false then return false, "the game does not say whether the chat lockdown is on" end

    local chatType = nil
    if type(Enum) == "table" and type(Enum.AddOnRestrictionType) == "table" then
        chatType = Enum.AddOnRestrictionType.Chat
    end
    local state = nil
    if type(C_RestrictedActions) == "table" and type(chatType) == "number" then
        state = ask(C_RestrictedActions.GetAddOnRestrictionState, chatType)
    end
    if type(state) ~= "number" then return false, "the game does not say whether addon chat is restricted" end
    if state > 0 then return false, "the game restricts addon chat: the restriction state is " .. state end
    return true
end

-- Gate 9. For mana lines, the mana reader has an answer for the line: a
-- strategy is at work, and it answers the question of that line. The
-- reader comes as a module after Context in the manifest, so Context
-- asks for it when a line is evaluated, long after every file loaded.
-- A line that is not a mana line does not need the reader.
local function gateManaReader(announcement)
    if not announcement.mana then return true end
    local reader = ns.ManaReader
    if reader == nil then return false, "the mana reader is not loaded" end
    local hasAnswer, reason = reader.HasAnswer(announcement.kind)
    if hasAnswer then return true end
    return false, reason
end

-- The gates in the order of the specification. Each takes the
-- announcement and the facts of the moment, and answers true, or false
-- and the reason.
local GATES = {
    { name = "switches", check = gateSwitches },
    { name = "group", check = gateGroup },
    { name = "group type", check = gateGroupType },
    { name = "role", check = gateRole },
    { name = "battleground and arena", check = gateInstance },
    { name = "only in instance", check = gateOnlyInInstance },
    { name = "alive", check = gateAlive },
    { name = "channel", check = gateChannel },
    { name = "mana reader", check = gateManaReader },
}

-- The answer of Context for one announcement kind: a key of
-- ns.ANNOUNCEMENTS. The answer is a table for the Announcer, the status
-- block, and the status command:
--   allowed      true when no gate fails
--   firstFailing the number of the first gate that fails, or nil
--   reason       the reason of that gate, or nil
--   gates        every gate in order: { n, name, ok, reason }; ok is true
--                when the gate passes and false when it fails, with the
--                reason in the last case
--   role, groupSize, instanceType, channel   the facts the status block shows
function Context.Evaluate(kind)
    local announcement = ns.ANNOUNCEMENTS[kind]
    if announcement == nil then
        return {
            kind = kind, allowed = false, firstFailing = nil,
            reason = "unknown announcement " .. tostring(kind), gates = {},
        }
    end
    local facts = {
        role = currentRole(),
        groupSize = ask(GetNumGroupMembers),
        channel = ns.GetSetting("channel"),
    }
    instanceFacts(facts)
    local result = {
        kind = kind, allowed = true, firstFailing = nil, reason = nil, gates = {},
        role = facts.role, groupSize = facts.groupSize, channel = facts.channel,
        instanceType = facts.instanceType,
    }
    for index, gate in ipairs(GATES) do
        local ok, reason = gate.check(announcement, facts)
        result.gates[index] = { n = index, name = gate.name, ok = ok, reason = reason }
        -- A gate answers true or false. Anything else is no pass.
        if ok ~= true and result.firstFailing == nil then
            result.firstFailing = index
            result.reason = reason
        end
    end
    result.allowed = result.firstFailing == nil
    return result
end

-- The role is read again when the game reports a role change or a new
-- group roster, and on every poll. Some events do not exist on a given
-- build of the client, so every registration goes through a protected
-- call.
local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "ROLE_CHANGED_INFORM")
pcall(events.RegisterEvent, events, "GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event == "ROLE_CHANGED_INFORM" or event == "GROUP_ROSTER_UPDATE" then
        readRole()
    end
end)
ns.OnPoll(readRole)
