-- Commands of Healer OOM: the words of the chat command. The player
-- types /oom or /healeroom, the two names of one slash key, and the word
-- after it runs one action. The command is the quick path to what the
-- options page also offers, so a player can switch the addon, check why
-- a line does not go out, send a test line, and read how the mana reader
-- works without opening the page.
--
-- The words, in the order the help lists them:
--
--   (none)  open the options page on the id of its category
--   on      set the master switch on
--   off     set the master switch off
--   status  print every setting, the facts of the world, and the first
--           failing gate, or that every gate passes
--   test    send "Healer OOM test." through the Announcer's Send
--   probe   test the mana reader and print its strategy, calibration
--           widths, and last reading
--   now     the manual announce: send the out-of-mana message at once
--   help    list the words
--
-- An unknown word points at help. The word matches without case, and
-- the rest of the line may carry extra spaces.
--
-- test and now share the send function of the Announcer and skip the
-- group, role, and instance gates. They keep the master switch, and now
-- keeps the out-of-mana switch as well. The channel is checked, with its
-- reason printed when it is not available. They attempt the send under
-- lockdown and under a chat restriction state, and report what the send
-- answered, because the manual announce exists for a key press under
-- lockdown.
--
-- The status command evaluates the out-of-mana announcement. That is
-- the manual announce's line and the one mana line that every strategy
-- can answer, so its first failing gate is the one a player can act on.
-- The settings and the facts come from Core, Context, and the mana
-- reader, never from a second copy.
--
-- The printed output goes through DEFAULT_CHAT_FRAME:AddMessage, one
-- fact per line, and every line starts with "Healer OOM: ".

local _, ns = ...

SLASH_OOM1 = "/oom"
SLASH_OOM2 = "/healeroom"

-- Prints one fact for the player.
local function say(text)
    DEFAULT_CHAT_FRAME:AddMessage("Healer OOM: " .. text)
end

-- Opens the options page through the one public call of Options.
local function openPage()
    local options = ns.Options
    if type(options) == "table" and type(options.Open) == "function" then options.Open() end
end

-- Sets the master switch through the setter of Core and says so.
local function setMaster(on)
    ns.SetSetting("enabled", on == true)
    if on == true then
        say("the master switch is on.")
    else
        say("the master switch is off.")
    end
end

-- The kind of the announcement that the status command evaluates. The
-- out-of-mana line is the manual announce's line and the one mana line
-- that every strategy can answer, so its first failing gate is the one
-- the player can act on.
local STATUS_KIND = "OUT_OF_MANA"

local CHANNEL_NAMES = { PARTY = "Party", RAID = "Raid", CUSTOM = "Custom" }
local GROUP_TYPE_NAMES = { PARTY = "Party", FULL_PARTY = "Full Party", RAID = "Raid" }
local ROLE_NAMES = { HEALER = "Healer", TANK = "Tank", DAMAGER = "Damager", NONE = "not set" }

local function nameOf(names, value)
    return names[value] or "unknown"
end

local function onOff(value)
    if value == true then return "on" end
    return "off"
end

-- Calls a game function through a type check and a protected call, and
-- answers its first value, or nil when it is absent or raises.
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return value
end

-- The role line. A player whose role is not Healer reads how to set it,
-- because that is why no line goes out.
local function roleLine(role)
    local line = "role: " .. nameOf(ROLE_NAMES, role)
    if role ~= "HEALER" then
        line = line .. ". To let the lines go out, set your role to Healer in the group frames."
    end
    say(line)
end

-- The group line: the shape of the group of the moment and its size.
local function groupLine(size)
    if ask(IsInGroup) ~= true then
        say("group: none")
        return
    end
    local shape = "a party"
    if ask(IsInRaid) == true then shape = "a raid" end
    if type(size) == "number" then
        say("group: " .. shape .. " of " .. size)
    else
        say("group: " .. shape)
    end
end

-- The settings, one fact per line, read through the getter.
local function printSettings()
    say("master switch: " .. onOff(ns.GetSetting("enabled")))
    say("channel: " .. nameOf(CHANNEL_NAMES, ns.GetSetting("channel")))
    local custom = ns.GetSetting("customChannel")
    if custom == "" then custom = "none" end
    say("custom channel: " .. custom)
    say("group type: " .. nameOf(GROUP_TYPE_NAMES, ns.GetSetting("groupType")))
    say("only in an instance: " .. onOff(ns.GetSetting("onlyInInstance")))
    say("announce in arenas: " .. onOff(ns.GetSetting("announceInArenas")))
    say("low mana announcement: " .. onOff(ns.GetSetting("announceLowMana")))
    say("out of mana announcement: " .. onOff(ns.GetSetting("announceOutOfMana")))
    say("death announcement: " .. onOff(ns.GetSetting("announceDeath")))
    say("resurrecting announcement: " .. onOff(ns.GetSetting("announceResurrect")))
    say("low mana threshold: " .. ns.GetSetting("lowManaThreshold") .. "%")
    say("out of mana threshold: " .. ns.GetSetting("oomThreshold") .. "%")
    say('low mana message: "' .. ns.GetSetting("lowManaMessage") .. '"')
    say('out of mana message: "' .. ns.GetSetting("oomMessage") .. '"')
    say('death message: "' .. ns.GetSetting("deathMessage") .. '"')
    say('resurrecting message: "' .. ns.GetSetting("resurrectMessage") .. '"')
end

-- status: every setting, the facts of Context, and the first failing
-- gate, or that every gate passes.
local function printStatus()
    printSettings()
    local Context = ns.Context
    if type(Context) ~= "table" or type(Context.Evaluate) ~= "function" then
        say("the gates are unknown: the Context module is not loaded")
        return
    end
    local answer = Context.Evaluate(STATUS_KIND)
    roleLine(answer.role)
    groupLine(answer.groupSize)
    local instance = answer.instanceType
    say("instance: " .. (type(instance) == "string" and instance or "unknown"))
    if answer.allowed then
        say("every gate passes: the lines can go out")
        return
    end
    local gate = answer.gates[answer.firstFailing]
    if gate == nil then
        say("first failing gate: unknown")
        return
    end
    say("first failing gate: " .. answer.firstFailing .. ", " .. gate.name .. ": " .. tostring(answer.reason))
end

-- test: one fixed line through the Announcer's Send, at once. The
-- master switch applies; the group, role, and instance gates do not.
-- The channel is checked by the send, and a lockdown or a restriction
-- state does not stop the attempt: the send reports its outcome.
local function printTest()
    if ns.GetSetting("enabled") ~= true then
        say("test line not sent: the master switch is off.")
        return
    end
    local announcer = ns.Announcer
    if type(announcer) ~= "table" or type(announcer.Send) ~= "function" then
        say("test line not sent: the Announcer module is not loaded.")
        return
    end
    local sent, reason = announcer.Send("Healer OOM test.")
    if sent then
        say("test line sent.")
    else
        say("test line not sent: " .. tostring(reason) .. ".")
    end
end

-- now: the manual announce. The saved out-of-mana message goes out
-- through the same Send, at once, and names its kind so that the
-- automatic line keeps its 30-second gap. The master switch and the
-- out-of-mana switch apply; the group, role, and instance gates do not.
-- A lockdown or a restriction state does not stop the attempt.
local function printNow()
    if ns.GetSetting("enabled") ~= true then
        say("out-of-mana line not sent: the master switch is off.")
        return
    end
    if ns.GetSetting("announceOutOfMana") ~= true then
        say("out-of-mana line not sent: the out of mana announcement is off.")
        return
    end
    local announcer = ns.Announcer
    if type(announcer) ~= "table" or type(announcer.Send) ~= "function" then
        say("out-of-mana line not sent: the Announcer module is not loaded.")
        return
    end
    local sent, reason = announcer.Send(ns.GetSetting("oomMessage"), "OUT_OF_MANA")
    if sent then
        say("out-of-mana line sent.")
    else
        say("out-of-mana line not sent: " .. tostring(reason) .. ".")
    end
end

-- The calibration widths of one row of the reader's report, one fact per
-- line: the answer frame carries the marker, the echo frame does not.
local function calibrationLine(row)
    local line = "calibration: " .. row.frame .. " phase " .. row.phase .. ": "
    if row.marker ~= nil then line = line .. "marker " .. row.marker .. ", " end
    return line .. "no " .. row.no .. ", yes " .. row.yes
end

-- The last reading of the curve probe, one fact: what it answered,
-- whether it was verified, and when it came. Nothing read yet says none.
local function readingLine(reading)
    if type(reading) ~= "table" then return "last reading: none" end
    local answer = "no answer"
    if reading.answer == true then
        answer = "yes"
    elseif reading.answer == false then
        answer = "no"
    end
    local line = "last reading: " .. answer
    if reading.verified == true then
        line = line .. ", verified"
    else
        line = line .. ", not verified: " .. tostring(reading.reason)
    end
    if type(reading.at) == "number" then line = line .. ", at " .. reading.at end
    return line
end

-- probe: a fresh self-test of the mana reader, then its strategy, its
-- state, whether it is verified, why each strategy is out when none
-- works, the calibration widths, and the last reading.
local function printProbe()
    local reader = ns.ManaReader
    if type(reader) ~= "table" or type(reader.SelfTest) ~= "function" or type(reader.Status) ~= "function" then
        say("probe: the mana reader is not loaded")
        return
    end
    reader.SelfTest()
    local status = reader.Status()
    say("strategy: " .. (status.strategy or "none"))
    say("state: " .. tostring(status.state))
    say("verified: " .. (status.verified == true and "yes" or "no"))
    if status.detail ~= nil then say("detail: " .. tostring(status.detail)) end
    if type(status.calibration) == "table" then
        for _, row in ipairs(status.calibration) do say(calibrationLine(row)) end
    else
        say("calibration: none")
    end
    say(readingLine(status.reading))
end

-- help: every word, one per line, and the two ways to open the page.
local function printHelp()
    say("commands:")
    say("/oom: open the page.")
    say("/healeroom: the same command.")
    say("on: turn the master switch on.")
    say("off: turn the master switch off.")
    say("status: print the settings and the first failing gate.")
    say("test: send a test line to the channel.")
    say("probe: print how the mana reader works on this client.")
    say("now: send the out-of-mana message at once, for a macro.")
    say("help: list the commands.")
end

-- Runs the word of the command. The rest of the line may be nil, empty,
-- or padded with spaces, and the word matches without case.
local function run(rest)
    local word = ""
    if type(rest) == "string" then
        word = rest:match("^%s*(%S*)") or ""
    end
    word = word:lower()
    if word == "" then
        openPage()
    elseif word == "on" then
        setMaster(true)
    elseif word == "off" then
        setMaster(false)
    elseif word == "status" then
        printStatus()
    elseif word == "test" then
        printTest()
    elseif word == "now" then
        printNow()
    elseif word == "probe" then
        printProbe()
    elseif word == "help" then
        printHelp()
    else
        say('unknown word "' .. word .. '". Type /oom help for the words.')
    end
end

SlashCmdList.OOM = run
