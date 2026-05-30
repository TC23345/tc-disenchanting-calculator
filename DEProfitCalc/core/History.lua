----------------------------------------------------------------------
-- DEProfitCalc  –  core/History.lua
-- Saved-results lifecycle: write the active batch into
-- DEProfitCalcDB.history, delete entries from history, and aggregate
-- all-time totals for the History tab. SaveResults also clears the
-- active batch state on the per-character DB once the entry is
-- persisted, mirroring the previous in-Core behavior.
----------------------------------------------------------------------

DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

----------------------------------------------------------------------
-- SAVE / HISTORY
----------------------------------------------------------------------

function addon.SaveResults(label)
    local batch = addon.chardb.batch
    local actual = addon.chardb.actualMats
    local prices = addon.db.prices

    if #batch == 0 then
        addon.Print("Nothing to save — batch is empty.")
        return
    end

    local invested = 0
    for _, item in ipairs(batch) do
        invested = invested + item.cost
    end

    local actualReturn = 0
    for _, matKey in ipairs(addon.ALL_MATS) do
        actualReturn = actualReturn + math.floor((actual[matKey] or 0) * addon.GetPriceForMat(matKey) + 0.5)
    end

    local matSnapshot = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        matSnapshot[matKey] = actual[matKey] or 0
    end

    local priceSnapshot = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        priceSnapshot[matKey] = addon.GetPriceForMat(matKey)
    end

    local profit = actualReturn - invested
    local roi    = invested > 0 and (profit / invested * 100) or 0

    local entry = {
        label        = label or string.format("Batch #%d — %s", #addon.db.history + 1, date("%m/%d/%y")),
        date         = date("%m/%d/%Y"),
        items        = #batch,
        invested     = invested,
        actualReturn = actualReturn,
        profit       = profit,
        roi          = roi,
        mats         = matSnapshot,
        prices       = priceSnapshot,
    }

    table.insert(addon.db.history, entry)
    addon.Print(string.format("Saved: %s (%d items, %s profit)",
        entry.label, entry.items, addon.FormatGSC(entry.profit)))

    -- Clear batch, actuals, and snapshot after saving
    addon.chardb.batch = {}
    addon.chardb.actualMats = {}
    for _, mk in ipairs(addon.ALL_MATS) do
        addon.chardb.actualMats[mk] = 0
    end
    addon.ClearSnapshot()
    addon.bagScanResults = {}

    if addon.ResetLPSStreak then addon.ResetLPSStreak() end
    if addon.RefreshUI then addon.RefreshUI() end
end

function addon.DeleteSaved(index)
    if addon.db.history[index] then
        local entry = addon.db.history[index]
        table.remove(addon.db.history, index)
        addon.Print("Deleted: " .. entry.label)
        if addon.RefreshUI then addon.RefreshUI() end
    end
end

function addon.CalcAllTime()
    local history = addon.db.history
    if #history < 1 then return nil end

    local totals = {
        batches  = #history,
        items    = 0,
        invested = 0,
        returned = 0,
        profit   = 0,
        mats     = {},
    }

    for _, matKey in ipairs(addon.ALL_MATS) do
        totals.mats[matKey] = 0
    end

    for _, entry in ipairs(history) do
        totals.items    = totals.items    + entry.items
        totals.invested = totals.invested + entry.invested
        totals.returned = totals.returned + entry.actualReturn
        totals.profit   = totals.profit   + entry.profit
        for _, matKey in ipairs(addon.ALL_MATS) do
            totals.mats[matKey] = totals.mats[matKey] + (entry.mats[matKey] or 0)
        end
    end

    totals.roi = totals.invested > 0 and (totals.profit / totals.invested * 100) or 0
    return totals
end

----------------------------------------------------------------------
-- CSV EXPORT
-- Build a CSV string from saved history for copy-paste export. WoW's
-- Lua sandbox can't write files, so the UI drops this into a copyable
-- box (ui/Widgets.lua → addon.UI.ShowExportPopup) and the user pastes
-- it into a .csv themselves. Gold values are emitted as decimal gold
-- (copper / 10000) so they're spreadsheet-friendly.
----------------------------------------------------------------------

-- Quote a field for CSV if it contains a comma, quote, or newline.
local function CSVEscape(value)
    local s = tostring(value or "")
    if s:find('[",\n\r]') then
        return '"' .. s:gsub('"', '""') .. '"'
    end
    return s
end

-- Copper -> decimal gold string (4 dp), e.g. 123456 -> "12.3456".
local function ToGold(copper)
    return string.format("%.4f", (copper or 0) / 10000)
end

function addon.BuildHistoryCSV()
    local history = addon.db and addon.db.history or {}
    if #history == 0 then
        return "No saved DE batch results to export yet.\n\nSave a completed batch on the Analysis tab first, then export from here."
    end

    local mats = addon.ALL_MATS
    local lines = {}

    -- Header row: fixed columns + one column per material short key.
    local header = { "index", "label", "date", "items", "invested_g", "return_g", "profit_g", "roi_pct" }
    for _, matKey in ipairs(mats) do
        header[#header + 1] = matKey
    end
    lines[#lines + 1] = table.concat(header, ",")

    -- One row per saved batch.
    for idx, entry in ipairs(history) do
        local roi = entry.roi or (entry.invested and entry.invested > 0
            and (entry.profit / entry.invested * 100) or 0)
        local row = {
            idx,
            CSVEscape(entry.label or ("Batch #" .. idx)),
            CSVEscape(entry.date or ""),
            entry.items or 0,
            ToGold(entry.invested),
            ToGold(entry.actualReturn),
            ToGold(entry.profit),
            string.format("%.1f", roi),
        }
        for _, matKey in ipairs(mats) do
            row[#row + 1] = (entry.mats and entry.mats[matKey]) or 0
        end
        lines[#lines + 1] = table.concat(row, ",")
    end

    -- All-time summary row.
    local totals = addon.CalcAllTime()
    if totals then
        local sumRow = {
            "ALLTIME",
            CSVEscape(string.format("All-time total (%d batches)", totals.batches or 0)),
            "",
            totals.items or 0,
            ToGold(totals.invested),
            ToGold(totals.returned),
            ToGold(totals.profit),
            string.format("%.1f", totals.roi or 0),
        }
        for _, matKey in ipairs(mats) do
            sumRow[#sumRow + 1] = (totals.mats and totals.mats[matKey]) or 0
        end
        lines[#lines + 1] = table.concat(sumRow, ",")
    end

    return table.concat(lines, "\n")
end
