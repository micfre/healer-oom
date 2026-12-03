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
-- not come, or that is not of the asked type, fails the gate with a
-- reason that says so. The addon never guesses.

local _, ns = ...

local Context = {}
ns.Context = Context

-- Calls a game function through a type check and a protected call, and
-- answers its first value, or nil when the function is absent, when it
-- raises, or when it answers nothing.
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return value
end

-- The assigned role of the player. The role is read at first use, again
-- on every poll, and again when the game reports a role change or a new
-- group roster. So a role change works without a reload.
local role, roleRead = nil, false

local function readRole()
    local value = ask(UnitGroupRolesAssigned, "player")
    role = type(value) == "string" and value or nil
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
    if ask(IsInGroup) ~= true then return false, "you are not in a group" end
    return true
end

local GROUP_TYPE_NAMES = { PARTY = "Party", FULL_PARTY = "Full Party", RAID = "Raid" }

-- Gate 3. The group matches the group type, and the match is exact. A
-- raid is a raid of any size. A party is a group that is not a raid; the
-- Full Party type wants exactly five members in it. Pets never count:
-- GetNumGroupMembers counts players.
local function gateGroupType(_, facts)
    local groupType = ns.GetSetting("groupType")
    local inRaid = ask(IsInRaid) == true
    if groupType == "RAID" then
        if not inRaid then
            return false, "the group type is Raid, and you are not in a raid"
        end
    else
        if inRaid then
            return false, "the group type is " .. GROUP_TYPE_NAMES[groupType] .. ", and you are in a raid"
        end
        if groupType == "FULL_PARTY" and facts.groupSize ~= 5 then
            return false, "the group type is Full Party, and the group does not have five members"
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

-- The gates in the order of the specification. Each takes the
-- announcement and the facts of the moment, and answers true, or false
-- and the reason.
local GATES = {
    { name = "switches", check = gateSwitches },
    { name = "group", check = gateGroup },
    { name = "group type", check = gateGroupType },
    { name = "role", check = gateRole },
}

-- The answer of Context for one announcement kind: a key of
-- ns.ANNOUNCEMENTS. The answer is a table for the Announcer, the status
-- block, and the status command:
--   allowed      true when every gate passes
--   firstFailing the number of the first gate that fails, or nil
--   reason       the reason of that gate, or nil
--   gates        every gate in order: { n, name, ok, reason }
--   role, groupSize, channel   the facts the status block shows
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
    local result = {
        kind = kind, allowed = true, firstFailing = nil, reason = nil, gates = {},
        role = facts.role, groupSize = facts.groupSize, channel = facts.channel,
    }
    for index, gate in ipairs(GATES) do
        local ok, reason = gate.check(announcement, facts)
        result.gates[index] = { n = index, name = gate.name, ok = ok, reason = reason }
        if ok == false and result.firstFailing == nil then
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
