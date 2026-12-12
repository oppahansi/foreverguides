-- English strings. Other locales can override keys in their own file; a missing key shows the key itself.
local _, ns = ...

local L = setmetatable({}, {
    __index = function(t, key)
        rawset(t, key, key)
        return key
    end,
})
ns.L = L

-- Keys are the English text, so only strings with formatting or a different wording need entries here.
L["SLASH_HELP"] = "Commands: /fg (window), /fg options, /fg gear | talents | rotation | enchants | consumables"
    .. " | dungeons | legacy, /fg spec <key|auto>, /fg raid | preraid (gear lists), /fg check (gear summary),"
    .. " /fg dungeon (upgrades here),"
    .. " /fg ep <item link> (how an item's EP is estimated)"
L["NO_DATA"] = "There is no guide data for your class."
L["SPEC_SET"] = "Spec set to %s."
L["SPEC_AUTO"] = "Spec follows your talents (now: %s)."
L["SPEC_UNKNOWN"] = "Unknown spec '%s'. Choose one of: %s"
L["DUNGEON_UPGRADES"] = "%s: %d upgrade(s) for %s"
L["DUNGEON_NONE"] = "%s: no upgrades for %s."
L["NOT_IN_DUNGEON"] = "You are not in a dungeon or raid from the guide."
L["PHASE_SET_RAID"] = "Showing the raid gear lists (Hyjal Summit, The Barrow Deeps, Onyxia's Lair)."
L["PHASE_SET_PRE"] = "Showing the pre-raid gear lists."
L["RAID_LIST_NOTE"] = "Raid list: Hyjal Summit, The Barrow Deeps and Onyxia's Lair loot, Watchers rings and crafts that"
    .. " need Hyjal materials are allowed. Enchants, talents and rotation are the same as the pre-raid list."
L["RAID_LISTS_TIP"] = "Hyjal Summit, The Barrow Deeps and Onyxia's Lair loot, for the gear check, tooltips, pages and"
    .. " the dungeon helper. Specs without a raid list keep their pre-raid list."
L["NO_RAID_LIST"] = "This list has no raid version. Showing the pre-raid list."
L["NO_RAID_LIST_OTHER"] = "This list has no raid version; the raid list is %s. Showing the pre-raid list."
L["RAID_DROPS_NOTE"] = "Raid list: dungeons show only the drops that made the raid lists. Raid bosses come from the"
    .. " sources the website names; items whose boss is not known yet are left out."
L["GEAR_SUMMARY"] = "%s: %d of %d slots BiS, %d listed, %d off-list, %d empty."
L["RANK_N"] = "#%d"
L["LATER_WHEN"] = "Not out yet in WoW Forever (%s)."
L["ROTATION_NOTE"] =
    "Top to bottom: use the first action whose condition is true. Grey text is the condition; hover a step for the long ones."
L["EP_USAGE"] = "Usage: /fg ep <shift-click an item>"
L["EP_NOT_CACHED"] = "The client has not loaded that item yet. Try again in a moment."
