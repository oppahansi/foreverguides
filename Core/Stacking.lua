-- Which consumables do not stack with each other.
--
-- Rules from the guides' notes (WoW Forever: a flask replaces your elixirs, and only the strongest
-- elixir source of each stat counts; Juju Power and Juju Might count as elixirs) and from the game
-- (one Blasted Lands buff, one Well Fed food, one weapon enhancement per weapon, shared potion and
-- rune cooldowns). Items are matched by id; add new guide items here when the data gains them.
local _, ns = ...

local L = ns.L

local Stacking = {}
ns.Stacking = Stacking

local FLASKS = {
    [13511] = true, -- Flask of Distilled Wisdom
    [13512] = true, -- Flask of Supreme Power
    [274274] = true, -- Flask of Natural Aggression
    [274275] = true, -- Flask of Natural Precision
}

-- Elixir -> the stats it gives. Two elixirs that share a stat do not both count.
local ELIXIRS = {
    [13452] = { "Agility", "crit" }, -- Elixir of the Mongoose
    [250328] = { "Agility", "crit" }, -- Elixir of Cunning
    [9206] = { "Strength" }, -- Elixir of Greater Strength
    [250351] = { "Strength" }, -- Elixir of the Grizzly
    [12451] = { "Strength" }, -- Juju Power
    [12460] = { "attack power" }, -- Juju Might
    [13454] = { "spell power" }, -- Greater Arcane Elixir
    [250342] = { "spell power" }, -- Lesser Arcane Elixir
    [6373] = { "fire damage" }, -- Elixir of Fire Power
    [17708] = { "frost damage" }, -- Elixir of Frost Power
    [9264] = { "shadow damage" }, -- Elixir of Shadow Power
    [21546] = { "holy damage" }, -- Elixir of Holy Power
    [250343] = { "nature damage" }, -- Elixir of Nature Power
    [9179] = { "Intellect" }, -- Elixir of Greater Intellect
    [3383] = { "Intellect" }, -- Elixir of Wisdom
    [13447] = { "Intellect", "Spirit" }, -- Elixir of the Sages
    [250337] = { "Intellect", "Spirit" }, -- Elixir of the Owl
    [250348] = { "Spirit" }, -- Elixir of the Whale
    [20007] = { "mana regeneration" }, -- Mageblood Elixir
    [250341] = { "mana regeneration" }, -- Greater Mageblood Elixir
    [250333] = { "healing" }, -- Greater Cleric's Elixir
    [13445] = { "armor" }, -- Elixir of Greater Defense
    [250329] = { "armor" }, -- Elixir of the Phalanx
    [250335] = { "health" }, -- Elixir of Greater Fortitude
}

-- Groups where only one item works at a time (or the items share a cooldown).
local GROUPS = {
    blasted = {
        tag = "Blasted Lands",
        rule = "Only one Blasted Lands buff at a time",
        ids = { 8410, 8411, 8412, 8423 },
    },
    food = {
        tag = "Well Fed",
        rule = "Only one Well Fed food buff at a time",
        ids = { 13931, 13935, 18254, 20452, 21023, 21217, 249870, 250066, 250072 },
    },
    drink = {
        tag = "Drink",
        rule = "Gordok Green Grog and Rumsey Rum give the same buff",
        ids = { 17048, 18269 },
    },
    potion = {
        tag = "Potion",
        rule = "Potions share one cooldown",
        ids = { 13442, 13444, 13446, 13455, 18841, 250937, 250943 },
    },
    rune = {
        tag = "Rune",
        rule = "Runes share one cooldown",
        ids = { 12662, 20520 },
    },
    weapon = {
        tag = "Weapon",
        rule = "One stone, oil, poison or firestone per weapon (a new one replaces it)",
        ids = {
            3241,
            3824,
            8928,
            8985,
            12404,
            12643,
            13701,
            18262,
            20744,
            20745,
            20746,
            20747,
            20748,
            20749,
            20750,
            20844,
            277502,
        },
    },
    quiver = {
        tag = "Quiver",
        rule = "Only one quiver or ammo pouch",
        -- Ribbly's Quiver/Bandolier, Heavy Quiver, Quickdraw Quiver, Thick Leather Ammo Pouch,
        -- Harpy Hide Quiver, Gnoll Skin Bandolier
        ids = { 2662, 2663, 7371, 8217, 8218, 19319, 19320 },
    },
    ammo = {
        tag = "Ammo",
        rule = "One kind of ammo at a time: arrows for a bow or crossbow, bullets for a gun",
        -- Doomshot, Miniature Cannon Balls, Thorium Headed Arrow, Thorium Shells
        ids = { 12654, 13377, 18042, 15997 },
    },
}

local GROUP_ORDER = { "blasted", "food", "drink", "potion", "rune", "weapon", "quiver", "ammo" }

local groupOf = {}
for key, group in pairs(GROUPS) do
    for _, id in ipairs(group.ids) do
        groupOf[id] = key
    end
end

-- Short tag for an item row, e.g. "Elixir: Agility, crit", or nil if it stacks with everything.
function Stacking:Tag(id)
    if FLASKS[id] then
        return L["Flask"]
    end
    local stats = ELIXIRS[id]
    if stats then
        return L["Elixir"] .. ": " .. table.concat(stats, ", ")
    end
    local key = groupOf[id]
    return key and L[GROUPS[key].tag]
end

local function NameList(items)
    local names = {}
    for i, item in ipairs(items) do
        names[i] = item.name
    end
    return table.concat(names, ", ")
end

-- The stacking rules that matter for a list of consumables: { { rule = text, names = "A, B" } }.
-- items: { { id, name } }, may contain the same item twice (it is counted once).
function Stacking:Conflicts(items)
    local seen, unique = {}, {}
    for _, item in ipairs(items) do
        if item.id and not seen[item.id] then
            seen[item.id] = true
            unique[#unique + 1] = item
        end
    end

    local result = {}
    local flasks, elixirs, byStat, statOrder = {}, {}, {}, {}
    local byGroup = {}
    for _, item in ipairs(unique) do
        if FLASKS[item.id] then
            flasks[#flasks + 1] = item
        elseif ELIXIRS[item.id] then
            elixirs[#elixirs + 1] = item
            for _, stat in ipairs(ELIXIRS[item.id]) do
                if not byStat[stat] then
                    byStat[stat] = {}
                    statOrder[#statOrder + 1] = stat
                end
                table.insert(byStat[stat], item)
            end
        elseif groupOf[item.id] then
            local key = groupOf[item.id]
            byGroup[key] = byGroup[key] or {}
            table.insert(byGroup[key], item)
        end
    end

    if #flasks > 1 then
        result[#result + 1] = { rule = L["Only one flask"], names = NameList(flasks) }
    end
    if #flasks > 0 and #elixirs > 0 then
        result[#result + 1] = {
            rule = L["A flask replaces your elixirs"],
            names = NameList(flasks) .. "  " .. L["vs."] .. "  " .. NameList(elixirs),
        }
    end
    -- Stats whose elixirs are the same set are reported together ("Agility, crit").
    local reported = {}
    for _, stat in ipairs(statOrder) do
        local list = byStat[stat]
        if #list > 1 then
            local names = NameList(list)
            if reported[names] then
                reported[names].stats[#reported[names].stats + 1] = stat
            else
                local entry = { names = names, stats = { stat } }
                reported[names] = entry
                result[#result + 1] = entry
            end
        end
    end
    for _, entry in ipairs(result) do
        if entry.stats then
            entry.rule = string.format(L["Only the strongest %s elixir counts"], table.concat(entry.stats, ", "))
        end
    end
    for _, key in ipairs(GROUP_ORDER) do
        local list = byGroup[key]
        if list and #list > 1 then
            result[#result + 1] = { rule = L[GROUPS[key].rule], names = NameList(list) }
        end
    end
    return result
end
