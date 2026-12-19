-- Hides Blizzard UI that gets in the way on a phone screen:
--   * chat windows, shown again with a round, movable "Chat" button
--   * the quest/objective tracker (settings checkbox only)
--   * action bars 2 and 3 (settings checkbox only). This addon runs only on the
--     phone, so the bars stay visible on the PC as long as they are enabled in
--     the game's action bar settings, which sync between devices.
--   * tooltips of skills on action bars (settings checkbox only)
-- Frames are hidden by reparenting them to a hidden frame, so Blizzard's own
-- Show() calls stay invisible; the original parent is restored when shown again.

local _, ns = ...

local hider = CreateFrame("Frame")
hider:Hide()
local originalParent = {}
local wantHidden = {}
local hooked = {}

local CHAT_EXTRAS = {
    "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "QuickJoinToastButton",
}

local function setHidden(frame, hidden)
    if not frame then return end
    wantHidden[frame] = hidden or nil
    if hidden and not hooked[frame] then
        -- Blizzard reparents some frames after login (the tracker goes back into
        -- the right-side managed container on layout updates). Take it back.
        -- In combat this waits: PLAYER_REGEN_ENABLED reapplies everything.
        hooked[frame] = true
        hooksecurefunc(frame, "SetParent", function(self, parent)
            if wantHidden[self] and parent ~= hider and not InCombatLockdown() then
                originalParent[self] = parent
                self:SetParent(hider)
            end
        end)
    end
    if hidden then
        if frame:GetParent() ~= hider then
            originalParent[frame] = frame:GetParent()
            frame:SetParent(hider)
        end
    elseif originalParent[frame] then
        frame:SetParent(originalParent[frame])
        originalParent[frame] = nil
    end
end

local function applyChat(hidden)
    -- CHAT_FRAMES also lists whisper windows opened later.
    for _, name in ipairs(CHAT_FRAMES or {}) do
        setHidden(_G[name], hidden)
        setHidden(_G[name .. "Tab"], hidden)
        setHidden(_G[name .. "ButtonFrame"], hidden)
        setHidden(_G[name .. "EditBox"], hidden) -- not a child of its chat frame here
    end
    for _, name in ipairs(CHAT_EXTRAS) do setHidden(_G[name], hidden) end
end

local function refreshChatButton()
    local b, db = ns.chatButton, ns.DB()
    if not b then return end
    b:ClearAllPoints()
    b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", db.chatButton.x, db.chatButton.y)
    if ns.unlocked then
        b.fill:SetColorTexture(0.2, 0.8, 1, 0.7)
    elseif db.chatHidden then
        b.fill:SetColorTexture(0, 0, 0, 0.6)
    else
        b.fill:SetColorTexture(0.9, 0.6, 0, 0.85)
    end
end

ns.SetHidden = setHidden -- shared with BottomBar.lua

function ns.ApplyHiddenUI()
    local db = ns.DB()
    if not db then return end
    applyChat(db.chatHidden)
    -- The tracker holds secure quest-item buttons: only touch it out of combat
    -- (PLAYER_REGEN_ENABLED calls this again).
    if ObjectiveTrackerFrame and not InCombatLockdown() then
        setHidden(ObjectiveTrackerFrame, db.hideTracker)
    end
    -- Action bars are secure frames too: same out-of-combat rule.
    if not InCombatLockdown() then
        setHidden(MultiBarBottomLeft, db.hideBars23)  -- action bar 2
        setHidden(MultiBarBottomRight, db.hideBars23) -- action bar 3
    end
    refreshChatButton()
end

-- Skill tooltips on action bars. Only action, pet and stance buttons fill the
-- tooltip through these calls; the spellbook, bags and units use others, so their
-- tooltips stay.
local function hideActionTip(tooltip)
    local db = ns.DB()
    if db and db.hideActionTips then tooltip:Hide() end
end

for _, method in ipairs({ "SetAction", "SetPetAction", "SetShapeshift" }) do
    if GameTooltip[method] then hooksecurefunc(GameTooltip, method, hideActionTip) end
end

-- Pet buttons write a plain-text tooltip instead of calling SetPetAction for pet
-- commands, and for everything when the game's enhanced tooltips are off.
for i = 1, NUM_PET_ACTION_SLOTS or 10 do
    local b = _G["PetActionButton" .. i]
    if b then
        b:HookScript("OnEnter", function(self)
            if GameTooltip:IsOwned(self) then hideActionTip(GameTooltip) end
        end)
    end
end

function ns.CreateChatButton()
    local b = CreateFrame("Button", "WoWFingertipsChatButton", UIParent)
    b:SetSize(40, 40)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    ns.AddCircle(b, -8, 2, unpack(ns.RING_COLOR))
    b.fill = ns.AddCircle(b, -7, 0, 0, 0, 0, 0.6)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetText(GetLocale() == "ruRU" and "Чат" or "Chat") -- global CHAT reads "Channels" in ruRU

    b:SetScript("OnClick", function()
        if ns.unlocked then return end
        local db = ns.DB()
        db.chatHidden = not db.chatHidden
        ns.ApplyHiddenUI() -- direct call: works in combat, unlike ns.Apply()
        if ns.RefreshPanel then ns.RefreshPanel() end
    end)

    -- Movable only while "Move" is enabled in the settings panel.
    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        if ns.unlocked then self:StartMoving() end
    end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local db = ns.DB()
        db.chatButton.x = math.floor(cx * s + 0.5)
        db.chatButton.y = math.floor(cy * s + 0.5)
        refreshChatButton()
    end)

    ns.chatButton = b
end
