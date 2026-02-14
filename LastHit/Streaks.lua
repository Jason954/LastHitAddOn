-- Streaks.lua : Kill streak tracking per player with escalating sounds + visual alerts

local SOUND_PATH = "Interface\\AddOns\\LastHit\\Sounds\\"

-- Streak definitions: { minKills, soundFile, label, timer (seconds since last kill) }
local STREAKS = {
    { kills = 1, sound = "first_blood",         label = "FIRST BLOOD",    timer = 0 },  -- special: first kill of session
    { kills = 2, sound = "double_kill",          label = "DOUBLE KILL",    timer = 30 },
    { kills = 3, sound = "triple_kill",          label = "TRIPLE KILL",    timer = 40 },
    { kills = 4, sound = "killing_spree",        label = "KILLING SPREE",  timer = 50 },
    { kills = 5, sound = "dominating",           label = "DOMINATING",     timer = 60 },
    { kills = 6, sound = "rampage",              label = "RAMPAGE",        timer = 70 },
    { kills = 7, sound = "momomomonster_kill",   label = "MONSTER KILL",   timer = 80 },
    { kills = 8, sound = "holly_sh",             label = "HOLY SHIT",      timer = 90 },
}

-- Per-player streak state: playerStreaks[name] = { count, lastKillTime }
local playerStreaks = {}

-- Has first blood been triggered this session?
local firstBloodTriggered = false

-- Play a streak sound file
local function PlayStreakSound(soundFile)
    if LastHitDB and (LastHitDB.soundEnabled == false or LastHitDB.soundStreak == false) then return end
    local path = SOUND_PATH .. soundFile .. ".ogg"
    PlaySoundFile(path, "Master")
end

-- Show visual alert (RaidWarning-style centered text)
local function ShowVisualAlert(text, r, g, b)
    if LastHitDB and LastHitDB.visualStreak == false then return end
    -- Fallback: also respect legacy streakVisual if visualStreak is absent
    if LastHitDB and LastHitDB.visualStreak == nil and LastHitDB.streakVisual == false then return end

    -- Use RaidWarningFrame if available, otherwise RaidBossEmoteFrame
    if RaidNotice_AddMessage then
        RaidNotice_AddMessage(RaidWarningFrame, text, { r = r or 1, g = g or 0.8, b = b or 0.2 })
    elseif RaidWarningFrame and RaidWarningFrame.AddMessage then
        RaidWarningFrame:AddMessage(text, r or 1, g or 0.8, b or 0.2, 53, 2)
    end
end

-- Get the configured timer for a streak tier index
local function GetStreakTimer(streakIndex)
    if LastHitDB and LastHitDB.streakTimers and LastHitDB.streakTimers[streakIndex] then
        return LastHitDB.streakTimers[streakIndex]
    end
    return STREAKS[streakIndex] and STREAKS[streakIndex].timer or 30
end

-- Get the streak tier for a given kill count
local function GetStreakTier(count)
    -- Return the highest matching tier
    for i = #STREAKS, 1, -1 do
        if count >= STREAKS[i].kills and STREAKS[i].kills >= 2 then
            return STREAKS[i], i
        end
    end
    return nil, nil
end

-- Check if time since last kill is within the streak window
local function IsWithinStreakWindow(count, lastKillTime)
    if not lastKillTime then return false end
    local elapsed = GetTime() - lastKillTime
    -- Find the timer for this kill count
    for i = #STREAKS, 1, -1 do
        if count >= STREAKS[i].kills and STREAKS[i].kills >= 2 then
            return elapsed <= GetStreakTimer(i)
        end
    end
    -- For double kill (count == 2), use configured timer or 30s
    return elapsed <= GetStreakTimer(2)
end

-- Called when any group member gets a kill
function LastHit.OnStreakKill(killerName)
    if not LastHitDB or not LastHitDB.enabled then return end

    -- First Blood check (first kill of the session, group-wide)
    if not firstBloodTriggered then
        firstBloodTriggered = true
        PlayStreakSound("first_blood")
        ShowVisualAlert("FIRST BLOOD - " .. killerName, 1, 0.2, 0.2)
        if LastHit.DebugLog then
            LastHit.DebugLog("STREAK: FIRST BLOOD by " .. killerName)
        end
        -- Initialize this player's streak
        playerStreaks[killerName] = { count = 1, lastKillTime = GetTime() }
        return
    end

    -- Per-player streak tracking
    local streak = playerStreaks[killerName]
    if not streak then
        playerStreaks[killerName] = { count = 1, lastKillTime = GetTime() }
        return
    end

    -- Check if within streak window
    if IsWithinStreakWindow(streak.count + 1, streak.lastKillTime) then
        streak.count = streak.count + 1
        streak.lastKillTime = GetTime()

        local tier = GetStreakTier(streak.count)
        if tier then
            PlayStreakSound(tier.sound)
            ShowVisualAlert(tier.label .. " - " .. killerName, 1, 0.8, 0.2)
            if LastHit.DebugLog then
                LastHit.DebugLog("STREAK: " .. tier.label .. " by " .. killerName .. " (" .. streak.count .. " kills)")
            end
        end
    else
        -- Streak expired, reset to 1
        streak.count = 1
        streak.lastKillTime = GetTime()
    end
end

-- Test command: play all streak sounds in sequence
function LastHit.TestStreakSounds()
    LastHit.Print("Test des sons de streaks...")
    local delay = 0
    for i, s in ipairs(STREAKS) do
        if C_Timer and C_Timer.After then
            C_Timer.After(delay, function()
                LastHit.Print("  " .. s.label)
                PlayStreakSound(s.sound)
                ShowVisualAlert(s.label .. " - Test", 1, 0.8, 0.2)
            end)
        end
        delay = delay + 2.5
    end
end

-- Test a specific streak sound by name
function LastHit.TestStreakSound(name)
    for _, s in ipairs(STREAKS) do
        if s.sound == name or s.label:lower() == name:lower() then
            PlayStreakSound(s.sound)
            ShowVisualAlert(s.label .. " - Test", 1, 0.8, 0.2)
            LastHit.Print("Son: " .. s.label)
            return
        end
    end
    LastHit.Print("Son inconnu: " .. tostring(name))
    LastHit.Print("Disponibles: first_blood, double_kill, triple_kill, killing_spree, dominating, rampage, momomomonster_kill, holly_sh")
end

-- Reset streaks (on session reset or /lh reset)
function LastHit.ResetStreaks()
    wipe(playerStreaks)
    firstBloodTriggered = false
end
