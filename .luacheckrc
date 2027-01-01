-- luacheck config for BuffSentinel (WoW addon, Lua 5.1)
-- run: luacheck .
std = "lua51"
max_line_length = 140
codes = true

exclude_files = { ".luacheckrc", "tests/**" }

ignore = {
    "212/self",   -- methods often don't use self
    "432/self",   -- callbacks inside methods take their own self
}

-- globals the addon defines
globals = {
    "BuffSentinelDB",
    "BuffSentinelCharDB",
    "SLASH_BUFFSENTINEL1",
    "SLASH_BUFFSENTINEL2",
    "BINDING_HEADER_BUFFSENTINEL",
    "SlashCmdList",
}

-- WoW API and other addons' APIs the addon reads
read_globals = {
    -- frames and UI
    "CreateFrame", "CreateFont", "CreateColor", "UIParent", "WorldFrame", "GameTooltip", "GameTooltip_Hide", "GameFontNormal",
    "CLASS_ICON_TCOORDS", "Minimap", "GetCursorPosition", "time",
    "DEFAULT_CHAT_FRAME", "UISpecialFrames", "hooksecurefunc",
    -- units, combat, input
    "UnitClass", "UnitLevel", "UnitBuff", "UnitIsDeadOrGhost", "InCombatLockdown",
    "IsControlKeyDown", "IsShiftKeyDown", "IsModifierKeyDown", "SecureHandlerSetFrameRef", "IsInInstance", "GetTime", "GetCursorInfo", "ClearCursor",
    -- items, spells, containers
    "C_Item", "C_Spell", "C_Container", "C_UnitAuras", "C_TooltipInfo", "C_Timer", "C_AddOns",
    "GetItemCount", "GetItemIcon", "GetItemInfo", "GetItemInfoInstant", "GetItemSpell", "GetSpellInfo",
    "GetContainerItemID", "GetContainerNumSlots", "GetInventoryItemID", "GetWeaponEnchantInfo",
    "GetAddOnMetadata", "NUM_BAG_SLOTS",
    -- clean up: vendor and mailbox
    "UnitName", "GetContainerItemInfo", "UseContainerItem", "PickupContainerItem", "ClickSendMailItemButton",
    "HasSendMailItem", "SendMailNameEditBox", "MailFrameTab2", "ATTACHMENTS_MAX_SEND", "ITEM_CONJURED",
    -- constants and helpers
    "LOCALIZED_CLASS_NAMES_MALE", "RAID_CLASS_COLORS", "tinsert", "wipe", "issecretvalue",
    -- optional addons
    "Auctionator", "TSM_API",
}
