-- Chat.lua : Message formatting, SendChatMessage, anti-doublon via SendAddonMessage

local pendingKills = {} -- destGUID -> timer handle or true

local function FormatKillMessage(killerName, destName, spellName, damage)
    -- [LastHit] PlayerName a tu\195\169 EnemyName (sort: SpellName, 1234 dmg)
    if not spellName and not damage then
        return "[LastHit] " .. killerName .. " a tu\195\169 " .. destName
    elseif spellName == "Melee" then
        if damage then
            return "[LastHit] " .. killerName .. " a tu\195\169 " .. destName .. " (Melee, " .. damage .. " dmg)"
        else
            return "[LastHit] " .. killerName .. " a tu\195\169 " .. destName .. " (Melee)"
        end
    else
        if damage then
            return "[LastHit] " .. killerName .. " a tu\195\169 " .. destName .. " (sort: " .. spellName .. ", " .. damage .. " dmg)"
        else
            return "[LastHit] " .. killerName .. " a tu\195\169 " .. destName .. " (sort: " .. spellName .. ")"
        end
    end
end

local function SendKillToChat(killerName, destName, spellName, damage)
    local channel = LastHit.GetChatChannel()
    if not channel then return end

    local msg = FormatKillMessage(killerName, destName, spellName, damage)
    SendChatMessage(msg, channel)
end

local function BroadcastKillSent(destGUID)
    local channel = LastHit.GetChatChannel()
    if not channel then return end

    local addonChannel = (channel == "RAID") and "RAID" or "PARTY"
    C_ChatInfo.SendAddonMessage("LastHit", "KILL_SENT:" .. destGUID, addonChannel)
end

function LastHit.AnnounceKill(killerName, destGUID, destName, spellName, damage)
    local channel = LastHit.GetChatChannel()
    if not channel then return end

    if LastHit.IsGroupLeader() then
        -- Leader sends immediately
        SendKillToChat(killerName, destName, spellName, damage)
        BroadcastKillSent(destGUID)
    else
        -- Non-leader: wait 0.3s for leader's broadcast
        pendingKills[destGUID] = {
            killer = killerName,
            dest = destName,
            spell = spellName,
            damage = damage,
        }

        if C_Timer and C_Timer.After then
            C_Timer.After(0.3, function()
                local data = pendingKills[destGUID]
                if data then
                    pendingKills[destGUID] = nil
                    SendKillToChat(data.killer, data.dest, data.spell, data.damage)
                end
            end)
        else
            -- Fallback: send immediately if no C_Timer
            pendingKills[destGUID] = nil
            SendKillToChat(killerName, destName, spellName, damage)
        end
    end
end

-- Broadcast kill data to other addon instances in the group
function LastHit.BroadcastKillData(destGUID, killerName, destName, spellName, damage, overkill)
    local channel = LastHit.GetChatChannel()
    if not channel then return end

    local addonChannel = (channel == "RAID") and "RAID" or "PARTY"
    -- Format: KILL_DATA:destGUID:killer:victim:spell:damage:overkill
    local payload = table.concat({
        "KILL_DATA",
        destGUID or "",
        killerName or "",
        destName or "",
        spellName or "",
        tostring(damage or 0),
        tostring(overkill or -1),
    }, ":")
    C_ChatInfo.SendAddonMessage("LastHit", payload, addonChannel)
end

-- CONFIG_SYNC serialization
local CONFIG_KEYS_SHORT = {
    { short = "sE", key = "soundEnabled",       type = "bool" },
    { short = "sP", key = "soundPrecision",      type = "bool" },
    { short = "sS", key = "soundStreak",         type = "bool" },
    { short = "vP", key = "visualPrecision",     type = "bool" },
    { short = "vS", key = "visualStreak",        type = "bool" },
    { short = "pT", key = "precisionThreshold",  type = "int" },
    { short = "kT", key = "ksThreshold",         type = "pct" },  -- stored as int (x100)
}

local TIMER_KEYS_SHORT = { "tD", "tT", "tS", "tO", "tR", "tM", "tH" }

local function SerializeConfig(db)
    local parts = {}
    for _, def in ipairs(CONFIG_KEYS_SHORT) do
        local val = db[def.key]
        if def.type == "bool" then
            table.insert(parts, def.short .. "=" .. (val and "1" or "0"))
        elseif def.type == "int" then
            table.insert(parts, def.short .. "=" .. tostring(val or 0))
        elseif def.type == "pct" then
            table.insert(parts, def.short .. "=" .. tostring(math.floor((val or 0) * 100 + 0.5)))
        end
    end
    local timers = db.streakTimers or {}
    for i, shortKey in ipairs(TIMER_KEYS_SHORT) do
        local timerIndex = i + 1 -- index 2-8
        table.insert(parts, shortKey .. "=" .. tostring(timers[timerIndex] or 0))
    end
    return table.concat(parts, ":")
end

local function DeserializeConfig(payload)
    local config = {}
    local timers = {}
    for pair in payload:gmatch("[^:]+") do
        local k, v = strsplit("=", pair, 2)
        if k and v then
            -- Check standard keys
            for _, def in ipairs(CONFIG_KEYS_SHORT) do
                if k == def.short then
                    if def.type == "bool" then
                        config[def.key] = (v == "1")
                    elseif def.type == "int" then
                        config[def.key] = tonumber(v) or 0
                    elseif def.type == "pct" then
                        config[def.key] = (tonumber(v) or 0) / 100
                    end
                end
            end
            -- Check timer keys
            for i, shortKey in ipairs(TIMER_KEYS_SHORT) do
                if k == shortKey then
                    local timerIndex = i + 1
                    timers[timerIndex] = tonumber(v) or 0
                end
            end
        end
    end
    if next(timers) then
        config.streakTimers = timers
    end
    return config
end

local function ApplyRemoteConfig(config)
    local db = LastHitDB
    if not db then return end
    for key, val in pairs(config) do
        if key == "streakTimers" then
            if not db.streakTimers then db.streakTimers = {} end
            for i, v in pairs(val) do
                db.streakTimers[i] = v
            end
        else
            db[key] = val
        end
    end
    if LastHit.RefreshConfigPanel then
        LastHit.RefreshConfigPanel()
    end
end

function LastHit.BroadcastConfig()
    if not LastHit.IsGroupLeader() then return end
    local channel = LastHit.GetChatChannel()
    if not channel then return end
    local addonChannel = (channel == "RAID") and "RAID" or "PARTY"
    local payload = SerializeConfig(LastHitDB)
    C_ChatInfo.SendAddonMessage("LastHit", "CONFIG_SYNC:" .. payload, addonChannel)
end

-- Addon message listener for anti-doublon + remote kill sync + config sync
function LastHit.InitChat()
    local lastGroupSize = GetNumGroupMembers()

    local chatFrame = CreateFrame("Frame")
    chatFrame:RegisterEvent("CHAT_MSG_ADDON")
    chatFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    chatFrame:SetScript("OnEvent", function(self, event, prefix, message, channel, sender)
        if event == "GROUP_ROSTER_UPDATE" then
            -- Only re-broadcast config when a new member joins (size increased)
            local currentSize = GetNumGroupMembers()
            if currentSize > lastGroupSize then
                if LastHit.IsGroupLeader() and LastHitDB then
                    if C_Timer and C_Timer.After then
                        C_Timer.After(1, function()
                            if LastHit.IsGroupLeader() then
                                LastHit.BroadcastConfig()
                            end
                        end)
                    end
                end
            end
            lastGroupSize = currentSize
            return
        end

        if prefix ~= "LastHit" then return end

        -- Ignore our own messages
        local myName = UnitName("player")
        local senderShort
        if sender then
            senderShort = strsplit("-", sender)
            if senderShort == myName then return end
        end

        local cmd, rest = strsplit(":", message, 2)

        if cmd == "KILL_SENT" and rest then
            -- Another player (leader) already announced this kill, cancel ours
            if pendingKills[rest] then
                pendingKills[rest] = nil
            end
        elseif cmd == "KILL_DATA" and rest then
            -- Remote kill sync: parse payload
            local destGUID, killerName, destName, spellName, dmgStr, okStr = strsplit(":", rest, 6)
            local damage = tonumber(dmgStr)
            local overkill = tonumber(okStr)
            if overkill == -1 then overkill = nil end
            if destGUID and killerName and destName and LastHit.OnRemoteKill then
                LastHit.OnRemoteKill(destGUID, killerName, destName, spellName, damage, overkill)
            end
        elseif cmd == "CONFIG_SYNC" and rest then
            -- Ignore if we are the leader (our own broadcast)
            if LastHit.IsGroupLeader() then return end
            local config = DeserializeConfig(rest)
            if config and next(config) then
                ApplyRemoteConfig(config)
                LastHit.Print("Config synchronis\195\169e depuis le leader (" .. (senderShort or "?") .. ")")
            end
        end
    end)
end
