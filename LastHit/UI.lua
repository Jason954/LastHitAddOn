-- UI.lua : Details!-style UI with bars for Classement, clean Historique, Debug tab

-- Confirmation popup for reset
StaticPopupDialogs["LASTHIT_CONFIRM_RESET"] = {
    text = "Effacer toutes les stats et l'historique LastHit ?",
    button1 = "Oui",
    button2 = "Non",
    OnAccept = function()
        if LastHitDB then
            wipe(LastHitDB.stats)
            wipe(LastHitDB.history)
        end
        if LastHit and LastHit.ResetStreaks then LastHit.ResetStreaks() end
        if LastHit and LastHit.Print then
            LastHit.Print("Stats et historique effac\195\169s.")
        end
        if LastHit and LastHit.RefreshUI then
            LastHit.RefreshUI()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

local mainFrame
local currentTab = "classement"
local BAR_HEIGHT = 18
local BAR_SPACING = 1
local HEADER_HEIGHT = 26

-- Colors
local COLOR_BG = { 0.08, 0.08, 0.08, 0.92 }
local COLOR_TITLE_BG = { 0.15, 0.15, 0.15, 1 }
local COLOR_HEADER_BG = { 0.12, 0.12, 0.12, 1 }
local COLOR_TAB_ACTIVE = { 0.9, 0.8, 0.2 }
local COLOR_TAB_INACTIVE = { 0.5, 0.5, 0.5 }
local COLOR_BAR_DEFAULT = { 0.8, 0.5, 0.2, 0.85 }
local COLOR_BAR_BG = { 0.18, 0.18, 0.18, 0.7 }
local COLOR_ROW_ALT = { 1, 1, 1, 0.03 }
local COLOR_BORDER = { 0.3, 0.3, 0.3, 0.8 }

-- Transparency / focus settings
local ALPHA_REST = 0.4
local ALPHA_ACTIVE = 1.0
local FADE_DURATION = 0.15
local function GetKSThreshold()
    return (LastHitDB and LastHitDB.ksThreshold) or 0.35
end

-- Class color lookup
local CLASS_COLORS = RAID_CLASS_COLORS or {}

local function Tex(frame, layer, r, g, b, a)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture("Interface\\Buttons\\WHITE8x8")
    t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
    return t
end

local function AddBorder(frame, thickness, r, g, b, a)
    thickness = thickness or 1
    r, g, b, a = r or COLOR_BORDER[1], g or COLOR_BORDER[2], b or COLOR_BORDER[3], a or COLOR_BORDER[4]
    local top = Tex(frame, "BORDER", r, g, b, a)
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)
    top:SetHeight(thickness)
    local bot = Tex(frame, "BORDER", r, g, b, a)
    bot:SetPoint("BOTTOMLEFT", 0, 0)
    bot:SetPoint("BOTTOMRIGHT", 0, 0)
    bot:SetHeight(thickness)
    local left = Tex(frame, "BORDER", r, g, b, a)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(thickness)
    local right = Tex(frame, "BORDER", r, g, b, a)
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
    right:SetWidth(thickness)
end

local function GetClassColor(name)
    -- Try to get class from group roster
    if IsInGroup() then
        local unit
        for i = 1, GetNumGroupMembers() do
            local rosterName, _, _, _, _, className = GetRaidRosterInfo(i)
            if rosterName and rosterName == name and className then
                local cc = CLASS_COLORS[className]
                if cc then return cc.r, cc.g, cc.b end
            end
        end
    end
    -- Self
    local playerName = UnitName("player")
    if name == playerName then
        local _, className = UnitClass("player")
        if className then
            local cc = CLASS_COLORS[className]
            if cc then return cc.r, cc.g, cc.b end
        end
    end
    return COLOR_BAR_DEFAULT[1], COLOR_BAR_DEFAULT[2], COLOR_BAR_DEFAULT[3]
end

-- Reusable bar pool per content frame
local barPools = {}

local function GetBarPool(content)
    if not barPools[content] then
        barPools[content] = { bars = {}, used = 0 }
    end
    return barPools[content]
end

local function ResetBarPool(content)
    local pool = GetBarPool(content)
    for i = 1, pool.used do
        pool.bars[i]:Hide()
    end
    pool.used = 0
end

local function AcquireBar(content, index)
    local pool = GetBarPool(content)
    pool.used = pool.used + 1
    local idx = pool.used
    if not pool.bars[idx] then
        local bar = CreateFrame("Frame", nil, content)
        bar:SetHeight(BAR_HEIGHT)

        -- Background
        local bg = Tex(bar, "BACKGROUND", COLOR_BAR_BG[1], COLOR_BAR_BG[2], COLOR_BAR_BG[3], COLOR_BAR_BG[4])
        bg:SetAllPoints()
        bar.bg = bg

        -- Fill bar (status bar simulation)
        local fill = Tex(bar, "ARTWORK", 1, 1, 1, 0.85)
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMLEFT", 1, 1)
        fill:SetWidth(1)
        bar.fill = fill

        -- Rank text
        local rank = bar:CreateFontString(nil, "OVERLAY")
        rank:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        rank:SetPoint("LEFT", 4, 0)
        rank:SetWidth(20)
        rank:SetJustifyH("LEFT")
        bar.rank = rank

        -- Name text
        local nameText = bar:CreateFontString(nil, "OVERLAY")
        nameText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        nameText:SetPoint("LEFT", 24, 0)
        nameText:SetJustifyH("LEFT")
        bar.nameText = nameText

        -- Right text (kills or info)
        local rightText = bar:CreateFontString(nil, "OVERLAY")
        rightText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        rightText:SetPoint("RIGHT", -4, 0)
        rightText:SetJustifyH("RIGHT")
        bar.rightText = rightText

        -- Sub text (last victim)
        local subText = bar:CreateFontString(nil, "OVERLAY")
        subText:SetFont(STANDARD_TEXT_FONT, 9, "")
        subText:SetPoint("RIGHT", -50, 0)
        subText:SetJustifyH("RIGHT")
        subText:SetTextColor(0.6, 0.6, 0.6)
        bar.subText = subText

        pool.bars[idx] = bar
    end
    local bar = pool.bars[idx]
    bar:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((index - 1) * (BAR_HEIGHT + BAR_SPACING)))
    bar:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    bar:Show()
    return bar
end

-- Text row pool for historique/debug
local textPools = {}

local function GetTextPool(content)
    if not textPools[content] then
        textPools[content] = { rows = {}, used = 0 }
    end
    return textPools[content]
end

local function ResetTextPool(content)
    local pool = GetTextPool(content)
    for i = 1, pool.used do
        pool.rows[i]:Hide()
    end
    pool.used = 0
end

local function AcquireTextRow(content, index, height)
    local pool = GetTextPool(content)
    pool.used = pool.used + 1
    local idx = pool.used
    height = height or BAR_HEIGHT
    if not pool.rows[idx] then
        local row = CreateFrame("Frame", nil, content)
        row:SetHeight(height)

        local bg = Tex(row, "BACKGROUND", 1, 1, 1, 0)
        bg:SetAllPoints()
        row.bg = bg

        row.cols = {}
        pool.rows[idx] = row
    end
    local row = pool.rows[idx]
    row:SetHeight(height)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((index - 1) * (height + BAR_SPACING)))
    row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
    -- Alternating background
    if index % 2 == 0 then
        row.bg:SetVertexColor(1, 1, 1, 0.03)
    else
        row.bg:SetVertexColor(0, 0, 0, 0)
    end
    -- Hide old fontstrings
    for _, fs in ipairs(row.cols) do fs:SetText("") end
    row:Show()
    return row
end

local function GetOrCreateCol(row, colIndex)
    if not row.cols[colIndex] then
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, 10, "")
        row.cols[colIndex] = fs
    end
    return row.cols[colIndex]
end

-- Tab button factory
local function CreateTabButton(parent, text, x)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(100, HEADER_HEIGHT)
    btn:SetPoint("BOTTOMLEFT", parent.titleBar, "BOTTOMLEFT", x, -HEADER_HEIGHT)

    local label = btn:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    label:SetPoint("CENTER", 0, 0)
    label:SetText(text)
    btn.label = label

    local highlight = Tex(btn, "BACKGROUND", 1, 1, 1, 0)
    highlight:SetAllPoints()
    btn.highlightBg = highlight

    btn:SetScript("OnEnter", function(self)
        if not self.isActive then
            self.highlightBg:SetVertexColor(1, 1, 1, 0.05)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not self.isActive then
            self.highlightBg:SetVertexColor(0, 0, 0, 0)
        end
    end)

    return btn
end

local function SetTabActive(btn, active)
    btn.isActive = active
    if active then
        btn.label:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
        btn.highlightBg:SetVertexColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.1)
    else
        btn.label:SetTextColor(COLOR_TAB_INACTIVE[1], COLOR_TAB_INACTIVE[2], COLOR_TAB_INACTIVE[3])
        btn.highlightBg:SetVertexColor(0, 0, 0, 0)
    end
end

---------------------------------------------------------------------------
-- Main frame
---------------------------------------------------------------------------
local MIN_WIDTH, MIN_HEIGHT = 280, 220
local MAX_WIDTH, MAX_HEIGHT = 800, 700
local DEFAULT_WIDTH, DEFAULT_HEIGHT = 320, 380

local function CreateMainFrame()
    local f = CreateFrame("Frame", "LastHitMainFrame", UIParent)

    -- Restore saved size or use defaults
    local savedW = LastHitDB and LastHitDB.uiWidth or DEFAULT_WIDTH
    local savedH = LastHitDB and LastHitDB.uiHeight or DEFAULT_HEIGHT
    f:SetSize(savedW, savedH)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:SetResizable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("LOW")
    f:SetClampedToScreen(true)

    -- Resize bounds (compat: try modern API first, fallback to legacy)
    if f.SetResizeBounds then
        f:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
    else
        f:SetMinResize(MIN_WIDTH, MIN_HEIGHT)
        f:SetMaxResize(MAX_WIDTH, MAX_HEIGHT)
    end

    -- Main background
    local bg = Tex(f, "BACKGROUND", COLOR_BG[1], COLOR_BG[2], COLOR_BG[3], COLOR_BG[4])
    bg:SetAllPoints()

    -- Border
    AddBorder(f, 1)

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetHeight(22)
    titleBar:SetPoint("TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", -1, -1)
    f.titleBar = titleBar

    local titleBg = Tex(titleBar, "BACKGROUND", COLOR_TITLE_BG[1], COLOR_TITLE_BG[2], COLOR_TITLE_BG[3], COLOR_TITLE_BG[4])
    titleBg:SetAllPoints()

    -- Title icon
    local titleIcon = titleBar:CreateTexture(nil, "ARTWORK")
    titleIcon:SetSize(14, 14)
    titleIcon:SetPoint("LEFT", 6, 0)
    titleIcon:SetTexture("Interface\\Icons\\Ability_DualWield")
    titleIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- Title text
    local titleText = titleBar:CreateFontString(nil, "OVERLAY")
    titleText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    titleText:SetPoint("LEFT", titleIcon, "RIGHT", 5, 0)
    titleText:SetText("LastHit")
    titleText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])

    -- Status indicator
    local statusDot = titleBar:CreateTexture(nil, "ARTWORK")
    statusDot:SetSize(8, 8)
    statusDot:SetPoint("LEFT", titleText, "RIGHT", 6, 0)
    statusDot:SetTexture("Interface\\Buttons\\WHITE8x8")
    f.statusDot = statusDot

    -- Reset button
    local resetBtn = CreateFrame("Button", nil, titleBar)
    resetBtn:SetSize(22, 22)
    resetBtn:SetPoint("RIGHT", -46, 0)
    local resetText = resetBtn:CreateFontString(nil, "OVERLAY")
    resetText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    resetText:SetPoint("CENTER", 0, 0)
    resetText:SetText("R")
    resetText:SetTextColor(0.6, 0.6, 0.6)
    resetBtn:SetScript("OnClick", function() StaticPopup_Show("LASTHIT_CONFIRM_RESET") end)
    resetBtn:SetScript("OnEnter", function()
        resetText:SetTextColor(1, 0.7, 0.2)
        GameTooltip:SetOwner(resetBtn, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Reset stats & historique")
        GameTooltip:Show()
    end)
    resetBtn:SetScript("OnLeave", function()
        resetText:SetTextColor(0.6, 0.6, 0.6)
        GameTooltip:Hide()
    end)

    -- Config gear button
    local gearBtn = CreateFrame("Button", nil, titleBar)
    gearBtn:SetSize(22, 22)
    gearBtn:SetPoint("RIGHT", -24, 0)
    local gearIcon = gearBtn:CreateTexture(nil, "ARTWORK")
    gearIcon:SetSize(14, 14)
    gearIcon:SetPoint("CENTER", 0, 0)
    gearIcon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gearIcon:SetVertexColor(0.6, 0.6, 0.6)
    gearBtn:SetScript("OnClick", function() LastHit.ToggleConfigPanel() end)
    gearBtn:SetScript("OnEnter", function()
        gearIcon:SetVertexColor(1, 0.7, 0.2)
        GameTooltip:SetOwner(gearBtn, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Configuration")
        GameTooltip:Show()
    end)
    gearBtn:SetScript("OnLeave", function()
        gearIcon:SetVertexColor(0.6, 0.6, 0.6)
        GameTooltip:Hide()
    end)

    -- Close button (simple X)
    local closeBtn = CreateFrame("Button", nil, titleBar)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("RIGHT", -1, 0)
    local closeText = closeBtn:CreateFontString(nil, "OVERLAY")
    closeText:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    closeText:SetPoint("CENTER", 0, 0)
    closeText:SetText("x")
    closeText:SetTextColor(0.6, 0.6, 0.6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    closeBtn:SetScript("OnEnter", function() closeText:SetTextColor(1, 0.3, 0.3) end)
    closeBtn:SetScript("OnLeave", function() closeText:SetTextColor(0.6, 0.6, 0.6) end)

    -- Tab bar area
    local tabBar = CreateFrame("Frame", nil, f)
    tabBar:SetHeight(HEADER_HEIGHT)
    tabBar:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 0, 0)
    tabBar:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)

    local tabBarBg = Tex(tabBar, "BACKGROUND", COLOR_HEADER_BG[1], COLOR_HEADER_BG[2], COLOR_HEADER_BG[3], COLOR_HEADER_BG[4])
    tabBarBg:SetAllPoints()

    -- Separator line under tabs
    local sep = Tex(f, "ARTWORK", COLOR_BORDER[1], COLOR_BORDER[2], COLOR_BORDER[3], COLOR_BORDER[4])
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, 0)
    sep:SetPoint("TOPRIGHT", tabBar, "BOTTOMRIGHT", 0, 0)

    -- Tab buttons
    local tabClassement = CreateTabButton(f, "Kills", 5)
    tabClassement:SetSize(75, HEADER_HEIGHT)
    tabClassement:SetPoint("TOPLEFT", tabBar, "TOPLEFT", 5, 0)
    tabClassement:SetPoint("BOTTOM", tabBar, "BOTTOM", 0, 0)
    f.tabClassement = tabClassement

    local tabHistorique = CreateTabButton(f, "Historique", 80)
    tabHistorique:SetSize(80, HEADER_HEIGHT)
    tabHistorique:SetPoint("TOPLEFT", tabBar, "TOPLEFT", 80, 0)
    tabHistorique:SetPoint("BOTTOM", tabBar, "BOTTOM", 0, 0)
    f.tabHistorique = tabHistorique

    local tabStats = CreateTabButton(f, "Stats", 160)
    tabStats:SetSize(65, HEADER_HEIGHT)
    tabStats:SetPoint("TOPLEFT", tabBar, "TOPLEFT", 160, 0)
    tabStats:SetPoint("BOTTOM", tabBar, "BOTTOM", 0, 0)
    f.tabStats = tabStats

    local tabDebug = CreateTabButton(f, "Debug", 225)
    tabDebug:SetSize(65, HEADER_HEIGHT)
    tabDebug:SetPoint("TOPLEFT", tabBar, "TOPLEFT", 225, 0)
    tabDebug:SetPoint("BOTTOM", tabBar, "BOTTOM", 0, 0)
    f.tabDebug = tabDebug

    -- Content area top offset
    local contentTop = -(22 + HEADER_HEIGHT + 1)

    -------------------------------------------------------------------
    -- Classement panel
    -------------------------------------------------------------------
    local classementPanel = CreateFrame("Frame", nil, f)
    classementPanel:SetPoint("TOPLEFT", 2, contentTop)
    classementPanel:SetPoint("BOTTOMRIGHT", -2, 2)
    classementPanel:SetClipsChildren(true)
    f.classementPanel = classementPanel

    -- Toggle header: Kills / KS
    local cHeader = CreateFrame("Frame", nil, classementPanel)
    cHeader:SetHeight(18)
    cHeader:SetPoint("TOPLEFT", 2, -1)
    cHeader:SetPoint("TOPRIGHT", -22, -1)
    local cHdrBg = Tex(cHeader, "BACKGROUND", 0.15, 0.15, 0.15, 0.9)
    cHdrBg:SetAllPoints()

    local classementMode = "kills" -- "kills" or "ks"
    f.classementMode = classementMode

    local btnKills = CreateFrame("Button", nil, cHeader)
    btnKills:SetSize(50, 16)
    btnKills:SetPoint("LEFT", 4, 0)
    local btnKillsLabel = btnKills:CreateFontString(nil, "OVERLAY")
    btnKillsLabel:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    btnKillsLabel:SetPoint("CENTER", 0, 0)
    btnKillsLabel:SetText("Kills")

    local btnKS = CreateFrame("Button", nil, cHeader)
    btnKS:SetSize(50, 16)
    btnKS:SetPoint("LEFT", btnKills, "RIGHT", 4, 0)
    local btnKSLabel = btnKS:CreateFontString(nil, "OVERLAY")
    btnKSLabel:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    btnKSLabel:SetPoint("CENTER", 0, 0)
    btnKSLabel:SetText("KS")

    local function UpdateClassementToggle()
        if f.classementMode == "kills" then
            btnKillsLabel:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
            btnKSLabel:SetTextColor(COLOR_TAB_INACTIVE[1], COLOR_TAB_INACTIVE[2], COLOR_TAB_INACTIVE[3])
        else
            btnKillsLabel:SetTextColor(COLOR_TAB_INACTIVE[1], COLOR_TAB_INACTIVE[2], COLOR_TAB_INACTIVE[3])
            btnKSLabel:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
        end
    end

    btnKills:SetScript("OnClick", function()
        f.classementMode = "kills"
        UpdateClassementToggle()
        LastHit.RefreshUI()
    end)
    btnKS:SetScript("OnClick", function()
        f.classementMode = "ks"
        UpdateClassementToggle()
        LastHit.RefreshUI()
    end)
    UpdateClassementToggle()

    local cScroll = CreateFrame("ScrollFrame", "LastHitClassementScroll", classementPanel, "UIPanelScrollFrameTemplate")
    cScroll:SetPoint("TOPLEFT", 2, -20)
    cScroll:SetPoint("BOTTOMRIGHT", -22, 2)
    local cContent = CreateFrame("Frame", nil, cScroll)
    cContent:SetWidth(cScroll:GetWidth())
    cContent:SetHeight(1)
    cScroll:SetScrollChild(cContent)
    f.classementContent = cContent
    f.classementScroll = cScroll

    -------------------------------------------------------------------
    -- Historique panel
    -------------------------------------------------------------------
    local historiquePanel = CreateFrame("Frame", nil, f)
    historiquePanel:SetPoint("TOPLEFT", 2, contentTop)
    historiquePanel:SetPoint("BOTTOMRIGHT", -2, 2)
    historiquePanel:SetClipsChildren(true)
    f.historiquePanel = historiquePanel

    -- Column headers
    local hHeader = CreateFrame("Frame", nil, historiquePanel)
    hHeader:SetHeight(18)
    hHeader:SetPoint("TOPLEFT", 2, -1)
    hHeader:SetPoint("TOPRIGHT", -22, -1)
    hHeader:SetClipsChildren(true)

    local hHdrBg = Tex(hHeader, "BACKGROUND", 0.15, 0.15, 0.15, 0.9)
    hHdrBg:SetAllPoints()

    local cols = { { "Tueur", 0, 85, "LEFT" }, { "Victime", 85, 80, "LEFT" }, { "Sort", 165, 65, "LEFT" }, { "Dmg", 230, 60, "CENTER" }, { "%", 290, 30, "CENTER" } }
    for _, c in ipairs(cols) do
        local fs = hHeader:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
        fs:SetPoint("LEFT", c[2], 0)
        fs:SetWidth(c[3])
        fs:SetJustifyH(c[4])
        fs:SetText(c[1])
        fs:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
    end

    local hScroll = CreateFrame("ScrollFrame", "LastHitHistoriqueScroll", historiquePanel, "UIPanelScrollFrameTemplate")
    hScroll:SetPoint("TOPLEFT", 2, -20)
    hScroll:SetPoint("BOTTOMRIGHT", -22, 2)
    local hContent = CreateFrame("Frame", nil, hScroll)
    hContent:SetWidth(hScroll:GetWidth())
    hContent:SetHeight(1)
    hScroll:SetScrollChild(hContent)
    f.historiqueContent = hContent
    f.historiqueScroll = hScroll

    -------------------------------------------------------------------
    -- Stats panel
    -------------------------------------------------------------------
    local statsPanel = CreateFrame("Frame", nil, f)
    statsPanel:SetPoint("TOPLEFT", 2, contentTop)
    statsPanel:SetPoint("BOTTOMRIGHT", -2, 2)
    statsPanel:SetClipsChildren(true)
    f.statsPanel = statsPanel

    local sScroll = CreateFrame("ScrollFrame", "LastHitStatsScroll", statsPanel, "UIPanelScrollFrameTemplate")
    sScroll:SetPoint("TOPLEFT", 2, -2)
    sScroll:SetPoint("BOTTOMRIGHT", -22, 2)
    local sContent = CreateFrame("Frame", nil, sScroll)
    sContent:SetWidth(sScroll:GetWidth())
    sContent:SetHeight(1)
    sScroll:SetScrollChild(sContent)
    f.statsContent = sContent
    f.statsScroll = sScroll

    -------------------------------------------------------------------
    -- Debug panel
    -------------------------------------------------------------------
    local debugPanel = CreateFrame("Frame", nil, f)
    debugPanel:SetPoint("TOPLEFT", 2, contentTop)
    debugPanel:SetPoint("BOTTOMRIGHT", -2, 2)
    debugPanel:SetClipsChildren(true)
    f.debugPanel = debugPanel

    -- Debug header with clear button
    local dHeader = CreateFrame("Frame", nil, debugPanel)
    dHeader:SetHeight(18)
    dHeader:SetPoint("TOPLEFT", 2, -1)
    dHeader:SetPoint("TOPRIGHT", -22, -1)

    local dHdrBg = Tex(dHeader, "BACKGROUND", 0.15, 0.15, 0.15, 0.9)
    dHdrBg:SetAllPoints()

    local dTitle = dHeader:CreateFontString(nil, "OVERLAY")
    dTitle:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    dTitle:SetPoint("LEFT", 4, 0)
    dTitle:SetText("Debug Log")
    dTitle:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])

    local clearBtn = CreateFrame("Button", nil, dHeader)
    clearBtn:SetSize(40, 16)
    clearBtn:SetPoint("RIGHT", -2, 0)
    local clearBg = Tex(clearBtn, "BACKGROUND", 0.3, 0.3, 0.3, 0.5)
    clearBg:SetAllPoints()
    local clearLabel = clearBtn:CreateFontString(nil, "OVERLAY")
    clearLabel:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    clearLabel:SetPoint("CENTER", 0, 0)
    clearLabel:SetText("Clear")
    clearLabel:SetTextColor(0.8, 0.8, 0.8)
    clearBtn:SetScript("OnClick", function()
        wipe(LastHit.debugLog)
        LastHit.RefreshUI()
    end)
    clearBtn:SetScript("OnEnter", function() clearBg:SetVertexColor(0.4, 0.4, 0.4, 0.7) end)
    clearBtn:SetScript("OnLeave", function() clearBg:SetVertexColor(0.3, 0.3, 0.3, 0.5) end)

    local dScroll = CreateFrame("ScrollFrame", "LastHitDebugScroll", debugPanel, "UIPanelScrollFrameTemplate")
    dScroll:SetPoint("TOPLEFT", 2, -20)
    dScroll:SetPoint("BOTTOMRIGHT", -22, 2)
    local dContent = CreateFrame("Frame", nil, dScroll)
    dContent:SetWidth(dScroll:GetWidth())
    dContent:SetHeight(1)
    dScroll:SetScrollChild(dContent)
    f.debugContent = dContent
    f.debugScroll = dScroll

    -------------------------------------------------------------------
    -- Tab switching
    -------------------------------------------------------------------
    local function SelectTab(tab)
        currentTab = tab
        classementPanel:Hide()
        historiquePanel:Hide()
        statsPanel:Hide()
        debugPanel:Hide()
        SetTabActive(tabClassement, false)
        SetTabActive(tabHistorique, false)
        SetTabActive(tabStats, false)
        SetTabActive(tabDebug, false)

        if tab == "classement" then
            classementPanel:Show()
            SetTabActive(tabClassement, true)
        elseif tab == "historique" then
            historiquePanel:Show()
            SetTabActive(tabHistorique, true)
        elseif tab == "stats" then
            statsPanel:Show()
            SetTabActive(tabStats, true)
        elseif tab == "debug" then
            debugPanel:Show()
            SetTabActive(tabDebug, true)
        end
        LastHit.RefreshUI()
    end

    tabClassement:SetScript("OnClick", function() SelectTab("classement") end)
    tabHistorique:SetScript("OnClick", function() SelectTab("historique") end)
    tabStats:SetScript("OnClick", function() SelectTab("stats") end)
    tabDebug:SetScript("OnClick", function() SelectTab("debug") end)

    SelectTab("classement")

    -- Hide debug tab initially if debug mode is off
    if not (LastHitDB and LastHitDB.debug) then
        tabDebug:Hide()
    end

    -- Resize grip (bottom-right corner)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 10)
    grip:EnableMouse(true)

    -- Draw grip lines (three diagonal lines)
    for i = 0, 2 do
        local line = Tex(grip, "OVERLAY", 0.6, 0.6, 0.6, 0.6)
        line:SetSize(2, 2)
        line:SetPoint("BOTTOMRIGHT", -(i * 4) - 2, (i * 4) + 2)
        local line2 = Tex(grip, "OVERLAY", 0.6, 0.6, 0.6, 0.4)
        line2:SetSize(2, 2)
        line2:SetPoint("BOTTOMRIGHT", -(i * 4) - 4, (i * 4) + 4)
    end

    grip:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            f:StartSizing("BOTTOMRIGHT")
        end
    end)
    grip:SetScript("OnMouseUp", function(self, button)
        f:StopMovingOrSizing()
        -- Save size
        if LastHitDB then
            LastHitDB.uiWidth = math.floor(f:GetWidth() + 0.5)
            LastHitDB.uiHeight = math.floor(f:GetHeight() + 0.5)
        end
        LastHit.RefreshUI()
    end)

    -- Also refresh on size change during drag
    f:SetScript("OnSizeChanged", function(self, w, h)
        -- Update scroll child widths to match new size
        if cContent then cContent:SetWidth(cScroll:GetWidth()) end
        if hContent then hContent:SetWidth(hScroll:GetWidth()) end
        if sContent then sContent:SetWidth(sScroll:GetWidth()) end
        if dContent then dContent:SetWidth(dScroll:GetWidth()) end
    end)

    -- Transparency / focus: semi-transparent at rest, full opacity on hover
    f:SetAlpha(ALPHA_REST)

    local fadeElapsed = 0
    local fadeFrom = ALPHA_REST
    local fadeTo = ALPHA_REST

    local fadeFrame = CreateFrame("Frame", nil, f)
    fadeFrame:Hide()
    fadeFrame:SetScript("OnUpdate", function(self, dt)
        fadeElapsed = fadeElapsed + dt
        local progress = fadeElapsed / FADE_DURATION
        if progress >= 1 then
            f:SetAlpha(fadeTo)
            self:Hide()
        else
            f:SetAlpha(fadeFrom + (fadeTo - fadeFrom) * progress)
        end
    end)

    local function StartFade(targetAlpha)
        if fadeTo == targetAlpha then return end
        fadeFrom = f:GetAlpha()
        fadeTo = targetAlpha
        fadeElapsed = 0
        fadeFrame:Show()
    end

    -- Periodic hover check: child frames steal OnLeave from the parent,
    -- so we poll IsMouseOver() to detect when the cursor truly leaves.
    -- Also checks the config panel which is positioned outside mainFrame.
    local hoverCheck = CreateFrame("Frame", nil, f)
    hoverCheck:Hide()
    local hoverElapsed = 0
    hoverCheck:SetScript("OnUpdate", function(self, dt)
        hoverElapsed = hoverElapsed + dt
        if hoverElapsed < 0.1 then return end
        hoverElapsed = 0
        local overMain = f:IsMouseOver()
        local overConfig = configFrame and configFrame:IsShown() and configFrame:IsMouseOver()
        if not overMain and not overConfig then
            StartFade(ALPHA_REST)
            self:Hide()
        end
    end)

    f:HookScript("OnEnter", function()
        StartFade(ALPHA_ACTIVE)
        hoverCheck:Show()
        hoverElapsed = 0
    end)
    f:HookScript("OnLeave", function()
        -- hoverCheck handles the actual fade-out via polling
    end)

    -- Hide config panel when main frame hides
    f:HookScript("OnHide", function()
        if configFrame then configFrame:Hide() end
    end)

    f:Hide()
    return f
end

---------------------------------------------------------------------------
-- Populate functions
---------------------------------------------------------------------------
local function PopulateClassement()
    if not mainFrame then return end
    local content = mainFrame.classementContent
    ResetBarPool(content)

    local db = LastHitDB
    if not db or not db.stats then return end

    local mode = mainFrame.classementMode or "kills"
    local contentWidth = mainFrame.classementScroll:GetWidth()

    if mode == "ks" then
        -- KS mode: count kills where killer did <= 35% of group damage
        local playerKS = {}
        if db.history then
            for _, entry in ipairs(db.history) do
                if entry.killer and entry.groupDmg then
                    local killerDmg = entry.groupDmg[entry.killer] or 0
                    local totalDmg = 0
                    for _, dmg in pairs(entry.groupDmg) do
                        totalDmg = totalDmg + dmg
                    end
                    if totalDmg > 0 and (killerDmg / totalDmg) <= GetKSThreshold() then
                        playerKS[entry.killer] = (playerKS[entry.killer] or 0) + 1
                    end
                end
            end
        end

        local sorted = {}
        for name, count in pairs(playerKS) do
            table.insert(sorted, { name = name, value = count })
        end
        table.sort(sorted, function(a, b) return a.value > b.value end)

        local maxVal = sorted[1] and sorted[1].value or 1
        if maxVal < 1 then maxVal = 1 end
        content:SetSize(contentWidth, math.max(1, #sorted * (BAR_HEIGHT + BAR_SPACING)))

        for i, entry in ipairs(sorted) do
            local bar = AcquireBar(content, i)
            local r, g, b = GetClassColor(entry.name)
            local pct = entry.value / maxVal
            bar.fill:SetWidth(math.max(2, (contentWidth - 2) * pct))
            bar.fill:SetVertexColor(r, g, b, 0.75)
            bar.rank:SetText(tostring(i) .. ".")
            bar.rank:SetTextColor(0.5, 0.5, 0.5)
            bar.nameText:SetText(entry.name)
            bar.nameText:SetTextColor(1, 1, 1)
            bar.nameText:SetWidth(contentWidth - 140)
            bar.rightText:SetText(tostring(entry.value) .. " KS")
            bar.rightText:SetTextColor(1, 0.4, 0.4)
            bar.subText:SetText("")
        end

        if #sorted == 0 then
            local bar = AcquireBar(content, 1)
            bar.fill:SetWidth(1)
            bar.fill:SetVertexColor(0, 0, 0, 0)
            bar.rank:SetText("")
            bar.nameText:SetText("Aucun KS d\195\169tect\195\169")
            bar.nameText:SetTextColor(0.4, 0.4, 0.4)
            bar.rightText:SetText("")
            bar.subText:SetText("")
        end
    else
        -- Kills mode (original)
        local sorted = {}
        for name, data in pairs(db.stats) do
            table.insert(sorted, { name = name, kills = data.kills, lastVictim = data.lastVictim or "" })
        end
        table.sort(sorted, function(a, b) return a.kills > b.kills end)

        local maxKills = sorted[1] and sorted[1].kills or 1
        if maxKills < 1 then maxKills = 1 end
        content:SetSize(contentWidth, math.max(1, #sorted * (BAR_HEIGHT + BAR_SPACING)))

        for i, entry in ipairs(sorted) do
            local bar = AcquireBar(content, i)
            local r, g, b = GetClassColor(entry.name)
            local pct = entry.kills / maxKills
            bar.fill:SetWidth(math.max(2, (contentWidth - 2) * pct))
            bar.fill:SetVertexColor(r, g, b, 0.75)
            bar.rank:SetText(tostring(i) .. ".")
            bar.rank:SetTextColor(0.5, 0.5, 0.5)
            bar.nameText:SetText(entry.name)
            bar.nameText:SetTextColor(1, 1, 1)
            bar.nameText:SetWidth(contentWidth - 140)
            bar.rightText:SetText(tostring(entry.kills))
            bar.rightText:SetTextColor(1, 1, 1)
            if entry.lastVictim ~= "" then
                bar.subText:SetText(entry.lastVictim)
            else
                bar.subText:SetText("")
            end
        end

        if #sorted == 0 then
            local bar = AcquireBar(content, 1)
            bar.fill:SetWidth(1)
            bar.fill:SetVertexColor(0, 0, 0, 0)
            bar.rank:SetText("")
            bar.nameText:SetText("Aucun kill enregistr\195\169")
            bar.nameText:SetTextColor(0.4, 0.4, 0.4)
            bar.rightText:SetText("")
            bar.subText:SetText("")
        end
    end
end

local function PopulateHistorique()
    if not mainFrame then return end
    local content = mainFrame.historiqueContent
    ResetTextPool(content)

    local db = LastHitDB
    if not db or not db.history then return end

    local history = db.history
    local contentWidth = mainFrame.historiqueScroll:GetWidth()
    local ROW_H = 16
    content:SetSize(contentWidth, math.max(1, #history * (ROW_H + BAR_SPACING)))

    for i, entry in ipairs(history) do
        local row = AcquireTextRow(content, i, ROW_H)

        local c1 = GetOrCreateCol(row, 1)
        c1:SetPoint("LEFT", 0, 0)
        c1:SetWidth(85)
        c1:SetJustifyH("LEFT")
        c1:SetText(entry.killer or "")
        local kr, kg, kb = GetClassColor(entry.killer or "")
        c1:SetTextColor(kr, kg, kb)

        local c2 = GetOrCreateCol(row, 2)
        c2:SetPoint("LEFT", 85, 0)
        c2:SetWidth(80)
        c2:SetJustifyH("LEFT")
        c2:SetText(entry.victim or "")
        c2:SetTextColor(0.9, 0.3, 0.3)

        local c3 = GetOrCreateCol(row, 3)
        c3:SetPoint("LEFT", 165, 0)
        c3:SetWidth(65)
        c3:SetJustifyH("LEFT")
        c3:SetText(entry.spell or "-")
        c3:SetTextColor(0.7, 0.7, 0.7)

        local c4 = GetOrCreateCol(row, 4)
        c4:SetPoint("LEFT", 230, 0)
        c4:SetWidth(60)
        c4:SetJustifyH("CENTER")
        local dmgText = entry.damage and tostring(entry.damage) or "-"
        if entry.overkill and entry.overkill > 0 then
            dmgText = dmgText .. " (" .. tostring(entry.overkill) .. ")"
        end
        c4:SetText(dmgText)
        c4:SetTextColor(1, 0.9, 0.5)

        -- % column: killer's share of total group damage
        local c5 = GetOrCreateCol(row, 5)
        c5:SetPoint("LEFT", 290, 0)
        c5:SetWidth(30)
        c5:SetJustifyH("CENTER")
        if entry.groupDmg and entry.killer then
            local killerDmg = entry.groupDmg[entry.killer] or 0
            local totalDmg = 0
            for _, dmg in pairs(entry.groupDmg) do
                totalDmg = totalDmg + dmg
            end
            if totalDmg > 0 then
                local pct = math.floor((killerDmg / totalDmg) * 100 + 0.5)
                c5:SetText(pct .. "%")
                if pct >= 75 then
                    c5:SetTextColor(0.3, 1, 0.3)
                elseif pct >= 50 then
                    c5:SetTextColor(1, 0.9, 0.5)
                else
                    c5:SetTextColor(0.6, 0.6, 0.6)
                end
            else
                c5:SetText("-")
                c5:SetTextColor(0.4, 0.4, 0.4)
            end
        else
            c5:SetText("-")
            c5:SetTextColor(0.4, 0.4, 0.4)
        end

        -- Tooltip: time + group damage breakdown
        row:EnableMouse(true)
        row.entry = entry
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(
                (self.entry.killer or "?") .. " -> " .. (self.entry.victim or "?"),
                1, 1, 1
            )
            GameTooltip:AddLine(self.entry.time or "", 0.5, 0.5, 0.5)
            if self.entry.groupDmg then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("D\195\169g\195\162ts du groupe :", COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
                -- Sort by damage descending
                local sorted = {}
                for name, dmg in pairs(self.entry.groupDmg) do
                    table.insert(sorted, { name = name, dmg = dmg })
                end
                table.sort(sorted, function(a, b) return a.dmg > b.dmg end)
                for _, s in ipairs(sorted) do
                    local r, g, b = GetClassColor(s.name)
                    GameTooltip:AddDoubleLine(s.name, tostring(s.dmg), r, g, b, 1, 0.9, 0.5)
                end
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    if #history == 0 then
        local row = AcquireTextRow(content, 1, ROW_H)
        local c1 = GetOrCreateCol(row, 1)
        c1:SetPoint("LEFT", 0, 0)
        c1:SetWidth(contentWidth)
        c1:SetJustifyH("CENTER")
        c1:SetText("Aucun kill enregistr\195\169")
        c1:SetTextColor(0.4, 0.4, 0.4)
    end
end

local function PopulateStats()
    if not mainFrame then return end
    local content = mainFrame.statsContent
    ResetBarPool(content)

    local db = LastHitDB
    if not db or not db.history or #db.history == 0 then
        local contentWidth = mainFrame.statsScroll:GetWidth()
        content:SetSize(contentWidth, 1)
        local bar = AcquireBar(content, 1)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText("Pas assez de donn\195\169es")
        bar.nameText:SetTextColor(0.4, 0.4, 0.4)
        bar.rightText:SetText("")
        bar.subText:SetText("")
        return
    end

    -- Compute stats from history
    local playerKS = {}       -- playerName -> number of KS
    local playerKills = {}    -- playerName -> total kills with groupDmg data
    local playerPctSum = {}   -- playerName -> sum of % for averaging
    local playerSpells = {}   -- playerName -> { spellName -> count }

    for _, entry in ipairs(db.history) do
        local killer = entry.killer
        if killer then
            -- Track finishing spell
            if entry.spell then
                if not playerSpells[killer] then playerSpells[killer] = {} end
                playerSpells[killer][entry.spell] = (playerSpells[killer][entry.spell] or 0) + 1
            end

            -- Compute % if groupDmg available
            if entry.groupDmg then
                local killerDmg = entry.groupDmg[killer] or 0
                local totalDmg = 0
                for _, dmg in pairs(entry.groupDmg) do
                    totalDmg = totalDmg + dmg
                end
                if totalDmg > 0 then
                    local pct = killerDmg / totalDmg
                    playerKills[killer] = (playerKills[killer] or 0) + 1
                    playerPctSum[killer] = (playerPctSum[killer] or 0) + pct
                    if pct <= GetKSThreshold() then
                        playerKS[killer] = (playerKS[killer] or 0) + 1
                    end
                end
            end
        end
    end

    -- Build display sections
    local contentWidth = mainFrame.statsScroll:GetWidth()
    local rowIndex = 0

    -- === Section 1: KS Ranking ===
    rowIndex = rowIndex + 1
    local headerBar = AcquireBar(content, rowIndex)
    headerBar.fill:SetWidth(contentWidth - 2)
    headerBar.fill:SetVertexColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.15)
    headerBar.rank:SetText("")
    headerBar.nameText:SetText("Kill Steals (<= " .. tostring(math.floor(GetKSThreshold() * 100 + 0.5)) .. "% dmg)")
    headerBar.nameText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
    headerBar.nameText:SetWidth(contentWidth - 60)
    headerBar.rightText:SetText("")
    headerBar.subText:SetText("")

    local ksSorted = {}
    for name, count in pairs(playerKS) do
        table.insert(ksSorted, { name = name, ks = count })
    end
    table.sort(ksSorted, function(a, b) return a.ks > b.ks end)

    if #ksSorted > 0 then
        local maxKS = ksSorted[1].ks
        for i, entry in ipairs(ksSorted) do
            rowIndex = rowIndex + 1
            local bar = AcquireBar(content, rowIndex)
            local r, g, b = GetClassColor(entry.name)
            local pct = entry.ks / maxKS
            bar.fill:SetWidth(math.max(2, (contentWidth - 2) * pct))
            bar.fill:SetVertexColor(r, g, b, 0.75)
            bar.rank:SetText(tostring(i) .. ".")
            bar.rank:SetTextColor(0.5, 0.5, 0.5)
            bar.nameText:SetText(entry.name)
            bar.nameText:SetTextColor(1, 1, 1)
            bar.nameText:SetWidth(contentWidth - 140)
            bar.rightText:SetText(tostring(entry.ks) .. " KS")
            bar.rightText:SetTextColor(1, 0.4, 0.4)
            bar.subText:SetText("")
        end
    else
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText("Aucun KS d\195\169tect\195\169")
        bar.nameText:SetTextColor(0.4, 0.4, 0.4)
        bar.rightText:SetText("")
        bar.subText:SetText("")
    end

    -- === Section 2: Spell signature (top finishing spell per player) ===
    rowIndex = rowIndex + 1
    local spellHeader = AcquireBar(content, rowIndex)
    spellHeader.fill:SetWidth(contentWidth - 2)
    spellHeader.fill:SetVertexColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.15)
    spellHeader.rank:SetText("")
    spellHeader.nameText:SetText("Sort signature (most kills)")
    spellHeader.nameText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
    spellHeader.nameText:SetWidth(contentWidth - 60)
    spellHeader.rightText:SetText("")
    spellHeader.subText:SetText("")

    local spellSorted = {}
    for name, spells in pairs(playerSpells) do
        local topSpell, topCount = nil, 0
        for spell, count in pairs(spells) do
            if count > topCount then
                topSpell = spell
                topCount = count
            end
        end
        if topSpell then
            table.insert(spellSorted, { name = name, spell = topSpell, count = topCount })
        end
    end
    table.sort(spellSorted, function(a, b) return a.count > b.count end)

    for _, entry in ipairs(spellSorted) do
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        local r, g, b = GetClassColor(entry.name)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText(entry.name)
        bar.nameText:SetTextColor(r, g, b)
        bar.nameText:SetWidth(contentWidth - 140)
        bar.rightText:SetText(entry.spell .. " (" .. entry.count .. ")")
        bar.rightText:SetTextColor(0.7, 0.7, 0.7)
        bar.subText:SetText("")
    end

    -- === Section 3: Average % damage on your kills ===
    rowIndex = rowIndex + 1
    local avgHeader = AcquireBar(content, rowIndex)
    avgHeader.fill:SetWidth(contentWidth - 2)
    avgHeader.fill:SetVertexColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.15)
    avgHeader.rank:SetText("")
    avgHeader.nameText:SetText("Moyenne % dmg sur tes kills")
    avgHeader.nameText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
    avgHeader.nameText:SetWidth(contentWidth - 60)
    avgHeader.rightText:SetText("")
    avgHeader.subText:SetText("")

    local avgSorted = {}
    for name, killCount in pairs(playerKills) do
        local avgPct = (playerPctSum[name] or 0) / killCount * 100
        table.insert(avgSorted, { name = name, avg = avgPct, kills = killCount })
    end
    table.sort(avgSorted, function(a, b) return a.avg > b.avg end)

    if #avgSorted > 0 then
        for _, entry in ipairs(avgSorted) do
            rowIndex = rowIndex + 1
            local bar = AcquireBar(content, rowIndex)
            local r, g, b = GetClassColor(entry.name)
            local pctWidth = entry.avg / 100
            bar.fill:SetWidth(math.max(2, (contentWidth - 2) * pctWidth))
            bar.fill:SetVertexColor(r, g, b, 0.75)
            bar.rank:SetText("")
            bar.nameText:SetText(entry.name)
            bar.nameText:SetTextColor(1, 1, 1)
            bar.nameText:SetWidth(contentWidth - 140)
            local avgStr = string.format("%.0f%%", entry.avg)
            bar.rightText:SetText(avgStr .. " (" .. entry.kills .. " kills)")
            if entry.avg >= 60 then
                bar.rightText:SetTextColor(0.3, 1, 0.3)
            elseif entry.avg >= 40 then
                bar.rightText:SetTextColor(1, 0.9, 0.5)
            else
                bar.rightText:SetTextColor(1, 0.4, 0.4)
            end
            bar.subText:SetText("")
        end
    else
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText("Pas de donn\195\169es de groupe")
        bar.nameText:SetTextColor(0.4, 0.4, 0.4)
        bar.rightText:SetText("")
        bar.subText:SetText("")
    end

    -- === Section 4: Plus grande victime (groupe) ===
    rowIndex = rowIndex + 1
    local victimHeader = AcquireBar(content, rowIndex)
    victimHeader.fill:SetWidth(contentWidth - 2)
    victimHeader.fill:SetVertexColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.15)
    victimHeader.rank:SetText("")
    victimHeader.nameText:SetText("Victime pr\195\169f\195\169r\195\169e (groupe)")
    victimHeader.nameText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
    victimHeader.nameText:SetWidth(contentWidth - 60)
    victimHeader.rightText:SetText("")
    victimHeader.subText:SetText("")

    -- Count kills per victim (group-wide)
    local groupVictims = {}
    local playerVictims = {} -- playerVictims[killer][victim] = count
    if db.history then
        for _, entry in ipairs(db.history) do
            if entry.victim then
                groupVictims[entry.victim] = (groupVictims[entry.victim] or 0) + 1
                if entry.killer then
                    if not playerVictims[entry.killer] then playerVictims[entry.killer] = {} end
                    playerVictims[entry.killer][entry.victim] = (playerVictims[entry.killer][entry.victim] or 0) + 1
                end
            end
        end
    end

    local gvSorted = {}
    for victim, count in pairs(groupVictims) do
        if count > 1 then
            table.insert(gvSorted, { name = victim, count = count })
        end
    end
    table.sort(gvSorted, function(a, b) return a.count > b.count end)

    local maxGV = gvSorted[1] and gvSorted[1].count or 1
    local showCount = math.min(#gvSorted, 5)
    for i = 1, showCount do
        local entry = gvSorted[i]
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        local pct = entry.count / maxGV
        bar.fill:SetWidth(math.max(2, (contentWidth - 2) * pct))
        bar.fill:SetVertexColor(0.9, 0.3, 0.3, 0.75)
        bar.rank:SetText(tostring(i) .. ".")
        bar.rank:SetTextColor(0.5, 0.5, 0.5)
        bar.nameText:SetText(entry.name)
        bar.nameText:SetTextColor(1, 1, 1)
        bar.nameText:SetWidth(contentWidth - 140)
        bar.rightText:SetText(tostring(entry.count) .. "x")
        bar.rightText:SetTextColor(0.9, 0.3, 0.3)
        bar.subText:SetText("")
    end

    if #gvSorted == 0 then
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText("Aucune victime")
        bar.nameText:SetTextColor(0.4, 0.4, 0.4)
        bar.rightText:SetText("")
        bar.subText:SetText("")
    end

    -- === Section 5: Victime préférée (par joueur) ===
    rowIndex = rowIndex + 1
    local pvHeader = AcquireBar(content, rowIndex)
    pvHeader.fill:SetWidth(contentWidth - 2)
    pvHeader.fill:SetVertexColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.15)
    pvHeader.rank:SetText("")
    pvHeader.nameText:SetText("Victime pr\195\169f\195\169r\195\169e (individuel)")
    pvHeader.nameText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])
    pvHeader.nameText:SetWidth(contentWidth - 60)
    pvHeader.rightText:SetText("")
    pvHeader.subText:SetText("")

    local pvSorted = {}
    for killer, victims in pairs(playerVictims) do
        local topVictim, topCount = nil, 0
        for victim, count in pairs(victims) do
            if count > topCount then
                topVictim = victim
                topCount = count
            end
        end
        if topVictim and topCount > 1 then
            table.insert(pvSorted, { killer = killer, victim = topVictim, count = topCount })
        end
    end
    table.sort(pvSorted, function(a, b) return a.count > b.count end)

    for _, entry in ipairs(pvSorted) do
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        local r, g, b = GetClassColor(entry.killer)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText(entry.killer)
        bar.nameText:SetTextColor(r, g, b)
        bar.nameText:SetWidth(contentWidth - 140)
        bar.rightText:SetText(entry.victim .. " (" .. entry.count .. "x)")
        bar.rightText:SetTextColor(0.9, 0.3, 0.3)
        bar.subText:SetText("")
    end

    if #pvSorted == 0 then
        rowIndex = rowIndex + 1
        local bar = AcquireBar(content, rowIndex)
        bar.fill:SetWidth(1)
        bar.fill:SetVertexColor(0, 0, 0, 0)
        bar.rank:SetText("")
        bar.nameText:SetText("Aucune donn\195\169e")
        bar.nameText:SetTextColor(0.4, 0.4, 0.4)
        bar.rightText:SetText("")
        bar.subText:SetText("")
    end

    content:SetSize(contentWidth, math.max(1, rowIndex * (BAR_HEIGHT + BAR_SPACING)))
end

local function PopulateDebug()
    if not mainFrame then return end
    local content = mainFrame.debugContent
    ResetTextPool(content)

    local log = LastHit.debugLog
    if not log or #log == 0 then
        local contentWidth = mainFrame.debugScroll:GetWidth()
        content:SetSize(contentWidth, 1)
        local row = AcquireTextRow(content, 1, 14)
        local c1 = GetOrCreateCol(row, 1)
        c1:SetPoint("LEFT", 4, 0)
        c1:SetWidth(contentWidth - 8)
        c1:SetJustifyH("CENTER")
        c1:SetText("Aucun log. /lh debug puis combattez.")
        c1:SetTextColor(0.4, 0.4, 0.4)
        return
    end

    local LINE_H = 13
    local contentWidth = mainFrame.debugScroll:GetWidth()
    local count = #log
    content:SetSize(contentWidth, math.max(1, count * (LINE_H + 1)))

    for i = 1, count do
        local line = log[count - i + 1]
        local row = AcquireTextRow(content, i, LINE_H)
        local c1 = GetOrCreateCol(row, 1)
        c1:SetFont(STANDARD_TEXT_FONT, 9, "")
        c1:SetPoint("LEFT", 4, 0)
        c1:SetWidth(contentWidth - 8)
        c1:SetJustifyH("LEFT")
        c1:SetText(line or "")

        if line and line:find("ERROR") then
            c1:SetTextColor(1, 0.3, 0.3)
        elseif line and line:find("SKIP") then
            c1:SetTextColor(0.7, 0.7, 0.3)
        elseif line and line:find("KILL OK") then
            c1:SetTextColor(0.3, 1, 0.3)
        else
            c1:SetTextColor(0.55, 0.55, 0.55)
        end
    end
end

---------------------------------------------------------------------------
-- Update status dot
---------------------------------------------------------------------------
function LastHit.UpdateStatusDot()
    if not mainFrame or not mainFrame.statusDot then return end
    if LastHitDB and LastHitDB.enabled then
        mainFrame.statusDot:SetVertexColor(0.2, 1, 0.2, 1)
    else
        mainFrame.statusDot:SetVertexColor(1, 0.2, 0.2, 1)
    end
end
local UpdateStatusDot = LastHit.UpdateStatusDot

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function LastHit.RefreshUI()
    if not mainFrame or not mainFrame:IsShown() then return end
    UpdateStatusDot()

    -- Show/hide Debug tab based on debug mode
    local debugOn = LastHitDB and LastHitDB.debug
    if mainFrame.tabDebug then
        if debugOn then
            mainFrame.tabDebug:Show()
        else
            mainFrame.tabDebug:Hide()
            -- If currently viewing debug tab, switch away
            if currentTab == "debug" then
                currentTab = "classement"
                mainFrame.classementPanel:Show()
                mainFrame.historiquePanel:Hide()
                mainFrame.debugPanel:Hide()
                SetTabActive(mainFrame.tabClassement, true)
                SetTabActive(mainFrame.tabHistorique, false)
                SetTabActive(mainFrame.tabDebug, false)
            end
        end
    end

    if currentTab == "classement" then
        PopulateClassement()
    elseif currentTab == "historique" then
        PopulateHistorique()
    elseif currentTab == "stats" then
        PopulateStats()
    elseif currentTab == "debug" then
        PopulateDebug()
    end
end

function LastHit.ShowUI()
    if not mainFrame then
        mainFrame = CreateMainFrame()
    end
    mainFrame:Show()
    LastHit.RefreshUI()
end

function LastHit.HideUI()
    if mainFrame then
        mainFrame:Hide()
    end
end

function LastHit.ToggleUI()
    if mainFrame and mainFrame:IsShown() then
        LastHit.HideUI()
    else
        LastHit.ShowUI()
    end
end

---------------------------------------------------------------------------
-- Config Panel (popup attached to main frame)
---------------------------------------------------------------------------
local configFrame
local pendingConfig = {}

-- Streak tier labels for the timer sliders
local STREAK_TIER_LABELS = {
    "Double Kill", "Triple Kill", "Killing Spree", "Dominating",
    "Rampage", "Monster Kill", "Holy Shit",
}

local function CopyConfig()
    local db = LastHitDB or {}
    pendingConfig = {
        soundEnabled = db.soundEnabled ~= false,
        soundPrecision = db.soundPrecision ~= false,
        soundStreak = db.soundStreak ~= false,
        visualPrecision = db.visualPrecision ~= false,
        visualStreak = db.visualStreak ~= false,
        precisionThreshold = db.precisionThreshold or 10,
        ksThreshold = db.ksThreshold or 0.35,
        streakTimers = {},
    }
    local timers = db.streakTimers or { 0, 30, 40, 50, 60, 70, 80, 90 }
    for i = 1, 8 do
        pendingConfig.streakTimers[i] = timers[i] or 0
    end
end

local function ApplyConfig()
    local db = LastHitDB
    if not db then return end
    db.soundEnabled = pendingConfig.soundEnabled
    db.soundPrecision = pendingConfig.soundPrecision
    db.soundStreak = pendingConfig.soundStreak
    db.visualPrecision = pendingConfig.visualPrecision
    db.visualStreak = pendingConfig.visualStreak
    db.precisionThreshold = pendingConfig.precisionThreshold
    db.ksThreshold = pendingConfig.ksThreshold
    for i = 1, 8 do
        db.streakTimers[i] = pendingConfig.streakTimers[i]
    end

    if LastHit.IsGroupLeader() and LastHit.BroadcastConfig then
        LastHit.BroadcastConfig()
        LastHit.Print("Config sauvegard\195\169e et synchronis\195\169e au groupe.")
    else
        LastHit.Print("Config sauvegard\195\169e (locale).")
    end
end

-- Helper: create a section header
local function CreateSectionHeader(parent, text, yOffset)
    local header = parent:CreateFontString(nil, "OVERLAY")
    header:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    header:SetPoint("TOPLEFT", 8, yOffset)
    header:SetPoint("TOPRIGHT", -8, yOffset)
    header:SetJustifyH("LEFT")
    header:SetText(text)
    header:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])

    local line = Tex(parent, "ARTWORK", COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3], 0.3)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 8, yOffset - 13)
    line:SetPoint("TOPRIGHT", -8, yOffset - 13)

    return yOffset - 18
end

-- Helper: create a checkbox
local function CreateConfigCheckbox(parent, label, yOffset, key, dependsOn)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("TOPLEFT", 10, yOffset)
    cb:SetChecked(pendingConfig[key])
    cb.configKey = key

    local text = cb:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 10, "")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    text:SetText(label)
    text:SetTextColor(0.9, 0.9, 0.9)
    cb.label = text

    cb:SetScript("OnClick", function(self)
        pendingConfig[key] = self:GetChecked() and true or false
    end)

    cb.dependsOn = dependsOn
    return cb, yOffset - 22
end

-- Helper: create a slider with label above
local function CreateConfigSlider(parent, label, yOffset, minVal, maxVal, step, currentVal, formatFunc)
    -- Label above slider
    local valueLabel = parent:CreateFontString(nil, "OVERLAY")
    valueLabel:SetFont(STANDARD_TEXT_FONT, 10, "")
    valueLabel:SetPoint("TOPLEFT", 16, yOffset)
    valueLabel:SetTextColor(0.9, 0.9, 0.9)
    valueLabel:SetText(formatFunc(currentVal))

    local sliderName = "LastHitConfigSlider" .. tostring(math.random(100000))
    local slider = CreateFrame("Slider", sliderName, parent, "OptionsSliderTemplate")
    slider:SetSize(180, 16)
    slider:SetPoint("TOPLEFT", 16, yOffset - 14)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetValue(currentVal)
    slider.valueLabel = valueLabel

    -- Hide the default template texts (clear text and shrink to avoid phantom spacing)
    local low = _G[sliderName .. "Low"]
    local high = _G[sliderName .. "High"]
    local text = _G[sliderName .. "Text"]
    if low then low:SetText(""); low:Hide() end
    if high then high:SetText(""); high:Hide() end
    if text then text:SetText(""); text:Hide() end

    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        valueLabel:SetText(formatFunc(value))
    end)

    return slider, yOffset - 36
end

local function UpdateCheckboxStates()
    if not configFrame or not configFrame.checkboxes then return end
    local masterOn = pendingConfig.soundEnabled
    for _, cb in ipairs(configFrame.checkboxes) do
        if cb.dependsOn == "soundEnabled" then
            if masterOn then
                cb:Enable()
                cb.label:SetTextColor(0.9, 0.9, 0.9)
            else
                cb:Disable()
                cb.label:SetTextColor(0.4, 0.4, 0.4)
            end
        end
    end
end

local function CreateConfigPanel()
    if configFrame then return configFrame end
    if not mainFrame then return nil end

    CopyConfig()

    local f = CreateFrame("Frame", "LastHitConfigFrame", UIParent)
    f:SetWidth(230)
    f:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", 2, 0)
    f:SetPoint("BOTTOMLEFT", mainFrame, "BOTTOMRIGHT", 2, 0)
    f:SetFrameStrata(mainFrame:GetFrameStrata())
    f:SetFrameLevel(mainFrame:GetFrameLevel())
    f:EnableMouse(true)
    f:SetClampedToScreen(true)

    -- Background
    local bg = Tex(f, "BACKGROUND", COLOR_BG[1], COLOR_BG[2], COLOR_BG[3], COLOR_BG[4])
    bg:SetAllPoints()
    AddBorder(f, 1)

    -- Keep mainFrame at full opacity while hovering over config panel
    f:SetScript("OnEnter", function()
        if mainFrame then mainFrame:SetAlpha(ALPHA_ACTIVE) end
    end)

    -- Title bar
    local titleBar = CreateFrame("Frame", nil, f)
    titleBar:SetHeight(22)
    titleBar:SetPoint("TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", -1, -1)
    local titleBg = Tex(titleBar, "BACKGROUND", COLOR_TITLE_BG[1], COLOR_TITLE_BG[2], COLOR_TITLE_BG[3], COLOR_TITLE_BG[4])
    titleBg:SetAllPoints()

    local titleText = titleBar:CreateFontString(nil, "OVERLAY")
    titleText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    titleText:SetPoint("LEFT", 8, 0)
    titleText:SetText("Configuration")
    titleText:SetTextColor(COLOR_TAB_ACTIVE[1], COLOR_TAB_ACTIVE[2], COLOR_TAB_ACTIVE[3])

    -- Close button
    local closeBtn = CreateFrame("Button", nil, titleBar)
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("RIGHT", -1, 0)
    local closeText = closeBtn:CreateFontString(nil, "OVERLAY")
    closeText:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    closeText:SetPoint("CENTER", 0, 0)
    closeText:SetText("x")
    closeText:SetTextColor(0.6, 0.6, 0.6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    closeBtn:SetScript("OnEnter", function() closeText:SetTextColor(1, 0.3, 0.3) end)
    closeBtn:SetScript("OnLeave", function() closeText:SetTextColor(0.6, 0.6, 0.6) end)

    -- Scroll frame for content
    local scrollFrame = CreateFrame("ScrollFrame", "LastHitConfigScroll", f, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 1, -24)
    scrollFrame:SetPoint("BOTTOMRIGHT", -22, 30)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetWidth(206)
    content:SetHeight(600)
    scrollFrame:SetScrollChild(content)

    f.checkboxes = {}
    local y = -4

    -- === Section: Sons ===
    y = CreateSectionHeader(content, "Sons", y)

    local cbSoundEnabled, ny = CreateConfigCheckbox(content, "Sons activ\195\169s", y, "soundEnabled")
    y = ny
    local origOnClick = cbSoundEnabled:GetScript("OnClick")
    cbSoundEnabled:SetScript("OnClick", function(self)
        origOnClick(self)
        UpdateCheckboxStates()
    end)

    local cbSoundPrecision
    cbSoundPrecision, y = CreateConfigCheckbox(content, "Precision kills", y, "soundPrecision", "soundEnabled")

    -- Test button for precision sounds
    local testPrecBtn = CreateFrame("Button", nil, content)
    testPrecBtn:SetSize(40, 16)
    testPrecBtn:SetPoint("LEFT", cbSoundPrecision, "LEFT", 150, 0)
    local testPrecBg = Tex(testPrecBtn, "BACKGROUND", 0.25, 0.25, 0.25, 0.8)
    testPrecBg:SetAllPoints()
    local testPrecLabel = testPrecBtn:CreateFontString(nil, "OVERLAY")
    testPrecLabel:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    testPrecLabel:SetPoint("CENTER", 0, 0)
    testPrecLabel:SetText("Test")
    testPrecLabel:SetTextColor(0.7, 0.7, 0.7)
    testPrecBtn:SetScript("OnClick", function()
        if LastHit.PlayPrecisionSound then
            LastHit.PlayPrecisionSound(3)
            if C_Timer and C_Timer.After then
                C_Timer.After(2, function()
                    LastHit.PlayPrecisionSound(0)
                end)
            end
        end
    end)
    testPrecBtn:SetScript("OnEnter", function() testPrecBg:SetVertexColor(0.35, 0.35, 0.35, 0.9) end)
    testPrecBtn:SetScript("OnLeave", function() testPrecBg:SetVertexColor(0.25, 0.25, 0.25, 0.8) end)

    local cbSoundStreak
    cbSoundStreak, y = CreateConfigCheckbox(content, "Streaks", y, "soundStreak", "soundEnabled")

    -- Test button for streak sounds
    local testStreakBtn = CreateFrame("Button", nil, content)
    testStreakBtn:SetSize(40, 16)
    testStreakBtn:SetPoint("LEFT", cbSoundStreak, "LEFT", 150, 0)
    local testStreakBg = Tex(testStreakBtn, "BACKGROUND", 0.25, 0.25, 0.25, 0.8)
    testStreakBg:SetAllPoints()
    local testStreakLabel = testStreakBtn:CreateFontString(nil, "OVERLAY")
    testStreakLabel:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    testStreakLabel:SetPoint("CENTER", 0, 0)
    testStreakLabel:SetText("Test")
    testStreakLabel:SetTextColor(0.7, 0.7, 0.7)
    testStreakBtn:SetScript("OnClick", function()
        if LastHit.TestStreakSounds then
            LastHit.TestStreakSounds()
        end
    end)
    testStreakBtn:SetScript("OnEnter", function() testStreakBg:SetVertexColor(0.35, 0.35, 0.35, 0.9) end)
    testStreakBtn:SetScript("OnLeave", function() testStreakBg:SetVertexColor(0.25, 0.25, 0.25, 0.8) end)

    table.insert(f.checkboxes, cbSoundEnabled)
    table.insert(f.checkboxes, cbSoundPrecision)
    table.insert(f.checkboxes, cbSoundStreak)

    -- === Section: Visuels ===
    y = y - 10
    y = CreateSectionHeader(content, "Visuels", y)

    local cbVisualPrecision
    cbVisualPrecision, y = CreateConfigCheckbox(content, "Alertes precision", y, "visualPrecision")
    local cbVisualStreak
    cbVisualStreak, y = CreateConfigCheckbox(content, "Alertes streaks", y, "visualStreak")
    table.insert(f.checkboxes, cbVisualPrecision)
    table.insert(f.checkboxes, cbVisualStreak)

    -- === Section: Seuils ===
    y = y - 10
    y = CreateSectionHeader(content, "Seuils", y)

    local sliderPrecision
    sliderPrecision, y = CreateConfigSlider(content, "Precision kill", y, 1, 50, 1,
        pendingConfig.precisionThreshold,
        function(v) return "Overkill max: " .. tostring(math.floor(v)) end)
    f.sliderPrecision = sliderPrecision

    local sliderKS
    sliderKS, y = CreateConfigSlider(content, "Kill Steal %", y, 10, 100, 5,
        math.floor(pendingConfig.ksThreshold * 100 + 0.5),
        function(v) return "KS seuil: " .. tostring(math.floor(v)) .. "%" end)
    f.sliderKS = sliderKS

    -- === Section: Streak Timers ===
    y = y - 10
    y = CreateSectionHeader(content, "Streak Timers", y)

    f.streakSliders = {}
    for i = 1, 7 do
        local timerIndex = i + 1 -- index 2-8 in streakTimers (index 1 is first blood = 0)
        local timerVal = pendingConfig.streakTimers[timerIndex] or (20 + i * 10)
        local tierLabel = STREAK_TIER_LABELS[i]
        local slider
        slider, y = CreateConfigSlider(content, tierLabel, y, 10, 120, 5, timerVal,
            function(v) return tierLabel .. ": " .. tostring(math.floor(v)) .. "s" end)
        f.streakSliders[i] = slider
    end

    -- Set content height
    content:SetHeight(math.abs(y) + 10)

    -- === Apply button ===
    local applyBtn = CreateFrame("Button", nil, f)
    applyBtn:SetSize(206, 22)
    applyBtn:SetPoint("BOTTOMLEFT", 1, 4)
    applyBtn:SetPoint("BOTTOMRIGHT", -22, 4)
    local applyBg = Tex(applyBtn, "BACKGROUND", 0.2, 0.5, 0.2, 0.8)
    applyBg:SetAllPoints()
    local applyLabel = applyBtn:CreateFontString(nil, "OVERLAY")
    applyLabel:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    applyLabel:SetPoint("CENTER", 0, 0)
    applyLabel:SetText("Appliquer")
    applyLabel:SetTextColor(1, 1, 1)
    applyBtn:SetScript("OnClick", function()
        -- Read values from sliders back into pendingConfig
        pendingConfig.precisionThreshold = math.floor(sliderPrecision:GetValue() + 0.5)
        pendingConfig.ksThreshold = math.floor(sliderKS:GetValue() + 0.5) / 100
        for i = 1, 7 do
            local timerIndex = i + 1
            pendingConfig.streakTimers[timerIndex] = math.floor(f.streakSliders[i]:GetValue() + 0.5)
        end
        ApplyConfig()
    end)
    applyBtn:SetScript("OnEnter", function() applyBg:SetVertexColor(0.3, 0.6, 0.3, 0.9) end)
    applyBtn:SetScript("OnLeave", function() applyBg:SetVertexColor(0.2, 0.5, 0.2, 0.8) end)

    UpdateCheckboxStates()

    f:Hide()
    configFrame = f
    return f
end

function LastHit.ToggleConfigPanel()
    if not mainFrame then
        LastHit.ShowUI()
    end
    if not configFrame then
        CreateConfigPanel()
    end
    if configFrame:IsShown() then
        configFrame:Hide()
    else
        CopyConfig()
        -- Refresh checkbox states
        if configFrame.checkboxes then
            for _, cb in ipairs(configFrame.checkboxes) do
                if cb.configKey and pendingConfig[cb.configKey] ~= nil then
                    cb:SetChecked(pendingConfig[cb.configKey])
                end
            end
        end
        -- Refresh sliders
        if configFrame.sliderPrecision then
            configFrame.sliderPrecision:SetValue(pendingConfig.precisionThreshold)
        end
        if configFrame.sliderKS then
            configFrame.sliderKS:SetValue(math.floor(pendingConfig.ksThreshold * 100 + 0.5))
        end
        if configFrame.streakSliders then
            for i = 1, 7 do
                local timerIndex = i + 1
                if configFrame.streakSliders[i] then
                    configFrame.streakSliders[i]:SetValue(pendingConfig.streakTimers[timerIndex] or 30)
                end
            end
        end
        UpdateCheckboxStates()
        configFrame:Show()
    end
end

-- Called from Chat.lua when remote config is received
function LastHit.RefreshConfigPanel()
    if configFrame and configFrame:IsShown() then
        CopyConfig()
        if configFrame.checkboxes then
            for _, cb in ipairs(configFrame.checkboxes) do
                if cb.configKey and pendingConfig[cb.configKey] ~= nil then
                    cb:SetChecked(pendingConfig[cb.configKey])
                end
            end
        end
        if configFrame.sliderPrecision then
            configFrame.sliderPrecision:SetValue(pendingConfig.precisionThreshold)
        end
        if configFrame.sliderKS then
            configFrame.sliderKS:SetValue(math.floor(pendingConfig.ksThreshold * 100 + 0.5))
        end
        if configFrame.streakSliders then
            for i = 1, 7 do
                local timerIndex = i + 1
                if configFrame.streakSliders[i] then
                    configFrame.streakSliders[i]:SetValue(pendingConfig.streakTimers[timerIndex] or 30)
                end
            end
        end
        UpdateCheckboxStates()
    end
end
