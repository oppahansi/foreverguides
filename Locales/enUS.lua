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
    .. " | dungeons | legacy, /fg spec <key|auto>, /fg check (gear summary), /fg dungeon (upgrades here),"
    .. " /fg ep <item link> (how an item's EP is estimated)"
L["NO_DATA"] = "There is no guide data for your class."
L["SPEC_SET"] = "Spec set to %s."
L["SPEC_AUTO"] = "Spec follows your talents (now: %s)."
L["SPEC_UNKNOWN"] = "Unknown spec '%s'. Choose one of: %s"
L["DUNGEON_UPGRADES"] = "%s: %d upgrade(s) for %s"
L["DUNGEON_NONE"] = "%s: no upgrades for %s."
L["NOT_IN_DUNGEON"] = "You are not in a dungeon from the guide."
L["GEAR_SUMMARY"] = "%s: %d of %d slots BiS, %d listed, %d off-list, %d empty."
L["RANK_N"] = "#%d"
L["LATER_WHEN"] = "Not out yet in WoW Forever (%s)."
L["ROTATION_NOTE"] =
    "Top to bottom: use the first action whose condition is true. Grey text is the condition; hover a step for the long ones."
L["EP_USAGE"] = "Usage: /fg ep <shift-click an item>"
L["EP_NOT_CACHED"] = "The client has not loaded that item yet. Try again in a moment."
