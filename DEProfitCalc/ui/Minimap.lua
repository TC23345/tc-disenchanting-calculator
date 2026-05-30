----------------------------------------------------------------------
-- DEProfitCalc  –  ui/Minimap.lua
-- Lightweight minimap button: a Button parented to the Minimap frame,
-- positioned by polar angle (persisted in DEProfitCalcDB.minimapAngle).
-- Left-click toggles the main frame; on open, size + position are reset
-- to defaults so the user can always find the frame even if they dragged
-- it off-screen or resized past the visible area.
--
-- Created on demand from core/Bootstrap.lua's ADDON_LOADED handler, after
-- UI init runs (so addon.db, addon.mainFrame, addon.LayoutAllTabs all exist
-- by the time we reach addon.CreateMinimapButton()).
----------------------------------------------------------------------

local addon = DEProfitCalc

-- Default reset size for the main frame when re-opened via the minimap
-- button. Mirrors UI.lua's FRAME_WIDTH/FRAME_HEIGHT — kept in sync manually
-- since these are stable, rarely-tuned constants.
local FRAME_WIDTH  = 680
local FRAME_HEIGHT = 640

local MINIMAP_BUTTON_RADIUS = 80   -- distance from minimap center
local MINIMAP_BUTTON_SIZE   = 31

local function UpdateMinimapButtonPosition(btn)
    local angleDeg = (addon.db and addon.db.minimapAngle) or 200
    local angleRad = math.rad(angleDeg)
    local x = math.cos(angleRad) * MINIMAP_BUTTON_RADIUS
    local y = math.sin(angleRad) * MINIMAP_BUTTON_RADIUS
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function CreateMinimapButton()
    if addon.minimapButton or not Minimap then return end

    local btn = CreateFrame("Button", "DEProfitCalcMinimapButton", Minimap)
    btn:SetSize(MINIMAP_BUTTON_SIZE, MINIMAP_BUTTON_SIZE)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(Minimap:GetFrameLevel() + 10)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetMovable(true)

    -- Round copper-rim backdrop, matching other minimap add-on buttons.
    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(52, 52)
    ring:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)

    -- Disenchant spell icon — ties the button's identity to the addon's job.
    local disInfo = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(addon.DISENCHANT_SPELL_ID)
    local disIcon = disInfo and disInfo.iconID
        or (select(3, GetSpellInfo and GetSpellInfo(addon.DISENCHANT_SPELL_ID) or addon.DISENCHANT_SPELL_ID))
        or "Interface\\Icons\\INV_Enchant_Disenchant"

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(disIcon)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask")

    -- Left-click toggles; on open, reset to defaults so it can't be lost.
    btn:SetScript("OnClick", function(_, button)
        local f = addon.mainFrame
        if not f then return end
        if f:IsShown() then
            f:Hide()
        else
            -- Reset size + position to defaults whenever re-opened via minimap.
            -- This is the rescue hatch for a frame that drifted off-screen.
            f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
            f:ClearAllPoints()
            f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -100)
            f:Show()
            if addon.LayoutAllTabs then addon.LayoutAllTabs() end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("TC's Disenchant Calc", 1, 0.82, 0)
        GameTooltip:AddLine("Left-click: toggle window (resets to default size/position).", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Drag: move around minimap.", 0.7, 0.7, 0.8, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Drag-to-reposition around the minimap rim. OnUpdate converts the
    -- cursor's screen position back into a polar angle relative to the
    -- minimap center, then writes the angle to saved vars.
    btn:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        self:SetScript("OnUpdate", function(self)
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            cx, cy = cx / scale, cy / scale
            local angleRad = math.atan2(cy - my, cx - mx)
            if addon.db then
                addon.db.minimapAngle = math.deg(angleRad)
            end
            UpdateMinimapButtonPosition(self)
        end)
    end)
    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)

    addon.minimapButton = btn
    UpdateMinimapButtonPosition(btn)
end

addon.CreateMinimapButton = CreateMinimapButton
addon.UpdateMinimapButtonPosition = function()
    if addon.minimapButton then
        UpdateMinimapButtonPosition(addon.minimapButton)
    end
end
