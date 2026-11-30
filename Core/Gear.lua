-- Gear evaluation: compares equipped items with the guide's ranked picks and estimates EP.
local _, ns = ...

local Gear = ns:NewModule("Gear")

local GetInventoryItemID = GetInventoryItemID
local GetInventoryItemLink = GetInventoryItemLink
local GetItemStats = (C_Item and C_Item.GetItemStats) or GetItemStats
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- GetItemStats keys -> guide stat name, or a list of names where the first one the spec weights is used.
local STAT_KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "Str",
    ITEM_MOD_AGILITY_SHORT = "Agi",
    ITEM_MOD_STAMINA_SHORT = "Sta",
    ITEM_MOD_INTELLECT_SHORT = "Int",
    ITEM_MOD_SPIRIT_SHORT = "Spi",
    ITEM_MOD_ATTACK_POWER_SHORT = "AP",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP",
    ITEM_MOD_HIT_RATING_SHORT = "Hit",
    ITEM_MOD_HIT_MELEE_RATING_SHORT = "Hit",
    ITEM_MOD_CRIT_RATING_SHORT = "Crit",
    ITEM_MOD_CRIT_MELEE_RATING_SHORT = "Crit",
    ITEM_MOD_HASTE_RATING_SHORT = "Haste",
    ITEM_MOD_EXPERTISE_RATING_SHORT = "Exp",
    ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "ArP",
    ITEM_MOD_SPELL_POWER_SHORT = "Spell power",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "Spell power",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "Healing",
    -- Spell ratings: specs weight either a separate spell stat or the shared one.
    ITEM_MOD_HIT_SPELL_RATING_SHORT = { "SpellHitRating", "Hit" },
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = { "SpellCritRating", "Crit" },
    ITEM_MOD_HASTE_SPELL_RATING_SHORT = "Haste",
    ITEM_MOD_MANA_REGENERATION_SHORT = "MP5",
    ITEM_MOD_POWER_REGEN0_SHORT = "MP5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Def",
    ITEM_MOD_DODGE_RATING_SHORT = "Dodge",
    ITEM_MOD_PARRY_RATING_SHORT = "Parry",
    ITEM_MOD_BLOCK_RATING_SHORT = "Block",
    ITEM_MOD_BLOCK_VALUE_SHORT = "Block value",
    ITEM_MOD_SPELL_PENETRATION_SHORT = "Spell pen",
    ITEM_MOD_HEALTH_SHORT = "Health",
    ITEM_MOD_EXTRA_ARMOR_SHORT = "Bonus armor",
    RESISTANCE0_NAME = "Armor",
}

local WEAPON_DPS = {
    INVTYPE_2HWEAPON = "MainHandDps",
    INVTYPE_WEAPONMAINHAND = "MainHandDps",
    INVTYPE_WEAPON = "MainHandDps",
    INVTYPE_WEAPONOFFHAND = "OffHandDps",
    INVTYPE_RANGED = "RangedDps",
    INVTYPE_RANGEDRIGHT = "RangedDps",
    INVTYPE_THROWN = "RangedDps",
}

local epCache = {} -- [specKey][link] = ep

-- EP of an item for a spec: the guide's value for listed items, otherwise an estimate from the
-- item's stats and the spec's weights. Returns ep, isEstimate.
function Gear:GetEP(spec, itemId, link)
    local entry = spec.itemIndex[itemId]
    if entry and entry.pick.ep then
        return entry.pick.ep, false
    end
    if not link then
        return nil
    end
    local cache = epCache[spec.key]
    if not cache then
        cache = {}
        epCache[spec.key] = cache
    end
    if cache[link] ~= nil then
        return cache[link] or nil, true
    end

    local stats = GetItemStats and GetItemStats(link)
    if not stats then
        return nil -- not cached by the client yet; do not remember the miss
    end
    local weights, pseudo = spec.weights, spec.pseudo
    local ep, matched = 0, false
    for key, value in pairs(stats) do
        local name = STAT_KEYS[key]
        local weight
        if type(name) == "table" then
            for _, candidate in ipairs(name) do
                weight = weight or weights[candidate]
            end
        elseif name then
            weight = weights[name]
        end
        if weight then
            ep = ep + weight * value
            matched = true
        elseif key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" and pseudo then
            local equipLoc = select(4, GetItemInfoInstant(link))
            local w = pseudo[WEAPON_DPS[equipLoc] or ""]
            if w then
                ep = ep + w * value
                matched = true
            end
        end
    end
    cache[link] = matched and ep or false
    return matched and ep or nil, true
end

-- Rank of what is equipped in a group: the worst equipped rank (math.huge if something
-- off-list or nothing is equipped in one of its slots).
local function WorstEquippedRank(spec, group)
    local worst = 0
    for _, inv in ipairs(group.inv) do
        local id = GetInventoryItemID("player", inv)
        local entry = id and spec.itemIndex[id]
        local rank = entry and entry.rank or math.huge
        if rank > worst then
            worst = rank
        end
    end
    return worst
end

local function IsEquippedIn(group, itemId)
    for _, inv in ipairs(group.inv) do
        if GetInventoryItemID("player", inv) == itemId then
            return true
        end
    end
    return false
end

-- Whether a listed item ranks above what is equipped in its slot group.
-- Returns isUpgrade, entry (nil if the item is not listed for the spec).
function Gear:IsUpgrade(spec, itemId)
    local entry = spec.itemIndex[itemId]
    if not entry then
        return false, nil
    end
    if IsEquippedIn(entry.group, itemId) then
        return false, entry
    end
    return entry.rank < WorstEquippedRank(spec, entry.group), entry
end

-- One row per equipped slot:
--   { slot, inv, id, link, entry, ep, estimate, status = "bis"|"listed"|"offlist"|"empty", group, bis = guide pick }
function Gear:Evaluate(spec)
    local rows = {}
    local counts = { bis = 0, listed = 0, offlist = 0, empty = 0 }
    for _, gear in ipairs(spec.gear) do
        local def = ns.Data.SLOT_GROUPS[gear.slot]
        if def then
            local group = spec.groupByKey[def.key]
            -- Paired groups: "Ring 1" reads the first ring slot, "Ring 2" the second.
            local index = 1
            for i, name in ipairs(group.slots) do
                if name == gear.slot then
                    index = i
                end
            end
            local inv = group.inv[index] or group.inv[1]
            local id = GetInventoryItemID("player", inv)
            local link = id and GetInventoryItemLink("player", inv)
            local row = { slot = gear.slot, inv = inv, id = id, link = link, group = group, bis = gear.picks[1] }
            if not id then
                row.status = "empty"
            else
                row.entry = spec.itemIndex[id]
                row.ep, row.estimate = self:GetEP(spec, id, link)
                if row.entry then
                    row.status = row.entry.bis and "bis" or "listed"
                else
                    row.status = "offlist"
                end
            end
            counts[row.status] = counts[row.status] + 1
            rows[#rows + 1] = row
        end
    end
    return rows, counts
end

function Gear:OnEnable()
    local fire = ns.Util.Debounce(0.2, function()
        ns:Fire("GEAR_CHANGED")
    end)
    ns:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", fire)
    ns:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
        -- Estimates may now be possible for items that were not cached yet.
        fire()
    end)
end
