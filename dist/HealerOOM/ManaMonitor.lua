-- ManaMonitor of Healer OOM: the module that turns the predicates of the
-- mana reader into episodes, and raises the low-mana and the
-- out-of-mana requests.
--
-- The two thresholds come from the settings: L, the low-mana threshold,
-- and D, the out-of-mana threshold. The rules of the specification are
-- deliberate, and they differ by one word:
--
--   low mana     fires when the percent is at or below L, and the mana
--                is above zero. The predicate is "not at or above L+1".
--   out of mana  fires when the percent is below D, and the mana is
--                above zero. The predicate is "not at or above D".
--
-- So at D = 5 the out-of-mana line comes at one to four percent, and at
-- exactly five percent only the low mana line comes.
--
-- The zero rule. Exactly zero mana never sends a mana line: a talent
-- change can set the mana to zero, and that state is no news for the
-- group. "Above zero" is about the mana and not about the percent: one
-- point of mana is zero percent and still above zero.
--
-- The episodes. Each threshold has its own episode: the time from the
-- crossing until the mana recovers past the re-arm point. A threshold
-- announces once per episode. The episode ends when the mana reaches
-- the re-arm point, the threshold plus ten points capped at a hundred,
-- and the next crossing starts a new one.
--
-- The double crossing. When one poll crosses both thresholds, only the
-- out-of-mana line goes out, and the low-mana threshold counts as
-- announced for its episode. It has the higher priority of the two, and
-- one clear line is what the group needs.
--
-- "Announced" means sent. The monitor raises a request, and the
-- Announcer calls back when the line went out.
--
-- The poll asks only for the predicates it needs: the crossing predicate
-- of each episode that is not active, and "above zero" only when a
-- threshold is crossed. The mana is at its level, so the first poll is
-- a crossing.
--
-- Every request carries a check that says whether the line is still
-- true: the mana is still under the threshold and above zero.

local _, ns = ...

local Monitor = {}
ns.ManaMonitor = Monitor

-- The re-arm point of a threshold is the threshold plus this many points.
local RE_ARM_POINTS = 10

-- The episodes, one per threshold: whether the episode is active, and
-- whether the threshold announced in it.
local episodes = {
    LOW_MANA = { active = false, announced = false },
    OUT_OF_MANA = { active = false, announced = false },
}

-- The re-arm point of a threshold: the threshold plus ten points, capped
-- at a hundred.
local function reArmPoint(threshold)
    local point = threshold + RE_ARM_POINTS
    if point > 100 then return 100 end
    return point
end

-- The line of a kind is still true when the mana is still under the
-- threshold of that line and above zero. The thresholds are read when
-- the question is asked, so a line that waits follows a change of the
-- settings.
local function stillTrue(kind)
    local reader = ns.ManaReader
    local percent
    if kind == "LOW_MANA" then
        percent = ns.GetSetting("lowManaThreshold") + 1
    else
        percent = ns.GetSetting("oomThreshold")
    end
    return reader.AtLeast(percent) == false and reader.AboveZero() == true
end

-- Raises the request of an episode. The Announcer calls back when the
-- line went out, and that is the moment the episode is announced.
local function raise(kind)
    local episode = episodes[kind]
    local message = ns.GetSetting(ns.ANNOUNCEMENTS[kind].message)
    ns.Announcer.Request(kind, message, function() return stillTrue(kind) end, function()
        episode.announced = true
    end)
end

-- One poll.
local function poll()
    local reader = ns.ManaReader
    local low, oom = episodes.LOW_MANA, episodes.OUT_OF_MANA
    local lowThreshold = ns.GetSetting("lowManaThreshold")
    local oomThreshold = ns.GetSetting("oomThreshold")

    -- An active episode ends when the mana reaches its re-arm point.
    if oom.active and reader.AtLeast(reArmPoint(oomThreshold)) then
        oom.active, oom.announced = false, false
    end
    if low.active and reader.AtLeast(reArmPoint(lowThreshold)) then
        low.active, low.announced = false, false
    end

    -- The crossings of the episodes that are not active.
    local lowCrossed = not low.active and reader.AtLeast(lowThreshold + 1) == false
    local oomCrossed = not oom.active and reader.AtLeast(oomThreshold) == false
    if not lowCrossed and not oomCrossed then return end

    -- The zero rule: a crossing counts only above zero.
    if reader.AboveZero() ~= true then return end

    if oomCrossed then
        oom.active = true
        -- The double crossing: low mana counts as announced.
        if lowCrossed then
            low.active, low.announced = true, true
        end
        raise("OUT_OF_MANA")
    else
        low.active = true
        raise("LOW_MANA")
    end
end

ns.OnPoll(poll)
