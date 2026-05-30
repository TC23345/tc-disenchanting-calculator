local addon = DEProfitCalc

----------------------------------------------------------------------
-- LAYOUT ENGINE (per-tab)
--
-- Pure measurement code lifted out of UI.lua. Reads section frames
-- (`addon.sBatch`, `addon.sResults`, `addon.rwPanel`, `addon.resultsContainer`)
-- and tab containers (`addon.tabFrames`) from the shared addon namespace.
-- Those values are written by the per-tab UI builders and the main Init,
-- so LayoutTab is only safe to call after InitUI has run; all current
-- callers either guard with `if addon.LayoutTab then` or are reached via
-- user action post-load.
----------------------------------------------------------------------

-- Mirror of the local in UI.lua. Promote to addon.SECTION_GAP in Phase 5
-- if more files end up needing it; for now, duplicating one integer is
-- cheaper than expanding the public surface.
local SECTION_GAP = 8

function addon.LayoutTab(tabIdx)
    local tf = addon.tabFrames[tabIdx]
    if not tf then return end

    local parentHeight = tf.scrollFrame:GetHeight() or 560

    -- Identify the "flex" section that should expand to fill space.
    -- Input tab deliberately has no flex section — Bag Scanner is capped
    -- at 12 visible rows with its own scrollbar, so the Input tab stacks
    -- its sections at their natural heights.
    local flexSection = nil
    if tabIdx == 2 then flexSection = addon.sBatch
    elseif tabIdx == 3 then flexSection = addon.sResults
    end

    -- First pass: measure total fixed height
    local fixedHeight = 0
    for _, section in ipairs(tf.sections) do
        if section ~= flexSection then
            fixedHeight = fixedHeight + section:GetHeight() + SECTION_GAP
        else
            fixedHeight = fixedHeight + SECTION_GAP  -- gap only, height is dynamic
        end
    end

    -- Calculate flex section size
    if flexSection then
        local available = parentHeight - fixedHeight - 10
        local minHeight = 100
        available = math.max(available, minHeight)
        local contentH = available - 30  -- subtract section title/padding
        flexSection:SetContentHeight(contentH)

        -- Resize the internal scroll frame to match
        if tabIdx == 2 and addon.rwPanel and addon.sBatch then
            -- Featured panel (fixed) + mats panel (fills remaining space)
            local featH = addon.FEATURED_HEIGHT or 78
            local matsY = featH + 8
            addon.rwPanel:ClearAllPoints()
            addon.rwPanel:SetPoint("TOPLEFT", addon.sBatch.content, "TOPLEFT", 0, -matsY)
            addon.rwPanel:SetPoint("TOPRIGHT", addon.sBatch.content, "TOPRIGHT", 0, -matsY)
            local matsH = math.max(200, contentH - featH - 16)
            addon.rwPanel:SetHeight(matsH)
            addon.MATS_PANEL_HEIGHT = matsH
        elseif tabIdx == 3 and addon.resultsContainer and addon.sResults then
            -- Stretch the results container to fill the flex section AND grow
            -- page size so the rows tile the full vertical space — mirroring
            -- how rwPanel fills Tab 2. Overhead below is: summary row (20) +
            -- header row (20) + footer row (28) + small breathing room (8).
            addon.resultsContainer:SetHeight(contentH)
            local RESULTS_ROW_H = 22
            local RESULTS_OVERHEAD = 20 + 20 + 28 + 8
            local fitRows = math.floor((contentH - RESULTS_OVERHEAD) / RESULTS_ROW_H)
            addon.resultsPageSize = math.max(4, fitRows)
            if addon.RefreshHistory then addon.RefreshHistory() end
        end
    end

    -- Second pass: position all sections
    local y = 0
    for _, section in ipairs(tf.sections) do
        section:ClearAllPoints()
        section:SetPoint("TOPLEFT", tf.scrollChild, "TOPLEFT", 0, -y)
        y = y + section:GetHeight() + SECTION_GAP
    end

    -- Update scroll child height so ScrollFrame knows the content size
    tf.scrollChild:SetHeight(y + 10)
end

function addon.LayoutAllTabs()
    for i = 1, #addon.tabFrames do
        addon.LayoutTab(i)
    end
end

--- Alias for old code that calls LayoutPanels
function addon.LayoutPanels()
    addon.LayoutAllTabs()
end
