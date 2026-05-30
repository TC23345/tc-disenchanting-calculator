----------------------------------------------------------------------
-- DEProfitCalc  –  core/Bootstrap.lua
-- Addon-load orchestration: defaults tables, ApplyDefaults merge,
-- the event frame (ADDON_LOADED / MAIL_SHOW / AUCTION_HOUSE_SHOW /
-- BAG_UPDATE / BAG_UPDATE_DELAYED), the /de slash router, and
-- addon.Print / addon.DebugPrint helpers. All data, formulas,
-- batch, scanning, price-tracking, history and UI live in their
-- own modules under core/ and ui/, loaded ahead of this file via
-- the .toc.
----------------------------------------------------------------------

-- Global addon namespace
DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

addon.name    = "DEProfitCalc"
addon.version = "1.0.0"
addon.debug   = false

----------------------------------------------------------------------
-- 1. CONSTANTS
-- Materials, AH cut, default prices, colors, backdrops, etc. live in
-- core/Constants.lua (loaded before this file via the .toc).
----------------------------------------------------------------------

-- Arcane Dust purchase tracking, purchase caches, AH price pulls
-- and the PlaceAuctionBid/modern C_AuctionHouse hooks all live in
-- core/PriceTracking.lua, which loads before Core.lua via the .toc.

-- ── Multi-Bracket Yield Tables ──
-- addon.DE_TABLES and addon.YIELD_CACHE are defined in core/DETables.lua,
-- which loads before Core.lua via the .toc.

-- Currency helpers (ToCopper/FromCopper/FormatGSC/FormatGSCColored),
-- price helpers (GetEffectivePrice/GetPriceForMat), item classification
-- (ClassifyItem/GetTableMats), and the formula engine (CalcEVForTable,
-- CalcEVBreakdownForTable, CalcEVPerDE, CalcEVBreakdown, CalcBatchSummary,
-- CalcActualResults, CalcVariance) live in core/Calc.lua, which loads
-- before Core.lua via the .toc.

-- Active-batch lifecycle (AddItem/RemoveItem/ClearBatch), per-item
-- bag-slot status tracking (CheckBatchItemStatus, CountRemainingItems,
-- GetNextDEItem) and rare-proc detection (ResetLPSStreak,
-- PlayRareProcSfx, DetectRareProc) live in core/Batch.lua, which loads
-- before Core.lua via the .toc.

----------------------------------------------------------------------
-- 6. BAG SCANNING / MAILBOX / MAT SNAPSHOTS
-- Bag scanning (ScanBags, AddSelectedFromScan), mailbox processing
-- (ScanMailbox), mat-inventory snapshotting (ScanBagsForMats,
-- SnapshotMatInventory, DiffMatInventory, ClearSnapshot) and the
-- ITEM_ID_TO_MAT reverse-lookup table all live in core/Scan.lua,
-- which loads before Core.lua via the .toc.
----------------------------------------------------------------------

----------------------------------------------------------------------
-- 7. AH PURCHASE PRICE TRACKING
-- ahPriceCache, purchase queues, CachePurchasePrice/GetCachedPrice/
-- GetTrackedPurchaseCost, StorePriceEntry/FetchPriceEntry, PullAHPrices,
-- Arcane Dust purchase tracking, and both
-- the legacy PlaceAuctionBid hook and the modern C_AuctionHouse hooks
-- all live in core/PriceTracking.lua, which loads before Core.lua via
-- the .toc. The InstallModernAuctionHooks entry point is exposed as
-- addon.InstallModernAuctionHooks for the AUCTION_HOUSE_SHOW handler.
----------------------------------------------------------------------

-- addon.ScanMailbox lives in core/Scan.lua. It is invoked from the
-- MAIL_SHOW event handler below.

----------------------------------------------------------------------
-- 8. SAVE / HISTORY
-- addon.SaveResults, addon.DeleteSaved and addon.CalcAllTime live in
-- core/History.lua, which loads before Core.lua via the .toc.
-- SaveResults also clears the active batch / actualMats / snapshot
-- once the entry is persisted, so the per-character DB is reset
-- atomically with the history write.
----------------------------------------------------------------------

----------------------------------------------------------------------
-- 9. UTILITY
----------------------------------------------------------------------

function addon.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffa080ff[DE Profit]|r " .. tostring(msg))
end

function addon.DebugPrint(msg)
    if addon.debug then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ccff[DE Debug]|r " .. tostring(msg))
    end
end

----------------------------------------------------------------------
-- 10. DATABASE INITIALIZATION
----------------------------------------------------------------------

local function MakeDefaultActualMats()
    local t = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        t[matKey] = 0
    end
    return t
end

local DEFAULTS_ACCOUNT = {
    prices           = addon.DEFAULT_PRICES,
    history          = {},
    priceLog         = {},
    ahCutEnabled     = false,
    deHotkey         = "",
    activeTable      = addon.DEFAULT_DE_TABLE,
    priceLastUpdated = nil,
    adPrices         = { totalCost = 0, count = 0, purchases = {} },
    -- itemLink -> { sender = "PlayerName", time = <epoch> }
    -- Populated by ScanMailbox when non-AH, non-COD mail with items arrives.
    -- Used to attribute free/gifted items on the Analysis tab when cost is 0.
    mailSenderCache  = {},
    -- Polar angle (degrees) of the minimap button around the minimap rim.
    -- 200 puts it at lower-left by default; the user can drag to reposition.
    minimapAngle     = 200,
}

local DEFAULTS_CHAR = {
    batch       = {},
    actualMats  = MakeDefaultActualMats(),
    matSnapshot = nil,
    purchaseQueues = {},
}

local function ApplyDefaults(saved, defaults)
    if type(defaults) ~= "table" then return defaults end
    if type(saved) ~= "table" then saved = {} end
    for k, v in pairs(defaults) do
        if saved[k] == nil then
            if type(v) == "table" then
                saved[k] = ApplyDefaults({}, v)
            else
                saved[k] = v
            end
        elseif type(v) == "table" and type(saved[k]) == "table" then
            ApplyDefaults(saved[k], v)
        end
    end
    return saved
end

-- AH hooks (legacy PlaceAuctionBid, modern C_AuctionHouse) live in
-- core/PriceTracking.lua. The modern hook installer is exposed as
-- addon.InstallModernAuctionHooks for the AUCTION_HOUSE_SHOW handler
-- below.

----------------------------------------------------------------------
-- 11. EVENT HANDLING
----------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("MAIL_SHOW")
eventFrame:RegisterEvent("BAG_UPDATE")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("AUCTION_HOUSE_SHOW")

-- Debounce timer for inventory diff updates
local bagDiffTimer = nil

eventFrame:SetScript("OnEvent", function(self, event, arg1)

    if event == "ADDON_LOADED" and arg1 == "DEProfitCalc" then
        -- Initialize saved data
        DEProfitCalcDB      = ApplyDefaults(DEProfitCalcDB or {}, DEFAULTS_ACCOUNT)
        DEProfitCalcCharDB  = ApplyDefaults(DEProfitCalcCharDB or {}, DEFAULTS_CHAR)

        addon.db     = DEProfitCalcDB
        addon.chardb = DEProfitCalcCharDB

        -- Ensure all mat keys exist in prices (for new mats added in updates)
        for _, matKey in ipairs(addon.ALL_MATS) do
            if not addon.db.prices[matKey] then
                addon.db.prices[matKey] = addon.DEFAULT_PRICES[matKey] or 0
            end
        end

        -- Session reset: wipe any unsaved batch state from the previous session.
        -- After relog the matSnapshot no longer reflects what's in bags and the
        -- batch may reference items that are long gone, so everything downstream
        -- (Act counts, remaining progress) goes stale. Save Results preserves
        -- completed batches in history; anything not saved is discarded here.
        local stalecount = (addon.chardb.batch and #addon.chardb.batch) or 0
        addon.chardb.batch       = {}
        addon.chardb.matSnapshot = nil
        if addon.chardb.actualMats then
            for _, matKey in ipairs(addon.ALL_MATS) do
                addon.chardb.actualMats[matKey] = 0
            end
        end
        if addon.ResetLPSStreak then addon.ResetLPSStreak() end
        if stalecount > 0 then
            addon.Print(string.format(
                "Cleared %d unsaved item%s from previous session. Save Results before logging off to keep a batch.",
                stalecount, stalecount == 1 and "" or "s"))
        end

        addon.Print(string.format("v%s loaded. Type /de to open.", addon.version))

        if addon.InitUI then
            addon.InitUI()
        end

        -- Create the minimap button AFTER UI init so db is populated and
        -- the addon.db namespace points at the loaded SavedVariables.
        if addon.CreateMinimapButton then
            addon.CreateMinimapButton()
        end

        self:UnregisterEvent("ADDON_LOADED")

    elseif event == "MAIL_SHOW" then
        -- Scan mailbox for AH and COD purchases when player opens mail
        C_Timer.After(0.5, function()
            addon.ScanMailbox()
        end)

    elseif event == "AUCTION_HOUSE_SHOW" then
        if addon.InstallModernAuctionHooks then
            addon.InstallModernAuctionHooks()
        end

    elseif event == "BAG_UPDATE" then
        -- If bag scan panel is open, refresh it
        if addon.bagScanResults and addon.mainFrame and addon.mainFrame:IsShown() then
            addon.bagScanStale = true
        end

    elseif event == "BAG_UPDATE_DELAYED" then
        -- Check batch item status (mark DE'd items as completed)
        if addon.chardb and addon.chardb.batch and #addon.chardb.batch > 0 then
            if bagDiffTimer then bagDiffTimer:Cancel() end
            bagDiffTimer = C_Timer.NewTimer(0.5, function()
                bagDiffTimer = nil
                addon.CheckBatchItemStatus()
                if addon.DetectRareProc then addon.DetectRareProc() end
                if addon.RefreshResultsDiff then
                    addon.RefreshResultsDiff()
                end
                if addon.RefreshBatchList then
                    addon.RefreshBatchList()
                end
                if addon.RefreshSummary then
                    addon.RefreshSummary()
                end
                if addon.UpdateDEButton then
                    addon.UpdateDEButton()
                end
            end)
        -- Also handle snapshot-only case (no batch but snapshot active)
        elseif addon.chardb and addon.chardb.matSnapshot then
            if bagDiffTimer then bagDiffTimer:Cancel() end
            bagDiffTimer = C_Timer.NewTimer(0.5, function()
                bagDiffTimer = nil
                if addon.RefreshResultsDiff then
                    addon.RefreshResultsDiff()
                end
            end)
        end
    end
end)

----------------------------------------------------------------------
-- 12. SLASH COMMANDS
----------------------------------------------------------------------

SLASH_DEPROF1 = "/de"
SLASH_DEPROF2 = "/deprof"
SLASH_DEPROF3 = "/deprofitcalc"

SlashCmdList["DEPROF"] = function(msg)
    msg = (msg or ""):lower():trim()

    if msg == "" then
        -- ShowMainWindow's OnShow handler clears any in-progress batch,
        -- scans bags, and switches to the Input tab. /de just opens the
        -- window — the user clicks Add Selected when ready.
        if addon.ShowMainWindow then
            addon.ShowMainWindow()
        elseif addon.mainFrame then
            addon.mainFrame:Show()
        end

        if addon.UpdateAddSelectedButton then addon.UpdateAddSelectedButton() end

    elseif msg == "toggle" then
        if addon.mainFrame then
            if addon.mainFrame:IsShown() then
                addon.mainFrame:Hide()
            else
                addon.mainFrame:Show()
            end
        end

    elseif msg == "prices" then
        addon.Print("Current AH Prices:")
        for _, matKey in ipairs(addon.ALL_MATS) do
            local price = addon.db.prices[matKey] or 0
            if price > 0 then
                addon.Print(string.format("  %s: %s",
                    addon.MAT_NAMES[matKey], addon.FormatGSC(price)))
            end
        end
        addon.Print(string.format("  EV per DE (%s): %s",
            addon.db.activeTable, addon.FormatGSC(addon.CalcEVPerDE())))

    elseif msg == "reset" then
        addon.ClearBatch()
        addon.Print("Batch cleared.")

    elseif msg == "scan" then
        local results = addon.ScanBags()
        if #results == 0 then
            addon.Print("No disenchantable items (iLvl 5+) found in bags.")
        else
            addon.Print(string.format("Found %d disenchantable items in bags:", #results))
            for i, item in ipairs(results) do
                local ev = addon.CalcEVForTable(item.deTable)
                local tbl = addon.DE_TABLES[item.deTable]
                addon.Print(string.format("  %d. %s (iLvl %d, %s) — EV: %s",
                    i, item.name, item.iLevel, tbl and tbl.label or "?",
                    addon.FormatGSC(ev)))
            end
        end

    elseif msg == "tables" then
        addon.Print("Available DE tables:")
        for key, tbl in pairs(addon.DE_TABLES) do
            local ev = addon.CalcEVForTable(key)
            local active = (key == addon.db.activeTable) and " [ACTIVE]" or ""
            addon.Print(string.format("  %s — EV: %s%s", tbl.label, addon.FormatGSC(ev), active))
        end

    elseif msg == "history" then
        local h = addon.db.history
        if #h == 0 then
            addon.Print("No saved results yet.")
        else
            addon.Print(string.format("Saved Results: %d batches", #h))
            for i, entry in ipairs(h) do
                addon.Print(string.format("  %d. %s — %d items — %s profit",
                    i, entry.label, entry.items, addon.FormatGSC(entry.profit)))
            end
            local totals = addon.CalcAllTime()
            if totals then
                addon.Print(string.format("  All-Time: %d items, %s invested, %s profit (%.1f%% ROI)",
                    totals.items, addon.FormatGSC(totals.invested),
                    addon.FormatGSC(totals.profit), totals.roi))
            end
        end

    elseif msg == "debug" then
        addon.debug = not addon.debug
        addon.Print("Debug mode: " .. (addon.debug and "|cff00ff00ON|r" or "|cffff4040OFF|r"))
        if addon.debug then
            addon.Print("Now click DE Next or manually disenchant an item. Debug info will appear in chat.")
            local nextItem = addon.GetNextDEItem()
            if nextItem then
                addon.DebugPrint(string.format("Next DE item: %s (bag=%s, slot=%s, deTable=%s, link=%s)",
                    tostring(nextItem.name), tostring(nextItem.bag), tostring(nextItem.slot),
                    tostring(nextItem.deTable), tostring(nextItem.itemLink)))
            else
                addon.DebugPrint("GetNextDEItem() returned nil — no items with bag/slot in batch")
            end
            local total, remaining = addon.CountRemainingItems()
            addon.DebugPrint(string.format("Batch: %d total, %d remaining", total, remaining))
            addon.DebugPrint(string.format("SecureBtn exists: %s", tostring(addon.deBtn ~= nil)))
            if addon.deBtn then
                addon.DebugPrint(string.format("  type attr: %s", tostring(addon.deBtn:GetAttribute("type"))))
                addon.DebugPrint(string.format("  spell attr: %s", tostring(addon.deBtn:GetAttribute("spell"))))
                addon.DebugPrint(string.format("  enabled: %s, shown: %s",
                    tostring(addon.deBtn:IsEnabled()), tostring(addon.deBtn:IsShown())))
            end
        end

    elseif msg == "ad" then
        local avg = addon.GetAvgADPrice()
        if avg then
            local data = addon.db.adPrices
            local sellPrice = addon.db.prices.ad
            local cutAmount = math.floor(sellPrice * addon.AH_CUT + 0.5)
            local netSell = sellPrice - cutAmount
            local profitPer = netSell - avg
            local qty = data.count
            addon.Print(string.format("|cff9999ffArcane Dust Tracker|r"))
            addon.Print(string.format("  Avg buy price: %s (%d units tracked)",
                addon.FormatGSC(avg), qty))
            addon.Print(string.format("  Current AH sell price: %s", addon.FormatGSC(sellPrice)))
            addon.Print(string.format("  AH cut (5%%): -%s", addon.FormatGSC(cutAmount)))
            addon.Print(string.format("  Net after cut: %s", addon.FormatGSC(netSell)))
            if profitPer > 0 then
                addon.Print(string.format("  |cff1eff00Profit per dust: %s (%.1f%% ROI)|r",
                    addon.FormatGSC(profitPer), profitPer / avg * 100))
            else
                addon.Print(string.format("  |cffff4040Loss per dust: %s|r",
                    addon.FormatGSC(profitPer)))
            end
            -- Show recent price range from purchase history
            if data.purchases and #data.purchases > 0 then
                local minP, maxP = data.purchases[1].price, data.purchases[1].price
                local recent20 = {}
                for i = math.max(1, #data.purchases - 19), #data.purchases do
                    local p = data.purchases[i]
                    if p.price < minP then minP = p.price end
                    if p.price > maxP then maxP = p.price end
                    table.insert(recent20, p)
                end
                addon.Print(string.format("  Price range: %s – %s (last %d buys)",
                    addon.FormatGSC(minP), addon.FormatGSC(maxP), #recent20))
                -- Breakeven sell price (what you'd need to list at to cover avg buy + 5% cut)
                local breakeven = math.ceil(avg / (1 - addon.AH_CUT))
                addon.Print(string.format("  Breakeven sell price: %s", addon.FormatGSC(breakeven)))
            end
        else
            addon.Print("No Arcane Dust purchases tracked yet. Buy AD from AH to start tracking.")
        end

    elseif msg == "ad reset" then
        addon.db.adPrices = { totalCost = 0, count = 0, purchases = {} }
        addon.Print("Arcane Dust price tracking reset.")

    elseif msg == "flip" or msg == "flip history" or msg == "flip reset" or msg == "all" then
        addon.Print("The separate flip workspace was removed. Use /cloth for Netherweave tracking.")

    elseif msg == "ev" then
        for key, tbl in pairs(addon.DE_TABLES) do
            local ev = addon.CalcEVForTable(key)
            local breakdown = addon.CalcEVBreakdownForTable(key)
            addon.Print(string.format("── %s (EV: %s) ──", tbl.label, addon.FormatGSC(ev)))
            for matKey, yieldVal in pairs(addon.YIELD_CACHE[key]) do
                addon.Print(string.format("  %s: yield %.3f × %s = %s",
                    addon.MAT_SHORT[matKey], yieldVal,
                    addon.FormatGSC(addon.db.prices[matKey] or 0),
                    addon.FormatGSC(breakdown[matKey] or 0)))
            end
        end

    else
        addon.Print("Commands:")
        addon.Print("  /de — Toggle calculator window")
        addon.Print("  /de prices — Show current AH prices + EV")
        addon.Print("  /de ev — Show EV breakdown for all tables")
        addon.Print("  /de tables — List all DE yield tables")
        addon.Print("  /de scan — Scan bags for DE-able items")
        addon.Print("  /de reset — Clear current batch")
        addon.Print("  /de history — Show saved results")
        addon.Print("  /de ad — Arcane Dust buy/sell tracker")
        addon.Print("  /de debug — Toggle debug mode")
    end
end
