----------------------------------------------------------------------
-- DEProfitCalc  -  ui/TabAnalysis.lua
-- Tab 2 (Analysis) builder + refresh functions.
--
-- Owns:
--   * The "Active Batch" flex section: featured next-up panel,
--     embedded materials tracker (progress bar + per-mat table).
--   * The "Save Results" collapsible section.
--   * The hidden secure DE button (DEProfitCalcDEButton) that the
--     configured hotkey clicks. Built once during InitUI.
--   * Refresh* functions: RefreshBatchList, RefreshSummary,
--     RefreshActual, RefreshResultsDiff, RefreshVariance,
--     RefreshSaveSection, plus UpdateDEButton.
--
-- addon.sBatch / addon.rwPanel are populated here so ui/Layout.lua
-- can flex this tab.
----------------------------------------------------------------------

local addon = DEProfitCalc

-- UI spacing constants (mirrors UI.lua's file-locals; only those
-- referenced by Tab 2 construction are repeated here).
local SECTION_GAP = 8
local SPACE_MD    = 10
local SPACE_LG    = 12

-- Backdrops live on addon (core/Constants.lua); aliased to file-locals
-- so the lifted Tab 2 build code reads identically.
local BD_PANEL = addon.BD_PANEL
local BD_INPUT = addon.BD_INPUT

-- Quality colors live on addon (core/Constants.lua).
local QUALITY_COLORS = addon.QUALITY_COLORS

-- Widget builders (ui/Widgets.lua).
local MakeLabel              = addon.UI.MakeLabel
local MakeMatIcon            = addon.UI.MakeMatIcon
local MakeButton             = addon.UI.MakeButton
local MakeTextInput          = addon.UI.MakeTextInput
local MakeSection            = addon.UI.MakeSection
local MakeCollapsibleSection = addon.UI.MakeCollapsibleSection

-- SECTION_WIDTH mirrors UI.lua / ui/Widgets.lua. Only used for the
-- embedded materials tracker's content width below.
local FRAME_WIDTH        = 680
local PANEL_INSET        = 10
local SCROLLBAR_ALLOWANCE = 20
local SECTION_WIDTH = FRAME_WIDTH - PANEL_INSET * 2 - SCROLLBAR_ALLOWANCE

----------------------------------------------------------------------
-- NUMBER TWEEN ENGINE (file-local)
-- Roll numeric labels from their previously-displayed value to the new
-- target (cash-register style) instead of snapping. Only used by
-- RefreshResultsDiff today; lifted here verbatim from UI.lua so the
-- Tab 2 split is self-contained.
----------------------------------------------------------------------
local _numAnims = {}  -- active animations
local _prevNums = {}  -- stable_key -> last target number

local _animTicker = CreateFrame("Frame")
_animTicker:SetScript("OnUpdate", function(_, dt)
    for i = #_numAnims, 1, -1 do
        local a = _numAnims[i]
        a.elapsed = a.elapsed + dt
        if a.elapsed >= a.duration then
            a.label:SetText(a.formatter(a.to))
            table.remove(_numAnims, i)
        else
            local t = a.elapsed / a.duration
            local eased = 1 - (1 - t) ^ 3  -- ease-out cubic
            a.label:SetText(a.formatter(a.from + (a.to - a.from) * eased))
        end
    end
end)

local function AnimateNumber(key, label, toVal, formatter, duration)
    if not label or type(toVal) ~= "number" or not formatter then return end
    duration = duration or 0.6
    local fromVal = _prevNums[key]
    if fromVal == nil or math.abs(toVal - fromVal) < 0.005 then
        label:SetText(formatter(toVal))
        _prevNums[key] = toVal
        return
    end
    for i = #_numAnims, 1, -1 do
        if _numAnims[i].key == key then table.remove(_numAnims, i) end
    end
    label:SetText(formatter(fromVal))  -- seed initial text to avoid flicker
    table.insert(_numAnims, {
        key = key, label = label, from = fromVal, to = toVal,
        elapsed = 0, duration = duration, formatter = formatter,
    })
    _prevNums[key] = toVal
end

----------------------------------------------------------------------
-- featSaveIcon is the Disenchant spell icon; shown as the placeholder
-- on the featured panel when no batch is active. Captured at build
-- time and referenced later by RefreshBatchList.
----------------------------------------------------------------------
local featSaveIcon

----------------------------------------------------------------------
-- Tab 2 builder. Called from addon.InitUI (UI.lua).
-- Single unified section "Active Batch": featured next-up item at top,
-- embedded materials tracker at the bottom. Plus a "Save Results"
-- collapsible section underneath. Positioned dynamically by
-- LayoutTab(2).
----------------------------------------------------------------------
function addon.BuildAnalysisTab(t2, t2sections)
    ---- SECTION: Active Batch (flex - featured + list + materials) ----
    local sBatch = MakeSection(t2, "Active Batch")
    table.insert(t2sections, sBatch)
    addon.sBatch = sBatch

    -- Shared layout constants used by LayoutTab(2)
    addon.FEATURED_HEIGHT = 64
    addon.MATS_PANEL_HEIGHT = 240
    addon.BATCH_LIST_MIN_HEIGHT = 60

    -- Disenchant spell name resolved once and shared by both the featured-icon
    -- secure click and the hidden hotkey button further down.
    local deSpellName
    do
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(addon.DISENCHANT_SPELL_ID)
        if info then
            deSpellName = info.name
        else
            deSpellName = GetSpellInfo and GetSpellInfo(addon.DISENCHANT_SPELL_ID) or "Disenchant"
        end
    end

    ---- Featured item panel (the item currently being disenchanted) ----
    local featPanel = CreateFrame("Frame", nil, sBatch.content, "BackdropTemplate")
    featPanel:SetPoint("TOPLEFT", sBatch.content, "TOPLEFT", 0, 0)
    featPanel:SetPoint("TOPRIGHT", sBatch.content, "TOPRIGHT", 0, 0)
    featPanel:SetHeight(addon.FEATURED_HEIGHT)
    featPanel:SetBackdrop(BD_INPUT)
    featPanel:SetBackdropColor(0.10, 0.10, 0.18, 0.90)
    featPanel:SetBackdropBorderColor(0.30, 0.25, 0.50, 0.85)
    addon.featPanel = featPanel

    local featSaveInfo = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(addon.DISENCHANT_SPELL_ID)
    featSaveIcon = featSaveInfo and featSaveInfo.iconID
        or (select(3, GetSpellInfo and GetSpellInfo(addon.DISENCHANT_SPELL_ID) or addon.DISENCHANT_SPELL_ID))
        or "Interface\\Icons\\INV_Enchant_Disenchant"

    local featIcon = featPanel:CreateTexture(nil, "ARTWORK")
    featIcon:SetSize(36, 36)
    featIcon:SetPoint("LEFT", featPanel, "LEFT", 12, 0)
    featIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    featIcon:SetTexture(featSaveIcon)
    addon.featIcon = featIcon

    -- Secure click target on the featured icon.
    --   * While the batch has a next DE-able item: click casts Disenchant on
    --     it (same macro the hotkey runs). Hover shows that item's tooltip.
    --   * When no item is left: click saves the batch to history. Hover shows
    --     the "Save Results" hint. PreClick sets the macro per current state;
    --     PostClick fires the save when PreClick decided the batch was empty.
    local featSaveBtn = CreateFrame("Button", nil, featPanel, "SecureActionButtonTemplate")
    featSaveBtn:SetSize(42, 42)
    -- Anchor to featPanel (Frame) instead of featIcon (Texture/region) —
    -- protected frames can't anchor to non-frame regions. featIcon sits
    -- at LEFT +12 with size 36, so its center lands at LEFT +30.
    featSaveBtn:SetPoint("CENTER", featPanel, "LEFT", 30, 0)
    featSaveBtn:RegisterForClicks("LeftButtonUp")
    featSaveBtn:SetAttribute("*type1", "macro")
    featSaveBtn:SetAttribute("*macrotext1", "")
    featSaveBtn:SetScript("PreClick", function(self)
        local nextItem = addon.GetNextDEItem()
        if nextItem and nextItem.bag and nextItem.slot then
            self:SetAttribute("*macrotext1",
                string.format("/cast %s\n/use %d %d", deSpellName, nextItem.bag, nextItem.slot))
            self._batchEmpty = false
        else
            self:SetAttribute("*macrotext1", "")
            self._batchEmpty = true
        end
    end)
    featSaveBtn:SetScript("PostClick", function(self)
        if self._batchEmpty then
            addon.SaveResults(nil)
            addon.SwitchTab(3)
        end
    end)
    featSaveBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local idx = addon.featuredIdx
        local item = idx and addon.chardb and addon.chardb.batch and addon.chardb.batch[idx]
        if item and item.itemLink then
            GameTooltip:SetHyperlink(item.itemLink)
        else
            GameTooltip:SetText("Save Results", 1, 0.82, 0)
            GameTooltip:AddLine("Save the current batch report to history.", 0.9, 0.9, 0.9, true)
        end
        GameTooltip:Show()
    end)
    featSaveBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    addon.featSaveBtn = featSaveBtn

    -- Animated glow around the featured icon. Two layers:
    --   1) Slow purple alpha pulse along 4 edge strips (ambient breathing).
    --   2) Four bright sparkle textures that orbit the perimeter clockwise
    --      at staggered phase offsets, emulating the WoW spell-activation
    --      overlay glow (ActionButton_ShowOverlayGlow).
    local GLOW_THICK = 2
    local GLOW_R, GLOW_G, GLOW_B = 0.70, 0.45, 1.00

    local function MakeGlowEdge()
        local tex = featPanel:CreateTexture(nil, "OVERLAY")
        tex:SetColorTexture(GLOW_R, GLOW_G, GLOW_B, 1.0)
        return tex
    end
    local glowTop    = MakeGlowEdge()
    local glowBottom = MakeGlowEdge()
    local glowLeft   = MakeGlowEdge()
    local glowRight  = MakeGlowEdge()

    glowTop:SetHeight(GLOW_THICK)
    glowTop:SetPoint("BOTTOMLEFT",  featIcon, "TOPLEFT",  -GLOW_THICK, 0)
    glowTop:SetPoint("BOTTOMRIGHT", featIcon, "TOPRIGHT",  GLOW_THICK, 0)

    glowBottom:SetHeight(GLOW_THICK)
    glowBottom:SetPoint("TOPLEFT",  featIcon, "BOTTOMLEFT",  -GLOW_THICK, 0)
    glowBottom:SetPoint("TOPRIGHT", featIcon, "BOTTOMRIGHT",  GLOW_THICK, 0)

    glowLeft:SetWidth(GLOW_THICK)
    glowLeft:SetPoint("TOPRIGHT",    featIcon, "TOPLEFT",    0,  GLOW_THICK)
    glowLeft:SetPoint("BOTTOMRIGHT", featIcon, "BOTTOMLEFT", 0, -GLOW_THICK)

    glowRight:SetWidth(GLOW_THICK)
    glowRight:SetPoint("TOPLEFT",    featIcon, "TOPRIGHT",    0,  GLOW_THICK)
    glowRight:SetPoint("BOTTOMLEFT", featIcon, "BOTTOMRIGHT", 0, -GLOW_THICK)

    addon.featIconGlow = { glowTop, glowBottom, glowLeft, glowRight }

    -- Orbiting sparkles
    local ORBITER_COUNT = 4
    local ORBIT_PERIOD  = 2.6   -- seconds per full lap
    local ORBIT_SIZE    = 14
    local ICON_SIZE     = 36
    local ICON_HALF     = ICON_SIZE / 2
    local ORBIT_OFFSET  = GLOW_THICK + 1  -- distance outside the icon edge

    local orbiters = {}
    for i = 1, ORBITER_COUNT do
        local tex = featPanel:CreateTexture(nil, "OVERLAY", nil, 2)
        tex:SetSize(ORBIT_SIZE, ORBIT_SIZE)
        tex:SetTexture("Interface\\Cooldown\\star4")
        tex:SetVertexColor(1.0, 0.85, 0.40, 1.0)  -- warm gold, matches the WoW glow
        tex:SetBlendMode("ADD")
        orbiters[i] = tex
    end
    addon.featIconOrbiters = orbiters

    featPanel:SetScript("OnUpdate", function(self, elapsed)
        -- 1) Slow pulse on edge strips
        self._glowPhase = (self._glowPhase or 0) + elapsed * 2.0
        local a = 0.35 + 0.40 * (0.5 + 0.5 * math.sin(self._glowPhase))
        for _, e in ipairs(addon.featIconGlow) do e:SetAlpha(a) end

        -- 2) Orbit sparkles clockwise around the perimeter
        self._orbitT = ((self._orbitT or 0) + elapsed / ORBIT_PERIOD) % 1.0
        for i = 1, ORBITER_COUNT do
            local t = (self._orbitT + (i - 1) / ORBITER_COUNT) % 1.0
            local p = t * 4  -- 0..4 edge segments
            local xOff, yOff
            if p < 1 then          -- top edge, left -> right
                xOff = -ICON_HALF + p * ICON_SIZE
                yOff =  ICON_HALF + ORBIT_OFFSET
            elseif p < 2 then       -- right edge, top -> bottom
                xOff =  ICON_HALF + ORBIT_OFFSET
                yOff =  ICON_HALF - (p - 1) * ICON_SIZE
            elseif p < 3 then       -- bottom edge, right -> left
                xOff =  ICON_HALF - (p - 2) * ICON_SIZE
                yOff = -ICON_HALF - ORBIT_OFFSET
            else                    -- left edge, bottom -> top
                xOff = -ICON_HALF - ORBIT_OFFSET
                yOff = -ICON_HALF + (p - 3) * ICON_SIZE
            end
            local orb = orbiters[i]
            orb:ClearAllPoints()
            orb:SetPoint("CENTER", featIcon, "CENTER", xOff, yOff)
            -- Subtle per-orbiter twinkle (varies brightness slightly)
            local twk = 0.75 + 0.25 * math.sin(self._glowPhase * 1.5 + i)
            orb:SetAlpha(twk)
        end
    end)

    local featName = featPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    featName:SetFont(addon.FONT_NORMAL, 10, "")
    featName:SetPoint("BOTTOMLEFT", featIcon, "BOTTOMRIGHT", SPACE_LG, 2)
    featName:SetJustifyH("LEFT")
    featName:SetText("No items in batch")
    featName:SetTextColor(0.55, 0.55, 0.65)
    addon.featName = featName

    local featTag = MakeLabel(featPanel, "Next Item:", 9, 0.55, 0.45, 0.80)
    featTag:SetPoint("BOTTOMLEFT", featName, "TOPLEFT", 0, 6)

    local featSub = MakeLabel(featPanel, "", 8, 0.65, 0.65, 0.78)
    featSub:SetPoint("TOPLEFT", featName, "BOTTOMLEFT", 0, -3)
    featSub:SetJustifyH("LEFT")
    featSub:Hide()
    addon.featSub = featSub

    -- Cost / Value / Profit strip on the right
    local featCostLbl = MakeLabel(featPanel, "Cost", 9, 0.50, 0.45, 0.70)
    featCostLbl:SetPoint("TOPRIGHT", featPanel, "TOPRIGHT", -240, -8)
    addon.featCostLbl = featCostLbl
    local featCost = MakeLabel(featPanel, "--", 11, 1, 0.82, 0)
    featCost:SetPoint("TOP", featCostLbl, "BOTTOM", 0, -6)
    addon.featCost = featCost

    local featEVLbl = MakeLabel(featPanel, "Value", 9, 0.50, 0.45, 0.70)
    featEVLbl:SetPoint("TOPRIGHT", featPanel, "TOPRIGHT", -150, -8)
    local featEV = MakeLabel(featPanel, "--", 11, 1, 0.82, 0)
    featEV:SetPoint("TOP", featEVLbl, "BOTTOM", 0, -6)
    addon.featEV = featEV

    local featProfitLbl = MakeLabel(featPanel, "Profit", 9, 0.50, 0.45, 0.70)
    featProfitLbl:SetPoint("TOPRIGHT", featPanel, "TOPRIGHT", -60, -8)
    local featProfit = MakeLabel(featPanel, "--", 12, 0.55, 0.55, 0.65)
    featProfit:SetPoint("TOP", featProfitLbl, "BOTTOM", 0, -6)
    addon.featProfit = featProfit

    local featRmBtn = MakeButton(featPanel, "X", 22, 18, function()
        if addon.featuredIdx then addon.RemoveItem(addon.featuredIdx) end
    end)
    featRmBtn:SetPoint("BOTTOMRIGHT", featPanel, "BOTTOMRIGHT", -6, 6)
    addon.featRmBtn = featRmBtn
    featRmBtn:Hide()

    -- (Compact batch list removed - full list lives on the Input tab.
    --  Materials panel anchors directly below the featured item.)
    addon.batchRows = {}
    addon.batchScrollFrame = nil
    addon.batchListFrame = nil

    --================================================================
    --  EMBEDDED MATERIALS TRACKER (bottom of Active Batch section)
    --  Lives inside sBatch.content; repositioned by LayoutTab(2).
    --================================================================
    local RW_CONTENT_W = SECTION_WIDTH - 24
    local matsInitialY = addon.FEATURED_HEIGHT + SECTION_GAP  -- anchored directly under featured item

    local rw = CreateFrame("Frame", nil, sBatch.content, "BackdropTemplate")
    rw:SetPoint("TOPLEFT", sBatch.content, "TOPLEFT", 0, -matsInitialY)
    rw:SetPoint("TOPRIGHT", sBatch.content, "TOPRIGHT", 0, -matsInitialY)
    rw:SetHeight(addon.MATS_PANEL_HEIGHT)
    rw:SetBackdrop(BD_PANEL)
    rw:SetBackdropColor(0.08, 0.08, 0.16, 0.95)
    rw:SetBackdropBorderColor(0.2, 0.2, 0.4, 0.8)
    addon.rwPanel = rw

    local rwChild = CreateFrame("Frame", nil, rw)
    rwChild:SetPoint("TOPLEFT", rw, "TOPLEFT", SPACE_MD, -SPACE_MD)
    rwChild:SetPoint("TOPRIGHT", rw, "TOPRIGHT", -SPACE_MD, -SPACE_MD)
    rwChild:SetHeight(1)

    local rwY = 0

    -- Snapshot status (auto-managed, no buttons needed)
    addon.snapshotStatusLabel = MakeLabel(rwChild, "", 9, 0.5, 0.5, 0.6)
    addon.snapshotStatusLabel:SetPoint("TOPLEFT", rwChild, "TOPLEFT", 0, -rwY)

    rwY = rwY + 16

    -- Progress bar: shows DE completion (e.g. "45 / 60 DE'd")
    local progressFrame = CreateFrame("Frame", nil, rwChild, "BackdropTemplate")
    progressFrame:SetHeight(20)
    progressFrame:SetPoint("TOPLEFT", rwChild, "TOPLEFT", 0, -rwY)
    progressFrame:SetPoint("RIGHT", rwChild, "RIGHT", 0, 0)
    progressFrame:SetBackdrop(BD_INPUT)
    progressFrame:SetBackdropColor(0.08, 0.08, 0.12, 1.0)
    progressFrame:SetBackdropBorderColor(0.25, 0.25, 0.35, 1.0)

    local progressBar = CreateFrame("StatusBar", nil, progressFrame)
    progressBar:SetPoint("TOPLEFT", progressFrame, "TOPLEFT", 3, -3)
    progressBar:SetPoint("BOTTOMRIGHT", progressFrame, "BOTTOMRIGHT", -3, 3)
    progressBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    progressBar:SetStatusBarColor(0.12, 0.8, 0.0, 0.85)
    progressBar:SetMinMaxValues(0, 1)
    progressBar:SetValue(0)

    local progressText = progressBar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    progressText:SetFont(addon.FONT_NORMAL, 10, "")
    progressText:SetAllPoints(progressBar)
    progressText:SetJustifyH("CENTER")
    progressText:SetJustifyV("MIDDLE")
    progressText:SetTextColor(1, 1, 1)
    progressText:SetText("")

    addon.rwProgressBar = progressBar
    addon.rwProgressFrame = progressFrame
    addon.rwProgressText = progressText
    progressFrame:Hide()

    rwY = rwY + 24

    -- Divider line below progress bar
    local divider1 = rwChild:CreateTexture(nil, "ARTWORK")
    divider1:SetHeight(1)
    divider1:SetPoint("TOPLEFT", rwChild, "TOPLEFT", 0, -rwY)
    divider1:SetPoint("TOPRIGHT", rwChild, "TOPRIGHT", 0, -rwY)
    divider1:SetColorTexture(0.3, 0.3, 0.45, 0.6)
    addon.rwDivider1 = divider1

    rwY = rwY + 6

    -- Unified materials table header
    local matHeader = CreateFrame("Frame", nil, rwChild)
    matHeader:SetHeight(18)
    matHeader:SetPoint("TOPLEFT",  rwChild, "TOPLEFT",  0, -rwY)
    matHeader:SetPoint("TOPRIGHT", rwChild, "TOPRIGHT", 0, -rwY)

    -- Mats table column grid — spread across the full row width.
    -- Mirrors RefreshActual; keep both in sync.
    MakeLabel(matHeader, "Material",  10, 0.5, 0.5, 0.6):SetPoint("LEFT", matHeader, "LEFT",  24, 0)
    MakeLabel(matHeader, "Expected",  10, 0.5, 0.5, 0.6):SetPoint("LEFT", matHeader, "LEFT", 270, 0)
    MakeLabel(matHeader, "Actual",    10, 0.5, 0.5, 0.6):SetPoint("LEFT", matHeader, "LEFT", 350, 0)
    MakeLabel(matHeader, "Exp Value", 10, 0.5, 0.5, 0.6):SetPoint("LEFT", matHeader, "LEFT", 430, 0)
    MakeLabel(matHeader, "Act Value", 10, 0.5, 0.5, 0.6):SetPoint("LEFT", matHeader, "LEFT", 540, 0)

    addon.rwMatContainer = CreateFrame("Frame", nil, rwChild)
    addon.rwMatContainer:SetPoint("TOPLEFT",  matHeader, "BOTTOMLEFT",  0, -2)
    addon.rwMatContainer:SetPoint("TOPRIGHT", matHeader, "BOTTOMRIGHT", 0, -2)
    addon.rwMatContainer:SetHeight(20)
    addon.rwMatRows = {}
    addon.rwMatHeaderY = rwY + 20

    addon.rwDivider2 = nil
    addon.rwSummaryContainer = nil
    addon.rwSummaryLabels = nil

    -- Hidden secure button - triggered through the configured DE hotkey
    -- binding. Shares deSpellName / DISENCHANT_SPELL_ID with the featured-icon
    -- click target above; both build the same /cast macrotext at click time.
    local deBtn = CreateFrame("Button", "DEProfitCalcDEButton", UIParent, "SecureActionButtonTemplate")
    deBtn:SetSize(1, 1)
    deBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
    deBtn:SetAlpha(0)
    deBtn:EnableMouse(false)

    -- No visible text needed - button is keybind-only

    deBtn:SetAttribute("*type1", "macro")
    deBtn:SetAttribute("*macrotext1", "")
    deBtn:RegisterForClicks(GetCVarBool("ActionButtonUseKeyDown") and "LeftButtonDown" or "LeftButtonUp")

    deBtn:SetScript("PreClick", function(self, button)
        local nextItem = addon.GetNextDEItem()
        if nextItem and nextItem.bag and nextItem.slot then
            local macroText = string.format("/cast %s\n/use %d %d", deSpellName, nextItem.bag, nextItem.slot)
            self:SetAttribute("*macrotext1", macroText)
        else
            self:SetAttribute("*macrotext1", "")
        end
    end)

    function addon.UpdateDEButton()
        -- Button is hidden; keybind-only. Nothing to update visually.
    end

    deBtn:RegisterEvent("PLAYER_REGEN_DISABLED")
    deBtn:RegisterEvent("PLAYER_REGEN_ENABLED")
    deBtn:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" then
            addon.UpdateDEButton()
            if addon.mainFrame and addon.mainFrame:IsShown() then
                addon.ApplyDEHotkeyBinding()
            end
        end
    end)

    addon.deBtn = deBtn

    addon.resultsWindow = rw
    addon.rwChild = rwChild

    --================================================================
    --  TAB 2 (cont.): SAVE RESULTS
    --  Collapsible section under Active Batch - lets the user save the
    --  current batch to history at any time, even mid-DE.
    --================================================================
    local sSave = MakeCollapsibleSection(t2, "Save Results", true)
    table.insert(t2sections, sSave)
    addon.sSave = sSave

    local saveLabelTag = MakeLabel(sSave.content, "Name (optional):", 9, 0.55, 0.45, 0.80)
    saveLabelTag:SetPoint("LEFT", sSave.content, "LEFT", 0, 0)

    local saveLabelInput = MakeTextInput(sSave.content, 260)
    saveLabelInput:SetPoint("LEFT", saveLabelTag, "RIGHT", 8, 0)
    addon.saveLabelInput = saveLabelInput

    local saveBtn = MakeButton(sSave.content, "Save Results", 120, 24, function()
        local label = addon.saveLabelInput and addon.saveLabelInput:GetText() or ""
        if label == "" then label = nil end
        addon.SaveResults(label)
        if addon.saveLabelInput then addon.saveLabelInput:SetText("") end
        addon.SwitchTab(3)
    end)
    saveBtn:SetPoint("RIGHT", sSave.content, "RIGHT", 0, 0)
    addon.saveBtn = saveBtn

    sSave:SetContentHeight(32)
end

----------------------------------------------------------------------
-- REFRESH FUNCTIONS
----------------------------------------------------------------------

--- Refresh the featured "Next Up" panel with the first non-completed item.
--- The full batch list lives on the Input tab; the Analysis tab focuses on
--- the single item being disenchanted.
function addon.RefreshBatchList()
    local batch = addon.chardb.batch

    local featuredIdx, featured
    for i, item in ipairs(batch) do
        if not item.completed then
            featuredIdx = i
            featured = item
            break
        end
    end
    addon.featuredIdx = featuredIdx

    local function setGlowVisible(visible)
        if addon.featIconGlow then
            for _, e in ipairs(addon.featIconGlow) do
                if visible then e:Show() else e:Hide() end
            end
        end
        if addon.featIconOrbiters then
            for _, o in ipairs(addon.featIconOrbiters) do
                if visible then o:Show() else o:Hide() end
            end
        end
    end

    if featured and addon.featName then
        setGlowVisible(true)
        local itemTex = featured.texture
        if not itemTex and featured.itemLink and GetItemInfo then
            itemTex = select(10, GetItemInfo(featured.itemLink))
            if itemTex then featured.texture = itemTex end
        end
        addon.featIcon:SetTexture(itemTex or featSaveIcon)

        local qColor = QUALITY_COLORS[featured.quality or 2] or QUALITY_COLORS[2]
        addon.featName:SetText(featured.name or "(unknown)")
        addon.featName:SetTextColor(qColor.r, qColor.g, qColor.b)

        addon.featSub:SetText("")

        -- Cost column: if the item was free (cost=0) and we know who mailed it,
        -- show "From / Sender" instead of a meaningless "0g 00s 00c".
        local cost = featured.cost or 0
        if cost == 0 and featured.sender and featured.sender ~= "" then
            if addon.featCostLbl then addon.featCostLbl:SetText("From") end
            addon.featCost:SetText(featured.sender)
            addon.featCost:SetTextColor(0.70, 0.85, 1.00)
        else
            if addon.featCostLbl then addon.featCostLbl:SetText("Cost") end
            addon.featCost:SetText(addon.FormatGSC(cost))
            addon.featCost:SetTextColor(1, 0.82, 0)
        end

        local itemEV = addon.CalcEVForTable(featured.deTable or addon.DEFAULT_DE_TABLE)
        addon.featEV:SetText(addon.FormatGSC(itemEV))
        addon.featEV:SetTextColor(1, 0.82, 0)

        local diff = itemEV - cost
        local diffColor = diff >= 0 and addon.COLORS.green or addon.COLORS.red
        addon.featProfit:SetText((diff >= 0 and "+" or "") .. addon.FormatGSC(diff))
        addon.featProfit:SetTextColor(diffColor.r, diffColor.g, diffColor.b)

        addon.featRmBtn:Show()
    elseif addon.featName then
        setGlowVisible(true)
        addon.featIcon:SetTexture(featSaveIcon)
        addon.featName:SetText("No items in batch")
        addon.featName:SetTextColor(0.55, 0.55, 0.65)
        addon.featSub:SetText("")
        if addon.featCostLbl then addon.featCostLbl:SetText("Cost") end
        addon.featCost:SetText("--");   addon.featCost:SetTextColor(0.5, 0.5, 0.6)
        addon.featEV:SetText("--");     addon.featEV:SetTextColor(0.5, 0.5, 0.6)
        addon.featProfit:SetText("--"); addon.featProfit:SetTextColor(0.55, 0.55, 0.65)
        addon.featRmBtn:Hide()
    end
end

--- Refresh batch summary - Batch Window Expected vs Actual
function addon.RefreshSummary()
    local s = addon.CalcBatchSummary()
    local a = addon.CalcActualResults()

    -- Optional summary labels (currently not shown in the embedded board)
    local labels = addon.rwSummaryLabels
    if not labels then return end

    -- Expected column
    labels.exp_invested:SetText(addon.FormatGSC(s.totalInvested))
    labels.exp_invested:SetTextColor(1, 1, 1)

    labels.exp_return:SetText(addon.FormatGSC(s.expectedReturn))
    labels.exp_return:SetTextColor(1, 1, 1)

    local expProfColor = s.expectedProfit >= 0 and addon.COLORS.green or addon.COLORS.red
    labels.exp_profit:SetText(addon.FormatGSC(s.expectedProfit))
    labels.exp_profit:SetTextColor(expProfColor.r, expProfColor.g, expProfColor.b)

    local expRoiColor = s.roi >= 0 and addon.COLORS.green or addon.COLORS.red
    labels.exp_roi:SetText(string.format("%.1f%%", s.roi))
    labels.exp_roi:SetTextColor(expRoiColor.r, expRoiColor.g, expRoiColor.b)

    -- Actual column
    labels.act_invested:SetText(addon.FormatGSC(a.invested))
    labels.act_invested:SetTextColor(1, 1, 1)

    labels.act_return:SetText(addon.FormatGSC(a.actualReturn))
    labels.act_return:SetTextColor(1, 1, 1)

    local actProfColor = a.actualProfit >= 0 and addon.COLORS.green or addon.COLORS.red
    labels.act_profit:SetText(addon.FormatGSC(a.actualProfit))
    labels.act_profit:SetTextColor(actProfColor.r, actProfColor.g, actProfColor.b)

    local actRoiColor = a.actualROI >= 0 and addon.COLORS.green or addon.COLORS.red
    labels.act_roi:SetText(string.format("%.1f%%", a.actualROI))
    labels.act_roi:SetTextColor(actRoiColor.r, actRoiColor.g, actRoiColor.b)
end

--- Refresh actual results - now handled by RefreshSummary (side-by-side in Batch Summary)
function addon.RefreshActual()
    -- Actual summary is now part of the Batch Summary section.
    -- Just refresh the summary to update actual data.
    addon.RefreshSummary()
end

--- Refresh the embedded materials board
function addon.RefreshResultsDiff()
    -- Clean up old rows
    for _, row in ipairs(addon.rwMatRows) do
        row:Hide()
        row:SetParent(nil)
    end
    addon.rwMatRows = {}

    local hasSnapshot = addon.chardb and addon.chardb.matSnapshot ~= nil

    -- Update snapshot status
    if hasSnapshot then
        local elapsed = time() - (addon.chardb.matSnapshot.timestamp or 0)
        local mins = math.floor(elapsed / 60)
        if mins < 1 then
            addon.snapshotStatusLabel:SetText("Tracking inventory (just started)")
        else
            addon.snapshotStatusLabel:SetText(string.format("Tracking inventory (%d min)", mins))
        end
        addon.snapshotStatusLabel:SetTextColor(0.12, 1.0, 0.0)
    else
        addon.snapshotStatusLabel:SetText("")
    end

    -- Update progress bar
    local total, remaining = addon.CountRemainingItems()
    local completed = total - remaining
    if total > 0 then
        addon.rwProgressBar:SetMinMaxValues(0, total)
        addon.rwProgressBar:SetValue(completed)
        local pct = math.floor(completed / total * 100)
        addon.rwProgressText:SetText(string.format("%d%% (%d / %d remaining)", pct, remaining, total))
        addon.rwProgressFrame:Show()
    else
        addon.rwProgressFrame:Hide()
        addon.rwProgressText:SetText("")
    end

    -- Get actual counts from snapshot diff or stored actuals
    local actualCounts = {}
    if hasSnapshot then
        local diff = addon.DiffMatInventory()
        for _, matKey in ipairs(addon.ALL_MATS) do
            actualCounts[matKey] = diff[matKey] or 0
            addon.chardb.actualMats[matKey] = actualCounts[matKey]
        end
    else
        for _, matKey in ipairs(addon.ALL_MATS) do
            actualCounts[matKey] = addon.chardb.actualMats[matKey] or 0
        end
    end

    local var = addon.CalcVariance()
    local effectivePrices = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        effectivePrices[matKey] = addon.GetPriceForMat(matKey)
    end

    local contentH = addon.rwMatHeaderY or 130
    local y = 0
    local rowIdx = 0

    for _, matKey in ipairs(addon.ALL_MATS) do
        local m = var.mats[matKey]
        local actual = actualCounts[matKey] or 0
        local expected = m and m.expected or 0

        -- Only show materials with any expected or actual
        if expected > 0.001 or actual > 0 then
            rowIdx = rowIdx + 1

            local row = CreateFrame("Frame", nil, addon.rwMatContainer)
            row:SetHeight(22)
            row:SetPoint("TOPLEFT",  addon.rwMatContainer, "TOPLEFT",  0, -y)
            row:SetPoint("TOPRIGHT", addon.rwMatContainer, "TOPRIGHT", 0, -y)

            -- Alternating row background (stretches full row width)
            if rowIdx % 2 == 0 then
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints()
                bg:SetColorTexture(0.12, 0.12, 0.22, 0.35)
            end

            -- Column grid mirrors the matHeader in BuildAnalysisTab.
            MakeMatIcon(row, matKey, 18):SetPoint("LEFT", row, "LEFT", 0, 0)

            MakeLabel(row, addon.MAT_NAMES[matKey] or matKey, 10, 0.85, 0.85, 0.9)
                :SetPoint("LEFT", row, "LEFT", 24, 0)

            MakeLabel(row, string.format("%.2f", expected), 10, 0.6, 0.6, 0.7)
                :SetPoint("LEFT", row, "LEFT", 270, 0)

            -- Act count keeps the red/green variance indicator
            local actColor = (actual >= expected) and addon.COLORS.green or addon.COLORS.red
            local actLabel = MakeLabel(row, "", 11, actColor.r, actColor.g, actColor.b)
            actLabel:SetPoint("LEFT", row, "LEFT", 350, 0)
            AnimateNumber("mat_" .. matKey .. "_act", actLabel, actual,
                function(v) return tostring(math.floor(v + 0.5)) end)

            -- Value cells: white digits with gold/silver/copper-colored letters
            local expValue = math.floor(expected * effectivePrices[matKey] + 0.5)
            local actValue = actual * effectivePrices[matKey]

            local expValLabel = MakeLabel(row, addon.FormatGSCColored(expValue), 10, 1, 1, 1)
            expValLabel:SetPoint("LEFT", row, "LEFT", 430, 0)

            local actValLabel = MakeLabel(row, "", 10, 1, 1, 1)
            actValLabel:SetPoint("LEFT", row, "LEFT", 540, 0)
            AnimateNumber("mat_" .. matKey .. "_actval", actValLabel, actValue,
                function(v) return addon.FormatGSCColored(math.floor(v + 0.5)) end)

            table.insert(addon.rwMatRows, row)
            y = y + 22
        end
    end

    addon.rwMatContainer:SetHeight(math.max(20, y))
    contentH = contentH + y

    addon.rwChild:SetHeight(contentH + 10)
    if addon.resultsWindow then
        local h = math.max(200, contentH + 24)
        addon.resultsWindow:SetHeight(h)
        -- Keep the layout split in sync so LayoutTab can re-carve space for the list
        addon.MATS_PANEL_HEIGHT = h
    end
    if addon.LayoutTab and addon.activeTab == 2 then
        addon.LayoutTab(2)
    end

    -- Update summary labels
    addon.RefreshSummary()
end

--- Stub for backward compat (variance is now merged into RefreshResultsDiff)
function addon.RefreshVariance() end

--- Enable/disable the Save Results button based on whether there's a batch.
function addon.RefreshSaveSection()
    if not addon.saveBtn then return end
    local s = addon.CalcBatchSummary()
    if s.itemCount == 0 then
        addon.saveBtn:Disable()
    else
        addon.saveBtn:Enable()
    end
end
