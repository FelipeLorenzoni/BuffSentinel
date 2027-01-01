--[[
BuffSentinel clean up: consumables in your bags you may not need any more, to sell to a vendor
or mail to your bank character (the "Clean up" page of the editor).

  weaker - another item on your list raises the same stat(s) more (even if this one is listed too)
  other  - a consumable that isn't on your list

Only weaker items are ever pre-checked, and only while you carry the stronger one and can use it.
Nothing happens on its own: selling and attaching to a mail both take a click, and the mail is
left for you to read and send.
]]

local _, ns = ...
local BS = ns.BS
local Item = BS.Item

local MAX_SELL = 12                  -- the vendor's buyback tab holds 12, so a click can be undone
local choices = {}                   -- [row key] = { group =, checked = }: what the player ticked
local refusedByMail = {}             -- [itemID] = true: the mail didn't take it (this session)
local conjured = {}                  -- [itemID] = true / false, once its tooltip has been read

------------------------------------------------------------------------ bags
local function slotsIn(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

-- { id =, count =, locked =, bound =, noValue = } or nil for an empty slot
local function slotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if not info or not info.itemID then return nil end
        return { id = info.itemID, count = info.stackCount or 1, locked = info.isLocked,
                 bound = info.isBound, noValue = info.hasNoValue }
    end
    if not GetContainerItemInfo then return nil end
    local _, count, locked, _, _, _, _, _, noValue, id, bound = GetContainerItemInfo(bag, slot)
    if not id then return nil end
    return { id = id, count = count or 1, locked = locked, bound = bound, noValue = noValue }
end

local function eachSlot(visit)       -- visit(info, bag, slot); return true to stop
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, slotsIn(bag) do
            local info = slotInfo(bag, slot)
            if info and visit(info, bag, slot) then return end
        end
    end
end

-- what a vendor pays for one; nil when the game hasn't loaded the item yet
function BS:VendorPriceOf(itemId)
    local getter = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not getter then return nil end
    return (select(11, getter(itemId)))
end

-- "Conjured Item" is a tooltip line; ITEM_CONJURED is that line in the game's language
local function isConjured(itemId)
    if conjured[itemId] == nil and ITEM_CONJURED then
        local lines = BS.TooltipLines(itemId)
        for _, line in ipairs(lines) do
            if line == ITEM_CONJURED then conjured[itemId] = true return true end
        end
        if #lines > 1 then conjured[itemId] = false end      -- one line or none: not loaded yet
    end
    return conjured[itemId] or false
end

-- why a stack can't go by mail, or nil when it can
local function noMailReason(info)
    if info.bound then return "Soulbound" end
    if isConjured(info.id) then return "Conjured" end
    if refusedByMail[info.id] then return "Can't be mailed" end
end

-- stacks of one item that can be mailed and stacks that can't are two rows
local function rowKey(info) return info.id .. (noMailReason(info) and ":nomail" or "") end

------------------------------------------------------------------------ what can go
-- you carry an item of your list that is stronger than this one, and your level can use it
local function strongerAtHand(itemId)
    local level = UnitLevel("player") or 60
    for _, entry in ipairs(BS:Entries()) do
        if entry.type == "buff" and entry.id and entry.id ~= itemId then
            local covers, more = BS:Covers(entry.id, itemId)
            if covers and more and Item.Count(entry.id) > 0 and BS:RequiredLevel(entry.id) <= level then return true end
        end
    end
    return false
end

-- { { key =, id =, group = "weaker" | "other", noMail = reason or nil, count =,
--     stronger = list entry or nil, checked = }, ... }
function BS:CleanupItems()
    local byKey, list = {}, {}
    eachSlot(function(info)
        local key = rowKey(info)
        local item = byKey[key]
        if item == nil then
            item = false
            local kind = BS.ClassifyItem(info.id)
            if kind then
                local stronger = kind == "buff" and BS:StrongerOnList({ id = info.id, type = "buff" }) or nil
                if stronger or not BS:Has(info.id) then
                    item = { key = key, id = info.id, group = stronger and "weaker" or "other", noMail = noMailReason(info),
                             count = 0, stronger = stronger }
                    list[#list + 1] = item
                end
            end
            byKey[key] = item
        end
        if item then item.count = item.count + info.count end
    end)
    for key, choice in pairs(choices) do         -- gone, or there for another reason now: forget the tick
        if not byKey[key] or byKey[key].group ~= choice.group then choices[key] = nil end
    end
    for _, item in ipairs(list) do
        if choices[item.key] then item.checked = choices[item.key].checked
        else item.checked = item.group == "weaker" and strongerAtHand(item.id) end
    end
    table.sort(list, function(a, b)
        if a.group ~= b.group then return a.group == "weaker" end
        local nameA, nameB = Item.Name(a.id), Item.Name(b.id)
        if nameA ~= nameB then return nameA < nameB end
        return a.key < b.key
    end)
    return list
end

function BS:CheckCleanup(item, on)
    item.checked = on and true or false
    choices[item.key] = { group = item.group, checked = item.checked }
end

local function checkedRows()
    local rows, any = {}, false
    for _, item in ipairs(BS:CleanupItems()) do
        if item.checked then rows[item.key] = true any = true end
    end
    return rows, any
end

------------------------------------------------------------------------ vendor and mailbox
local open = {}                      -- merchant / mail: is that window open?
local watcher = CreateFrame("Frame")
local STATE = {
    MERCHANT_SHOW = { "merchant", true }, MERCHANT_CLOSED = { "merchant", false },
    MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail", false },
}
for event in pairs(STATE) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent", function(_, event) open[STATE[event][1]] = STATE[event][2] end)

-- Sells the checked items, at most 12 stacks a click. Returns stacks, copper.
function BS:SellChecked()
    -- without a vendor the same call would use (drink, eat) the item instead of selling it
    if not open.merchant then BS.Chat("open a vendor first.") return 0, 0 end
    if InCombatLockdown() then BS.Chat("not in combat.") return 0, 0 end
    local rows, any = checkedRows()
    if not any then BS.Chat("nothing checked to sell.") return 0, 0 end
    local use = C_Container and C_Container.UseContainerItem or UseContainerItem
    local stacks, copper, more, unsellable = 0, 0, false, 0
    eachSlot(function(info, bag, slot)
        if info.locked or not rows[rowKey(info)] then return end
        local price = BS:VendorPriceOf(info.id)
        if info.noValue or not price or price <= 0 then unsellable = unsellable + 1 return end
        if stacks == MAX_SELL then more = true return true end
        use(bag, slot)
        stacks, copper = stacks + 1, copper + price * info.count
    end)
    if stacks > 0 then
        BS.Chat(("selling %d stack%s for %s. Changed your mind? Use the vendor's buyback tab.")
            :format(stacks, stacks == 1 and "" or "s", BS:Money(copper)))
    end
    if more then BS.Chat("12 stacks per click, so all of it fits in the buyback tab. Click again for the rest.") end
    if unsellable > 0 then BS.Chat(unsellable .. " checked stack(s) can't be sold to a vendor.") end
    return stacks, copper
end

-- Fills in the recipient and attaches the checked items to a new mail. Never sends it.
-- Returns how many stacks were attached.
function BS:MailChecked()
    local bank = BS:Options().bankName
    if not open.mail then BS.Chat("open a mailbox first.") return 0 end
    if InCombatLockdown() then BS.Chat("not in combat.") return 0 end
    if not bank then BS.Chat("type the name of your bank character first.") return 0 end
    if bank:lower() == (UnitName("player") or ""):lower() then
        BS.Chat("you can't mail items to yourself: type the name of another character.")
        return 0
    end
    if not (SendMailNameEditBox and MailFrameTab2 and ClickSendMailItemButton) then
        BS.Chat("the game's mail window wasn't found.")
        return 0
    end
    if GetCursorInfo() then BS.Chat("put down what you are holding first.") return 0 end
    local rows, any = checkedRows()
    if not any then BS.Chat("nothing checked to mail.") return 0 end

    MailFrameTab2:Click()                                    -- the Send Mail tab
    SendMailNameEditBox:SetText(bank)
    local free = {}
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if not (HasSendMailItem and HasSendMailItem(i)) then free[#free + 1] = i end
    end
    local pickup = C_Container and C_Container.PickupContainerItem or PickupContainerItem
    local stacks, left, refused, more = 0, 0, {}, false
    eachSlot(function(info, bag, slot)
        if info.locked or not rows[rowKey(info)] then return end
        if noMailReason(info) then left = left + 1 return end
        if not free[stacks + 1] then more = true return true end
        pickup(bag, slot)
        ClickSendMailItemButton(free[stacks + 1])
        if GetCursorInfo() then                              -- not accepted: back to the bag
            ClearCursor()
            refused[#refused + 1] = info.id
            left = left + 1
        else
            stacks = stacks + 1
        end
    end)
    if stacks > 0 then
        BS.Chat(("%d stack%s attached for %s. Check the mail and press Send.")
            :format(stacks, stacks == 1 and "" or "s", bank))
    end
    if more then BS.Chat("the mail is full. Send it, then click again for the rest.") end
    if left > 0 then BS.Chat(left .. " checked stack(s) can't be mailed and stayed in your bags.") end
    for _, id in ipairs(refused) do refusedByMail[id] = true end
    if #refused > 0 and BS.onChange then BS.onChange() end   -- they move to the "can't be mailed" group
    return stacks
end

function BS:SetBankName(name)
    name = (name or ""):match("^%s*(.-)%s*$")
    BS:Options().bankName = name ~= "" and name or nil
end
