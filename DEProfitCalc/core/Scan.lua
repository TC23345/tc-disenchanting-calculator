----------------------------------------------------------------------
-- DEProfitCalc  –  core/Scan.lua
-- Bag scanning, mat snapshots, and mailbox COD/AH delivery scanning.
-- Loads after core/Batch.lua and before Core.lua per the .toc.
--
-- Public surface (all on addon = DEProfitCalc):
--   addon.ScanBags()             — find DE-eligible green/blue/epic items in bags
--   addon.AddSelectedFromScan()  — push selected scan results into the active batch
--   addon.ScanBagsForMats()      — count current enchanting mats in bags
--   addon.SnapshotMatInventory() — save baseline mat counts for diffing
--   addon.DiffMatInventory()     — diff current bags vs snapshot to detect DE gains
--   addon.ClearSnapshot()        — drop the saved mat snapshot
--   addon.ScanMailbox()          — process mailbox for AH purchase / COD / gift mail
--
-- Cross-file dependencies (resolved at call time, not load time):
--   addon.AddItem            (core/Batch.lua, loads earlier — safe)
--   addon.ClassifyItem       (core/Calc.lua, loads earlier — safe)
--   addon.GetTrackedPurchaseCost,
--   addon.CachePurchasePrice,
--   addon.StorePriceEntry,
--   addon.FetchPriceEntry,
--   addon.Print, addon.FormatGSC,
--   addon.MAT_ITEM_IDS, addon.ALL_MATS, addon.db, addon.chardb
--   — all available by the time these functions are invoked from event
--     handlers / UI callbacks (post PLAYER_LOGIN).
----------------------------------------------------------------------

DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

----------------------------------------------------------------------
-- Bag API compatibility shim
-- TBC Anniversary uses the modern client where the old bag API was
-- moved to the C_Container namespace.  C_Container.GetContainerItemInfo
-- also returns a TABLE instead of multiple return values.
----------------------------------------------------------------------
local GetNumSlots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
local GetItemInfoC = C_Container and C_Container.GetContainerItemInfo or GetContainerItemInfo
local USE_NEW_CONTAINER_API = (C_Container ~= nil)

----------------------------------------------------------------------
-- ScanBags  —  find disenchantable equipment (green, blue, purple)
-- Returns a list of { name, itemLink, iLevel, itemType, deTable,
--                     bag, slot, quality, texture, ... }
-- Quality: 2=Uncommon(green), 3=Rare(blue), 4=Epic(purple)
----------------------------------------------------------------------
function addon.ScanBags()
    local results = {}

    for bag = 0, 4 do
        local numSlots = GetNumSlots(bag)
        if numSlots then
            for slot = 1, numSlots do
                local texture, quality, itemLink

                if USE_NEW_CONTAINER_API then
                    -- Modern API returns a table (or nil if slot is empty)
                    local info = GetItemInfoC(bag, slot)
                    if info then
                        texture  = info.iconFileID
                        quality  = info.quality
                        itemLink = info.hyperlink
                    end
                else
                    -- Legacy API returns multiple values
                    texture, _, _, quality, _, _, itemLink = GetItemInfoC(bag, slot)
                end

                -- Quality 2+ = disenchantable (green, blue, purple)
                if itemLink and quality and quality >= 2 and quality <= 4 then
                    local name, _, _, iLevel, _, itemType, itemSubType, _, itemEquipLoc = GetItemInfo(itemLink)
                local itemID = GetItemInfoInstant and GetItemInfoInstant(itemLink)
                if not itemID then
                    itemID = tonumber(itemLink:match("item:(%d+)"))
                end

                    -- Only include Armor and Weapon types (not recipes, bags, etc.)
                    if name and iLevel and (itemType == "Armor" or itemType == "Weapon") then
                    local itemSuffix = itemLink and tonumber((itemLink:match("|Hitem:[^|]+|h") or ""):match("item:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:|]+)")) or nil
                        local deTableKey = addon.ClassifyItem(iLevel, itemType, quality)

                        -- ClassifyItem returns nil for items below our supported range
                        if deTableKey then
                            table.insert(results, {
                                name      = name,
                                itemLink  = itemLink,
                                iLevel    = iLevel,
                                itemID    = itemID,
                                itemSuffix = itemSuffix,
                                itemType  = itemType,
                                subType   = itemSubType,
                                equipLoc  = itemEquipLoc,
                                deTable   = deTableKey,
                                bag       = bag,
                                slot      = slot,
                                quality   = quality,
                                texture   = texture,
                                selected  = true,  -- default: selected for batch
                            })
                        end
                    end
                end
            end
        end
    end

    -- Sort by bag/slot for consistent display
    table.sort(results, function(a, b)
        if a.bag == b.bag then return a.slot < b.slot end
        return a.bag < b.bag
    end)

    addon.bagScanResults = results
    return results
end

----------------------------------------------------------------------
-- AddSelectedFromScan  —  push selected scan results into the active batch
----------------------------------------------------------------------
function addon.AddSelectedFromScan()
    if not addon.bagScanResults then return 0 end

    local added = 0
    local scanState = { offsets = {} }
    for _, item in ipairs(addon.bagScanResults) do
        if item.selected then
            -- AH/COD tracked price first
            local cost = addon.GetTrackedPurchaseCost(item, scanState) or 0

            -- If we don't have a paid cost, attribute the item to the mail
            -- sender we most recently saw for this itemLink (see ScanMailbox).
            local sender = nil
            if cost == 0 and item.itemLink and addon.db and addon.db.mailSenderCache then
                local entry = addon.db.mailSenderCache[item.itemLink]
                if entry then sender = entry.sender end
            end

            addon.AddItem(
                item.name,
                cost,
                item.deTable,
                item.itemLink,
                item.bag,
                item.slot,
                item.quality,
                sender,
                item.texture
            )
            added = added + 1
        end
    end

    if added > 0 then
        addon.Print(string.format("Added %d items from bags.", added))
        -- Auto-snapshot inventory so we can detect new materials from DE
        addon.SnapshotMatInventory()
    end

    return added
end

----------------------------------------------------------------------
-- ScanMailbox  —  process inbox for AH purchase deliveries, COD mail,
-- gift mail (sender attribution), and AH sale gold.
-- Called from the MAIL_SHOW event handler in Core.lua.
----------------------------------------------------------------------
function addon.ScanMailbox()
    if not addon.db then return end
    if not addon.db.priceLog then addon.db.priceLog = {} end

    local numItems = GetInboxNumItems()
    local found = 0
    local codFound = 0
    local codItems = 0

    for i = 1, numItems do
        -- Modern client uses GetInboxHeaderInfo for mail headers;
        -- GetInboxItem(index) was split into GetInboxHeaderInfo(index)
        local _, _, sender, subject, money, CODAmount, daysLeft, hasItem
        if GetInboxHeaderInfo then
            _, _, sender, subject, money, CODAmount, daysLeft, hasItem = GetInboxHeaderInfo(i)
        else
            _, _, sender, subject, money, CODAmount, daysLeft, hasItem = GetInboxItem(i, 1)
        end

        -- AH purchase mails come from "Auction House" with the item attached
        if sender and (sender == "Auction House" or sender:find("Auction")) then
            if hasItem then
                local itemLink = GetInboxItemLink(i)
                if itemLink then
                    local cached = addon.FetchPriceEntry(addon.ahPriceCache, itemLink)
                    if cached then
                        addon.StorePriceEntry(addon.db.priceLog, itemLink, {
                            cost = cached.cost,
                            time = cached.time,
                            source = "ah_buyout",
                        })
                        found = found + 1
                    else
                        local existingEntry = addon.FetchPriceEntry(addon.db.priceLog, itemLink)
                        if not existingEntry then
                            addon.StorePriceEntry(addon.db.priceLog, itemLink, {
                                cost = 0,
                                time = time(),
                                source = "ah_mail_unknown",
                            })
                        end
                    end
                end
            end

        -- COD mail: split cost evenly across all attachments
        elseif CODAmount and CODAmount > 0 and hasItem then
            local attachCount = 0
            for attachIdx = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                if GetInboxItemLink(i, attachIdx) then
                    attachCount = attachCount + 1
                end
            end
            if attachCount > 0 then
                local perItemCost = math.floor(CODAmount / attachCount + 0.5)
                for attachIdx = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                    local itemLink = GetInboxItemLink(i, attachIdx)
                    if itemLink then
                        addon.CachePurchasePrice(itemLink, perItemCost, nil, nil, nil, 1, "cod_mail")
                        addon.StorePriceEntry(addon.db.priceLog, itemLink, {
                            cost   = perItemCost,
                            time   = time(),
                            source = "cod_mail",
                        })
                    end
                end
                codFound = codFound + 1
                codItems = codItems + attachCount
                local name = GetInboxItemLink(i, 1) and (GetItemInfo(GetInboxItemLink(i, 1)) or "items") or "items"
                addon.Print(string.format("Tracked COD: %d× %s at %s each (total %s)",
                    attachCount, name, addon.FormatGSC(perItemCost), addon.FormatGSC(CODAmount)))
            end

        -- Player-to-player gift mail (no COD, no AH): remember the sender so we can
        -- attribute free items on the Analysis tab (e.g. alt -> main transfers).
        elseif sender and hasItem then
            addon.db.mailSenderCache = addon.db.mailSenderCache or {}
            for attachIdx = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local itemLink = GetInboxItemLink(i, attachIdx)
                if itemLink then
                    addon.db.mailSenderCache[itemLink] = {
                        sender = sender,
                        time   = time(),
                    }
                end
            end
        end
    end

    if found > 0 then
        addon.Print(string.format("Matched %d AH purchase prices from mail.", found))
    end
    if codFound > 0 then
        addon.Print(string.format("Tracked %d COD mail(s), %d items total.", codFound, codItems))
    end
end

----------------------------------------------------------------------
-- Mat inventory snapshot / diff
----------------------------------------------------------------------

-- Reverse lookup: numeric item ID → mat key (for bag scanning).
-- Built from addon.MAT_ITEM_IDS which is { matKey = numericID }.
-- core/Constants.lua loads before this file, so MAT_ITEM_IDS is ready here.
addon.ITEM_ID_TO_MAT = {}
for matKey, itemID in pairs(addon.MAT_ITEM_IDS) do
    addon.ITEM_ID_TO_MAT[itemID] = matKey
end

--- Scan bags for enchanting materials and return counts
--- Used to auto-fill the Actual Results inputs
function addon.ScanBagsForMats()
    local counts = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        counts[matKey] = 0
    end

    for bag = 0, 4 do
        local numSlots = GetNumSlots(bag)
        if numSlots then
            for slot = 1, numSlots do
                local itemID, itemCount

                if USE_NEW_CONTAINER_API then
                    local info = GetItemInfoC(bag, slot)
                    if info then
                        itemID    = info.itemID
                        itemCount = info.stackCount or 1
                    end
                else
                    -- Legacy: GetContainerItemInfo returns texture, count, locked, quality, readable, lootable, link
                    local _, count = GetItemInfoC(bag, slot)
                    if count then
                        itemCount = count
                        -- Get itemID from GetContainerItemID
                        local id = GetContainerItemID and GetContainerItemID(bag, slot)
                        itemID = id
                    end
                end

                if itemID and addon.ITEM_ID_TO_MAT[itemID] then
                    local matKey = addon.ITEM_ID_TO_MAT[itemID]
                    -- Guard: ITEM_ID_TO_MAT may contain keys outside ALL_MATS
                    -- (e.g. "bolt" from the Cloth Tracker side) that we never
                    -- seeded in `counts`. Skip those so we don't nil-index.
                    if counts[matKey] ~= nil then
                        counts[matKey] = counts[matKey] + (itemCount or 1)
                    end
                end
            end
        end
    end

    return counts
end

--- Take a snapshot of current material inventory as a baseline before disenchanting
function addon.SnapshotMatInventory()
    if not addon.chardb then return end
    local counts = addon.ScanBagsForMats()
    addon.chardb.matSnapshot = {
        counts    = counts,
        timestamp = time(),
    }
    addon.Print("Inventory snapshot taken.")
    return addon.chardb.matSnapshot
end

--- Compare current material inventory against the saved snapshot
--- Returns a diff table: { [matKey] = newCount } (only positive gains)
function addon.DiffMatInventory()
    if not addon.chardb or not addon.chardb.matSnapshot then return nil end
    local snapshot = addon.chardb.matSnapshot.counts
    local current  = addon.ScanBagsForMats()
    local diff     = {}
    local hasAny   = false

    for _, matKey in ipairs(addon.ALL_MATS) do
        local gained = (current[matKey] or 0) - (snapshot[matKey] or 0)
        diff[matKey] = math.max(0, gained)
        if diff[matKey] > 0 then hasAny = true end
    end

    return diff, current, hasAny
end

--- Clear the inventory snapshot
function addon.ClearSnapshot()
    if addon.chardb then
        addon.chardb.matSnapshot = nil
    end
end
