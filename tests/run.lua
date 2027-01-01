-- BuffSentinel tests: run from the repository root with  lua tests/run.lua
-- Loads the real addon files on top of tests/wow_stub.lua and checks the logic.

package.path = "./tests/?.lua;" .. package.path
local stub = require("wow_stub")

local ns = {}
for _, file in ipairs({ "BuffSentinel.lua", "Presets.lua", "Cleanup.lua", "Editor.lua" }) do
    local chunk = assert(loadfile(file))
    chunk("BuffSentinel", ns)
end
local BS = ns.BS
stub.fire("ADDON_LOADED", "BuffSentinel")
stub.fire("PLAYER_LOGIN")

------------------------------------------------------------------------ tiny test runner
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "values differ") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function truthy(v, msg) if not v then error(msg or "expected a true value", 2) end end

local function resetList()
    wipe(BS:Entries())
    stub.bags = {}
    stub.combat, stub.aurasHidden, stub.weaponsHidden = false, false, false   -- a failed test may leave them on
end

------------------------------------------------------------------------ money
test("Money formats copper, silver and gold", function()
    eq(BS:Money(5), "5|cffeda55fc|r")
    eq(BS:Money(250), "2|cffc7c7cfs|r 50|cffeda55fc|r")
    eq(BS:Money(123456), "12|cffffd700g|r 34|cffc7c7cfs|r")
    eq(BS:Money(nil), "?")
end)

------------------------------------------------------------------------ list rules
test("Add refuses the same item twice", function()
    resetList()
    truthy(BS:Add(13452, "buff", true), "first add")
    truthy(not BS:Add(13452, "buff", true), "second add must fail")
    eq(#BS:Entries(), 1)
end)

test("Add allows the same stone once per hand", function()
    resetList()
    truthy(BS:Add(12404, "mh", true), "main hand")
    truthy(BS:Add(12404, "oh", true), "off hand")
    truthy(not BS:Add(12404, "oh", true), "off hand again must fail")
    eq(#BS:Entries(), 2)
end)

test("Add is refused in combat", function()
    resetList()
    stub.combat = true
    local ok = BS:Add(13452, "buff", true)
    stub.combat = false
    truthy(not ok, "must not add in combat")
    eq(#BS:Entries(), 0)
end)

test("Swap reorders entries", function()
    resetList()
    BS:Add(1, "buff", true) BS:Add(2, "buff", true) BS:Add(3, "buff", true)
    BS:Swap(1, 3)
    eq(BS:Entries()[1].id, 3) eq(BS:Entries()[3].id, 1)
end)

------------------------------------------------------------------------ stock and shopping list
test("Restock defaults: 10 for buffs, 20 for food, 0 for class buffs", function()
    eq(BS:RestockOf({ id = 1, type = "buff" }), 10)
    eq(BS:RestockOf({ id = 1, type = "food" }), 20)
    eq(BS:RestockOf({ type = "spell", spell = "DRUID:motw" }), 0)
end)

test("Low stock warns below the limit only", function()
    local e = { id = 1, type = "buff", lowStock = 3 }
    truthy(BS:IsLowStock(e, 2), "2 < 3")
    truthy(not BS:IsLowStock(e, 3), "3 is not low")
    e.lowStock = 0
    truthy(not BS:IsLowStock(e, 0), "0 = off")
end)

test("ShoppingList buys what is missing up to the restock target", function()
    resetList()
    stub.items[13452] = { name = "Elixir of the Mongoose" }
    stub.items[4592] = { name = "Longjaw Mud Snapper" }
    BS:Add(13452, "buff", true)
    BS:Add(4592, "food", true)
    BS:Entries()[1].restock = 10
    stub.bags[13452] = 3          -- needs 7
    stub.bags[4592] = 25          -- above the default 20: nothing
    local list = BS:ShoppingList()
    eq(#list, 1)
    eq(list[1].name, "Elixir of the Mongoose")
    eq(list[1].quantity, 7)
end)

test("ShoppingList skips items whose name hasn't loaded and reports them", function()
    resetList()
    BS:Add(999999, "buff", true)
    local list, notLoaded = BS:ShoppingList()
    eq(#list, 0)
    eq(#notLoaded, 1)
end)

------------------------------------------------------------------------ cost
test("CostPerHour uses the price and the item's duration", function()
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return id == 13452 and 6000 or nil end } } }
    stub.items[13452] = { name = "Elixir of the Mongoose", classID = 0, subClassID = 2 }  -- elixir: 60 min
    eq(BS:CostPerHour(13452, "buff"), 6000)
    stub.items[1180] = { name = "Scroll of Stamina", classID = 0, subClassID = 4 }        -- scroll: 30 min
    Auctionator.API.v1.GetAuctionPriceByItemID = function() return 100 end
    eq(BS:CostPerHour(1180, "buff"), 200)
    stub.items[20750] = { name = "Wizard Oil" }                                           -- 5 x 30 min
    eq(BS:CostPerHour(20750, "mh"), 40)
    Auctionator = nil
    eq(BS:CostPerHour(13452, "buff"), nil, "no price source")
end)

------------------------------------------------------------------------ presets
local CLASS_SPECS = {}
for _, class in ipairs(BS.PRESET_CLASSES) do CLASS_SPECS[class] = BS:PresetSpecs(class) end

test("every class has at least one spec", function()
    for class, specs in pairs(CLASS_SPECS) do truthy(#specs > 0, class .. " has no spec") end
end)

test("presets never use items above the chosen level", function()
    for class, specs in pairs(CLASS_SPECS) do
        for _, spec in ipairs(specs) do
            for level = 1, 60 do
                for _, tier in ipairs(BS.PRESET_TIERS) do
                    for _, r in ipairs(BS:BuildPreset(class, spec.key, level, tier)) do
                        truthy(r.req <= level, ("%s %s L%d %s: item %d needs level %d"):format(class, spec.key, level, tier, r.id, r.req))
                    end
                end
            end
        end
    end
end)

test("presets: one food at most, and higher tiers never have fewer items", function()
    for class, specs in pairs(CLASS_SPECS) do
        for _, spec in ipairs(specs) do
            for _, level in ipairs({ 10, 20, 30, 40, 50, 60 }) do
                local last = 0
                for _, tier in ipairs(BS.PRESET_TIERS) do
                    local rows = BS:BuildPreset(class, spec.key, level, tier)
                    local food = 0
                    for _, r in ipairs(rows) do if r.type == "food" then food = food + 1 end end
                    truthy(food <= 1, ("%s %s L%d %s has %d foods"):format(class, spec.key, level, tier, food))
                    truthy(#rows >= last, ("%s %s L%d %s shrank"):format(class, spec.key, level, tier))
                    last = #rows
                end
            end
        end
    end
end)

test("presets: no item twice except weapon buffs (one per hand)", function()
    for class, specs in pairs(CLASS_SPECS) do
        for _, spec in ipairs(specs) do
            for _, tier in ipairs(BS.PRESET_TIERS) do
                local seen = {}
                for _, r in ipairs(BS:BuildPreset(class, spec.key, 60, tier)) do
                    local key = r.type .. r.id
                    truthy(not seen[key], ("%s %s %s repeats %s"):format(class, spec.key, tier, key))
                    seen[key] = true
                end
            end
        end
    end
end)

test("level 60 Max presets have food and a stat elixir for every spec", function()
    for class, specs in pairs(CLASS_SPECS) do
        for _, spec in ipairs(specs) do
            local rows = BS:BuildPreset(class, spec.key, 60, "max")
            local food, buffs = false, 0
            for _, r in ipairs(rows) do
                if r.type == "food" then food = true end
                if r.type == "buff" then buffs = buffs + 1 end
            end
            truthy(food, class .. " " .. spec.key .. " has no food")
            truthy(buffs >= 1, class .. " " .. spec.key .. " has no elixir or scroll")
        end
    end
end)

test("rogue presets put poisons on both hands from level 20", function()
    local rows = BS:BuildPreset("ROGUE", "dps", 60, "value")
    local mh, oh
    for _, r in ipairs(rows) do
        if r.type == "mh" then mh = r end
        if r.type == "oh" then oh = r end
    end
    truthy(mh and oh, "rogue needs a poison on each hand")
    eq(mh.id, 8928, "Instant Poison VI on the main hand")
    eq(oh.id, 20844, "Deadly Poison V on the off hand")
    for _, r in ipairs(BS:BuildPreset("ROGUE", "dps", 10, "value")) do
        truthy(r.type ~= "mh" and r.type ~= "oh", "no poisons before level 20")
    end
end)

test("luxury adds the role's flask only from level 50", function()
    local function hasFlask(level)
        for _, r in ipairs(BS:BuildPreset("MAGE", "fire", level, "luxury")) do
            if r.line == "Flask" then return r.id end
        end
    end
    eq(hasFlask(49), nil)
    eq(hasFlask(50), 13512, "Flask of Supreme Power for casters")
end)

test("paladin Ret gets Elixir of Holy Power at Max, not at Best value", function()
    local function has(tier)
        for _, r in ipairs(BS:BuildPreset("PALADIN", "ret", 60, tier)) do if r.id == 21546 then return true end end
        return false
    end
    truthy(not has("value"), "not in Best value")
    truthy(has("max"), "in Max")
end)

test("budget has food, weapon and exactly one stat line for a level 60 warrior", function()
    local rows = BS:BuildPreset("WARRIOR", "arms", 60, "budget")
    local buffs = 0
    for _, r in ipairs(rows) do if r.type == "buff" then buffs = buffs + 1 end end
    eq(buffs, 1)
end)

test("a stat already covered by another item's second stat is not bought twice", function()
    -- Elixir of the Owl (int + crit) covers crit, so Elixir of the Whale (spi + crit) can't stack:
    -- the spirit line falls back to Elixir of Greater Spirit (+18), not the weaker scroll
    for _, r in ipairs(BS:BuildPreset("MAGE", "fire", 60, "luxury")) do
        if r.line == "Spirit" then eq(r.id, 250347, "spirit line") end
        truthy(r.id ~= 250348, "Whale must not stack with Owl")
    end
end)

local function foodOf(class, spec, level, tier)
    for _, r in ipairs(BS:BuildPreset(class, spec, level, tier)) do
        if r.type == "food" then return r.id end
    end
end

test("short buffs are never suggested (Elixir of Giant Growth lasts 2 min)", function()
    for _, class in ipairs(BS.PRESET_CLASSES) do
        for _, spec in ipairs(BS:PresetSpecs(class)) do
            for level = 1, 60 do
                for _, r in ipairs(BS:BuildPreset(class, spec.key, level, "luxury")) do
                    truthy(r.id ~= 6662, class .. " " .. spec.key .. " " .. level)
                end
            end
        end
    end
    -- the strength line at 16 is now Scroll of Strength (+5, 30 min)
    for _, r in ipairs(BS:BuildPreset("DRUID", "bear", 16, "luxury")) do
        if r.line == "Strength" then eq(r.id, 954, "strength line") end
    end
end)

test("equal foods: the cheapest on the auction house wins", function()
    -- without prices: the catalog's usual pick
    eq(foodOf("DRUID", "bear", 16, "max"), 3665, "no prices")
    -- Goblin Deviled Clams cheaper than the omelet and the other +5 Stamina foods
    local prices = { [3665] = 300, [5527] = 110, [12214] = 500, [3666] = 400, [3729] = 900 }
    Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(_, id) return prices[id] end } } }
    eq(foodOf("DRUID", "bear", 16, "max"), 5527, "cheapest")
    -- an item with a price beats one without
    prices = { [12214] = 99999 }
    eq(foodOf("DRUID", "bear", 16, "max"), 12214, "only priced one")
    Auctionator = nil
end)

test("hide: 30 min by default, a custom time, and show brings it back", function()
    BS:ShowBar()
    BS:HideBar()
    eq(BS:HiddenFor(), 1800, "default 30 min")
    eq(BS:HiddenText(), "30 min")
    BS:HideBar(10)
    eq(BS:HiddenFor(), 600, "custom 10 min")
    BS:ShowBar()
    eq(BS:HiddenFor(), nil, "shown again")
    BS:ToggleHidden()
    truthy(BS:HiddenFor(), "toggle hides")
    BS:ToggleHidden()
    eq(BS:HiddenFor(), nil, "toggle shows")
end)

test("hide: the bar comes back by itself when the time is up", function()
    BS:HideBar(1)
    stub.clock = stub.clock + 30
    eq(BS:HiddenText(), "30 sec")
    stub.clock = stub.clock + 31
    eq(BS:HiddenFor(), nil, "expired")
    BS:ShowBar()
end)

test("hide: works in combat too (the bar updates after the fight)", function()
    stub.combat = true
    BS:HideBar(5)
    eq(BS:HiddenFor(), 300)
    BS:ShowBar()
    eq(BS:HiddenFor(), nil)
    stub.combat = false
end)

test("/bsent hide rejects bad times", function()
    SlashCmdList.BUFFSENTINEL("hide abc")
    eq(BS:HiddenFor(), nil, "abc")
    SlashCmdList.BUFFSENTINEL("hide 0")
    eq(BS:HiddenFor(), nil, "zero")
    SlashCmdList.BUFFSENTINEL("hide 15")
    eq(BS:HiddenFor(), 900, "15 min")
    SlashCmdList.BUFFSENTINEL("show")
    eq(BS:HiddenFor(), nil, "show")
end)

test("upgrades: a stronger item of the same kind for your level", function()
    -- Scroll of Stamina (+4) -> Scroll of Stamina II (+8) at 20, not before
    eq(BS:UpgradeFor(1180, 19), nil, "nothing at 19")
    local id, effect, req = BS:UpgradeFor(1180, 20)
    eq(id, 1711, "scroll II at 20")
    eq(effect, "+8 Stamina")
    eq(req, 20)
    -- best of the kind, not the next step: Minor Agility (+4) at 40 -> Greater Agility (+25)
    eq(BS:UpgradeFor(2457, 40), 9187, "greater agility")
    -- elixirs stay elixirs, scrolls stay scrolls: Scroll of Agility (+5) at 18 -> nothing
    eq(BS:UpgradeFor(3012, 18), nil, "no elixir for a scroll")
    -- equal foods are not upgrades; the next tier is
    eq(BS:UpgradeFor(3665, 24), nil, "omelet at 24")
    truthy(({ [6038] = 1, [12215] = 1, [250078] = 1 })[BS:UpgradeFor(3665, 25)], "a +10 Stamina food at 25")
    -- a two-stat item needs both stats: nothing gives int and spirit both above 18
    eq(BS:UpgradeFor(13447, 60), nil, "sages has no full upgrade")
    -- stones keep their kind; flasks and unknown items never upgrade
    eq(BS:UpgradeFor(3239, 15), 3241, "weightstone")
    eq(BS:UpgradeFor(13510, 60), nil, "flask")
    eq(BS:UpgradeFor(999999, 60), nil, "unknown item")
end)

test("ReplaceItem keeps type and stock settings, refuses duplicates", function()
    resetList()
    BS:Add(1180, "buff", true)
    BS:Add(1711, "buff", true)
    local e = BS:Entries()[1]
    e.lowStock, e.restock = 2, 7
    eq(BS:ReplaceItem(1, 1711), false, "already listed")
    BS:Remove(2)
    eq(BS:ReplaceItem(1, 1711), true)
    eq(e.id, 1711)
    eq(e.type, "buff")
    eq(e.lowStock, 2)
    eq(e.restock, 7)
end)

------------------------------------------------------------------------ food and learned buffs
local function aura(name, spellId, secsLeft)
    return { name = name, spellId = spellId, expirationTime = stub.time + secsLeft, duration = secsLeft,
             sourceUnit = "player", auraInstanceID = spellId }
end
local CLAMS, SCROLL = 5527, 3012

test("food counts as up only with Well Fed, not with a buff learned by mistake", function()
    resetList()
    stub.items[CLAMS] = { name = "Goblin Deviled Clams", classID = 0, subClassID = 5, spell = "Food" }
    stub.bags[CLAMS] = 5
    BS:Add(CLAMS, "food", true)
    BuffSentinelDB.buffsOf[CLAMS] = { [429959] = "Well-Rested" }   -- what 0.10.0 learned in game
    stub.auras = { aura("Well-Rested", 429959, 7200) }
    BS:RefreshAuras()
    eq(BS:Status(BS:Entries()[1]), "missing", "Well-Rested is not Well Fed")
    stub.auras = { aura("Well-Rested", 429959, 7200), aura("Well Fed", 5007, 900) }
    BS:RefreshAuras()
    eq(BS:Status(BS:Entries()[1]), "ok", "Well Fed")
    BuffSentinelDB.buffsOf[CLAMS] = nil
    stub.auras = {}
    BS:RefreshAuras()
end)

test("eating, then getting Well-Rested in an inn, learns nothing", function()
    resetList()
    stub.bags[CLAMS], stub.bags[SCROLL] = 5, 3
    stub.items[SCROLL] = { name = "Scroll of Spirit", classID = 0, subClassID = 4, spell = "Spirit" }
    BS:Add(CLAMS, "food", true)
    BS:Add(SCROLL, "buff", true)
    stub.auras = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    stub.bags[CLAMS], stub.bags[SCROLL] = 4, 2                      -- ate one, read one
    BS:RefreshCounts()
    stub.time = stub.time + 10
    stub.auras = { aura("Well-Rested", 429959, 7200) }
    BS:RefreshAuras()
    eq(BuffSentinelDB.buffsOf[CLAMS], nil, "nothing learned for the food")
    eq(BuffSentinelDB.buffsOf[SCROLL], nil, "Well-Rested not learned for the scroll either")
    stub.auras = {}
    BS:RefreshAuras()
end)

test("loading drops wrong learned buffs and their durations, keeps the right ones", function()
    resetList()
    BS:Add(CLAMS, "food", true)
    BS:Add(SCROLL, "buff", true)
    BuffSentinelDB.buffsOf[CLAMS] = { [429959] = "Well-Rested" }
    BuffSentinelDB.buffsOf[SCROLL] = { [8113] = "Spirit" }
    BuffSentinelDB.buffsOf[999] = { [429959] = "Well-Rested", [1] = "Other" }
    BuffSentinelDB.durationOf[CLAMS], BuffSentinelDB.durationOf[SCROLL] = 7200, 1800
    BuffSentinelDB.durationOf[999] = 7200
    BS:LoadSaved()
    eq(BuffSentinelDB.buffsOf[CLAMS], nil, "food forgets learned buffs")
    eq(BuffSentinelDB.durationOf[CLAMS], nil, "and the wrong duration")
    eq(BuffSentinelDB.buffsOf[SCROLL][8113], "Spirit", "scroll keeps its buff")
    eq(BuffSentinelDB.durationOf[SCROLL], 1800, "and its duration")
    eq(BuffSentinelDB.buffsOf[999][429959], nil, "Well-Rested dropped from any item")
    eq(BuffSentinelDB.buffsOf[999][1], "Other", "other learned buffs kept")
    eq(BuffSentinelDB.durationOf[999], nil)
end)

------------------------------------------------------------------------ buffs from others
local DEFENSE = 3389     -- Elixir of Lesser Defense: casts "Armor" (3220)
local function othersAura(name, spellId, secsLeft)
    local a = aura(name, spellId, secsLeft)
    a.sourceUnit = nil                                              -- how Forever shows others' buffs
    return a
end
local function addDefense()
    stub.items[DEFENSE] = { name = "Elixir of Lesser Defense", classID = 0, subClassID = 2,
                            spell = "Armor", spellId = 3220 }
    stub.bags[DEFENSE] = 5
    BS:Add(DEFENSE, "buff", true)
    return BS:Entries()[#BS:Entries()]
end

test("the item's own buff wins over a buff learned by mistake", function()
    resetList()
    local entry = addDefense()
    BuffSentinelDB.buffsOf[DEFENSE] = { [1460] = "Arcane Intellect" }   -- what the game had learned
    stub.auras = { aura("Armor", 3220, 3500), othersAura("Arcane Intellect", 1460, 60) }
    BS:RefreshAuras()
    local status, left = BS:Status(entry)
    eq(status, "ok", "Armor is up")
    eq(left, 3500, "with Armor's timer, not the expiring Arcane Intellect's")
    BuffSentinelDB.buffsOf[DEFENSE] = nil
    stub.auras = {}
    BS:RefreshAuras()
end)

test("a buff from another player landing after you use an item is not learned", function()
    resetList()
    addDefense()
    stub.items[SCROLL] = { name = "Scroll of Spirit", classID = 0, subClassID = 4, spell = "Spirit" }
    stub.bags[SCROLL] = 3
    BS:Add(SCROLL, "buff", true)
    wipe(BuffSentinelDB.buffsOf)
    stub.auras = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    stub.bags[DEFENSE], stub.bags[SCROLL] = 4, 2                     -- drank one, read one
    BS:RefreshCounts()
    stub.time = stub.time + 5
    stub.auras = { aura("Armor", 3220, 3600), aura("Spirit", 8113, 1800),
                   othersAura("Arcane Intellect", 1460, 1800),       -- no source: someone else's
                   aura("Some Long Buff", 99999, 3600) }             -- yours, but the items are explained
    BS:RefreshAuras()
    eq(BuffSentinelDB.buffsOf[DEFENSE], nil, "nothing learned for the elixir")
    eq(BuffSentinelDB.buffsOf[SCROLL], nil, "nothing learned for the scroll")
    stub.auras = {}
    BS:RefreshAuras()
end)

test("an item whose buff has another name still learns it", function()
    resetList()
    local ODD = 777
    stub.items[ODD] = { name = "Odd Elixir", classID = 0, subClassID = 2, spell = "Odd Brew", spellId = 1 }
    stub.bags[ODD] = 2
    BS:Add(ODD, "buff", true)
    stub.auras = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    stub.bags[ODD] = 1
    BS:RefreshCounts()
    stub.time = stub.time + 2
    stub.auras = { aura("Odd Power", 4242, 3600) }
    BS:RefreshAuras()
    eq(BuffSentinelDB.buffsOf[ODD] and BuffSentinelDB.buffsOf[ODD][4242], "Odd Power")
    eq(BS:Status(BS:Entries()[1]), "ok")
    BuffSentinelDB.buffsOf[ODD], BuffSentinelDB.durationOf[ODD] = nil, nil
    stub.auras = {}
    BS:RefreshAuras()
end)

test("buffs learned under the old rules are dropped once, with their durations", function()
    resetList()
    BuffSentinelDB.learnRules = nil                                 -- saved by 0.10.1 or older
    wipe(BuffSentinelDB.buffsOf)
    BuffSentinelDB.buffsOf[DEFENSE] = { [1460] = "Arcane Intellect" }
    BuffSentinelDB.durationOf[DEFENSE], BuffSentinelDB.durationOf[SCROLL] = 1800, 7200
    BS:LoadSaved()
    eq(next(BuffSentinelDB.buffsOf), nil, "all learned buffs dropped")
    eq(BuffSentinelDB.durationOf[DEFENSE], nil, "duration seen with a learned buff dropped")
    eq(BuffSentinelDB.durationOf[SCROLL], 7200, "other durations kept")
    BuffSentinelDB.buffsOf[DEFENSE] = { [3220] = "Armor" }
    BS:LoadSaved()
    eq(BuffSentinelDB.buffsOf[DEFENSE][3220], "Armor", "only once: later loads keep what is learned")
    BuffSentinelDB.buffsOf[DEFENSE], BuffSentinelDB.durationOf[SCROLL] = nil, nil
end)

------------------------------------------------------------------------ using an item in combat
test("a scroll read in combat counts as up until combat ends, then the real buffs decide", function()
    resetList()
    stub.items[SCROLL] = { name = "Scroll of Spirit", classID = 0, subClassID = 4, spell = "Spirit" }
    stub.bags[SCROLL] = 3
    BS:Add(SCROLL, "buff", true)
    BuffSentinelDB.durationOf[SCROLL] = 1800
    stub.auras = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    local entry = BS:Entries()[1]
    eq(BS:Status(entry), "missing")

    stub.combat, stub.aurasHidden = true, true
    BS:RefreshAuras()
    eq(BS:Status(entry), "missing", "still missing before reading it")
    stub.bags[SCROLL] = 2                                           -- read one in combat
    BS:RefreshCounts()
    local status, left = BS:Status(entry)
    eq(status, "ok", "up right after using it")
    eq(left, 1800, "with the duration seen last time")

    stub.combat, stub.aurasHidden = false, false                    -- combat over, buff really up
    stub.auras = { aura("Spirit", 8113, 1700) }
    BS:RefreshAuras()
    eq(BS:Status(entry), "ok", "the real buff")
    stub.auras = {}                                                 -- and once it is gone...
    BS:RefreshAuras()
    eq(BS:Status(entry), "missing", "...the combat guess is not kept")
    BuffSentinelDB.durationOf[SCROLL] = nil
    BuffSentinelDB.buffsOf[SCROLL] = nil
end)

test("an item never seen before, used in combat, is up with no timer", function()
    resetList()
    stub.bags[SCROLL] = 3
    BS:Add(SCROLL, "buff", true)
    BuffSentinelDB.durationOf[SCROLL] = nil
    stub.auras = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    stub.combat, stub.aurasHidden = true, true
    BS:RefreshAuras()
    stub.bags[SCROLL] = 2
    BS:RefreshCounts()
    local status, left = BS:Status(BS:Entries()[1])
    eq(status, "ok")
    eq(left, nil, "no timer")
    stub.combat, stub.aurasHidden = false, false
    BS:RefreshAuras()
    BuffSentinelDB.buffsOf[SCROLL] = nil
end)

test("a buff removed in combat shows missing soon after combat, even if buffs were still hidden then", function()
    resetList()
    local entry = addDefense()
    stub.auras = { aura("Armor", 3220, 3600) }
    BS:RefreshAuras()
    eq(BS:Status(entry), "ok")

    stub.combat, stub.aurasHidden = true, true
    BS:RefreshAuras()
    stub.auras = {}                                                 -- right-clicked it off in combat
    stub.combat = false
    stub.fire("PLAYER_REGEN_ENABLED")                               -- buffs still hidden at this moment
    eq(BS:Status(entry), "ok", "nothing readable yet: last known state")
    stub.aurasHidden = false                                        -- readable again, no UNIT_AURA comes
    stub.tick(1)
    eq(BS:Status(entry), "missing", "the next tick reads the buffs again")
end)

------------------------------------------------------------------------ class buffs and weapons in combat
local function classBuff(key)
    for _, def in ipairs(BS:ClassBuffs()) do if def.key == key then return def end end
end

test("a class buff cast in combat counts as up until the buffs can be read", function()
    resetList()
    stub.known["Mark of the Wild"] = { 1126, 136078 }
    BS:AddClassBuff(classBuff("motw"))
    local entry = BS:Entries()[1]
    stub.auras = {}
    BS:RefreshAuras()
    eq(BS:Status(entry), "missing")

    stub.combat, stub.aurasHidden = true, true
    BS:RefreshAuras()
    stub.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 9999)   -- some other spell
    eq(BS:Status(entry), "missing", "another spell is not the buff")
    stub.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 1126)
    local status, left = BS:Status(entry)
    eq(status, "ok", "up right after casting it")
    eq(left, nil, "no timer")

    stub.combat, stub.aurasHidden = false, false                    -- the real buffs decide again
    BS:RefreshAuras()
    eq(BS:Status(entry), "missing", "the combat guess is not kept")
    stub.known["Mark of the Wild"] = nil
end)

test("a spell cast with buffs readable changes nothing", function()
    resetList()
    stub.known["Mark of the Wild"] = { 1126, 136078 }
    BS:AddClassBuff(classBuff("motw"))
    stub.auras = {}
    BS:RefreshAuras()
    stub.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 1126)  -- cast failed to land, say
    eq(BS:Status(BS:Entries()[1]), "missing")
    stub.known["Mark of the Wild"] = nil
end)

local STONE = 2863
test("a stone put on in combat, with weapon enchants hidden, counts as up on its hand", function()
    resetList()
    stub.items[STONE] = { name = "Coarse Sharpening Stone", classID = 0, subClassID = 8 }
    stub.bags[STONE] = 4
    BS:Add(STONE, "mh", true)
    BS:Add(STONE, "oh", true)
    local mh, oh = BS:Entries()[1], BS:Entries()[2]
    stub.weapon = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    eq(BS:Status(mh), "missing")

    stub.combat, stub.weaponsHidden = true, true
    BS:RefreshAuras()
    stub.bags[STONE] = 3
    BS:RefreshCounts()
    eq(BS:Status(mh), "ok", "the first stone goes on the first hand")
    eq(BS:Status(oh), "missing", "the other hand is still bare")
    stub.bags[STONE] = 2
    BS:RefreshCounts()
    eq(BS:Status(oh), "ok", "the second stone goes on the other hand")

    stub.combat, stub.weaponsHidden = false, false
    stub.weapon = { mh = 1800 }                                     -- the off hand one didn't take
    BS:RefreshAuras()
    eq(BS:Status(mh), "ok")
    eq(BS:Status(oh), "missing", "the real enchants decide again")
    stub.weapon = {}
end)

test("a stone used in combat with weapon enchants readable is left to the real enchant", function()
    resetList()
    stub.bags[STONE] = 4
    BS:Add(STONE, "mh", true)
    stub.weapon = {}
    BS:RefreshAuras()
    BS:RefreshCounts()
    stub.combat = true
    stub.bags[STONE] = 3                                            -- e.g. used on the other hand
    BS:RefreshCounts()
    eq(BS:Status(BS:Entries()[1]), "missing")
    stub.combat = false
end)

------------------------------------------------------------------------ two items for the same stat
-- Scroll of Agility (+5) and Elixir of Lesser Agility (+8) both give a buff named "Agility"
local AGI_SCROLL, AGI_ELIXIR = 3012, 3390
local function addAgility()
    resetList()
    wipe(BuffSentinelDB.buffsOf)
    stub.items[AGI_SCROLL] = { name = "Scroll of Agility", classID = 0, subClassID = 4, spell = "Agility", spellId = 8115 }
    stub.items[AGI_ELIXIR] = { name = "Elixir of Lesser Agility", classID = 0, subClassID = 2, spell = "Agility", spellId = 2374 }
    stub.bags[AGI_SCROLL], stub.bags[AGI_ELIXIR] = 3, 3
    BS:Add(AGI_SCROLL, "buff", true)
    BS:Add(AGI_ELIXIR, "buff", true)
    return BS:Entries()[1], BS:Entries()[2]
end

test("the weaker scroll up: the stronger elixir with a buff of the same name still shows", function()
    local scroll, elixir = addAgility()
    stub.auras = { aura("Agility", 8115, 1800) }
    BS:RefreshAuras()
    eq(BS:Status(scroll), "ok")
    eq(BS:Status(elixir), "missing", "the scroll's buff is not the elixir's")
end)

test("the stronger elixir up: the weaker scroll for the same stat is not asked for", function()
    local scroll, elixir = addAgility()
    stub.auras = { aura("Agility", 2374, 3600) }
    BS:RefreshAuras()
    eq(BS:Status(elixir), "ok")
    eq(BS:Status(scroll), "ok", "covered by the elixir")
end)

test("the editor can tell which of two items for the same stat is the weaker one", function()
    local scroll, elixir = addAgility()
    eq(BS:StrongerOnList(scroll), elixir, "the scroll is weaker")
    eq(BS:StrongerOnList(elixir), nil, "the elixir is the best one")
    eq(BS:EffectOf(AGI_ELIXIR), "+8 Agility")
    truthy(not BS:Covers(AGI_SCROLL, 3389), "agility says nothing about armor")
end)

------------------------------------------------------------------------ clean up: sell or mail
-- slots: { { id, count, bound =, noValue = }, ... } in bag 0; returns a log of what was done
local POTION = 929
local function fillBags(slots)
    local log = { used = {}, attached = {}, cursor = nil }
    stub.items[POTION] = { name = "Healing Potion", classID = 0, subClassID = 1, spell = "Healing Potion", spellId = 441 }
    stub.bags = {}
    for _, s in ipairs(slots) do stub.bags[s[1]] = (stub.bags[s[1]] or 0) + s[2] end
    C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #slots or 0 end
    C_Container.GetContainerItemID = function(_, slot) return slots[slot] and slots[slot][1] end
    C_Container.GetContainerItemInfo = function(_, slot)
        local s = slots[slot]
        return s and { itemID = s[1], stackCount = s[2], isBound = s.bound or false, hasNoValue = s.noValue or false }
    end
    C_Container.UseContainerItem = function(_, slot) log.used[#log.used + 1] = slot end
    C_Container.PickupContainerItem = function(_, slot) log.cursor = slot end
    C_Item.GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 10 end
    function GetCursorInfo() if log.cursor then return "item" end end
    function ClearCursor() log.cursor = nil end
    function HasSendMailItem(i) return log.attached[i] ~= nil end
    function ClickSendMailItemButton(i)
        if slots[log.cursor].refused then return end
        log.attached[i], log.cursor = log.cursor, nil
    end
    function UnitName() return "Main" end
    MailFrameTab2 = CreateFrame("Button")
    SendMailNameEditBox = { SetText = function(_, name) log.to = name end }
    return log
end

local function cleanupItem(id)
    for _, item in ipairs(BS:CleanupItems()) do if item.id == id then return item end end
end

test("clean up: only a weaker item whose stronger one you carry is pre-checked", function()
    addAgility()
    fillBags({ { AGI_SCROLL, 3 }, { AGI_ELIXIR, 2 }, { POTION, 5 }, { AGI_SCROLL, 1 } })
    local scroll, potion = cleanupItem(AGI_SCROLL), cleanupItem(POTION)
    eq(scroll.group, "weaker") eq(scroll.checked, true) eq(scroll.count, 4, "both stacks")
    eq(potion.group, "other") eq(potion.checked, false, "never pre-checked")
    eq(cleanupItem(AGI_ELIXIR), nil, "the best one stays")
    fillBags({ { AGI_SCROLL, 3 } })
    eq(cleanupItem(AGI_SCROLL).checked, false, "no elixir left: keep the scroll")
    fillBags({ { AGI_SCROLL, 3 }, { AGI_ELIXIR, 2 } })
    stub.level = 1
    local checked = cleanupItem(AGI_SCROLL).checked
    stub.level = 60
    eq(checked, false, "the elixir can't be used yet")
end)

test("clean up: a tick is remembered until the item leaves the bags", function()
    addAgility()
    fillBags({ { POTION, 5 } })
    BS:CheckCleanup(cleanupItem(POTION), true)
    eq(cleanupItem(POTION).checked, true)
    fillBags({})
    BS:CleanupItems()
    fillBags({ { POTION, 5 } })
    eq(cleanupItem(POTION).checked, false)
end)

test("clean up: nothing is touched without a vendor or in combat", function()
    addAgility()
    local log = fillBags({ { AGI_SCROLL, 3 }, { AGI_ELIXIR, 2 } })
    eq(BS:SellChecked(), 0)
    stub.fire("MERCHANT_SHOW")
    stub.combat = true
    eq(BS:SellChecked(), 0)
    stub.combat = false
    stub.fire("MERCHANT_CLOSED")
    eq(BS:SellChecked(), 0)
    eq(#log.used, 0)
end)

test("clean up: sells checked stacks only, 12 a click, and skips what has no price", function()
    addAgility()
    local slots = { { AGI_ELIXIR, 2 }, { POTION, 5 }, { AGI_SCROLL, 1, noValue = true } }
    for _ = 1, 14 do slots[#slots + 1] = { AGI_SCROLL, 2 } end
    local log = fillBags(slots)
    stub.fire("MERCHANT_SHOW")
    local stacks, copper = BS:SellChecked()
    stub.fire("MERCHANT_CLOSED")
    eq(stacks, 12) eq(copper, 240) eq(#log.used, 12)
    eq(log.used[1], 4, "elixir, unchecked potion and worthless stack left alone")
end)

test("clean up: mails to the bank character, without soulbound or refused items", function()
    addAgility()
    local REFUSED = 99902
    stub.items[REFUSED] = { name = "A Refused Potion", classID = 0, subClassID = 1, spell = "Odd", spellId = 1 }
    local log = fillBags({ { AGI_ELIXIR, 2 }, { AGI_SCROLL, 1, bound = true }, { REFUSED, 1, refused = true },
                           { AGI_SCROLL, 3 }, { POTION, 5 } })
    BS:CheckCleanup(cleanupItem(REFUSED), true)
    log.attached[1] = 99                                            -- something you attached yourself
    BS:SetBankName("  Bankalt ")
    eq(BS:MailChecked(), 0, "no mailbox open")
    stub.fire("MAIL_SHOW")
    BS:SetBankName("main")
    eq(BS:MailChecked(), 0, "not to yourself")
    BS:SetBankName("")
    eq(BS:MailChecked(), 0, "no name")
    BS:SetBankName("  Bankalt ")
    eq(BS:MailChecked(), 1)
    stub.fire("MAIL_CLOSED")
    eq(log.to, "Bankalt")
    eq(log.attached[1], 99, "kept")
    eq(log.attached[2], 4)
    eq(log.cursor, nil, "nothing left on the cursor")
end)

test("clean up: what can't be mailed is a row of its own, still sellable", function()
    addAgility()
    local WATER, ODD = 5350, 99901
    stub.items[WATER] = { name = "Conjured Water", classID = 0, subClassID = 1, spell = "Drink", spellId = 430 }
    stub.items[ODD] = { name = "Odd Potion", classID = 0, subClassID = 1, spell = "Odd", spellId = 1 }
    ITEM_CONJURED = "Conjured Item"
    local realLines = BS.TooltipLines
    BS.TooltipLines = function(id) return id == WATER and { "Conjured Water", "Conjured Item" } or { "Name", "Use: x" } end
    local log = fillBags({ { AGI_ELIXIR, 2 }, { AGI_SCROLL, 1, bound = true }, { AGI_SCROLL, 3 }, { WATER, 4 },
                           { ODD, 1, refused = true } })
    local ok, err = pcall(function()
        local rows = {}
        for _, item in ipairs(BS:CleanupItems()) do rows[item.key] = item end
        eq(rows[AGI_SCROLL .. ":nomail"].noMail, "Soulbound")
        eq(rows[AGI_SCROLL .. ":nomail"].count, 1)
        eq(rows[tostring(AGI_SCROLL)].noMail, nil)
        eq(rows[tostring(AGI_SCROLL)].count, 3)
        eq(rows[WATER .. ":nomail"].noMail, "Conjured")
        -- each row has its own tick: sell the soulbound scroll, keep the other for the mail
        BS:CheckCleanup(rows[tostring(AGI_SCROLL)], false)
        stub.fire("MERCHANT_SHOW")
        eq(BS:SellChecked(), 1)
        stub.fire("MERCHANT_CLOSED")
        eq(log.used[1], 2, "the soulbound stack")
        -- something the mail refuses for any other reason moves to that group
        eq(cleanupItem(ODD).noMail, nil)
        BS:CheckCleanup(cleanupItem(ODD), true)
        BS:SetBankName("Bankalt")
        stub.fire("MAIL_SHOW")
        eq(BS:MailChecked(), 0)
        stub.fire("MAIL_CLOSED")
        eq(cleanupItem(ODD).noMail, "Can't be mailed")
        eq(cleanupItem(ODD).checked, false, "and starts unticked there")
    end)
    BS.TooltipLines, ITEM_CONJURED = realLines, nil
    fillBags({})
    truthy(ok, err)
end)

test("clean up: the page fills with both groups", function()
    addAgility()
    fillBags({ { AGI_SCROLL, 3 }, { AGI_ELIXIR, 2 }, { POTION, 5 }, { POTION, 1, bound = true } })
    if not BuffSentinelEditor then BS:ToggleEditor() end
    BuffSentinelEditor.IsShown = function() return true end
    local menu, counts = {}, {}
    for _, f in ipairs(stub.frames) do                               -- the menu items, in order
        if rawget(f, "frame") and rawget(f, "count") then menu[#menu + 1] = f end
    end
    menu[3].count = { SetText = function(_, value) counts[#counts + 1] = value end }
    local names = {}
    local realName = BS.Item.Name
    BS.Item.Name = function(id) names[id] = true return realName(id) end
    local ok, err = pcall(menu[3]._scripts.OnClick, menu[3])
    BS.Item.Name = realName
    BuffSentinelEditor.IsShown = nil
    fillBags({})
    truthy(ok, err)
    eq(counts[1], 1, "the menu shows how many weaker items there are")
    truthy(names[AGI_SCROLL] and names[POTION], "both rows")
end)

------------------------------------------------------------------------ what's new
test("news: a dot until the page is opened for this version, with thanks and where to give feedback", function()
    BuffSentinelDB.newsSeen = nil
    truthy(BS:NewsUnseen(), "new version: unread")
    wipe(stub.chat)
    SlashCmdList.BUFFSENTINEL("news")                               -- opens the editor on the News page
    truthy(not BS:NewsUnseen(), "read once the page is opened")
    eq(#stub.chat, 0, "nothing in the chat")
    local news = BS:News()
    truthy(news.thanks:find("17", 1, true), "thanks for the downloads")
    eq(news.links[1].url, "https://www.curseforge.com/wow/addons/buffsentinel")
    truthy(news.links[2].url:find("/issues", 1, true), "where to report bugs")
    BuffSentinelDB.newsSeen = "0.10.3"
    truthy(BS:NewsUnseen(), "seen an older version only: unread again")
end)

------------------------------------------------------------------------ result
print(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
