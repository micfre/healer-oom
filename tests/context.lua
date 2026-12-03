-- Context: the gates. A line is sent only when every gate passes at the
-- moment of sending, and Context is the module that answers "may this
-- line go out, and if not, why". The suite turns the knobs of the
-- simulated world, then reads the answer of Context the way the status
-- block and the status command of later tickets read it: through the one
-- function on the namespace. The expected values come from the
-- specification: the gates in their order, the three group types as
-- exact matches, the role as the only healer test, the battleground and
-- arena rules, the only-in-instance option, and the channel.

local ADDON = dofile('tests/addon.lua')

-- The world of a healer in a party of five in the open world, logged in.
-- A saved table and a setup function change that world.
local function world(saved, setup)
    local game = ADDON(setup)
    game.player.role = "HEALER"
    game.group:SetParty(5)
    game:Login(saved)
    return game
end

-- Closes the layout channel of the world: every width comes back as a
-- secret, so the curve probe of the mana reader cannot work. With the
-- mana secret too, strategy C is the strategy at work.
local function closed(w)
    w.layout.secret = true
end

-- The answer of Context for the death line, or for another announcement.
local function answer(kind)
    return HealerOOM.Context.Evaluate(kind or "DEATH")
end

-- The numbers of the gates that fail, in the order of the answer.
local function failing(result)
    local numbers = {}
    for _, gate in ipairs(result.gates) do
        if gate.ok == false then numbers[#numbers + 1] = gate.n end
    end
    return numbers
end

-- A healer in a party of five in the open world, with the default
-- settings: every gate passes, and the answer reports no failing gate.
-- It also carries the facts the status block shows.
local game = world()
local result = answer()
assert(result.allowed == true, 'every gate must pass for a healer in a party')
assert(result.firstFailing == nil and result.reason == nil,
    'when no gate fails, no gate may be reported')
for _, gate in ipairs(result.gates) do
    assert(gate.ok == true and gate.reason == nil,
        'gate ' .. gate.n .. ' must pass for a healer in a party')
end
assert(result.role == "HEALER" and result.groupSize == 5 and result.channel == "PARTY"
    and result.instanceType == "none",
    'the answer must carry the role, the group size, the instance type, and the channel')
print('ok - every gate passes for a healer in a party of five, and no gate is reported')

-- Gate 1: the master switch, and the announcement's own switch. Each of
-- the four announcements has its own switch, and only its own. The kinds
-- are the keys of the announcements, with their switches and their names.
local KINDS = {
    { "LOW_MANA", "announceLowMana", "low mana" },
    { "OUT_OF_MANA", "announceOutOfMana", "out of mana" },
    { "DEATH", "announceDeath", "death" },
    { "RESURRECT", "announceResurrect", "resurrecting" },
}
local off = world({ enabled = false })
for _, entry in ipairs(KINDS) do
    local result = answer(entry[1])
    assert(result.allowed == false and result.firstFailing == 1,
        'the master switch off must fail gate 1 for ' .. entry[3])
    assert(result.reason == "the master switch is off", 'gate 1 must say that the master switch is off')
end
print('ok - gate 1: the master switch off fails every announcement')

for _, entry in ipairs(KINDS) do
    world({ [entry[2]] = false })
    local result = HealerOOM.Context.Evaluate(entry[1])
    assert(result.allowed == false and result.firstFailing == 1,
        'the ' .. entry[3] .. ' announcement off must fail gate 1 for its own line')
    assert(result.reason == "the " .. entry[3] .. " announcement is off",
        'gate 1 must name the announcement that is off')
    for _, other in ipairs(KINDS) do
        if other[1] ~= entry[1] then
            local beside = HealerOOM.Context.Evaluate(other[1])
            assert(beside.gates[1].ok == true,
                'the ' .. entry[3] .. ' announcement off must not fail gate 1 for ' .. other[3])
        end
    end
end
print('ok - gate 1: the own switch off fails its announcement and no other')

-- Gate 2: the player is in a group. The no-argument form answers for the
-- instance group when there is one, so a dungeon-finder group passes
-- with no home group at all.
local solo = world()
solo.group:SetSolo()
local result = answer()
assert(result.allowed == false and result.firstFailing == 2 and result.reason == "you are not in a group",
    'a player on their own fails gate 2')
solo.group:SetInstance("party", 5)
result = answer()
assert(result.allowed == true, 'an instance group of five with no home group passes the group gate')
print('ok - gate 2: a player on their own fails, and an instance group passes')

-- A build that does not answer the group question fails gate 2, and the
-- reason says so.
local silent = world(nil, function(w) w:RemoveApi("IsInGroup") end)
local result = answer()
assert(result.gates[2].ok == false and result.firstFailing == 2
    and result.reason == "the game does not say whether you are in a group",
    'a missing IsInGroup must fail gate 2, and the reason must say so')
print('ok - gate 2: a missing group API fails the gate with a reason')

-- A build that does not answer the raid question fails gate 3, and a
-- build that does not count the members fails it for Full Party. The
-- reasons say so.
local mute = world(nil, function(w) w:RemoveApi("IsInRaid") end)
local result = answer()
assert(result.gates[3].ok == false and result.firstFailing == 3
    and result.reason == "the game does not say whether you are in a raid",
    'a missing IsInRaid must fail gate 3, and the reason must say so')
mute = world({ groupType = "FULL_PARTY" }, function(w) w:RemoveApi("GetNumGroupMembers") end)
result = answer()
assert(result.gates[3].ok == false and result.firstFailing == 3
    and result.reason == "the game does not say how many members the group has",
    'a missing GetNumGroupMembers must fail gate 3 for Full Party, and the reason must say so')
print('ok - gate 3: a missing raid or member API fails the gate with a reason')

-- Gate 3: the group matches the group type, and the match is exact.
-- Party is a party that is not a raid, of any size. Full Party is a
-- party that is not a raid with exactly five members, pets not counted.
-- Raid is a raid of any size. Each row is one shape of the group, and
-- each column says whether gate 3 passes for it.
local SHAPES = {
    { "a party of two", function(g) g.group:SetParty(2) end },
    { "a party of four", function(g) g.group:SetParty(4) end },
    { "a party of five", function(g) g.group:SetParty(5) end },
    { "a party of five with two pets", function(g) g.group:SetParty(5); g.group.pets = 2 end },
    { "a raid of two", function(g) g.group:SetRaid(2) end },
    { "a raid of forty", function(g) g.group:SetRaid(40) end },
    { "an instance group of five with no home group", function(g) g.group:SetSolo(); g.group:SetInstance("party", 5) end },
    { "an arena group of three, which is a raid", function(g) g.group:SetSolo(); g.group:SetInstance("raid", 3) end },
}
local PASSES_GATE_3 = {
    PARTY = { true, true, true, true, false, false, true, false },
    FULL_PARTY = { false, false, true, true, false, false, true, false },
    RAID = { false, false, false, false, true, true, false, true },
}
for _, groupType in ipairs({ "PARTY", "FULL_PARTY", "RAID" }) do
    for index, shape in ipairs(SHAPES) do
        local session = world({ groupType = groupType })
        shape[2](session)
        local result = answer()
        assert(result.gates[3].ok == PASSES_GATE_3[groupType][index],
            'with the group type ' .. groupType .. ', gate 3 must answer ' .. tostring(PASSES_GATE_3[groupType][index])
                .. ' in ' .. shape[1])
    end
end
print('ok - gate 3: Party, Full Party, and Raid match the shape of the group exactly')

-- The reason of gate 3 says which rule the group breaks.
local session = world({ groupType = "PARTY" })
session.group:SetRaid(8)
local result = answer()
assert(result.firstFailing == 3 and result.reason == "the group type is Party, and you are in a raid",
    'a raid under the group type Party must fail gate 3 with its reason')
session = world({ groupType = "FULL_PARTY" })
session.group:SetParty(4)
result = answer()
assert(result.firstFailing == 3 and result.reason == "the group type is Full Party, and the group does not have five members",
    'a party of four under the group type Full Party must fail gate 3 with its reason')
session = world({ groupType = "RAID" })
session.group:SetParty(5)
result = answer()
assert(result.firstFailing == 3 and result.reason == "the group type is Raid, and you are not in a raid",
    'a party under the group type Raid must fail gate 3 with its reason')
print('ok - gate 3: the reason names the group type and the rule')

-- The default group type is Party, so a party of two works at once and a
-- raid stays quiet.
local fresh = ADDON()
fresh.player.role = "HEALER"
fresh.group:SetParty(2)
fresh:Login()
assert(HealerOOM.Context.Evaluate("DEATH").gates[3].ok == true, 'a party of two must pass gate 3 on a fresh install')
fresh.group:SetRaid(8)
assert(HealerOOM.Context.Evaluate("DEATH").gates[3].ok == false, 'a raid must fail gate 3 on a fresh install')
print('ok - gate 3: the default group type is Party')

-- Gate 4: the assigned role. Only "HEALER" passes. The simulation has no
-- class API and no talent API at all, and this scenario makes the proof
-- explicit: a mere lookup of one of them fails the suite.
local CLASS_AND_TALENT = {
    UnitClass = true, UnitClassBase = true, GetSpecialization = true,
    C_SpecializationInfo = true, C_Traits = true, C_ClassTalents = true, GetTalentTabInfo = true,
}
setmetatable(_G, { __index = function(_, name)
    if CLASS_AND_TALENT[name] then
        error("Context looked at " .. name .. ": the assigned role is the only healer test")
    end
    return nil
end })
local REASONS = {
    TANK = "your assigned role is TANK, not Healer",
    DAMAGER = "your assigned role is DAMAGER, not Healer",
    NONE = "your assigned role is not set",
}
for _, role in ipairs({ "TANK", "DAMAGER", "NONE" }) do
    local session = world()
    session.player.role = role
    local result = answer()
    assert(result.gates[4].ok == false and result.firstFailing == 4 and result.reason == REASONS[role],
        'the role ' .. role .. ' must fail gate 4 with its reason')
    assert(result.role == role, 'the answer must show the role ' .. role)
end
local healer = world()
healer.player.role = "HEALER"
assert(answer().gates[4].ok == true, 'the role HEALER must pass gate 4')
print('ok - gate 4: only the assigned role Healer passes, and no class and no talent is read')

-- A build that does not answer the role fails the gate, and says so.
local silent = world(nil, function(w) w:RemoveApi("UnitGroupRolesAssigned") end)
local result = answer()
assert(result.gates[4].ok == false and result.reason == "the game does not answer your role",
    'a missing role API must fail gate 4, and the reason must say so')
print('ok - gate 4: a missing role API fails the gate with a reason')

-- The gate follows a role change without a reload. The role is read
-- again on ROLE_CHANGED_INFORM, on GROUP_ROSTER_UPDATE, and on every poll.
local session = world()
assert(answer().gates[4].ok == true, 'the gate starts with the role Healer')
session.player.role = "TANK"
session:Fire("ROLE_CHANGED_INFORM", "Healer", "Healer", "HEALER", "TANK")
assert(answer().gates[4].ok == false, 'a role change must reach the gate at once')
session.player.role = "HEALER"
session:Fire("GROUP_ROSTER_UPDATE")
assert(answer().gates[4].ok == true, 'a new group roster must read the role again')
session.player.role = "DAMAGER"
session:Advance(0.5)
assert(answer().gates[4].ok == false, 'every poll must read the role again')
assert(session:Listens("ROLE_CHANGED_INFORM") and session:Listens("GROUP_ROSTER_UPDATE"),
    'the addon must listen for the role change and the group roster')
print('ok - gate 4: the role is read again on a role change, on a new roster, and on every poll')

-- Gate 5: a battleground always fails, and either answer is enough: the
-- instance type, or C_PvP. The arena option does not open a battleground.
local BATTLEGROUNDS = {
    { "an instance of type pvp", function(g) g.instance:Enter("pvp", "Warsong Gulch") end },
    { "C_PvP.IsBattleground answering true", function(g) g.pvp.battleground = true end },
}
for _, saved in ipairs({ {}, { announceInArenas = true }, { onlyInInstance = true } }) do
    for _, place in ipairs(BATTLEGROUNDS) do
        local session = world(saved)
        place[2](session)
        local result = answer()
        assert(result.gates[5].ok == false and result.firstFailing == 5 and result.reason == "you are in a battleground",
            'a battleground must fail gate 5 in ' .. place[1])
    end
end
print('ok - gate 5: a battleground always fails, by its type or by C_PvP')

-- An arena fails unless the arena option is on. Either answer is enough.
local ARENAS = {
    { "an instance of type arena", function(g) g.instance:Enter("arena", "Nagrand Arena") end },
    { "C_PvP.IsArena answering true", function(g) g.pvp.arena = true end },
}
for _, place in ipairs(ARENAS) do
    local session = world()
    place[2](session)
    local result = answer()
    assert(result.gates[5].ok == false and result.firstFailing == 5
        and result.reason == "you are in an arena, and the arena option is off",
        'an arena must fail gate 5 while the arena option is off, in ' .. place[1])
    session = world({ announceInArenas = true })
    place[2](session)
    assert(answer().gates[5].ok == true, 'the arena option must open gate 5 in ' .. place[1])
end
print('ok - gate 5: an arena fails until the arena option is on')

-- Any other instance, and the open world, pass gate 5.
for _, place in ipairs({
    { "the open world", function(g) g.instance:Leave() end },
    { "a dungeon", function(g) g.instance:Enter("party", "The Deadmines") end },
    { "a raid instance", function(g) g.instance:Enter("raid", "Molten Core") end },
    { "a scenario", function(g) g.instance:Enter("scenario", "A Scenario") end },
}) do
    local session = world()
    place[2](session)
    assert(answer().gates[5].ok == true, place[1] .. ' must pass gate 5')
end
print('ok - gate 5: the open world, a dungeon, a raid instance, and a scenario pass')

-- Gate 6: the only-in-instance option. It is off by default, so the open
-- world hears the lines. When it is on, the player must be in an
-- instance that is not a battleground and not an arena, unless the arena
-- option is on.
local fresh = ADDON()
fresh.player.role = "HEALER"
fresh.group:SetParty(5)
fresh:Login()
assert(HealerOOM.Context.Evaluate("DEATH").gates[6].ok == true,
    'the only-in-instance option is off by default, so the open world passes gate 6')
local session = world({ onlyInInstance = true })
local result = answer()
assert(result.gates[6].ok == false and result.firstFailing == 6
    and result.reason == "the only-in-instance option is on, and you are not in an instance",
    'with the option on, the open world must fail gate 6')
for _, place in ipairs({
    { "a dungeon", function(g) g.instance:Enter("party", "The Deadmines") end },
    { "a raid instance", function(g) g.instance:Enter("raid", "Molten Core") end },
    { "a scenario", function(g) g.instance:Enter("scenario", "A Scenario") end },
}) do
    session = world({ onlyInInstance = true })
    place[2](session)
    assert(answer().allowed == true, 'with the option on, ' .. place[1] .. ' must pass every gate')
end
print('ok - gate 6: the option is off by default, and on it wants an instance')

-- The interaction with the battleground and arena rules. With the option
-- on, a battleground fails gate 5 first and gate 6 too. An arena fails
-- gate 5 and gate 6 while the arena option is off, and passes both when
-- it is on.
session = world({ onlyInInstance = true })
session.instance:Enter("pvp", "Warsong Gulch")
result = answer()
assert(result.firstFailing == 5 and result.gates[6].ok == false,
    'a battleground fails gate 5 first and gate 6 as well')
session = world({ onlyInInstance = true })
session.instance:Enter("arena", "Nagrand Arena")
result = answer()
assert(result.firstFailing == 5 and result.gates[6].ok == false,
    'an arena fails gate 5 and gate 6 while the arena option is off')
session = world({ onlyInInstance = true, announceInArenas = true })
session.instance:Enter("arena", "Nagrand Arena")
result = answer()
assert(result.gates[5].ok == true and result.gates[6].ok == true,
    'the arena option opens gate 5 and gate 6 in an arena')
print('ok - gate 6: the arena option opens the only-in-instance gate in an arena')

-- A build without C_PvP still answers gate 5 from the instance type, and
-- a build without IsInInstance still answers it from C_PvP.
local noPvP = world(nil, function(w) w:RemoveApi("C_PvP") end)
noPvP.instance:Enter("pvp", "Warsong Gulch")
assert(answer().gates[5].ok == false, 'without C_PvP, a battleground of type pvp must still fail gate 5')
local noInstance = world(nil, function(w) w:RemoveApi("IsInInstance") end)
noInstance.pvp.battleground = true
assert(answer().gates[5].ok == false, 'without IsInInstance, C_PvP must still fail gate 5 in a battleground')
noInstance.pvp.battleground = false
assert(answer().gates[5].ok == true and answer().reason ~= "you are in a battleground",
    'without IsInInstance, the open world must pass gate 5')
-- A build that answers neither source cannot pass the gate, and the
-- reason says so.
local blind = world(nil, function(w) w:RemoveApi("C_PvP"); w:RemoveApi("IsInInstance") end)
local result = answer()
assert(result.gates[5].ok == false and result.reason == "the game does not say whether you are in a battleground",
    'without both sources, gate 5 must fail and say why')
print('ok - gate 5: either the instance type or C_PvP is enough, and neither fails the gate')

-- The answer carries the instance type for the status block.
local types = {
    { "none", function(g) g.instance:Leave() end },
    { "party", function(g) g.instance:Enter("party", "The Deadmines") end },
    { "arena", function(g) g.instance:Enter("arena", "Nagrand Arena") end },
    { "pvp", function(g) g.instance:Enter("pvp", "Warsong Gulch") end },
}
for _, entry in ipairs(types) do
    local session = world()
    entry[2](session)
    assert(answer().instanceType == entry[1], 'the answer must show the instance type ' .. entry[1])
end
print('ok - the answer carries the instance type')

-- Gate 7: the player is alive, except for the death line. The DeathMonitor
-- knows whether the player is dead, from the events of the game.
local session = world()
session:Fire("PLAYER_DEAD")
for _, entry in ipairs(KINDS) do
    local result = HealerOOM.Context.Evaluate(entry[1])
    if entry[1] == "DEATH" then
        assert(result.gates[7].ok == true, 'the death line must pass the alive gate while the player is dead')
    else
        assert(result.gates[7].ok == false and result.firstFailing == 7 and result.reason == "you are dead",
            'the ' .. entry[3] .. ' line must fail gate 7 while the player is dead')
    end
end
session:Fire("PLAYER_ALIVE")
local result = HealerOOM.Context.Evaluate("RESURRECT")
assert(result.gates[7].ok == true and result.allowed == true,
    'once the player is alive again, the other lines pass gate 7')
session:Fire("PLAYER_DEAD")
session:Fire("PLAYER_ALIVE")
session:Fire("PLAYER_UNGHOST")
assert(HealerOOM.Context.Evaluate("RESURRECT").gates[7].ok == true,
    'a ghost who comes back is alive again, and the other lines pass gate 7')
print('ok - gate 7: every line but the death line fails while the player is dead')

-- Gate 8, the channel: Party needs a group, and reaches the subgroup of a
-- raid. Raid needs a raid. A custom channel needs membership in the named
-- channel.
local session = world()
assert(answer().gates[8].ok == true, 'the Party channel is available in a party')
session = world({ groupType = "RAID" })
session.group:SetRaid(8)
assert(answer().gates[8].ok == true, 'the Party channel is available in a raid, where it reaches the subgroup')
session = world({ channel = "RAID" })
local result = answer()
assert(result.gates[8].ok == false and result.reason == "the Raid channel is not available: you are not in a raid",
    'the Raid channel must fail gate 8 in a party')
session = world({ channel = "RAID", groupType = "RAID" })
session.group:SetRaid(8)
assert(answer().gates[8].ok == true, 'the Raid channel is available in a raid')
session = world({ channel = "CUSTOM", customChannel = "healercd" })
result = answer()
assert(result.gates[8].ok == false
    and result.reason == "the custom channel is not available: you are not in the channel healercd",
    'a custom channel must fail gate 8 while the player is not in it')
session.chat:Join("healercd")
assert(answer().gates[8].ok == true, 'a custom channel is available once the player is in it')
session.chat:Leave("healercd")
assert(answer().gates[8].ok == false, 'a custom channel fails gate 8 again once the player leaves it')
result = HealerOOM.Context.Evaluate("DEATH")
session = world({ channel = "CUSTOM" })
result = answer()
assert(result.gates[8].ok == false and result.reason == "the custom channel is not available: it has no name",
    'a custom channel without a name must fail gate 8')
session = world()
session.group:SetSolo()
assert(answer().gates[2].ok == false and answer().gates[8].ok == false,
    'on their own, the player is in no group, and so the Party channel is not available either')
print('ok - gate 8: Party needs a group, Raid needs a raid, and a custom channel needs membership')

-- Gate 8, the chat lockdown: the addon drops its line itself when the game
-- blocks addon chat, and sends again when the lockdown ends.
session = world()
session.chat.lockdown = true
result = answer()
assert(result.gates[8].ok == false and result.firstFailing == 8
    and result.reason == "the game blocks addon chat: the chat lockdown is on",
    'the chat lockdown must fail gate 8')
session.chat.lockdown = false
assert(answer().allowed == true, 'the lines may go out again when the lockdown ends')

-- Gate 8, the restriction state for chat: above zero, the line is dropped.
-- Zero is inactive, one is activating, and two is active.
for _, state in ipairs({ 1, 2 }) do
    session = world()
    session.chat.restriction = state
    result = answer()
    assert(result.gates[8].ok == false and result.firstFailing == 8
        and result.reason == "the game restricts addon chat: the restriction state is " .. state,
        'the restriction state ' .. state .. ' must fail gate 8')
end
session = world()
session.chat.restriction = 0
assert(answer().allowed == true, 'the restriction state zero must pass gate 8')
print('ok - gate 8: the chat lockdown and a restriction state above zero fail the gate')

-- A build without the lockdown check, or without the restriction state,
-- cannot say that addon chat is free. The gate fails, and the reason says
-- so: the addon never guesses.
session = world(nil, function(w) w:RemoveApi("C_ChatInfo.InChatMessagingLockdown") end)
result = answer()
assert(result.gates[8].ok == false and result.reason == "the game does not say whether the chat lockdown is on",
    'a missing lockdown check must fail gate 8, and the reason must say so')
session = world(nil, function(w) w:RemoveApi("C_RestrictedActions") end)
result = answer()
assert(result.gates[8].ok == false and result.reason == "the game does not say whether addon chat is restricted",
    'a missing restriction API must fail gate 8, and the reason must say so')
print('ok - gate 8: a missing lockdown check or restriction API fails the gate with a reason')

-- Every gate fails in the order of the specification, and the first failing
-- gate is the one reported. The walk starts in a world where every gate
-- that can fail does fail for the out-of-mana line, and fixes one gate at
-- a time, from the first to the last. After each fix, the gates from the
-- next one on still fail, and the next one is reported. The mana is
-- secret in the walk and the layout channel is closed, so strategy C is
-- at work, and gate 9 passes for the out-of-mana line: it never fails
-- in the walk.
session = ADDON(closed)
session.player.role = "TANK"
session.group:SetSolo()
session.instance:Enter("pvp", "Warsong Gulch")
session:Login({ enabled = false, groupType = "RAID", onlyInInstance = true, channel = "CUSTOM", customChannel = "healercd" })
session:Fire("PLAYER_DEAD")
local function step(number, reason)
    local result = HealerOOM.Context.Evaluate("OUT_OF_MANA")
    assert(result.allowed == false and result.firstFailing == number and result.reason == reason,
        'gate ' .. number .. ' must be the first failing gate, with the reason: ' .. reason)
    local still = failing(result)
    assert(#still == 9 - number and still[1] == number,
        'the gates ' .. number .. ' to 8 must still fail, not ' .. table.concat(still, ","))
end
step(1, "the master switch is off")
HealerOOM.SetSetting("enabled", true)
step(2, "you are not in a group")
session.group:SetParty(3)
step(3, "the group type is Raid, and you are not in a raid")
session.group:SetRaid(8)
step(4, "your assigned role is TANK, not Healer")
session.player.role = "HEALER"
session:Fire("GROUP_ROSTER_UPDATE")
step(5, "you are in a battleground")
session.instance:Leave()
step(6, "the only-in-instance option is on, and you are not in an instance")
HealerOOM.SetSetting("onlyInInstance", false)
step(7, "you are dead")
session:Fire("PLAYER_ALIVE")
step(8, "the custom channel is not available: you are not in the channel healercd")
session.chat:Join("healercd")
print('ok - every gate fails in the order of the specification, and the first failing gate is the one reported')

-- Gate 9 asks the mana reader whether it has an answer for the line. In
-- the world of the walk the mana is secret and the layout channel is
-- closed, so strategy C is at work.
-- It answers the out-of-mana line, and gate 9 passes: every gate passes
-- for that line here. It does not answer the low mana line, and gate 9
-- fails for that line with the reason. A line that is not a mana line
-- does not need the reader.
local result = HealerOOM.Context.Evaluate("OUT_OF_MANA")
assert(result.gates[9].ok == true and result.allowed == true and result.firstFailing == nil,
    'under strategy C, the out-of-mana line must pass gate 9, and so every gate in the world of the walk at the end')
result = HealerOOM.Context.Evaluate("LOW_MANA")
assert(result.gates[9].ok == false and result.firstFailing == 9
    and result.reason == "strategy C sees failed casts only: the low mana line has no answer",
    'under strategy C, the low mana line must fail gate 9 with its reason, not "' .. tostring(result.reason) .. '"')
assert(HealerOOM.Context.Evaluate("DEATH").gates[9].ok == true, 'the death line does not need the mana reader')
assert(HealerOOM.Context.Evaluate("RESURRECT").allowed == true and HealerOOM.Context.Evaluate("DEATH").allowed == true,
    'every line that is not the low mana line passes every gate in the world of the walk at the end')
print('ok - gate 9: under strategy C, the out-of-mana line passes and the low mana line fails')

-- With the mana secret and the layout channel open, strategy B is at
-- work, and both mana lines pass gate 9.
session = world()
assert(HealerOOM.Context.Evaluate("LOW_MANA").gates[9].ok == true
    and HealerOOM.Context.Evaluate("OUT_OF_MANA").gates[9].ok == true,
    'under strategy B, both mana lines must pass gate 9')
print('ok - gate 9: under strategy B, both mana lines pass')

-- With plain numbers, strategy A is at work, and both mana lines pass
-- gate 9.
session = world(nil, function(w) w.mana.secret = false end)
assert(HealerOOM.Context.Evaluate("LOW_MANA").gates[9].ok == true
    and HealerOOM.Context.Evaluate("OUT_OF_MANA").gates[9].ok == true,
    'under strategy A, both mana lines must pass gate 9')
print('ok - gate 9: under strategy A, both mana lines pass')

-- With no strategy at work, no mana line has an answer, and gate 9
-- fails for both with the reason. The mana is secret, the layout channel
-- is closed, and the client has no combat question. The death and the
-- resurrecting lines still pass every gate: the addon is never dead.
session = world(nil, function(w)
    closed(w)
    w:RemoveApi("InCombatLockdown")
end)
for _, entry in ipairs(KINDS) do
    local result = HealerOOM.Context.Evaluate(entry[1])
    if entry[1] == "LOW_MANA" or entry[1] == "OUT_OF_MANA" then
        assert(result.gates[9].ok == false and result.firstFailing == 9
            and result.reason == "the mana cannot be read: no strategy works",
            'with no strategy, the ' .. entry[3] .. ' line must fail gate 9 with its reason')
    else
        assert(result.allowed == true, 'with no strategy, the ' .. entry[3] .. ' line must still pass every gate')
    end
end
print('ok - gate 9: with no strategy, both mana lines fail, and the other lines still pass')

-- The answer lists the nine gates by name, in the order of the
-- specification.
local names = {}
for index, gate in ipairs(result.gates) do
    assert(gate.n == index, 'gate ' .. index .. ' must carry its number')
    names[index] = gate.name
end
assert(#result.gates == 9, 'the answer must list nine gates, not ' .. #result.gates)
assert(table.concat(names, "|") == "switches|group|group type|role|battleground and arena|only in instance|alive|channel|mana reader",
    'the gates must be named and ordered as the specification lists them')
print('ok - the answer lists the nine gates by name, in the order of the specification')
