--[[
BuffSentinel presets: a ready-made consumable list for a level, class and spec, at four
spending tiers, for players who have no list yet (or nothing in their bags to pick from).

Data: item IDs, required levels and effects are WoW Forever game data (as shown by the game's
own tooltips, checked against Wowhead's Forever database). The choice of items, the roles and
the tier rules below are BuffSentinel's own.

Rules of the game this follows: one food, one weapon buff per hand, and any number of elixirs and
scrolls as long as no two raise the same stat. Only buffs that last 15 minutes or more are listed
(Elixir of Giant Growth, 2 minutes, is left out on purpose).

Tiers (prices only break ties between equivalent items, see `cheaper`):
  budget  - food + weapon buff + the spec's most important stat
  value   - food + weapon buff + every core stat of the role
  max     - value + the role's secondary stats (and class extras, e.g. Elixir of Holy Power)
  luxury  - max + health/armor/regeneration lines and, from level 50, a flask
]]

local _, ns = ...
local BS = ns.BS

------------------------------------------------------------------------ catalog
-- { itemID, required level, category, { stat = amount, ... } }
-- stats: str agi sta int spi ap sp (all spell damage) fire frost shadow nature holy heal mp5 hp5
--        armor health mana crit (percent) wdmg (weapon damage) phys
local CATALOG = {
    -- food (one at a time: Well Fed)
    { 787,    0,  "food", { ap = 6 } },          -- Slitherskin Mackerel
    { 250079, 0,  "food", { int = 1 } },         -- Tasty Raptor Bites
    { 5477,   0,  "food", { int = 1 } },         -- Strider Stew
    { 12224,  0,  "food", { int = 1 } },         -- Crispy Bat Wing
    { 2682,   0,  "food", { int = 1 } },         -- Cooked Crab Claw
    { 5474,   0,  "food", { sta = 1 } },         -- Roasted Kodo Meat
    { 5472,   0,  "food", { sta = 1 } },         -- Kaldorei Spider Kabob
    { 6888,   0,  "food", { sta = 1 } },         -- Herb Baked Egg
    { 5525,   0,  "food", { sta = 1 } },         -- Boiled Clams
    { 249865, 0,  "food", { heal = 2 } },        -- Peace Tea
    { 249871, 0,  "food", { spi = 1 } },         -- Venomous Smoothie
    { 2680,   0,  "food", { agi = 1 } },         -- Spiced Wolf Meat
    { 2888,   0,  "food", { str = 1 } },         -- Beer Basted Boar Ribs
    { 6890,   0,  "food", { str = 1 } },         -- Smoked Bear Meat
    { 2681,   0,  "food", { str = 1 } },         -- Roasted Boar Meat
    { 4592,   5,  "food", { ap = 10 } },         -- Longjaw Mud Snapper
    { 3726,   5,  "food", { str = 3 } },         -- Big Bear Steak
    { 3220,   5,  "food", { str = 3 } },         -- Blood Sausage
    { 724,    5,  "food", { str = 3 } },         -- Goretusk Liver Pie
    { 2687,   5,  "food", { str = 3 } },         -- Dry Pork Ribs
    { 3662,   5,  "food", { agi = 3 } },         -- Crocolisk Steak
    { 2684,   5,  "food", { agi = 3 } },         -- Coyote Steak
    { 12213,  5,  "food", { sta = 3 } },         -- Carrion Surprise
    { 250080, 5,  "food", { sta = 3 } },         -- Breakfast Omelette
    { 5526,   5,  "food", { sta = 3 } },         -- Clam Chowder
    { 5479,   5,  "food", { sta = 3 } },         -- Crispy Lizard Tail
    { 1082,   5,  "food", { int = 3 } },         -- Redridge Goulash
    { 250077, 5,  "food", { int = 3 } },         -- Twice-Spiced Raptor Slice
    { 2683,   5,  "food", { int = 3 } },         -- Crab Cake
    { 249872, 5,  "food", { spi = 3 } },         -- Slimy Smoothie
    { 249866, 5,  "food", { heal = 7 } },        -- Royal Tea
    { 21072,  10, "food", { sp = 4 } },          -- Smoked Sagefish
    { 5480,   15, "food", { str = 5 } },         -- Lean Venison
    { 2685,   15, "food", { str = 5 } },         -- Succulent Pork Ribs
    { 3664,   15, "food", { agi = 5 } },         -- Crocolisk Gumbo
    { 3727,   15, "food", { agi = 5 } },         -- Hot Lion Chops
    { 12209,  15, "food", { agi = 5 } },         -- Lean Wolf Steak
    { 1017,   15, "food", { agi = 5 } },         -- Seasoned Wolf Kabob
    { 3729,   15, "food", { sta = 5 } },         -- Soothing Turtle Bisque
    { 3666,   15, "food", { sta = 5 } },         -- Gooey Spider Cake
    { 5527,   15, "food", { sta = 5 } },         -- Goblin Deviled Clams
    { 12214,  15, "food", { sta = 5 } },         -- Mystery Stew
    { 3665,   15, "food", { sta = 5 } },         -- Curiously Tasty Omelet
    { 12210,  15, "food", { int = 5 } },         -- Roast Raptor
    { 249873, 15, "food", { spi = 5 } },         -- Mrrggl Smrrthle
    { 249867, 15, "food", { heal = 11 } },       -- Root Tea
    { 8364,   25, "food", { ap = 20 } },         -- Mithril Head Trout
    { 274976, 25, "food", { str = 10 } },        -- Plain Ol' Paletusk
    { 250074, 25, "food", { str = 10 } },        -- Bear Brisket
    { 20074,  25, "food", { agi = 10 } },        -- Heavy Crocolisk Stew
    { 13851,  25, "food", { agi = 10 } },        -- Hot Wolf Ribs
    { 3728,   25, "food", { agi = 10 } },        -- Tasty Lion Steak
    { 12215,  25, "food", { sta = 10 } },        -- Heavy Kodo Stew
    { 250078, 25, "food", { sta = 10 } },        -- Giant Scrambled Eggs
    { 6038,   25, "food", { sta = 10 } },        -- Giant Clam Scorcho
    { 250073, 25, "food", { int = 10 } },        -- Raging Raptor Ribs
    { 12216,  25, "food", { int = 10 } },        -- Spiced Chili Crab
    { 4457,   25, "food", { int = 10 } },        -- Barbecued Buzzard Wing
    { 249874, 25, "food", { spi = 10 } },        -- Calcified Smoothie
    { 249868, 25, "food", { heal = 22 } },       -- Triage Tea
    { 274971, 25, "food", { sp = 14 } },         -- Briny Seafood Stew
    { 13932,  35, "food", { ap = 40 } },         -- Poached Sunscale Salmon
    { 250065, 35, "food", { str = 15 } },        -- Savory Stag Sliders
    { 18045,  35, "food", { agi = 15 } },        -- Tender Wolf Steak
    { 12212,  35, "food", { agi = 15 } },        -- Jungle Stew
    { 17222,  35, "food", { sta = 15 } },        -- Spider Sausage
    { 16766,  35, "food", { sta = 15 } },        -- Undermine Clam Chowder
    { 12218,  35, "food", { sta = 15 } },        -- Monster Omelet
    { 250076, 35, "food", { int = 15 } },        -- Raptor Rouladen
    { 18254,  35, "food", { int = 15 } },        -- Runn Tum Tuber Surprise
    { 249875, 35, "food", { spi = 15 } },        -- Spicy Smoothie
    { 249869, 35, "food", { heal = 33 } },       -- Sunny Tea
    { 6887,   35, "food", { sp = 22 } },         -- Spotted Yellowtail
    { 13931,  35, "food", { sp = 22 } },         -- Nightfin Soup
    { 13928,  35, "food", { crit = 1 } },        -- Grilled Squid
    { 13929,  35, "food", { crit = 1 } },        -- Hot Smoked Bass
    { 16971,  40, "food", { sta = 12, spi = 12 } }, -- Clamlette Surprise
    { 286152, 35, "food", { armor = 150 } },     -- Plated Armorfish
    { 13934,  45, "food", { ap = 40 } },         -- Mightfish Steak
    { 250070, 45, "food", { str = 20 } },        -- Bear Bruscitti
    { 250071, 45, "food", { str = 20 } },        -- Steaming Stag Steak
    { 20452,  45, "food", { str = 20 } },        -- Smoked Desert Dumplings
    { 250069, 45, "food", { agi = 20 } },        -- Flank au Poivre
    { 250072, 45, "food", { agi = 20 } },        -- Swiftstrike Steak
    { 21023,  45, "food", { sta = 25 } },        -- Dirge's Kickin' Chimaerok Chops
    { 250075, 45, "food", { int = 20 } },        -- Prehistoric Pulled Raptor
    { 250067, 45, "food", { int = 20 } },        -- Bat Hachee
    { 250066, 45, "food", { int = 20 } },        -- Soaring Pamplona
    { 249876, 45, "food", { spi = 20 } },        -- Wicked Smoothie
    { 249870, 45, "food", { heal = 44 } },       -- Sage's Tea
    { 13935,  45, "food", { sp = 28 } },         -- Baked Salmon
    { 13933,  45, "food", { sp = 28 } },         -- Lobster Stew
    { 238638, 55, "food", { agi = 25, sta = 10 } }, -- Filet o' Flank

    -- elixirs
    { 247755, 0,  "elixir", { phys = 1 } },              -- Elixir of Minor Force
    { 247754, 0,  "elixir", { sp = 5 } },                -- Minor Arcane Elixir
    { 5997,   0,  "elixir", { armor = 50 } },            -- Elixir of Minor Defense
    { 2457,   2,  "elixir", { agi = 4 } },               -- Elixir of Minor Agility
    { 2458,   2,  "elixir", { health = 27 } },           -- Elixir of Minor Fortitude
    { 2454,   4,  "elixir", { str = 4 } },               -- Elixir of Minor Strength
    { 250330, 5,  "elixir", { heal = 10 } },             -- Minor Cleric's Elixir
    { 250339, 5,  "elixir", { mp5 = 3 } },               -- Minor Mageblood Elixir
    { 250344, 5,  "elixir", { spi = 3 } },               -- Elixir of Minor Spirit
    { 3382,   6,  "elixir", { hp5 = 2 } },               -- Minor Troll's Blood Elixir
    { 3383,   10, "elixir", { int = 3 } },               -- Elixir of Wisdom
    { 3388,   15, "elixir", { hp5 = 6 } },               -- Lesser Troll's Blood Elixir
    { 3389,   16, "elixir", { armor = 150 } },           -- Elixir of Lesser Defense
    { 3390,   18, "elixir", { agi = 8 } },               -- Elixir of Lesser Agility
    { 6373,   18, "elixir", { fire = 10 } },             -- Elixir of Fire Power
    { 3391,   20, "elixir", { str = 8 } },               -- Elixir of Ogre Strength
    { 3825,   25, "elixir", { health = 120 } },          -- Elixir of Lesser Fortitude
    { 250331, 25, "elixir", { heal = 20 } },             -- Lesser Cleric's Elixir
    { 250340, 25, "elixir", { mp5 = 6 } },               -- Lesser Mageblood Elixir
    { 250342, 25, "elixir", { sp = 15 } },               -- Lesser Arcane Elixir
    { 250345, 25, "elixir", { spi = 6 } },               -- Elixir of Lesser Spirit
    { 250353, 25, "elixir", { int = 6 } },               -- Elixir of Lesser Intellect
    { 3826,   26, "elixir", { hp5 = 12 } },              -- Troll's Blood Elixir
    { 8949,   27, "elixir", { agi = 15 } },              -- Elixir of Agility
    { 17708,  28, "elixir", { frost = 15 } },            -- Elixir of Frost Power
    { 8951,   29, "elixir", { armor = 250 } },           -- Elixir of Defense
    { 9155,   37, "elixir", { sp = 20 } },               -- Arcane Elixir
    { 9179,   37, "elixir", { int = 25 } },              -- Elixir of Greater Intellect
    { 9187,   38, "elixir", { agi = 25 } },              -- Elixir of Greater Agility
    { 13447,  38, "elixir", { int = 18, spi = 18 } },    -- Elixir of the Sages
    { 9264,   40, "elixir", { shadow = 40 } },           -- Elixir of Shadow Power
    { 20007,  40, "elixir", { mp5 = 12 } },              -- Mageblood Elixir
    { 21546,  40, "elixir", { holy = 40 } },             -- Elixir of Holy Power (paladin)
    { 13445,  43, "elixir", { armor = 450 } },           -- Elixir of Greater Defense
    { 12820,  45, "elixir", { ap = 35 } },               -- Winterfall Firewater
    { 13453,  45, "elixir", { str = 18, sta = 18 } },    -- Elixir of Brute Force
    { 250332, 45, "elixir", { heal = 30 } },             -- Cleric's Elixir
    { 250334, 45, "elixir", { health = 200 } },          -- Elixir of Fortitude
    { 250346, 45, "elixir", { spi = 10 } },              -- Elixir of Spirit
    { 13452,  46, "elixir", { agi = 25, crit = 2 } },    -- Elixir of the Mongoose
    { 13454,  47, "elixir", { sp = 35 } },               -- Greater Arcane Elixir
    { 9206,   48, "elixir", { str = 25 } },              -- Elixir of Greater Strength
    { 20004,  53, "elixir", { hp5 = 20 } },              -- Major Troll's Blood Elixir
    { 250329, 55, "elixir", { health = 400, armor = 500 } }, -- Elixir of the Phalanx
    { 250333, 55, "elixir", { heal = 40 } },             -- Greater Cleric's Elixir
    { 250335, 55, "elixir", { health = 400 } },          -- Elixir of Greater Fortitude
    { 250337, 55, "elixir", { int = 25, crit = 2 } },    -- Elixir of the Owl
    { 250341, 55, "elixir", { mp5 = 20 } },              -- Greater Mageblood Elixir
    { 250343, 55, "elixir", { nature = 40 } },           -- Elixir of Nature Power
    { 250347, 55, "elixir", { spi = 18 } },              -- Elixir of Greater Spirit
    { 250348, 55, "elixir", { spi = 25, crit = 2 } },    -- Elixir of the Whale
    { 250350, 55, "elixir", { str = 18, agi = 18 } },    -- Elixir of Ferocity
    { 250351, 55, "elixir", { str = 25 } },              -- Elixir of the Grizzly

    -- scrolls
    { 1181,  0,  "scroll", { spi = 3 } },      -- Scroll of Spirit
    { 3013,  0,  "scroll", { armor = 60 } },   -- Scroll of Protection
    { 955,   5,  "scroll", { int = 4 } },      -- Scroll of Intellect
    { 1180,  5,  "scroll", { sta = 4 } },      -- Scroll of Stamina
    { 954,   10, "scroll", { str = 5 } },      -- Scroll of Strength
    { 3012,  10, "scroll", { agi = 5 } },      -- Scroll of Agility
    { 1478,  15, "scroll", { armor = 120 } },  -- Scroll of Protection II
    { 1712,  15, "scroll", { spi = 7 } },      -- Scroll of Spirit II
    { 1711,  20, "scroll", { sta = 8 } },      -- Scroll of Stamina II
    { 2290,  20, "scroll", { int = 8 } },      -- Scroll of Intellect II
    { 1477,  25, "scroll", { agi = 9 } },      -- Scroll of Agility II
    { 2289,  25, "scroll", { str = 9 } },      -- Scroll of Strength II
    { 4421,  30, "scroll", { armor = 180 } },  -- Scroll of Protection III
    { 4424,  30, "scroll", { spi = 11 } },     -- Scroll of Spirit III
    { 4419,  35, "scroll", { int = 12 } },     -- Scroll of Intellect III
    { 4422,  35, "scroll", { sta = 12 } },     -- Scroll of Stamina III
    { 4425,  40, "scroll", { agi = 13 } },     -- Scroll of Agility III
    { 4426,  40, "scroll", { str = 13 } },     -- Scroll of Strength III
    { 10305, 45, "scroll", { armor = 240 } },  -- Scroll of Protection IV
    { 10306, 45, "scroll", { spi = 15 } },     -- Scroll of Spirit IV
    { 10307, 50, "scroll", { sta = 16 } },     -- Scroll of Stamina IV
    { 10308, 50, "scroll", { int = 16 } },     -- Scroll of Intellect IV
    { 10309, 55, "scroll", { agi = 17 } },     -- Scroll of Agility IV
    { 10310, 55, "scroll", { str = 17 } },     -- Scroll of Strength IV

    -- flasks (luxury only, level 50+)
    { 13510, 50, "flask", { health = 1200 } }, -- Flask of the Titans
    { 13512, 50, "flask", { sp = 150 } },      -- Flask of Supreme Power
    { 13511, 50, "flask", { mana = 2000 } },   -- Flask of Distilled Wisdom

    -- weapon buffs
    { 2862,  0,  "blade", { wdmg = 2 } },      -- Rough Sharpening Stone
    { 2863,  5,  "blade", { wdmg = 3 } },      -- Coarse Sharpening Stone
    { 2871,  15, "blade", { wdmg = 4 } },      -- Heavy Sharpening Stone
    { 7964,  25, "blade", { wdmg = 6 } },      -- Solid Sharpening Stone
    { 12404, 35, "blade", { wdmg = 8 } },      -- Dense Sharpening Stone
    { 18262, 50, "melee", { crit = 2 } },      -- Elemental Sharpening Stone (any melee weapon)
    { 3239,  0,  "blunt", { wdmg = 2 } },      -- Rough Weightstone
    { 3240,  5,  "blunt", { wdmg = 3 } },      -- Coarse Weightstone
    { 3241,  15, "blunt", { wdmg = 4 } },      -- Heavy Weightstone
    { 7965,  25, "blunt", { wdmg = 6 } },      -- Solid Weightstone
    { 12643, 35, "blunt", { wdmg = 8 } },      -- Dense Weightstone
    { 20744, 5,  "spelloil", { sp = 8, heal = 8 } },             -- Minor Wizard Oil
    { 20746, 30, "spelloil", { sp = 16, heal = 16 } },           -- Lesser Wizard Oil
    { 20750, 40, "spelloil", { sp = 24, heal = 24 } },           -- Wizard Oil
    { 20749, 45, "spelloil", { sp = 36, heal = 36, crit = 1 } }, -- Brilliant Wizard Oil
    { 20745, 20, "spelloil", { mp5 = 5, heal = 10 } },           -- Minor Mana Oil
    { 20747, 40, "spelloil", { mp5 = 10, heal = 20 } },          -- Lesser Mana Oil
    { 20748, 45, "spelloil", { mp5 = 15, heal = 30 } },          -- Brilliant Mana Oil
    { 6947,  20, "instant", { poison = 1 } },  -- Instant Poison
    { 6949,  28, "instant", { poison = 2 } },  -- Instant Poison II
    { 6950,  36, "instant", { poison = 3 } },  -- Instant Poison III
    { 8926,  44, "instant", { poison = 4 } },  -- Instant Poison IV
    { 8927,  52, "instant", { poison = 5 } },  -- Instant Poison V
    { 8928,  60, "instant", { poison = 6 } },  -- Instant Poison VI
    { 2892,  30, "deadly", { poison = 1 } },   -- Deadly Poison
    { 2893,  38, "deadly", { poison = 2 } },   -- Deadly Poison II
    { 8984,  46, "deadly", { poison = 3 } },   -- Deadly Poison III
    { 8985,  54, "deadly", { poison = 4 } },   -- Deadly Poison IV
    { 20844, 60, "deadly", { poison = 5 } },   -- Deadly Poison V
}

------------------------------------------------------------------------ roles
-- weights: how much a point of each stat is worth to the role (our own rough numbers, only used
-- to compare items: food choice and ties). lines: the stats each tier fills, in priority order.
local ROLES = {
    melee_str = {
        weights = { str = 2, agi = 1, ap = 1, crit = 20, wdmg = 5, phys = 4, sta = 0.5, health = 0.05, armor = 0.02, hp5 = 1 },
        core = { "str", "agi" }, extra = { "ap", "sta" }, luxury = { "health", "hp5", "armor" },
        flask = 13510, weapon = "melee",
    },
    melee_agi = {
        weights = { agi = 2, str = 1, ap = 1, crit = 20, wdmg = 5, phys = 4, sta = 0.5, health = 0.05, armor = 0.02, hp5 = 1 },
        core = { "agi", "str" }, extra = { "ap", "sta" }, luxury = { "health", "hp5", "armor" },
        flask = 13510, weapon = "melee",
    },
    ranged = {
        weights = { agi = 2, crit = 20, int = 0.4, sta = 0.5, health = 0.05, hp5 = 1, mp5 = 1 },
        core = { "agi" }, extra = { "int", "sta" }, luxury = { "health", "hp5", "mp5" },
        flask = 13510,
    },
    caster = {
        weights = { sp = 1, school = 1, int = 0.5, spi = 0.2, crit = 10, mp5 = 1, sta = 0.3, health = 0.03, mana = 0.02 },
        core = { "sp", "int" }, extra = { "school", "spi", "mp5" }, luxury = { "sta", "health" },
        flask = 13512, weapon = "caster",
    },
    healer = {
        weights = { heal = 1, int = 0.6, mp5 = 2, spi = 0.4, crit = 5, sta = 0.3, health = 0.03, mana = 0.02 },
        core = { "heal", "int" }, extra = { "mp5", "spi" }, luxury = { "sta", "health" },
        flask = 13511, weapon = "healer",
    },
    tank = {
        weights = { sta = 1.5, armor = 0.1, health = 0.1, hp5 = 1, agi = 0.8, str = 0.6, ap = 0.2, wdmg = 2, crit = 5 },
        core = { "sta", "armor" }, extra = { "health", "str", "agi" }, luxury = { "hp5" },
        flask = 13510, weapon = "melee",
    },
}

-- specs per class: { key, label, role, school (caster damage school), extra (class item at max+) }
local SPECS = {
    WARRIOR = { { "arms", "Arms / Fury", "melee_str" }, { "prot", "Protection", "tank" } },
    PALADIN = { { "holy", "Holy", "healer" },
                { "prot", "Protection", "tank", nil, 21546 },
                { "ret", "Retribution", "melee_str", nil, 21546 } },
    ROGUE   = { { "dps", "All specs", "melee_agi", nil, nil, "poisons" } },
    HUNTER  = { { "dps", "All specs", "ranged" } },
    SHAMAN  = { { "ele", "Elemental", "caster", "nature" }, { "enh", "Enhancement", "melee_str" },
                { "resto", "Restoration", "healer" } },
    DRUID   = { { "feral", "Feral DPS", "melee_agi" }, { "bear", "Feral Tank", "tank" },
                { "balance", "Balance", "caster", "nature" }, { "resto", "Restoration", "healer" } },
    PRIEST  = { { "heal", "Discipline / Holy", "healer" }, { "shadow", "Shadow", "caster", "shadow" } },
    MAGE    = { { "fire", "Fire", "caster", "fire" }, { "frost", "Frost", "caster", "frost" },
                { "arcane", "Arcane", "caster" } },
    WARLOCK = { { "dps", "All specs", "caster", "shadow" } },
}

local CLASS_ORDER = { "WARRIOR", "PALADIN", "ROGUE", "HUNTER", "SHAMAN", "DRUID", "PRIEST", "MAGE", "WARLOCK" }

BS.PRESET_TIERS = { "budget", "value", "max", "luxury" }
BS.PRESET_TIER_LABEL = { budget = "Budget", value = "Best value", max = "Max", luxury = "Luxury" }
BS.PRESET_CLASSES = CLASS_ORDER

function BS:PresetSpecs(class)
    local list = {}
    for _, s in ipairs(SPECS[class] or {}) do list[#list + 1] = { key = s[1], label = s[2] } end
    return list
end

------------------------------------------------------------------------ building a preset
local STAT_LABEL = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Attack power", sp = "Spell damage", heal = "Healing", mp5 = "Mana regen", hp5 = "Health regen",
    armor = "Armor", health = "Health", fire = "Fire damage", frost = "Frost damage",
    shadow = "Shadow damage", nature = "Nature damage", holy = "Holy (paladin)",
    wdmg = "Weapon damage", phys = "Physical damage", mana = "Mana",
}

local function score(row, weights, school)
    local total = 0
    for stat, amount in pairs(row[4]) do
        local key = (stat == school) and "school" or stat
        total = total + (weights[key] or 0) * amount
    end
    return total
end

-- Between items that do exactly the same job, the one that costs less on the auction house
-- (Auctionator or TSM price). Without prices, the later one in the catalog wins, so each group
-- of equivalents lists its usual pick last.
local function cheaper(a, b)
    local pa, pb = BS.PriceOf and BS:PriceOf(a[1]), BS.PriceOf and BS:PriceOf(b[1])
    if pa and pb then return pb <= pa and b or a end
    if pa then return a end
    return b
end

-- best row of the given categories usable at `level` (highest score; ties go to `cheaper`)
local function bestOf(cats, level, weights, school)
    local best, bestScore
    for _, row in ipairs(CATALOG) do
        if cats[row[3]] and row[2] <= level then
            local s = score(row, weights, school)
            if not best or s > bestScore then best, bestScore = row, s
            elseif s == bestScore then best = cheaper(best, row) end
        end
    end
    return best
end

------------------------------------------------------------------------ upgrades
-- "There is something stronger for your level": for an item of the catalog, the best item of the
-- same kind (food for food, elixir for elixir, scroll for scroll, stone for the same stone...)
-- that gives at least as much of every stat the item gives, and more of one. Flasks and the
-- Elemental Sharpening Stone have nothing comparable, so they never get an upgrade.
local UPGRADE_KINDS = { food = true, elixir = true, scroll = true, blade = true, blunt = true,
                        spelloil = true, instant = true, deadly = true }
local byId
local function catalogRow(itemId)
    if not byId then
        byId = {}
        for _, row in ipairs(CATALOG) do byId[row[1]] = row end
    end
    return byId[itemId]
end

-- "+8 Agility, +2% crit"
local function effectText(stats)
    local parts = {}
    for stat, amount in pairs(stats) do
        if stat == "crit" then parts[#parts + 1] = ("+%d%% crit"):format(amount)
        elseif stat == "poison" then parts[#parts + 1] = "rank " .. amount
        else parts[#parts + 1] = ("+%d %s"):format(amount, STAT_LABEL[stat] or stat) end
    end
    table.sort(parts)
    return table.concat(parts, ", ")
end

-- Returns upgradeID, effect text, required level; nil when the item is the best of its kind for
-- `level` (default: yours) or isn't in the catalog.
function BS:UpgradeFor(itemId, level)
    local own = catalogRow(itemId)
    if not own or not UPGRADE_KINDS[own[3]] then return nil end
    level = level or UnitLevel("player") or 60
    local best, bestGain
    for _, row in ipairs(CATALOG) do
        if row[3] == own[3] and row ~= own and row[2] <= level then
            local gain = 0
            for stat, amount in pairs(own[4]) do
                local v = row[4][stat] or 0
                if v < amount then gain = nil break end
                gain = gain + (v - amount) / amount      -- how much stronger, relative to yours
            end
            if gain and gain > 0 then
                if not best or gain > bestGain then best, bestGain = row, gain
                elseif gain == bestGain then best = cheaper(best, row) end
            end
        end
    end
    if best then return best[1], effectText(best[4]), best[2] end
end

-- Elixirs and scrolls that raise the same stat don't add up (the presets never pick two), so of
-- two on your list the stronger one is enough. True when item `strong` gives at least as much of
-- every stat item `weak` gives (Elixir of Lesser Agility +8 covers Scroll of Agility +5); the
-- second value is true when it gives more of one.
local STAT_KINDS = { elixir = true, scroll = true }

function BS:Covers(strongId, weakId)
    if strongId == weakId then return false end
    local strong, weak = catalogRow(strongId), catalogRow(weakId)
    if not (strong and weak and STAT_KINDS[strong[3]] and STAT_KINDS[weak[3]]) then return false end
    local more = false
    for stat, amount in pairs(weak[4]) do
        local other = strong[4][stat]
        if not other or other < amount then return false end
        if other > amount then more = true end
    end
    return true, more
end

-- the item on your list that is stronger than this one for the same stat(s), if any
function BS:StrongerOnList(entry)
    if not entry or entry.type ~= "buff" or not entry.id then return nil end
    for _, other in ipairs(self:Entries()) do
        if other.type == "buff" and other.id then
            local covers, more = self:Covers(other.id, entry.id)
            if covers and more then return other end
        end
    end
end

-- level needed to use an item of the catalog (0 when it isn't there)
function BS:RequiredLevel(itemId)
    local row = catalogRow(itemId)
    return row and row[2] or 0
end

function BS:EffectOf(itemId)
    local row = catalogRow(itemId)
    return row and effectText(row[4]) or nil
end

-- "blade" or "blunt" for the weapon in a hand, nil when it isn't a melee weapon
local BLADE = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }
local BLUNT = { [4] = true, [5] = true, [10] = true, [13] = true }
local function edgeOf(invSlot)
    local id = GetInventoryItemID("player", invSlot)
    if not id then return nil end
    local classID, subID = BS.Item.ClassOf(id)
    if classID ~= 2 then return nil end
    if BLADE[subID] then return "blade" end
    if BLUNT[subID] then return "blunt" end
end

-- Returns a list of { id =, type =, line = } for one preset.
-- class/specKey: from BS:PresetSpecs; level 1-60; tier: budget | value | max | luxury.
function BS:BuildPreset(class, specKey, level, tier)
    local spec
    for _, s in ipairs(SPECS[class] or {}) do if s[1] == specKey then spec = s end end
    if not spec then return {} end
    local role = ROLES[spec[3]]
    local school, classItem, special = spec[4], spec[5], spec[6]
    local weights = role.weights
    local out, used, covered = {}, {}, {}

    local function add(row, entryType, line)
        if not row or used[row[1]] then return end
        used[row[1]] = true
        out[#out + 1] = { id = row[1], type = entryType, line = line, req = row[2] }
        if entryType == "buff" then for stat in pairs(row[4]) do covered[stat] = true end end
    end

    -- food
    add(bestOf({ food = true }, level, weights, school), "food", "Food")

    -- weapon buffs (the same item may go on both hands, so no duplicate check here)
    local function weapon(row, hand, line)
        if row then out[#out + 1] = { id = row[1], type = hand, line = line, req = row[2] } end
    end
    if special == "poisons" then
        local byRank = { poison = 1 }
        weapon(bestOf({ instant = true }, level, byRank), "mh", "Main hand poison")
        weapon(bestOf({ deadly = true }, level, byRank) or bestOf({ instant = true }, level, byRank),
            "oh", "Off hand poison")
    elseif role.weapon == "melee" then
        -- main hand: the stone for the weapon you hold (sharpening stone if none is equipped);
        -- off hand: only when you hold a melee weapon there
        weapon(bestOf({ [edgeOf(16) or "blade"] = true, melee = true }, level, weights, school), "mh", "Main hand stone")
        local offEdge = edgeOf(17)
        if offEdge then weapon(bestOf({ [offEdge] = true, melee = true }, level, weights, school), "oh", "Off hand stone") end
    elseif role.weapon == "caster" or role.weapon == "healer" then
        weapon(bestOf({ spelloil = true }, level, weights, school), "mh", "Weapon oil")
    end

    -- stat lines: one elixir or scroll per stat, never two raising the same stat
    local function fill(stat)
        local key = (stat == "school") and school or stat
        if not key or covered[key] then return end
        local best, bestValue, bestScore
        for _, row in ipairs(CATALOG) do
            if (row[3] == "elixir" or row[3] == "scroll") and row[2] <= level and row[4][key] and not used[row[1]] then
                local clash = false
                for other in pairs(row[4]) do if covered[other] then clash = true end end
                if not clash then
                    local v, s = row[4][key], score(row, weights, school)
                    if not best or v > bestValue or (v == bestValue and s > bestScore) then
                        best, bestValue, bestScore = row, v, s
                    elseif v == bestValue and s == bestScore then
                        best = cheaper(best, row)
                    end
                end
            end
        end
        add(best, "buff", STAT_LABEL[key] or key)
    end

    local lines = {}
    local function take(list, n)
        for i = 1, math.min(n or #list, #list) do lines[#lines + 1] = list[i] end
    end
    if tier == "budget" then take(role.core, 1)
    else
        take(role.core)
        if tier == "max" or tier == "luxury" then take(role.extra) end
        if tier == "luxury" then take(role.luxury) end
    end
    for _, stat in ipairs(lines) do fill(stat) end

    if (tier == "max" or tier == "luxury") and classItem then
        for _, row in ipairs(CATALOG) do
            if row[1] == classItem and row[2] <= level then add(row, "buff", "Class elixir") end
        end
    end
    if tier == "luxury" and level >= 50 and role.flask then
        for _, row in ipairs(CATALOG) do
            if row[1] == role.flask then add(row, "buff", "Flask") end
        end
    end
    return out
end
