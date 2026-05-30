----------------------------------------------------------------------
-- DEProfitCalc  -  ui/TabInput.lua
-- Tab 1 (Input) builder + Tab 1 refresh functions.
--
-- Owns:
--   * Actions section (featured Add Selected panel, Cost/Value/Profit
--     readouts that mirror Active Batch on Tab 2).
--   * Bag Scanner section (scrollable viewport, addon.sBagScan, rows
--     populated by addon.RefreshBagScan).
--   * Material Prices (AH) collapsible section: per-mat GSC inputs in
--     bracket sub-groups, Pull-from-AH / Clear / Rescan / Clear-Batch
--     toolbar, AH-cut checkbox, Last Updated label.
--   * Settings collapsible section: DE hotkey capture buttons +
--     status/help labels and addon.UpdateHotkeySettingsUI.
--   * Refresh* functions: RefreshBagScan, RefreshPriceTimestamp.
--   * Helpers: GetSelectedBagScanCount, UpdateAddSelectedButton,
--     TriggerAddSelectedFlow, LoadPricesIntoUI, RecalcPricesLayout.
--
-- addon.sBagScan / addon.sPrices / addon.sSettings are populated here
-- so ui/Layout.lua can reach them via addon.X. addon.UpdateHotkeySettingsUI
-- is invoked from ui/Hotkey.lua, so its definition must live on addon.X.
----------------------------------------------------------------------

local addon = DEProfitCalc

-- UI spacing constants (mirrors UI.lua's file-locals; only those
-- referenced by Tab 1 construction are repeated here).
local FRAME_WIDTH         = 680
local PANEL_INSET         = 10
local SCROLLBAR_ALLOWANCE = 20
local SECTION_WIDTH       = FRAME_WIDTH - PANEL_INSET * 2 - SCROLLBAR_ALLOWANCE
local SPACE_XXS = 4
local SPACE_XS  = 6
local SPACE_SM  = 8
local SPACE_MD  = 10
local SPACE_LG  = 12

-- Backdrops live on addon (core/Constants.lua); aliased to file-locals
-- so the lifted Tab 1 build code reads identically.
local BD_INPUT       = addon.BD_INPUT
local QUALITY_COLORS = addon.QUALITY_COLORS

-- Widget builders (ui/Widgets.lua).
local MakeLabel              = addon.UI.MakeLabel
local MakeMatIcon            = addon.UI.MakeMatIcon
local MakeItemIcon           = addon.UI.MakeItemIcon
local MakeGSCInput           = addon.UI.MakeGSCInput
local MakeButton             = addon.UI.MakeButton
local MakeIconActionButton   = addon.UI.MakeIconActionButton
local MakeCheckbox           = addon.UI.MakeCheckbox
local MakeSection            = addon.UI.MakeSection
local MakeCollapsibleSection = addon.UI.MakeCollapsibleSection

----------------------------------------------------------------------
-- Tab 1 builder. Called from addon.InitUI in UI.lua.
-- Sections: Actions, Bag Scanner, Material Prices, Settings.
----------------------------------------------------------------------
function addon.BuildInputTab(t1, t1sections)
    ---- SECTION: Actions ----
    -- Mirrors the Active Batch featured panel on Tab 2: an inner stretchy
    -- panel (dual TOPLEFT/TOPRIGHT anchor) with the Disenchant icon on the
    -- left, a title/subtitle block in the middle, and Cost/EV/EP readouts
    -- on the right. This gives the section something to say — and fill —
    -- when the section is stretched horizontally.
    local sActions = MakeSection(t1, "Actions")
    local actContent = sActions.content

    local ACTIONS_PANEL_H = 64

    local actPanel = CreateFrame("Frame", nil, actContent, "BackdropTemplate")
    actPanel:SetPoint("TOPLEFT",  actContent, "TOPLEFT",  0, 0)
    actPanel:SetPoint("TOPRIGHT", actContent, "TOPRIGHT", 0, 0)
    actPanel:SetHeight(ACTIONS_PANEL_H)
    actPanel:SetBackdrop(BD_INPUT)
    actPanel:SetBackdropColor(0.10, 0.10, 0.18, 0.90)
    actPanel:SetBackdropBorderColor(0.30, 0.25, 0.50, 0.85)
    addon.actPanel = actPanel

    local disenchantInfo = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(addon.DISENCHANT_SPELL_ID)
    local disenchantIcon = disenchantInfo and disenchantInfo.iconID
        or (select(3, GetSpellInfo and GetSpellInfo(addon.DISENCHANT_SPELL_ID) or addon.DISENCHANT_SPELL_ID))
        or "Interface\\Icons\\INV_Enchant_Disenchant"

    function addon.TriggerAddSelectedFlow()
        local added = addon.AddSelectedFromScan()
        if added == 0 then
            return 0
        end
        addon.SwitchTab(2)
        addon.RefreshBatchList()
        addon.RefreshSummary()
        if addon.UpdateDEButton then addon.UpdateDEButton() end
        addon.RefreshResultsDiff()
        return added
    end

    local addSelBtn = MakeIconActionButton(actPanel, 36, disenchantIcon, function()
        addon.TriggerAddSelectedFlow()
    end)
    addSelBtn:SetPoint("LEFT", actPanel, "LEFT", SPACE_LG, 0)
    addon.addSelectedBtn = addSelBtn
    addSelBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local count = addon.GetSelectedBagScanCount and addon.GetSelectedBagScanCount() or 0
        GameTooltip:SetText("Add Selected To Batch")
        if count > 0 then
            GameTooltip:AddLine(string.format("%d selected item%s ready to add.", count, count == 1 and "" or "s"), 1, 0.82, 0, true)
        else
            GameTooltip:AddLine("Select items in Bag Scanner first.", 0.7, 0.7, 0.8, true)
        end
        GameTooltip:Show()
    end)
    addSelBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    addon.UpdateAddSelectedButton()

    -- Matching purple pulse + orbiting sparkles for the Disenchant icon
    -- (same aesthetic as the Active Batch featured item).
    do
        local GLOW_THICK = 2
        local GLOW_R, GLOW_G, GLOW_B = 0.70, 0.45, 1.00
        local function edge()
            local t = addSelBtn:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(GLOW_R, GLOW_G, GLOW_B, 1.0)
            return t
        end
        local et, eb, el, er = edge(), edge(), edge(), edge()
        et:SetHeight(GLOW_THICK)
        et:SetPoint("BOTTOMLEFT",  addSelBtn, "TOPLEFT",  -GLOW_THICK, 0)
        et:SetPoint("BOTTOMRIGHT", addSelBtn, "TOPRIGHT",  GLOW_THICK, 0)
        eb:SetHeight(GLOW_THICK)
        eb:SetPoint("TOPLEFT",  addSelBtn, "BOTTOMLEFT",  -GLOW_THICK, 0)
        eb:SetPoint("TOPRIGHT", addSelBtn, "BOTTOMRIGHT",  GLOW_THICK, 0)
        el:SetWidth(GLOW_THICK)
        el:SetPoint("TOPRIGHT",    addSelBtn, "TOPLEFT",    0,  GLOW_THICK)
        el:SetPoint("BOTTOMRIGHT", addSelBtn, "BOTTOMLEFT", 0, -GLOW_THICK)
        er:SetWidth(GLOW_THICK)
        er:SetPoint("TOPLEFT",    addSelBtn, "TOPRIGHT",    0,  GLOW_THICK)
        er:SetPoint("BOTTOMLEFT", addSelBtn, "BOTTOMRIGHT", 0, -GLOW_THICK)
        local edges = { et, eb, el, er }

        local ORBITER_COUNT = 4
        local ORBIT_PERIOD  = 2.6
        local ORBIT_SIZE    = 14
        local SZ = 36
        local HALF = SZ / 2
        local OFF = GLOW_THICK + 1
        local orbs = {}
        for i = 1, ORBITER_COUNT do
            local t = addSelBtn:CreateTexture(nil, "OVERLAY", nil, 2)
            t:SetSize(ORBIT_SIZE, ORBIT_SIZE)
            t:SetTexture("Interface\\Cooldown\\star4")
            t:SetVertexColor(1.0, 0.85, 0.40, 1.0)
            t:SetBlendMode("ADD")
            orbs[i] = t
        end

        addSelBtn:SetScript("OnUpdate", function(self, elapsed)
            self._glowPhase = (self._glowPhase or 0) + elapsed * 2.0
            local a = 0.35 + 0.40 * (0.5 + 0.5 * math.sin(self._glowPhase))
            for _, e in ipairs(edges) do e:SetAlpha(a) end

            self._orbitT = ((self._orbitT or 0) + elapsed / ORBIT_PERIOD) % 1.0
            for i = 1, ORBITER_COUNT do
                local t = (self._orbitT + (i - 1) / ORBITER_COUNT) % 1.0
                local p = t * 4
                local xOff, yOff
                if p < 1 then
                    xOff = -HALF + p * SZ;    yOff =  HALF + OFF
                elseif p < 2 then
                    xOff =  HALF + OFF;       yOff =  HALF - (p - 1) * SZ
                elseif p < 3 then
                    xOff =  HALF - (p - 2) * SZ; yOff = -HALF - OFF
                else
                    xOff = -HALF - OFF;       yOff = -HALF + (p - 3) * SZ
                end
                orbs[i]:ClearAllPoints()
                orbs[i]:SetPoint("CENTER", self, "CENTER", xOff, yOff)
                orbs[i]:SetAlpha(0.75 + 0.25 * math.sin(self._glowPhase * 1.5 + i))
            end
        end)
    end

    -- Middle block: tag + title + subtitle (mirrors Active Batch)
    local actTitle = actPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    actTitle:SetFont(addon.FONT_NORMAL, 10, "")
    actTitle:SetPoint("BOTTOMLEFT", addSelBtn, "BOTTOMRIGHT", SPACE_LG, 2)
    actTitle:SetJustifyH("LEFT")
    actTitle:SetText("No items selected")
    actTitle:SetTextColor(0.55, 0.55, 0.65)
    addon.actTitle = actTitle

    local actTag = MakeLabel(actPanel, "Add Selected:", 9, 0.55, 0.45, 0.80)
    actTag:SetPoint("BOTTOMLEFT", actTitle, "TOPLEFT", 0, 6)

    local actSub = MakeLabel(actPanel, "", 8, 0.65, 0.65, 0.78)
    actSub:SetPoint("TOPLEFT", actTitle, "BOTTOMLEFT", 0, -3)
    actSub:SetJustifyH("LEFT")
    actSub:Hide()
    addon.actSub = actSub

    -- Right-side Cost / Value / Profit strip (column positions match featPanel so
    -- the two tabs share the exact same visual rhythm).
    local actCostLbl = MakeLabel(actPanel, "Cost", 9, 0.50, 0.45, 0.70)
    actCostLbl:SetPoint("TOPRIGHT", actPanel, "TOPRIGHT", -240, -8)
    local actCost = MakeLabel(actPanel, "--", 11, 0.55, 0.55, 0.65)
    actCost:SetPoint("TOP", actCostLbl, "BOTTOM", 0, -6)
    addon.actCost = actCost

    local actEVLbl = MakeLabel(actPanel, "Value", 9, 0.50, 0.45, 0.70)
    actEVLbl:SetPoint("TOPRIGHT", actPanel, "TOPRIGHT", -150, -8)
    local actEV = MakeLabel(actPanel, "--", 11, 0.55, 0.55, 0.65)
    actEV:SetPoint("TOP", actEVLbl, "BOTTOM", 0, -6)
    addon.actEV = actEV

    local actEPLbl = MakeLabel(actPanel, "Profit", 9, 0.50, 0.45, 0.70)
    actEPLbl:SetPoint("TOPRIGHT", actPanel, "TOPRIGHT", -60, -8)
    local actEP = MakeLabel(actPanel, "--", 12, 0.55, 0.55, 0.65)
    actEP:SetPoint("TOP", actEPLbl, "BOTTOM", 0, -6)
    addon.actEP = actEP

    sActions:SetContentHeight(ACTIONS_PANEL_H + SPACE_XXS)

    ---- SECTION: Bag Scanner (scrollable) ----
    -- Actions goes FIRST so it sits above Bag Scanner — matching how
    -- Active Batch is the opening row on the Analysis tab.
    local sBagScan = MakeSection(t1, "Bag Scanner")
    table.insert(t1sections, sActions)
    table.insert(t1sections, sBagScan)

    -- Cap Bag Scanner at 12 visible rows + header + divider + totals row.
    -- Each data row is 22px tall + 4px gap => 26px stride. Header band is
    -- 20 + divider/margin (~6). Totals stripe is a divider (~6) + 20px row.
    -- The section is no longer a flex section; it's a fixed viewport with
    -- the inner scrollbar doing the scrolling.
    local BAG_SCAN_ROW_H         = 22
    local BAG_SCAN_ROW_GAP       = 4
    local BAG_SCAN_VISIBLE_ROWS  = 12
    local BAG_SCAN_HEADER_BAND   = 26  -- header label (20) + divider/margin
    local BAG_SCAN_TOTALS_BAND   = 26  -- divider + 20 totals label + tail
    local BAG_SCAN_BOTTOM_TRIM   = 6
    local BAG_SCAN_HEIGHT =
          BAG_SCAN_HEADER_BAND
        + BAG_SCAN_VISIBLE_ROWS * (BAG_SCAN_ROW_H + BAG_SCAN_ROW_GAP)
        + BAG_SCAN_TOTALS_BAND
        - BAG_SCAN_BOTTOM_TRIM

    addon.BAG_SCAN_ROW_H   = BAG_SCAN_ROW_H
    addon.BAG_SCAN_ROW_GAP = BAG_SCAN_ROW_GAP

    local bagScrollFrame = CreateFrame("ScrollFrame", "DEProfitCalcBagScrollFrame", sBagScan.content)
    bagScrollFrame:SetSize(FRAME_WIDTH - PANEL_INSET * 2 - 16, BAG_SCAN_HEIGHT)
    bagScrollFrame:SetPoint("TOPLEFT", sBagScan.content, "TOPLEFT", 0, 0)

    -- Mousewheel scrolling (no scrollbar widget; just wheel input).
    bagScrollFrame:EnableMouseWheel(true)
    bagScrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local current = self:GetVerticalScroll() or 0
        local maxScroll = self:GetVerticalScrollRange() or 0
        local step = 30
        local target = current - delta * step
        if target < 0 then target = 0 end
        if target > maxScroll then target = maxScroll end
        self:SetVerticalScroll(target)
    end)

    addon.bagScanContainer = CreateFrame("Frame", nil, bagScrollFrame)
    addon.bagScanContainer:SetWidth(FRAME_WIDTH - PANEL_INSET * 2 - 16)
    addon.bagScanContainer:SetHeight(20)
    bagScrollFrame:SetScrollChild(addon.bagScanContainer)

    -- Header & totals dividers are persistent textures repositioned each
    -- scan. They used to be created fresh inside RefreshBagScan, which
    -- leaked stale textures at every prior scan's y-position.
    addon.bagScanHdrDivider = addon.bagScanContainer:CreateTexture(nil, "ARTWORK")
    addon.bagScanHdrDivider:SetHeight(1)
    addon.bagScanHdrDivider:SetColorTexture(0.3, 0.3, 0.45, 0.6)

    addon.bagScanTotDivider = addon.bagScanContainer:CreateTexture(nil, "ARTWORK")
    addon.bagScanTotDivider:SetHeight(1)
    addon.bagScanTotDivider:SetColorTexture(0.3, 0.3, 0.45, 0.6)

    addon.bagScanRows = {}
    addon.sBagScan = sBagScan
    addon.bagScrollFrame = bagScrollFrame
    sBagScan:SetContentHeight(BAG_SCAN_HEIGHT + 4)

    ---- SECTION: Material Prices (AH) — collapsible, collapsed by default ----
    local sPrices = MakeCollapsibleSection(t1, "Material Prices (AH)", true)
    table.insert(t1sections, sPrices)

    addon.priceInputs = {}

    local PRICE_ROW_H = 26
    local PRICE_NAME_W = 150

    -- Helper: build price input rows for a list of mat keys at a given yOffset
    local function BuildPriceRows(parent, matList, startY)
        local yOff = startY
        for _, key in ipairs(matList) do
            local row = CreateFrame("Frame", nil, parent)
            row:SetSize(SECTION_WIDTH - 16, PRICE_ROW_H)
            row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -yOff)

            local icon = MakeMatIcon(row, key, 20)
            icon:SetPoint("LEFT", row, "LEFT", 0, 0)

            local matName = MakeLabel(row, addon.MAT_NAMES[key] or key, 10, 0.7, 0.7, 0.8)
            matName:SetPoint("LEFT", row, "LEFT", 24, 0)
            matName:SetWidth(PRICE_NAME_W)
            matName:SetJustifyH("LEFT")

            local pGold = MakeGSCInput(row, 42, 9999)
            pGold:SetPoint("LEFT", row, "LEFT", PRICE_NAME_W + 28, 0)
            local pGoldLabel = MakeLabel(row, "g", 9, 1, 0.82, 0)
            pGoldLabel:SetPoint("LEFT", pGold, "RIGHT", 2, 0)

            local pSilver = MakeGSCInput(row, 26, 99)
            pSilver:SetPoint("LEFT", pGoldLabel, "RIGHT", 6, 0)
            local pSilverLabel = MakeLabel(row, "s", 9, 0.75, 0.75, 0.75)
            pSilverLabel:SetPoint("LEFT", pSilver, "RIGHT", 2, 0)

            local pCopper = MakeGSCInput(row, 26, 99)
            pCopper:SetPoint("LEFT", pSilverLabel, "RIGHT", 6, 0)
            local pCopperLabel = MakeLabel(row, "c", 9, 0.8, 0.53, 0.27)
            pCopperLabel:SetPoint("LEFT", pCopper, "RIGHT", 2, 0)

            addon.priceInputs[key] = { gold = pGold, silver = pSilver, copper = pCopper }

            local function SavePrice()
                if not addon.db then return end
                local g = pGold:GetNumber()
                local s = pSilver:GetNumber()
                local c = pCopper:GetNumber()
                addon.db.prices[key] = addon.ToCopper(g, s, c)
                addon.RefreshBagScan()
                addon.RefreshBatchList()
                addon.RefreshSummary()
                addon.RefreshResultsDiff()
            end

            for _, box in ipairs({ pGold, pSilver, pCopper }) do
                box:SetScript("OnTextChanged", function(self, userInput)
                    if userInput then SavePrice() end
                end)
                box:SetScript("OnEnterPressed", function(self)
                    self:ClearFocus(); SavePrice()
                end)
                box:SetScript("OnEditFocusLost", function(self) SavePrice() end)
                box:SetScript("OnEscapePressed", function(self)
                    self:ClearFocus(); SavePrice()
                end)
            end

            yOff = yOff + PRICE_ROW_H
        end
        return yOff
    end

    -- ── Sub-group toggle builder ──
    -- Creates a clickable header row with [+]/[-] that shows/hides a container
    -- of price input rows. Returns { headerRow, container, rowsHeight, expanded }
    -- and a function to query current visible height.
    local priceSubGroups = {}

    local function MakePriceSubGroup(parent, label, matList, startExpanded)
        local group = {}
        group.expanded = startExpanded or false
        group.rowsHeight = #matList * PRICE_ROW_H

        -- Header row
        group.headerRow = CreateFrame("Frame", nil, parent)
        group.headerRow:SetSize(SECTION_WIDTH - 16, 18)

        local headerLabel = MakeLabel(group.headerRow, label, 10, 0.63, 0.50, 1.00)
        headerLabel:SetPoint("LEFT", group.headerRow, "LEFT", 0, 0)

        group.toggle = MakeLabel(group.headerRow, group.expanded and "[-]" or "[+]", 10, 0.5, 0.5, 0.6)
        group.toggle:SetPoint("RIGHT", group.headerRow, "RIGHT", 0, 0)

        -- Container for rows
        group.container = CreateFrame("Frame", nil, parent)
        group.container:SetWidth(SECTION_WIDTH - 16)
        group.container:SetHeight(group.rowsHeight)
        if not group.expanded then group.container:Hide() end

        BuildPriceRows(group.container, matList, 0)

        -- Returns the total height this group occupies (header + rows if expanded)
        function group:GetHeight()
            if self.expanded then
                return 20 + self.rowsHeight
            else
                return 20
            end
        end

        group.headerRow:EnableMouse(true)
        group.headerRow:SetScript("OnMouseDown", function()
            group.expanded = not group.expanded
            if group.expanded then
                group.container:Show()
                group.toggle:SetText("[-]")
            else
                group.container:Hide()
                group.toggle:SetText("[+]")
            end
            if addon.RecalcPricesLayout then addon.RecalcPricesLayout() end
        end)

        table.insert(priceSubGroups, group)
        return group
    end

    -- ── Build sub-groups ──
    local grpCloth     = MakePriceSubGroup(sPrices.content, "Cloth",                 addon.CLOTH_MATS,        false)
    local grpOutland   = MakePriceSubGroup(sPrices.content, "Outland (iLvl 66+)",   addon.TBC_MATS,          true)
    local grpVanHigh   = MakePriceSubGroup(sPrices.content, "Vanilla (iLvl 46-65)",  addon.VANILLA_HIGH_MATS, false)
    local grpVanMid2   = MakePriceSubGroup(sPrices.content, "Vanilla (iLvl 36-45)",  addon.VANILLA_MID2_MATS, false)
    local grpVanMid    = MakePriceSubGroup(sPrices.content, "Vanilla (iLvl 26-35)",  addon.VANILLA_MID_MATS,  false)
    local grpVanLow    = MakePriceSubGroup(sPrices.content, "Vanilla (iLvl 5-25)",   addon.VANILLA_LOW_MATS,  false)

    local allPriceGroups = { grpOutland, grpVanHigh, grpVanMid2, grpVanMid, grpVanLow }

    -- Last updated timestamp
    local lastUpdatedLabel = MakeLabel(sPrices.content, "", 9, 0.5, 0.5, 0.6)
    lastUpdatedLabel:SetPoint("RIGHT", sPrices, "RIGHT", -30, 0)
    lastUpdatedLabel:SetPoint("TOP", sPrices, "TOP", 0, -6)
    addon.priceLastUpdatedLabel = lastUpdatedLabel

    -- Toolbar: keep all high-frequency actions on one line, followed by a
    -- divider before the expandable material groups.
    local priceBtnRow = CreateFrame("Frame", nil, sPrices.content)
    priceBtnRow:SetSize(560, 24)

    local PRICE_ACTION_W = 100

    local pullAHBtn = MakeButton(priceBtnRow, "Pull from AH", PRICE_ACTION_W, 22, function()
        addon.PullAHPrices()
        addon.RefreshPriceTimestamp()
        addon.RefreshResultsDiff()
    end)
    pullAHBtn:SetPoint("LEFT", priceBtnRow, "LEFT", 0, 0)

    local clearPricesBtn = MakeButton(priceBtnRow, "Clear Prices", PRICE_ACTION_W, 22, function()
        for _, matKey in ipairs(addon.ALL_MATS) do
            addon.db.prices[matKey] = 0
        end
        for _, matKey in ipairs(addon.CLOTH_MATS or {}) do
            addon.db.prices[matKey] = 0
        end
        addon.LoadPricesIntoUI()
        addon.RefreshBagScan()
        addon.RefreshBatchList()
        addon.RefreshSummary()
        addon.Print("All material prices cleared to 0.")
    end)
    clearPricesBtn:SetPoint("LEFT", pullAHBtn, "RIGHT", 8, 0)

    local scanBtn = MakeButton(priceBtnRow, "Rescan", PRICE_ACTION_W, 22, function()
        local results = addon.ScanBags()
        if #results == 0 then
            addon.Print("No disenchantable equipment (iLvl 51+) found in bags.")
        else
            addon.Print(string.format("Found %d items. Check the Bag Scanner section.", #results))
        end
        addon.RefreshBagScan()
        addon.LayoutTab(1)
    end)
    scanBtn:SetPoint("LEFT", clearPricesBtn, "RIGHT", 8, 0)

    local clearBatchBtn = MakeButton(priceBtnRow, "Clear Batch", PRICE_ACTION_W, 22, function()
        StaticPopup_Show("DEPROFITCALC_CLEAR_BATCH_CONFIRM")
    end)
    clearBatchBtn:SetPoint("LEFT", scanBtn, "RIGHT", 8, 0)

    local ahCutCheckbox = MakeCheckbox(priceBtnRow, 18)
    ahCutCheckbox:SetPoint("LEFT", clearBatchBtn, "RIGHT", 16, 0)
    ahCutCheckbox:SetChecked(addon.db and addon.db.ahCutEnabled or false)
    addon.ahCutCheckbox = ahCutCheckbox

    local ahCutLabel = MakeLabel(priceBtnRow, "AH Cut (5%)", 10, 0.75, 0.75, 0.85)
    ahCutLabel:SetPoint("LEFT", ahCutCheckbox, "RIGHT", 4, 0)

    local priceDivider = sPrices.content:CreateTexture(nil, "ARTWORK")
    priceDivider:SetHeight(1)
    priceDivider:SetColorTexture(0.3, 0.3, 0.45, 0.6)

    local function SaveAhCutSetting(enabled)
        if not addon.db then return end
        addon.db.ahCutEnabled = enabled and true or false
        addon.RefreshBagScan()
        addon.RefreshBatchList()
        addon.RefreshSummary()
        addon.RefreshResultsDiff()
        addon.RefreshHistory()
    end

    ahCutCheckbox:SetScript("OnClick", function(self)
        SaveAhCutSetting(self:GetChecked())
    end)

    -- ── Layout engine for price sub-groups ──
    -- Single toolbar row at top, divider below, bracket sub-groups after that.
    local TOOLBAR_H = 28
    local TOOLBAR_DIVIDER_GAP = 8
    function addon.RecalcPricesLayout()
        priceBtnRow:ClearAllPoints()
        priceBtnRow:SetPoint("TOPLEFT", sPrices.content, "TOPLEFT", 0, 0)

        priceDivider:ClearAllPoints()
        priceDivider:SetPoint("TOPLEFT", sPrices.content, "TOPLEFT", 0, -TOOLBAR_H - TOOLBAR_DIVIDER_GAP)
        priceDivider:SetPoint("TOPRIGHT", sPrices.content, "TOPRIGHT", 0, -TOOLBAR_H - TOOLBAR_DIVIDER_GAP)

        local y = TOOLBAR_H + TOOLBAR_DIVIDER_GAP + 10
        for _, grp in ipairs(allPriceGroups) do
            grp.headerRow:ClearAllPoints()
            grp.headerRow:SetPoint("TOPLEFT", sPrices.content, "TOPLEFT", 0, -y)
            y = y + 20  -- header height

            grp.container:ClearAllPoints()
            grp.container:SetPoint("TOPLEFT", sPrices.content, "TOPLEFT", 0, -y)

            if grp.expanded then
                y = y + grp.rowsHeight
            end
        end

        sPrices:SetContentHeight(y + 8)
    end

    addon.RecalcPricesLayout()
    addon.sPrices = sPrices
    sPrices.scrollToBottomOnExpand = true

    ---- SECTION: Settings — collapsible DE hotkey capture ----
    local sSettings = MakeCollapsibleSection(t1, "Settings", true)
    table.insert(t1sections, sSettings)
    addon.sSettings = sSettings
    sSettings.scrollToBottomOnExpand = true

    local hotkeyBtnRow = CreateFrame("Frame", nil, sSettings.content)
    hotkeyBtnRow:SetSize(320, 24)
    hotkeyBtnRow:SetPoint("TOPLEFT", sSettings.content, "TOPLEFT", 0, 0)

    local hotkeyDivider = sSettings.content:CreateTexture(nil, "ARTWORK")
    hotkeyDivider:SetHeight(1)
    hotkeyDivider:SetColorTexture(0.3, 0.3, 0.45, 0.6)
    hotkeyDivider:SetPoint("TOPLEFT", hotkeyBtnRow, "BOTTOMLEFT", 0, -8)
    hotkeyDivider:SetPoint("TOPRIGHT", sSettings.content, "TOPRIGHT", 0, -32)

    local setHotkeyBtn = MakeButton(hotkeyBtnRow, "Set Hotkey", 90, 22, function()
        addon.StartDEHotkeyCapture()
    end)
    setHotkeyBtn:SetPoint("TOPLEFT", hotkeyBtnRow, "TOPLEFT", 0, 0)
    addon.setHotkeyBtn = setHotkeyBtn

    local confirmHotkeyBtn = MakeButton(hotkeyBtnRow, "Confirm", 82, 22, function()
        addon.ConfirmDEHotkeyCapture()
    end)
    confirmHotkeyBtn:SetPoint("LEFT", setHotkeyBtn, "RIGHT", 8, 0)
    addon.confirmHotkeyBtn = confirmHotkeyBtn

    local cancelHotkeyBtn = MakeButton(hotkeyBtnRow, "Cancel", 82, 22, function()
        addon.CancelDEHotkeyPending()
    end)
    cancelHotkeyBtn:SetPoint("LEFT", confirmHotkeyBtn, "RIGHT", 8, 0)
    addon.cancelHotkeyBtn = cancelHotkeyBtn

    local stopHotkeyBtn = MakeButton(hotkeyBtnRow, "Stop Recording", 120, 22, function()
        addon.StopDEHotkeyCapture()
    end)
    stopHotkeyBtn:SetPoint("LEFT", setHotkeyBtn, "RIGHT", 8, 0)
    addon.stopHotkeyBtn = stopHotkeyBtn

    local hotkeyStatus = MakeLabel(sSettings.content, "", 10, 1, 0.82, 0)
    hotkeyStatus:SetPoint("TOPLEFT", hotkeyDivider, "BOTTOMLEFT", 0, -10)
    addon.hotkeyStatus = hotkeyStatus

    local hotkeyHelp = MakeLabel(sSettings.content, "", 9, 0.65, 0.65, 0.78)
    hotkeyHelp:SetPoint("TOPLEFT", hotkeyStatus, "BOTTOMLEFT", 0, -6)
    hotkeyHelp:SetJustifyH("LEFT")
    addon.hotkeyHelp = hotkeyHelp

    addon.UpdateHotkeySettingsUI()
    sSettings:SetContentHeight(88)
end

----------------------------------------------------------------------
-- HOTKEY SETTINGS UI SYNC
-- Called from ui/Hotkey.lua's capture lifecycle (Start/Confirm/Cancel/
-- Stop) and from the main frame's OnShow handler in UI.lua.
----------------------------------------------------------------------
function addon.UpdateHotkeySettingsUI()
    if not addon.hotkeyStatus then
        return
    end

    addon.hotkeyCapture = addon.hotkeyCapture or { mode = "idle", pendingKey = nil }
    local capture = addon.hotkeyCapture
    local currentKey = addon.GetConfiguredDEHotkey()
    local currentText = addon.FormatHotkeyForDisplay(currentKey)

    if capture.mode == "recording" then
        addon.hotkeyStatus:SetText("Current DE hotkey: " .. currentText)
        addon.hotkeyHelp:SetText("Press a key for Disenchant Next.")
        addon.setHotkeyBtn:Hide()
        addon.confirmHotkeyBtn:Hide()
        addon.cancelHotkeyBtn:Hide()
        addon.stopHotkeyBtn:Show()
    elseif capture.mode == "pending" and capture.pendingKey then
        addon.hotkeyStatus:SetText("Pending DE hotkey: " .. addon.FormatHotkeyForDisplay(capture.pendingKey))
        addon.hotkeyHelp:SetText("Confirm to save it, or cancel to capture another key.")
        addon.setHotkeyBtn:Hide()
        addon.confirmHotkeyBtn:Show()
        addon.cancelHotkeyBtn:Show()
        addon.stopHotkeyBtn:Hide()
    else
        addon.hotkeyStatus:SetText("Current DE hotkey: " .. currentText)
        addon.hotkeyHelp:SetText("Click Set Hotkey, then press the key you want to use.")
        addon.setHotkeyBtn:Show()
        addon.confirmHotkeyBtn:Hide()
        addon.cancelHotkeyBtn:Hide()
        addon.stopHotkeyBtn:Hide()
    end
end

----------------------------------------------------------------------
-- ADD-SELECTED HELPERS
----------------------------------------------------------------------

function addon.GetSelectedBagScanCount()
    local count = 0
    if not addon.bagScanResults then
        return 0
    end
    for _, item in ipairs(addon.bagScanResults) do
        if item.selected then
            count = count + 1
        end
    end
    return count
end

function addon.UpdateAddSelectedButton()
    local btn = addon.addSelectedBtn
    if not btn then
        return
    end

    local count = addon.GetSelectedBagScanCount()
    local enabled = count > 0

    btn.countText:SetText(enabled and tostring(count) or "")
    btn.countBg:SetShown(enabled)
    btn.glowActive = enabled
    btn.glow:SetVertexColor(1, 0.82, 0.1)

    if enabled then
        btn.icon:SetDesaturated(false)
        btn.icon:SetVertexColor(1, 1, 1)
        btn:SetBackdropBorderColor(0.75, 0.62, 0.14, 1)
    else
        btn.icon:SetDesaturated(true)
        btn.icon:SetVertexColor(0.55, 0.55, 0.55)
        btn:SetBackdropBorderColor(0.25, 0.25, 0.4, 0.85)
    end

    -- Roll up selection totals into the Actions panel readouts. Each bag
    -- scan row stashes _cost/_ev/_ep during RefreshBagScan, so we can
    -- re-aggregate here cheaply without touching the scan itself.
    if addon.actTitle then
        local selCost, selEV, selEP = 0, 0, 0
        local selWithCost = 0
        local selectedCount = 0
        if addon.bagScanResults then
            for _, item in ipairs(addon.bagScanResults) do
                if item.selected then
                    selectedCount = selectedCount + 1
                    selEV = selEV + (item._ev or 0)
                    if item._hasCost then
                        selCost = selCost + (item._cost or 0)
                        selEP = selEP + (item._ep or 0)
                        selWithCost = selWithCost + 1
                    end
                end
            end
        end

        if enabled then
            addon.actTitle:SetText(string.format(
                "%d item%s ready to disenchant", count, count == 1 and "" or "s"))
            addon.actTitle:SetTextColor(1, 0.82, 0)
            addon.actSub:SetText("")
        else
            addon.actTitle:SetText("No items selected")
            addon.actTitle:SetTextColor(0.55, 0.55, 0.65)
            addon.actSub:SetText("")
        end

        local hasAnySelectedCost = enabled and selWithCost > 0

        -- Cost readout
        if hasAnySelectedCost then
            addon.actCost:SetText(addon.FormatGSC(selCost))
            if selWithCost == selectedCount then
                addon.actCost:SetTextColor(1, 0.82, 0)
            else
                addon.actCost:SetTextColor(0.85, 0.72, 0.20)
            end
        else
            addon.actCost:SetText("--")
            addon.actCost:SetTextColor(0.55, 0.55, 0.65)
        end

        -- EV readout
        if enabled then
            addon.actEV:SetText(addon.FormatGSC(selEV))
            addon.actEV:SetTextColor(1, 0.82, 0)
        else
            addon.actEV:SetText("--")
            addon.actEV:SetTextColor(0.55, 0.55, 0.65)
        end

        -- Profit readout — based on the selected items with known costs
        if hasAnySelectedCost then
            local epC = selEP >= 0 and addon.COLORS.green or addon.COLORS.red
            addon.actEP:SetText((selEP >= 0 and "+" or "") .. addon.FormatGSC(selEP))
            addon.actEP:SetTextColor(epC.r, epC.g, epC.b)
        else
            addon.actEP:SetText("--")
            addon.actEP:SetTextColor(0.55, 0.55, 0.65)
        end
    end
end

----------------------------------------------------------------------
-- DATA → UI SYNC
----------------------------------------------------------------------

function addon.LoadPricesIntoUI()
    local function loadKey(key)
        if addon.priceInputs[key] then
            local p = addon.db.prices[key] or 0
            local g, s, c = addon.FromCopper(p)
            addon.priceInputs[key].gold:SetNumber(g)
            addon.priceInputs[key].silver:SetNumber(s)
            addon.priceInputs[key].copper:SetNumber(c)
        end
    end
    for _, key in ipairs(addon.ALL_MATS) do loadKey(key) end
    for _, key in ipairs(addon.CLOTH_MATS or {}) do loadKey(key) end
    if addon.ahCutCheckbox then
        addon.ahCutCheckbox:SetChecked(addon.db and addon.db.ahCutEnabled or false)
    end
end

----------------------------------------------------------------------
-- REFRESH FUNCTIONS
----------------------------------------------------------------------

function addon.RefreshPriceTimestamp()
    if not addon.priceLastUpdatedLabel then return end
    local ts = addon.db and addon.db.priceLastUpdated
    local modeText = (addon.db and addon.db.ahCutEnabled) and "Net of 5% cut" or ""
    if ts then
        local text = "Updated: " .. date("%m/%d %H:%M", ts)
        if modeText ~= "" then
            text = text .. " | " .. modeText
        end
        addon.priceLastUpdatedLabel:SetText(text)
    else
        addon.priceLastUpdatedLabel:SetText(modeText ~= "" and ("Mode: " .. modeText) or "")
    end
end

--- Refresh bag scan results panel
function addon.RefreshBagScan()
    -- Clear existing rows
    for _, row in ipairs(addon.bagScanRows) do
        row:Hide()
        row:SetParent(nil)
    end
    addon.bagScanRows = {}

    -- Hide persistent dividers; the data path re-anchors and shows them.
    if addon.bagScanHdrDivider then addon.bagScanHdrDivider:Hide() end
    if addon.bagScanTotDivider then addon.bagScanTotDivider:Hide() end

    local results = addon.bagScanResults
    if not results or #results == 0 then
        local emptyRow = CreateFrame("Frame", nil, addon.bagScanContainer)
        emptyRow:SetSize(460, 20)
        emptyRow:SetPoint("TOPLEFT", addon.bagScanContainer, "TOPLEFT", 0, 0)

        MakeLabel(emptyRow, "No disenchantable items in bags. Click 'Rescan' if bag contents changed.",
            10, 0.5, 0.5, 0.6):SetPoint("LEFT", emptyRow, "LEFT", 0, 0)

        table.insert(addon.bagScanRows, emptyRow)
        addon.bagScanContainer:SetHeight(24)
        addon.UpdateAddSelectedButton()
        return
    end

    local y = 0
    local scanState = { offsets = {} }

    -- Column grid — spread across the full 644px row width (FRAME_WIDTH 680
    -- minus PANEL_INSET 2*10 minus SCROLLBAR_ALLOWANCE 16). Sel owns 0..18,
    -- icon 22..40, Name flows from 46 with ~270px width (fits the longest
    -- TBC green names), then numeric columns sized to their content with
    -- generous trailing room so the % column doesn't clip at the right edge.
    local COL_CHECK = 0
    local COL_ICON  = 22
    local COL_NAME  = 46
    local COL_COST  = 315
    local COL_EV    = 390
    local COL_EP    = 470
    local COL_PCT   = 560

    -- Header row — full-width anchor + size 10 muted-purple labels match
    -- the mats table on the Analysis tab.
    local headerRow = CreateFrame("Frame", nil, addon.bagScanContainer)
    headerRow:SetHeight(18)
    headerRow:SetPoint("TOPLEFT",  addon.bagScanContainer, "TOPLEFT",  0, 0)
    headerRow:SetPoint("TOPRIGHT", addon.bagScanContainer, "TOPRIGHT", 0, 0)

    MakeLabel(headerRow, "Sel",  10, 0.5, 0.5, 0.6):SetPoint("LEFT", headerRow, "LEFT", COL_CHECK, 0)
    MakeLabel(headerRow, "Item", 10, 0.5, 0.5, 0.6):SetPoint("LEFT", headerRow, "LEFT", COL_NAME,  0)
    MakeLabel(headerRow, "Cost",   10, 0.5, 0.5, 0.6):SetPoint("LEFT", headerRow, "LEFT", COL_COST,  0)
    MakeLabel(headerRow, "Value",  10, 0.5, 0.5, 0.6):SetPoint("LEFT", headerRow, "LEFT", COL_EV,    0)
    MakeLabel(headerRow, "Profit", 10, 0.5, 0.5, 0.6):SetPoint("LEFT", headerRow, "LEFT", COL_EP,    0)
    MakeLabel(headerRow, "%",    10, 0.5, 0.5, 0.6):SetPoint("LEFT", headerRow, "LEFT", COL_PCT,   0)

    table.insert(addon.bagScanRows, headerRow)
    y = y + 20

    -- Header divider (persistent texture; re-anchored each scan).
    addon.bagScanHdrDivider:ClearAllPoints()
    addon.bagScanHdrDivider:SetPoint("TOPLEFT",  addon.bagScanContainer, "TOPLEFT",  0, -y + 2)
    addon.bagScanHdrDivider:SetPoint("TOPRIGHT", addon.bagScanContainer, "TOPRIGHT", 0, -y + 2)
    addon.bagScanHdrDivider:Show()

    local totalCost, totalEV, totalEP = 0, 0, 0
    local costKnown = 0  -- how many items have tracked costs

    for i, item in ipairs(results) do
        local row = CreateFrame("Frame", nil, addon.bagScanContainer)
        row:SetHeight(22)
        row:SetPoint("TOPLEFT",  addon.bagScanContainer, "TOPLEFT",  0, -y)
        row:SetPoint("TOPRIGHT", addon.bagScanContainer, "TOPRIGHT", 0, -y)

        -- Alternating row background — stretches the full row because of the
        -- dual TOPLEFT/TOPRIGHT anchor above.
        if i % 2 == 0 then
            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            bg:SetColorTexture(0.12, 0.12, 0.22, 0.35)
        end

        -- Checkbox (unchanged — the user asked to keep this)
        local cb = MakeCheckbox(row, 18)
        cb:SetPoint("LEFT", row, "LEFT", COL_CHECK, 0)
        cb:SetChecked(item.selected)
        cb:SetScript("OnClick", function(self)
            item.selected = self:GetChecked()
            addon.UpdateAddSelectedButton()
        end)

        -- Item icon — uses the texture captured during ScanBags and shows
        -- the full item tooltip on hover (itemLink-driven).
        MakeItemIcon(row, item.texture, item.itemLink, 18)
            :SetPoint("LEFT", row, "LEFT", COL_ICON, 0)

        -- Item name — color by quality
        local qColor = QUALITY_COLORS[item.quality] or QUALITY_COLORS[2]
        local nameText = MakeLabel(row, item.name, 10, qColor.r, qColor.g, qColor.b)
        nameText:SetPoint("LEFT", row, "LEFT", COL_NAME, 0)
        nameText:SetWidth(COL_COST - COL_NAME - 4)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)

        -- Cost — AH/COD tracked purchase price (AH buyout or COD)
        local cachedCost = addon.GetTrackedPurchaseCost(item, scanState)

        local costStr = cachedCost and cachedCost > 0
            and addon.FormatGSC(cachedCost) or "—"
        local costColor
        if cachedCost and cachedCost > 0 then
            costColor = { r = 1, g = 0.82, b = 0 }  -- gold for AH/COD tracked
        else
            costColor = { r = 0.5, g = 0.5, b = 0.6 }  -- grey for unknown
        end
        MakeLabel(row, costStr, 10, costColor.r, costColor.g, costColor.b)
            :SetPoint("LEFT", row, "LEFT", COL_COST, 0)

        -- EV for this item's table
        local ev = addon.CalcEVForTable(item.deTable)
        MakeLabel(row, addon.FormatGSC(ev), 10, 1, 0.82, 0)
            :SetPoint("LEFT", row, "LEFT", COL_EV, 0)

        -- EP (Expected Profit = EV - Cost)
        local costVal = (cachedCost and cachedCost > 0) and cachedCost or 0
        local ep = ev - costVal
        local epColor = ep >= 0 and addon.COLORS.green or addon.COLORS.red
        local epStr = costVal > 0
            and ((ep >= 0 and "+" or "") .. addon.FormatGSC(ep)) or "—"
        local epC = costVal > 0 and epColor or { r = 0.5, g = 0.5, b = 0.6 }
        MakeLabel(row, epStr, 10, epC.r, epC.g, epC.b)
            :SetPoint("LEFT", row, "LEFT", COL_EP, 0)

        -- % (ROI = EP / Cost * 100)
        local pctStr, pctColor
        if costVal > 0 then
            local pct = ep / costVal * 100
            pctStr = string.format("%+.0f%%", pct)
            pctColor = pct >= 0 and addon.COLORS.green or addon.COLORS.red
        else
            pctStr = "—"
            pctColor = { r = 0.5, g = 0.5, b = 0.6 }
        end
        MakeLabel(row, pctStr, 10, pctColor.r, pctColor.g, pctColor.b)
            :SetPoint("LEFT", row, "LEFT", COL_PCT, 0)

        -- Stash computed per-item totals so UpdateAddSelectedButton can
        -- re-aggregate the selected subset without recomputing.
        item._cost = (cachedCost and cachedCost > 0) and cachedCost or 0
        item._ev   = ev
        item._ep   = ep
        item._hasCost = cachedCost and cachedCost > 0

        -- Accumulate totals
        totalEV = totalEV + ev
        if cachedCost and cachedCost > 0 then
            totalCost = totalCost + cachedCost
            totalEP = totalEP + ep
            costKnown = costKnown + 1
        end

        table.insert(addon.bagScanRows, row)
        -- Stride = row height + 4px gap so rows breathe vertically.
        y = y + (addon.BAG_SCAN_ROW_H or 22) + (addon.BAG_SCAN_ROW_GAP or 4)
    end

    -- Totals row — thin divider above, then full-width totals that line up
    -- with the column grid used by the data rows. Divider is persistent.
    y = y + 4
    addon.bagScanTotDivider:ClearAllPoints()
    addon.bagScanTotDivider:SetPoint("TOPLEFT",  addon.bagScanContainer, "TOPLEFT",  0, -y + 2)
    addon.bagScanTotDivider:SetPoint("TOPRIGHT", addon.bagScanContainer, "TOPRIGHT", 0, -y + 2)
    addon.bagScanTotDivider:Show()
    y = y + 2

    local totalsRow = CreateFrame("Frame", nil, addon.bagScanContainer)
    totalsRow:SetHeight(20)
    totalsRow:SetPoint("TOPLEFT",  addon.bagScanContainer, "TOPLEFT",  0, -y)
    totalsRow:SetPoint("TOPRIGHT", addon.bagScanContainer, "TOPRIGHT", 0, -y)

    MakeLabel(totalsRow, string.format("Total (%d items)", #results), 10, 0.8, 0.8, 0.9)
        :SetPoint("LEFT", totalsRow, "LEFT", COL_NAME, 0)

    -- Total Cost
    local hasAnyBatchCost = costKnown > 0
    local hasFullBatchCost = #results > 0 and costKnown == #results
    local totalCostColor = hasFullBatchCost and { r = 1, g = 0.82, b = 0 } or { r = 0.85, g = 0.72, b = 0.20 }
    local tcStr = hasAnyBatchCost and addon.FormatGSC(totalCost) or "—"
    MakeLabel(totalsRow, tcStr, 10, totalCostColor.r, totalCostColor.g, totalCostColor.b)
        :SetPoint("LEFT", totalsRow, "LEFT", COL_COST, 0)

    -- Total EV
    MakeLabel(totalsRow, addon.FormatGSC(totalEV), 10, 1, 0.82, 0)
        :SetPoint("LEFT", totalsRow, "LEFT", COL_EV, 0)

    -- Total Profit
    if hasAnyBatchCost then
        local epTotColor = totalEP >= 0 and addon.COLORS.green or addon.COLORS.red
        MakeLabel(totalsRow, (totalEP >= 0 and "+" or "") .. addon.FormatGSC(totalEP),
            10, epTotColor.r, epTotColor.g, epTotColor.b)
            :SetPoint("LEFT", totalsRow, "LEFT", COL_EP, 0)
    else
        MakeLabel(totalsRow, "—", 10, 0.5, 0.5, 0.6)
            :SetPoint("LEFT", totalsRow, "LEFT", COL_EP, 0)
    end

    -- Total %
    if hasFullBatchCost and totalCost > 0 then
        local totalPct = totalEP / totalCost * 100
        local pctTotColor = totalPct >= 0 and addon.COLORS.green or addon.COLORS.red
        MakeLabel(totalsRow, string.format("%+.0f%%", totalPct),
            10, pctTotColor.r, pctTotColor.g, pctTotColor.b)
            :SetPoint("LEFT", totalsRow, "LEFT", COL_PCT, 0)
    else
        MakeLabel(totalsRow, "—", 10, 0.5, 0.5, 0.6)
            :SetPoint("LEFT", totalsRow, "LEFT", COL_PCT, 0)
    end

    table.insert(addon.bagScanRows, totalsRow)
    y = y + 24

    addon.bagScanContainer:SetHeight(y)
    -- Section height stays fixed (scrollable), just update scroll child
    addon.UpdateAddSelectedButton()
    addon.LayoutTab(1)
end
