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

-- Addon message listener for anti-doublon + remote kill sync
function LastHit.InitChat()
    local chatFrame = CreateFrame("Frame")
    chatFrame:RegisterEvent("CHAT_MSG_ADDON")
    chatFrame:SetScript("OnEvent", function(self, event, prefix, message, channel, sender)
        if prefix ~= "LastHit" then return end

        -- Ignore our own messages
        local myName = UnitName("player")
        if sender then
            local senderShort = strsplit("-", sender)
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
        end
    end)
end
