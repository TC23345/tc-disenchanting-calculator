----------------------------------------------------------------------
-- DEProfitCalc  –  ui/Hotkey.lua
-- DE hotkey capture system: state machine + override-binding application.
--
-- The hotkey *settings UI* (Set/Confirm/Cancel/Stop buttons + status labels)
-- still lives in UI.lua's Settings section for now; this file just exposes
-- addon.UpdateHotkeySettingsUI as a stub-friendly hook so callers can fire it
-- before the settings widgets exist (Init order: Hotkey.lua loads, then UI.lua
-- defines the real addon.UpdateHotkeySettingsUI inside InitUI's Settings
-- section). The OnKeyDown handler on the main frame (in UI.lua) consults
-- addon.HandleDEHotkeyCapture and addon.CurrentKeyMatchesConfiguredHotkey
-- exposed here.
----------------------------------------------------------------------

local addon = DEProfitCalc

local HOTKEY_CAPTURE_INVALID = {
    LSHIFT = true, RSHIFT = true,
    LCTRL = true,  RCTRL = true,
    LALT = true,   RALT = true,
    UNKNOWN = true,
}

local function GetConfiguredDEHotkey()
    local key = addon.db and addon.db.deHotkey
    if type(key) == "string" and key ~= "" then
        return key
    end
    return nil
end

-- Promoted to addon.X so UpdateHotkeySettingsUI in UI.lua (Settings section)
-- can render the current/pending binding label.
function addon.FormatHotkeyForDisplay(key)
    if not key or key == "" then
        return "Unbound"
    end
    return (GetBindingText and GetBindingText(key, "KEY_")) or key
end

local function BuildCapturedHotkey(key)
    if not key or HOTKEY_CAPTURE_INVALID[key] then
        return nil, "That key can't be bound by itself."
    end
    if key == "ESCAPE" then
        return nil, "Escape can't be used here. Use Stop Recording instead."
    end

    local binding = key
    if IsShiftKeyDown and IsShiftKeyDown() then
        binding = "SHIFT-" .. binding
    end
    if IsControlKeyDown and IsControlKeyDown() then
        binding = "CTRL-" .. binding
    end
    if IsAltKeyDown and IsAltKeyDown() then
        binding = "ALT-" .. binding
    end
    return binding
end

-- Promoted to addon.X so the main frame's OnKeyDown handler (in UI.lua) can
-- detect when the user pressed the configured DE hotkey on Tab 1.
function addon.CurrentKeyMatchesConfiguredHotkey(key)
    local configured = GetConfiguredDEHotkey()
    if not configured then
        return false
    end
    local binding = BuildCapturedHotkey(key)
    return binding == configured
end

-- Promoted to addon.X so the Settings section in UI.lua can expose its current
-- binding label. UpdateHotkeySettingsUI (defined later in UI.lua's InitUI)
-- reads this for its "Current DE hotkey: …" rendering.
function addon.GetConfiguredDEHotkey()
    return GetConfiguredDEHotkey()
end

function addon.ApplyDEHotkeyBinding()
    local frame = addon.mainFrame
    if not frame or InCombatLockdown() then
        return
    end
    ClearOverrideBindings(frame)
    -- Hotkey capture mode owns the keyboard while it's active; don't fight it.
    if addon.hotkeyCapture and addon.hotkeyCapture.mode == "recording" then
        frame:EnableKeyboard(true)
        return
    end
    local key = GetConfiguredDEHotkey()
    if key and addon.activeTab ~= 1 then
        -- Tab 2/3: disable OnKeyDown on the main frame so the override
        -- binding can route the keypress to DEProfitCalcDEButton without
        -- the frame consuming it. isPriority=true beats any default
        -- binding (e.g., backtick can be a chat-focus key on some clients).
        frame:EnableKeyboard(false)
        SetOverrideBindingClick(frame, true, key, "DEProfitCalcDEButton")
    else
        -- Tab 1 (or no key configured): keyboard on so OnKeyDown can run
        -- the AddSelected shortcut. No override binding.
        frame:EnableKeyboard(true)
    end
end

function addon.StopDEHotkeyCapture(silent)
    addon.hotkeyCapture = addon.hotkeyCapture or {}
    addon.hotkeyCapture.mode = "idle"
    addon.hotkeyCapture.pendingKey = nil

    if addon.mainFrame then
        addon.mainFrame:EnableKeyboard(true)
        addon.mainFrame:SetPropagateKeyboardInput(true)
    end

    if addon.UpdateHotkeySettingsUI then
        addon.UpdateHotkeySettingsUI()
    end

    if not silent and addon.Print then
        addon.Print("Hotkey capture stopped.")
    end
end

function addon.StartDEHotkeyCapture()
    addon.hotkeyCapture = addon.hotkeyCapture or {}
    addon.hotkeyCapture.mode = "recording"
    addon.hotkeyCapture.pendingKey = nil

    if addon.mainFrame then
        addon.mainFrame:EnableKeyboard(true)
        addon.mainFrame:SetPropagateKeyboardInput(false)
    end

    if addon.UpdateHotkeySettingsUI then
        addon.UpdateHotkeySettingsUI()
    end
    if addon.Print then
        addon.Print("Press a key for Disenchant Next.")
    end
end

function addon.ConfirmDEHotkeyCapture()
    local capture = addon.hotkeyCapture or {}
    local key = capture.pendingKey
    if not key then
        return
    end

    if addon.db then
        addon.db.deHotkey = key
    end

    addon.StopDEHotkeyCapture(true)
    if addon.mainFrame and addon.mainFrame:IsShown() then
        addon.ApplyDEHotkeyBinding()
    end

    if addon.Print then
        addon.Print("Disenchant Next hotkey set to " .. addon.FormatHotkeyForDisplay(key) .. ".")
    end
end

function addon.CancelDEHotkeyPending()
    addon.hotkeyCapture = addon.hotkeyCapture or {}
    addon.hotkeyCapture.pendingKey = nil
    addon.hotkeyCapture.mode = "recording"

    if addon.mainFrame then
        addon.mainFrame:EnableKeyboard(true)
        addon.mainFrame:SetPropagateKeyboardInput(false)
    end

    if addon.UpdateHotkeySettingsUI then
        addon.UpdateHotkeySettingsUI()
    end
    if addon.Print then
        addon.Print("Hotkey not saved. Press another key.")
    end
end

function addon.HandleDEHotkeyCapture(key)
    local capture = addon.hotkeyCapture
    if not capture or capture.mode ~= "recording" then
        return
    end

    local binding, err = BuildCapturedHotkey(key)
    if not binding then
        if err and addon.Print then
            addon.Print(err)
        end
        return
    end

    capture.pendingKey = binding
    capture.mode = "pending"

    if addon.mainFrame then
        addon.mainFrame:EnableKeyboard(false)
        addon.mainFrame:SetPropagateKeyboardInput(true)
    end

    if addon.UpdateHotkeySettingsUI then
        addon.UpdateHotkeySettingsUI()
    end
    if addon.Print then
        addon.Print("Captured " .. addon.FormatHotkeyForDisplay(binding) .. ". Confirm or cancel.")
    end
end
