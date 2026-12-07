std = "lua51"
max_line_length = 140
codes = true
exclude_files = { ".release/", "Libs/" }
ignore = {
    "212/self", -- unused self in methods
}

-- Generated data files: long lines are expected.
files["Data/"] = { max_line_length = false }

globals = {
    "ForeverGuidesDB",
    "ForeverGuidesCharDB",
    "SLASH_FOREVERGUIDES1",
    "SLASH_FOREVERGUIDES2",
    "SlashCmdList",
    "ForeverGuides_OnAddonCompartmentClick",
    "UISpecialFrames",
}

read_globals = {
    -- Lua extensions in the WoW client
    "wipe", "tinsert", "tremove", "strsplit", "geterrorhandler",
    -- API
    "C_AddOns", "LibStub", "C_TooltipInfo", "C_ClassColor", "RAID_CLASS_COLORS", "WorldFrame", "ITEM_SPELL_TRIGGER_ONEQUIP", "LOCALIZED_CLASS_NAMES_MALE", "C_ClassTalents", "C_Traits", "C_EventUtils", "C_Item", "C_Spell", "C_Timer", "Enum", "Settings", "TooltipDataProcessor",
    "CreateFont", "STANDARD_TEXT_FONT", "CreateFrame", "GetAddOnMetadata", "GetInstanceInfo", "GetInventoryItemID", "GetInventoryItemLink",
    "GetInventoryItemTexture", "GetItemCount", "GetItemInfo", "GetItemInfoInstant", "GetItemStats", "GetNumTalentTabs",
    "GetSpellLink", "GetSpellTexture", "GetItemIcon", "GetTalentTabInfo", "IsModifiedClick", "UnitClass", "UnitFactionGroup",
    -- FrameXML
    "DEFAULT_CHAT_FRAME", "GameTooltip", "GameTooltip_Hide", "ItemRefTooltip", "ShoppingTooltip1",
    "ShoppingTooltip2", "UIParent", "ITEM_QUALITY_COLORS", "HandleModifiedItemClick", "ChatEdit_InsertLink",
    "InterfaceOptions_AddCategory", "InterfaceOptionsFrame_OpenToCategory",
    "INVSLOT_HEAD", "INVSLOT_NECK", "INVSLOT_SHOULDER", "INVSLOT_BACK", "INVSLOT_CHEST", "INVSLOT_WRIST",
    "INVSLOT_HAND", "INVSLOT_WAIST", "INVSLOT_LEGS", "INVSLOT_FEET", "INVSLOT_FINGER1", "INVSLOT_FINGER2",
    "INVSLOT_TRINKET1", "INVSLOT_TRINKET2", "INVSLOT_MAINHAND", "INVSLOT_OFFHAND", "INVSLOT_RANGED",
}
