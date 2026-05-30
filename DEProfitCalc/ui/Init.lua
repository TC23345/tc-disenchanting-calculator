----------------------------------------------------------------------
-- DEProfitCalc  –  ui/Init.lua
-- UI orchestrator: addon.InitUI builds the main frame, tab strip,
-- close button, OnShow/OnHide/OnKeyDown handlers, and the dynamic
-- UpdateMainFrameSizing wired to OnSizeChanged. SwitchTab(idx) is
-- defined here too. Per-tab construction is delegated to
-- ui/TabInput.lua, ui/TabAnalysis.lua, and ui/TabResults.lua.
-- Also exposes addon.ShowMainWindow (slash-command entry point),
-- addon.LoadActualIntoUI (mat-input hydration bookend), and the
-- addon.RefreshUI master refresh that fan-outs into every Refresh*
-- function across the UI files.
-- TBC Anniversary uses modern 10.x client — needs BackdropTemplate + 3-arg SetFont.
----------------------------------------------------------------------

local addon = DEProfitCalc

-- UI constants
local FRAME_WIDTH  = 680
local FRAME_HEIGHT = 640
local PANEL_INSET  = 10
local TAB_HEIGHT   = 26
-- RESULTS_PAGE_SIZE moved to ui/TabResults.lua.
local SPACE_XXS = 4
local SPACE_LG = 12
local FRAME_CHROME_INSET = SPACE_LG
local FRAME_EDGE_INSET = SPACE_XXS
local TAB_STRIP_WIDTH = FRAME_CHROME_INSET * 2
local TAB_BUTTON_GAP = SPACE_XXS
local CONTENT_BOTTOM_INSET = PANEL_INSET
local SCROLLBAR_ALLOWANCE = 20

-- StaticPopupDialogs registrations live in ui/Widgets.lua.

-- Backdrops live in core/Constants.lua. Only BD_MAIN/BD_TAB are used by
-- the main frame + tab strip below; BD_PANEL/BD_INPUT/QUALITY_COLORS are
-- consumed inside per-tab builders.
local BD_MAIN = addon.BD_MAIN
local BD_TAB  = addon.BD_TAB

-- Widget builders live in ui/Widgets.lua. The orchestrator only needs
-- MakeLabel for the title; per-tab builders alias the rest themselves.
local MakeLabel = addon.UI.MakeLabel

local SECTION_WIDTH = FRAME_WIDTH - PANEL_INSET * 2 - SCROLLBAR_ALLOWANCE  -- mirrors ui/Widgets.lua

-- Minimap button (addon.CreateMinimapButton, addon.UpdateMinimapButtonPosition,
-- addon.minimapButton) lives in ui/Minimap.lua. It's created on demand from
-- core/Bootstrap.lua's ADDON_LOADED handler after UI init runs.

-- DE hotkey capture system lives in ui/Hotkey.lua. The Settings section UI
-- (Set/Confirm/Cancel/Stop buttons, status/help labels, and
-- addon.UpdateHotkeySettingsUI) lives in ui/TabInput.lua.

----------------------------------------------------------------------
-- MAIN UI INIT
----------------------------------------------------------------------

function addon.InitUI()
    if addon.mainFrame then return end

    ---------- Main container frame ----------
    local f = CreateFrame("Frame", "DEProfitCalcFrame", UIParent, "BackdropTemplate")
    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -100)
    f:SetBackdrop(BD_MAIN)
    f:SetBackdropColor(0.06, 0.06, 0.1, 0.97)
    f:SetBackdropBorderColor(0.4, 0.3, 0.6, 1.0)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("MEDIUM")
    f:SetFrameLevel(10)
    f:SetResizable(false)
    f:SetPropagateKeyboardInput(true)   -- let keyboard input pass through to chat
    f:EnableKeyboard(true)
    f:SetScript("OnShow", function()
        f:EnableKeyboard(true)
        f:SetPropagateKeyboardInput(true)
        addon.ApplyDEHotkeyBinding()
        -- Reopening the window discards any in-progress batch — every open
        -- starts a fresh flow on the Input tab.
        if addon.chardb and addon.chardb.batch and #addon.chardb.batch > 0
           and addon.ClearBatch then
            addon.ClearBatch()
        end
        if addon.SwitchTab then addon.SwitchTab(1) end
        -- Auto-scan bags on every open so the Bag Scanner is always fresh.
        if addon.ScanBags then addon.ScanBags() end
        if addon.RefreshBagScan then addon.RefreshBagScan() end
        if addon.LayoutTab then addon.LayoutTab(1) end
        if addon.UpdateHotkeySettingsUI then addon.UpdateHotkeySettingsUI() end
    end)
    f:SetScript("OnHide", function()
        if addon.hotkeyCapture and addon.hotkeyCapture.mode ~= "idle" then
            addon.StopDEHotkeyCapture(true)
        end
        if not InCombatLockdown() then
            ClearOverrideBindings(f)
        end
        -- Closing mid-batch with actual DE results recorded? Offer to save
        -- before the next /de open auto-clears the batch.
        local batch = addon.chardb and addon.chardb.batch
        local actual = addon.chardb and addon.chardb.actualMats
        if batch and #batch > 0 and actual then
            local hasProgress = false
            for _, qty in pairs(actual) do
                if (qty or 0) > 0 then hasProgress = true break end
            end
            if hasProgress then
                StaticPopup_Show("DEPROFITCALC_SAVE_ON_CLOSE_CONFIRM")
            end
        end
    end)
    f:SetScript("OnKeyDown", function(self, key)
        local capture = addon.hotkeyCapture
        if addon.HandleDEHotkeyCapture and capture and capture.mode == "recording" then
            self:SetPropagateKeyboardInput(false)
            addon.HandleDEHotkeyCapture(key)
            return
        end
        -- Default to letting other keypresses through so chat / system
        -- bindings still work; the DE hotkey itself is handled below.
        self:SetPropagateKeyboardInput(true)
        if addon.activeTab == 1 and addon.CurrentKeyMatchesConfiguredHotkey(key) then
            -- Tab 1 hotkey shortcut: add the scanner's selected items and
            -- switch to Analysis. ApplyDEHotkeyBinding (via SwitchTab(2))
            -- then disables this OnKeyDown handler and routes subsequent
            -- presses straight to the DEProfitCalcDEButton secure click.
            if addon.TriggerAddSelectedFlow then
                addon.TriggerAddSelectedFlow()
            end
        end
    end)
    f:Hide()                             -- start hidden; /de toggles it open

    addon.mainFrame = f

    ---------- Title ----------
    local title = MakeLabel(f, "TC's Disenchanting Profit Calculator", 14,
        addon.COLORS.gold.r, addon.COLORS.gold.g, addon.COLORS.gold.b)
    title:SetPoint("TOP", f, "TOP", 0, -FRAME_CHROME_INSET)

    ---------- Close button ----------
    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -FRAME_EDGE_INSET, -FRAME_EDGE_INSET)

    ---------- Tab system ----------
    local TAB_NAMES = { "Input", "Analysis", "Results" }
    local tabButtons = {}
    local tabFrames = {}
    addon.tabFrames = tabFrames
    addon.activeTab = 1

    local tabBarY = -38
    local tabWidth = (FRAME_WIDTH - TAB_STRIP_WIDTH) / #TAB_NAMES

    for i, tabName in ipairs(TAB_NAMES) do
        -- Tab button
        local tab = CreateFrame("Button", nil, f, "BackdropTemplate")
        tab:SetSize(tabWidth - TAB_BUTTON_GAP, TAB_HEIGHT)
        tab:SetPoint("TOPLEFT", f, "TOPLEFT", FRAME_CHROME_INSET + (i - 1) * tabWidth, tabBarY)
        tab:SetBackdrop(BD_TAB)

        local tabLabel = tab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        tabLabel:SetFont(addon.FONT_NORMAL, 10, "")
        tabLabel:SetPoint("CENTER", tab, "CENTER", 0, 0)
        tabLabel:SetText(tabName)
        tab.label = tabLabel

        tab:SetScript("OnClick", function()
            addon.SwitchTab(i)
        end)

        tabButtons[i] = tab

        -- Tab content: scroll frame wrapping a child for section layout
        local scrollFrame
        if i == 1 then
            scrollFrame = CreateFrame("ScrollFrame", "DEProfitCalcInputScrollFrame", f, "UIPanelScrollFrameTemplate")
            scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PANEL_INSET, tabBarY - TAB_HEIGHT - SPACE_XXS)
            scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(PANEL_INSET + 18), CONTENT_BOTTOM_INSET)
        else
            scrollFrame = CreateFrame("ScrollFrame", nil, f)
            scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", PANEL_INSET, tabBarY - TAB_HEIGHT - SPACE_XXS)
            scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PANEL_INSET, CONTENT_BOTTOM_INSET)
        end

        local scrollChild = CreateFrame("Frame", nil, scrollFrame)
        scrollChild:SetWidth(SECTION_WIDTH)
        scrollChild:SetHeight(1)  -- will be sized by LayoutTab
        scrollFrame:SetScrollChild(scrollChild)

        tabFrames[i] = {
            scrollFrame = scrollFrame,
            scrollChild = scrollChild,
            sections = {},
        }

        scrollFrame:Hide()
    end

    addon.tabButtons = tabButtons

    local function UpdateMainFrameSizing()
        local frameWidth = f:GetWidth()
        local dynamicSectionWidth = frameWidth - PANEL_INSET * 2 - SCROLLBAR_ALLOWANCE
        local dynamicTabWidth = (frameWidth - TAB_STRIP_WIDTH) / #TAB_NAMES

        for i, tab in ipairs(tabButtons) do
            tab:SetSize(dynamicTabWidth - TAB_BUTTON_GAP, TAB_HEIGHT)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", f, "TOPLEFT", FRAME_CHROME_INSET + (i - 1) * dynamicTabWidth, tabBarY)
        end

        for _, tf in ipairs(tabFrames) do
            tf.scrollChild:SetWidth(dynamicSectionWidth)
            for _, section in ipairs(tf.sections) do
                section:SetWidth(dynamicSectionWidth)
            end
        end

        if addon.bagScrollFrame then addon.bagScrollFrame:SetWidth(dynamicSectionWidth - 16) end
        if addon.bagScanContainer then addon.bagScanContainer:SetWidth(dynamicSectionWidth - 32) end
        if addon.batchScrollFrame then addon.batchScrollFrame:SetWidth(dynamicSectionWidth - 16) end
        if addon.batchListFrame then addon.batchListFrame:SetWidth(dynamicSectionWidth - 32) end

        if addon.LayoutAllTabs then
            addon.LayoutAllTabs()
        end
    end
    f:SetScript("OnSizeChanged", UpdateMainFrameSizing)

    -- Tab switching function
    function addon.SwitchTab(idx)
        addon.activeTab = idx
        for i, tf in ipairs(tabFrames) do
            if i == idx then
                tf.scrollFrame:Show()
            else
                tf.scrollFrame:Hide()
            end
        end
        -- Update tab button colors
        for i, btn in ipairs(tabButtons) do
            if i == idx then
                btn:SetBackdropColor(0.15, 0.12, 0.28, 1.0)
                btn:SetBackdropBorderColor(0.63, 0.50, 1.00, 1.0)
                btn.label:SetTextColor(1, 0.82, 0)
            else
                btn:SetBackdropColor(0.06, 0.06, 0.1, 0.8)
                btn:SetBackdropBorderColor(0.2, 0.2, 0.4, 0.6)
                btn.label:SetTextColor(0.5, 0.5, 0.6)
            end
        end
        addon.ApplyDEHotkeyBinding()
    end

    --================================================================
    --  TAB 1: INPUT
    --  Build delegated to ui/TabInput.lua. Populates addon.sBagScan,
    --  addon.sPrices, addon.sSettings, addon.actPanel/actCost/actEV/
    --  actEP/actTitle/actSub, addon.priceInputs, addon.bagScanContainer,
    --  addon.bagScrollFrame, addon.ahCutCheckbox, the hotkey settings
    --  widgets, and addon.UpdateHotkeySettingsUI.
    --================================================================
    addon.BuildInputTab(tabFrames[1].scrollChild, tabFrames[1].sections)

    --================================================================
    --  TAB 2: ANALYSIS
    --  Build delegated to ui/TabAnalysis.lua. Populates addon.sBatch,
    --  addon.rwPanel, the featured panel, embedded mats tracker,
    --  Save Results section, and the hidden secure DE button.
    --================================================================
    addon.BuildAnalysisTab(tabFrames[2].scrollChild, tabFrames[2].sections)

    --================================================================
    --  TAB 3: RESULTS
    --  Build delegated to ui/TabResults.lua. Populates addon.sResults,
    --  addon.resultsContainer, addon.resultsPage(Size|EditMode).
    --================================================================
    addon.BuildResultsTab(tabFrames[3].scrollChild, tabFrames[3].sections)

    --================================================================
    -- INITIAL STATE
    --================================================================
    addon.SwitchTab(1)
    addon.LayoutAllTabs()
    addon.LoadPricesIntoUI()
    addon.LoadActualIntoUI()
    addon.RefreshUI()

    f:Hide()
end

function addon.ShowMainWindow()
    if not addon.mainFrame then
        addon.InitUI()
    end
    if addon.mainFrame then
        addon.mainFrame:Show()
        -- OnShow already switches to the Input tab; no need to restore activeTab.
    end
end

----------------------------------------------------------------------
-- DATA → UI SYNC
----------------------------------------------------------------------

function addon.LoadActualIntoUI()
    if not addon.actualInputs then return end
    for _, key in ipairs(addon.ALL_MATS) do
        if addon.actualInputs[key] then
            addon.actualInputs[key]:SetNumber(addon.chardb.actualMats[key] or 0)
        end
    end
end

----------------------------------------------------------------------
-- REFRESH FUNCTIONS
----------------------------------------------------------------------

function addon.RefreshUI()
    if not addon.mainFrame then return end

    addon.RefreshBatchList()
    addon.RefreshSummary()
    if addon.RefreshSaveSection then addon.RefreshSaveSection() end
    addon.RefreshResultsDiff()
    addon.RefreshHistory()
    addon.RefreshBagScan()
    addon.RefreshPriceTimestamp()
    if addon.UpdateDEButton then addon.UpdateDEButton() end
    addon.LayoutAllTabs()
end

-- addon.RefreshHistory + Tab 3 builder live in ui/TabResults.lua.
