----------------------------------------------------------------------
-- DEProfitCalc  –  core/Batch.lua
-- Active batch lifecycle: add/remove/clear, per-item bag-slot status
-- tracking, "next item to DE" lookup, and the rare-proc detector
-- (Large Prismatic from a green) with its slot-machine sfx.
--
-- Loads after core/Constants.lua / core/DETables.lua / core/Calc.lua
-- and before Core.lua. References to addon.RefreshUI, addon.Print, and
-- addon.DiffMatInventory are resolved at call time, by which point
-- Core.lua and UI.lua have both loaded and registered them.
----------------------------------------------------------------------

DEProfitCalc = DEProfitCalc or {}
local addon = DEProfitCalc

----------------------------------------------------------------------
-- 1. BATCH MANAGEMENT
----------------------------------------------------------------------

--- Add an item to the active batch
function addon.AddItem(name, costCopper, deTableKey, itemLink, bag, slot, quality, sender, texture)
    if not name or name == "" then return end
    if not texture and itemLink and GetItemInfo then
        texture = select(10, GetItemInfo(itemLink))
    end
    table.insert(addon.chardb.batch, {
        name     = name,
        cost     = costCopper or 0,
        deTable  = deTableKey or addon.DEFAULT_DE_TABLE,
        itemLink = itemLink,   -- optional: store for tooltip on hover
        bag      = bag,        -- optional: bag index (for bag scanning)
        slot     = slot,       -- optional: slot index (for bag scanning)
        quality  = quality or 2, -- 2=green, 3=blue, 4=purple
        sender   = sender,     -- optional: mail sender attribution for free items
        texture  = texture,    -- optional: icon texture for featured-item display
    })
    if addon.RefreshUI then addon.RefreshUI() end
end

--- Remove an item from the active batch by index
function addon.RemoveItem(index)
    if addon.chardb.batch[index] then
        table.remove(addon.chardb.batch, index)
        if addon.RefreshUI then addon.RefreshUI() end
    end
end

--- Clear the entire active batch
function addon.ClearBatch()
    addon.chardb.batch = {}
    addon.chardb.actualMats = {}
    for _, matKey in ipairs(addon.ALL_MATS) do
        addon.chardb.actualMats[matKey] = 0
    end
    if addon.ResetLPSStreak then addon.ResetLPSStreak() end
    if addon.RefreshUI then addon.RefreshUI() end
end

----------------------------------------------------------------------
-- 2. BATCH ITEM STATUS TRACKING
----------------------------------------------------------------------

--- Check each batch item's bag/slot to see if it's still there.
--- If the item is gone (or a different item is now in that slot), mark it completed.
--- Items without bag/slot info (manual adds) are skipped.
function addon.CheckBatchItemStatus()
    if not addon.chardb or not addon.chardb.batch then return end

    for _, item in ipairs(addon.chardb.batch) do
        -- Skip items without bag/slot tracking or already completed
        if item.bag and item.slot and not item.completed then
            local itemLink = nil

            if C_Container and C_Container.GetContainerItemInfo then
                local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
                if info then
                    itemLink = info.hyperlink
                end
            elseif GetContainerItemInfo then
                local _, _, _, _, _, _, link = GetContainerItemInfo(item.bag, item.slot)
                itemLink = link
            end

            -- If the slot is empty or has a different item, mark as completed.
            -- Record a timestamp if it was a green so DetectRareProc can attribute
            -- any incoming Large Prismatic Shard to this completion.
            if not itemLink or itemLink ~= item.itemLink then
                item.completed = true
                if (item.quality or 2) == 2 then
                    addon._lastGreenCompleteAt = GetTime()
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- 3. RARE PROC DETECTION (Large Prismatic from a green)
-- TBC yield tables give green 100+ items a ~3% shot at a Large Prismatic
-- Shard. When it happens we play a staggered slot-machine-style sfx:
-- single ding, then dink+fanfare, then a layered jackpot sting.
-- Streak persists through the current batch; ClearBatch and SaveResults
-- reset it via ResetLPSStreak().
----------------------------------------------------------------------

addon._lpsStreak           = 0
addon._lastDiffLPS         = nil  -- lazy: ignore the first tick after load
addon._lastGreenCompleteAt = 0

function addon.ResetLPSStreak()
    addon._lpsStreak = 0
    addon._lastDiffLPS = nil
    addon._lastGreenCompleteAt = 0
end

function addon.PlayRareProcSfx(streak)
    if streak == 1 then
        PlaySound(8960)  -- ReadyCheck finished — bright "ding"
    elseif streak == 2 then
        PlaySound(8960)
        if C_Timer then
            C_Timer.After(0.18, function() PlaySound(888) end)  -- + level-up stinger
        end
    else
        -- Jackpot: layered sting
        PlaySound(8458)  -- UI_RaidBossDefeated (orchestral)
        if C_Timer then
            C_Timer.After(0.20, function() PlaySound(8959) end)  -- raid warning
            C_Timer.After(0.42, function() PlaySound(888)  end)  -- level up
        end
    end
end

function addon.DetectRareProc()
    if not addon.chardb or not addon.chardb.matSnapshot then return end
    local diff = addon.DiffMatInventory()
    if not diff then return end

    local currentLPS = diff.lps or 0
    if addon._lastDiffLPS == nil then
        addon._lastDiffLPS = currentLPS
        return
    end

    local gained = currentLPS - addon._lastDiffLPS
    addon._lastDiffLPS = currentLPS
    if gained <= 0 then return end

    -- Only count as "rare" when a green completed in the last 3s. If a blue
    -- or epic DE produced the shard, the gain is expected — skip the sfx.
    if (GetTime() - (addon._lastGreenCompleteAt or 0)) > 3.0 then return end

    for _ = 1, gained do
        addon._lpsStreak = addon._lpsStreak + 1
        addon.PlayRareProcSfx(addon._lpsStreak)
        addon.Print(string.format(
            "|cffff00ff*** Large Prismatic from a green! *** (streak: %d)|r",
            addon._lpsStreak))
    end
end

--- Count remaining (not yet DE'd) items in the batch
function addon.CountRemainingItems()
    if not addon.chardb or not addon.chardb.batch then return 0, 0 end
    local total = #addon.chardb.batch
    local remaining = 0
    for _, item in ipairs(addon.chardb.batch) do
        if not item.completed then
            remaining = remaining + 1
        end
    end
    return total, remaining
end

--- Get the next non-completed batch item that has bag/slot info (for DE button)
function addon.GetNextDEItem()
    if not addon.chardb or not addon.chardb.batch then return nil end
    for _, item in ipairs(addon.chardb.batch) do
        if not item.completed and item.bag and item.slot then
            return item
        end
    end
    return nil
end
