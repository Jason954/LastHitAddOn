-- Minimap.lua : Bouton minimap manuel (sans librairie externe)

local ICON_TEXTURE = "Interface\\Icons\\Ability_DualWield"
local BUTTON_SIZE = 31
local MINIMAP_RADIUS = 80

local button

local function UpdatePosition(angle)
    local rad = math.rad(angle)
    local x = math.cos(rad) * MINIMAP_RADIUS
    local y = math.sin(rad) * MINIMAP_RADIUS
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function OnDragStart(self)
    self.isDragging = true
end

local function OnDragStop(self)
    self.isDragging = false
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    local angle = math.deg(math.atan2(cy - my, cx - mx))
    LastHitDB.minimapIcon.minimapPos = angle
    UpdatePosition(angle)
end

local function OnUpdate(self)
    if not self.isDragging then return end
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    local angle = math.deg(math.atan2(cy - my, cx - mx))
    UpdatePosition(angle)
end

local function OnClick(self, btn)
    if btn == "LeftButton" then
        if LastHit.ToggleUI then
            LastHit.ToggleUI()
        end
    elseif btn == "RightButton" then
        SlashCmdList["LASTHIT"]("toggle")
    end
end

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("LastHit")
    if LastHitDB and LastHitDB.enabled then
        GameTooltip:AddLine("Status: |cff00ff00Enabled|r", 1, 1, 1)
    else
        GameTooltip:AddLine("Status: |cffff0000Disabled|r", 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: Open/close UI", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Right-click: Toggle on/off", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("Drag: Reposition", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function OnLeave(self)
    GameTooltip:Hide()
end

function LastHit.UpdateMinimapIcon()
    if not button then return end
    local icon = button.icon
    if LastHitDB and LastHitDB.enabled then
        icon:SetDesaturated(false)
    else
        icon:SetDesaturated(true)
    end
end

function LastHit.UpdateMinimapVisibility()
    if not button then return end
    if LastHitDB.minimapIcon.hide then
        button:Hide()
    else
        button:Show()
    end
end

function LastHit.InitMinimap()
    button = CreateFrame("Button", "LastHitMinimapButton", Minimap)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetMovable(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- Icon with circular mask
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexture(ICON_TEXTURE)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Apply circular mask (works in TBC Classic 2.5.5)
    if icon.SetMask then
        icon:SetMask("Interface\\Minimap\\UI-Minimap-Background")
    end
    button.icon = icon

    -- Border overlay — offset correction: the tracking border texture
    -- has built-in padding, needs slight shift to center on the icon
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnDragStart", OnDragStart)
    button:SetScript("OnDragStop", OnDragStop)
    button:SetScript("OnUpdate", OnUpdate)
    button:SetScript("OnClick", OnClick)
    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", OnLeave)

    local angle = LastHitDB.minimapIcon.minimapPos or 220
    UpdatePosition(angle)
    LastHit.UpdateMinimapIcon()
    LastHit.UpdateMinimapVisibility()
end
