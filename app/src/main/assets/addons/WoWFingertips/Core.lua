-- WoW Fingertips: two clusters of round action buttons laid out on arcs (left and right side).
-- Each side has 2 pages. Tapping either swap button flips both sides to the other
-- page. Paging runs in secure snippets, so it works in combat. Buttons fade out of
-- combat.

local ADDON, ns = ...
local PAGES = 2
local MAX_SLOT = 180
local TEMPLATE_SIZE = 45 -- native size of ActionBarButtonTemplate
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
ns.RING_COLOR = { 0.85, 0.7, 0.35, 0.9 }
local FADE_SPEED = 3 -- alpha per second

local DEFAULTS = {
    rings = 2,         -- arcs per side
    perRing = 4,       -- buttons per arc
    size = 46,         -- button size (UI units)
    gap = 8,           -- space between buttons and between arcs
    radius = 140,      -- radius of the inner arc
    angle = 180,       -- direction the left arc faces (deg; 180 = left). Right side is mirrored.
    inward = false,    -- false: arcs bulge outward (toward `angle`); true: they curve the other way
    slot = 145,       -- first action slot used (default: slots of bars 6-8)
    fade = true,       -- fade buttons out of combat
    fadeAlpha = 0.35,  -- alpha when faded
    lockSpells = true, -- block dragging spells off the buttons (dropping onto them still works)
    left = { x = 470, y = 250 },  -- arc center, from BOTTOMLEFT
    right = { x = 470, y = 250 }, -- arc center, from BOTTOMRIGHT
    chatHidden = true,            -- chat windows hidden until the chat button is tapped
    hideTracker = true,           -- hide the quest/objective tracker
    hideBars23 = true,            -- hide action bars 2 and 3 (phone only: this addon isn't on the PC)
    alignSides = false,           -- symmetric: right arc mirrors the left arc's position
    chatButton = { x = 40, y = 330 }, -- chat button center, from BOTTOMLEFT
    bottomBar = true,             -- compact bottom bar: XP bar, big menu + bags, no main action bar
    menuScale = 1.4,              -- size of the micro menu and bags in the compact bottom bar
    interactKey = true,           -- F12 = interact with nearest corpse/NPC/object (Interact.lua)
}

local BOOLEANS = { fade = true, lockSpells = true, inward = true, chatHidden = true, hideTracker = true, hideBars23 = true, alignSides = true, bottomBar = true, interactKey = true }

-- Numeric options and their allowed range (used by slash commands and the panel).
ns.RANGES = {
    rings = { 1, 3, 1 },
    perRing = { 1, 6, 1 },
    size = { 24, 80, 1 },
    gap = { 0, 30, 1 },
    radius = { 40, 400, 5 },
    angle = { 0, 360, 5 },
    slot = { 1, MAX_SLOT, 1 },
    fadeAlpha = { 0, 1, 0.05 },
    menuScale = { 0.8, 2, 0.05 },
}

local db
local sides = {}
local pendingApply = false
ns.unlocked = false
ns.panelOpen = false

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = type(dst[k]) == "table" and dst[k] or {}
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function buttonsPerSide()
    return db.rings * db.perRing
end

function ns.LastSlot()
    return db.slot + 2 * PAGES * buttonsPerSide() - 1
end

local function other(key)
    return key == "left" and "right" or "left"
end

-- Circle texture: a solid color clipped by a round mask, inset/outset by `pad` px.
function ns.AddCircle(parent, sublevel, pad, r, g, b, a)
    local tex = parent:CreateTexture(nil, "BACKGROUND", nil, sublevel)
    tex:SetPoint("TOPLEFT", -pad, pad)
    tex:SetPoint("BOTTOMRIGHT", pad, -pad)
    tex:SetColorTexture(r, g, b, a)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
    return tex
end

-- Make a Blizzard action button round: clip its square art and add a ring.
local function makeRound(b)
    local mask = b:CreateMaskTexture()
    mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(b)

    if b.IconMask then b.icon:RemoveMaskTexture(b.IconMask) end
    local regions = {
        b.icon, b.SlotBackground, b.Flash, b.Border, b.NewActionTexture,
        b.SpellHighlightTexture, b:GetPushedTexture(), b:GetHighlightTexture(),
        b:GetCheckedTexture(),
    }
    for _, tex in pairs(regions) do
        if tex.AddMaskTexture then tex:AddMaskTexture(mask) end
    end

    -- Square frame art: hidden; the ring below replaces it.
    if b:GetNormalTexture() then b:GetNormalTexture():SetAlpha(0) end
    if b.SlotArt then b.SlotArt:SetAlpha(0) end

    ns.AddCircle(b, -8, 2, unpack(ns.RING_COLOR))
    ns.AddCircle(b, -7, 0, 0, 0, 0, 0.6)

    if b.cooldown then
        b.cooldown:SetSwipeTexture(CIRCLE)
        b.cooldown:SetSwipeColor(0, 0, 0, 0.8)
        if b.cooldown.SetUseCircularEdge then b.cooldown:SetUseCircularEdge(true) end
    end
end

-- Secure snippet: rewrite each child's action slot when the page state changes.
local ON_PAGE = [[
    local page = tonumber(newstate) or 1
    local count = self:GetAttribute("count")
    local base = self:GetAttribute("base") + (page - 1) * count
    for i = 1, count do
        self:GetFrameRef("b" .. i):SetAttribute("action", base + i - 1)
    end
]]

-- Secure snippet: flip both sides together; the left header holds the shared page.
local ON_SWAP = [[
    local left, right = self:GetFrameRef("left"), self:GetFrameRef("right")
    local page = left:GetAttribute("state-page") == 2 and 1 or 2
    left:SetAttribute("state-page", page)
    right:SetAttribute("state-page", page)
]]

-- Both swap buttons turn orange while page 2 is shown.
local function refreshSwapLook()
    local page2 = sides.left.header:GetAttribute("state-page") == 2
    for _, side in pairs(sides) do
        if page2 then
            side.swap.fill:SetColorTexture(0.9, 0.6, 0, 0.85)
        else
            side.swap.fill:SetColorTexture(0, 0, 0, 0.6)
        end
    end
end

local function createSide(key, index)
    local side = { key = key, index = index, buttons = {} }

    local header = CreateFrame("Frame", "WoWFingertips" .. key .. "Header", UIParent, "SecureHandlerStateTemplate")
    header:SetSize(1, 1)
    header:SetAttribute("_onstate-page", ON_PAGE)
    header:HookScript("OnAttributeChanged", function(_, name)
        if name == "state-page" then refreshSwapLook() end
    end)
    side.header = header

    local swap = CreateFrame("Button", "WoWFingertips" .. key .. "Swap", header, "SecureHandlerClickTemplate")
    swap:SetAttribute("_onclick", ON_SWAP)
    ns.AddCircle(swap, -8, 2, unpack(ns.RING_COLOR))
    swap.fill = ns.AddCircle(swap, -7, 0, 0, 0, 0, 0.6)
    swap.label = swap:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    swap.label:SetPoint("CENTER")
    swap.label:SetText("2")
    side.swap = swap

    -- Mover shown only while unlocked: drag to reposition the arc center.
    local mover = CreateFrame("Frame", nil, UIParent)
    mover:SetSize(28, 28)
    mover:SetFrameStrata("DIALOG")
    mover.tex = mover:CreateTexture(nil, "OVERLAY")
    mover.tex:SetAllPoints()
    mover.tex:SetColorTexture(0.2, 0.8, 1, 0.7)
    mover:EnableMouse(true)
    mover:SetMovable(true)
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() then self:StartMoving() end
    end)
    mover:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        cx, cy = cx * s, cy * s
        db[key].x = math.floor((key == "left" and cx or UIParent:GetWidth() - cx) + 0.5)
        db[key].y = math.floor(cy + 0.5)
        if db.alignSides then -- symmetric mode: one shared position, mirrored
            db.left.x, db.left.y = db[key].x, db[key].y
        end
        ns.Apply()
    end)
    mover:Hide()
    side.mover = mover

    return side
end

local function getButton(side, i)
    local b = side.buttons[i]
    if b then return b end
    b = CreateFrame("CheckButton", "WoWFingertips" .. side.key .. "Button" .. i, side.header, "ActionBarButtonTemplate")
    b:SetAttribute("type", "action")
    b:SetAttribute("checkselfcast", true)
    b:SetAttribute("checkfocuscast", true)
    b:SetAttribute("showgrid", 1)
    if b.SetShowGrid then
        b:SetShowGrid(true, ACTION_BUTTON_SHOW_GRID_REASON_CVAR or 1)
    end
    -- Redraw icon/cooldown when the secure page snippet changes the slot.
    b:HookScript("OnAttributeChanged", function(self, name)
        if name == "action" and self.UpdateAction then self:UpdateAction() end
    end)
    makeRound(b)
    side.buttons[i] = b
    return b
end

-- Position of button `n` on ring `ring` relative to the arc center (left side).
-- Ring k's middle point always sits at radius + (k-1)*step along `angle`.
-- Outward: rings are concentric circles around the arc center.
-- Inward: rings are concentric circles around a far center on the other side
-- (distance `far` along `angle`), so they bend back toward the arc center.
-- Concentric rings keep a constant gap between arcs along their whole length.
local function arcPoint(ring, n, count)
    local step = db.size + db.gap
    local d = db.radius + (ring - 1) * step -- distance of the ring's middle point
    local facing = math.rad(db.angle)
    if db.inward then
        local far = 2 * db.radius + (db.rings - 1) * step
        local r = far - d
        local phi = (n - (count + 1) / 2) * step / r
        return far * math.cos(facing) - r * math.cos(facing - phi),
               far * math.sin(facing) - r * math.sin(facing - phi)
    end
    local phi = (n - (count + 1) / 2) * step / d
    return d * math.cos(facing + phi), d * math.sin(facing + phi)
end

-- Fading ---------------------------------------------------------------------

local fader = CreateFrame("Frame")
local currentAlpha = 1

local function targetAlpha()
    if not db.fade or ns.unlocked or ns.panelOpen or InCombatLockdown()
        or UnitAffectingCombat("player") or GetCursorInfo() then
        return 1
    end
    return db.fadeAlpha
end

-- SetAlpha is allowed on protected frames in combat, so this never needs queuing.
local function setAlpha(a)
    currentAlpha = a
    for _, side in pairs(sides) do side.header:SetAlpha(a) end
    if ns.chatButton then ns.chatButton:SetAlpha(a) end
end

fader:SetScript("OnUpdate", function(self, elapsed)
    local goal = targetAlpha()
    local step = FADE_SPEED * elapsed
    if math.abs(goal - currentAlpha) <= step then
        setAlpha(goal)
        self:Hide()
    else
        setAlpha(currentAlpha + (goal > currentAlpha and step or -step))
    end
end)

function ns.UpdateFade()
    -- Entering combat: show instantly so the first press is never on a faint button.
    if targetAlpha() == 1 and InCombatLockdown() then setAlpha(1) end
    fader:Show()
end

-- Layout ---------------------------------------------------------------------

function ns.Apply()
    if InCombatLockdown() then
        pendingApply = true
        return
    end
    pendingApply = false

    local count = buttonsPerSide()
    local scale = db.size / TEMPLATE_SIZE

    for _, side in pairs(sides) do
        local mirror = side.key == "right" and -1 or 1
        local header, pos = side.header, db[side.key]

        header:ClearAllPoints()
        if side.key == "left" then
            header:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos.x, pos.y)
        else
            if db.alignSides then pos = db.left end
            header:SetPoint("CENTER", UIParent, "BOTTOMRIGHT", -pos.x, pos.y)
        end

        local base = db.slot + (side.index - 1) * PAGES * count
        header:SetAttribute("base", base)
        header:SetAttribute("count", count)

        for i = 1, count do
            local b = getButton(side, i)
            local ring = math.floor((i - 1) / db.perRing) + 1
            local n = (i - 1) % db.perRing + 1
            local x, y = arcPoint(ring, n, db.perRing)
            b:SetScale(scale)
            b:ClearAllPoints()
            b:SetPoint("CENTER", header, "CENTER", mirror * x / scale, y / scale)
            header:SetFrameRef("b" .. i, b)
            b:SetAttribute("action", base + i - 1)
            -- No drag registration = a swipe starting on the button never picks the spell up.
            if db.lockSpells then
                b:RegisterForDrag()
            else
                b:RegisterForDrag("LeftButton", "RightButton")
            end
            b:Show()
        end
        for i = count + 1, #side.buttons do
            side.buttons[i]:Hide()
            side.buttons[i]:SetAttribute("action", nil)
        end
        header:SetAttribute("state-page", 1)

        -- Swap button sits right after the last button of the inner arc.
        local swap = side.swap
        local sx, sy = arcPoint(1, db.perRing + 1, db.perRing)
        swap:SetSize(db.size, db.size)
        swap:ClearAllPoints()
        swap:SetPoint("CENTER", header, "CENTER", mirror * sx, sy)
        swap:SetFrameRef("left", sides.left.header)
        swap:SetFrameRef("right", sides.right.header)

        side.mover:ClearAllPoints()
        side.mover:SetPoint("CENTER", header, "CENTER")
        side.mover:SetShown(ns.unlocked)
    end
    refreshSwapLook()
    ns.ApplyHiddenUI()
    ns.ApplyBottomBar()
    ns.ApplyInteract()
    ns.UpdateFade()
end

-- Options --------------------------------------------------------------------

-- Validates and stores one option. Returns true on success, or false and a message.
function ns.SetOption(key, value)
    local range = ns.RANGES[key]
    if range then
        value = tonumber(value)
        if not value or value < range[1] or value > range[2] then
            return false, ("%s must be %s-%s"):format(key, range[1], range[2])
        end
    elseif BOOLEANS[key] then
        value = not not value
    else
        return false, "unknown option " .. tostring(key)
    end

    local old = db[key]
    db[key] = value
    if ns.LastSlot() > MAX_SLOT then
        db[key] = old
        return false, ("needs action slots %d-%d, max is %d: lower the first slot or button count")
            :format(db.slot, db.slot + 2 * PAGES * buttonsPerSide() - 1, MAX_SLOT)
    end
    ns.Apply()
    return true
end

function ns.Get(key)
    return db[key]
end

function ns.DB()
    return db
end

function ns.SetUnlocked(on)
    ns.unlocked = on
    ns.Apply()
end

function ns.Reset()
    wipe(db)
    copyDefaults(DEFAULTS, db)
    ns.Apply()
end

function ns.Print(msg)
    print("|cff33ccffWoW Fingertips|r: " .. msg)
end

local function handleSlash(input)
    local args = {}
    for word in (input or ""):gmatch("%S+") do args[#args + 1] = word end
    local cmd = args[1] and args[1]:lower()
    if cmd == "perring" then cmd = "perRing" elseif cmd == "fadealpha" then cmd = "fadeAlpha" end

    if not cmd then
        WoWFingertips_TogglePanel()
    elseif cmd == "unlock" or cmd == "lock" then
        ns.SetUnlocked(cmd == "unlock")
    elseif cmd == "reset" then
        ns.Reset()
        ns.Print("settings reset")
    elseif cmd == "fade" then
        ns.SetOption("fade", args[2] ~= "off")
    elseif cmd == "mirror" then
        ns.SetOption("alignSides", args[2] ~= "off")
    elseif cmd == "inward" then
        ns.SetOption("inward", args[2] ~= "off")
    elseif cmd == "chat" then
        ns.SetOption("chatHidden", not ns.Get("chatHidden"))
    elseif cmd == "spells" and (args[2] == "lock" or args[2] == "unlock") then
        ns.SetOption("lockSpells", args[2] == "lock")
        ns.Print("skills " .. args[2] .. "ed" .. (InCombatLockdown() and " (after combat)" or ""))
    elseif ns.RANGES[cmd] then
        local ok, err = ns.SetOption(cmd, args[2])
        ns.Print(ok and (cmd .. " = " .. tostring(db[cmd])) or err)
    else
        ns.Print("/fingertips (opens settings) | unlock | lock | reset | chat | fade on|off | inward on|off | mirror on|off | spells lock|unlock")
        ns.Print("/fingertips rings|perring|size|gap|radius|angle|slot|fadealpha N")
    end
    if ns.RefreshPanel then ns.RefreshPanel() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("UNIT_FLAGS")
events:RegisterEvent("CURSOR_CHANGED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        WoWFingertipsDB = WoWFingertipsDB or {}
        db = WoWFingertipsDB
        copyDefaults(DEFAULTS, db)
        db.mode = nil -- removed option (hold/toggle); swap is always a tap toggle now

        ns.CreateChatButton()
        sides.left = createSide("left", 1)
        sides.right = createSide("right", 2)
        ns.Apply()

        SLASH_WOWFINGERTIPS1 = "/fingertips"
        SLASH_WOWFINGERTIPS2 = "/wft"
        SlashCmdList.WOWFINGERTIPS = handleSlash
        self:UnregisterEvent("ADDON_LOADED")
        return
    end
    if not db then return end
    if event == "PLAYER_ENTERING_WORLD" then
        ns.ApplyHiddenUI() -- Blizzard sets chat and tracker up during login; reapply our state after
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingApply then ns.Apply() else ns.ApplyHiddenUI() end -- tracker waits for combat end
        ns.UpdateFade()
    elseif event ~= "UNIT_FLAGS" or arg1 == "player" then
        ns.UpdateFade()
    end
end)
