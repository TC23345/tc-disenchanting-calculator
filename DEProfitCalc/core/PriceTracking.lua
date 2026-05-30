----------------------------------------------------------------------
-- DEProfitCalc  –  core/PriceTracking.lua
-- AH price tracking, purchase queues, AH hooks (legacy + modern),
-- TSM/Auctionator price pull, and Arcane Dust purchase tracking.
-- All cross-file callers reach this surface through the addon.X
-- namespace; the helpers below remain file-local.
----------------------------------------------------------------------

DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

----------------------------------------------------------------------
-- Arcane Dust price tracking
----------------------------------------------------------------------

--- Record an Arcane Dust purchase (totalCost for qty units)
function addon.TrackADPurchase(totalCost, qty)
    if not addon.db then return end
    if not addon.db.adPrices then
        addon.db.adPrices = { totalCost = 0, count = 0, purchases = {} }
    end
    addon.db.adPrices.totalCost = addon.db.adPrices.totalCost + totalCost
    addon.db.adPrices.count = addon.db.adPrices.count + qty
    -- Store individual purchases for price history (keep last 100)
    local unitPrice = math.floor(totalCost / qty + 0.5)
    table.insert(addon.db.adPrices.purchases, {
        price = unitPrice,
        qty   = qty,
        time  = time(),
    })
    while #addon.db.adPrices.purchases > 100 do
        table.remove(addon.db.adPrices.purchases, 1)
    end
    local avg = addon.GetAvgADPrice()
    addon.Print(string.format("AD avg buy: %s (%d tracked) | Sell at %s nets %s/ea after 5%% cut",
        addon.FormatGSC(avg), addon.db.adPrices.count,
        addon.FormatGSC(addon.db.prices.ad),
        addon.FormatGSC(math.floor(addon.db.prices.ad * (1 - addon.AH_CUT) - avg + 0.5))))
end

--- Get the running average Arcane Dust buy price (per unit, in copper)
function addon.GetAvgADPrice()
    if not addon.db or not addon.db.adPrices then return nil end
    local data = addon.db.adPrices
    if data.count == 0 then return nil end
    return math.floor(data.totalCost / data.count + 0.5)
end

--- Calculate profit for buying AD at avgBuy and selling at the current AH price
function addon.CalcADFlipProfit()
    local avg = addon.GetAvgADPrice()
    if not avg then return nil end
    local sellPrice = addon.db.prices.ad
    local netSell = math.floor(sellPrice * (1 - addon.AH_CUT) + 0.5)
    return netSell - avg, avg, sellPrice, netSell
end

----------------------------------------------------------------------
-- AH purchase price tracking
----------------------------------------------------------------------

-- Cache of recently purchased AH items: { [itemLink] = { cost, timestamp } }
-- This gets populated when we detect AH buyouts
addon.ahPriceCache = {}
local PURCHASE_QUEUE_TTL = 7 * 24 * 60 * 60
local MAX_PURCHASE_QUEUE = 200

local function GetPriceKeyVariants(itemLink, itemName, itemID, itemSuffix)
    local keys = {}
    local seen = {}
    local function AddKey(key)
        if key and key ~= "" and not seen[key] then
            seen[key] = true
            table.insert(keys, key)
        end
    end

    if itemLink then
        AddKey(itemLink)

        local displayName = itemLink:match("%[(.-)%]")
        if displayName and displayName ~= "" then
            AddKey("name:" .. displayName)
            if not itemName or itemName == "" then
                itemName = displayName
            end
        end
    end

    local itemString = itemLink and itemLink:match("|H(item:[^|]+)|h") or nil
    if itemString then
        AddKey(itemString)

        local fields = {}
        for field in itemString:gmatch("[^:]+") do
            table.insert(fields, field)
        end

        if #fields >= 9 then
            AddKey(table.concat({
                fields[1], fields[2], fields[3], fields[4], fields[5],
                fields[6], fields[7], fields[8], fields[9],
            }, ":"))
            if not itemSuffix then
                itemSuffix = tonumber(fields[8])
            end
        end

        if #fields >= 2 then
            AddKey(string.format("itemid:%s", tostring(fields[2] or "")))
            if not itemID then
                itemID = tonumber(fields[2])
            end
        end

        if #fields >= 8 then
            AddKey(string.format("itemname:%s:%s", tostring(fields[2] or ""), tostring(fields[8] or "")))
        end
    end

    if (not itemName or itemName == "") and itemLink then
        itemName = GetItemInfo(itemLink)
    end
    if itemName and itemName ~= "" then
        AddKey("name:" .. itemName)
    end
    if itemID then
        AddKey(string.format("itemid:%s", tostring(itemID)))
        if itemName and itemName ~= "" then
            AddKey(string.format("itemname:%s:%s", tostring(itemID), tostring(itemName)))
        end
        if itemSuffix and itemSuffix ~= 0 then
            AddKey(string.format("itemsuffix:%s:%s", tostring(itemID), tostring(itemSuffix)))
        end
    end

    return keys
end

local function GetPurchaseQueueKey(itemLink, itemName, itemID, itemSuffix)
    if not itemID and itemLink then
        itemID = GetItemInfoInstant and GetItemInfoInstant(itemLink) or tonumber(itemLink:match("item:(%d+)"))
    end
    if (not itemName or itemName == "") and itemLink then
        itemName = itemLink:match("%[(.-)%]") or GetItemInfo(itemLink)
    end

    if itemID and itemSuffix and itemSuffix ~= 0 then
        return string.format("%s:%s", tostring(itemID), tostring(itemSuffix))
    end
    if itemID and itemName and itemName ~= "" then
        return string.format("%s:%s", tostring(itemID), itemName)
    end
    if itemID then
        return string.format("%s", tostring(itemID))
    end
    if itemName and itemName ~= "" then
        return "name:" .. itemName
    end
    return nil
end

local function AddPurchaseQueueEntry(itemLink, costCopper, itemName, itemID, itemSuffix, qty, source)
    if not addon.chardb then
        return
    end
    addon.chardb.purchaseQueues = addon.chardb.purchaseQueues or {}

    local queueKey = GetPurchaseQueueKey(itemLink, itemName, itemID, itemSuffix)
    if not queueKey then
        return
    end

    local queue = addon.chardb.purchaseQueues[queueKey]
    if type(queue) ~= "table" then
        queue = {}
        addon.chardb.purchaseQueues[queueKey] = queue
    end

    qty = math.max(1, tonumber(qty) or 1)
    for _ = 1, qty do
        table.insert(queue, {
            cost = costCopper,
            time = time(),
            source = source or "tracked",
        })
    end
    while #queue > MAX_PURCHASE_QUEUE do
        table.remove(queue, 1)
    end
end

local function NormalizePurchaseCost(costCopper, qty)
    qty = math.max(1, tonumber(qty) or 1)
    costCopper = tonumber(costCopper) or 0
    if qty <= 1 then
        return math.floor(costCopper + 0.5)
    end
    return math.floor(costCopper / qty + 0.5)
end

local function GetValidPurchaseQueue(queue)
    local now = time()
    local valid = {}
    for _, entry in ipairs(queue or {}) do
        if entry and entry.cost and entry.cost > 0 and entry.time and (now - entry.time) < PURCHASE_QUEUE_TTL then
            table.insert(valid, entry)
        end
    end
    return valid
end

-- Promoted to addon namespace so core/Scan.lua (ScanMailbox) can call these.
function addon.StorePriceEntry(store, itemLink, entry, itemName, itemID, itemSuffix)
    if not store or not entry then
        return
    end
    for _, key in ipairs(GetPriceKeyVariants(itemLink, itemName, itemID, itemSuffix)) do
        store[key] = entry
    end
end

function addon.FetchPriceEntry(store, itemLink, itemName, itemID, itemSuffix)
    if not store then
        return nil, nil
    end
    for _, key in ipairs(GetPriceKeyVariants(itemLink, itemName, itemID, itemSuffix)) do
        local entry = store[key]
        if entry then
            return entry, key
        end
    end
    return nil, nil
end

--- Store a purchase price for an item
function addon.CachePurchasePrice(itemLink, costCopper, itemName, itemID, itemSuffix, qty, source)
    if not costCopper then return end
    local perItemCost = NormalizePurchaseCost(costCopper, qty)
    addon.StorePriceEntry(addon.ahPriceCache, itemLink, {
        cost = perItemCost,
        time = time(),
    }, itemName, itemID, itemSuffix)
    AddPurchaseQueueEntry(itemLink, perItemCost, itemName, itemID, itemSuffix, qty, source)
end

--- Retrieve a cached purchase price (within last 2 hours)
function addon.GetCachedPrice(itemLink, itemName, itemID, itemSuffix)
    local cached, cacheKey = addon.FetchPriceEntry(addon.ahPriceCache, itemLink, itemName, itemID, itemSuffix)
    if cached then
        -- Expire after 2 hours (items should be picked up by then)
        if (time() - cached.time) < 7200 then
            return cached.cost
        else
            if cacheKey then addon.ahPriceCache[cacheKey] = nil end
        end
    end

    -- Also check persistent price log (expire after 24 hours)
    local entry, logKey = nil, nil
    if addon.db and addon.db.priceLog then
        entry, logKey = addon.FetchPriceEntry(addon.db.priceLog, itemLink, itemName, itemID, itemSuffix)
    end
    if entry then
        if entry.time and (time() - entry.time) < 86400 then
            return entry.cost
        else
            if logKey then addon.db.priceLog[logKey] = nil end
        end
    end

    return nil
end

function addon.GetTrackedPurchaseCost(item, scanState)
    if not item then
        return nil
    end

    local queueKey = GetPurchaseQueueKey(item.itemLink, item.name, item.itemID, item.itemSuffix)
    if queueKey and addon.chardb and addon.chardb.purchaseQueues then
        local queue = addon.chardb.purchaseQueues[queueKey]
        if type(queue) == "table" then
            local validQueue = GetValidPurchaseQueue(queue)
            local entry = validQueue[1]
            if entry and entry.cost and entry.cost > 0 then
                table.remove(validQueue, 1)
                addon.chardb.purchaseQueues[queueKey] = validQueue
                return entry.cost, "tracked"
            end
            addon.chardb.purchaseQueues[queueKey] = validQueue
        end
    end

    local fallback = addon.GetCachedPrice(item.itemLink, item.name, item.itemID, item.itemSuffix)
    if fallback and fallback > 0 then
        return fallback, "tracked"
    end
    return nil, nil
end

----------------------------------------------------------------------
-- PULL AH PRICES (TSM / Auctionator integration)
----------------------------------------------------------------------

--- Attempt to pull current AH prices for all DE materials from TSM or Auctionator.
--- TSM:  TSM_API.GetCustomPriceValue("DBMinBuyout", "i:<itemID>")
--- Auctionator: Auctionator.API.v1.GetAuctionPriceByItemID("DEProfitCalc", itemID)
function addon.PullAHPrices()
    if not addon.db then return end

    local source = nil   -- "TSM" or "Auctionator"
    local pulled = 0
    local failed = {}

    -- Try TSM first
    if TSM_API and TSM_API.GetCustomPriceValue then
        source = "TSM (DBMinBuyout)"
        for _, matKey in ipairs(addon.ALL_MATS) do
            local itemID = addon.MAT_ITEM_IDS[matKey]
            if itemID then
                local price = TSM_API.GetCustomPriceValue("DBMinBuyout", "i:" .. itemID)
                if not price or price == 0 then
                    -- Fallback to DBMarket if no min buyout data
                    price = TSM_API.GetCustomPriceValue("DBMarket", "i:" .. itemID)
                end
                if price and price > 0 then
                    addon.db.prices[matKey] = price
                    pulled = pulled + 1
                else
                    table.insert(failed, addon.MAT_NAMES[matKey] or matKey)
                end
            end
        end

    -- Try Auctionator second
    elseif Auctionator and Auctionator.API and Auctionator.API.v1
           and Auctionator.API.v1.GetAuctionPriceByItemID then
        source = "Auctionator"
        for _, matKey in ipairs(addon.ALL_MATS) do
            local itemID = addon.MAT_ITEM_IDS[matKey]
            if itemID then
                local ok, price = pcall(
                    Auctionator.API.v1.GetAuctionPriceByItemID,
                    "DEProfitCalc", itemID)
                if ok and price and price > 0 then
                    addon.db.prices[matKey] = price
                    pulled = pulled + 1
                else
                    table.insert(failed, addon.MAT_NAMES[matKey] or matKey)
                end
            end
        end

    else
        addon.Print("No supported AH addon detected (TSM or Auctionator).")
        addon.Print("Install TSM or Auctionator, do a full AH scan, then try again.")
        return
    end

    -- Update the UI inputs to reflect new prices
    if addon.LoadPricesIntoUI then addon.LoadPricesIntoUI() end
    if addon.RefreshBagScan then addon.RefreshBagScan() end
    if addon.RefreshBatchList then addon.RefreshBatchList() end
    if addon.RefreshSummary then addon.RefreshSummary() end

    addon.db.priceLastUpdated = time()

    addon.Print(string.format("Pulled %d/%d material prices from %s.",
        pulled, #addon.ALL_MATS, source))

    if #failed > 0 then
        addon.Print("No data for: " .. table.concat(failed, ", ")
            .. " — do a full AH scan in " .. source .. " first.")
    end
end

----------------------------------------------------------------------
-- AH BUYOUT/BID HOOKS (legacy + modern)
----------------------------------------------------------------------
-- Hook PlaceAuctionBid to capture AH purchase prices at the moment of
-- purchase. This fires for both buyouts and winning bids.
-- Args: listType ("list","bidder","owner"), index, bid (copper)

local function OnAuctionBid(listType, index, bid)
    -- Get the item link BEFORE the auction disappears
    local itemLink = GetAuctionItemLink(listType, index)
    local itemName
    local _, _, qty = GetAuctionItemInfo(listType, index)
    if GetAuctionItemInfo then
        itemName = GetAuctionItemInfo(listType, index)
    end
    if (itemLink or itemName) and bid and bid > 0 then
        local itemID = itemLink and (GetItemInfoInstant and GetItemInfoInstant(itemLink) or tonumber(itemLink:match("item:(%d+)"))) or nil
        local unitCost = NormalizePurchaseCost(bid, qty)
        addon.CachePurchasePrice(itemLink, bid, itemName, itemID, nil, qty, "ah_buyout")

        -- Also store in persistent priceLog
        if addon.db then
            if not addon.db.priceLog then addon.db.priceLog = {} end
            addon.StorePriceEntry(addon.db.priceLog, itemLink, {
                cost   = unitCost,
                time   = time(),
                source = "ah_buyout",
            }, itemName, itemID)
        end

        local name = itemName or (itemLink and GetItemInfo(itemLink)) or "?"
        addon.Print(string.format("Tracked AH purchase: %s for %s",
            name, addon.FormatGSC(bid)))

        if itemLink and not itemID then
            -- Fallback: extract item ID from itemLink format |Hitem:XXXXX:...|h
            itemID = tonumber(itemLink:match("item:(%d+)"))
        end
        qty = qty or 1

        if itemID == addon.CRAFT_ITEM_IDS.arcanedust then
            addon.TrackADPurchase(bid, qty)
        end
    end
end

local modernAuctionHookInstalled = false

local function GetModernBuyQuantity(buyFrame)
    if not buyFrame then
        return 1
    end

    local directQuantity = buyFrame.quantity or buyFrame.selectedQuantity
    if tonumber(directQuantity) and tonumber(directQuantity) > 0 then
        return tonumber(directQuantity)
    end

    local quantityField = buyFrame.QuantityInput or (buyFrame.Quantity and buyFrame.Quantity.InputBox)
    if quantityField then
        if quantityField.GetNumber then
            local value = quantityField:GetNumber()
            if value and value > 0 then
                return value
            end
        end
        if quantityField.GetText then
            local value = tonumber(quantityField:GetText())
            if value and value > 0 then
                return value
            end
        end
    end

    return 1
end

local function GetCommodityPurchaseTotal(itemID, quantity)
    if not C_AuctionHouse or not C_AuctionHouse.GetNumCommoditySearchResults
        or not C_AuctionHouse.GetCommoditySearchResultInfo then
        return nil
    end

    local remaining = math.max(1, tonumber(quantity) or 1)
    local totalCost = 0

    for index = 1, C_AuctionHouse.GetNumCommoditySearchResults(itemID) do
        local resultInfo = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, index)
        if resultInfo then
            local available = math.max(0, (resultInfo.quantity or 0) - (resultInfo.numOwnerItems or 0))
            local take = math.min(remaining, available)
            if take > 0 and resultInfo.unitPrice then
                totalCost = totalCost + (take * resultInfo.unitPrice)
                remaining = remaining - take
                if remaining <= 0 then
                    return totalCost
                end
            end
        end
    end

    return nil
end

function addon.InstallModernAuctionHooks()
    if modernAuctionHookInstalled or not AuctionHouseFrame or not AuctionHouseFrame.ItemBuyFrame
        or not AuctionHouseFrame.ItemBuyFrame.BuyoutFrame
        or not AuctionHouseFrame.ItemBuyFrame.BuyoutFrame.BuyoutButton then
        return
    end

    local buyFrame = AuctionHouseFrame.ItemBuyFrame
    local buyoutButton = buyFrame.BuyoutFrame.BuyoutButton
    buyoutButton:HookScript("OnClick", function()
        local totalCost = buyFrame.BuyoutFrame and buyFrame.BuyoutFrame.price or nil
        local auctionID = buyFrame.auctionID
        local itemKey = buyFrame.itemKey
        local itemID = itemKey and itemKey.itemID or nil
        local itemSuffix = itemKey and itemKey.itemSuffix or nil
        local qty = GetModernBuyQuantity(buyFrame)
        local itemName = (buyFrame.ItemDisplay and buyFrame.ItemDisplay.ItemName and buyFrame.ItemDisplay.ItemName.GetText and buyFrame.ItemDisplay.ItemName:GetText())
            or (itemID and GetItemInfo(itemID))

        if totalCost and totalCost > 0 then
            local perItemCost = NormalizePurchaseCost(totalCost, qty)
            addon.CachePurchasePrice(nil, totalCost, itemName, itemID, itemSuffix, qty, "ah_buyout_modern")
            if addon.db then
                if not addon.db.priceLog then addon.db.priceLog = {} end
                addon.StorePriceEntry(addon.db.priceLog, nil, {
                    cost = perItemCost,
                    time = time(),
                    source = "ah_buyout_modern",
                    auctionID = auctionID,
                }, itemName, itemID, itemSuffix)
            end
            addon.DebugPrint(string.format("Modern AH buy capture: %s x%d for %s total (%s each)",
                tostring(itemName or itemID or "?"), qty, addon.FormatGSC(totalCost), addon.FormatGSC(perItemCost)))
        end
    end)

    if C_AuctionHouse and C_AuctionHouse.ConfirmCommoditiesPurchase then
        hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
            local totalCost = GetCommodityPurchaseTotal(itemID, quantity)
            if not totalCost or totalCost <= 0 then
                return
            end

            local itemName = itemID and GetItemInfo(itemID) or nil
            local perItemCost = NormalizePurchaseCost(totalCost, quantity)
            addon.CachePurchasePrice(nil, totalCost, itemName, itemID, nil, quantity, "ah_buyout_modern")

            if addon.db then
                if not addon.db.priceLog then addon.db.priceLog = {} end
                addon.StorePriceEntry(addon.db.priceLog, nil, {
                    cost = perItemCost,
                    time = time(),
                    source = "ah_buyout_modern",
                }, itemName, itemID)
            end

            if itemID == addon.CRAFT_ITEM_IDS.arcanedust then
                addon.TrackADPurchase(totalCost, quantity)
            end
        end)
    end

    modernAuctionHookInstalled = true
end

-- Safely hook — only if the AH API exists
if PlaceAuctionBid then
    hooksecurefunc("PlaceAuctionBid", OnAuctionBid)
end
