----------------------------------------------------------------------
-- DEProfitCalc  -  ui/TabResults.lua
-- Tab 3 (Results) builder + addon.RefreshHistory.
-- Single section "DE Batch Results" with paginated history rows and an
-- all-time summary line. Section + container are tagged on addon so
-- ui/Layout.lua can flex this tab.
----------------------------------------------------------------------

local addon = DEProfitCalc

-- Pagination defaults. Layout.lua may bump addon.resultsPageSize to fit
-- the available vertical space; this is just the seed value.
local RESULTS_PAGE_SIZE = 8

-- Backdrops live on addon (core/Constants.lua); aliased for parity with
-- sibling UI files even though Tab 3 doesn't reference them directly.

-- Widget builders live in ui/Widgets.lua.
local MakeLabel   = addon.UI.MakeLabel
local MakeButton  = addon.UI.MakeButton
local MakeSection = addon.UI.MakeSection

----------------------------------------------------------------------
-- Tab 3 builder. Called from addon.InitUI in UI.lua.
-- Single section - DE Batch Results fills the tab. Netherweave cloth
-- stats live in the Material Prices section on the Input tab now.
----------------------------------------------------------------------
function addon.BuildResultsTab(t3, t3sections)
    local sResults = MakeSection(t3, "DE Batch Results")
    table.insert(t3sections, sResults)

    addon.resultsContainer = CreateFrame("Frame", nil, sResults.content)
    addon.resultsContainer:SetPoint("TOPLEFT", sResults.content, "TOPLEFT", 0, 0)
    addon.resultsContainer:SetPoint("TOPRIGHT", sResults.content, "TOPRIGHT", 0, 0)
    addon.resultsContainer:SetHeight(20)
    addon.sResults = sResults

    addon.resultsPage = addon.resultsPage or 1
    addon.resultsPageSize = RESULTS_PAGE_SIZE
    addon.resultsEditMode = addon.resultsEditMode or false
end

----------------------------------------------------------------------
-- Refresh results tab - paged DE batch results + all-time summary.
----------------------------------------------------------------------
function addon.RefreshHistory()
    if addon.resultsRows then
        for _, row in ipairs(addon.resultsRows) do
            row:Hide()
            row:SetParent(nil)
        end
    end
    addon.resultsRows = {}

    local function RegisterRow(row)
        table.insert(addon.resultsRows, row)
        return row
    end

    local function ClearContainer(container)
        local children = { container:GetChildren() }
        for _, child in ipairs(children) do
            child:Hide()
            child:SetParent(nil)
        end
    end

    ClearContainer(addon.resultsContainer)

    local history = addon.db.history or {}
    local historyContainerW = addon.resultsContainer:GetWidth()
    if historyContainerW < 100 then historyContainerW = 460 end

    local orderedHistory = {}
    for idx = #history, 1, -1 do
        table.insert(orderedHistory, { dataIndex = idx, entry = history[idx] })
    end

    local totalPages = math.max(1, math.ceil(#orderedHistory / (addon.resultsPageSize or RESULTS_PAGE_SIZE)))
    addon.resultsPage = math.min(math.max(addon.resultsPage or 1, 1), totalPages)
    local startIdx = ((addon.resultsPage - 1) * (addon.resultsPageSize or RESULTS_PAGE_SIZE)) + 1
    local endIdx = math.min(startIdx + (addon.resultsPageSize or RESULTS_PAGE_SIZE) - 1, #orderedHistory)

    local y = 0
    local summaryRow = RegisterRow(CreateFrame("Frame", nil, addon.resultsContainer))
    summaryRow:SetSize(historyContainerW, 18)
    summaryRow:SetPoint("TOPLEFT", addon.resultsContainer, "TOPLEFT", 0, -y)
    local totals = addon.CalcAllTime()
    local totalText = totals
        and string.format("All-time: %d batches  %s  %+.1f%%",
            totals.batches or 0,
            addon.FormatGSC(totals.profit or 0),
            totals.roi or 0)
        or "No saved DE batch results yet."
    MakeLabel(summaryRow, totalText, 9, 1, 0.82, 0):SetPoint("LEFT", summaryRow, "LEFT", 0, 0)
    local rangeText = #orderedHistory > 0
        and string.format("Showing %d-%d of %d", startIdx, endIdx, #orderedHistory)
        or "Showing 0 of 0"
    MakeLabel(summaryRow, rangeText, 9, 0.6, 0.6, 0.7):SetPoint("RIGHT", summaryRow, "RIGHT", -2, 0)
    y = y + 20

    local hdrRow = RegisterRow(CreateFrame("Frame", nil, addon.resultsContainer))
    hdrRow:SetSize(historyContainerW, 18)
    hdrRow:SetPoint("TOPLEFT", addon.resultsContainer, "TOPLEFT", 0, -y)
    MakeLabel(hdrRow, "#", 9, 0.5, 0.5, 0.6):SetPoint("LEFT", hdrRow, "LEFT", 4, 0)
    MakeLabel(hdrRow, "Label", 9, 0.5, 0.5, 0.6):SetPoint("LEFT", hdrRow, "LEFT", 34, 0)
    MakeLabel(hdrRow, "Date", 9, 0.5, 0.5, 0.6):SetPoint("LEFT", hdrRow, "LEFT", 200, 0)
    MakeLabel(hdrRow, "Items", 9, 0.5, 0.5, 0.6):SetPoint("LEFT", hdrRow, "LEFT", 292, 0)
    local hdrProfit = MakeLabel(hdrRow, "Profit", 9, 0.5, 0.5, 0.6)
    hdrProfit:SetPoint("RIGHT", hdrRow, "RIGHT", -96, 0)
    local hdrROI = MakeLabel(hdrRow, "ROI", 9, 0.5, 0.5, 0.6)
    hdrROI:SetPoint("RIGHT", hdrRow, "RIGHT", -34, 0)
    y = y + 20

    local ROW_H = 22
    if #orderedHistory == 0 then
        local emptyRow = RegisterRow(CreateFrame("Frame", nil, addon.resultsContainer))
        emptyRow:SetSize(historyContainerW, 22)
        emptyRow:SetPoint("TOPLEFT", addon.resultsContainer, "TOPLEFT", 0, -y)
        MakeLabel(emptyRow, "No saved DE batch results yet.", 10, 0.5, 0.5, 0.6)
            :SetPoint("LEFT", emptyRow, "LEFT", 4, 0)
        y = y + 26
    else
        for pageIdx = startIdx, endIdx do
            local wrapped = orderedHistory[pageIdx]
            local entry = wrapped.entry
            local row = RegisterRow(CreateFrame("Frame", nil, addon.resultsContainer))
            row:SetSize(historyContainerW, ROW_H)
            row:SetPoint("TOPLEFT", addon.resultsContainer, "TOPLEFT", 0, -y)
            if (pageIdx - startIdx + 1) % 2 == 0 then
                local bg = row:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints()
                bg:SetColorTexture(0.1, 0.1, 0.2, 0.3)
            end

            local roi = entry.roi or (entry.invested > 0 and (entry.profit / entry.invested * 100) or 0)
            local profColor = entry.profit >= 0 and addon.COLORS.green or addon.COLORS.red

            MakeLabel(row, tostring(wrapped.dataIndex), 9, 0.6, 0.6, 0.7):SetPoint("LEFT", row, "LEFT", 4, 0)
            local nameLabel = MakeLabel(row, entry.label or "Batch", 10, 0.63, 0.50, 1.00)
            nameLabel:SetPoint("LEFT", row, "LEFT", 34, 0)
            nameLabel:SetWidth(160)
            nameLabel:SetJustifyH("LEFT")
            nameLabel:SetWordWrap(false)

            MakeLabel(row, entry.date or "—", 9, 0.5, 0.5, 0.6):SetPoint("LEFT", row, "LEFT", 200, 0)
            MakeLabel(row, tostring(entry.items or 0), 9, 0.7, 0.7, 0.8):SetPoint("LEFT", row, "LEFT", 292, 0)
            local profitLabel = MakeLabel(row, addon.FormatGSC(entry.profit or 0), 10, profColor.r, profColor.g, profColor.b)
            profitLabel:SetPoint("RIGHT", row, "RIGHT", -96, 0)
            profitLabel:SetJustifyH("RIGHT")
            local roiLabel = MakeLabel(row, string.format("%+.1f%%", roi), 10, profColor.r, profColor.g, profColor.b)
            roiLabel:SetPoint("RIGHT", row, "RIGHT", -34, 0)
            roiLabel:SetJustifyH("RIGHT")

            local delBtn = MakeButton(row, "X", 18, 16, function()
                table.remove(addon.db.history, wrapped.dataIndex)
                local maxPage = math.max(1, math.ceil(#addon.db.history / (addon.resultsPageSize or RESULTS_PAGE_SIZE)))
                addon.resultsPage = math.min(addon.resultsPage or 1, maxPage)
                addon.RefreshHistory()
                addon.LayoutTab(3)
            end)
            delBtn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
            if addon.resultsEditMode then
                delBtn:Show()
            else
                delBtn:Hide()
            end

            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(entry.label or "Batch", 1, 0.82, 0)
                GameTooltip:AddLine(entry.date or "—", 0.5, 0.5, 0.6)
                GameTooltip:AddDoubleLine("Invested:", addon.FormatGSC(entry.invested or 0), 0.7, 0.7, 0.8, 1, 1, 1)
                GameTooltip:AddDoubleLine("Return:", addon.FormatGSC(entry.actualReturn or 0), 0.7, 0.7, 0.8, 1, 1, 1)
                GameTooltip:AddDoubleLine("Profit:", addon.FormatGSC(entry.profit or 0), 0.7, 0.7, 0.8, profColor.r, profColor.g, profColor.b)
                GameTooltip:AddDoubleLine("ROI:", string.format("%.1f%%", roi), 0.7, 0.7, 0.8, profColor.r, profColor.g, profColor.b)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            y = y + ROW_H
        end
    end

    local footer = RegisterRow(CreateFrame("Frame", nil, addon.resultsContainer))
    footer:SetSize(historyContainerW, 24)
    -- Anchor the pagination footer to the BOTTOM of the container (not to the
    -- last data row). This way, when the container is stretched by LayoutTab(3)
    -- to fill the flex section, the footer hugs the bottom edge and the rows
    -- above simply take up whatever vertical space is available, matching how
    -- the Analysis tab's mats panel fills its section.
    footer:SetPoint("BOTTOMLEFT", addon.resultsContainer, "BOTTOMLEFT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", addon.resultsContainer, "BOTTOMRIGHT", 0, 0)
    local firstBtn = MakeButton(footer, "<<", 36, 18, function()
        addon.resultsPage = 1
        addon.RefreshHistory()
        addon.LayoutTab(3)
    end)
    firstBtn:SetPoint("LEFT", footer, "LEFT", 0, 0)
    firstBtn:SetEnabled(addon.resultsPage > 1)
    local prevBtn = MakeButton(footer, "< Prev", 54, 18, function()
        addon.resultsPage = math.max(1, (addon.resultsPage or 1) - 1)
        addon.RefreshHistory()
        addon.LayoutTab(3)
    end)
    prevBtn:SetPoint("LEFT", firstBtn, "RIGHT", 6, 0)
    prevBtn:SetEnabled(addon.resultsPage > 1)
    local nextBtn = MakeButton(footer, "Next >", 54, 18, function()
        addon.resultsPage = math.min(totalPages, (addon.resultsPage or 1) + 1)
        addon.RefreshHistory()
        addon.LayoutTab(3)
    end)
    nextBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
    nextBtn:SetEnabled(addon.resultsPage < totalPages)
    local lastBtn = MakeButton(footer, ">>", 36, 18, function()
        addon.resultsPage = totalPages
        addon.RefreshHistory()
        addon.LayoutTab(3)
    end)
    lastBtn:SetPoint("LEFT", nextBtn, "RIGHT", 6, 0)
    lastBtn:SetEnabled(addon.resultsPage < totalPages)
    MakeLabel(footer, string.format("Page %d / %d", addon.resultsPage, totalPages), 9, 0.7, 0.7, 0.8)
        :SetPoint("LEFT", lastBtn, "RIGHT", 12, 0)
    local editBtn = MakeButton(footer, addon.resultsEditMode and "Done" or "Edit", 50, 18, function()
        addon.resultsEditMode = not addon.resultsEditMode
        addon.RefreshHistory()
        addon.LayoutTab(3)
    end)
    editBtn:SetPoint("RIGHT", footer, "RIGHT", 0, 0)

    -- Export saved history as copy-paste CSV (WoW can't write files directly).
    local exportBtn = MakeButton(footer, "Export", 60, 18, function()
        local char  = UnitName("player") or "Unknown"
        local realm = (GetRealmName() or ""):gsub("%s+", "")
        local who   = realm ~= "" and (char .. "-" .. realm) or char
        local fname = string.format("DEProfitCalc_%s_%s.csv", who, date("%Y-%m-%d"))
        addon.UI.ShowExportPopup(fname, addon.BuildHistoryCSV())
    end)
    exportBtn:SetPoint("RIGHT", editBtn, "LEFT", -6, 0)

    -- NOTE: container height + section height are owned by LayoutTab(3) so the
    -- Results tab fills the flex area. Do not override those here, otherwise
    -- the section collapses back to just-the-rows and leaves empty space below.
end
