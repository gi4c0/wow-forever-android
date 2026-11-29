-- Interact key for touch play: F12 runs "Interact with Target", and soft-target
-- interaction is switched on so the nearest corpse, NPC or object is picked and
-- marked with an icon. On the phone, a port gesture (two-finger hold) sends F12.
--
-- The binding is an override binding owned by WoWFingertips: it never changes the
-- player's saved key bindings and goes away when the option is off.
-- Previous CVar values are saved and restored when the option is turned off.

local _, ns = ...

local KEY = "F12"
local CVARS = {
    SoftTargetInteract = "3",          -- always pick an interact target nearby
    SoftTargetIconInteract = "1",      -- icon over interactable NPCs/corpses
    SoftTargetIconGameObject = "1",    -- icon over interactable objects (herbs, chests...)
}

local owner = CreateFrame("Frame")
local pending = false

function ns.ApplyInteract()
    local db = ns.DB()
    if not db then return end
    -- Bindings and these CVars can't be changed in combat.
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false

    if db.interactKey then
        db.interactSaved = db.interactSaved or {}
        for name, value in pairs(CVARS) do
            local current = GetCVar(name)
            if current ~= nil then -- skip CVars this client doesn't have
                if db.interactSaved[name] == nil then db.interactSaved[name] = current end
                SetCVar(name, value)
            end
        end
        SetOverrideBinding(owner, false, KEY, "INTERACTTARGET")
    else
        ClearOverrideBindings(owner)
        if db.interactSaved then
            for name, value in pairs(db.interactSaved) do SetCVar(name, value) end
            db.interactSaved = nil
        end
    end
end

owner:RegisterEvent("PLAYER_LOGIN")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or pending then ns.ApplyInteract() end
end)
