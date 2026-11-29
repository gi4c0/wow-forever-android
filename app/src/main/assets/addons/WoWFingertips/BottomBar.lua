-- Compact bottom bar for a phone screen, bottom to top:
--   1. XP / reputation bar, full width, at the very bottom
--   2. micro menu (character, spells, map...) on the left and bags on the right, enlarged
--   3. pet bar above the micro menu
-- The main action bar (skills 1-12) is hidden. Frame names come from the Forever
-- client (1.60.1): MainActionBar, MicroMenuContainer, BagsBar,
-- MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer, PetActionBar.
--
-- Blizzard re-anchors these frames from several places (Edit Mode layouts, the
-- status bar manager...), so each frame's SetPoint is hooked: whenever anything
-- else moves it, our layout is put back. Turning the option off needs a /reload
-- to get Blizzard's layout back.

local _, ns = ...

local MARGIN = 4
local pending = false
local applying = false

local function place(frame, point, x, y)
    -- Secure frames (main/pet bar) can't be moved in combat; they wait for combat end.
    if InCombatLockdown() and frame:IsProtected() then
        pending = true
        return
    end
    -- SetPoint offsets are in the frame's own scale.
    local s = frame:GetScale()
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, point, x / s, y / s)
end

local function layout(db)
    if MainActionBar then
        if InCombatLockdown() then pending = true else ns.SetHidden(MainActionBar, true) end
    end

    -- XP bar at the very bottom; a second tracked bar (e.g. reputation) stacks on it.
    local y = 0
    for _, bar in ipairs({ MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer }) do
        if bar and bar:IsShown() then
            place(bar, "BOTTOM", 0, y)
            y = y + bar:GetHeight() * bar:GetScale()
        end
    end
    y = y + MARGIN

    local scale = db.menuScale
    local rowHeight = 0
    if MicroMenuContainer and not (InCombatLockdown() and MicroMenuContainer:IsProtected()) then
        MicroMenuContainer:SetScale(scale)
        place(MicroMenuContainer, "BOTTOMLEFT", MARGIN, y)
        rowHeight = MicroMenuContainer:GetHeight() * scale
    end
    if BagsBar and not (InCombatLockdown() and BagsBar:IsProtected()) then
        BagsBar:SetScale(scale)
        place(BagsBar, "BOTTOMRIGHT", -MARGIN, y)
        rowHeight = math.max(rowHeight, BagsBar:GetHeight() * scale)
    end

    if PetActionBar then
        place(PetActionBar, "BOTTOMLEFT", MARGIN, y + rowHeight + MARGIN)
    end
end

function ns.ApplyBottomBar()
    local db = ns.DB()
    if not db or not db.bottomBar or applying then return end
    pending = false
    applying = true -- our SetPoint calls must not re-trigger the hooks
    local ok, err = pcall(layout, db)
    applying = false -- always cleared, or one error would stop all future layouts
    if not ok then error(err, 0) end
end

local function hookAnchors()
    for _, frame in ipairs({ MainActionBar, MicroMenuContainer, BagsBar, PetActionBar,
        MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer }) do
        if frame then hooksecurefunc(frame, "SetPoint", ns.ApplyBottomBar) end
    end
    -- Re-stack when a reputation bar starts or stops being tracked.
    if StatusTrackingBarManager and StatusTrackingBarManager.UpdateBarsShown then
        hooksecurefunc(StatusTrackingBarManager, "UpdateBarsShown", ns.ApplyBottomBar)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        hookAnchors()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then ns.ApplyBottomBar() end
    else
        -- Blizzard lays the bars out during these events; apply ours right after.
        C_Timer.After(0, ns.ApplyBottomBar)
    end
end)
