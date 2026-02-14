-- Core.lua : CLEU parsing, kill detection (overkill), stats/history recording

local recentKills = {}
local targetDamage = {} -- targetDamage[destGUID][sourceName] = totalDmg
local targetDamageTime = {} -- targetDamageTime[destGUID] = GetTime() of first hit

-- Expose diagnostic info on the namespace
LastHit.coreLoaded = false
LastHit.cleuEventCount = 0
LastHit.cleuUnfilteredRegistered = false
LastHit.cleuLegacyRegistered = false

-- Bitmask constants for combat log flags
local AFFILIATION_MASK = 0x0F  -- COMBATLOG_OBJECT_AFFILIATION_MASK
local AFFILIATION_MINE = 0x01
local AFFILIATION_PARTY = 0x02
local AFFILIATION_RAID = 0x04
local TYPE_PLAYER = 0x0400     -- COMBATLOG_OBJECT_TYPE_PLAYER
local REACTION_HOSTILE = 0x40  -- COMBATLOG_OBJECT_REACTION_HOSTILE

local function DLog(msg)
    if LastHit and LastHit.DebugLog then
        LastHit.DebugLog(msg)
    end
end

local function IsSourceInGroup(flags)
    if not flags then return false end
    local affiliation = bit.band(flags, AFFILIATION_MASK)
    return affiliation == AFFILIATION_MINE
        or affiliation == AFFILIATION_PARTY
        or affiliation == AFFILIATION_RAID
end

local function IsHostilePlayer(flags)
    if not flags then return false end
    return bit.band(flags, TYPE_PLAYER) ~= 0
       and bit.band(flags, REACTION_HOSTILE) ~= 0
end

local function StripRealmName(name)
    if not name then return name end
    local dash = name:find("-")
    if dash then
        return name:sub(1, dash - 1)
    end
    return name
end

local function RecordKill(killerName, destName, spellName, damage, overkill, groupDmg)
    local db = LastHitDB
    if not db then return end

    if not db.stats[killerName] then
        db.stats[killerName] = { kills = 0, lastVictim = "" }
    end
    db.stats[killerName].kills = db.stats[killerName].kills + 1
    db.stats[killerName].lastVictim = destName

    local entry = {
        time = date("%H:%M:%S"),
        killer = killerName,
        victim = destName,
        spell = spellName,
        damage = damage,
        overkill = overkill,
        groupDmg = groupDmg,
    }
    table.insert(db.history, 1, entry)

    while #db.history > db.historyMax do
        table.remove(db.history, #db.history)
    end
end

-- Precision kill sound effects
-- Uses PlaySound with numeric IDs (PlaySoundFile paths don't work in TBC Classic)
-- Sound IDs: 8455 = LevelUp, 8554 = RaidWarning, 8459 = MapPing,
--            888 = igQuestLogAbandonQuest, 7037 = achievement sound
function LastHit.PlayPrecisionSound(overkill, killerName)
    local db = LastHitDB
    local threshold = (db and db.precisionThreshold) or 10
    local soundOn = (not db) or (db.soundEnabled ~= false and db.soundPrecision ~= false)
    local visualOn = (not db) or (db.visualPrecision ~= false)

    if overkill and overkill == 0 then
        -- Perfect kill: level up fanfare
        DLog("PERFECT KILL! overkill=0")
        if soundOn then
            PlaySound(8455, "Master")
        end
        if visualOn and RaidNotice_AddMessage then
            local text = "PERFECT KILL"
            if killerName then text = text .. " - " .. killerName end
            RaidNotice_AddMessage(RaidWarningFrame, text, { r = 1, g = 0.84, b = 0 })
        end
    elseif overkill and overkill > 0 and overkill < threshold then
        -- Precise kill: map ping / positive chime
        DLog("PRECISE KILL! overkill=" .. tostring(overkill))
        if soundOn then
            PlaySound(8459, "Master")
        end
        if visualOn and RaidNotice_AddMessage then
            local text = "PRECISE KILL (+" .. tostring(overkill) .. ")"
            if killerName then text = text .. " - " .. killerName end
            RaidNotice_AddMessage(RaidWarningFrame, text, { r = 0.5, g = 1, b = 0.5 })
        end
    end
end

local function OnKillingBlow(killerName, destGUID, destName, spellName, damage, overkill)
    if not LastHitDB or not LastHitDB.enabled then return end
    if not LastHit.GetGroupType() then
        DLog("OnKillingBlow SKIP: not in group")
        return
    end

    if recentKills[destGUID] then
        DLog("OnKillingBlow SKIP: dedup " .. tostring(destGUID))
        return
    end
    recentKills[destGUID] = GetTime()

    killerName = StripRealmName(killerName)
    destName = StripRealmName(destName)

    DLog("KILL OK: " .. tostring(killerName) .. " -> " .. tostring(destName) .. " (" .. tostring(spellName) .. ", " .. tostring(damage) .. " dmg)")

    -- Snapshot group damage on this target, then clean up
    local groupDmg = nil
    if targetDamage[destGUID] then
        groupDmg = {}
        for name, dmg in pairs(targetDamage[destGUID]) do
            groupDmg[name] = dmg
        end
        targetDamage[destGUID] = nil
        targetDamageTime[destGUID] = nil
    end

    RecordKill(killerName, destName, spellName, damage, overkill, groupDmg)

    -- Precision kill sounds + visual
    LastHit.PlayPrecisionSound(overkill, killerName)

    -- Kill streak tracking
    if LastHit.OnStreakKill then
        LastHit.OnStreakKill(killerName)
    end

    -- Broadcast kill data to group for distant sync
    if LastHit.BroadcastKillData then
        LastHit.BroadcastKillData(destGUID, killerName, destName, spellName, damage, overkill)
    end

    if LastHit.AnnounceKill then
        LastHit.AnnounceKill(killerName, destGUID, destName, spellName, damage)
    end

    if LastHit.RefreshUI then
        LastHit.RefreshUI()
    end
end

-- Remote kill received from another addon instance via addon message
function LastHit.OnRemoteKill(destGUID, killerName, destName, spellName, damage, overkill)
    if not LastHitDB or not LastHitDB.enabled then return end

    -- Dedup: if we already recorded this kill locally, skip
    if recentKills[destGUID] then
        DLog("REMOTE SKIP: dedup " .. tostring(destGUID))
        return
    end
    recentKills[destGUID] = GetTime()

    DLog("REMOTE KILL: " .. tostring(killerName) .. " -> " .. tostring(destName) .. " (" .. tostring(spellName) .. ", " .. tostring(damage) .. " dmg)")

    RecordKill(killerName, destName, spellName, damage, overkill, nil)

    -- Precision kill sounds + visual for remote kills too
    LastHit.PlayPrecisionSound(overkill, killerName)

    -- Kill streak tracking for remote kills
    if LastHit.OnStreakKill then
        LastHit.OnStreakKill(killerName)
    end

    if LastHit.RefreshUI then
        LastHit.RefreshUI()
    end
end

-- Damage subevent set for fast lookup
local DAMAGE_SUBEVENTS = {
    SPELL_DAMAGE = true,
    RANGE_DAMAGE = true,
    SPELL_PERIODIC_DAMAGE = true,
    DAMAGE_SHIELD = true,
}

-- CLEU handler (uses CombatLogGetCurrentEventInfo, no varargs needed)
local function HandleCombatLog()
    if not LastHitDB or not LastHitDB.enabled then return end

    LastHit.cleuEventCount = LastHit.cleuEventCount + 1

    local timestamp, subevent, hideCaster,
        sourceGUID, sourceName, sourceFlags, sourceRaidFlags,
        destGUID, destName, destFlags, destRaidFlags = CombatLogGetCurrentEventInfo()

    -- Log the very first event to prove the handler works
    if LastHit.cleuEventCount == 1 then
        DLog("CLEU: FIRST event! subevent=" .. tostring(subevent))
    end
    -- Log every 1000th event as heartbeat
    if LastHit.cleuEventCount % 1000 == 0 then
        DLog("CLEU: heartbeat, " .. LastHit.cleuEventCount .. " events so far")
    end

    if not subevent then return end

    -- Fast exit for irrelevant subevents
    local isDamage = (subevent == "SWING_DAMAGE") or DAMAGE_SUBEVENTS[subevent]
    if not isDamage then
        return
    end

    -- Log EVERY damage event before any filter
    DLog("CLEU " .. tostring(subevent) .. ": " .. tostring(sourceName)
        .. " (src 0x" .. string.format("%X", sourceFlags or 0)
        .. ") -> " .. tostring(destName)
        .. " (dst 0x" .. string.format("%X", destFlags or 0) .. ")")

    if not IsSourceInGroup(sourceFlags) then
        DLog("  SKIP: src not in group (aff=0x" .. string.format("%X", sourceFlags and bit.band(sourceFlags, AFFILIATION_MASK) or 0) .. ")")
        return
    end
    if not IsHostilePlayer(destFlags) then
        DLog("  SKIP: dst not hostile player")
        return
    end

    local spellName, damage, overkill

    if subevent == "SWING_DAMAGE" then
        local amount, over = select(12, CombatLogGetCurrentEventInfo())
        damage = amount
        overkill = over
        spellName = "Melee"
    else
        local spellId, sName, spellSchool, amount, over = select(12, CombatLogGetCurrentEventInfo())
        spellName = sName
        damage = amount
        overkill = over
    end

    DLog("  PARSED: spell=" .. tostring(spellName) .. " dmg=" .. tostring(damage) .. " overkill=" .. tostring(overkill))

    -- Accumulate damage per source on this target
    if damage and damage > 0 and destGUID and sourceName then
        if not targetDamage[destGUID] then
            targetDamage[destGUID] = {}
            targetDamageTime[destGUID] = GetTime()
        end
        local sn = StripRealmName(sourceName)
        targetDamage[destGUID][sn] = (targetDamage[destGUID][sn] or 0) + damage
    end

    if overkill and overkill >= 0 then
        OnKillingBlow(sourceName, destGUID, destName, spellName, damage, overkill)
    end
end

local function HandlePartyKill(a1, a2)
    if not LastHitDB or not LastHitDB.enabled then return end

    DLog("PARTY_KILL raw: a1=" .. tostring(a1) .. " a2=" .. tostring(a2))

    local killerName
    if a1 and UnitExists(a1) then
        killerName = UnitName(a1)
    else
        killerName = a1
    end
    local victimName = a2

    DLog("PARTY_KILL: killer=" .. tostring(killerName) .. " victim=" .. tostring(victimName))

    local victimKey = victimName or "unknown"
    local fakeGUID = "PARTYKILL-" .. victimKey

    if recentKills[fakeGUID] then
        DLog("PARTY_KILL SKIP: dedup")
        return
    end

    local alreadyRecorded = false
    if LastHitDB.history then
        for i = 1, math.min(#LastHitDB.history, 5) do
            local entry = LastHitDB.history[i]
            if entry.victim == StripRealmName(victimKey) then
                alreadyRecorded = true
                break
            end
        end
    end

    if alreadyRecorded then
        DLog("PARTY_KILL SKIP: already in history for " .. victimKey)
        return
    end

    OnKillingBlow(killerName or UnitName("player"), fakeGUID, victimName or "Unknown", nil, nil)
end

-- Error handler that prints to chat so errors are never hidden
local function ErrorHandler(err)
    local msg = tostring(err)
    DLog("ERROR: " .. msg)
    if LastHit and LastHit.Print then
        LastHit.Print("|cffff0000[Error]|r " .. msg)
    end
end

-- Create frame and register events
local cleuFrame = CreateFrame("Frame")

local ok1 = pcall(function() cleuFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED") end)
LastHit.cleuUnfilteredRegistered = ok1
if ok1 then
    LastHit.cleuLegacyRegistered = false
    DLog("Core.lua: RegisterEvent COMBAT_LOG_EVENT_UNFILTERED = true")
    DLog("Core.lua: using COMBAT_LOG_EVENT_UNFILTERED (legacy event disabled)")
else
    local ok2 = pcall(function() cleuFrame:RegisterEvent("COMBAT_LOG_EVENT") end)
    LastHit.cleuLegacyRegistered = ok2
    DLog("Core.lua: RegisterEvent COMBAT_LOG_EVENT_UNFILTERED = false")
    DLog("Core.lua: RegisterEvent COMBAT_LOG_EVENT = " .. tostring(ok2))
end

pcall(function() cleuFrame:RegisterEvent("PARTY_KILL") end)

-- NOTE: No ... used inside closures (Lua 5.1 forbids varargs in nested functions)
cleuFrame:SetScript("OnEvent", function(self, event, a1, a2)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" or event == "COMBAT_LOG_EVENT" then
        xpcall(HandleCombatLog, ErrorHandler)
    elseif event == "PARTY_KILL" then
        xpcall(function() HandlePartyKill(a1, a2) end, ErrorHandler)
    end
end)

DLog("Core.lua: OnEvent handler set")

-- Periodic cleanup of recentKills buffer
local CLEANUP_INTERVAL = 30
local KILL_EXPIRY = 2

local function CleanupRecentKills()
    local now = GetTime()
    for guid, t in pairs(recentKills) do
        if now - t > KILL_EXPIRY then
            recentKills[guid] = nil
        end
    end
    -- Purge stale target damage tracking (older than 60s)
    for guid, t in pairs(targetDamageTime) do
        if now - t > 60 then
            targetDamage[guid] = nil
            targetDamageTime[guid] = nil
        end
    end
end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(CLEANUP_INTERVAL, CleanupRecentKills)
    DLog("Core.lua: cleanup via C_Timer")
else
    local elapsed = 0
    cleuFrame:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed >= CLEANUP_INTERVAL then
            elapsed = 0
            CleanupRecentKills()
        end
    end)
    DLog("Core.lua: cleanup via OnUpdate fallback")
end

-- Mark Core.lua as fully loaded
LastHit.coreLoaded = true
DLog("Core.lua: fully loaded OK")
