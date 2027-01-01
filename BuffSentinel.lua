--[[
BuffSentinel - a watch list of consumables for WoW Forever.

  * You build the list yourself: pick an item up from your bags and drop it on the "+".
  * Only entries whose buff is missing (or about to expire) are shown, with a pulsing red glow.
    With every buff up, nothing is on screen.
  * Clicking an icon uses the item (stones/oils go on the right weapon).

How a buff is recognised, for each entry:
  1. the item's own "Use:" spell (elixirs, flasks, scrolls...),
  2. buffs remembered from earlier uses: when one watched item disappears from your bags and a new
     long buff shows up right after, that buff belongs to that item (saved account-wide),
  3. food: any "Well Fed" buff; weapon items: the temporary weapon enchant on that hand.

Forever hides buff details during combat, so the last known state is kept (timers keep running)
and the icons are only rearranged once combat ends (secure buttons can't move in combat). An item
that leaves the bags in combat is taken as its buff being up until the buffs can be read again.
]]

local ADDON_NAME, ns = ...
local BS = {}
ns.BS = BS                   -- shared with Editor.lua

------------------------------------------------------------------------ constants
local ICON_SIZE     = 36
local SPACING       = 4
local MIN_BUFF_SECS = 300   -- a consumable buff lasts at least this long (procs/shouts are shorter)
local MATCH_WINDOW  = 60    -- secs after an item leaves the bags in which a new buff may be tied to it
local TICK          = 0.5
local UNKNOWN_ICON  = "Interface\\Icons\\INV_Misc_QuestionMark"

local TYPES = {
    buff = "buff",
    food = "food",
    mh   = "weapon (main hand)",
    oh   = "weapon2 (off hand)",
    spell = "class buff",
}
local TYPE_ALIASES = { buff = "buff", food = "food", weapon = "mh", mh = "mh", weapon2 = "oh", oh = "oh" }

-- buffs that are never "the" buff of a consumable (eating/drinking in progress)
local NOT_A_RESULT = {
    ["Food"] = true, ["Drink"] = true, ["Food & Drink"] = true,
    ["Comida"] = true, ["Bebida"] = true, ["Comida e Bebida"] = true,
}
local WELL_FED_PATTERNS = { "^Well Fed", "^Bem [Aa]limentad" }
-- long buffs you get from the world, not from an item: never learned as an item's buff
-- (Well-Rested shows up when you enter an inn or a city, often right after you ate)
-- (world buffs land on you from other players' turn-ins or from camp, any time)
local NEVER_LEARNED = {
    ["Well-Rested"] = true, ["Well Rested"] = true, ["Camp Benefits"] = true,
    ["Rallying Cry of the Dragonslayer"] = true, ["Might of Stormwind"] = true,
    ["Warchief's Blessing"] = true, ["Spirit of Zandalar"] = true, ["Songflower Serenade"] = true,
    ["Fengus' Ferocity"] = true, ["Mol'dar's Moxie"] = true, ["Slip'kik's Savvy"] = true,
}
local LEARN_RULES = 2        -- bumped when learning got stricter: buffs learned before are dropped
local WEAPON_NAME_HINTS = { "Stone$", "Weightstone", "Oil$", "Poison", "Imbue", "Spellstone",
                            "Firestone", "^Pedra", "[OoÓó]leo", "Veneno" }

------------------------------------------------------------------------ runtime state
local account, char          -- saved variables
local snapshot = { byId = {}, byName = {}, keys = {}, hidden = true }
local weaponExpiry = { mh = nil, oh = nil }   -- absolute expiry, false = none, nil = unknown
local lastCounts = {}        -- [itemID] = count seen last time
local consumedAt = {}        -- [itemID] = GetTime() when its count dropped
local usedInCombat = {}      -- [itemID] = { expires, duration } for items used while buffs are hidden
local castInCombat = {}      -- [class buff id] = true for class buffs cast while buffs are hidden
local weaponsHidden = false  -- the game hides weapon enchants right now (in combat)
local enchantedInCombat = {} -- [hand] = true for a stone, oil or imbue put on while they are hidden
local clickedAt = {}         -- [entry index] = GetTime() of the last plain click on its icon in combat
local CLICK_WINDOW = 8       -- seconds a click is trusted for (a stone takes a few to apply)
local pool = {}              -- icon buttons
local visibleKey             -- which entries the current layout shows
local frame, dragBar, dropZone

local function chat(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff4fd18bBuffSentinel|r " .. text)
end

local function isSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

local function combatLocked()
    return InCombatLockdown() and true or false
end

------------------------------------------------------------------------ saved data
function BS:LoadSaved()
    BuffSentinelDB = BuffSentinelDB or {}
    account = BuffSentinelDB
    account.buffsOf = account.buffsOf or {}       -- [itemID] = { [spellID] = name }
    account.durationOf = account.durationOf or {} -- [itemID] = buff length in seconds, as seen on you

    BuffSentinelCharDB = BuffSentinelCharDB or {}
    char = BuffSentinelCharDB
    -- array of { id = itemID, type = "buff"|"food"|"mh"|"oh" }
    --       or { type = "spell", spell = "CLASS:key", prefer = spell name to cast (optional) }
    char.entries = char.entries or {}
    if char.locked == nil then char.locked = true end
    char.warnMinutes = char.warnMinutes or 2
    char.notInBags = char.notInBags or "dim"      -- missing item you don't carry: "glow" | "dim" | "hide"
    char.alertOn = char.alertOn or {}             -- when the "missing / low" banner shows
    for _, moment in ipairs({ "readycheck", "instance", "resurrect" }) do
        if char.alertOn[moment] == nil then char.alertOn[moment] = true end
    end
    char.scale = char.scale or 1
    char.anchor = char.anchor or { "CENTER", "CENTER", 0, 180 }
    char.hideMinutes = char.hideMinutes or 30     -- how long "hide" hides the bar by default
    -- char.hiddenUntil: time() when a hidden bar comes back (nil = shown)
    if char.minimap == nil then char.minimap = true end
    char.minimapAngle = char.minimapAngle or 210  -- degrees around the minimap
    self:ForgetWrongBuffs()
end

-- Older versions could learn a wrong buff for an item: Well-Rested for any item, any buff at all
-- for food (food is matched by Well Fed only), or a buff another player cast on you right after
-- you used the item (Arcane Intellect for an elixir). Drop those, and the duration seen with them.
-- Buffs learned before LEARN_RULES are all dropped once: most of them were wrong.
function BS:ForgetWrongBuffs()
    if (account.learnRules or 1) < LEARN_RULES then
        for itemId in pairs(account.buffsOf) do account.durationOf[itemId] = nil end
        wipe(account.buffsOf)
        account.learnRules = LEARN_RULES
    end
    local food = {}
    for _, entry in ipairs(char.entries) do
        if entry.type == "food" and entry.id then food[entry.id] = true end
    end
    for itemId, buffs in pairs(account.buffsOf) do
        local dropped = false
        for spellId, name in pairs(buffs) do
            if food[itemId] or NEVER_LEARNED[name] then
                buffs[spellId] = nil
                dropped = true
            end
        end
        if dropped then account.durationOf[itemId] = nil end
        if next(buffs) == nil then account.buffsOf[itemId] = nil end
    end
end

------------------------------------------------------------------------ item info
local Item = {}

function Item.Count(id)
    local getter = C_Item and C_Item.GetItemCount or GetItemCount
    local ok, n = pcall(getter, id)
    if not ok or type(n) ~= "number" or isSecret(n) then return 0 end
    return n
end

function Item.Name(id)
    local name
    if C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id)
    elseif GetItemInfo then name = GetItemInfo(id) end
    return name or ("#" .. id)
end

function Item.Texture(id)
    local tex
    if C_Item and C_Item.GetItemIconByID then tex = C_Item.GetItemIconByID(id)
    elseif GetItemIcon then tex = GetItemIcon(id) end
    if not tex and C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(id)
    end
    return tex or UNKNOWN_ICON
end

function Item.UseSpell(id)
    local getter = C_Item and C_Item.GetItemSpell or GetItemSpell
    if not getter then return nil end
    return getter(id)              -- name, spellID (nil until the item is cached)
end

function Item.ClassOf(id)
    local getter = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not getter then return nil end
    local _, _, _, _, _, classID, subClassID = getter(id)
    return classID, subClassID
end

function Item.GuessType(id)
    local name = Item.Name(id)
    for _, hint in ipairs(WEAPON_NAME_HINTS) do
        if name:find(hint) then return "mh" end
    end
    local classID, subClassID = Item.ClassOf(id)
    if classID == 0 and subClassID == 5 then return "food" end   -- consumable / food & drink
    return "buff"
end

BS.Item = Item
BS.TYPES = TYPES
BS.Chat = chat
BS.IsSecret = isSecret
BS.WEAPON_NAME_HINTS = WEAPON_NAME_HINTS
function BS:Entries() return char.entries end
function BS:Options() return char end

local function offHandHoldsWeapon()
    local id = GetInventoryItemID("player", 17)
    if not id then return false end
    local classID = Item.ClassOf(id)
    return classID == nil or classID == 2
end

------------------------------------------------------------------------ class buffs
-- cast:   spells that give it, in order of preference (a click casts the first one you know,
--         or the one picked in the editor); casting by name always uses your highest rank.
-- also:   other buffs that count as up (group versions, the same buff from another player).
-- weapon: checked as a temporary enchant on that hand instead of a buff (shaman imbues).
local CLASS_BUFFS = {
    DRUID = {
        { key = "motw", label = "Mark of the Wild", cast = { "Mark of the Wild" }, also = { "Gift of the Wild" } },
        { key = "thorns", label = "Thorns", cast = { "Thorns" } },
        { key = "omen", label = "Omen of Clarity", cast = { "Omen of Clarity" } },
    },
    PRIEST = {
        { key = "fort", label = "Power Word: Fortitude", cast = { "Power Word: Fortitude" }, also = { "Prayer of Fortitude" } },
        { key = "spirit", label = "Divine Spirit", cast = { "Divine Spirit" }, also = { "Prayer of Spirit" } },
        { key = "shadowprot", label = "Shadow Protection", cast = { "Shadow Protection" }, also = { "Prayer of Shadow Protection" } },
        { key = "innerfire", label = "Inner Fire", cast = { "Inner Fire" } },
        { key = "fearward", label = "Fear Ward", cast = { "Fear Ward" } },
    },
    MAGE = {
        { key = "int", label = "Arcane Intellect", cast = { "Arcane Intellect" }, also = { "Arcane Brilliance" } },
        { key = "armor", label = "Armor (Mage / Ice / Frost)", cast = { "Mage Armor", "Ice Armor", "Frost Armor" } },
        { key = "dampen", label = "Dampen Magic", cast = { "Dampen Magic" } },
        { key = "amplify", label = "Amplify Magic", cast = { "Amplify Magic" } },
    },
    WARLOCK = {
        { key = "armor", label = "Demon Armor / Skin", cast = { "Demon Armor", "Demon Skin" } },
    },
    PALADIN = {
        { key = "blessing", label = "Blessing (any)",
          cast = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Salvation",
                   "Blessing of Light", "Blessing of Sanctuary" },
          also = { "Greater Blessing of Might", "Greater Blessing of Wisdom", "Greater Blessing of Kings",
                   "Greater Blessing of Salvation", "Greater Blessing of Light", "Greater Blessing of Sanctuary" } },
        { key = "aura", label = "Aura (any)",
          cast = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "Sanctity Aura",
                   "Shadow Resistance Aura", "Frost Resistance Aura", "Fire Resistance Aura" } },
        { key = "fury", label = "Righteous Fury", cast = { "Righteous Fury" } },
    },
    HUNTER = {
        { key = "aspect", label = "Aspect (any)",
          cast = { "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Cheetah",
                   "Aspect of the Pack", "Aspect of the Wild" } },
        { key = "trueshot", label = "Trueshot Aura", cast = { "Trueshot Aura" } },
    },
    WARRIOR = {
        { key = "shout", label = "Battle Shout", cast = { "Battle Shout" } },
    },
    SHAMAN = {
        { key = "shield", label = "Lightning Shield", cast = { "Lightning Shield" } },
        { key = "imbue", label = "Weapon imbue (main hand)", weapon = "mh",
          cast = { "Windfury Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Rockbiter Weapon" } },
    },
}

local classBuffById = {}
for class, list in pairs(CLASS_BUFFS) do
    for _, def in ipairs(list) do
        def.id = class .. ":" .. def.key
        classBuffById[def.id] = def
    end
end

-- spellID, icon of a spell you know (looking a spell up by name only works for known spells)
local function knownSpell(name)
    if not name then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and info.spellID then return info.spellID, info.iconID end
    end
    if GetSpellInfo then
        local ok, found, _, icon, _, _, _, spellId = pcall(GetSpellInfo, name)
        if ok and found then return spellId, icon end
    end
end

local function defOf(entry)
    return entry.type == "spell" and classBuffById[entry.spell] or nil
end

function BS:DefOf(entry) return defOf(entry) end

function BS:ClassBuffs()
    local _, class = UnitClass("player")
    return CLASS_BUFFS[class] or {}
end

function BS:KnownCasts(def)
    local list = {}
    for _, name in ipairs(def.cast) do
        if knownSpell(name) then list[#list + 1] = name end
    end
    return list
end

-- the spell a click casts: the one picked in the editor if you know it, else the first you know
function BS:CastName(entry)
    local def = defOf(entry)
    if not def then return nil end
    if entry.prefer and knownSpell(entry.prefer) then return entry.prefer end
    return self:KnownCasts(def)[1]
end

function BS:CastSpellId(entry)
    return (knownSpell(self:CastName(entry)))
end

function BS:EntryName(entry)
    if entry.type == "spell" then
        local def = defOf(entry)
        return def and def.label or "?"
    end
    return Item.Name(entry.id)
end

function BS:EntryIcon(entry)
    if entry.type == "spell" then
        local _, icon = knownSpell(self:CastName(entry))
        return icon or UNKNOWN_ICON
    end
    return Item.Texture(entry.id)
end

-- how many you carry; nil for class buffs
function BS:EntryCount(entry)
    if entry.type == "spell" then return nil end
    return Item.Count(entry.id)
end

-- Low stock, per item: entry.lowStock = warn below this many (nil = DEFAULT_LOW_STOCK, 0 = off)
local DEFAULT_LOW_STOCK = 3

function BS:LowStockOf(entry)
    if entry.type == "spell" then return 0 end
    return entry.lowStock or DEFAULT_LOW_STOCK
end

function BS:IsLowStock(entry, count)
    count = count or self:EntryCount(entry)
    local limit = self:LowStockOf(entry)
    return count ~= nil and limit > 0 and count < limit
end

function BS:SetLowStock(entry, value)
    entry.lowStock = math.max(0, math.min(99, value))
    if self.onChange then self.onChange() end
end

------------------------------------------------------------------------ shopping list (Auctionator)
-- Restock target, per item: entry.restock = how many you want to carry (nil = default, 0 = never
-- buy). "Send to Auctionator" puts every item below its target in an Auctionator shopping list,
-- with the missing amount as the quantity. Prices and buying are left to Auctionator.
local DEFAULT_RESTOCK = { buff = 10, food = 20, mh = 10, oh = 10 }
local SHOPPING_LIST_NAME = "BuffSentinel"

function BS:RestockOf(entry)
    if entry.type == "spell" then return 0 end
    return entry.restock or DEFAULT_RESTOCK[entry.type] or 10
end

function BS:SetRestock(entry, value)
    entry.restock = math.max(0, math.min(999, value))
    if self.onChange then self.onChange() end
end

-- { { entry =, name =, quantity = }, ... } for every item below its restock target;
-- second result: names of items skipped because the game hasn't loaded their name yet
function BS:ShoppingList()
    local list, notLoaded = {}, {}
    for _, entry in ipairs(char.entries) do
        local target = self:RestockOf(entry)
        local count = self:EntryCount(entry)
        if count and target > 0 and count < target then
            local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(entry.id)
                or (GetItemInfo and GetItemInfo(entry.id))
            if name then
                list[#list + 1] = { entry = entry, name = name, quantity = target - count }
            else
                if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(entry.id) end
                notLoaded[#notLoaded + 1] = "#" .. entry.id
            end
        end
    end
    return list, notLoaded
end

------------------------------------------------------------------------ prices (read-only, from other addons)
-- Estimates only: the last price Auctionator saw at the Auction House (or TSM's AuctionDB as a
-- fallback). Nothing is fetched by BuffSentinel itself; an item nobody scanned has no price.
function BS:PriceOf(itemId)
    if type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
        and Auctionator.API.v1.GetAuctionPriceByItemID then
        local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON_NAME, itemId)
        if ok and type(price) == "number" and price > 0 then return price, "Auctionator" end
    end
    if type(TSM_API) == "table" and TSM_API.GetCustomPriceValue then
        for _, source in ipairs({ "dbminbuyout", "dbmarket" }) do
            local ok, price = pcall(TSM_API.GetCustomPriceValue, source, "i:" .. itemId)
            if ok and type(price) == "number" and price > 0 then return price, "TSM" end
        end
    end
end

-- How long one item keeps its buff, in minutes: what we saw on you, else a guess by item kind.
-- Weapon oils hold 5 charges of 30 minutes, so one bottle counts as 150 minutes.
local DURATION_BY_SUBCLASS = { [2] = 60, [3] = 120, [4] = 30, [5] = 15 }   -- elixir, flask, scroll, food

function BS:DurationOf(itemId, entryType)
    local seen = account.durationOf and account.durationOf[itemId]
    if seen and seen > 0 then return seen / 60 end
    local name = Item.Name(itemId)
    if name:find("Oil$") then return 150 end
    if entryType == "mh" or entryType == "oh" then return 30 end
    local classID, subClassID = Item.ClassOf(itemId)
    if classID == 0 and DURATION_BY_SUBCLASS[subClassID] then return DURATION_BY_SUBCLASS[subClassID] end
    if entryType == "food" then return 15 end
    return 60
end

-- copper per hour of keeping this item's buff up, or nil without a price
function BS:CostPerHour(itemId, entryType)
    local price = self:PriceOf(itemId)
    if not price then return nil end
    return price * 60 / self:DurationOf(itemId, entryType)
end

-- 1g 23s 45c, coloured, rounded to silver above a gold
function BS:Money(copper)
    if not copper then return "?" end
    copper = math.floor(copper + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return ("%d|cffffd700g|r %d|cffc7c7cfs|r"):format(g, s) end
    if s > 0 then return ("%d|cffc7c7cfs|r %d|cffeda55fc|r"):format(s, c) end
    return ("%d|cffeda55fc|r"):format(c)
end

-- total copper per hour for the items of the list (class buffs cost nothing); second result:
-- how many items had no price
function BS:ListCostPerHour()
    local total, unknown = 0, 0
    for _, entry in ipairs(char.entries) do
        if entry.type ~= "spell" then
            local cost = self:CostPerHour(entry.id, entry.type)
            if cost then total = total + cost else unknown = unknown + 1 end
        end
    end
    return total, unknown
end

function BS:HasAuctionator()
    return type(Auctionator) == "table" and type(Auctionator.API) == "table"
        and type(Auctionator.API.v1) == "table"
        and type(Auctionator.API.v1.CreateShoppingList) == "function"
        and type(Auctionator.API.v1.ConvertToSearchString) == "function"
end

-- Create (or replace) the "BuffSentinel" shopping list in Auctionator. If the Auction House is
-- open, Auctionator starts searching it right away.
function BS:SendToAuctionator()
    if not self:HasAuctionator() then
        chat("Auctionator is not installed or not enabled.")
        return false
    end
    local list, notLoaded = self:ShoppingList()
    if #notLoaded > 0 then
        chat("some item names are still loading (" .. table.concat(notLoaded, ", ") .. "); try again in a moment.")
    end
    if #list == 0 then
        if #notLoaded == 0 then chat("nothing to buy: every item is at its restock target.") end
        return false
    end
    local api = Auctionator.API.v1
    local searchStrings = {}
    for _, item in ipairs(list) do
        local ok, search = pcall(api.ConvertToSearchString, ADDON_NAME,
            { searchString = item.name, isExact = true, categoryKey = "", quantity = item.quantity })
        if ok and type(search) == "string" then searchStrings[#searchStrings + 1] = search end
    end
    local ok, err = pcall(api.CreateShoppingList, ADDON_NAME, SHOPPING_LIST_NAME, searchStrings)
    if not ok then
        chat("Auctionator refused the list: " .. tostring(err))
        return false
    end
    chat(("sent %d item%s to the Auctionator shopping list \"%s\". Open the Auction House > Shopping tab.")
        :format(#searchStrings, #searchStrings == 1 and "" or "s", SHOPPING_LIST_NAME))
    return true
end

-- the game tooltip for an entry (item or spell), on a GameTooltip already owned by a frame
function BS:FillTooltip(entry)
    if entry.type == "spell" then
        local spellId = self:CastSpellId(entry)
        if not (spellId and pcall(GameTooltip.SetSpellByID, GameTooltip, spellId)) then
            GameTooltip:AddLine(self:EntryName(entry))
        end
    elseif not pcall(GameTooltip.SetItemByID, GameTooltip, entry.id) then
        GameTooltip:AddLine(Item.Name(entry.id))
    end
end

function BS:TrackedIndex(def)
    for i, entry in ipairs(char.entries) do
        if entry.type == "spell" and entry.spell == def.id then return i end
    end
end

------------------------------------------------------------------------ reading buffs
local function readAuras()
    local byId, byName, keys = {}, {}, {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local index = 1
        while true do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
            if not ok then return nil end
            if not aura then break end
            if isSecret(aura.name) or isSecret(aura.spellId) or isSecret(aura.expirationTime) then
                return nil
            end
            local info = { id = aura.spellId, name = aura.name, expires = aura.expirationTime or 0,
                           duration = (not isSecret(aura.duration) and aura.duration) or 0 }
            if aura.sourceUnit and not isSecret(aura.sourceUnit) then
                info.fromMe = aura.sourceUnit == "player"
            end
            byId[aura.spellId] = info
            byName[aura.name] = info
            keys[aura.auraInstanceID or (aura.spellId .. "@" .. info.expires)] = info
            index = index + 1
        end
    else
        for index = 1, 40 do
            local name, _, _, _, duration, expires, source, _, _, spellId = UnitBuff("player", index)
            if not name then break end
            local info = { id = spellId, name = name, expires = expires or 0, duration = duration or 0 }
            if source then info.fromMe = source == "player" end
            byId[spellId] = info
            byName[name] = info
            keys[spellId .. "@" .. info.expires] = info
        end
    end
    return { byId = byId, byName = byName, keys = keys }
end

local function readWeaponEnchants()
    local ok, mh, mhMs, _, _, oh, ohMs = pcall(GetWeaponEnchantInfo)
    if not ok then return end
    if isSecret(mh) or isSecret(oh) or isSecret(mhMs) or isSecret(ohMs) then
        weaponsHidden = true                  -- keep the old picture during combat
        return
    end
    weaponsHidden = false
    wipe(enchantedInCombat)                   -- the real enchants are readable again: they decide
    local now = GetTime()
    weaponExpiry.mh = mh and now + (mhMs or 0) / 1000 or false
    weaponExpiry.oh = oh and now + (ohMs or 0) / 1000 or false
end

-- Buffs that make a consumable pointless because they don't stack with it and are as strong or
-- stronger (keyed by the consumable's own buff name). The player can add more, or switch these
-- off, per entry in the editor ("=" button): entry.covers[buffName] = true / false.
local STRONGER_BUFFS = {
    ["Stamina"]   = { "Power Word: Fortitude", "Prayer of Fortitude" },
    ["Intellect"] = { "Arcane Intellect", "Arcane Brilliance" },
    ["Spirit"]    = { "Divine Spirit", "Prayer of Spirit" },
}

-- names of the buff(s) this entry itself gives
local function ownBuffNames(entry)
    local names = {}
    local def = defOf(entry)
    if def then
        for _, name in ipairs(def.cast) do names[name] = true end
        for _, name in ipairs(def.also or {}) do names[name] = true end
        return names
    end
    local spellName = Item.UseSpell(entry.id)
    if spellName then names[spellName] = true end
    for _, name in pairs(account.buffsOf[entry.id] or {}) do
        if type(name) == "string" then names[name] = true end
    end
    return names
end

function BS:OwnBuffNames(entry) return ownBuffNames(entry) end

-- set of buff names that also count as "up" for this entry
function BS:CoversOf(entry)
    local set = {}
    for own in pairs(ownBuffNames(entry)) do
        for _, other in ipairs(STRONGER_BUFFS[own] or {}) do set[other] = true end
    end
    for name, on in pairs(entry.covers or {}) do
        set[name] = on and true or nil
    end
    return set
end

function BS:SetCover(i, buffName, on)
    local entry = char.entries[i]
    if not entry then return end
    entry.covers = entry.covers or {}
    entry.covers[buffName] = on and true or false
    if self.onChange then self.onChange() end
end

-- names of the buffs you have right now (nil in combat, when the game hides them)
function BS:ActiveBuffNames()
    if snapshot.hidden then return nil end
    local list = {}
    for name in pairs(snapshot.byName) do
        if not NOT_A_RESULT[name] then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

local directAura                -- forward

-- the aura of the spell an item casts when used (Elixir of Lesser Defense: "Armor"), if you have it.
-- By spell ID when it is known: different items can give buffs of the same name (Scroll of Agility
-- and Elixir of Lesser Agility both give "Agility", +5 and +8), so a name alone can be the other one.
-- An item whose buff has another ID than its spell learns it (account.buffsOf) on first use.
local function ownSpellAura(itemId, auras)
    local spellName, spellId = Item.UseSpell(itemId)
    local hit
    if spellId then hit = auras.byId[spellId] else hit = spellName and auras.byName[spellName] end
    if hit and not NOT_A_RESULT[hit.name] then return hit end
end

-- the aura that satisfies an entry: its own buff, or a stronger one that covers it
local function auraFor(entry, auras)
    local own = directAura(entry, auras)
    if own then return own end
    if entry.type == "mh" or entry.type == "oh" then return nil end
    local def = defOf(entry)
    if def and def.weapon then return nil end
    -- an item on the list that raises the same stat at least as much (never the other way round:
    -- with only the weaker one up, the stronger one still shows, so you use the best one)
    if entry.type == "buff" and entry.id and BS.Covers then
        for _, other in ipairs(char.entries) do
            if other.type == "buff" and other.id and BS:Covers(other.id, entry.id) then
                local hit = directAura(other, auras)
                if hit then return hit end
            end
        end
    end
    for name in pairs(BS:CoversOf(entry)) do
        local hit = auras.byName[name]
        if hit then return hit end
    end
end

function directAura(entry, auras)
    if entry.type == "spell" then
        for name in pairs(ownBuffNames(entry)) do
            local hit = auras.byName[name]
            if hit then return hit end
        end
        return nil
    end
    -- food: any Well Fed, and nothing else (a learned buff must not stand in for it)
    if entry.type == "food" then
        for name, info in pairs(auras.byName) do
            for _, pattern in ipairs(WELL_FED_PATTERNS) do
                if name:find(pattern) then return info end
            end
        end
        return nil
    end
    -- the item's own spell first: a learned buff only helps when the buff differs from it
    local own = ownSpellAura(entry.id, auras)
    if own then return own end
    local known = account.buffsOf[entry.id]
    if known then
        for spellId, name in pairs(known) do
            local hit = auras.byId[spellId] or (type(name) == "string" and auras.byName[name])
            if hit then return hit end
        end
    end
end

-- Pairing "an item left the bags" with "a new long buff appeared". The two events can come in
-- either order (the buff often shows before the bag count updates), so both sides wait in a
-- queue for MATCH_WINDOW seconds and are paired whenever both are present.
local unclaimedBuffs = {}    -- { info = aura, at = GetTime() }

local function belongsToAnEntry(info)
    local single = { byId = { [info.id] = info }, byName = { [info.name] = info } }
    for _, entry in ipairs(char.entries) do
        if auraFor(entry, single) then return true end
    end
    return false
end

local function pairItemsWithBuffs(auras)     -- auras: the buffs you have now
    local now = GetTime()
    for itemId, at in pairs(consumedAt) do
        if now - at > MATCH_WINDOW then consumedAt[itemId] = nil end
    end
    local i = 1
    while unclaimedBuffs[i] do
        local pending = unclaimedBuffs[i]
        local bestId, bestTime
        for itemId, at in pairs(consumedAt) do
            -- an item whose own spell is up is explained already: it has nothing to learn
            if math.abs(at - pending.at) <= MATCH_WINDOW and (not bestTime or at > bestTime)
                and not ownSpellAura(itemId, auras) then
                bestId, bestTime = itemId, at
            end
        end
        if bestId then
            account.buffsOf[bestId] = account.buffsOf[bestId] or {}
            account.buffsOf[bestId][pending.info.id] = pending.info.name
            consumedAt[bestId] = nil
            table.remove(unclaimedBuffs, i)
        elseif now - pending.at > MATCH_WINDOW then
            table.remove(unclaimedBuffs, i)
        else
            i = i + 1
        end
    end
end

local function rememberNewBuffs(previous, current)
    local now = GetTime()
    for key, info in pairs(current.keys) do
        -- only buffs you surely gave yourself: a blessing from a paladin landing right after you
        -- used a scroll must not be taken for the scroll's buff (and buffs from others often come
        -- with no source at all, so an unknown source doesn't count as yours)
        if not previous.keys[key] and info.id and info.fromMe == true and not NOT_A_RESULT[info.name]
            and not NEVER_LEARNED[info.name]
            and info.expires > 0 and info.expires - now >= MIN_BUFF_SECS
            and not belongsToAnEntry(info) then
            unclaimedBuffs[#unclaimedBuffs + 1] = { info = info, at = now }
        end
    end
    pairItemsWithBuffs(current)
end

function BS:RefreshAuras()
    local current = readAuras()
    readWeaponEnchants()
    if not current then
        snapshot.hidden = true                -- keep the old picture during combat
        return
    end
    wipe(usedInCombat)                        -- the real buffs are readable again: they decide
    wipe(castInCombat)
    if not snapshot.hidden or next(snapshot.keys) then
        rememberNewBuffs(snapshot, current)
    end
    current.hidden = false
    snapshot = current
end

-- The hand a stone or oil just went on: the icon clicked for it, else a hand not done yet.
-- (The same stone can be on the list once per hand.)
local function handOfStone(itemId, now)
    local first, free
    for i, entry in ipairs(char.entries) do
        if entry.id == itemId and (entry.type == "mh" or entry.type == "oh") then
            if clickedAt[i] and now - clickedAt[i] < CLICK_WINDOW then return entry.type end
            first = first or entry.type
            if not enchantedInCombat[entry.type] then free = free or entry.type end
        end
    end
    return free or first
end

function BS:RefreshCounts()
    local now = GetTime()
    local kindOf = {}                         -- [itemID] = "buff" | "weapon" for items that left the bags
    for _, entry in ipairs(char.entries) do   -- food is matched by Well Fed, it learns nothing
        local kind = entry.type == "buff" and "buff" or (entry.type == "mh" or entry.type == "oh") and "weapon"
        local id = entry.id
        if kind and kindOf[id] == nil then
            local n, before = Item.Count(id), lastCounts[id]
            kindOf[id] = before ~= nil and n < before and kind or false
            lastCounts[id] = n
        end
    end
    for id, kind in pairs(kindOf) do
        if kind == "buff" then
            consumedAt[id] = now
            -- In combat the buff itself can't be read, so the item leaving the bags is taken as
            -- the buff being up, for as long as it lasted last time (no timer if never seen).
            if snapshot.hidden then
                local duration = account.durationOf[id]
                usedInCombat[id] = { expires = duration and now + duration or math.huge, duration = duration }
            end
        elseif kind == "weapon" and weaponsHidden then
            local hand = handOfStone(id, now)     -- the stone is used up once it is on the weapon
            if hand then enchantedInCombat[hand] = true end
        end
    end
    pairItemsWithBuffs(snapshot)
end

-- A spell you cast while buffs are hidden: a class buff on the list counts as up until they can be
-- read again. If the game hides which spell it was too, a click on that buff's icon just before
-- stands in for it.
local function spellNameOf(spellId)
    if spellId == nil or isSecret(spellId) then return nil end
    for _, get in ipairs({ C_Spell and C_Spell.GetSpellName or false, GetSpellInfo or false }) do
        if get then
            local ok, name = pcall(get, spellId)
            if ok and type(name) == "string" and not isSecret(name) then return name end
        end
    end
end

function BS:SpellCast(spellId)
    if not snapshot.hidden and not weaponsHidden then return end
    local name = spellNameOf(spellId)
    local now = GetTime()
    for i, entry in ipairs(char.entries) do
        local def = defOf(entry)
        local match = false
        if def and name then
            for _, cast in ipairs(def.cast) do match = match or cast == name end
        elseif def then
            match = clickedAt[i] ~= nil and now - clickedAt[i] < 1
        end
        if match then
            if def.weapon then
                if weaponsHidden then enchantedInCombat[def.weapon] = true end
            elseif snapshot.hidden then
                castInCombat[def.id] = true
            end
        end
    end
end

------------------------------------------------------------------------ status of an entry
-- returns "ok" | "low" | "missing", and seconds left (or nil)
-- The warning starts at warnMinutes left, but never earlier than the last quarter of the buff,
-- so short buffs (Battle Shout, 2 min) aren't flagged as "expiring" the moment they're cast.
function BS:Status(entry)
    local expires, duration
    local def = defOf(entry)
    local hand = (entry.type == "mh" or entry.type == "oh") and entry.type or (def and def.weapon)
    if hand and weaponsHidden and enchantedInCombat[hand] then
        expires = math.huge                   -- put on in combat: up, no timer until it can be read
    elseif hand then
        expires = weaponExpiry[hand]
        if expires == nil then return "missing" end
    elseif snapshot.hidden and entry.id and usedInCombat[entry.id] then
        expires, duration = usedInCombat[entry.id].expires, usedInCombat[entry.id].duration
    elseif snapshot.hidden and def and castInCombat[def.id] then
        expires = math.huge
    else
        local aura = auraFor(entry, snapshot)
        expires = aura and (aura.expires > 0 and aura.expires or math.huge) or false
        duration = aura and aura.duration
        -- remember how long this item's own buff lasts (for the cost per hour)
        if aura and entry.id and duration and duration > 0 and (entry.type == "buff" or entry.type == "food")
            and directAura(entry, snapshot) == aura then
            account.durationOf[entry.id] = duration
        end
    end
    if not expires then return "missing" end
    local left = expires - GetTime()
    if left <= 0 then return "missing" end
    if left == math.huge then return "ok" end
    local warnAt = char.warnMinutes * 60
    if duration and duration > 0 then warnAt = math.min(warnAt, duration * 0.25) end
    if left < warnAt then return "low", left end
    return "ok", left
end

------------------------------------------------------------------------ test mode
-- For a few seconds every entry gets a sample state, in turn: missing, expiring, and missing with
-- none in your bags, so the player sees what each warning looks like with their own settings.
local testUntil = 0

local function testing() return GetTime() < testUntil end

-- what the bar shows for entry i: status, seconds left, count in bags (nil for class buffs)
function BS:DisplayState(i, entry)
    local count = self:EntryCount(entry)
    if testing() then
        local turn = i % 3
        if turn == 1 then return "missing", nil, count and math.max(count, 1) end
        if turn == 2 then return "low", 75, count and math.max(count, 1) end
        return "missing", nil, count and 0
    end
    local status, left = self:Status(entry)
    return status, left, count
end

function BS:StartTest(seconds, onDone)
    if combatLocked() then chat("wait until combat ends.") return false end
    if #char.entries == 0 then chat("add something to your list first.") return false end
    testUntil = GetTime() + seconds
    chat(("test: sample warnings for %d seconds (red = missing, orange = expiring, "
        .. "grey = none in your bags)."):format(seconds))
    self:Layout()
    self:RunCheck()                -- sample alert banner too
    C_Timer.After(seconds + 0.1, function()
        if not testing() then
            if not combatLocked() then BS:Layout() end
            if onDone then onDone() end
        end
    end)
    return true
end

function BS:IsTesting() return testing() end

local function relevant(entry)
    if entry.type == "spell" then return BS:CastName(entry) ~= nil end   -- not learned: nothing to cast
    return entry.type ~= "oh" or offHandHoldsWeapon()
end

-- indexes of the entries that should be on screen now
function BS:Wanted()
    local list = {}
    for i, entry in ipairs(char.entries) do
        if relevant(entry) then
            if not char.locked then
                list[#list + 1] = i                               -- unlocked: show everything
            else
                local status, _, count = self:DisplayState(i, entry)
                local hidden = status == "ok" or (char.notInBags == "hide" and count == 0)
                if not hidden then list[#list + 1] = i end
            end
        end
    end
    return list
end

------------------------------------------------------------------------ icon buttons
local function shortTime(secs)
    if secs >= 3600 then return math.floor(secs / 3600) .. "h" end
    if secs >= 60 then return math.floor(secs / 60) .. "m" end
    return math.floor(secs) .. "s"
end

-- The macro that uses an entry. Bar icons react to a plain click only (Shift drags the bar,
-- Ctrl edits); anyModifier = true for the key binding, which must work with any modifier.
local function useMacro(entry, anyModifier)
    local only = anyModifier and "" or "[nomod]"
    if entry.type == "spell" then
        local name = BS:CastName(entry)
        local def = defOf(entry)
        if not name then return nil end
        if def and def.weapon then return "/cast " .. only .. " " .. name end
        return "/cast [" .. (anyModifier and "" or "nomod,") .. "@player] " .. name
    end
    local lines = { "/use " .. only .. " item:" .. entry.id }
    if entry.type == "mh" then lines[2] = "/use " .. only .. " 16" end
    if entry.type == "oh" then lines[2] = "/use " .. only .. " 17" end
    return table.concat(lines, "\n")
end

local function onEnterIcon(self)
    local entry = char.entries[self.entryIndex]
    if not entry then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    BS:FillTooltip(entry)
    local status, left = BS:Status(entry)
    GameTooltip:AddLine(" ")
    if snapshot.hidden and entry.type ~= "mh" and entry.type ~= "oh" then
        GameTooltip:AddLine("In combat: showing the last known state", 1, 0.82, 0)
    end
    if status == "ok" then
        GameTooltip:AddLine("Up" .. (left and (" - " .. shortTime(left)) or ""), 0.3, 1, 0.3)
    elseif status == "low" then
        GameTooltip:AddLine("Expiring - " .. shortTime(left), 1, 0.6, 0.1)
    else
        GameTooltip:AddLine("MISSING", 1, 0.25, 0.25)
    end
    local count = BS:EntryCount(entry)
    if count then
        local low = BS:IsLowStock(entry, count)
        GameTooltip:AddDoubleLine("In bags", count .. (low and "  (low)" or ""), 0.8, 0.8, 0.8,
            1, low and 0.82 or 1, low and 0 or 1)
    end
    GameTooltip:AddDoubleLine("Type", TYPES[entry.type], 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddLine((entry.type == "spell" and "Click: cast" or "Click: use") .. " | Shift+drag: move the bar",
        0.55, 0.55, 0.55, true)
    GameTooltip:AddLine("Ctrl+right-click: remove | Ctrl+left-click: move left", 0.55, 0.55, 0.55, true)
    GameTooltip:Show()
end

local function onIconClicked(self, mouseButton, isDown)
    if isDown then return end
    if combatLocked() then
        if not IsModifierKeyDown() and self.entryIndex then clickedAt[self.entryIndex] = GetTime() end
        return
    end
    if not IsControlKeyDown() then return end
    GameTooltip:Hide()
    if mouseButton == "RightButton" then
        BS:Remove(self.entryIndex)
    else
        BS:Move(self.entryIndex, -1)
    end
end

-- One use per icon per fight. In combat the addon can't see the buff land, nor take the icon off
-- the bar, so a second click would use (and waste) another one. Only secure code may change a
-- button in combat, so this runs as a secure snippet before each click: the first plain click in
-- combat goes through and marks the icon; later clicks are dropped. Layout clears the mark.
-- (The button gets both the down and the up event; marking on the up one lets the use happen
-- whichever of the two the game acts on.)
local ONE_USE_IN_COMBAT = [[
    if self:GetAttribute("bs-used") then return false end
    if not down and PlayerInCombat() and not IsModifierKeyDown() then
        self:SetAttribute("bs-used", true)
    end
]]
local clickGuard

local function newIcon(n)
    local btn = CreateFrame("Button", "BuffSentinelIcon" .. n, frame, "SecureActionButtonTemplate")
    clickGuard = clickGuard or CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
    clickGuard:WrapScript(btn, "OnClick", ONE_USE_IN_COMBAT)
    btn:SetSize(ICON_SIZE, ICON_SIZE)
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", function()
        if IsShiftKeyDown() and not combatLocked() then
            GameTooltip:Hide()
            frame:StartMoving()
        end
    end)
    btn:SetScript("OnDragStop", function() BS:StopMovingBar() end)

    btn.border = btn:CreateTexture(nil, "BACKGROUND")
    btn.border:SetPoint("TOPLEFT", -2, 2)
    btn.border:SetPoint("BOTTOMRIGHT", 2, -2)
    btn.border:SetColorTexture(0, 0, 0, 0.85)

    btn.art = btn:CreateTexture(nil, "ARTWORK")
    btn.art:SetAllPoints()
    btn.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn.halo = btn:CreateTexture(nil, "OVERLAY")
    btn.halo:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    btn.halo:SetBlendMode("ADD")
    btn.halo:SetVertexColor(1, 0.1, 0.05)
    btn.halo:SetSize(ICON_SIZE * 1.9, ICON_SIZE * 1.9)
    btn.halo:SetPoint("CENTER")

    btn.pulse = btn.halo:CreateAnimationGroup()
    btn.pulse:SetLooping("BOUNCE")
    local anim = btn.pulse:CreateAnimation("Alpha")
    anim:SetFromAlpha(1)
    anim:SetToAlpha(0.15)
    anim:SetDuration(0.55)

    btn.stack = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    btn.stack:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.timer = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.timer:SetPoint("TOP", btn, "BOTTOM", 0, -3)

    btn:SetScript("OnEnter", onEnterIcon)
    btn:SetScript("OnLeave", GameTooltip_Hide)
    btn:SetScript("PostClick", onIconClicked)
    return btn
end

local function drawIcon(btn)
    local entry = btn:IsShown() and char.entries[btn.entryIndex]
    if not entry then return end
    local status, left, count = BS:DisplayState(btn.entryIndex, entry)

    -- Up now, but the icon can't leave the bar in combat (secure buttons can't be hidden then):
    -- hide what it shows instead. Layout takes it off the bar once combat ends.
    local gone = status == "ok" and char.locked and combatLocked()
    for _, part in ipairs({ btn.border, btn.art, btn.stack, btn.timer }) do part:SetShown(not gone) end
    if gone then
        btn.pulse:Stop()
        btn.halo:Hide()
        return
    end

    -- missing but none in your bags: no glow unless the player wants it ("Not in bags" option)
    local quiet = count == 0 and char.notInBags ~= "glow"

    btn.art:SetTexture(BS:EntryIcon(entry))
    btn.art:SetDesaturated(count == 0)
    btn.art:SetAlpha((status == "ok" or quiet) and 0.45 or 1)
    btn.stack:SetText(count and count > 0 and count or "")
    if BS:IsLowStock(entry, count) then btn.stack:SetTextColor(1, 0.82, 0) else btn.stack:SetTextColor(1, 1, 1) end
    btn.timer:SetText(left and shortTime(left) or "")
    if status == "low" then btn.timer:SetTextColor(1, 0.6, 0.1) else btn.timer:SetTextColor(1, 1, 1) end

    if status == "ok" or quiet then
        btn.pulse:Stop()
        btn.halo:Hide()
    else
        btn.halo:Show()
        if not btn.pulse:IsPlaying() then btn.pulse:Play() end
    end
end

function BS:Redraw()
    for _, btn in ipairs(pool) do drawIcon(btn) end
end

-- Place icons for the wanted entries. Never in combat.
function BS:Layout()
    if combatLocked() then return end
    self:RefreshAuras()
    local wanted = self:Wanted()
    visibleKey = table.concat(wanted, ",")

    for slot, entryIndex in ipairs(wanted) do
        local btn = pool[slot]
        if not btn then
            btn = newIcon(slot)
            pool[slot] = btn
        end
        btn.entryIndex = entryIndex
        local macro = useMacro(char.entries[entryIndex])
        btn:SetAttribute("type", macro and "macro" or nil)
        btn:SetAttribute("macrotext", macro)
        btn:SetAttribute("bs-used", nil)              -- out of combat: clickable again
        btn:ClearAllPoints()
        btn:SetPoint("LEFT", frame, "LEFT", (slot - 1) * (ICON_SIZE + SPACING), 0)
        btn:Show()
    end
    for slot = #wanted + 1, #pool do
        local btn = pool[slot]
        btn:Hide()
        btn:SetAttribute("type", nil)
        btn:SetAttribute("macrotext", nil)
        btn.entryIndex = nil
    end

    self:UpdateNextButton(wanted)

    frame:SetWidth(math.max(ICON_SIZE, #wanted * (ICON_SIZE + SPACING) - SPACING))
    frame:SetScale(char.scale)
    frame:SetShown(testing() or not self:HiddenFor())
    dragBar:SetShown(not char.locked)
    self:UpdateDropZone()
    self:Redraw()
    if self.onChange then self.onChange() end
end

------------------------------------------------------------------------ adding entries
local function heldItem()
    local what, itemId = GetCursorInfo()
    if what == "item" then return itemId end
end

-- Every change to the list goes through these, so the bar and the editor stay in sync.
-- They refuse in combat: the secure icons can't be rebuilt then.
local function refusedInCombat()
    if combatLocked() then
        chat("wait until combat ends to change the list.")
        return true
    end
    return false
end

function BS:Has(itemId)
    for _, entry in ipairs(char.entries) do
        if entry.id == itemId then return true end
    end
    return false
end

-- kind: optional (guessed from the item); quiet: no chat line (bulk adds)
-- The same item may be on the list twice only as two different types (e.g. a stone for the
-- main hand and the same stone for the off hand).
function BS:Add(itemId, kind, quiet)
    if refusedInCombat() then return false end
    kind = kind or Item.GuessType(itemId)
    for _, entry in ipairs(char.entries) do
        if entry.id == itemId and (entry.type == kind or not (kind == "mh" or kind == "oh")) then
            if not quiet then chat(Item.Name(itemId) .. " is already on the list.") end
            return false
        end
    end
    table.insert(char.entries, { id = itemId, type = kind })
    lastCounts[itemId] = Item.Count(itemId)
    if not quiet then
        chat(("added %s [%s]. Wrong type? Change it in the editor (/bsent)."):format(Item.Name(itemId), TYPES[kind]))
    end
    self:Layout()
    return true
end

function BS:Remove(i)
    local entry = char.entries[i]
    if not entry or refusedInCombat() then return end
    table.remove(char.entries, i)
    chat("removed: " .. self:EntryName(entry))
    self:Layout()
end

function BS:AddClassBuff(def)
    if refusedInCombat() or self:TrackedIndex(def) then return end
    table.insert(char.entries, { type = "spell", spell = def.id })
    self:Layout()
end

function BS:RemoveClassBuff(def)
    local i = self:TrackedIndex(def)
    if i then self:Remove(i) end
end

-- which spell a click casts, for class buffs with several options (blessings, aspects...)
function BS:SetPreferredCast(i, name)
    local entry = char.entries[i]
    if not entry or entry.type ~= "spell" or refusedInCombat() then return end
    entry.prefer = name
    self:Layout()
end

function BS:Move(i, delta)
    self:Swap(i, i + delta)
end

-- swap two entries (the editor groups entries by kind, so "up" may jump over other kinds)
function BS:Swap(i, j)
    local entries = char.entries
    if i == j or not entries[i] or not entries[j] or refusedInCombat() then return end
    entries[i], entries[j] = entries[j], entries[i]
    self:Layout()
end

function BS:SetType(i, kind)
    local entry = char.entries[i]
    if not entry or not TYPES[kind] or refusedInCombat() then return end
    if entry.type == "spell" or kind == "spell" then return end   -- class buffs keep their type
    entry.type = kind
    self:Layout()
end

-- swap the item of entry i for another (an upgrade), keeping its place, type and stock settings
function BS:ReplaceItem(i, newId)
    local entry = char.entries[i]
    if not entry or not entry.id or refusedInCombat() then return false end
    for _, e in ipairs(char.entries) do
        if e ~= entry and e.id == newId and e.type == entry.type then
            chat(Item.Name(newId) .. " is already on the list.")
            return false
        end
    end
    local old = entry.id
    entry.id = newId
    lastCounts[newId] = Item.Count(newId)
    chat(("replaced %s with %s."):format(Item.Name(old), Item.Name(newId)))
    self:Layout()
    return true
end

function BS:Clear()
    if refusedInCombat() then return end
    wipe(char.entries)
    self:Layout()
end

-- locked / warnMinutes / scale
function BS:SetOption(key, value)
    if refusedInCombat() then return end
    char[key] = value
    self:Layout()
end

------------------------------------------------------------------------ hiding the bar
-- "I know, not now": hide the bar for a while (char.hideMinutes unless told otherwise). It comes
-- back by itself when the time is up, with /bsent show, from the minimap button, or when you press
-- the "Use next missing buff" key. While hidden, the automatic alert panel stays quiet too.
-- The bar holds secure buttons, so it is only shown or hidden out of combat: Layout does it, and
-- runs again when combat ends.

-- seconds until a hidden bar comes back; nil when the bar is shown
function BS:HiddenFor()
    local untilAt = char.hiddenUntil
    if not untilAt then return nil end
    local left = untilAt - time()
    if left <= 0 then return nil end
    return left
end

local function hiddenChanged()
    BS:Layout()                                   -- skipped in combat; PLAYER_REGEN_ENABLED redoes it
    if combatLocked() then
        chat("the bar will update when combat ends.")
        if BS.onChange then BS.onChange() end
    end
    if BS.UpdateMinimapButton then BS:UpdateMinimapButton() end
end

function BS:HideBar(minutes)
    minutes = tonumber(minutes) or char.hideMinutes
    if minutes <= 0 then return self:ShowBar() end
    char.hiddenUntil = time() + math.floor(minutes * 60 + 0.5)
    hiddenChanged()
end

function BS:ShowBar()
    if not char.hiddenUntil then return end
    char.hiddenUntil = nil
    hiddenChanged()
end

function BS:ToggleHidden()
    if self:HiddenFor() then self:ShowBar() else self:HideBar() end
end

-- "12 min" / "45 sec": how long a hidden bar stays hidden
function BS:HiddenText()
    local left = self:HiddenFor()
    if not left then return nil end
    if left >= 60 then return math.ceil(left / 60) .. " min" end
    return left .. " sec"
end

-- The "+" sits on the bar, which holds secure buttons, so the game forbids showing or hiding it
-- in combat ("Interface action failed because of an AddOn"). Items can't be added in combat anyway.
function BS:UpdateDropZone()
    if not dropZone or combatLocked() then return end
    dropZone:SetShown(heldItem() ~= nil or not char.locked)
end

------------------------------------------------------------------------ frames
function BS:StopMovingBar()
    frame:StopMovingOrSizing()
    local point, _, relativePoint, x, y = frame:GetPoint()
    char.anchor = { point, relativePoint, x, y }
end

function BS:CreateFrames()
    frame = CreateFrame("Frame", "BuffSentinelFrame", UIParent)
    frame:SetSize(ICON_SIZE, ICON_SIZE)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    local a = char.anchor
    frame:SetPoint(a[1], UIParent, a[2], a[3], a[4])

    dragBar = CreateFrame("Frame", nil, frame)
    dragBar:SetHeight(14)
    dragBar:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 5)
    dragBar:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 5)
    local fill = dragBar:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.15, 0.55, 0.3, 0.75)
    local label = dragBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    label:SetText("BuffSentinel - drag | right-click: edit")
    dragBar:EnableMouse(true)
    dragBar:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" and BS.ToggleEditor then BS:ToggleEditor() end
    end)
    dragBar:RegisterForDrag("LeftButton")
    dragBar:SetScript("OnDragStart", function() if not combatLocked() then frame:StartMoving() end end)
    dragBar:SetScript("OnDragStop", function()
        BS:StopMovingBar()
    end)

    dropZone = CreateFrame("Button", nil, frame)
    dropZone:SetSize(ICON_SIZE, ICON_SIZE)
    dropZone:SetPoint("LEFT", frame, "RIGHT", SPACING, 0)
    local dzBg = dropZone:CreateTexture(nil, "BACKGROUND")
    dzBg:SetAllPoints()
    dzBg:SetColorTexture(0.05, 0.25, 0.12, 0.8)
    local dzText = dropZone:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    dzText:SetPoint("CENTER")
    dzText:SetText("+")
    local function accept()
        local itemId = heldItem()
        if itemId then
            ClearCursor()
            BS:Add(itemId)
        end
    end
    dropZone:SetScript("OnReceiveDrag", accept)
    dropZone:SetScript("OnClick", accept)
    dropZone:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Drop a consumable here to watch its buff")
        GameTooltip:Show()
    end)
    dropZone:SetScript("OnLeave", GameTooltip_Hide)
    dropZone:Hide()
end

------------------------------------------------------------------------ key binding: next missing
-- An invisible secure button that the "Use next missing buff" key clicks. Before combat its
-- macro is set to the first missing entry you can actually fix (have the item / know the spell),
-- so pressing the key repeatedly rebuffs you one entry at a time.
-- In combat the addon can't change it, so it is given the whole list beforehand (bs-macro-1, -2...)
-- and secure code moves to the next one after each press, skipping entries whose icon was clicked
-- already, and marks the icon so a click on it can't use a second one.
BINDING_HEADER_BUFFSENTINEL = "BuffSentinel"
_G["BINDING_NAME_CLICK BuffSentinelNextButton:LeftButton"] = "Use next missing buff"

local NEXT_BEFORE = [[
    if not PlayerInCombat() then return end
    local step = self:GetAttribute("bs-step") or 1
    local icon = self:GetFrameRef("bs-icon-" .. step)
    while icon and icon:GetAttribute("bs-used") do
        step = step + 1
        icon = self:GetFrameRef("bs-icon-" .. step)
    end
    if step ~= (self:GetAttribute("bs-step") or 1) then
        self:SetAttribute("bs-step", step)
        self:SetAttribute("macrotext", self:GetAttribute("bs-macro-" .. step))
    end
    if not self:GetAttribute("macrotext") then return false end
    if not down then return nil, "used" end
]]
local NEXT_AFTER = [[
    local step = self:GetAttribute("bs-step") or 1
    local icon = self:GetFrameRef("bs-icon-" .. step)
    if icon then icon:SetAttribute("bs-used", true) end
    self:SetAttribute("bs-step", step + 1)
    self:SetAttribute("macrotext", self:GetAttribute("bs-macro-" .. (step + 1)))
]]
local nextButton
local nextSteps = 0

function BS:UpdateNextButton(wanted)
    if not nextButton then
        nextButton = CreateFrame("Button", "BuffSentinelNextButton", UIParent, "SecureActionButtonTemplate")
        nextButton:SetSize(1, 1)
        nextButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
        nextButton:SetAlpha(0)
        nextButton:EnableMouse(false)
        nextButton:RegisterForClicks("AnyUp", "AnyDown")
        -- pressing the key means "I want my buffs now": a hidden bar comes back
        nextButton:HookScript("OnClick", function() BS:ShowBar() end)
        clickGuard = clickGuard or CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
        clickGuard:WrapScript(nextButton, "OnClick", NEXT_BEFORE, NEXT_AFTER)
    end
    local steps = {}                                        -- { macro, icon }
    for slot, i in ipairs(testing() and {} or wanted) do    -- never use real items for test samples
        local entry = char.entries[i]
        local status, _, count = self:DisplayState(i, entry)
        local macro = status ~= "ok" and count ~= 0 and useMacro(entry, true)
        if macro then steps[#steps + 1] = { macro = macro, icon = pool[slot] } end
    end
    for n = 1, math.max(#steps, nextSteps) do
        local step = steps[n]
        nextButton:SetAttribute("bs-macro-" .. n, step and step.macro or nil)
        if step and step.icon and SecureHandlerSetFrameRef then
            SecureHandlerSetFrameRef(nextButton, "bs-icon-" .. n, step.icon)
        else
            nextButton:SetAttribute("frameref-bs-icon-" .. n, nil)
        end
    end
    nextSteps = #steps
    nextButton:SetAttribute("bs-step", 1)
    nextButton:SetAttribute("type", steps[1] and "macro" or nil)
    nextButton:SetAttribute("macrotext", steps[1] and steps[1].macro or nil)
end

------------------------------------------------------------------------ minimap button
-- Left-click: hide the bar for the usual time, or show it again. Right-click: open the editor.
-- Drag: slide it around the minimap edge (the spot is saved per character).
-- Greyed out while the bar is hidden.
local minimapButton

local function minimapTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("BuffSentinel")
    local hidden = BS:HiddenText()
    if hidden then
        GameTooltip:AddLine("Bar hidden: back in " .. hidden, 1, 0.6, 0.1)
        GameTooltip:AddLine("Left-click: show the bar now", 1, 1, 1)
    else
        GameTooltip:AddLine(("Left-click: hide the bar for %s min"):format(char.hideMinutes), 1, 1, 1)
    end
    GameTooltip:AddLine("Right-click: open the editor", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function placeMinimapButton()
    local angle = math.rad(char.minimapAngle)
    local radius = Minimap:GetWidth() / 2 + 6
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function followCursor()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    char.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
    placeMinimapButton()
end

local function createMinimapButton()
    local b = CreateFrame("Button", "BuffSentinelMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(22, 22)
    bg:SetPoint("CENTER")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture("Interface\\AddOns\\BuffSentinel\\logo")
    b.icon:SetSize(20, 20)
    b.icon:SetPoint("CENTER")
    local ring = b:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53)
    ring:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            if BS.ToggleEditor then BS:ToggleEditor() end
        else
            BS:ToggleHidden()
        end
        if GameTooltip:IsOwned(self) then minimapTooltip(self) end
    end)
    b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", followCursor) end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", minimapTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

function BS:UpdateMinimapButton()
    if not char.minimap or not Minimap then
        if minimapButton then minimapButton:Hide() end
        return
    end
    minimapButton = minimapButton or createMinimapButton()
    placeMinimapButton()
    minimapButton.icon:SetDesaturated(self:HiddenFor() ~= nil)
    minimapButton:Show()
end

function BS:SetMinimapButton(on)
    char.minimap = on and true or false
    self:UpdateMinimapButton()
    if self.onChange then self.onChange() end
end

------------------------------------------------------------------------ alert banner
-- A short message above the bar at "before the fight" moments (ready check, entering a dungeon
-- or raid, after resurrecting there). It fades out by itself (or X to close it now), and can be
-- dragged anywhere at any time; the spot is saved per character.
-- Layout: a dark panel, one entry per line with its icon, in two sections ("Missing buffs",
-- "Low stock"). Outlined text so it reads over any background.
local ALERT_SECS = 10
local ALERT_ROW = 22
local ALERT_PAD = 10
local ALERT_MAX_ROWS = 8         -- per section; the rest becomes "+ N more"
local alert

local function outlined(fs, size)
    local font = GameFontNormal:GetFont()
    fs:SetFont(font, size, "OUTLINE")
    fs:SetShadowOffset(1, -1)
    return fs
end

-- where the panel goes: where the player dragged it, or just above the bar
-- Never anchored to the bar itself: a frame anchored to one holding secure buttons can't be
-- hidden in combat, and the panel may fade out after a fight has started. So "above the bar"
-- is turned into a fixed spot on the screen each time the panel is shown.
local function placeAlert()
    alert:ClearAllPoints()
    local a = char.alertAnchor
    if a then
        alert:SetPoint(a[1], UIParent, a[2], a[3], a[4])
        return
    end
    local x, top = frame:GetCenter(), frame:GetTop()
    if not (x and top) then
        alert:SetPoint("CENTER", UIParent, "CENTER", 0, 240)
        return
    end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    alert:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x * ratio, top * ratio + 26)
end

local function createAlert()
    alert = CreateFrame("Frame", nil, UIParent)
    alert:SetFrameStrata("HIGH")
    alert:SetClampedToScreen(true)

    -- drag to move (saved); hovering pauses the fade-out; right-click puts it back above the bar
    alert:SetMovable(true)
    alert:EnableMouse(true)
    alert:RegisterForDrag("LeftButton")
    alert:SetScript("OnDragStart", function(self) self:StartMoving() end)
    alert:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        char.alertAnchor = { point, relativePoint, x, y }
    end)
    alert:SetScript("OnEnter", function(self)
        self.fade:Stop()
        self:SetAlpha(1)
    end)
    alert:SetScript("OnLeave", function(self)
        if self:IsShown() then self.fade:Play() end
    end)
    alert:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" then
            char.alertAnchor = nil
            placeAlert()
        end
    end)

    local bg = alert:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.75)
    local edge = alert:CreateTexture(nil, "BORDER")         -- thin coloured strip on the left
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    alert.edge = edge

    -- X to close it early
    local close = CreateFrame("Button", nil, alert, "UIPanelCloseButton")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", alert, "TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function()
        alert.fade:Stop()
        alert:Hide()
    end)

    alert.rows = {}
    alert.fade = alert:CreateAnimationGroup()
    local out = alert.fade:CreateAnimation("Alpha")
    out:SetFromAlpha(1)
    out:SetToAlpha(0)
    out:SetStartDelay(ALERT_SECS - 1.5)
    out:SetDuration(1.5)
    alert.fade:SetScript("OnFinished", function() alert:Hide() end)
    alert:Hide()
end

-- one line of the panel: optional icon, left text, right text
local function alertRow(n)
    local row = alert.rows[n]
    if not row then
        row = {}
        row.icon = alert:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ALERT_ROW - 4, ALERT_ROW - 4)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.left = outlined(alert:CreateFontString(nil, "OVERLAY"), 14)
        row.left:SetJustifyH("LEFT")
        row.right = outlined(alert:CreateFontString(nil, "OVERLAY"), 13)
        row.right:SetJustifyH("RIGHT")
        alert.rows[n] = row
    end
    return row
end

-- missing / low: lists of { icon = texture, name = text, note = text, noteColor = "|cff..." }
-- noChat: only the panel, no chat lines (when the player asked for it with /bsent check)
function BS:ShowAlert(missing, low, noChat)
    if not alert then createAlert() end
    placeAlert()
    for _, row in ipairs(alert.rows) do row.icon:Hide() row.left:Hide() row.right:Hide() end

    local lines = {}            -- { header = text } or an item
    local function section(title, color, items)
        if #items == 0 then return end
        lines[#lines + 1] = { header = color .. title .. "|r" }
        for n, item in ipairs(items) do
            if n > ALERT_MAX_ROWS then
                lines[#lines + 1] = { name = ("|cff999999+ %d more|r"):format(#items - ALERT_MAX_ROWS) }
                break
            end
            lines[#lines + 1] = item
        end
    end
    if #missing == 0 and #low == 0 then
        lines[1] = { header = "|cff60ff60All buffs up|r" }
    end
    section("Missing buffs", "|cffff5050", missing)
    section("Low stock", "|cffffd200", low)

    -- place the rows and measure the widest one
    local width = 0
    for n, line in ipairs(lines) do
        local row = alertRow(n)
        local y = -ALERT_PAD - (n - 1) * ALERT_ROW
        row.left:ClearAllPoints()
        if line.header then
            row.left:SetPoint("TOPLEFT", alert, "TOPLEFT", ALERT_PAD, y - 3)
            row.left:SetText(line.header)
            row.left:Show()
            width = math.max(width, row.left:GetStringWidth() + (n == 1 and 26 or 0))   -- room for the X
        else
            local indent = ALERT_PAD + 8
            if line.icon then
                row.icon:SetPoint("TOPLEFT", alert, "TOPLEFT", indent, y - 2)
                row.icon:SetTexture(line.icon)
                row.icon:Show()
                indent = indent + ALERT_ROW + 2
            end
            row.left:SetPoint("TOPLEFT", alert, "TOPLEFT", indent, y - 4)
            row.left:SetText("|cffffffff" .. line.name .. "|r")
            row.left:Show()
            local used = indent - ALERT_PAD + row.left:GetStringWidth()
            if line.note then
                row.right:ClearAllPoints()
                row.right:SetPoint("TOPRIGHT", alert, "TOPRIGHT", -ALERT_PAD, y - 5)
                row.right:SetText((line.noteColor or "|cffaaaaaa") .. line.note .. "|r")
                row.right:Show()
                used = used + 24 + row.right:GetStringWidth()
            end
            width = math.max(width, used)
        end
    end
    alert:SetSize(math.max(200, width + ALERT_PAD * 2), ALERT_PAD * 2 + #lines * ALERT_ROW)
    if #missing > 0 then alert.edge:SetColorTexture(1, 0.31, 0.31)
    elseif #low > 0 then alert.edge:SetColorTexture(1, 0.82, 0)
    else alert.edge:SetColorTexture(0.38, 1, 0.38) end

    -- same information in chat, one line per section
    local function names(items)
        local list = {}
        for _, item in ipairs(items) do list[#list + 1] = item.name .. (item.note and (" (" .. item.note .. ")") or "") end
        return table.concat(list, ", ")
    end
    if not noChat then
        if #missing > 0 then chat("|cffff5050Missing:|r " .. names(missing)) end
        if #low > 0 then chat("|cffffd200Low stock:|r " .. names(low)) end
    end

    alert.fade:Stop()
    alert:SetAlpha(1)
    alert:Show()
    alert.fade:Play()
end

-- build and show the panel from the real state (or the test samples while testing)
function BS:RunCheck(noChat)
    if #char.entries == 0 or combatLocked() then return end
    self:RefreshAuras()
    if snapshot.hidden then return end
    local missing, low = {}, {}
    for i, entry in ipairs(char.entries) do
        if relevant(entry) then
            local status, left, count = self:DisplayState(i, entry)
            local item = { icon = self:EntryIcon(entry), name = self:EntryName(entry) }
            if status == "missing" then
                if count == 0 then item.note, item.noteColor = "none in bags", "|cff999999" end
                missing[#missing + 1] = item
            elseif status == "low" then
                item.note, item.noteColor = shortTime(left) .. " left", "|cffffa020"
                missing[#missing + 1] = item
            end
            if self:IsLowStock(entry, count) then
                low[#low + 1] = { icon = item.icon, name = item.name,
                                  note = count == 0 and "none" or (count .. " left"), noteColor = "|cffffd200" }
            end
        end
    end
    self:ShowAlert(missing, low, noChat)
end

------------------------------------------------------------------------ slash commands
local commands = {}

function commands.missing()
    BS:RefreshAuras()
    local count = 0
    for _, entry in ipairs(char.entries) do
        if relevant(entry) then
            local status, left = BS:Status(entry)
            if status ~= "ok" then
                count = count + 1
                local what = status == "low" and ("expiring in " .. shortTime(left)) or "missing"
                local inBags = BS:EntryCount(entry)
                chat(("|cffff6060%s|r - %s%s"):format(BS:EntryName(entry), what,
                    inBags and (" (in bags: " .. inBags .. ")") or ""))
            end
        end
    end
    if count == 0 then
        chat(#char.entries == 0 and "your list is empty." or "all buffs are up!")
    end
end

function commands.list()
    if #char.entries == 0 then chat("your list is empty.") return end
    BS:RefreshAuras()
    for i, entry in ipairs(char.entries) do
        local status = BS:Status(entry)
        local mark = status == "ok" and "|cff60ff60up|r" or (status == "low" and "|cffffa020expiring|r"
            or "|cffff6060missing|r")
        local count = BS:EntryCount(entry)
        chat(("%d. %s [%s]%s - %s"):format(i, BS:EntryName(entry), TYPES[entry.type],
            count and (" x" .. count) or "", mark))
    end
end

local function setLocked(value)
    if combatLocked() then chat("wait until combat ends.") return end
    BS:SetOption("locked", value)
    chat(value and "locked: only missing buffs are shown." or "unlocked: every item is shown; drag the green strip.")
end
function commands.lock() setLocked(true) end
function commands.unlock() setLocked(false) end

function commands.remove(arg)
    local i = tonumber(arg)
    if not (i and char.entries[i]) then chat("usage: /bsent remove <number>  (see /bsent list)") return end
    BS:Remove(i)
end

function commands.type(arg)
    local i, word = arg:match("^(%d+)%s+(%S+)$")
    i = tonumber(i)
    local kind = word and TYPE_ALIASES[word:lower()]
    if not (i and char.entries[i]) or not kind then chat("usage: /bsent type <number> buff|food|weapon|weapon2") return end
    BS:SetType(i, kind)
end

function commands.warn(arg)
    local minutes = tonumber(arg)
    if not minutes or minutes < 0 then chat("usage: /bsent warn <minutes>") return end
    BS:SetOption("warnMinutes", minutes)
end

function commands.scale(arg)
    local s = tonumber(arg)
    if not s or s < 0.5 or s > 2 then chat("usage: /bsent scale <0.5 to 2>") return end
    BS:SetOption("scale", s)
end

function commands.notinbags(arg)
    local mode = arg:lower()
    if mode ~= "glow" and mode ~= "dim" and mode ~= "hide" then
        chat("usage: /bsent notinbags glow|dim|hide  (now: " .. char.notInBags .. ")")
        return
    end
    BS:SetOption("notInBags", mode)
end

function commands.test()
    BS:StartTest(10)
end

function commands.hide(arg)
    local minutes = char.hideMinutes
    if arg ~= "" then minutes = tonumber(arg) end
    if not minutes or minutes <= 0 or minutes > 1440 then
        chat("usage: /bsent hide [minutes]  (default " .. char.hideMinutes .. ")")
        return
    end
    BS:HideBar(minutes)
    chat(("bar hidden for %s. /bsent show (or your \"Use next missing buff\" key) brings it back.")
        :format(BS:HiddenText() or (minutes .. " min")))
end

function commands.show()
    if not BS:HiddenFor() then chat("the bar is not hidden.") return end
    BS:ShowBar()
    chat("bar shown.")
end

function commands.minimap()
    BS:SetMinimapButton(not char.minimap)
    chat(char.minimap and "minimap button shown." or "minimap button hidden. /bsent minimap brings it back.")
end

function commands.check()
    BS:RunCheck(true)          -- the player is looking at the panel already; no chat lines
end

function commands.clear()
    BS:Clear()
end

-- What's new: the News page of the editor shows these. Its menu item gets a small dot until the
-- page has been opened once for this version. Update NEWS with each release that has news.
local NEWS = {
    version = "0.11.1",
    changes = {
        "Clean up: items that can't be mailed (soulbound, conjured) now have a group of their own.",
        "New Clean up page (0.11.0): consumables in your bags that are weaker than an item on your list, or not on it.",
        "Sell checked: sells them to an open vendor, 12 stacks a click, so everything fits in the buyback tab.",
        "Mail to bank: attaches them to a mail for your bank character. You check it and press Send.",
    },
    thanks = "To the first 17 people who downloaded BuffSentinel: thank you! It is a small project made in "
        .. "spare time, and every download, comment and bug report helps it get better.",
    links = {
        { title = "CurseForge", note = "Comments, ideas and kind words.",
          url = "https://www.curseforge.com/wow/addons/buffsentinel" },
        { title = "GitHub", note = "Bug reports and feature requests.",
          url = "https://github.com/FelipeLorenzoni/BuffSentinel/issues" },
    },
}

function BS:News() return NEWS end
function BS:NewsUnseen() return account.newsSeen ~= NEWS.version end
function BS:MarkNewsSeen() account.newsSeen = NEWS.version end

function commands.news()
    if BS.ShowNews then BS:ShowNews() end
end

function commands.help()
    chat(#char.entries .. " items watched. Commands:")
    chat("  /bsent - open the editor (list, bags and options)")
    chat("  pick up an item from your bags and drop it on the |cff60ff60+|r next to the bar to add it")
    chat("  /bsent missing - print what is missing")
    chat("  /bsent list - every watched item, numbered")
    chat("  /bsent unlock | lock - move the bar and show every item")
    chat("  /bsent remove <n>  |  /bsent type <n> buff|food|weapon|weapon2")
    chat("  /bsent warn <min> - show a buff again before it runs out, 0.5 = 30s (now: " .. char.warnMinutes .. " min)")
    chat("  /bsent notinbags glow|dim|hide - missing items you don't carry (now: " .. char.notInBags .. ")")
    chat("  /bsent hide [min] - hide the bar for a while (default " .. char.hideMinutes .. " min)  |  /bsent show")
    chat("  /bsent minimap - show or hide the minimap button")
    chat("  /bsent test - show sample warnings for 10 seconds  |  /bsent check - show the alert now")
    chat("  Key Bindings > BuffSentinel > \"Use next missing buff\": one key to rebuff yourself")
    chat("  /bsent scale <0.5-2>  |  /bsent clear  |  /bsent news - what's new (in the editor)")
end

SLASH_BUFFSENTINEL1 = "/bsent"
SLASH_BUFFSENTINEL2 = "/buffsentinel"
SlashCmdList.BUFFSENTINEL = function(input)
    local word, arg = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = (word or ""):lower()
    if word == "" and BS.ToggleEditor then BS:ToggleEditor() return end
    local handler = commands[word] or commands.help
    handler(arg or "")
end

------------------------------------------------------------------------ events
local events = CreateFrame("Frame")
local handlers = {}
local sinceTick = 0

function handlers.ADDON_LOADED(name)
    if name == ADDON_NAME then BS:LoadSaved() end
end

function handlers.PLAYER_LOGIN()
    BS:CreateFrames()
    BS:RefreshCounts()
    BS:Layout()
    BS:UpdateMinimapButton()
    if #char.entries == 0 then
        chat("your list is empty: type /bsent to pick consumables from your bags and class buffs.")
    end
end

function handlers.UNIT_AURA(unit)
    if unit ~= "player" or not frame then return end
    BS:RefreshAuras()
    BS:Redraw()
end
handlers.UNIT_INVENTORY_CHANGED = handlers.UNIT_AURA

function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellId)
    if unit ~= "player" or not frame then return end
    BS:SpellCast(spellId)
    BS:Redraw()
end

function handlers.BAG_UPDATE_DELAYED()
    if not frame then return end
    BS:RefreshCounts()
    BS:Layout()
    if BS.onBags then BS.onBags() end
end

function handlers.CURSOR_CHANGED()
    BS:UpdateDropZone()
end

local function relayout() if frame then BS:Layout() end end
handlers.PLAYER_REGEN_ENABLED     = relayout

-- alert moments (each can be switched off in the editor)
local lastAlertAt = -100
local function alertSoon(moment, delay)
    if not char.alertOn[moment] then return end
    C_Timer.After(delay or 0, function()
        if BS:HiddenFor() then return end                   -- the player asked for quiet
        if GetTime() - lastAlertAt < 5 then return end     -- two triggers at once: one banner
        lastAlertAt = GetTime()
        BS:RunCheck()
    end)
end

local function inDungeonOrRaid()
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid")
end

function handlers.READY_CHECK()
    alertSoon("readycheck")
end

function handlers.PLAYER_ENTERING_WORLD()
    relayout()
    if inDungeonOrRaid() then alertSoon("instance", 4) end   -- give buffs a moment to load
end

local diedHere = false
function handlers.PLAYER_DEAD()
    diedHere = true
end

-- PLAYER_ALIVE also fires when you release (still a ghost), so wait until you're really alive
local function backToLife()
    if diedHere and not UnitIsDeadOrGhost("player") then
        diedHere = false
        if inDungeonOrRaid() then alertSoon("resurrect", 2) end
    end
end
handlers.PLAYER_ALIVE   = backToLife
handlers.PLAYER_UNGHOST = backToLife
handlers.PLAYER_EQUIPMENT_CHANGED = relayout
handlers.SPELLS_CHANGED           = relayout     -- new spell or rank learned

-- Item names and icons arrive from the server a moment after they're first asked for
-- (ITEM_DATA_LOAD_RESULT for C_Item requests, GET_ITEM_INFO_RECEIVED for older ones). Many can
-- arrive at once, so one refresh is done shortly after the last of a burst.
local itemDataPending = false
local function itemDataArrived()
    if itemDataPending then return end
    itemDataPending = true
    C_Timer.After(0.3, function()
        itemDataPending = false
        relayout()
    end)
end
handlers.GET_ITEM_INFO_RECEIVED = itemDataArrived
handlers.ITEM_DATA_LOAD_RESULT  = itemDataArrived

events:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)

events:SetScript("OnUpdate", function(_, elapsed)
    sinceTick = sinceTick + elapsed
    if sinceTick < TICK or not frame then return end
    sinceTick = 0
    -- Combat is over but the buffs were still hidden when it ended (the game can lag behind), and
    -- no UNIT_AURA may come for a long time: keep trying, or a buff that ended in combat stays "up".
    if snapshot.hidden and not combatLocked() then BS:RefreshAuras() end
    if char.hiddenUntil and not BS:HiddenFor() and not combatLocked() then
        char.hiddenUntil = nil                              -- hide time is up: the bar comes back
        BS:Layout()
        BS:UpdateMinimapButton()
    elseif not combatLocked() and table.concat(BS:Wanted(), ",") ~= visibleKey then
        BS:Layout()
    else
        BS:Redraw()
    end
end)

for event in pairs(handlers) do
    if event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        events:RegisterUnitEvent(event, "player")
    else
        pcall(events.RegisterEvent, events, event)   -- an event this client lacks is skipped
    end
end
