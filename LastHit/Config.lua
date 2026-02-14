-- Config.lua : Namespace, defaults, ADDON_LOADED, slash commands, helpers

LastHit = {}
LastHit.debugLog = {}
LastHit.DEBUG_LOG_MAX = 500

local ADDON_NAME = "LastHit"

local defaults = {
    enabled = true,
    debug = false,
    minimapIcon = {
        hide = false,
        minimapPos = 220,
    },
    stats = {},
    history = {},
    historyMax = 200,
    streakVisual = true,

    -- Sounds
    soundEnabled = true,
    soundPrecision = true,
    soundStreak = true,

    -- Visuals (split from streakVisual)
    visualPrecision = true,
    visualStreak = true,

    -- Thresholds
    precisionThreshold = 10,
    ksThreshold = 0.35,

    -- Streak timers (indexed by kills count, index 1 = first blood has no timer)
    streakTimers = { 0, 30, 40, 50, 60, 70, 80, 90 },
}

-- Deep merge: copies missing keys from src into dst
local function MergeDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then
                dst[k] = {}
                MergeDefaults(dst[k], v)
            else
                dst[k] = v
            end
        elseif type(v) == "table" and type(dst[k]) == "table" then
            MergeDefaults(dst[k], v)
        end
    end
end

-- Helpers
function LastHit.GetGroupType()
    if IsInRaid() then
        return "raid"
    elseif IsInGroup() then
        return "party"
    end
    return nil
end

function LastHit.GetChatChannel()
    if IsInRaid() then
        return "RAID"
    elseif IsInGroup() then
        return "PARTY"
    end
    return nil
end

function LastHit.IsGroupLeader()
    return UnitIsGroupLeader("player") or (not IsInGroup())
end

function LastHit.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ccff[LastHit]|r " .. msg)
end

-- Debug logging: always appends to debugLog buffer, also prints to chat if debug mode on
-- NOTE: does NOT call RefreshUI to avoid performance issues during CLEU spam
function LastHit.DebugLog(msg)
    local ts = date("%H:%M:%S")
    local line = ts .. " " .. msg
    table.insert(LastHit.debugLog, line)
    while #LastHit.debugLog > LastHit.DEBUG_LOG_MAX do
        table.remove(LastHit.debugLog, 1)
    end
    if LastHitDB and LastHitDB.debug then
        LastHit.Print("|cffaaaaaa[Debug]|r " .. msg)
    end
end

-- ADDON_LOADED
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, addon)
    if addon ~= ADDON_NAME then return end
    self:UnregisterEvent("ADDON_LOADED")

    if not LastHitDB then
        LastHitDB = {}
    end
    MergeDefaults(LastHitDB, defaults)

    -- Trim history if over max
    while #LastHitDB.history > LastHitDB.historyMax do
        table.remove(LastHitDB.history, #LastHitDB.history)
    end

    C_ChatInfo.RegisterAddonMessagePrefix("LastHit")

    -- Initialize subsystems
    if LastHit.InitChat then
        LastHit.InitChat()
    end
    if LastHit.InitMinimap then
        LastHit.InitMinimap()
    end

    LastHit.DebugLog("ADDON_LOADED fired, LastHitDB initialized")
    LastHit.Print("Loaded. Type /lh help for commands.")
end)

-- Test command helper
local function RunTest()
    local playerName = UnitName("player") or "TestPlayer"
    local groupType = LastHit.GetGroupType()
    local channel = LastHit.GetChatChannel()

    LastHit.DebugLog("TEST: player=" .. playerName .. ", groupType=" .. tostring(groupType) .. ", channel=" .. tostring(channel))
    LastHit.DebugLog("TEST: enabled=" .. tostring(LastHitDB.enabled) .. ", IsGroupLeader=" .. tostring(LastHit.IsGroupLeader()))

    -- Record fake kill in stats/history
    local fakeVictim = "TestEnemy"
    local fakeSpell = "Fireball"
    local fakeDmg = 1234

    if not LastHitDB.stats[playerName] then
        LastHitDB.stats[playerName] = { kills = 0, lastVictim = "" }
    end
    LastHitDB.stats[playerName].kills = LastHitDB.stats[playerName].kills + 1
    LastHitDB.stats[playerName].lastVictim = fakeVictim

    table.insert(LastHitDB.history, 1, {
        time = date("%H:%M:%S"),
        killer = playerName,
        victim = fakeVictim,
        spell = fakeSpell,
        damage = fakeDmg,
    })

    LastHit.Print("Test kill recorded: " .. playerName .. " -> " .. fakeVictim)

    if LastHit.RefreshUI then LastHit.RefreshUI() end

    -- Try to send to group chat
    if channel then
        local msg = "[LastHit] " .. playerName .. " a tu\195\169 " .. fakeVictim .. " (sort: " .. fakeSpell .. ", " .. fakeDmg .. " dmg) [TEST]"
        SendChatMessage(msg, channel)
        LastHit.DebugLog("TEST: Message sent to " .. channel)
    else
        LastHit.Print("Not in a group, cannot send to chat. Kill recorded locally.")
        LastHit.DebugLog("TEST: No group, skipped chat send")
    end
end

-- Slash commands
SLASH_LASTHIT1 = "/lasthit"
SLASH_LASTHIT2 = "/lh"
SlashCmdList["LASTHIT"] = function(msg)
    local cmd, args = strsplit(" ", strtrim(msg), 2)
    cmd = (cmd or ""):lower()
    args = args and strtrim(args) or ""

    if cmd == "on" then
        LastHitDB.enabled = true
        LastHit.Print("Enabled.")
        if LastHit.UpdateMinimapIcon then LastHit.UpdateMinimapIcon() end
        if LastHit.UpdateStatusDot then LastHit.UpdateStatusDot() end

    elseif cmd == "off" then
        LastHitDB.enabled = false
        LastHit.Print("Disabled.")
        if LastHit.UpdateMinimapIcon then LastHit.UpdateMinimapIcon() end
        if LastHit.UpdateStatusDot then LastHit.UpdateStatusDot() end

    elseif cmd == "" or cmd == "toggle" then
        LastHitDB.enabled = not LastHitDB.enabled
        if LastHitDB.enabled then
            LastHit.Print("Enabled.")
        else
            LastHit.Print("Disabled.")
        end
        if LastHit.UpdateMinimapIcon then LastHit.UpdateMinimapIcon() end
        if LastHit.UpdateStatusDot then LastHit.UpdateStatusDot() end

    elseif cmd == "reset" then
        wipe(LastHitDB.stats)
        wipe(LastHitDB.history)
        wipe(LastHit.debugLog)
        if LastHit.ResetStreaks then LastHit.ResetStreaks() end
        LastHit.Print("Stats, history and debug log cleared.")
        if LastHit.RefreshUI then LastHit.RefreshUI() end

    elseif cmd == "show" then
        if LastHit.ShowUI then LastHit.ShowUI() end

    elseif cmd == "hide" then
        if LastHit.HideUI then LastHit.HideUI() end

    elseif cmd == "minimap" then
        LastHitDB.minimapIcon.hide = not LastHitDB.minimapIcon.hide
        if LastHit.UpdateMinimapVisibility then LastHit.UpdateMinimapVisibility() end
        if LastHitDB.minimapIcon.hide then
            LastHit.Print("Minimap button hidden. Type /lh minimap to show.")
        else
            LastHit.Print("Minimap button shown.")
        end

    elseif cmd == "debug" then
        LastHitDB.debug = not LastHitDB.debug
        if LastHitDB.debug then
            LastHit.Print("Debug mode ON - events printed to chat + Debug tab.")
        else
            LastHit.Print("Debug mode OFF - events still logged to Debug tab.")
        end

    elseif cmd == "test" then
        RunTest()

    elseif cmd == "testsound" then
        LastHit.Print("Test son PRECISE (overkill < 10) :")
        if LastHit.PlayPrecisionSound then
            LastHit.PlayPrecisionSound(3)
        else
            LastHit.Print("|cffff0000PlayPrecisionSound not found - Core.lua loaded?|r")
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(2, function()
                LastHit.Print("Test son PERFECT (overkill = 0) :")
                if LastHit.PlayPrecisionSound then
                    LastHit.PlayPrecisionSound(0)
                end
            end)
        end

    elseif cmd == "teststreak" then
        if args and args ~= "" then
            if LastHit.TestStreakSound then
                LastHit.TestStreakSound(args)
            end
        else
            if LastHit.TestStreakSounds then
                LastHit.TestStreakSounds()
            else
                LastHit.Print("|cffff0000Streaks.lua not loaded|r")
            end
        end

    elseif cmd == "visual" then
        LastHitDB.streakVisual = not LastHitDB.streakVisual
        if LastHitDB.streakVisual then
            LastHit.Print("Notifications visuelles de streaks : ON")
        else
            LastHit.Print("Notifications visuelles de streaks : OFF")
        end

    elseif cmd == "config" then
        if LastHit.ShowUI then LastHit.ShowUI() end
        if LastHit.ToggleConfigPanel then LastHit.ToggleConfigPanel() end

    elseif cmd == "status" then
        LastHit.Print("=== Status ===")
        LastHit.Print("  Enabled: " .. tostring(LastHitDB.enabled))
        LastHit.Print("  Debug: " .. tostring(LastHitDB.debug))
        LastHit.Print("  Core.lua loaded: " .. tostring(LastHit.coreLoaded == true))
        LastHit.Print("  CLEU events received: " .. tostring(LastHit.cleuEventCount or 0))
        LastHit.Print("  CLEU_UNFILTERED registered: " .. tostring(LastHit.cleuUnfilteredRegistered == true))
        LastHit.Print("  CLEU (legacy) registered: " .. tostring(LastHit.cleuLegacyRegistered == true))
        LastHit.Print("  Group type: " .. tostring(LastHit.GetGroupType()))
        LastHit.Print("  Chat channel: " .. tostring(LastHit.GetChatChannel()))
        LastHit.Print("  Is leader: " .. tostring(LastHit.IsGroupLeader()))
        LastHit.Print("  Debug log entries: " .. tostring(#LastHit.debugLog))
        LastHit.Print("  CombatLogGetCurrentEventInfo exists: " .. tostring(type(CombatLogGetCurrentEventInfo) == "function"))
        LastHit.Print("  Interface version: " .. tostring(select(4, GetBuildInfo())))

    elseif cmd == "help" then
        LastHit.Print("Commands:")
        LastHit.Print("  /lh - Toggle on/off")
        LastHit.Print("  /lh on - Enable")
        LastHit.Print("  /lh off - Disable")
        LastHit.Print("  /lh show - Show UI")
        LastHit.Print("  /lh hide - Hide UI")
        LastHit.Print("  /lh reset - Clear stats, history & debug log")
        LastHit.Print("  /lh minimap - Toggle minimap button")
        LastHit.Print("  /lh debug - Toggle debug mode")
        LastHit.Print("  /lh test - Simulate a test kill")
        LastHit.Print("  /lh testsound - Test precision kill sounds")
        LastHit.Print("  /lh teststreak - Test all streak sounds")
        LastHit.Print("  /lh teststreak <name> - Test one sound (ex: double_kill)")
        LastHit.Print("  /lh visual - Toggle visual streak alerts")
        LastHit.Print("  /lh config - Open configuration panel")
        LastHit.Print("  /lh status - Show diagnostic info")
        LastHit.Print("  /lh help - Show this help")
    else
        LastHit.Print("Unknown command. Type /lh help for commands.")
    end
end
