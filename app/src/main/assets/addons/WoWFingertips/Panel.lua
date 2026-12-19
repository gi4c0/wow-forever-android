-- WoWFingertips settings window: sliders with +/- steppers (touch friendly) and live preview.

local _, ns = ...

local WIDTH, ROW, CHECK_ROW = 360, 44, 28 -- keeps the window under the 768-unit screen height
local panel
local controls = {}
local refreshing = false

local SLIDERS = {
    { key = "rings", label = "Arcs per side" },
    { key = "perRing", label = "Buttons per arc" },
    { key = "size", label = "Button size" },
    { key = "gap", label = "Spacing" },
    { key = "radius", label = "Arc radius" },
    { key = "angle", label = "Arc direction (deg)" },
    { key = "slot", label = "First action slot" },
    { key = "fadeAlpha", label = "Opacity out of combat",
      format = function(v) return ("%d%%"):format(v * 100 + 0.5) end },
    { key = "menuScale", label = "Menu and bags size",
      format = function(v) return ("%d%%"):format(v * 100 + 0.5) end },
}

local CHECKS = {
    { label = "Round arcs inside",
      get = function() return ns.Get("roundedInside") end,
      set = function(on) return ns.SetOption("roundedInside", on) end },
    { label = "Mirror sides (symmetrical)",
      get = function() return ns.Get("alignSides") end,
      set = function(on) return ns.SetOption("alignSides", on) end },
    { label = "Fade out of combat",
      get = function() return ns.Get("fade") end,
      set = function(on) return ns.SetOption("fade", on) end },
    { label = "Hide chat (tap the Chat button to show)",
      get = function() return ns.Get("chatHidden") end,
      set = function(on)
          ns.DB().chatHidden = on
          ns.ApplyHiddenUI()
          return true
      end },
    { label = "Compact bottom bar (no skill bar 1-12)",
      get = function() return ns.Get("bottomBar") end,
      set = function(on)
          local ok, err = ns.SetOption("bottomBar", on)
          if ok and not on then ns.Print("type /reload to restore the default bottom bar") end
          return ok, err
      end },
    { label = "F12 interacts with nearest corpse/NPC/object",
      get = function() return ns.Get("interactKey") end,
      set = function(on) return ns.SetOption("interactKey", on) end },
    { label = "Hide quest tracker",
      get = function() return ns.Get("hideTracker") end,
      set = function(on) return ns.SetOption("hideTracker", on) end },
    { label = "Hide action bars 2 and 3",
      get = function() return ns.Get("hideBars23") end,
      set = function(on) return ns.SetOption("hideBars23", on) end },
    { label = "Hide skill tooltips on action bars",
      get = function() return ns.Get("hideActionTips") end,
      set = function(on) return ns.SetOption("hideActionTips", on) end },
    { label = "Move arcs and Chat button (drag)",
      get = function() return ns.unlocked end,
      set = function(on) ns.SetUnlocked(on) return true end },
}

local function report(ok, err)
    if not ok then ns.Print(err) end
    ns.RefreshPanel() -- snaps a rejected control back to the stored value
end

local function addSlider(def, y)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 16, y)
    label:SetText(def.label)

    local min, max, step = unpack(ns.RANGES[def.key])
    local slider = CreateFrame("Frame", nil, panel, "MinimalSliderWithSteppersTemplate")
    slider:SetPoint("TOPLEFT", 16, y - 16)
    slider:SetWidth(WIDTH - 80)
    local fmt = def.format or function(v) return tostring(v) end
    slider:Init(ns.Get(def.key), min, max, (max - min) / step,
        { [MinimalSliderWithSteppersMixin.Label.Right] = fmt })
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if refreshing then return end
        value = math.floor(value / step + 0.5) * step -- strip float drift
        if value ~= ns.Get(def.key) then report(ns.SetOption(def.key, value)) end
    end, slider)
    controls[#controls + 1] = function() slider:SetValue(ns.Get(def.key)) end
end

local function addCheck(def, y)
    local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", 12, y)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", check, "RIGHT", 4, 0)
    label:SetText(def.label)
    check:SetScript("OnClick", function(self) report(def.set(self:GetChecked())) end)
    controls[#controls + 1] = function() check:SetChecked(def.get()) end
end

local function build()
    panel = CreateFrame("Frame", "WoWFingertipsPanel", UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(WIDTH, 60 + #SLIDERS * ROW + #CHECKS * CHECK_ROW + 40)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    tinsert(UISpecialFrames, "WoWFingertipsPanel") -- close with Escape

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -6)
    title:SetText("WoW Fingertips")

    local y = -36
    for _, def in ipairs(SLIDERS) do
        addSlider(def, y)
        y = y - ROW
    end
    y = y - 4
    for _, def in ipairs(CHECKS) do
        addCheck(def, y)
        y = y - CHECK_ROW
    end

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(120, 26)
    reset:SetPoint("BOTTOM", 0, 12)
    reset:SetText(RESET or "Reset")
    reset:SetScript("OnClick", function()
        ns.Reset()
        ns.RefreshPanel()
    end)

    -- Show buttons at full opacity while editing; lock movers when closing.
    panel:SetScript("OnShow", function()
        ns.panelOpen = true
        ns.RefreshPanel()
        ns.UpdateFade()
    end)
    panel:SetScript("OnHide", function()
        ns.panelOpen = false
        if ns.unlocked then ns.SetUnlocked(false) else ns.UpdateFade() end
    end)
    panel:Hide()
end

function ns.RefreshPanel()
    if not panel or not panel:IsShown() then return end
    refreshing = true
    for _, refresh in ipairs(controls) do refresh() end
    refreshing = false
end

function WoWFingertips_TogglePanel()
    if not panel then build() end
    panel:SetShown(not panel:IsShown())
end
