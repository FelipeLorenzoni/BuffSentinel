--[[
BuffSentinel editor (/bsent): one window, a menu on the left and a table on the right.

  My list      - what you watch, grouped by kind, with status, stock and actions (gear = item
                 settings in a side panel, arrows = order, x = remove)
  From bags    - consumables in your bags that aren't on the list yet (likely buffs pre-checked)
  Clean up     - consumables you may not need any more: sell them or mail them to your bank
  Class buffs  - your class's self buffs, tick to watch
  Presets      - a ready-made list for a class, spec and level at four tiers
  Settings     - display, warnings, alerts and tests
  News         - what changed lately, a thank-you, and links for comments and bug reports

The sidebar also shows the list's status counts, its estimated cost per hour and the
"Send to Auctionator" button. Dropping an item anywhere on the window adds it.
]]

local ADDON_NAME, ns = ...
local BS = ns.BS
local Item = BS.Item

------------------------------------------------------------------------ look
local WIN_W, WIN_H = 880, 600
local SIDE_W = 196
local HEADER_H, FOOTER_H = 46, 24
local ROW_H, GROUP_H = 28, 28
local PANEL_W = 300
local LOGO = "Interface\\AddOns\\BuffSentinel\\logo"
local DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- a round mask, tinted per status

local C = {
    bg       = { 0.067, 0.062, 0.056, 0.97 },
    header   = { 0.045, 0.042, 0.038, 1 },
    side     = { 0.082, 0.075, 0.066, 1 },
    border   = { 0.52, 0.42, 0.22, 0.9 },
    line     = { 1, 1, 1, 0.07 },
    gold     = { 1, 0.82, 0.36 },
    text     = { 0.92, 0.90, 0.86 },
    muted    = { 0.58, 0.56, 0.52 },
    select   = { 1, 0.82, 0.36, 0.13 },
    hover    = { 1, 1, 1, 0.05 },
    ok       = { 0.38, 0.86, 0.38 },
    low      = { 1, 0.63, 0.13 },
    missing  = { 1, 0.33, 0.33 },
    off      = { 0.45, 0.45, 0.45 },
}
local STATUS_COLOR = { ok = C.ok, low = C.low, missing = C.missing }

-- our own font sizes (the game's small fonts look cramped in a big window)
local FONT_FILE = GameFontNormal:GetFont()
local function makeFont(name, size, color)
    local f = CreateFont(name)
    f:SetFont(FONT_FILE, size, "")
    f:SetTextColor(color[1], color[2], color[3])
    f:SetShadowOffset(1, -1)
    f:SetShadowColor(0, 0, 0, 0.85)
    return name
end
local F = {
    title   = makeFont("BuffSentinelFontTitle", 18, C.gold),
    section = makeFont("BuffSentinelFontSection", 14, C.gold),
    nav     = makeFont("BuffSentinelFontNav", 13, C.text),
    row     = makeFont("BuffSentinelFontRow", 12, C.text),
    small   = makeFont("BuffSentinelFontSmall", 11, C.muted),
    tiny    = makeFont("BuffSentinelFontTiny", 10, C.muted),
}

local function paint(tex, color) tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1) end

-- left-to-right fade from color to transparent (falls back to a solid line on old clients)
local function fade(tex, color)
    if CreateColor and tex.SetGradient then
        tex:SetColorTexture(1, 1, 1, 1)      -- the gradient tints a white texture
        local ok = pcall(tex.SetGradient, tex, "HORIZONTAL",
            CreateColor(color[1], color[2], color[3], color[4] or 1), CreateColor(color[1], color[2], color[3], 0))
        if ok then return end
    end
    paint(tex, color)
end

local function fill(frame, color, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    paint(t, color)
    return t
end

-- border around a frame (1px unless given); returns its four textures so it can be shown/hidden
local function outline(frame, color, size)
    color, size = color or C.border, size or 1
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = frame:CreateTexture(nil, "BORDER")
        paint(t, color)
        if side == "TOP" or side == "BOTTOM" then
            t:SetHeight(size)
            t:SetPoint(side .. "LEFT", 0, 0)
            t:SetPoint(side .. "RIGHT", 0, 0)
        else
            t:SetWidth(size)
            t:SetPoint("TOP" .. side, 0, 0)
            t:SetPoint("BOTTOM" .. side, 0, 0)
        end
        edges[#edges + 1] = t
    end
    return edges
end

-- on/off switch (pill track with a round knob), same API as checkbox()
local function toggle(parent, onToggle)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(34, 18)
    local function cap(point)
        local c = t:CreateTexture(nil, "BACKGROUND")
        c:SetTexture(DOT)
        c:SetSize(18, 18)
        c:SetPoint(point)
        return c
    end
    t.left, t.right = cap("LEFT"), cap("RIGHT")
    t.mid = t:CreateTexture(nil, "BACKGROUND")
    t.mid:SetPoint("TOPLEFT", 9, 0)
    t.mid:SetPoint("BOTTOMRIGHT", -9, 0)
    t.knob = t:CreateTexture(nil, "ARTWORK")
    t.knob:SetTexture(DOT)
    t.knob:SetSize(14, 14)
    t.SetChecked = function(self, on)
        self.checked = on and true or false
        local track = self.checked and { 0.72, 0.56, 0.26 } or { 0.22, 0.21, 0.2 }
        for _, part in ipairs({ self.left, self.right }) do part:SetVertexColor(track[1], track[2], track[3]) end
        self.mid:SetColorTexture(track[1], track[2], track[3], 1)
        self.knob:ClearAllPoints()
        self.knob:SetPoint(self.checked and "RIGHT" or "LEFT", self.checked and -2 or 2, 0)
        if self.checked then self.knob:SetVertexColor(0.96, 0.93, 0.85) else self.knob:SetVertexColor(0.5, 0.49, 0.47) end
    end
    t.GetChecked = function(self) return self.checked end
    t:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if onToggle then onToggle(self, self.checked) end
    end)
    t:SetChecked(false)
    return t
end

local function hline(parent, color)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetHeight(1)
    paint(t, color or C.line)
    return t
end

local function text(parent, template, value, color)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or F.row)
    fs:SetText(value or "")
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    fs:SetWordWrap(false)
    return fs
end

------------------------------------------------------------------------ widgets
-- flat button: dark fill, thin border, gold text on hover
local function button(parent, label, width, onClick, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height or 22)
    b.bg = fill(b, { 0.13, 0.115, 0.095, 1 })
    outline(b, { 0.42, 0.34, 0.18, 0.9 })
    b.label = text(b, F.row, label)
    b.label:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        if self:IsEnabled() then paint(self.bg, { 0.2, 0.17, 0.12, 1 }) self.label:SetTextColor(unpack(C.gold)) end
    end)
    b:SetScript("OnLeave", function(self)
        paint(self.bg, { 0.13, 0.115, 0.095, 1 })
        self.label:SetTextColor(unpack(self:IsEnabled() and C.text or C.off))
    end)
    b:SetScript("OnClick", onClick)
    b.SetLabel = function(self, value) self.label:SetText(value) end
    hooksecurefunc(b, "SetEnabled", function(self, on) self.label:SetTextColor(unpack(on and C.text or C.off)) end)
    return b
end

-- small square button with a texture (gear, arrows, cross)
local function iconButton(parent, texture, size, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(texture)
    b.icon:SetVertexColor(0.8, 0.78, 0.72)
    b:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(unpack(C.gold))
        if tip then GameTooltip:SetOwner(self, "ANCHOR_TOP") GameTooltip:AddLine(tip) GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function(self) self.icon:SetVertexColor(0.8, 0.78, 0.72) GameTooltip_Hide() end)
    b:SetScript("OnClick", onClick)
    hooksecurefunc(b, "SetEnabled", function(self, on) self.icon:SetAlpha(on and 1 or 0.25) end)
    return b
end

-- square checkbox with a gold tick
local function checkbox(parent, onToggle)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(14, 14)
    fill(c, { 0.03, 0.03, 0.03, 1 })
    outline(c, { 0.5, 0.42, 0.24, 1 })
    c.tick = c:CreateTexture(nil, "OVERLAY")
    c.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    c.tick:SetPoint("CENTER")
    c.tick:SetSize(18, 18)
    c.checked = false
    c.SetChecked = function(self, on) self.checked = on and true or false self.tick:SetShown(self.checked) end
    c.GetChecked = function(self) return self.checked end
    c:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if onToggle then onToggle(self, self.checked) end
    end)
    c:SetChecked(false)
    return c
end

local function dot(parent)
    local d = parent:CreateTexture(nil, "ARTWORK")
    d:SetTexture(DOT)
    d:SetSize(8, 8)
    return d
end

local function setDot(d, color) d:SetVertexColor(color[1], color[2], color[3]) end

-- scroll area with a thin bar; content:SetHeight() after filling
local function scrollArea(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(1, 1)
    sf:SetScrollChild(content)
    sf:EnableMouseWheel(true)
    local track = parent:CreateTexture(nil, "ARTWORK")
    track:SetWidth(3)
    track:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 6, 0)
    track:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 6, 0)
    paint(track, { 1, 1, 1, 0.05 })
    local thumb = parent:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    paint(thumb, { 0.6, 0.5, 0.28, 0.9 })
    local function update()
        local view, total = sf:GetHeight(), content:GetHeight()
        local maxScroll = math.max(0, total - view)
        if sf:GetVerticalScroll() > maxScroll then sf:SetVerticalScroll(maxScroll) end
        local show = maxScroll > 0
        track:SetShown(show)
        thumb:SetShown(show)
        if show then
            local h = math.max(20, view * view / total)
            thumb:SetHeight(h)
            thumb:SetPoint("TOP", track, "TOP", 0, -(view - h) * sf:GetVerticalScroll() / maxScroll)
        end
    end
    sf:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * ROW_H * 3)))
        update()
    end)
    sf:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) update() end)
    sf.content, sf.Update = content, update
    return sf
end

------------------------------------------------------------------------ dropdown
-- One shared popup under a button. options = { { value =, label =, tip = }, ... }
local dropdown
local window

local function openDropdown(anchor, options, current, onPick)
    if not dropdown then
        dropdown = CreateFrame("Frame", "BuffSentinelDropdown", window)
        dropdown:SetFrameStrata("FULLSCREEN_DIALOG")
        dropdown:EnableMouse(true)
        fill(dropdown, { 0.05, 0.045, 0.04, 0.98 })
        outline(dropdown)
        dropdown.buttons = {}
        tinsert(UISpecialFrames, "BuffSentinelDropdown")
        pcall(dropdown.RegisterEvent, dropdown, "GLOBAL_MOUSE_DOWN")
        dropdown:SetScript("OnEvent", function(self)
            if self:IsShown() and not self:IsMouseOver() and not (self.anchor and self.anchor:IsMouseOver()) then
                self:Hide()
            end
        end)
    end
    if dropdown:IsShown() and dropdown.anchor == anchor then dropdown:Hide() return end
    dropdown.anchor = anchor
    local width = math.max(anchor:GetWidth(), 140)
    for i, opt in ipairs(options) do
        local b = dropdown.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, dropdown)
            b:SetHeight(20)
            b.hl = fill(b, C.hover, "HIGHLIGHT")
            b.label = text(b, F.row)
            b.label:SetPoint("LEFT", 8, 0)
            b.label:SetPoint("RIGHT", -8, 0)
            b.label:SetJustifyH("LEFT")
            b:SetScript("OnLeave", GameTooltip_Hide)
            dropdown.buttons[i] = b
        end
        b:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
        b:SetWidth(width - 2)
        b.label:SetText((opt.value == current and "|cffffd25c" or "") .. opt.label .. "|r")
        b:SetScript("OnClick", function() dropdown:Hide() onPick(opt.value) end)
        b:SetScript("OnEnter", function(self)
            if not opt.tip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(opt.label)
            GameTooltip:AddLine(opt.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:Show()
    end
    for i = #options + 1, #dropdown.buttons do dropdown.buttons[i]:Hide() end
    dropdown:SetSize(width, #options * 20 + 2)
    dropdown:ClearAllPoints()
    dropdown:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    dropdown:Show()
end

-- a button showing "Caption: value" that opens a dropdown
local function picker(parent, width, caption, options, current, onPick)
    local b
    b = button(parent, "", width, function()
        openDropdown(b, options(), current(), onPick)
    end)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetPoint("RIGHT", -16, 0)
    b.label:SetJustifyH("LEFT")
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -4, -2)
    b.Refresh = function(self, value) self.label:SetText((caption and ("|cff9a968e" .. caption .. "|r ") or "") .. value) end
    return b
end

-- "[-] value [+]"
local function stepper(parent, valueWidth, onStep)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(valueWidth + 44, 20)
    local minus = button(f, "-", 20, function() onStep(-1) end, 20)
    minus:SetPoint("LEFT")
    f.value = text(f, F.nav)
    f.value:SetWidth(valueWidth)
    f.value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    local plus = button(f, "+", 20, function() onStep(1) end, 20)
    plus:SetPoint("LEFT", f.value, "RIGHT", 2, 0)
    return f
end

------------------------------------------------------------------------ reading the bags
local candidates = {}        -- { id, kind, likely, checked }
local cleanup = {}           -- BS:CleanupItems(), as of the last refresh

local function slotsIn(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function itemIn(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    return GetContainerItemID and GetContainerItemID(bag, slot)
end

local hiddenTip
local function tooltipLines(itemId)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemId)
        if ok and type(data) == "table" and data.lines then
            for _, line in ipairs(data.lines) do
                if type(line.leftText) == "string" and not BS.IsSecret(line.leftText) then lines[#lines + 1] = line.leftText end
            end
            return lines
        end
    end
    hiddenTip = hiddenTip or CreateFrame("GameTooltip", "BuffSentinelHiddenTip", nil, "GameTooltipTemplate")
    hiddenTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    hiddenTip:ClearLines()
    if pcall(hiddenTip.SetItemByID, hiddenTip, itemId) then
        for i = 1, hiddenTip:NumLines() do
            local fs = _G["BuffSentinelHiddenTipTextLeft" .. i]
            local value = fs and fs:GetText()
            if type(value) == "string" and not BS.IsSecret(value) then lines[#lines + 1] = value end
        end
    end
    hiddenTip:Hide()
    return lines
end

BS.TooltipLines = tooltipLines

local function givesWellFed(itemId)
    for _, line in ipairs(tooltipLines(itemId)) do
        local lower = line:lower()
        if lower:find("well fed") or lower:find("bem alimentad") then return true end
    end
    return false
end

-- kind, likely  - or nil when the item isn't worth listing
local function classify(itemId)
    local classID, subClassID = Item.ClassOf(itemId)
    local hasUse = Item.UseSpell(itemId) ~= nil
    if classID == 0 or classID == 7 or classID == 8 then
        local name = Item.Name(itemId)
        for _, hint in ipairs(BS.WEAPON_NAME_HINTS) do
            if name:find(hint) and hasUse then return "mh", true end
        end
    end
    if classID ~= 0 and classID ~= 8 then return nil end
    if classID == 0 and subClassID == 7 then return nil end                 -- bandages
    if classID == 0 and subClassID == 5 then return "food", givesWellFed(itemId) end
    if classID == 0 and (subClassID == 2 or subClassID == 3 or subClassID == 4) then return "buff", true end
    if not hasUse then return nil end
    return "buff", false
end
BS.ClassifyItem = classify

local function scanBags()
    local before = {}
    for _, c in ipairs(candidates) do before[c.id] = c end
    local seen, found = {}, {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, slotsIn(bag) do
            local itemId = itemIn(bag, slot)
            if itemId and not seen[itemId] then
                seen[itemId] = true
                if not BS:Has(itemId) then
                    local kind, likely = classify(itemId)
                    if kind then
                        local old = before[itemId]
                        local c = { id = itemId, kind = kind, likely = likely, checked = likely }
                        if likely and BS.StrongerOnList and BS:StrongerOnList({ id = itemId, type = kind }) then
                            c.checked = false               -- weaker than an item on the list
                        end
                        if old then c.kind, c.checked = old.kind, old.checked end
                        found[#found + 1] = c
                    end
                end
            end
        end
    end
    table.sort(found, function(a, b)
        if a.likely ~= b.likely then return a.likely end
        return Item.Name(a.id) < Item.Name(b.id)
    end)
    candidates = found
end

------------------------------------------------------------------------ shared table rows
-- A pooled row frame per page. Each page fills rows as "group" or "item" lines.
local TYPE_LABEL = { buff = "Buff", food = "Food", mh = "Main hand", oh = "Off hand", spell = "Class buff" }
local TYPE_OPTIONS = {
    { value = "buff", label = "Buff", tip = "Elixir, scroll, flask...: watches the item's own buff." },
    { value = "food", label = "Food", tip = "Any Well Fed buff counts." },
    { value = "mh", label = "Main hand", tip = "Stone, oil or poison on your main hand weapon." },
    { value = "oh", label = "Off hand", tip = "Stone, oil or poison on your off hand weapon." },
}

local function newRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(ROW_H)
    r.hover = fill(r, C.hover, "HIGHLIGHT")
    r.bg = fill(r, { 0, 0, 0, 0 })
    r.line = hline(r)
    r.line:SetPoint("BOTTOMLEFT")
    r.line:SetPoint("BOTTOMRIGHT")
    r.dot = dot(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = text(r, F.row)
    r.name:SetJustifyH("LEFT")
    r.col2 = text(r, F.row)
    r.col2:SetJustifyH("RIGHT")
    r.col3 = text(r, F.small)
    r.col3:SetJustifyH("LEFT")
    r:SetScript("OnLeave", GameTooltip_Hide)
    return r
end

-- group header line: chevron, title, count on the right
local function styleGroup(r, title, count, collapsed)
    r:SetHeight(GROUP_H)
    paint(r.bg, { 1, 0.82, 0.36, 0.06 })
    r.dot:Hide()
    r.icon:Show()
    r.icon:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    r.icon:SetTexCoord(0, 1, 0, 1)
    r.icon:SetSize(12, 12)
    r.icon:ClearAllPoints()
    r.icon:SetPoint("LEFT", 6, 0)
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetFontObject(F.section)
    r.name:SetText(title)
    r.col2:ClearAllPoints()
    r.col2:SetPoint("RIGHT", -10, 0)
    r.col2:SetText(count or "")
    r.col2:SetTextColor(unpack(C.muted))
    r.col3:SetText("")
end

local function styleItem(r)
    r:SetHeight(ROW_H)
    paint(r.bg, { 0, 0, 0, 0 })
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.icon:SetSize(18, 18)
    r.name:SetFontObject(F.row)
    r.col2:SetTextColor(unpack(C.text))
end

local function hideFrom(pool, n)
    for i = n, #pool do pool[i]:Hide() end
end

------------------------------------------------------------------------ the window
local pages = {}              -- name -> { frame, Fill }
local current = "list"
local nav = {}                -- name -> nav button
local side = {}               -- sidebar widgets
local panel                   -- item settings panel
local panelEntry              -- entry table shown in the panel
local refresh                 -- forward

-- a stronger item of the same kind for your level, unless it is on the list already
local function upgradeOf(entry)
    if not entry or not entry.id or not BS.UpgradeFor then return nil end
    local id, effect, req = BS:UpgradeFor(entry.id)
    if id and not BS:Has(id) then return id, effect, req end
end

local function addUpgradeLines(entry)
    local id, effect, req = upgradeOf(entry)
    if not id then return end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Stronger for your level:", 0.35, 0.9, 0.45)
    GameTooltip:AddLine(("%s  |cff9a968e%s, level %d|r"):format(Item.Name(id), effect, req), 1, 1, 1)
end

-- another item on the list raises the same stat more: this one only counts while that one is out
local function strongerOf(entry)
    return BS.StrongerOnList and BS:StrongerOnList(entry) or nil
end

local function addWeakerLines(entry, fromBags)
    local other = strongerOf(entry)
    if not other then return end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Stronger on your list:", 1, 0.63, 0.13)
    GameTooltip:AddLine(("%s  |cff9a968e%s|r"):format(Item.Name(other.id), BS:EffectOf(other.id) or ""), 1, 1, 1)
    if fromBags then
        GameTooltip:AddLine(("They raise the same stat and don't add up, so adding this one does little: "
            .. "while %s is up it won't be asked for."):format(Item.Name(other.id)), 0.8, 0.8, 0.8, true)
    else
        GameTooltip:AddLine(("They raise the same stat and don't add up. While %s is up this one isn't asked for; "
            .. "you can remove it from the list."):format(Item.Name(other.id)), 0.8, 0.8, 0.8, true)
    end
end

-- amber "Weaker" badge on a row; entryOf(row) gives the entry (or bag item) it is about
local function weakerBadge(r, entryOf, fromBags, onClick)
    local b = CreateFrame("Button", nil, r)
    b:SetSize(56, 16)
    fill(b, { 0.34, 0.2, 0.04, 0.9 })
    outline(b, { 0.85, 0.55, 0.15, 0.9 }, 1)
    b.label = text(b, F.tiny, "WEAKER")
    b.label:SetPoint("CENTER")
    b.label:SetTextColor(1, 0.78, 0.4)
    if onClick then b:SetScript("OnClick", onClick) end
    b:SetScript("OnEnter", function(self)
        local entry = entryOf(self:GetParent())
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(entry.id and Item.Name(entry.id) or BS:EntryName(entry))
        addWeakerLines(entry, fromBags)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

-- a bag item as the list entry it would become
local function asEntry(cand) return { id = cand.id, type = cand.kind } end

local function showItemTooltip(owner, entry)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    BS:FillTooltip(entry)
    addWeakerLines(entry)
    addUpgradeLines(entry)
    GameTooltip:Show()
end

local function acceptCursorItem()
    local what, itemId = GetCursorInfo()
    if what ~= "item" then return end
    ClearCursor()
    BS:Add(itemId)
    scanBags()
    refresh()
end

-- page header: title + subtitle at the top of the content area
local function pageHeader(page, title, subtitle)
    page.title = text(page, F.title, title)
    page.title:SetPoint("TOPLEFT", 16, -12)
    page.subtitle = text(page, F.small, subtitle)
    page.subtitle:SetPoint("TOPLEFT", page.title, "BOTTOMLEFT", 0, -3)
end

-- column header strip under the page header
local function columnHeader(page, y, cols)
    local strip = CreateFrame("Frame", nil, page)
    strip:SetPoint("TOPLEFT", 12, y)
    strip:SetPoint("TOPRIGHT", -18, y)
    strip:SetHeight(18)
    local under = hline(strip, { 0.52, 0.42, 0.22, 0.6 })
    under:SetPoint("BOTTOMLEFT")
    under:SetPoint("BOTTOMRIGHT")
    for _, c in ipairs(cols) do
        local fs = text(strip, F.tiny, c[1]:upper())
        if c[3] == "RIGHT" then fs:SetPoint("RIGHT", strip, "RIGHT", c[2], 0)
        else fs:SetPoint("LEFT", strip, "LEFT", c[2], 0) end
    end
    return strip
end

------------------------------------------------------------------------ page: my list
local GROUPS = {
    { key = "food", title = "Food" },
    { key = "weapon", title = "Weapon" },
    { key = "buff", title = "Elixirs, scrolls & flasks" },
    { key = "spell", title = "Class buffs" },
}
local function groupOf(entry)
    if entry.type == "mh" or entry.type == "oh" then return "weapon" end
    return entry.type
end

local collapsed = {}
local search = ""

local function openPanel(entry)                   -- forward-filled below
    pages.list.openPanel(entry)
end

local function buildListPage(page)
    pageHeader(page, "My list", "What BuffSentinel keeps an eye on. Only missing buffs show on the bar.")

    local box = CreateFrame("EditBox", nil, page)
    box:SetSize(170, 20)
    box:SetPoint("TOPRIGHT", -18, -14)
    box:SetAutoFocus(false)
    box:SetFontObject(F.row)
    box:SetTextInsets(6, 6, 0, 0)
    fill(box, { 0.03, 0.03, 0.03, 1 })
    outline(box, { 0.4, 0.33, 0.18, 1 })
    local hint = text(box, F.small, "Search...")
    hint:SetPoint("LEFT", 6, 0)
    box:SetScript("OnTextChanged", function(self)
        search = (self:GetText() or ""):lower()
        hint:SetShown(search == "")
        page:Fill()
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    columnHeader(page, -50, { { "Item", 30 }, { "Stock", -120, "RIGHT" }, { "Actions", -16, "RIGHT" } })

    local sf = scrollArea(page)
    sf:SetPoint("TOPLEFT", 12, -72)
    sf:SetPoint("BOTTOMRIGHT", -18, 10)
    local rows = {}

    local function itemRow(n)
        local r = rows[n]
        if not r then
            r = newRow(sf.content)
            r.gear = iconButton(r, "Interface\\Icons\\INV_Misc_Gear_01", 14, "Item settings",
                function(self) openPanel(self:GetParent().entry) end)
            r.gear.icon:SetDesaturated(true)
            r.gear.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
            r.down = iconButton(r, "Interface\\Buttons\\Arrow-Down-Up", 16, "Move down",
                function(self) page.Move(self:GetParent().entry, 1) end)
            r.up = iconButton(r, "Interface\\Buttons\\Arrow-Up-Up", 16, "Move up",
                function(self) page.Move(self:GetParent().entry, -1) end)
            r.remove = iconButton(r, "Interface\\Buttons\\UI-StopButton", 14, "Remove",
                function(self)
                    local entry = self:GetParent().entry
                    for i, e in ipairs(BS:Entries()) do if e == entry then BS:Remove(i) break end end
                    scanBags()
                    refresh()
                end)
            -- green "Upgrade" badge: a stronger item exists for your level
            r.upgrade = CreateFrame("Button", nil, r)
            r.upgrade:SetSize(56, 16)
            fill(r.upgrade, { 0.1, 0.32, 0.14, 0.9 })
            outline(r.upgrade, { 0.3, 0.75, 0.38, 0.9 }, 1)
            r.upgrade.label = text(r.upgrade, F.tiny, "UPGRADE")
            r.upgrade.label:SetPoint("CENTER")
            r.upgrade.label:SetTextColor(0.7, 1, 0.72)
            r.upgrade:SetScript("OnClick", function(self) openPanel(self:GetParent().entry) end)
            r.upgrade:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(BS:EntryName(self:GetParent().entry))
                addUpgradeLines(self:GetParent().entry)
                GameTooltip:AddLine("Click to see it and replace.", 0.6, 0.6, 0.6)
                GameTooltip:Show()
            end)
            r.upgrade:SetScript("OnLeave", GameTooltip_Hide)
            -- amber "Weaker" badge: a stronger item for the same stat is on the list
            r.weaker = weakerBadge(r, function(row) return row.entry end, false,
                function(self) openPanel(self:GetParent().entry) end)
            r:SetScript("OnClick", function(self) if self.entry then openPanel(self.entry) end end)
            rows[n] = r
        end
        return r
    end

    -- move an entry up/down past the next entry of the same group
    function page.Move(entry, step)
        local entries = BS:Entries()
        local from
        for i, e in ipairs(entries) do if e == entry then from = i end end
        if not from then return end
        local i = from + step
        while entries[i] and groupOf(entries[i]) ~= groupOf(entry) do i = i + step end
        if entries[i] then BS:Swap(from, i) end
    end

    function page:Fill()
        local entries = BS:Entries()
        local byGroup = {}
        for _, g in ipairs(GROUPS) do byGroup[g.key] = {} end
        for _, entry in ipairs(entries) do
            local g = byGroup[groupOf(entry)]
            if g and (search == "" or BS:EntryName(entry):lower():find(search, 1, true)) then g[#g + 1] = entry end
        end
        local n, y = 0, 0
        for _, g in ipairs(GROUPS) do
            local list = byGroup[g.key]
            if #list > 0 then
                local up = 0
                for _, entry in ipairs(list) do if BS:Status(entry) == "ok" then up = up + 1 end end
                n = n + 1
                local r = itemRow(n)
                r.entry = nil
                styleGroup(r, g.title, up .. "/" .. #list, collapsed[g.key])
                r.gear:Hide() r.up:Hide() r.down:Hide() r.remove:Hide() r.upgrade:Hide() r.weaker:Hide()
                r:SetScript("OnClick", function() collapsed[g.key] = not collapsed[g.key] page:Fill() end)
                r:SetScript("OnEnter", nil)
                r:SetPoint("TOPLEFT", 0, -y)
                r:SetPoint("RIGHT", sf.content, "RIGHT")
                r:Show()
                y = y + GROUP_H
                if not collapsed[g.key] then
                    for gi, entry in ipairs(list) do
                        n = n + 1
                        r = itemRow(n)
                        styleItem(r)
                        r.entry = entry
                        r:SetScript("OnClick", function(self) openPanel(self.entry) end)
                        r:SetScript("OnEnter", function(self) showItemTooltip(self, self.entry) end)
                        local def = BS:DefOf(entry)
                        local learned = not def or BS:CastName(entry) ~= nil
                        r.dot:Show()
                        r.dot:ClearAllPoints()
                        r.dot:SetPoint("LEFT", 10, 0)
                        setDot(r.dot, learned and STATUS_COLOR[BS:Status(entry)] or C.off)
                        r.icon:ClearAllPoints()
                        r.icon:SetPoint("LEFT", 26, 0)
                        r.icon:SetTexture(BS:EntryIcon(entry))
                        r.icon:SetDesaturated(not learned)
                        r.name:ClearAllPoints()
                        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                        local weaker = strongerOf(entry) ~= nil          -- one badge: weaker wins
                        local hasUpgrade = not weaker and upgradeOf(entry) ~= nil
                        r.upgrade:ClearAllPoints()
                        r.upgrade:SetPoint("RIGHT", r, "RIGHT", -170, 0)
                        r.upgrade:SetShown(hasUpgrade)
                        r.weaker:ClearAllPoints()
                        r.weaker:SetPoint("RIGHT", r, "RIGHT", -170, 0)
                        r.weaker:SetShown(weaker)
                        r.name:SetPoint("RIGHT", r, "RIGHT", (hasUpgrade or weaker) and -232 or -190, 0)
                        r.name:SetText(BS:EntryName(entry) .. (entry.type == "oh" and " |cff9a968e(off hand)|r" or "")
                            .. (def and not learned and " |cff9a968e(not learned)|r" or ""))
                        r.name:SetTextColor(unpack(learned and C.text or C.off))
                        r.col2:ClearAllPoints()
                        r.col2:SetPoint("RIGHT", r, "RIGHT", -110, 0)
                        local count = BS:EntryCount(entry)
                        if count then
                            local restock = BS:RestockOf(entry)
                            local color = count == 0 and "|cffff5555" or (BS:IsLowStock(entry, count) and "|cffffd25c" or "|cffe0ddd6")
                            r.col2:SetText(color .. count .. "|r" .. (restock > 0 and ("|cff6f6b64 / " .. restock .. "|r") or ""))
                        else
                            r.col2:SetText("|cff6f6b64-|r")
                        end
                        r.remove:ClearAllPoints() r.remove:SetPoint("RIGHT", -10, 0) r.remove:Show()
                        r.down:ClearAllPoints() r.down:SetPoint("RIGHT", r.remove, "LEFT", -6, 0) r.down:Show()
                        r.up:ClearAllPoints() r.up:SetPoint("RIGHT", r.down, "LEFT", -2, 0) r.up:Show()
                        r.gear:ClearAllPoints() r.gear:SetPoint("RIGHT", r.up, "LEFT", -8, 0) r.gear:Show()
                        r.up:SetEnabled(gi > 1)
                        r.down:SetEnabled(gi < #list)
                        paint(r.bg, panelEntry == entry and C.select or { 0, 0, 0, 0 })
                        r:SetPoint("TOPLEFT", 0, -y)
                        r:SetPoint("RIGHT", sf.content, "RIGHT")
                        r:Show()
                        y = y + ROW_H
                    end
                end
            end
        end
        hideFrom(rows, n + 1)
        sf.content:SetHeight(math.max(1, y))
        sf:Update()
        if not page.empty then
            page.empty = text(page, F.small, "")
            page.empty:SetPoint("CENTER", sf, "CENTER", 0, 20)
            page.empty:SetWordWrap(true)
            page.empty:SetWidth(360)
        end
        page.empty:SetText(#entries == 0 and "Your list is empty.\n\nAdd consumables from your bags, tick your class "
            .. "buffs, or start from a preset - see the menu on the left.\nYou can also drop an item on this window." or
            (n == 0 and "Nothing matches your search." or ""))
    end
end

------------------------------------------------------------------------ item settings panel
local function buildPanel()
    panel = CreateFrame("Frame", nil, window)
    panel:SetSize(PANEL_W, WIN_H)
    panel:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
    panel:EnableMouse(true)
    fill(panel, C.bg)
    outline(panel)
    panel:Hide()

    local head = CreateFrame("Frame", nil, panel)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEADER_H + 10)
    fill(head, C.header)
    panel.icon = head:CreateTexture(nil, "ARTWORK")
    panel.icon:SetSize(30, 30)
    panel.icon:SetPoint("LEFT", 12, 0)
    panel.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    panel.title = text(head, F.section)
    panel.title:SetPoint("TOPLEFT", panel.icon, "TOPRIGHT", 10, -2)
    panel.title:SetPoint("RIGHT", -34, 0)
    panel.title:SetJustifyH("LEFT")
    panel.sub = text(head, F.small)
    panel.sub:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -3)
    local close = iconButton(head, "Interface\\Buttons\\UI-StopButton", 14, "Close",
        function() panelEntry = nil panel:Hide() refresh() end)
    close:SetPoint("TOPRIGHT", -10, -10)

    local y = -HEADER_H - 24
    local function label(caption)
        local fs = text(panel, F.small, caption:upper())
        fs:SetPoint("TOPLEFT", 14, y)
        return fs
    end

    -- type (items) or spell to cast (class buffs)
    panel.typeLabel = label("Type")
    panel.typePick = picker(panel, PANEL_W - 28, nil, function()
        if panelEntry and panelEntry.type == "spell" then
            local list, def = {}, BS:DefOf(panelEntry)
            for _, name in ipairs(def and BS:KnownCasts(def) or {}) do list[#list + 1] = { value = name, label = name } end
            return list
        end
        return TYPE_OPTIONS
    end, function()
        if not panelEntry then return end
        return panelEntry.type == "spell" and BS:CastName(panelEntry) or panelEntry.type
    end, function(value)
        if not panelEntry then return end
        for i, e in ipairs(BS:Entries()) do
            if e == panelEntry then
                if e.type == "spell" then BS:SetPreferredCast(i, value) else BS:SetType(i, value) end
            end
        end
        refresh()
    end)
    panel.typePick:SetPoint("TOPLEFT", 14, y - 14)

    -- stock
    y = y - 54
    panel.stockLabel = label("Stock")
    local function stockLine(dy, caption, onStep)
        local fs = text(panel, F.row, caption)
        fs:SetPoint("TOPLEFT", 14, y + dy)
        local s = stepper(panel, 40, onStep)
        s:SetPoint("TOPRIGHT", -14, y + dy + 4)
        return fs, s
    end
    panel.lowText, panel.low = stockLine(-18, "Warn when below", function(step)
        if panelEntry then BS:SetLowStock(panelEntry, BS:LowStockOf(panelEntry) + step) end
    end)
    panel.restockText, panel.restock = stockLine(-42, "Restock to", function(step)
        if not panelEntry then return end
        local v = BS:RestockOf(panelEntry)
        if step > 0 then v = v < 20 and v + 1 or v + 5 else v = v <= 20 and v - 1 or v - 5 end
        BS:SetRestock(panelEntry, v)
    end)
    panel.stockInfo = text(panel, F.small,
        "Below the warning the count turns yellow and alerts list it. \"Send to Auctionator\" buys up to the restock amount. 0 = off.")
    panel.stockInfo:SetPoint("TOPLEFT", 14, y - 66)
    panel.stockInfo:SetWidth(PANEL_W - 28)
    panel.stockInfo:SetWordWrap(true)
    panel.stockInfo:SetJustifyH("LEFT")

    -- equivalent buffs
    y = y - 112
    panel.coversLabel = label("Equivalent buffs")
    panel.coversInfo = text(panel, F.small,
        "Stronger buffs that don't stack with this one also count as up. A buff must be on you to be listed.")
    panel.coversInfo:SetPoint("TOPLEFT", 14, y - 14)
    panel.coversInfo:SetWidth(PANEL_W - 28)
    panel.coversInfo:SetWordWrap(true)
    panel.coversInfo:SetJustifyH("LEFT")
    panel.covers = scrollArea(panel)
    panel.covers:SetPoint("TOPLEFT", 12, y - 46)
    panel.covers:SetPoint("BOTTOMRIGHT", -18, 12)
    panel.coverRows = {}
    panel.noCovers = text(panel, F.small, "")
    panel.noCovers:SetPoint("TOPLEFT", 14, y - 50)
    panel.noCovers:SetWidth(PANEL_W - 28)
    panel.noCovers:SetWordWrap(true)
    panel.noCovers:SetJustifyH("LEFT")

    -- upgrade box at the bottom: a stronger item for your level, with a button to swap it in
    local up = CreateFrame("Frame", nil, panel)
    up:SetPoint("BOTTOMLEFT", 12, 12)
    up:SetPoint("BOTTOMRIGHT", -12, 12)
    up:SetHeight(58)
    fill(up, { 0.06, 0.2, 0.09, 0.9 })
    outline(up, { 0.3, 0.75, 0.38, 0.9 }, 1)
    up.caption = text(up, F.tiny, "STRONGER FOR YOUR LEVEL")
    up.caption:SetPoint("TOPLEFT", 10, -7)
    up.caption:SetTextColor(0.55, 0.95, 0.6)
    up.icon = up:CreateTexture(nil, "ARTWORK")
    up.icon:SetSize(26, 26)
    up.icon:SetPoint("TOPLEFT", 10, -22)
    up.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    up.name = text(up, F.row)
    up.name:SetPoint("TOPLEFT", up.icon, "TOPRIGHT", 8, 0)
    up.name:SetPoint("RIGHT", -86, 0)
    up.name:SetJustifyH("LEFT")
    up.effect = text(up, F.small)
    up.effect:SetPoint("TOPLEFT", up.name, "BOTTOMLEFT", 0, -3)
    up.effect:SetPoint("RIGHT", -86, 0)
    up.effect:SetJustifyH("LEFT")
    up.replace = button(up, "Replace", 70, function()
        for i, e in ipairs(BS:Entries()) do
            if e == panelEntry and up.id then BS:ReplaceItem(i, up.id) break end
        end
        refresh()
    end)
    up.replace:SetPoint("RIGHT", -10, -6)
    up.replace:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Replace on your list")
        GameTooltip:AddLine("Keeps the type, place and stock settings.", 1, 1, 1)
        GameTooltip:Show()
    end)
    up.replace:HookScript("OnLeave", GameTooltip_Hide)
    up:Hide()
    panel.upgrade = up
end

local function fillPanel()
    if not panel or not panel:IsShown() then return end
    local index
    for i, e in ipairs(BS:Entries()) do if e == panelEntry then index = i end end
    if not index then panelEntry = nil panel:Hide() return end
    local entry = panelEntry
    local def = BS:DefOf(entry)
    panel.icon:SetTexture(BS:EntryIcon(entry))
    panel.title:SetText(BS:EntryName(entry))
    panel.sub:SetText(TYPE_LABEL[entry.type] or "")

    local isItem = entry.type ~= "spell"
    local casts = def and BS:KnownCasts(def) or {}
    panel.typeLabel:SetText(isItem and "TYPE" or "SPELL TO CAST")
    panel.typePick:Refresh(isItem and TYPE_LABEL[entry.type] or (BS:CastName(entry) or "not learned"))
    panel.typePick:SetEnabled(isItem or #casts > 1)

    for _, w in ipairs({ panel.stockLabel, panel.lowText, panel.low, panel.restockText, panel.restock, panel.stockInfo }) do
        w:SetShown(isItem)
    end
    if isItem then
        local low, restock = BS:LowStockOf(entry), BS:RestockOf(entry)
        panel.low.value:SetText(low == 0 and "off" or low)
        panel.restock.value:SetText(restock == 0 and "off" or restock)
    end

    local upId, upEffect, upReq = upgradeOf(entry)
    panel.upgrade.id = upId
    panel.upgrade:SetShown(upId ~= nil)
    panel.covers:SetPoint("BOTTOMRIGHT", -18, upId and 78 or 12)
    if upId then
        panel.upgrade.icon:SetTexture(Item.Texture(upId))
        panel.upgrade.name:SetText(Item.Name(upId))
        panel.upgrade.effect:SetText(("%s  |cff9a968elevel %d|r"):format(upEffect, upReq))
    end

    local weaponLike = entry.type == "mh" or entry.type == "oh" or (def and def.weapon)
    panel.covers:SetShown(not weaponLike)
    panel.coversInfo:SetShown(not weaponLike)
    panel.noCovers:SetText(weaponLike and "Weapon enchants have no equivalent buffs." or "")
    if weaponLike then return end

    local covers, own, active = BS:CoversOf(entry), BS:OwnBuffNames(entry), BS:ActiveBuffNames()
    local activeSet, names, seen = {}, {}, {}
    local function add(name) if not seen[name] and not own[name] then seen[name] = true names[#names + 1] = name end end
    for _, name in ipairs(active or {}) do activeSet[name] = true end
    for name in pairs(covers) do add(name) end
    for name in pairs(entry.covers or {}) do add(name) end
    for _, name in ipairs(active or {}) do add(name) end
    table.sort(names, function(a, b)
        if (covers[a] or false) ~= (covers[b] or false) then return covers[a] or false end
        return a < b
    end)
    local rows = panel.coverRows
    for n, name in ipairs(names) do
        local r = rows[n]
        if not r then
            r = newRow(panel.covers.content)
            r.check = checkbox(r, function(self, on)
                for i, e in ipairs(BS:Entries()) do if e == panelEntry then BS:SetCover(i, self:GetParent().buff, on) end end
            end)
            r.check:SetPoint("LEFT", 6, 0)
            r.name:SetPoint("LEFT", r.check, "RIGHT", 8, 0)
            r.name:SetPoint("RIGHT", -6, 0)
            r.dot:Hide() r.icon:Hide()
            rows[n] = r
        end
        r.buff = name
        r.check:SetChecked(covers[name] or false)
        r.name:SetText(name .. (activeSet[name] and "  |cff60dd60(on you)|r" or ""))
        r:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
        r:SetPoint("RIGHT", panel.covers.content, "RIGHT")
        r:Show()
    end
    hideFrom(rows, #names + 1)
    panel.covers.content:SetHeight(math.max(1, #names * ROW_H))
    panel.covers:Update()
    if #names == 0 then panel.noCovers:SetText(active and "No buffs on you right now." or "In combat: buffs are hidden.") end
end

------------------------------------------------------------------------ page: from bags
local function buildBagsPage(page)
    pageHeader(page, "From bags", "Consumables in your bags that aren't on your list. Likely buffs come pre-checked.")
    columnHeader(page, -50, { { "Item", 30 }, { "Type", -110, "RIGHT" }, { "In bags", -14, "RIGHT" } })
    local sf = scrollArea(page)
    sf:SetPoint("TOPLEFT", 12, -72)
    sf:SetPoint("BOTTOMRIGHT", -18, 44)
    local rows = {}

    local footer = hline(page, C.line)
    footer:SetPoint("BOTTOMLEFT", 12, 36)
    footer:SetPoint("BOTTOMRIGHT", -12, 36)
    local add = button(page, "Add checked", 110, function()
        local added = 0
        for _, c in ipairs(candidates) do
            if c.checked and not BS:Has(c.id) and BS:Add(c.id, c.kind, true) then added = added + 1 end
        end
        BS.Chat(added == 0 and "nothing checked to add." or (added .. " items added."))
        scanBags()
        refresh()
    end)
    add:SetPoint("BOTTOMRIGHT", -12, 8)
    local none = button(page, "None", 56, function() for _, c in ipairs(candidates) do c.checked = false end page:Fill() end)
    none:SetPoint("RIGHT", add, "LEFT", -6, 0)
    local all = button(page, "All", 56, function() for _, c in ipairs(candidates) do c.checked = true end page:Fill() end)
    all:SetPoint("RIGHT", none, "LEFT", -6, 0)
    local rescan = button(page, "Rescan bags", 96, function() scanBags() page:Fill() end)
    rescan:SetPoint("BOTTOMLEFT", 12, 8)

    function page:Fill()
        local groups = { { title = "Likely buffs", list = {} }, { title = "Other consumables", list = {} } }
        for _, c in ipairs(candidates) do table.insert(c.likely and groups[1].list or groups[2].list, c) end
        local n, y = 0, 0
        for gi, g in ipairs(groups) do
            if #g.list > 0 then
                n = n + 1
                local r = rows[n] or newRow(sf.content)
                rows[n] = r
                if r.check then r.check:Hide() r.kind:Hide() end
                styleGroup(r, g.title, #g.list, collapsed["bags" .. gi])
                r:SetScript("OnClick", function() collapsed["bags" .. gi] = not collapsed["bags" .. gi] page:Fill() end)
                r:SetScript("OnEnter", nil)
                r:SetPoint("TOPLEFT", 0, -y) r:SetPoint("RIGHT", sf.content, "RIGHT") r:Show()
                y = y + GROUP_H
                if not collapsed["bags" .. gi] then
                    for _, c in ipairs(g.list) do
                        n = n + 1
                        r = rows[n] or newRow(sf.content)
                        rows[n] = r
                        if not r.check then
                            r.check = checkbox(r, function(self, on)
                                local cand = self:GetParent().cand
                                if cand then cand.checked = on end
                            end)
                            r.kind = button(r, "", 84, function(self)
                                local cand = self:GetParent().cand
                                openDropdown(self, TYPE_OPTIONS, cand.kind, function(value) cand.kind = value page:Fill() end)
                            end, 18)
                            r.weaker = weakerBadge(r, function(row) return asEntry(row.cand) end, true,
                                function(self) self:GetParent().check:Click() end)
                        end
                        styleItem(r)
                        r.cand = c
                        r.dot:Hide()
                        r.check:Show() r.check:ClearAllPoints() r.check:SetPoint("LEFT", 8, 0)
                        r.check:SetChecked(c.checked)
                        r.icon:Show() r.icon:ClearAllPoints() r.icon:SetPoint("LEFT", 30, 0)
                        r.icon:SetTexture(Item.Texture(c.id)) r.icon:SetDesaturated(false)
                        r.name:ClearAllPoints()
                        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                        local weaker = strongerOf(asEntry(c)) ~= nil
                        r.weaker:ClearAllPoints()
                        r.weaker:SetPoint("RIGHT", r, "RIGHT", -156, 0)
                        r.weaker:SetShown(weaker)
                        r.name:SetPoint("RIGHT", r, "RIGHT", weaker and -218 or -170, 0)
                        r.name:SetText(Item.Name(c.id))
                        r.name:SetTextColor(unpack(c.likely and C.text or C.muted))
                        r.kind:Show() r.kind:ClearAllPoints() r.kind:SetPoint("RIGHT", r, "RIGHT", -64, 0)
                        r.kind:SetLabel(TYPE_LABEL[c.kind])
                        r.col2:ClearAllPoints() r.col2:SetPoint("RIGHT", -14, 0)
                        r.col2:SetText("x" .. Item.Count(c.id))
                        r:SetScript("OnClick", function(self) self.check:Click() end)
                        r:SetScript("OnEnter", function(self)
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            if not pcall(GameTooltip.SetItemByID, GameTooltip, self.cand.id) then
                                GameTooltip:AddLine(Item.Name(self.cand.id))
                            end
                            addWeakerLines(asEntry(self.cand), true)
                            GameTooltip:Show()
                        end)
                        r:SetPoint("TOPLEFT", 0, -y) r:SetPoint("RIGHT", sf.content, "RIGHT") r:Show()
                        y = y + ROW_H
                    end
                end
            end
        end
        hideFrom(rows, n + 1)
        sf.content:SetHeight(math.max(1, y))
        sf:Update()
        if not page.empty then
            page.empty = text(page, F.small, "")
            page.empty:SetPoint("CENTER", sf, "CENTER")
            page.empty:SetWordWrap(true)
            page.empty:SetWidth(360)
        end
        page.empty:SetText(#candidates == 0 and "No new consumables in your bags.\nTry the Presets page to start a list." or "")
    end
end

------------------------------------------------------------------------ page: clean up
local CLEANUP_GROUPS = {
    { key = "weaker", title = "Weaker than an item on your list" },
    { key = "other", title = "Not on your list" },
    { key = "nomail", title = "Can't be mailed (vendor only)" },       -- soulbound, conjured...: weaker or not
}
local function cleanupGroupOf(item) return item.noMail and "nomail" or item.group end

local function cleanupTooltip(owner, item)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, item.id) then GameTooltip:AddLine(Item.Name(item.id)) end
    if item.stronger then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Stronger on your list:", 1, 0.63, 0.13)
        GameTooltip:AddLine(("%s  |cff9a968e%s, %d in bags|r"):format(Item.Name(item.stronger.id),
            BS:EffectOf(item.stronger.id) or "", Item.Count(item.stronger.id)), 1, 1, 1)
        if BS:Has(item.id) then
            GameTooltip:AddLine("This one is on your list too: remove it there, or it will be on your next shopping list.",
                0.8, 0.8, 0.8, true)
        end
    end
    local vendor, auction = BS:VendorPriceOf(item.id), BS:PriceOf(item.id)
    if item.noMail then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(item.noMail .. (vendor == 0 and ": it can't be mailed, and vendors don't buy it."
            or ": it can't be mailed, only sold to a vendor."), 1, 0.63, 0.13, true)
    elseif vendor and auction and auction > vendor then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Worth more at the Auction House than at a vendor.", 1, 0.82, 0.36, true)
    end
    GameTooltip:Show()
end

local function buildCleanupPage(page)
    pageHeader(page, "Clean up", "Consumables you may not need: sell them to a vendor or mail them to your bank character.")
    columnHeader(page, -50, { { "Item", 30 }, { "In bags", -210, "RIGHT" }, { "Vendor, each", -110, "RIGHT" },
                              { "AH, each", -14, "RIGHT" } })
    local sf = scrollArea(page)
    sf:SetPoint("TOPLEFT", 12, -72)
    sf:SetPoint("BOTTOMRIGHT", -18, 44)
    local rows = {}

    local footer = hline(page, C.line)
    footer:SetPoint("BOTTOMLEFT", 12, 36)
    footer:SetPoint("BOTTOMRIGHT", -12, 36)
    local label = text(page, F.small, "Bank character")
    label:SetPoint("BOTTOMLEFT", 12, 14)
    local box = CreateFrame("EditBox", nil, page)
    box:SetSize(120, 22)
    box:SetPoint("LEFT", label, "RIGHT", 8, 0)
    box:SetAutoFocus(false)
    box:SetFontObject(F.row)
    box:SetTextInsets(6, 6, 0, 0)
    fill(box, { 0.03, 0.03, 0.03, 1 })
    outline(box, { 0.4, 0.33, 0.18, 1 })
    box:SetText(BS:Options().bankName or "")
    box:SetCursorPosition(0)
    box:SetScript("OnTextChanged", function(self, typed) if typed then BS:SetBankName(self:GetText()) end end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local function tipped(b, title, line)
        b:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(title)
            GameTooltip:AddLine(line, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", GameTooltip_Hide)
        return b
    end
    local sell = tipped(button(page, "Sell checked", 100, function() BS:SellChecked() end), "Sell checked",
        "With a vendor open: sells the checked items, up to 12 stacks a click, so all of it can be bought back.")
    sell:SetPoint("BOTTOMRIGHT", -12, 8)
    local mail = tipped(button(page, "Mail to bank", 100, function() box:ClearFocus() BS:MailChecked() end), "Mail to bank",
        "With a mailbox open: fills in the recipient and attaches the checked items that can be mailed. "
            .. "You check the mail and press Send.")
    mail:SetPoint("RIGHT", sell, "LEFT", -6, 0)
    local none = button(page, "None", 56, function()
        for _, item in ipairs(cleanup) do BS:CheckCleanup(item, false) end
        page:Fill()
    end)
    none:SetPoint("RIGHT", mail, "LEFT", -6, 0)
    page.total = text(page, F.small, "")
    page.total:SetPoint("RIGHT", none, "LEFT", -10, 0)
    page.empty = text(page, F.small, "Nothing to clean up: every consumable in your bags is on your list.")
    page.empty:SetPoint("CENTER", sf, "CENTER")

    local function newItemRow()
        local r = newRow(sf.content)
        r.check = checkbox(r, function(self, on)
            BS:CheckCleanup(self:GetParent().item, on)
            page:Fill()
        end)
        r.check:SetPoint("LEFT", 8, 0)
        r.ah = text(r, F.row)
        r.ah:SetPoint("RIGHT", -14, 0)
        r.vendor = text(r, F.row)
        r.vendor:SetPoint("RIGHT", -110, 0)
        return r
    end

    function page:Fill()
        local n, y, total = 0, 0, 0
        local function place(r)
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("RIGHT", sf.content, "RIGHT")
            r:Show()
            y = y + r:GetHeight()
        end
        local function nextRow()
            n = n + 1
            rows[n] = rows[n] or newItemRow()
            return rows[n]
        end
        for _, group in ipairs(CLEANUP_GROUPS) do
            local list, key = {}, "cleanup" .. group.key
            for _, item in ipairs(cleanup) do
                if cleanupGroupOf(item) == group.key then
                    list[#list + 1] = item
                    if item.checked then total = total + (BS:VendorPriceOf(item.id) or 0) * item.count end
                end
            end
            if #list > 0 then
                local r = nextRow()
                r.check:Hide() r.ah:Hide() r.vendor:Hide()
                styleGroup(r, group.title, #list, collapsed[key])
                r:SetScript("OnClick", function() collapsed[key] = not collapsed[key] page:Fill() end)
                r:SetScript("OnEnter", nil)
                place(r)
            end
            for _, item in ipairs(collapsed[key] and {} or list) do
                local r = nextRow()
                styleItem(r)
                r.item = item
                r.dot:Hide()
                r.check:Show()
                r.check:SetChecked(item.checked)
                r.icon:Show()
                r.icon:ClearAllPoints()
                r.icon:SetPoint("LEFT", 30, 0)
                r.icon:SetTexture(Item.Texture(item.id))
                r.name:ClearAllPoints()
                r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                r.name:SetPoint("RIGHT", r, "RIGHT", -260, 0)
                r.name:SetText(Item.Name(item.id) .. (item.noMail and ("  |cff9a968e" .. item.noMail
                    .. (item.stronger and ", weaker" or "") .. "|r") or ""))
                r.name:SetTextColor(unpack(C.text))
                r.col2:ClearAllPoints()
                r.col2:SetPoint("RIGHT", -210, 0)
                r.col2:SetText("x" .. item.count)
                local vendor, auction = BS:VendorPriceOf(item.id), BS:PriceOf(item.id)
                r.vendor:Show()
                r.vendor:SetText(vendor == 0 and "-" or BS:Money(vendor))
                r.ah:Show()
                r.ah:SetText(auction and BS:Money(auction) or "-")
                r:SetScript("OnClick", function(self) self.check:Click() end)
                r:SetScript("OnEnter", function(self) cleanupTooltip(self, self.item) end)
                place(r)
            end
        end
        hideFrom(rows, n + 1)
        sf.content:SetHeight(math.max(1, y))
        sf:Update()
        page.total:SetText(total > 0 and ("Vendor: " .. BS:Money(total)) or "")
        page.empty:SetShown(#cleanup == 0)
    end
end

------------------------------------------------------------------------ page: class buffs
local function buildClassPage(page)
    local className = UnitClass("player") or ""
    pageHeader(page, "Class buffs", "Self buffs of your class (" .. className .. "). Tick the ones you want to keep up.")
    columnHeader(page, -50, { { "Buff", 30 }, { "Counts as up with", -14, "RIGHT" } })
    local sf = scrollArea(page)
    sf:SetPoint("TOPLEFT", 12, -72)
    sf:SetPoint("BOTTOMRIGHT", -18, 10)
    local rows = {}

    function page:Fill()
        local defs = BS:ClassBuffs()
        for n, def in ipairs(defs) do
            local r = rows[n]
            if not r then
                r = newRow(sf.content)
                r.check = checkbox(r, function(self, on)
                    local d = self:GetParent().def
                    if on then BS:AddClassBuff(d) else BS:RemoveClassBuff(d) end
                    refresh()
                end)
                r.check:SetPoint("LEFT", 8, 0)
                r.icon:SetPoint("LEFT", 30, 0)
                r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                r.name:SetPoint("RIGHT", r, "RIGHT", -200, 0)
                r.col3:SetPoint("RIGHT", -14, 0)
                r.col3:SetWidth(190)
                r.col3:SetJustifyH("RIGHT")
                r.dot:Hide()
                r:SetScript("OnClick", function(self) if self.check:IsEnabled() then self.check:Click() end end)
                rows[n] = r
            end
            styleItem(r)
            r.def = def
            local known = BS:KnownCasts(def)
            r.icon:SetTexture(BS:EntryIcon({ type = "spell", spell = def.id }))
            r.icon:SetDesaturated(#known == 0)
            r.name:SetText(def.label .. (#known == 0 and " |cff6f6b64(not learned)|r" or ""))
            r.name:SetTextColor(unpack(#known > 0 and C.text or C.off))
            r.col3:SetText(def.also and table.concat(def.also, ", ") or "")
            r.check:SetChecked(BS:TrackedIndex(def) ~= nil)
            r:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(def.label)
                for _, name in ipairs(def.cast) do GameTooltip:AddLine(name, 0.4, 1, 0.4) end
                for _, name in ipairs(def.also or {}) do GameTooltip:AddLine(name .. " (counts as up)", 0.6, 0.8, 1) end
                if def.weapon then GameTooltip:AddLine("Checked as a weapon enchant on your main hand.", 0.6, 0.6, 0.6, true) end
                GameTooltip:Show()
            end)
            r:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
            r:SetPoint("RIGHT", sf.content, "RIGHT")
            r:Show()
        end
        hideFrom(rows, #defs + 1)
        sf.content:SetHeight(math.max(1, #defs * ROW_H))
        sf:Update()
    end
end

------------------------------------------------------------------------ page: presets
local preset = { rows = {} }

local function presetDefaults()
    if preset.class then return end
    local _, class = UnitClass("player")
    preset.class = class or "WARRIOR"
    preset.spec = (BS:PresetSpecs(preset.class)[1] or {}).key
    preset.level = math.max(1, math.min(60, UnitLevel("player") or 1))
    preset.tier = "value"
end

local function rebuildPreset()
    presetDefaults()
    local keep = {}
    for _, r in ipairs(preset.rows) do keep[r.type .. r.id] = r.checked end
    preset.rows = BS:BuildPreset(preset.class, preset.spec, preset.level, preset.tier)
    for _, r in ipairs(preset.rows) do
        local was = keep[r.type .. r.id]
        r.checked = (was == nil) and true or was
    end
end

local function onList(id, entryType)
    for _, entry in ipairs(BS:Entries()) do
        if entry.id == id and entry.type == entryType then return true end
    end
    return false
end

local TIER_TIPS = {
    budget = "Food, weapon buff and your most important stat.",
    value = "Food, weapon buff and every core stat of your role.",
    max = "Best value plus the secondary stats and class extras.",
    luxury = "Max plus health, armor and regeneration, and a flask from level 50.",
}

local function className(class)
    local name = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return color and color.colorStr and ("|c" .. color.colorStr .. name .. "|r") or name
end

local function buildPresetsPage(page)
    pageHeader(page, "Presets", "A ready-made list for a class, spec and level. Works with empty bags.")
    local function changed() rebuildPreset() page:Fill() end

    local controls = CreateFrame("Frame", nil, page)
    controls:SetPoint("TOPLEFT", 12, -48)
    controls:SetPoint("TOPRIGHT", -18, -48)
    controls:SetHeight(24)
    local w = 128
    page.class = picker(controls, w, "Class", function()
        local list = {}
        for _, class in ipairs(BS.PRESET_CLASSES) do list[#list + 1] = { value = class, label = className(class) } end
        return list
    end, function() return preset.class end, function(class)
        preset.class = class
        preset.spec = (BS:PresetSpecs(class)[1] or {}).key
        changed()
    end)
    page.class:SetPoint("LEFT")
    page.spec = picker(controls, w, "Spec", function()
        local list = {}
        for _, s in ipairs(BS:PresetSpecs(preset.class)) do list[#list + 1] = { value = s.key, label = s.label } end
        return list
    end, function() return preset.spec end, function(spec) preset.spec = spec changed() end)
    page.spec:SetPoint("LEFT", page.class, "RIGHT", 6, 0)
    local levelText = text(controls, F.small, "Level")
    levelText:SetPoint("LEFT", page.spec, "RIGHT", 12, 0)
    page.level = stepper(controls, 28, function(step)
        preset.level = math.max(1, math.min(60, preset.level + step * (IsShiftKeyDown() and 5 or 1)))
        changed()
    end)
    page.level:SetPoint("LEFT", levelText, "RIGHT", 6, 0)
    page.tier = picker(controls, w, "Tier", function()
        local list = {}
        for _, tier in ipairs(BS.PRESET_TIERS) do
            list[#list + 1] = { value = tier, label = BS.PRESET_TIER_LABEL[tier], tip = TIER_TIPS[tier] }
        end
        return list
    end, function() return preset.tier end, function(tier) preset.tier = tier changed() end)
    page.tier:SetPoint("RIGHT")

    columnHeader(page, -80, { { "Item", 30 }, { "For", -60, "RIGHT" }, { "Lvl", -14, "RIGHT" } })
    local sf = scrollArea(page)
    sf:SetPoint("TOPLEFT", 12, -102)
    sf:SetPoint("BOTTOMRIGHT", -18, 44)
    local rows = {}

    local footer = hline(page, C.line)
    footer:SetPoint("BOTTOMLEFT", 12, 36)
    footer:SetPoint("BOTTOMRIGHT", -12, 36)
    page.total = text(page, F.row)
    page.total:SetPoint("BOTTOMLEFT", 14, 13)
    local add = button(page, "Add checked", 110, function()
        local added = 0
        for _, r in ipairs(preset.rows) do
            if r.checked and not onList(r.id, r.type) and BS:Add(r.id, r.type, true) then added = added + 1 end
        end
        BS.Chat(added == 0 and "nothing new to add." or
            (added .. " items added. Set \"Restock to\" in each item's settings, then Send to Auctionator."))
        refresh()
    end)
    add:SetPoint("BOTTOMRIGHT", -12, 8)
    local none = button(page, "None", 56, function() for _, r in ipairs(preset.rows) do r.checked = false end page:Fill() end)
    none:SetPoint("RIGHT", add, "LEFT", -6, 0)
    local all = button(page, "All", 56, function() for _, r in ipairs(preset.rows) do r.checked = true end page:Fill() end)
    all:SetPoint("RIGHT", none, "LEFT", -6, 0)

    function page:Fill()
        presetDefaults()
        if #preset.rows == 0 then rebuildPreset() end
        local specLabel = "?"
        for _, s in ipairs(BS:PresetSpecs(preset.class)) do if s.key == preset.spec then specLabel = s.label end end
        page.class:Refresh(className(preset.class))
        page.spec:Refresh(specLabel)
        page.level.value:SetText(preset.level)
        page.tier:Refresh(BS.PRESET_TIER_LABEL[preset.tier])

        local total, unknown = 0, 0
        for n, p in ipairs(preset.rows) do
            local r = rows[n]
            if not r then
                r = newRow(sf.content)
                r.check = checkbox(r, function(self, on) if self:GetParent().p then self:GetParent().p.checked = on end end)
                r.check:SetPoint("LEFT", 8, 0)
                r.icon:SetPoint("LEFT", 30, 0)
                r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
                r.name:SetPoint("RIGHT", r, "RIGHT", -170, 0)
                r.col3:SetPoint("RIGHT", -60, 0)
                r.col3:SetWidth(110)
                r.col3:SetJustifyH("RIGHT")
                r.col2:SetPoint("RIGHT", -14, 0)
                r.dot:Hide()
                r:SetScript("OnClick", function(self) if self.check:IsEnabled() then self.check:Click() end end)
                r:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    if not pcall(GameTooltip.SetItemByID, GameTooltip, self.p.id) then GameTooltip:AddLine(Item.Name(self.p.id)) end
                    GameTooltip:Show()
                end)
                rows[n] = r
            end
            styleItem(r)
            r.p = p
            local have = onList(p.id, p.type)
            if p.checked and not have then
                local cost = BS:CostPerHour(p.id, p.type)
                if cost then total = total + cost else unknown = unknown + 1 end
            end
            r.icon:SetTexture(Item.Texture(p.id))
            r.icon:SetDesaturated(have)
            r.name:SetText(Item.Name(p.id))
            r.name:SetTextColor(unpack(have and C.off or C.text))
            r.col3:SetText(have and "on your list" or p.line)
            r.col2:SetText(p.req > 0 and p.req or "-")
            r.col2:SetTextColor(unpack(C.muted))
            r.check:SetChecked(p.checked and not have)
            r.check:SetEnabled(not have)
            r:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
            r:SetPoint("RIGHT", sf.content, "RIGHT")
            r:Show()
        end
        hideFrom(rows, #preset.rows + 1)
        sf.content:SetHeight(math.max(1, #preset.rows * ROW_H))
        sf:Update()
        page.total:SetText(total > 0 and ("|cff9a968eEstimated|r ~" .. BS:Money(total) .. "|cff9a968e per hour|r"
            .. (unknown > 0 and " |cff6f6b64(+" .. unknown .. " without price)|r" or "")) or
            (unknown > 0 and "|cff6f6b64No prices yet: scan the Auction House with Auctionator.|r" or ""))
    end
end

------------------------------------------------------------------------ page: settings
local NOT_IN_BAGS = {
    { value = "glow", label = "Glow", tip = "Blink red like any missing buff." },
    { value = "dim", label = "Dim", tip = "Stay on the bar, grey and quiet: a reminder to buy more." },
    { value = "hide", label = "Hide", tip = "Off the bar until you have the item again." },
}
local WARN_STEPS = { 0, 0.5, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 30 }
local HIDE_STEPS = { 5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240 }

local function warnLabel(minutes)
    if minutes <= 0 then return "off" end
    if minutes < 1 then return math.floor(minutes * 60 + 0.5) .. "s" end
    return minutes .. " min"
end

local function buildSettingsPage(page)
    pageHeader(page, "Settings", "How the bar and the alerts behave. Saved per character.")
    local y = -62
    -- gold title with a thin line running right and fading out
    local function section(title)
        local fs = text(page, F.section, title)
        fs:SetPoint("TOPLEFT", 18, y)
        local l = page:CreateTexture(nil, "ARTWORK")
        l:SetHeight(1)
        l:SetPoint("LEFT", fs, "RIGHT", 10, 0)
        l:SetPoint("RIGHT", page, "RIGHT", -22, 0)
        fade(l, { 0.75, 0.6, 0.3, 0.7 })
        y = y - 28
    end
    -- caption (+ grey description) indented under the section; returns the row's top y
    local function row(caption, sub)
        local fs = text(page, F.row, caption)
        fs:SetPoint("TOPLEFT", 70, y)
        if sub then
            local s = text(page, F.small, sub)
            s:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
        end
        local at = y
        y = y - (sub and 40 or 30)
        return at
    end
    local function checkRow(caption, sub, get, set)
        local at = row(caption, sub)
        local c = toggle(page, function(_, on) set(on) end)
        c:SetPoint("TOPLEFT", 26, at + 2)
        page.checks[#page.checks + 1] = { c, get }
    end
    page.checks = {}

    section("Display")
    checkRow("Only show what is missing", "Uncheck to show every item on the bar and move it with the green strip.",
        function() return BS:Options().locked end, function(on) BS:SetOption("locked", on) end)
    local at = row("Icon size")
    page.scale = stepper(page, 44, function(step)
        BS:SetOption("scale", math.max(0.5, math.min(2, BS:Options().scale + step * 0.1)))
        page:Fill()
    end)
    page.scale:SetPoint("TOPRIGHT", -24, at + 4)
    at = row("Missing items not in your bags")
    page.nib = picker(page, 110, nil, function() return NOT_IN_BAGS end, function() return BS:Options().notInBags end,
        function(value) BS:SetOption("notInBags", value) page:Fill() end)
    page.nib:SetPoint("TOPRIGHT", -24, at + 4)
    at = row("Hide the bar for")
    page.hide = stepper(page, 50, function(step)
        local opt, now = BS:Options(), BS:Options().hideMinutes
        local pick = step > 0 and HIDE_STEPS[#HIDE_STEPS] or HIDE_STEPS[1]
        if step > 0 then for _, v in ipairs(HIDE_STEPS) do if v > now then pick = v break end end
        else for n = #HIDE_STEPS, 1, -1 do if HIDE_STEPS[n] < now then pick = HIDE_STEPS[n] break end end end
        opt.hideMinutes = pick
        page:Fill()
    end)
    page.hide:SetPoint("TOPRIGHT", -24, at + 4)
    checkRow("Minimap button", nil, function() return BS:Options().minimap end,
        function(on) BS:SetMinimapButton(on) end)

    y = y - 4
    section("Warnings")
    at = row("Show a buff again before it runs out", "Never earlier than its last quarter, so short buffs aren't always orange.")
    page.warn = stepper(page, 50, function(step)
        local now = BS:Options().warnMinutes
        local pick = step > 0 and WARN_STEPS[#WARN_STEPS] or WARN_STEPS[1]
        if step > 0 then for _, v in ipairs(WARN_STEPS) do if v > now then pick = v break end end
        else for n = #WARN_STEPS, 1, -1 do if WARN_STEPS[n] < now then pick = WARN_STEPS[n] break end end end
        BS:SetOption("warnMinutes", pick)
        page:Fill()
    end)
    page.warn:SetPoint("TOPRIGHT", -24, at + 4)

    y = y - 4
    section("Alert panel")
    for _, moment in ipairs({ { "readycheck", "On ready check" }, { "instance", "When entering a dungeon or raid" },
                              { "resurrect", "After resurrecting in a dungeon or raid" } }) do
        checkRow(moment[2], nil, function() return BS:Options().alertOn[moment[1]] end,
            function(on) BS:Options().alertOn[moment[1]] = on end)
    end

    y = y - 4
    section("Tools")
    local test = button(page, "Test warnings", 120, function()
        if BS:StartTest(10, function() if not InCombatLockdown() then window:Show() refresh() end end) then window:Hide() end
    end)
    test:SetPoint("TOPLEFT", 18, y)
    local check = button(page, "Show alert now", 120, function() BS:RunCheck(true) end)
    check:SetPoint("LEFT", test, "RIGHT", 8, 0)
    page.hideNow = button(page, "Hide bar", 150, function() BS:ToggleHidden() page:Fill() end)
    page.hideNow:SetPoint("LEFT", check, "RIGHT", 8, 0)
    local keyHint = text(page, F.small,
        "Tip: bind a key to \"Use next missing buff\" in Key Bindings > BuffSentinel to rebuff with one key.")
    keyHint:SetPoint("TOPLEFT", 18, y - 32)

    function page:Fill()
        local opt = BS:Options()
        for _, pair in ipairs(page.checks) do pair[1]:SetChecked(pair[2]()) end
        page.scale.value:SetText(math.floor(opt.scale * 100 + 0.5) .. "%")
        page.warn.value:SetText(warnLabel(opt.warnMinutes))
        page.hide.value:SetText(opt.hideMinutes .. " min")
        local hidden = BS:HiddenText()
        page.hideNow.label:SetText(hidden and ("Show bar (" .. hidden .. ")") or ("Hide bar " .. opt.hideMinutes .. " min"))
        for _, o in ipairs(NOT_IN_BAGS) do if o.value == opt.notInBags then page.nib:Refresh(o.label) end end
    end
end

------------------------------------------------------------------------ page: news
-- What changed lately, a thank-you, and where to leave comments or report bugs. Links can't be
-- opened from the game, so each one sits in a box to copy from (click it, then Ctrl+C).
local CONTENT_W = WIN_W - SIDE_W - 4

local function linkCard(page, link, width)
    local card = CreateFrame("Frame", nil, page)
    card:SetSize(width, 62)
    fill(card, { 0.1, 0.09, 0.075, 1 })
    outline(card, { 0.42, 0.34, 0.18, 0.9 })
    local title = text(card, F.section, link.title)
    title:SetPoint("TOPLEFT", 12, -9)
    local note = text(card, F.small, link.note)
    note:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 1)
    local box = CreateFrame("EditBox", nil, card)
    box:SetHeight(22)
    box:SetPoint("BOTTOMLEFT", 10, 9)
    box:SetPoint("BOTTOMRIGHT", -10, 9)
    box:SetAutoFocus(false)
    box:SetFontObject(F.row)
    box:SetTextInsets(6, 6, 0, 0)
    fill(box, { 0.03, 0.03, 0.03, 1 })
    outline(box, { 0.4, 0.33, 0.18, 1 })
    box:SetText(link.url)
    box:SetCursorPosition(0)
    box:SetScript("OnTextChanged", function(self, typed)         -- read-only: typing puts it back
        if typed then self:SetText(link.url) self:HighlightText() end
    end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) self:SetCursorPosition(0) end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return card
end

local function buildNewsPage(page)
    local news = BS:News()
    pageHeader(page, "News", "What changed lately, and how to reach me.")
    local y = -62
    local function section(title)
        local fs = text(page, F.section, title)
        fs:SetPoint("TOPLEFT", 18, y)
        local l = page:CreateTexture(nil, "ARTWORK")
        l:SetHeight(1)
        l:SetPoint("LEFT", fs, "RIGHT", 10, 0)
        l:SetPoint("RIGHT", page, "RIGHT", -22, 0)
        fade(l, { 0.75, 0.6, 0.3, 0.7 })
        y = y - 26
    end
    local function para(value, indent, color)
        local fs = text(page, F.row, value, color)
        fs:SetWordWrap(true)
        fs:SetJustifyH("LEFT")
        fs:SetWidth(CONTENT_W - indent - 26)
        fs:SetPoint("TOPLEFT", indent, y)
        y = y - math.max(fs:GetStringHeight(), 14) - 7
        return fs
    end

    section("What's new in " .. news.version)
    for _, line in ipairs(news.changes) do
        local d = dot(page)
        d:SetSize(6, 6)
        setDot(d, C.gold)
        d:SetPoint("TOPLEFT", 24, y - 5)
        para(line, 38)
    end

    y = y - 10
    section("Thank you")
    para(news.thanks, 18)

    y = y - 10
    section("Comments, ideas and bugs")
    para("Links can't be opened from the game: click one, press Ctrl+C and paste it in your browser.", 18, C.muted)
    local cardW = math.floor((CONTENT_W - 18 - 24 - 12) / 2)
    for i, link in ipairs(news.links) do
        local card = linkCard(page, link, cardW)
        card:SetPoint("TOPLEFT", 18 + (i - 1) * (cardW + 12), y - 4)
    end

    local sign = text(page, F.section, "- Tasdingao")
    sign:SetPoint("BOTTOMRIGHT", -26, 14)

    function page:Fill() end
end

------------------------------------------------------------------------ frame, sidebar, navigation
local NAV = {
    { key = "list", label = "My list", icon = "Interface\\Icons\\INV_Potion_93" },
    { key = "bags", label = "From bags", icon = "Interface\\Icons\\INV_Misc_Bag_08" },
    { key = "cleanup", label = "Clean up", icon = "Interface\\Icons\\INV_Misc_Coin_02" },
    { key = "class", label = "Class buffs", icon = "class" },
    { key = "presets", label = "Presets", icon = "Interface\\Icons\\INV_Misc_Book_09" },
    { key = "settings", label = "Settings", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
    { key = "news", label = "News", icon = "Interface\\Icons\\INV_Letter_15" },
}
local NAV_STEP = 34

local function showPage(key)
    current = key
    if key == "news" then BS:MarkNewsSeen() end
    for k, p in pairs(pages) do p:SetShown(k == key) end
    for k, b in pairs(nav) do
        local on = k == key
        paint(b.bg, on and C.select or { 0, 0, 0, 0 })
        for _, e in ipairs(b.frame) do e:SetShown(on) end
        b.label:SetTextColor(unpack(on and C.gold or C.text))
    end
    if dropdown then dropdown:Hide() end
    refresh()
end

local function addonVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ADDON_NAME, "Version") or ""
end

local function createWindow()
    window = CreateFrame("Frame", "BuffSentinelEditor", UIParent)
    window:SetSize(WIN_W, WIN_H)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:SetScript("OnReceiveDrag", acceptCursorItem)
    window:SetScript("OnMouseUp", acceptCursorItem)
    window:SetScript("OnHide", function() if dropdown then dropdown:Hide() end end)
    window:Hide()
    tinsert(UISpecialFrames, "BuffSentinelEditor")
    fill(window, C.bg)
    outline(window, { 0.72, 0.58, 0.3, 0.95 }, 2)

    -- header (drag to move), with a warm glow fading from the left
    local head = CreateFrame("Frame", nil, window)
    head:SetPoint("TOPLEFT", 2, -2)
    head:SetPoint("TOPRIGHT", -2, -2)
    head:SetHeight(HEADER_H)
    fill(head, C.header)
    local glow = head:CreateTexture(nil, "BORDER")
    glow:SetAllPoints()
    fade(glow, { 0.42, 0.3, 0.12, 0.45 })
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() window:StartMoving() end)
    head:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    local under = hline(head, C.border)
    under:SetPoint("BOTTOMLEFT")
    under:SetPoint("BOTTOMRIGHT")
    local logo = head:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(LOGO)
    logo:SetSize(36, 36)
    logo:SetPoint("LEFT", 10, 0)
    local title = text(head, F.title, "BuffSentinel")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, -1)
    local sub = text(head, F.small, "CONSUMABLE & BUFF TRACKER")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -1)
    local close = iconButton(head, "Interface\\Buttons\\UI-StopButton", 16, "Close", function() window:Hide() end)
    close:SetPoint("RIGHT", -12, 0)

    -- footer
    local foot = CreateFrame("Frame", nil, window)
    foot:SetPoint("BOTTOMLEFT", 2, 2)
    foot:SetPoint("BOTTOMRIGHT", -2, 2)
    foot:SetHeight(FOOTER_H)
    fill(foot, C.header)
    local over = hline(foot, C.line)
    over:SetPoint("TOPLEFT")
    over:SetPoint("TOPRIGHT")
    local credit = text(foot, F.small, "made by Tasdingao")
    credit:SetPoint("LEFT", 10, 0)
    local version = text(foot, F.small, "v" .. addonVersion())
    version:SetPoint("RIGHT", -10, 0)

    -- sidebar
    local bar = CreateFrame("Frame", nil, window)
    bar:SetPoint("TOPLEFT", 2, -HEADER_H - 2)
    bar:SetPoint("BOTTOMLEFT", 2, FOOTER_H + 2)
    bar:SetWidth(SIDE_W)
    fill(bar, C.side)
    local edge = bar:CreateTexture(nil, "BORDER")
    edge:SetWidth(1)
    edge:SetPoint("TOPRIGHT")
    edge:SetPoint("BOTTOMRIGHT")
    paint(edge, { 0.52, 0.42, 0.22, 0.5 })

    local _, playerClass = UnitClass("player")
    for i, item in ipairs(NAV) do
        local b = CreateFrame("Button", nil, bar)
        b:SetPoint("TOPLEFT", 10, -12 - (i - 1) * NAV_STEP)
        b:SetPoint("TOPRIGHT", -10, -12 - (i - 1) * NAV_STEP)
        b:SetHeight(30)
        b.bg = fill(b, { 0, 0, 0, 0 })
        fill(b, C.hover, "HIGHLIGHT")
        b.frame = outline(b, { 0.72, 0.58, 0.3, 0.9 })     -- the selected item sits in a gold box
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(20, 20)
        b.icon:SetPoint("LEFT", 8, 0)
        if item.icon == "class" and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[playerClass] then
            b.icon:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
            b.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[playerClass]))
        else
            b.icon:SetTexture(item.icon == "class" and "Interface\\Icons\\Spell_Nature_Regeneration" or item.icon)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        b.label = text(b, F.nav, item.label)
        b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
        b.count = text(b, F.small, "")
        b.count:SetPoint("RIGHT", -10, 0)
        b:SetScript("OnClick", function() showPage(item.key) end)
        if item.key == "news" then                     -- a small dot until this version's news is read
            b.new = dot(b)
            b.new:SetSize(7, 7)
            setDot(b.new, C.gold)
            b.new:SetPoint("RIGHT", -12, 0)
        end
        nav[item.key] = b
    end

    local navBottom = -12 - #NAV * NAV_STEP
    local sep = bar:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", 16, navBottom - 8)
    sep:SetPoint("TOPRIGHT", -16, navBottom - 8)
    fade(sep, { 0.75, 0.6, 0.3, 0.7 })
    local sy = navBottom - 24
    side.status = {}
    for i, s in ipairs({ { "ok", "Up", C.ok }, { "low", "Expiring", C.low }, { "missing", "Missing", C.missing } }) do
        local d = dot(bar)
        d:SetPoint("TOPLEFT", 18, sy - (i - 1) * 18 - 4)
        setDot(d, s[3])
        local l = text(bar, F.row, s[2])
        l:SetPoint("TOPLEFT", 32, sy - (i - 1) * 18)
        local v = text(bar, F.row, "0")
        v:SetPoint("TOPRIGHT", -16, sy - (i - 1) * 18)
        side.status[s[1]] = v
    end
    side.cost = text(bar, F.small, "")
    side.cost:SetPoint("TOPLEFT", 18, sy - 62)
    side.cost:SetPoint("RIGHT", -12, 0)
    side.cost:SetJustifyH("LEFT")

    side.shop = button(bar, "Send to Auctionator", SIDE_W - 24, function() BS:SendToAuctionator() end, 24)
    side.shop:SetPoint("BOTTOM", 0, 12)
    side.shop:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Send to Auctionator")
        if not BS:HasAuctionator() then
            GameTooltip:AddLine("Auctionator is not installed or not enabled.", 1, 0.3, 0.3, true)
            GameTooltip:Show()
            return
        end
        GameTooltip:AddLine("Creates the shopping list \"BuffSentinel\" with every item below its restock amount.", 1, 1, 1, true)
        local list = BS:ShoppingList()
        if #list == 0 then
            GameTooltip:AddLine("Nothing to buy right now.", 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine(" ")
            local total, unknown = 0, 0
            for _, item in ipairs(list) do
                local price = BS:PriceOf(item.entry.id)
                if price then total = total + price * item.quantity else unknown = unknown + 1 end
                GameTooltip:AddDoubleLine(item.name .. "  x" .. item.quantity, price and BS:Money(price * item.quantity) or "?",
                    1, 1, 1, 1, 0.82, 0)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Estimated total", BS:Money(total) .. (unknown > 0 and " + ?" or ""), 1, 0.82, 0, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    side.shop:HookScript("OnLeave", GameTooltip_Hide)

    -- pages
    local builders = { list = buildListPage, bags = buildBagsPage, cleanup = buildCleanupPage, class = buildClassPage,
                       presets = buildPresetsPage, settings = buildSettingsPage, news = buildNewsPage }
    for key, build in pairs(builders) do
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", SIDE_W + 2, -HEADER_H - 2)
        page:SetPoint("BOTTOMRIGHT", -2, FOOTER_H + 2)
        page:Hide()
        build(page)
        pages[key] = page
    end

    buildPanel()
    pages.list.openPanel = function(entry)
        if panelEntry == entry and panel:IsShown() then panelEntry = nil panel:Hide()
        else panelEntry = entry panel:Show() end
        refresh()
    end

    -- keep status dots and timers current while open
    local since = 0
    window:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 1 then
            since = 0
            if current == "list" then pages.list:Fill() end
            refresh(true)
        end
    end)
end

-- refresh(sidebarOnly): sidebar counts always; the current page and the panel unless sidebarOnly
function refresh(sidebarOnly)
    if not window or not window:IsShown() then return end
    local counts = { ok = 0, low = 0, missing = 0 }
    for _, entry in ipairs(BS:Entries()) do
        local def = BS:DefOf(entry)
        if not def or BS:CastName(entry) then
            local s = BS:Status(entry)
            counts[s] = (counts[s] or 0) + 1
        end
    end
    for k, v in pairs(side.status) do v:SetText(counts[k]) end
    local cost, unknown = BS:ListCostPerHour()
    side.cost:SetText(cost > 0 and ("~" .. BS:Money(cost) .. " per hour" .. (unknown > 0 and " +?" or "")) or
        (unknown > 0 and "Prices: scan the AH" or ""))
    side.shop:SetEnabled(BS:HasAuctionator())
    nav.list.count:SetText(#BS:Entries())
    nav.bags.count:SetText(#candidates > 0 and #candidates or "")
    nav.news.new:SetShown(BS:NewsUnseen())
    if sidebarOnly then return end
    cleanup = BS:CleanupItems()
    local weaker = 0
    for _, item in ipairs(cleanup) do if item.group == "weaker" then weaker = weaker + 1 end end
    nav.cleanup.count:SetText(weaker > 0 and weaker or "")
    if pages[current] then pages[current]:Fill() end
    fillPanel()
end

function BS:ToggleEditor()
    if not window then createWindow() end
    if window:IsShown() then
        window:Hide()
        return
    end
    scanBags()
    window:Show()
    -- nothing on the list and nothing in the bags to pick from: start from a preset
    if #BS:Entries() == 0 and #candidates == 0 then showPage("presets") else showPage(current) end
end

-- /bsent news: open the editor on the News page
function BS:ShowNews()
    if not window then createWindow() end
    if not window:IsShown() then
        scanBags()
        window:Show()
    end
    showPage("news")
end

BS.onChange = function() refresh() end
BS.onBags = function()
    if window and window:IsShown() then
        scanBags()
        refresh()
    end
end

-- first time with an empty list: open the editor once
local opener = CreateFrame("Frame")
opener:RegisterEvent("PLAYER_LOGIN")
opener:SetScript("OnEvent", function()
    local opt = BS:Options()
    if #BS:Entries() == 0 and not opt.editorShown then
        opt.editorShown = true
        C_Timer.After(3, function()
            if not InCombatLockdown() and not (window and window:IsShown()) then BS:ToggleEditor() end
        end)
    end
end)
