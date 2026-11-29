-- Edit Mode layout per device. Layouts and the active-layout choice sync through
-- the Battle.net account, but addon files are local. This addon only runs on the
-- phone, so on login it activates the "Phone" layout. The PC uses the separate
-- WoWFingertipsPC addon (addons/WoWFingertipsPC in this repo), which activates "PC" the same way.
--
-- The switch happens once per login; picking another layout later is left alone.

local LAYOUT = "Phone"

local owner = CreateFrame("Frame")

local function Activate()
    -- Changing the layout moves secure frames, so wait for combat to end.
    if InCombatLockdown() then return false end
    local info = C_EditMode.GetLayouts()
    if not info or not info.layouts then return false end
    -- SetActiveLayout indexes count the built-in presets (Modern, Classic) first.
    local presets = (Enum.EditModePresetLayoutsMeta and Enum.EditModePresetLayoutsMeta.NumValues) or 2
    for i, layout in ipairs(info.layouts) do
        if layout.layoutName == LAYOUT then
            local index = presets + i
            if info.activeLayout ~= index then C_EditMode.SetActiveLayout(index) end
            return true
        end
    end
    return true -- no layout with that name: nothing to do
end

owner:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
owner:RegisterEvent("PLAYER_REGEN_ENABLED")
owner:SetScript("OnEvent", function(self)
    if Activate() then self:UnregisterAllEvents() end
end)
