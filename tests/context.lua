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
assert(result.role == "HEALER" and result.groupSize == 5 and result.channel == "PARTY",
    'the answer must carry the role, the group size, and the channel')
print('ok - every gate passes for a healer in a party of five, and no gate is reported')

-- Gate 1: the master switch, and the announcement's own switch. Each of
-- the four announcements has its own switch, and only its own. The
-- message keys and texts are here to name the four kinds of the
-- specification.
local KINDS = {
    { "LOW_MANA", "announceLowMana", "lowManaMessage", "Healer is low mana.", "low mana" },
    { "OUT_OF_MANA", "announceOutOfMana", "oomMessage", "Healer is OOM.", "out of mana" },
    { "DEATH", "announceDeath", "deathMessage", "Healer has died.", "death" },
    { "RESURRECT", "announceResurrect", "resurrectMessage", "Resurrecting %t.", "resurrecting" },
}
local off = world({ enabled = false })
for _, entry in ipairs(KINDS) do
    local result = answer(entry[1])
    assert(result.allowed == false and result.firstFailing == 1,
        'the master switch off must fail gate 1 for ' .. entry[5])
    assert(result.reason == "the master switch is off", 'gate 1 must say that the master switch is off')
end
print('ok - gate 1: the master switch off fails every announcement')

for _, entry in ipairs(KINDS) do
    world({ [entry[2]] = false })
    local result = HealerOOM.Context.Evaluate(entry[1])
    assert(result.allowed == false and result.firstFailing == 1,
        'the ' .. entry[5] .. ' announcement off must fail gate 1 for its own line')
    assert(result.reason == "the " .. entry[5] .. " announcement is off",
        'gate 1 must name the announcement that is off')
    for _, other in ipairs(KINDS) do
        if other[1] ~= entry[1] then
            local beside = HealerOOM.Context.Evaluate(other[1])
            assert(beside.gates[1].ok == true,
                'the ' .. entry[5] .. ' announcement off must not fail gate 1 for ' .. other[5])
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
