----------------------------------------------------------------------
-- DEProfitCalc  –  ui/Widgets.lua
-- Widget builder helpers + StaticPopup registrations.
-- Loaded after Core.lua, before UI.lua (UI.lua aliases these onto file-locals).
----------------------------------------------------------------------

local addon = DEProfitCalc
addon.UI = addon.UI or {}

-- Layout constants (kept file-local; widget builders are the only callers).
-- UI.lua keeps its own copies of the same constants for non-widget code.
local FRAME_WIDTH         = 680
local PANEL_INSET         = 10
local SCROLLBAR_ALLOWANCE = 20
local HEADER_HEIGHT       = 24
local SPACE_XXS           = 4
local SPACE_XS            = 6
local SPACE_SM            = 8
local SPACE_MD            = 10
local SPACE_LG            = 12
local SECTION_HEADER_TOP  = SPACE_XS
local SECTION_HEADER_SIDE = SPACE_SM
local SECTION_CONTENT_SIDE = SPACE_SM
local FRAME_EDGE_INSET    = SPACE_XXS
local MIN_FRAME_WIDTH     = 520
local MIN_FRAME_HEIGHT    = 560
local MAX_FRAME_WIDTH     = 920
local MAX_FRAME_HEIGHT    = 1100
local SECTION_WIDTH       = FRAME_WIDTH - PANEL_INSET * 2 - SCROLLBAR_ALLOWANCE

-- Backdrops promoted to addon.* in Phase 1.
local BD_PANEL = addon.BD_PANEL
local BD_INPUT = addon.BD_INPUT

----------------------------------------------------------------------
-- STATIC POPUP DIALOGS
----------------------------------------------------------------------

StaticPopupDialogs = StaticPopupDialogs or {}
StaticPopupDialogs["DEPROFITCALC_CLEAR_BATCH_CONFIRM"] = {
    text = "Clear the active batch?\n\nAll tracked items and the inventory snapshot will be discarded.\n(Unsaved progress is lost — use Save Results first if you want to keep it.)",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        if addon.ClearBatch then addon.ClearBatch() end
        if addon.ClearSnapshot then addon.ClearSnapshot() end
        if addon.Print then addon.Print("Batch cleared.") end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["DEPROFITCALC_SAVE_ON_CLOSE_CONFIRM"] = {
    text = "Would you like to save the results from this batch?\n\nUnsaved progress will be cleared the next time you open the window.",
    button1 = "Save",
    button2 = "Discard",
    OnAccept = function()
        if addon.SaveResults then addon.SaveResults(nil) end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

----------------------------------------------------------------------
-- WIDGET BUILDERS
----------------------------------------------------------------------

local function MakeLabel(parent, text, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetFont(addon.FONT_NORMAL, size or 11, "")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetText(text or "")
    return fs
end

--- Create a small material icon with tooltip showing full name
--- Returns the icon frame (default 18x18). Caller must :SetPoint().
local function MakeMatIcon(parent, matKey, iconSize)
    iconSize = iconSize or 18
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(iconSize, iconSize)
    local tex = f:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    local itemID = DEProfitCalc.MAT_ITEM_IDS and DEProfitCalc.MAT_ITEM_IDS[matKey]
    if itemID and GetItemIcon then
        local fileID = GetItemIcon(itemID)
        if fileID then
            tex:SetTexture(fileID)
        else
            tex:SetTexture(addon.ICON_FALLBACK)
        end
    else
        tex:SetTexture(addon.ICON_FALLBACK)
    end
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(DEProfitCalc.MAT_NAMES[matKey] or matKey, 1, 1, 1)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

--- Create a small item icon with a rich item-tooltip on hover.
--- Mirrors MakeMatIcon's look (border-cropped square) but takes the texture
--- directly (scanned items already carry `item.texture`) and uses
--- GameTooltip:SetHyperlink so the full item card renders — same as any
--- inventory slot in the game.
local function MakeItemIcon(parent, texture, itemLink, iconSize)
    iconSize = iconSize or 18
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(iconSize, iconSize)
    local tex = f:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexture(texture or addon.ICON_FALLBACK)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if itemLink then
            GameTooltip:SetHyperlink(itemLink)
        else
            GameTooltip:SetText("Unknown item", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

local function MakeGSCInput(parent, width, maxVal)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 40, 22)
    box:SetBackdrop(BD_INPUT)
    box:SetBackdropColor(0.05, 0.05, 0.1, 0.9)
    box:SetBackdropBorderColor(0.3, 0.3, 0.5, 0.8)
    box:SetFont(addon.FONT_NORMAL, 11, "")
    box:SetTextColor(1, 1, 1)
    box:SetJustifyH("CENTER")
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(maxVal and #tostring(maxVal) or 5)
    box:SetNumber(0)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box
end

local function MakeTextInput(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 200, 22)
    box:SetBackdrop(BD_INPUT)
    box:SetBackdropColor(0.05, 0.05, 0.1, 0.9)
    box:SetBackdropBorderColor(0.3, 0.3, 0.5, 0.8)
    box:SetFont(addon.FONT_NORMAL, 11, "")
    box:SetTextColor(1, 1, 1)
    box:SetAutoFocus(false)
    box:SetMaxLetters(100)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

local function MakeButton(parent, text, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width or 80, height or 22)
    btn:SetBackdrop(BD_PANEL)
    btn:SetBackdropColor(0.25, 0.05, 0.05, 0.95)
    btn:SetBackdropBorderColor(0.55, 0.35, 0.05, 1.0)
    btn:SetScript("OnClick", onClick)

    btn.text = MakeLabel(btn, text or "", 11, 1, 0.82, 0)
    btn.text:SetPoint("CENTER")

    btn.glow = btn:CreateTexture(nil, "OVERLAY")
    btn.glow:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    btn.glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    btn.glow:SetColorTexture(1.0, 0.82, 0.15, 0.12)
    btn.glow:SetAlpha(0)

    function btn:SetText(newText)
        self.text:SetText(newText or "")
    end

    local function UpdateButtonState(self)
        if self:IsEnabled() then
            self:SetBackdropColor(0.25, 0.05, 0.05, 0.95)
            self:SetBackdropBorderColor(0.55, 0.35, 0.05, 1.0)
            self.text:SetTextColor(1, 0.82, 0)
        else
            self:SetBackdropColor(0.12, 0.08, 0.08, 0.80)
            self:SetBackdropBorderColor(0.28, 0.22, 0.16, 0.85)
            self.text:SetTextColor(0.50, 0.45, 0.38)
            self.glow:SetAlpha(0)
        end
    end

    btn:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self.glow:SetAlpha(1)
            self:SetBackdropBorderColor(0.72, 0.52, 0.10, 1.0)
            self:SetBackdropColor(0.30, 0.07, 0.07, 0.97)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self.glow:SetAlpha(0)
        UpdateButtonState(self)
    end)
    btn:SetScript("OnEnable", UpdateButtonState)
    btn:SetScript("OnDisable", UpdateButtonState)
    UpdateButtonState(btn)
    return btn
end

local function MakeIconActionButton(parent, size, iconTexture, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    size = size or 36
    btn:SetSize(size, size)
    btn:SetBackdrop(BD_INPUT)
    btn:SetBackdropColor(0.05, 0.05, 0.1, 0.95)
    btn:SetBackdropBorderColor(0.35, 0.35, 0.55, 0.9)
    btn:SetScript("OnClick", onClick)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(iconTexture or "Interface\\Icons\\INV_Enchant_Disenchant")
    btn.icon = icon

    local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(icon)
    highlight:SetColorTexture(1, 1, 1, 0.12)

    local glow = btn:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    glow:SetColorTexture(1.0, 0.82, 0.15, 0.10)
    glow:SetAlpha(0)
    btn.glow = glow

    local countBg = btn:CreateTexture(nil, "OVERLAY")
    countBg:SetSize(18, 14)
    countBg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    countBg:SetColorTexture(0.02, 0.02, 0.06, 0.9)
    btn.countBg = countBg

    local countText = MakeLabel(btn, "", 9, 1, 0.82, 0)
    countText:SetPoint("CENTER", countBg, "CENTER", 0, 0)
    btn.countText = countText

    btn:SetScript("OnMouseDown", function(self)
        self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", 4, -4)
        self.icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -2, 2)
    end)
    btn:SetScript("OnMouseUp", function(self)
        self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", 3, -3)
        self.icon:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -3, 3)
    end)

    btn:SetScript("OnUpdate", function(self, elapsed)
        if not self.glowActive then
            self.glow:SetAlpha(0)
            return
        end
        self.glowPulse = (self.glowPulse or 0) + elapsed * 1.6
        local alpha = 0.06 + math.sin(self.glowPulse) * 0.03
        self.glow:SetAlpha(alpha)
    end)

    return btn
end

--- Create a checkbox (CheckButton)
local function MakeCheckbox(parent, size)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(size or 20, size or 20)
    return cb
end

----------------------------------------------------------------------
-- SECTION BUILDER (replaces collapsible panels with simpler sections)
----------------------------------------------------------------------

local function MakeSection(parent, title)
    local section = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    section:SetWidth(SECTION_WIDTH)
    section:SetBackdrop(BD_PANEL)
    section:SetBackdropColor(0.08, 0.08, 0.16, 0.95)
    section:SetBackdropBorderColor(0.2, 0.2, 0.4, 0.8)

    local titleText = section:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetFont(addon.FONT_NORMAL, 11, "")
    titleText:SetPoint("TOPLEFT", section, "TOPLEFT", SECTION_HEADER_SIDE, -SECTION_HEADER_TOP)
    titleText:SetTextColor(0.63, 0.50, 1.00)
    titleText:SetText(title)

    local content = CreateFrame("Frame", nil, section)
    content:SetPoint("TOPLEFT", section, "TOPLEFT", SECTION_CONTENT_SIDE, -HEADER_HEIGHT)
    content:SetPoint("TOPRIGHT", section, "TOPRIGHT", -SECTION_CONTENT_SIDE, -HEADER_HEIGHT)
    content:SetHeight(20)

    section.title = titleText
    section.content = content

    function section:SetContentHeight(h)
        self.content:SetHeight(h)
        self:SetHeight(h + HEADER_HEIGHT + SPACE_XS)
    end

    section:SetContentHeight(20)
    return section
end

local function MakeCollapsibleSection(parent, title, startCollapsed)
    local section = MakeSection(parent, title)
    section.expanded = not startCollapsed
    section.fullHeight = 20  -- will be set later

    -- Toggle indicator
    local toggle = section:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    toggle:SetFont(addon.FONT_NORMAL, 11, "")
    toggle:SetPoint("RIGHT", section, "RIGHT", -SPACE_MD, 0)
    toggle:SetPoint("TOP", section, "TOP", 0, -SECTION_HEADER_TOP)
    section.toggleText = toggle

    local function ScrollInputTabToBottom()
        local inputTab = addon.tabFrames and addon.tabFrames[1]
        local scrollFrame = inputTab and inputTab.scrollFrame
        if not scrollFrame or addon.activeTab ~= 1 then
            return
        end

        local function ApplyBottomScroll()
            local maxScroll = scrollFrame:GetVerticalScrollRange() or 0
            scrollFrame:SetVerticalScroll(maxScroll)
        end

        ApplyBottomScroll()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.01, ApplyBottomScroll)
        end
    end

    local function UpdateCollapse()
        if section.expanded then
            section.content:Show()
            section:SetHeight(section.fullHeight + HEADER_HEIGHT + SPACE_XS)
            toggle:SetText("[-]")
        else
            section.content:Hide()
            section:SetHeight(HEADER_HEIGHT)
            toggle:SetText("[+]")
        end
        if addon.LayoutAllTabs then addon.LayoutAllTabs() end
        if section.expanded and section.scrollToBottomOnExpand then
            ScrollInputTabToBottom()
        end
    end

    section.title:SetScript("OnMouseDown", function()
        section.expanded = not section.expanded
        UpdateCollapse()
    end)
    -- Also make clicking anywhere in the header area toggle
    section:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            section.expanded = not section.expanded
            UpdateCollapse()
        end
    end)

    -- Override SetContentHeight to also track fullHeight
    local origSetContentHeight = section.SetContentHeight
    function section:SetContentHeight(h)
        self.fullHeight = h
        origSetContentHeight(self, h)
        if not self.expanded then
            self.content:Hide()
            self:SetHeight(HEADER_HEIGHT)
            self.toggleText:SetText("[+]")
        end
    end

    UpdateCollapse()
    return section
end

local function AttachResizeGrip(targetFrame, minWidth, minHeight, maxWidth, maxHeight)
    targetFrame:SetResizable(true)
    if targetFrame.SetResizeBounds then
        targetFrame:SetResizeBounds(minWidth or MIN_FRAME_WIDTH, minHeight or MIN_FRAME_HEIGHT, maxWidth or MAX_FRAME_WIDTH, maxHeight or MAX_FRAME_HEIGHT)
    end

    local grip = CreateFrame("Button", nil, targetFrame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", targetFrame, "BOTTOMRIGHT", -FRAME_EDGE_INSET, FRAME_EDGE_INSET)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() targetFrame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() targetFrame:StopMovingOrSizing() end)
    return grip
end

----------------------------------------------------------------------
-- EXPORT POPUP
-- A reusable copy-to-clipboard dialog. WoW's Lua sandbox can't write
-- files, so "export" means: show the text in a selectable multiline box
-- the user copies with Ctrl+C and pastes into a file. The box is kept
-- read-only (edits are reverted) so the copyable text never changes.
-- headerText is shown as the title (e.g. a suggested filename).
----------------------------------------------------------------------
local function ShowExportPopup(headerText, bodyText)
    local popup = addon._exportPopup
    if not popup then
        popup = CreateFrame("Frame", "DEProfitCalcExportPopup", UIParent, "BackdropTemplate")
        popup:SetSize(540, 440)
        popup:SetPoint("CENTER")
        popup:SetFrameStrata("DIALOG")
        popup:SetBackdrop(addon.BD_MAIN or BD_PANEL)
        popup:SetBackdropColor(0.05, 0.05, 0.1, 0.97)
        popup:EnableMouse(true)
        popup:SetMovable(true)
        popup:RegisterForDrag("LeftButton")
        popup:SetScript("OnDragStart", popup.StartMoving)
        popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
        popup:SetClampedToScreen(true)
        -- Register so Escape closes it like any standard dialog.
        table.insert(UISpecialFrames, "DEProfitCalcExportPopup")

        popup.title = MakeLabel(popup, "", 13, 1, 0.82, 0)
        popup.title:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -12)
        popup.title:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -14, -12)
        popup.title:SetJustifyH("LEFT")
        popup.title:SetWordWrap(false)

        local hint = MakeLabel(popup, "Press Ctrl+C to copy, then paste into a .csv file. Esc closes.", 10, 0.7, 0.7, 0.8)
        hint:SetPoint("TOPLEFT", popup.title, "BOTTOMLEFT", 0, -6)

        local scroll = CreateFrame("ScrollFrame", "DEProfitCalcExportScroll", popup, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -10)
        scroll:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -32, 44)

        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetFont(addon.FONT_NORMAL, 12, "")
        edit:SetTextColor(1, 1, 1)
        edit:SetWidth(486)
        edit:SetAutoFocus(false)
        edit:EnableMouse(true)
        edit:SetScript("OnEscapePressed", function() popup:Hide() end)
        -- Keep read-only: revert any user edit back to the exported text.
        edit:SetScript("OnTextChanged", function(self, userInput)
            if userInput and popup._body and self:GetText() ~= popup._body then
                self:SetText(popup._body)
                self:HighlightText()
            end
        end)
        scroll:SetScrollChild(edit)
        popup.edit = edit

        local closeBtn = MakeButton(popup, "Close", 80, 22, function() popup:Hide() end)
        closeBtn:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -12, 12)

        local selectBtn = MakeButton(popup, "Select All", 90, 22, function()
            popup.edit:SetFocus()
            popup.edit:HighlightText()
        end)
        selectBtn:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 12, 12)

        addon._exportPopup = popup
    end

    popup._body = bodyText or ""
    popup.title:SetText(headerText or "Export")
    popup.edit:SetText(popup._body)
    popup:Show()
    popup.edit:SetFocus()
    popup.edit:HighlightText()
    popup.edit:SetCursorPosition(0)
end

----------------------------------------------------------------------
-- NAMESPACE EXPORT
-- All helpers promoted to addon.UI for cross-file access in later phases.
-- UI.lua aliases these back to file-locals so existing call sites are
-- unchanged.
----------------------------------------------------------------------

addon.UI.ShowExportPopup        = ShowExportPopup
addon.UI.MakeLabel              = MakeLabel
addon.UI.MakeMatIcon            = MakeMatIcon
addon.UI.MakeItemIcon           = MakeItemIcon
addon.UI.MakeGSCInput           = MakeGSCInput
addon.UI.MakeTextInput          = MakeTextInput
addon.UI.MakeButton             = MakeButton
addon.UI.MakeIconActionButton   = MakeIconActionButton
addon.UI.MakeCheckbox           = MakeCheckbox
addon.UI.MakeSection            = MakeSection
addon.UI.MakeCollapsibleSection = MakeCollapsibleSection
addon.UI.AttachResizeGrip       = AttachResizeGrip
