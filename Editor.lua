--[[
BuffSentinel editor: a window to manage the watch list without slash commands.

  Left  - "My list": every watched item. Click the type to change it, ^ / v to reorder, X to remove.
  Right - "In bags": consumables found in your bags that are not on the list yet. The likely buff
          items come pre-checked (elixirs, flasks, scrolls, stones/oils, and food whose tooltip
          mentions Well Fed); "Add checked" puts the checked ones on the list.
  Bottom - options: show only what is missing (lock), warning minutes, icon size.
  Dropping an item anywhere on the window also adds it.
]]

local _, ns = ...
local BS = ns.BS
local Item, TYPES = BS.Item, BS.TYPES

local LIST_W, BAG_W, PANE_H = 330, 290, 300
local WIN_W, WIN_H = 14 + LIST_W + 12 + BAG_W + 14, 530
local COVER_W = 260
local ROW_H = 26

local TYPE_CYCLE = { buff = "food", food = "mh", mh = "oh", oh = "buff" }
local TYPE_SHORT = { buff = "Buff", food = "Food", mh = "Weapon", oh = "Weapon 2" }

local window, listPane, bagPane
local listTitle, lockCheck, warnValue, scaleValue
local candidates = {}        -- { id = itemID, kind = type, likely = bool, checked = bool }

------------------------------------------------------------------------ reading the bags
local function slotsIn(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function itemIn(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    return GetContainerItemID and GetContainerItemID(bag, slot)
end

local hiddenTip
local function tooltipText(itemId)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemId)
        if ok and type(data) == "table" and data.lines then
            for _, line in ipairs(data.lines) do
                local text = line.leftText
                if type(text) == "string" and not BS.IsSecret(text) then lines[#lines + 1] = text end
            end
            return lines
        end
    end
    -- older API: read a hidden tooltip
    hiddenTip = hiddenTip or CreateFrame("GameTooltip", "BuffSentinelHiddenTip", nil, "GameTooltipTemplate")
    hiddenTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    hiddenTip:ClearLines()
    if pcall(hiddenTip.SetItemByID, hiddenTip, itemId) then
        for i = 1, hiddenTip:NumLines() do
            local fs = _G["BuffSentinelHiddenTipTextLeft" .. i]
            local text = fs and fs:GetText()
            if type(text) == "string" and not BS.IsSecret(text) then lines[#lines + 1] = text end
        end
    end
    hiddenTip:Hide()
    return lines
end

local function givesWellFed(itemId)
    for _, text in ipairs(tooltipText(itemId)) do
        local lower = text:lower()
        if lower:find("well fed") or lower:find("bem alimentad") or lower:find("bem%-alimentad") then
            return true
        end
    end
    return false
end

-- kind, likely  - or nil when the item isn't worth listing
local function classify(itemId)
    local classID, subClassID = Item.ClassOf(itemId)
    local hasUse = Item.UseSpell(itemId) ~= nil
    -- 0 consumable, 7 trade goods (old stones), 8 item enhancement
    if classID == 0 or classID == 7 or classID == 8 then
        local name = Item.Name(itemId)
        for _, hint in ipairs(BS.WEAPON_NAME_HINTS) do
            if name:find(hint) and hasUse then return "mh", true end
        end
    end
    if classID ~= 0 and classID ~= 8 then return nil end
    if classID == 0 and subClassID == 7 then return nil end                 -- bandages
    if classID == 0 and subClassID == 5 then return "food", givesWellFed(itemId) end
    if classID == 0 and (subClassID == 2 or subClassID == 3 or subClassID == 4) then
        return "buff", true                                                 -- elixir, flask, scroll
    end
    if not hasUse then return nil end
    return "buff", false                                                    -- potions and others
end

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

------------------------------------------------------------------------ widget helpers
local function newButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function newText(parent, template, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    fs:SetText(text or "")
    return fs
end

local function showItemTip(owner, itemId, extra)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, itemId) then GameTooltip:AddLine(Item.Name(itemId)) end
    if extra then GameTooltip:AddLine(extra, 0.6, 0.8, 1, true) end
    GameTooltip:Show()
end

local function newPane(parent, left, top, width, height)
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("TOPLEFT", left, top)
    box:SetSize(width, height)
    box.rowWidth = width - 30
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.4)

    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(box.rowWidth, 1)
    scroll:SetScrollChild(content)

    box.content, box.rows = content, {}
    box.empty = newText(box, "GameFontDisable")
    box.empty:SetPoint("CENTER")
    box.empty:SetWidth(width - 40)
    return box
end

local function newRowBase(pane, n)
    local row = CreateFrame("Frame", nil, pane.content)
    row:SetSize(pane.rowWidth, ROW_H)
    row:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
    row:EnableMouse(true)
    local hl = row:CreateTexture(nil, "BACKGROUND")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, n % 2 == 0 and 0.04 or 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = newText(row, "GameFontHighlightSmall")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

------------------------------------------------------------------------ side panel: equivalent buffs
-- "Also counts as up": stronger buffs that don't stack with the item (Fortitude vs Scroll of
-- Stamina). Lists the defaults, what you ticked before, and every buff you have right now.
local refresh                -- forward
local coverPanel, coverEntry     -- the entry (table) whose equivalents are being edited

local function coverEntryIndex()
    for i, entry in ipairs(BS:Entries()) do
        if entry == coverEntry then return i, entry end
    end
end

local function newCoverRow(n)
    local row = newRowBase(coverPanel.pane, n)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(24, 24)
    row.check:SetPoint("LEFT", 0, 0)
    row.check:SetScript("OnClick", function(self)
        local i = coverEntryIndex()
        if i then BS:SetCover(i, row.buffName, self:GetChecked()) end
    end)
    row.name:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
    row.name:SetPoint("RIGHT", -2, 0)
    return row
end

local function fillCovers()
    if not coverPanel or not coverPanel:IsShown() then return end
    local _, entry = coverEntryIndex()
    if not entry then coverPanel:Hide() return end
    coverPanel.title:SetText("Settings for\n|cffffffff" .. BS:EntryName(entry) .. "|r")

    -- low stock (items only)
    local isItem = entry.type ~= "spell"
    coverPanel.stock:SetShown(isItem)
    if isItem then
        local limit = BS:LowStockOf(entry)
        coverPanel.stock.value:SetText(limit == 0 and "off" or tostring(limit))
        local restock = BS:RestockOf(entry)
        coverPanel.stock.restock:SetText(restock == 0 and "off" or tostring(restock))
    end

    -- equivalent buffs (not for weapon enchants)
    local def = BS:DefOf(entry)
    local noCovers = entry.type == "mh" or entry.type == "oh" or (def and def.weapon)
    coverPanel.covers:SetShown(not noCovers)
    coverPanel.noCovers:SetShown(noCovers and true or false)
    if noCovers then return end

    local covers, own = BS:CoversOf(entry), BS:OwnBuffNames(entry)
    local active = BS:ActiveBuffNames()
    local activeSet, names, seen = {}, {}, {}
    local function addName(name)
        if not seen[name] and not own[name] then seen[name] = true names[#names + 1] = name end
    end
    for _, name in ipairs(active or {}) do activeSet[name] = true end
    for name in pairs(covers) do addName(name) end
    for name in pairs(entry.covers or {}) do addName(name) end
    for _, name in ipairs(active or {}) do addName(name) end
    table.sort(names, function(a, b)
        if (covers[a] or false) ~= (covers[b] or false) then return covers[a] or false end
        return a < b
    end)

    local pane = coverPanel.pane
    for n, name in ipairs(names) do
        local row = pane.rows[n] or newCoverRow(n)
        pane.rows[n] = row
        row.buffName = name
        row.check:SetChecked(covers[name] or false)
        row.name:SetText(name .. (activeSet[name] and "  |cff60ff60(up now)|r" or ""))
        row:Show()
    end
    for n = #names + 1, #pane.rows do pane.rows[n]:Hide() end
    pane.content:SetHeight(math.max(1, #names * ROW_H))
    pane.empty:SetText(#names > 0 and "" or (active and "No buffs on you right now." or "In combat: buffs are hidden."))
end

local function createCoverPanel()
    local p = CreateFrame("Frame", nil, window)
    p:SetSize(COVER_W, WIN_H)
    p:SetPoint("TOPLEFT", window, "TOPRIGHT", 2, 0)
    p:EnableMouse(true)
    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)

    p.title = newText(p, "GameFontNormal")
    p.title:SetPoint("TOPLEFT", 10, -10)
    p.title:SetWidth(COVER_W - 20)
    p.title:SetJustifyH("LEFT")

    -- stock: two aligned rows of "caption  [-] N [+]"
    p.stock = CreateFrame("Frame", nil, p)
    p.stock:SetPoint("TOPLEFT", 10, -50)
    p.stock:SetSize(COVER_W - 20, 100)
    local function stockRow(y, caption, onStep)
        local text = newText(p.stock, "GameFontNormalSmall", caption)
        text:SetPoint("TOPLEFT", 0, y)
        local minus = newButton(p.stock, "-", 24, function() onStep(-1) end)
        minus:SetPoint("TOPLEFT", 112, y + 5)
        local value = newText(p.stock, "GameFontHighlight")
        value:SetWidth(40)
        value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
        local plus = newButton(p.stock, "+", 24, function() onStep(1) end)
        plus:SetPoint("LEFT", value, "RIGHT", 2, 0)
        return value
    end
    p.stock.value = stockRow(-6, "Low stock below:", function(delta)
        local _, entry = coverEntryIndex()
        if entry then BS:SetLowStock(entry, BS:LowStockOf(entry) + delta) end
    end)
    -- restock target: steps of 1 up to 20, then of 5
    p.stock.restock = stockRow(-34, "Restock to:", function(delta)
        local _, entry = coverEntryIndex()
        if not entry then return end
        local v = BS:RestockOf(entry)
        if delta > 0 then v = v < 20 and v + 1 or v + 5 else v = v <= 20 and v - 1 or v - 5 end
        BS:SetRestock(entry, v)
    end)
    local stockInfo = newText(p.stock, "GameFontDisableSmall",
        "Low stock: the count turns yellow and the alert lists it. Restock to: how many "
        .. "\"Send to Auctionator\" buys up to. 0 = off.")
    stockInfo:SetPoint("TOPLEFT", 0, -62)
    stockInfo:SetWidth(COVER_W - 20)
    stockInfo:SetJustifyH("LEFT")

    -- equivalent buffs
    p.covers = CreateFrame("Frame", nil, p)
    p.covers:SetPoint("TOPLEFT", 0, -160)
    p.covers:SetPoint("BOTTOMRIGHT", 0, 44)
    local coversTitle = newText(p.covers, "GameFontNormal", "Equivalent buffs")
    coversTitle:SetPoint("TOPLEFT", 10, 0)
    local info = newText(p.covers, "GameFontHighlightSmall",
        "Check buffs that don't stack with this one and are as strong or stronger. "
        .. "While one of them is up, this is not shown as missing. "
        .. "A buff must be on you to show up here.")
    info:SetPoint("TOPLEFT", coversTitle, "BOTTOMLEFT", 0, -4)
    info:SetWidth(COVER_W - 20)
    info:SetJustifyH("LEFT")
    p.pane = newPane(p.covers, 8, -76, COVER_W - 16, WIN_H - 160 - 44 - 80)

    p.noCovers = newText(p, "GameFontDisableSmall", "Weapon enchants have no equivalent buffs.")
    p.noCovers:SetPoint("TOPLEFT", 10, -166)
    p.noCovers:SetWidth(COVER_W - 20)
    p.noCovers:SetJustifyH("LEFT")

    local close = newButton(p, "Close", 80, function() p:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -10, 14)
    p:Hide()
    coverPanel = p
end

local function openCovers(entry)
    if not entry then return end
    if not coverPanel then createCoverPanel() end
    if coverPanel:IsShown() and coverEntry == entry then coverPanel:Hide() return end
    coverEntry = entry
    coverPanel:Show()
    fillCovers()
end

-- "Blessing of Might" -> "Might", "Aspect of the Hawk" -> "Hawk", "Frost Armor" -> "Frost"...
local function shortSpell(name)
    return (name:gsub("^Greater ", ""):gsub("^Blessing of ", ""):gsub("^Aspect of the ", "")
        :gsub(" Armor$", ""):gsub(" Aura$", ""):gsub(" Weapon$", ""):gsub("^Demon ", ""))
end

-- class buffs with several spells: cycle which one a click casts
local function cycleCast(i, entry)
    local def = BS:DefOf(entry)
    local known = def and BS:KnownCasts(def) or {}
    if #known < 2 then return end
    local current, nextIndex = BS:CastName(entry), 1
    for n, name in ipairs(known) do
        if name == current then nextIndex = n % #known + 1 end
    end
    BS:SetPreferredCast(i, known[nextIndex])
end

------------------------------------------------------------------------ left pane: my list

local function newListRow(n)
    local row = newRowBase(listPane, n)
    row.icon:SetPoint("LEFT", 2, 0)

    row.remove = newButton(row, "X", 24, function()
        BS:Remove(row.index)
        scanBags()           -- the removed item may go back to the bag column
        refresh()
    end)
    row.remove:SetPoint("RIGHT", -2, 0)
    row.down = newButton(row, "v", 24, function() BS:Move(row.index, 1) end)
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -1, 0)
    row.up = newButton(row, "^", 24, function() BS:Move(row.index, -1) end)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -1, 0)
    row.kind = newButton(row, "", 62, function()
        local entry = BS:Entries()[row.index]
        if not entry then return end
        if entry.type == "spell" then cycleCast(row.index, entry)
        else BS:SetType(row.index, TYPE_CYCLE[entry.type]) end
    end)
    row.equiv = newButton(row, "...", 24, function() openCovers(BS:Entries()[row.index]) end)
    row.equiv:SetPoint("RIGHT", row.up, "LEFT", -4, 0)
    row.equiv:SetScript("OnEnter", function(self)
        local entry = BS:Entries()[row.index]
        if not entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Settings")
        if entry.type ~= "spell" then
            local limit = BS:LowStockOf(entry)
            GameTooltip:AddLine("Low stock below: " .. (limit == 0 and "off" or limit), 1, 1, 1)
        end
        local names = {}
        for name in pairs(BS:CoversOf(entry)) do names[#names + 1] = name end
        table.sort(names)
        if #names > 0 then GameTooltip:AddLine("Equivalent buffs:", 1, 1, 1) end
        for _, name in ipairs(names) do GameTooltip:AddLine("- " .. name, 0.4, 1, 0.4) end
        GameTooltip:Show()
    end)
    row.equiv:SetScript("OnLeave", GameTooltip_Hide)
    row.kind:SetPoint("RIGHT", row.equiv, "LEFT", -2, 0)
    row.kind:SetScript("OnEnter", function(self)
        local entry = BS:Entries()[row.index]
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if entry and entry.type == "spell" then
            local def = BS:DefOf(entry)
            local known = def and BS:KnownCasts(def) or {}
            GameTooltip:AddLine("Class buff")
            if #known > 1 then
                GameTooltip:AddLine("Click to choose which spell a click on the bar casts:", 1, 1, 1, true)
                local current = BS:CastName(entry)
                for _, name in ipairs(known) do
                    GameTooltip:AddLine((name == current and "> " or "   ") .. name,
                        name == current and 0.4 or 0.7, name == current and 1 or 0.7, name == current and 0.4 or 0.7)
                end
            else
                GameTooltip:AddLine("Any of its ranks counts as up; a click casts your highest rank.", 1, 1, 1, true)
            end
        else
            GameTooltip:AddLine("Click to change the type")
            GameTooltip:AddLine("Buff: elixir, flask, scroll...\nFood: any Well Fed\n"
                .. "Weapon / Weapon 2: stone or oil on the main / off hand", 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    row.kind:SetScript("OnLeave", GameTooltip_Hide)

    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.kind, "LEFT", -4, 0)
    row:SetScript("OnEnter", function(self)
        local entry = BS:Entries()[self.index]
        if not entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        BS:FillTooltip(entry)
        GameTooltip:Show()
    end)
    return row
end

local STATUS_COLOR = { ok = "|cff60ff60", low = "|cffffa020", missing = "|cffff6060" }

local function fillList()
    local entries = BS:Entries()
    for i, entry in ipairs(entries) do
        local row = listPane.rows[i] or newListRow(i)
        listPane.rows[i] = row
        row.index = i
        row.icon:SetTexture(BS:EntryIcon(entry))
        local def = BS:DefOf(entry)
        local color = STATUS_COLOR[BS:Status(entry)]
        if def and not BS:CastName(entry) then color = "|cff808080" end         -- not learned yet
        local count, stock = BS:EntryCount(entry), ""
        if count then
            stock = (BS:IsLowStock(entry, count) and "  |cffffd200x" or "  |cff999999x") .. count .. "|r"
        end
        row.name:SetText(color .. BS:EntryName(entry) .. "|r" .. stock)
        if def then
            local cast = BS:CastName(entry)
            row.kind:SetText(#BS:KnownCasts(def) > 1 and cast and shortSpell(cast) or "Class")
        else
            row.kind:SetText(TYPE_SHORT[entry.type])
        end
        row.equiv:SetEnabled(not (def and def.weapon))   -- imbues: no stock, no equivalents
        row.up:SetEnabled(i > 1)
        row.down:SetEnabled(i < #entries)
        row:Show()
    end
    for i = #entries + 1, #listPane.rows do listPane.rows[i]:Hide() end
    listPane.content:SetHeight(math.max(1, #entries * ROW_H))
    listPane.empty:SetText(#entries == 0 and "Your list is empty.\nCheck items under \"In bags\" or \"Class buffs\",\nor drag items onto this window." or "")
    listTitle:SetText(("My list (%d)  |cff60ff60up|r |cffffa020expiring|r |cffff6060missing|r")
        :format(#entries))
end

------------------------------------------------------------------------ right pane: bags
local function newBagRow(n)
    local row = newRowBase(bagPane, n)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(24, 24)
    row.check:SetPoint("LEFT", 0, 0)
    row.check:SetScript("OnClick", function(self)
        local c = candidates[row.index]
        if c then c.checked = self:GetChecked() and true or false end
    end)
    row.icon:SetPoint("LEFT", row.check, "RIGHT", 2, 0)

    row.kind = newButton(row, "", 62, function()
        local c = candidates[row.index]
        if c then c.kind = TYPE_CYCLE[c.kind] refresh() end
    end)
    row.kind:SetPoint("RIGHT", -2, 0)
    row.count = newText(row, "GameFontHighlightSmall")
    row.count:SetPoint("RIGHT", row.kind, "LEFT", -4, 0)

    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row:SetScript("OnEnter", function(self)
        local c = candidates[self.index]
        if c then
            showItemTip(self, c.id, c.likely and "Likely a buff consumable (pre-checked)"
                or "Doesn't look like a long buff; check it to watch it anyway")
        end
    end)
    return row
end

local function fillBag()
    for i, c in ipairs(candidates) do
        local row = bagPane.rows[i] or newBagRow(i)
        bagPane.rows[i] = row
        row.index = i
        row.icon:SetTexture(Item.Texture(c.id))
        row.name:SetText((c.likely and "|cffffffff" or "|cff999999") .. Item.Name(c.id) .. "|r")
        row.count:SetText("x" .. Item.Count(c.id))
        row.kind:SetText(TYPE_SHORT[c.kind])
        row.check:SetChecked(c.checked)
        row:Show()
    end
    for i = #candidates + 1, #bagPane.rows do bagPane.rows[i]:Hide() end
    bagPane.content:SetHeight(math.max(1, #candidates * ROW_H))
    bagPane.empty:SetText(#candidates == 0 and "No new consumables in your bags." or "")
end

------------------------------------------------------------------------ right pane: class buffs
local classPane

local function newClassRow(n)
    local row = newRowBase(classPane, n)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(24, 24)
    row.check:SetPoint("LEFT", 0, 0)
    row.check:SetScript("OnClick", function(self)
        if self:GetChecked() then BS:AddClassBuff(row.def) else BS:RemoveClassBuff(row.def) end
        refresh()
    end)
    row.icon:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
    row.note = newText(row, "GameFontDisableSmall")
    row.note:SetPoint("RIGHT", -4, 0)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.note, "LEFT", -4, 0)
    row:SetScript("OnEnter", function(self)
        local def = self.def
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(def.label)
        GameTooltip:AddLine("Counts as up with any of:", 1, 1, 1)
        for _, name in ipairs(def.cast) do GameTooltip:AddLine("- " .. name, 0.4, 1, 0.4) end
        for _, name in ipairs(def.also or {}) do GameTooltip:AddLine("- " .. name, 0.4, 1, 0.4) end
        if def.weapon then GameTooltip:AddLine("Checked as a weapon enchant on your main hand.", 0.6, 0.8, 1, true) end
        GameTooltip:Show()
    end)
    return row
end

local function fillClass()
    local defs = BS:ClassBuffs()
    for n, def in ipairs(defs) do
        local row = classPane.rows[n] or newClassRow(n)
        classPane.rows[n] = row
        row.def = def
        local known = BS:KnownCasts(def)
        row.icon:SetTexture(BS:EntryIcon({ type = "spell", spell = def.id }))   -- "?" when not learned
        row.icon:SetDesaturated(#known == 0)
        row.name:SetText((#known > 0 and "|cffffffff" or "|cff808080") .. def.label .. "|r")
        row.note:SetText(#known == 0 and "not learned" or "")
        row.check:SetChecked(BS:TrackedIndex(def) ~= nil)
        row:Show()
    end
    for n = #defs + 1, #classPane.rows do classPane.rows[n]:Hide() end
    classPane.content:SetHeight(math.max(1, #defs * ROW_H))
    classPane.empty:SetText(#defs == 0 and "Your class has no buffs to track here." or "")
end

local function addChecked()
    local added = 0
    for _, c in ipairs(candidates) do
        if c.checked and not BS:Has(c.id) and BS:Add(c.id, c.kind, true) then added = added + 1 end
    end
    BS.Chat(added == 0 and "nothing checked to add." or (added .. " items added."))
    scanBags()
    refresh()
end

local function setAllChecked(value)
    for _, c in ipairs(candidates) do c.checked = value end
    refresh()
end

------------------------------------------------------------------------ options row
local NOT_IN_BAGS_CYCLE = { glow = "dim", dim = "hide", hide = "glow" }
local NOT_IN_BAGS_LABEL = { glow = "Glow", dim = "Dim", hide = "Hide" }
local notInBagsButton
local alertChecks = {}

-- "Warn at" choices, in minutes (0.5 = 30 seconds)
local WARN_STEPS = { 0, 0.5, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 25, 30 }

local function warnLabel(minutes)
    if minutes <= 0 then return "off" end
    if minutes < 1 then return math.floor(minutes * 60 + 0.5) .. "s" end
    return minutes .. " min"
end

-- the next step up (direction 1) or down (-1) from the current value
local function stepWarn(direction)
    local current = BS:Options().warnMinutes
    local pick = direction > 0 and WARN_STEPS[#WARN_STEPS] or WARN_STEPS[1]
    if direction > 0 then
        for _, v in ipairs(WARN_STEPS) do if v > current then pick = v break end end
    else
        for n = #WARN_STEPS, 1, -1 do if WARN_STEPS[n] < current then pick = WARN_STEPS[n] break end end
    end
    BS:SetOption("warnMinutes", pick)
end

local function fillOptions()
    local opt = BS:Options()
    for key, check in pairs(alertChecks) do check:SetChecked(opt.alertOn[key]) end
    notInBagsButton:SetText(NOT_IN_BAGS_LABEL[opt.notInBags] or "Dim")
    lockCheck:SetChecked(opt.locked)
    warnValue:SetText(warnLabel(opt.warnMinutes))
    scaleValue:SetText(math.floor(opt.scale * 100 + 0.5) .. "%")
end

local function stepper(parent, x, caption, onMinus, onPlus)
    local cap = newText(parent, "GameFontNormalSmall", caption)
    cap:SetPoint("BOTTOMLEFT", x, 22)
    local minus = newButton(parent, "-", 24, onMinus)
    minus:SetPoint("BOTTOMLEFT", x + cap:GetStringWidth() + 6, 16)
    local value = newText(parent, "GameFontHighlight")
    value:SetWidth(52)
    value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    local plus = newButton(parent, "+", 24, onPlus)
    plus:SetPoint("LEFT", value, "RIGHT", 2, 0)
    return value
end

------------------------------------------------------------------------ the window
local function acceptCursorItem()
    local what, itemId = GetCursorInfo()
    if what ~= "item" then return end
    ClearCursor()
    BS:Add(itemId)
    scanBags()
    refresh()
end

local rightTab = "bags"
local tabs, bagControls, classControls = {}, {}, {}

local function setTab(name)
    rightTab = name
    bagPane:SetShown(name == "bags")
    classPane:SetShown(name == "class")
    for _, w in ipairs(bagControls) do w:SetShown(name == "bags") end
    for _, w in ipairs(classControls) do w:SetShown(name == "class") end
    tabs.bags:SetEnabled(name ~= "bags")         -- the selected tab looks pressed (disabled)
    tabs.class:SetEnabled(name ~= "class")
    refresh()
end

local function createWindow()
    local ok, f = pcall(CreateFrame, "Frame", "BuffSentinelEditor", UIParent, "BasicFrameTemplateWithInset")
    if not ok or not f then
        f = CreateFrame("Frame", "BuffSentinelEditorPlain", UIParent)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
    end
    window = f
    f:SetSize(WIN_W, WIN_H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnReceiveDrag", acceptCursorItem)
    f:SetScript("OnMouseUp", acceptCursorItem)
    f:Hide()
    tinsert(UISpecialFrames, f:GetName())          -- Esc closes it

    local title = newText(f, "GameFontHighlight", "BuffSentinel")
    title:SetPoint("TOP", 0, -6)

    -- left
    listTitle = newText(f, "GameFontNormal")
    listTitle:SetPoint("TOPLEFT", 16, -36)
    listPane = newPane(f, 14, -54, LIST_W, PANE_H)

    -- right: two tabs sharing the same spot
    local bagLeft = 14 + LIST_W + 12
    bagPane = newPane(f, bagLeft, -54, BAG_W, PANE_H)
    classPane = newPane(f, bagLeft, -54, BAG_W, PANE_H)

    tabs.bags = newButton(f, "In bags", 84, function() setTab("bags") end)
    tabs.bags:SetPoint("BOTTOMLEFT", bagPane, "TOPLEFT", 0, 2)
    local className = UnitClass("player")
    tabs.class = newButton(f, "Class buffs" .. (className and (" (" .. className .. ")") or ""), 150,
        function() setTab("class") end)
    tabs.class:SetPoint("LEFT", tabs.bags, "RIGHT", 4, 0)

    local addBtn = newButton(f, "Add checked", 104, addChecked)
    addBtn:SetPoint("TOPRIGHT", bagPane, "BOTTOMRIGHT", 0, -6)
    local none = newButton(f, "None", 50, function() setAllChecked(false) end)
    none:SetPoint("RIGHT", addBtn, "LEFT", -4, 0)
    local all = newButton(f, "All", 44, function() setAllChecked(true) end)
    all:SetPoint("RIGHT", none, "LEFT", -4, 0)
    local scan = newButton(f, "Rescan", 74, function() scanBags() refresh() end)
    scan:SetPoint("RIGHT", all, "LEFT", -4, 0)
    bagControls = { addBtn, none, all, scan }

    local classHint = newText(f, "GameFontDisableSmall", "Check the buffs you want to keep up.")
    classHint:SetPoint("TOPLEFT", classPane, "BOTTOMLEFT", 2, -10)
    classControls = { classHint }

    local hint = newText(f, "GameFontDisableSmall",
        "Tip: drag an item from your bags onto this window to add it. Bind a key to "
        .. "\"Use next missing buff\" (Key Bindings > BuffSentinel) to rebuff with one key.")
    hint:SetPoint("TOPLEFT", listPane, "BOTTOMLEFT", 2, -10)
    hint:SetWidth(LIST_W - 170)
    hint:SetJustifyH("LEFT")

    -- export what needs restocking to an Auctionator shopping list
    local shop = newButton(f, "Send to Auctionator", 160, function() BS:SendToAuctionator() end)
    shop:SetPoint("TOPRIGHT", listPane, "BOTTOMRIGHT", 0, -6)
    shop:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Send to Auctionator")
        if not BS:HasAuctionator() then
            GameTooltip:AddLine("Auctionator is not installed or not enabled.", 1, 0.3, 0.3, true)
            GameTooltip:Show()
            return
        end
        GameTooltip:AddLine("Creates the shopping list \"BuffSentinel\" with every item below its "
            .. "\"Restock to\" amount (set it in each item's ... settings).", 1, 1, 1, true)
        local list = BS:ShoppingList()
        if #list == 0 then
            GameTooltip:AddLine("Nothing to buy right now.", 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine(" ")
            for _, item in ipairs(list) do
                GameTooltip:AddDoubleLine(item.name, "x" .. item.quantity, 1, 1, 1, 1, 0.82, 0)
            end
        end
        GameTooltip:Show()
    end)
    shop:SetScript("OnLeave", GameTooltip_Hide)

    -- options
    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.12)
    divider:SetHeight(1)
    divider:SetPoint("BOTTOMLEFT", 14, 114)
    divider:SetPoint("BOTTOMRIGHT", -14, 114)

    -- alert moments
    local alertCaption = newText(f, "GameFontNormalSmall", "Alert me on:")
    alertCaption:SetPoint("BOTTOMLEFT", 16, 88)
    local x = 16 + alertCaption:GetStringWidth() + 8
    for _, moment in ipairs({ { "readycheck", "Ready check" }, { "instance", "Entering a dungeon/raid" },
                              { "resurrect", "Resurrecting in a dungeon/raid" } }) do
        local key, text = moment[1], moment[2]
        local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        check:SetSize(24, 24)
        check:SetPoint("BOTTOMLEFT", x, 82)
        check:SetScript("OnClick", function(self)
            BS:Options().alertOn[key] = self:GetChecked() and true or false
        end)
        local label = newText(f, "GameFontHighlightSmall", text)
        label:SetPoint("LEFT", check, "RIGHT", 1, 0)
        alertChecks[key] = check
        x = x + 24 + label:GetStringWidth() + 14
    end

    lockCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    lockCheck:SetSize(26, 26)
    lockCheck:SetPoint("BOTTOMLEFT", 14, 48)
    lockCheck:SetScript("OnClick", function(self)
        BS:SetOption("locked", self:GetChecked() and true or false)
        fillOptions()
    end)
    local lockText = newText(f, "GameFontHighlightSmall", "Only show what is missing\n(uncheck to move the bar)")
    lockText:SetPoint("LEFT", lockCheck, "RIGHT", 2, 0)
    lockText:SetJustifyH("LEFT")

    local nibCaption = newText(f, "GameFontNormalSmall", "Missing item not in your bags:")
    nibCaption:SetPoint("BOTTOMLEFT", 300, 56)
    notInBagsButton = newButton(f, "", 70, function()
        local opt = BS:Options()
        BS:SetOption("notInBags", NOT_IN_BAGS_CYCLE[opt.notInBags] or "dim")
        fillOptions()
    end)
    notInBagsButton:SetPoint("LEFT", nibCaption, "RIGHT", 6, 0)
    notInBagsButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Missing items you don't carry")
        GameTooltip:AddLine("Glow: blink red like any missing buff\n"
            .. "Dim: stay on the bar, grey and quiet (a reminder to buy more)\n"
            .. "Hide: off the bar until you have the item again", 1, 1, 1, true)
        GameTooltip:AddLine("Class buffs are not affected.", 0.6, 0.8, 1)
        GameTooltip:Show()
    end)
    notInBagsButton:SetScript("OnLeave", GameTooltip_Hide)

    warnValue = stepper(f, 14, "Warn at",
        function() stepWarn(-1) fillOptions() end,
        function() stepWarn(1) fillOptions() end)
    scaleValue = stepper(f, 300, "Size",
        function() BS:SetOption("scale", math.max(0.5, BS:Options().scale - 0.1)) fillOptions() end,
        function() BS:SetOption("scale", math.min(2, BS:Options().scale + 0.1)) fillOptions() end)

    -- test: hide this window (it covers the bar), show sample warnings, then come back
    local testButton = newButton(f, "Test warnings", 120, function()
        if BS:StartTest(10, function() if not InCombatLockdown() then f:Show() refresh() end end) then
            f:Hide()
        end
    end)
    testButton:SetPoint("BOTTOMRIGHT", -14, 16)
    testButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Test warnings")
        GameTooltip:AddLine("Closes this window for 10 seconds and shows your list on the bar with "
            .. "sample states: missing (red glow), expiring (orange timer) and none in your bags "
            .. "(follows the \"not in your bags\" option).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    testButton:SetScript("OnLeave", GameTooltip_Hide)

    -- keep status colours current while open
    local since = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 1 then since = 0 fillList() end
    end)

    setTab(rightTab)
end

function refresh()
    if not window or not window:IsShown() then return end
    fillList()
    if rightTab == "class" then fillClass() else fillBag() end
    fillOptions()
    fillCovers()
end

function BS:ToggleEditor()
    if not window then createWindow() end
    if window:IsShown() then
        window:Hide()
    else
        scanBags()
        window:Show()
        refresh()
    end
end

BS.onChange = refresh
BS.onBags = function()
    if window and window:IsShown() then
        scanBags()
        refresh()
    end
end

-- first time with an empty list: open the editor once, so the bag scan is right there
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
