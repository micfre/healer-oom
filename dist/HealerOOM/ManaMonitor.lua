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
-- Announcer calls back when the line went out. An episode that is active
-- and not yet announced raises its request again on every poll, so that
-- a line held back by a gap or by a gate goes out when the way is free.
-- The exception is the double crossing, where low mana counts as
-- announced without a line.
--
-- The poll asks only for the predicates it needs: the crossing predicate
-- of each episode that is not active, the re-arm predicate of each
-- episode that is active, and "above zero" only when a threshold is
-- crossed. The mana is at its level, so the first poll is a crossing.
--
-- Strategy C hears a failed cast and nothing else. The monitor takes
-- that answer and raises the out-of-mana line once, with a check that
-- stays true for that poll only: the next poll cannot know whether the
-- mana is still out, and a line that could not go out at once is dropped
-- as no longer true rather than sent late. The reader hears one cast in
-- sixty seconds, so the line has the same rhythm, and no episode and no
-- re-arm point exists under strategy C. The zero-mana rule cannot be
-- checked either; the state line of the reader says so.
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

-- The check of the last line from a failed cast. It stays true for one
-- poll: the next poll sets it to false before anything else runs.
local castCheck = nil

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

-- Raises a line of a kind with the saved message of that announcement.
local function messageOf(kind)
    return ns.GetSetting(ns.ANNOUNCEMENTS[kind].message)
end

-- Raises the request of an episode. The Announcer calls back when the
-- line went out, and that is the moment the episode is announced.
local function raise(kind)
    local episode = episodes[kind]
    ns.Announcer.Request(kind, messageOf(kind), function() return stillTrue(kind) end, function()
        episode.announced = true
    end)
end

-- One poll.
local function poll()
    local reader = ns.ManaReader
    local low, oom = episodes.LOW_MANA, episodes.OUT_OF_MANA
    local lowThreshold = ns.GetSetting("lowManaThreshold")
    local oomThreshold = ns.GetSetting("oomThreshold")

    -- The check of a line from a failed cast was true for its poll.
    if castCheck ~= nil then
        castCheck.valid = false
        castCheck = nil
    end

    -- Strategy C: a heard failed cast is the out-of-mana line, once. No
    -- predicate has an answer under strategy C, so there is nothing else
    -- to ask on this poll.
    if reader.TakeFailedCast() then
        local check = { valid = true }
        castCheck = check
        ns.Announcer.Request("OUT_OF_MANA", messageOf("OUT_OF_MANA"), function() return check.valid end)
        return
    end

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

    -- The zero rule: a crossing counts only above zero.
    if (lowCrossed or oomCrossed) and reader.AboveZero() ~= true then
        lowCrossed, oomCrossed = false, false
    end

    -- A crossing starts the episode and raises the line. The double
    -- crossing raises the out-of-mana line only, and low mana counts as
    -- announced.
    local raised = {}
    if oomCrossed then
        oom.active = true
        if lowCrossed then
            low.active, low.announced = true, true
        end
        raised.OUT_OF_MANA = true
        raise("OUT_OF_MANA")
    elseif lowCrossed then
        low.active = true
        raised.LOW_MANA = true
        raise("LOW_MANA")
    end

    -- An episode that is active and not yet announced raises its line
    -- again, so that a line held back by a gap or by a gate goes out when
    -- the way is free.
    if oom.active and not oom.announced and not raised.OUT_OF_MANA then
        raise("OUT_OF_MANA")
    end
    if low.active and not low.announced and not raised.LOW_MANA then
        raise("LOW_MANA")
    end
end

ns.OnPoll(poll)
