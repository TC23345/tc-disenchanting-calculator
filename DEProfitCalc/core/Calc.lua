----------------------------------------------------------------------
-- DEProfitCalc  –  core/Calc.lua
-- Currency math, item classification, EV / variance / batch summary
-- calculations. Pure functions of inputs + addon globals (constants,
-- DE tables, SavedVariables prices). No mutation of addon-level state.
--
-- Loads after core/Constants.lua and core/DETables.lua. Reads from
-- DEProfitCalcDB at call time only (post-PLAYER_LOGIN), so it is safe
-- to load before Bootstrap initializes addon.db / addon.chardb.
----------------------------------------------------------------------

DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

----------------------------------------------------------------------
-- 1. CURRENCY HELPERS
----------------------------------------------------------------------

function addon.ToCopper(gold, silver, copper)
    return (gold or 0) * 10000 + (silver or 0) * 100 + (copper or 0)
end

function addon.FromCopper(total)
    local neg = total < 0
    total = math.abs(total)
    local g = math.floor(total / 10000)
    local s = math.floor((total % 10000) / 100)
    local c = total % 100
    return g, s, c, neg
end

function addon.FormatGSC(total)
    local g, s, c, neg = addon.FromCopper(total)
    local prefix = neg and "-" or ""
    return string.format("%s%dg %02ds %02dc", prefix, g, s, c)
end

--- Format copper as "Xg YYs ZZc" with white digits and gold/silver/copper
--- currency letters. Embedded color escapes override the label's SetTextColor
--- for wrapped spans, so set the label to white for correct rendering.
function addon.FormatGSCColored(total)
    local g, s, c, neg = addon.FromCopper(total)
    local prefix = neg and "|cffff4040-|r" or ""
    return string.format(
        "%s|cffffffff%d|r|cffffd100g|r |cffffffff%02d|r|cffc7c7cfs|r |cffffffff%02d|r|cffeda55fc|r",
        prefix, g, s, c)
end

function addon.GetEffectivePrice(price)
    price = tonumber(price) or 0
    if addon.db and addon.db.ahCutEnabled then
        return math.floor(price * (1 - addon.AH_CUT) + 0.5)
    end
    return price
end

function addon.GetPriceForMat(matKey)
    if not addon.db or not addon.db.prices then
        return 0
    end
    return addon.GetEffectivePrice(addon.db.prices[matKey] or 0)
end

----------------------------------------------------------------------
-- 2. ITEM CLASSIFICATION
----------------------------------------------------------------------

--- Determine the DE table key for an item based on iLvl, type, AND quality
--- @param iLevel number   Item level from GetItemInfo
--- @param itemType string "Armor" or "Weapon" from GetItemInfo
--- @param quality number  Item quality: 2=Uncommon(green), 3=Rare(blue), 4=Epic(purple)
--- @return string|nil  DE table key like "100+_armor", "56-65_rare", or nil if unsupported
---
--- Green (quality 2) items use armor/weapon-specific tables with dust/essence.
--- Blue (quality 3) items produce shards (any slot — armor/weapon doesn't matter).
--- Purple (quality 4) items produce crystals (any slot).
function addon.ClassifyItem(iLevel, itemType, quality)
    quality = quality or 2  -- default to green for backward compat

    -- ── Purple (Epic) items ──
    if quality >= 4 then
        if iLevel >= 100 then return "100+_epic"
        elseif iLevel >= 66 then return "66-99_epic"
        elseif iLevel >= 56 then return "56-65_epic"
        elseif iLevel >= 51 then return "51-55_epic"
        elseif iLevel >= 46 then return "46-50_epic"
        elseif iLevel >= 40 then return "40-45_epic"
        else return nil end
    end

    -- ── Blue (Rare) items ──
    if quality >= 3 then
        if iLevel >= 100 then return "100+_rare"
        elseif iLevel >= 66 then return "66-99_rare"
        elseif iLevel >= 56 then return "56-65_rare"
        elseif iLevel >= 51 then return "51-55_rare"
        elseif iLevel >= 46 then return "46-50_rare"
        elseif iLevel >= 41 then return "41-45_rare"
        elseif iLevel >= 36 then return "36-40_rare"
        elseif iLevel >= 31 then return "31-35_rare"
        elseif iLevel >= 26 then return "26-30_rare"
        elseif iLevel >= 1  then return "1-25_rare"
        else return nil end
    end

    -- ── Green (Uncommon) items — armor/weapon matters ──
    local bracket
    if iLevel >= 100 then     bracket = "100+"
    elseif iLevel >= 80 then  bracket = "80-99"
    elseif iLevel >= 66 then  bracket = "66-79"
    elseif iLevel >= 61 then  bracket = "61-65"
    elseif iLevel >= 56 then  bracket = "56-60"
    elseif iLevel >= 51 then  bracket = "51-55"
    elseif iLevel >= 46 then  bracket = "46-50"
    elseif iLevel >= 41 then  bracket = "41-45"
    elseif iLevel >= 36 then  bracket = "36-40"
    elseif iLevel >= 31 then  bracket = "31-35"
    elseif iLevel >= 26 then  bracket = "26-30"
    elseif iLevel >= 21 then  bracket = "21-25"
    elseif iLevel >= 16 then  bracket = "16-20"
    elseif iLevel >= 5  then  bracket = "5-15"
    else return nil end

    local slot
    if addon.WEAPON_TYPES[itemType] then
        slot = "weapon"
    else
        slot = "armor"
    end

    return bracket .. "_" .. slot
end

--- Get the materials list for a given DE table
function addon.GetTableMats(deTableKey)
    local tbl = addon.DE_TABLES[deTableKey or addon.DEFAULT_DE_TABLE]
    return tbl and tbl.mats or addon.DE_TABLES[addon.DEFAULT_DE_TABLE].mats
end

----------------------------------------------------------------------
-- 3. FORMULA ENGINE (per-item DE tables)
----------------------------------------------------------------------

--- Calculate EV for a specific DE table
--- @param deTableKey string  e.g. "100+_armor"
--- @return number  EV in copper
function addon.CalcEVForTable(deTableKey)
    local yields = addon.YIELD_CACHE[deTableKey]
    if not yields then return 0 end
    local ev = 0
    for matKey, yieldVal in pairs(yields) do
        ev = ev + (yieldVal * addon.GetPriceForMat(matKey))
    end
    return math.floor(ev + 0.5)
end

--- Calculate EV breakdown for a specific DE table
function addon.CalcEVBreakdownForTable(deTableKey)
    local yields = addon.YIELD_CACHE[deTableKey]
    if not yields then return {} end
    local result = {}
    for matKey, yieldVal in pairs(yields) do
        result[matKey] = math.floor(yieldVal * addon.GetPriceForMat(matKey) + 0.5)
    end
    return result
end

--- Calculate the EV for the currently selected default DE table (UI convenience)
function addon.CalcEVPerDE()
    local activeTable = (addon.db and addon.db.activeTable) or addon.DEFAULT_DE_TABLE
    return addon.CalcEVForTable(activeTable)
end

--- Calculate per-material EV contribution for the active table
function addon.CalcEVBreakdown()
    local activeTable = (addon.db and addon.db.activeTable) or addon.DEFAULT_DE_TABLE
    return addon.CalcEVBreakdownForTable(activeTable)
end

--- Calculate batch summary — now respects per-item DE tables
function addon.CalcBatchSummary()
    local batch = addon.chardb.batch
    local count = #batch
    if count == 0 then
        return { itemCount = 0, totalInvested = 0, expectedReturn = 0,
                 expectedProfit = 0, avgCost = 0, roi = 0 }
    end

    local invested = 0
    local totalEV = 0
    for _, item in ipairs(batch) do
        invested = invested + item.cost
        local tableKey = item.deTable or addon.DEFAULT_DE_TABLE
        totalEV = totalEV + addon.CalcEVForTable(tableKey)
    end

    local profit = totalEV - invested
    local avgCost = math.floor(invested / count + 0.5)
    local roi = invested > 0 and (profit / invested * 100) or 0

    return {
        itemCount      = count,
        totalInvested  = invested,
        expectedReturn = totalEV,
        expectedProfit = profit,
        avgCost        = avgCost,
        roi            = roi,
    }
end

--- Calculate actual results from user-entered material quantities
function addon.CalcActualResults()
    local actual = addon.chardb.actualMats
    local batch = addon.chardb.batch

    local invested = 0
    for _, item in ipairs(batch) do
        invested = invested + item.cost
    end

    local matValues = {}
    local totalReturn = 0
    for _, matKey in ipairs(addon.ALL_MATS) do
        local qty = actual[matKey] or 0
        local val = math.floor(qty * addon.GetPriceForMat(matKey) + 0.5)
        matValues[matKey] = val
        totalReturn = totalReturn + val
    end

    local profit = totalReturn - invested
    local roi = invested > 0 and (profit / invested * 100) or 0

    return {
        actualReturn = totalReturn,
        actualProfit = profit,
        actualROI    = roi,
        invested     = invested,
        matValues    = matValues,
    }
end

--- Calculate expected vs actual variance
function addon.CalcVariance()
    local actual = addon.chardb.actualMats
    local batch = addon.chardb.batch

    -- Aggregate expected yields across all batch items (per-item tables)
    local expectedYields = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        expectedYields[matKey] = 0
    end

    for _, item in ipairs(batch) do
        local tableKey = item.deTable or addon.DEFAULT_DE_TABLE
        local yields = addon.YIELD_CACHE[tableKey]
        if yields then
            for matKey, yieldVal in pairs(yields) do
                expectedYields[matKey] = expectedYields[matKey] + yieldVal
            end
        end
    end

    local result = { mats = {}, goldVariance = 0 }
    local expectedTotal = 0
    local actualTotal = 0

    for _, matKey in ipairs(addon.ALL_MATS) do
        local expectedQty = expectedYields[matKey]
        local actualQty = actual[matKey] or 0
        local variance = actualQty - expectedQty

        result.mats[matKey] = {
            expected = expectedQty,
            actual   = actualQty,
            variance = variance,
        }

        local price = addon.GetPriceForMat(matKey)
        expectedTotal = expectedTotal + (expectedQty * price)
        actualTotal   = actualTotal   + (actualQty   * price)
    end

    result.goldVariance = math.floor(actualTotal - expectedTotal + 0.5)
    return result
end
