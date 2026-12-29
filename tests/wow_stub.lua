-- Minimal stand-ins for the WoW API, enough to load BuffSentinel's files outside the game
-- and exercise its logic. Not a full emulation: frames accept any method call and do nothing.

local stub = { chat = {}, items = {}, bags = {}, auras = {}, class = { "Druid", "DRUID" }, level = 60,
               known = {}, combat = false, time = 1000 }

-- frames: every method exists; scripts and events are remembered so tests can fire them
local frameMeta = {}
frameMeta.__index = function(self, key)
    return function(f, ...)
        if key == "SetScript" then
            local name, fn = ...
            rawset(f, "_scripts", rawget(f, "_scripts") or {})
            f._scripts[name] = fn
        elseif key == "RegisterEvent" or key == "RegisterUnitEvent" then
            rawset(f, "_events", rawget(f, "_events") or {})
            f._events[(...)] = true
        elseif key == "IsShown" or key == "IsEnabled" or key == "IsMouseOver" then
            return false
        elseif key == "GetWidth" or key == "GetHeight" or key == "GetVerticalScroll" or key == "GetStringWidth"
            or key == "GetStringHeight" then
            return 100
        elseif key == "GetName" then
            return rawget(f, "_name")
        elseif key == "GetPoint" then
            return "CENTER", nil, "CENTER", 0, 0
        elseif key:find("^Create") then
            return setmetatable({}, frameMeta)
        end
        return nil
    end
end
stub.frames = {}
function CreateFrame(_, name)
    local f = setmetatable({ _name = name }, frameMeta)
    stub.frames[#stub.frames + 1] = f
    if name then _G[name] = f end
    return f
end

-- run one OnUpdate on the event frames (the addon's timer tick)
function stub.tick(elapsed)
    for _, f in ipairs(stub.frames) do
        if rawget(f, "_events") and f._scripts and f._scripts.OnUpdate then
            f._scripts.OnUpdate(f, elapsed)
        end
    end
end

-- fire an event on every frame that registered it
function stub.fire(event, ...)
    for _, f in ipairs(stub.frames) do
        if rawget(f, "_events") and f._events[event] and f._scripts and f._scripts.OnEvent then
            f._scripts.OnEvent(f, event, ...)
        end
    end
end

function CreateFont(name)
    local f = setmetatable({}, frameMeta)
    if name then _G[name] = f end
    return f
end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
CLASS_ICON_TCOORDS = { DRUID = { 0.74, 0.98, 0, 0.25 } }

UIParent = CreateFrame("Frame", "UIParent")
WorldFrame = CreateFrame("Frame", "WorldFrame")
Minimap = CreateFrame("Frame", "Minimap")
GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
GameFontNormal = setmetatable({ GetFont = function() return "Fonts\\FRIZQT__.TTF", 12 end }, frameMeta)
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) stub.chat[#stub.chat + 1] = msg end }
UISpecialFrames = {}
SlashCmdList = {}
NUM_BAG_SLOTS = 4
LOCALIZED_CLASS_NAMES_MALE = { DRUID = "Druid", WARRIOR = "Warrior", MAGE = "Mage" }
RAID_CLASS_COLORS = {}
function GameTooltip_Hide() end
function hooksecurefunc() end
tinsert = table.insert
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
unpack = unpack or table.unpack

function GetTime() return stub.time end
stub.clock = 100000                                  -- time(): seconds, like os.time()
function time() return stub.clock end
function GetCursorPosition() return 0, 0 end
function InCombatLockdown() return stub.combat end
function IsControlKeyDown() return false end
function IsShiftKeyDown() return false end
function IsModifierKeyDown() return false end
function IsInInstance() return false end
function GetCursorInfo() end
function ClearCursor() end
function UnitClass() return stub.class[1], stub.class[2] end
function UnitLevel() return stub.level end
function UnitIsDeadOrGhost() return false end
function GetInventoryItemID() return nil end
-- weapon enchants: stub.weapon = { mh = seconds left or nil, oh = ... }; stub.weaponsHidden = true
-- answers with secret values, as Forever may in combat
stub.weapon = {}
stub.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
function issecretvalue(v) return v == stub.SECRET end
function GetWeaponEnchantInfo()
    if stub.weaponsHidden then
        return stub.SECRET, stub.SECRET, 0, 0, stub.SECRET, stub.SECRET, 0, 0
    end
    local mh, oh = stub.weapon.mh, stub.weapon.oh
    return mh ~= nil, (mh or 0) * 1000, 0, 0, oh ~= nil, (oh or 0) * 1000, 0, 0
end

C_Timer = { After = function(_, fn) fn() end }

-- items: stub.items[id] = { name =, icon =, classID =, subClassID =, spell =, spellId = }
C_Item = {
    GetItemNameByID = function(id) return stub.items[id] and stub.items[id].name end,
    GetItemIconByID = function(id) return stub.items[id] and stub.items[id].icon or 134400 end,
    GetItemCount = function(id) return stub.bags[id] or 0 end,
    GetItemSpell = function(id) local i = stub.items[id] if i and i.spell then return i.spell, i.spellId end end,
    GetItemInfoInstant = function(id)
        local i = stub.items[id] or {}
        return id, nil, nil, nil, i.icon, i.classID, i.subClassID
    end,
    RequestLoadItemDataByID = function() end,
}
-- spells you know: stub.known[name] = { id, icon }
C_Spell = {
    GetSpellInfo = function(name)
        local s = stub.known[name]
        if s then return { name = name, spellID = s[1], iconID = s[2] } end
    end,
    GetSpellName = function(id)
        for name, s in pairs(stub.known) do if s[1] == id then return name end end
    end,
}
C_UnitAuras = {
    GetAuraDataByIndex = function(_, index)
        if stub.aurasHidden then error("hidden in combat") end   -- how Forever answers in combat
        return stub.auras[index]
    end,
}
C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemID = function() end,
}
C_AddOns = { GetAddOnMetadata = function() return "test" end }

return stub
