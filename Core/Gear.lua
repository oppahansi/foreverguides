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

-- Weight lookup with a fallback for stats some specs weight under another name.
local WEIGHT_FALLBACK = {
    Hit = "SpellHitRating",
    SpellHitRating = "Hit",
    SpellCritRating = "Crit",
}

-- "Equip:" lines on Classic items give percentages or flat bonuses instead of ratings. The guide
-- converts them the same way (pipeline/data.py): 1% hit = 10 rating, 1% crit = 14, dodge 12,
-- parry 15, block 5, expertise 10. Patterns are matched against the text after "Equip: ".
local EQUIP_PATTERNS = {
    { "^Improves your chance to hit with spells by (%d+)%%", "Hit", 10 },
    { "^Improves your chance to hit by (%d+)%%", "Hit", 10 },
    { "^Improves your chance to get a critical strike with spells by (%d+)%%", "SpellCritRating", 14 },
    { "^Improves your chance to get a critical strike by (%d+)%%", "Crit", 14 },
    { "^Increases damage and healing done by magical spells and effects by up to (%d+)", "Spell power", 1 },
    { "^Increases damage and healing done by magical spells and effects by up to (%d+)", "Healing", 1 },
    { "^Increases healing done by spells and effects by up to (%d+)", "Healing", 1 },
    { "^%+(%d+) ranged Attack Power", "RAP", 1 },
    { "^%+(%d+) Attack Power", "AP", 1 },
    { "^Restores (%d+) mana per 5 sec", "MP5", 1 },
    { "^Increased Defense %+(%d+)", "Def", 1 },
    { "^Increases your chance to dodge an attack by (%d+)%%", "Dodge", 12 },
    { "^Increases your chance to parry an attack by (%d+)%%", "Parry", 15 },
    { "^Increases your chance to block attacks with a shield by (%d+)%%", "Block", 5 },
    { "^Increases the block value of your shield by (%d+)", "Block value", 1 },
    { "^Increases your expertise by (%d+)", "Exp", 10 },
}
local SCHOOL_PATTERN = "^Increases damage done by (%a+) spells and effects by up to (%d+)"

local EQUIP_PREFIX = (ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:") .. " "

local scanTooltip

-- Left-hand tooltip lines of an item link.
local function TooltipLines(link)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local data = C_TooltipInfo.GetHyperlink(link)
        for _, line in ipairs(data and data.lines or {}) do
            if line.leftText then
                lines[#lines + 1] = line.leftText
            end
        end
        return lines
    end
    if not scanTooltip then
        scanTooltip = CreateFrame("GameTooltip", "ForeverGuidesScanTooltip", nil, "GameTooltipTemplate")
        scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    scanTooltip:ClearLines()
    scanTooltip:SetHyperlink(link)
    for i = 1, scanTooltip:NumLines() do
        local fs = _G["ForeverGuidesScanTooltipTextLeft" .. i]
        local text = fs and fs:GetText()
        if text then
            lines[#lines + 1] = text
        end
    end
    return lines
end

-- Stats from an item's "Equip:" lines: { [guideStat] = value }, plus the lines that matched no pattern.
local function EquipStats(link)
    local stats, unparsed = {}, {}
    for _, text in ipairs(TooltipLines(link)) do
        if text:sub(1, #EQUIP_PREFIX) == EQUIP_PREFIX then
            local effect = text:sub(#EQUIP_PREFIX + 1)
            local found = false
            for _, p in ipairs(EQUIP_PATTERNS) do
                local value = effect:match(p[1])
                if value then
                    stats[p[2]] = (stats[p[2]] or 0) + tonumber(value) * p[3]
                    found = true
                end
            end
            local school, value = effect:match(SCHOOL_PATTERN)
            if school then
                local name = school .. " dmg"
                stats[name] = (stats[name] or 0) + tonumber(value)
                found = true
            end
            if not found then
                unparsed[#unparsed + 1] = effect
            end
        end
    end
    return stats, unparsed
end

-- All stats of an item by guide stat name. Equip lines replace GetItemStats values of the same
-- stat, so a client that already reports them is not counted twice.
-- Returns stats, unmappedKeys, unparsedEquipLines; nil if the client has not cached the item yet.
function Gear:ReadItemStats(link)
    local raw = GetItemStats and GetItemStats(link)
    if not raw then
        return nil
    end
    local stats, unknown = {}, {}
    for key, value in pairs(raw) do
        local name = STAT_KEYS[key]
        if type(name) == "table" then
            name = name[2] -- the shared name; WEIGHT_FALLBACK maps it for specs that use the other one
        end
        if name then
            stats[name] = (stats[name] or 0) + value
        elseif key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then
            local dpsName = WEAPON_DPS[select(4, GetItemInfoInstant(link))]
            if dpsName then
                stats[dpsName] = value
            end
        else
            unknown[#unknown + 1] = key .. "=" .. tostring(value)
        end
    end
    local equip, unparsed = EquipStats(link)
    for name, value in pairs(equip) do
        stats[name] = value
    end
    return stats, unknown, unparsed
end

local function WeightFor(spec, name)
    local w = spec.weights[name] or (spec.pseudo and spec.pseudo[name])
    if not w and WEIGHT_FALLBACK[name] then
        w = spec.weights[WEIGHT_FALLBACK[name]]
    end
    return w
end

-- Estimated EP from the item's own stats.
-- Returns ep (nil if no stat is weighted), breakdown { {stat, value, weight} }, unmappedKeys, unparsedLines.
-- Returns nothing if the client has not cached the item yet.
function Gear:EstimateEP(spec, link)
    local stats, unknown, unparsed = self:ReadItemStats(link)
    if not stats then
        return
    end
    local ep, breakdown = 0, {}
    for name, value in pairs(stats) do
        local w = WeightFor(spec, name)
        if w and w ~= 0 then
            ep = ep + w * value
            breakdown[#breakdown + 1] = { stat = name, value = value, weight = w }
        end
    end
    table.sort(breakdown, function(a, b)
        return a.value * a.weight > b.value * b.weight
    end)
    return #breakdown > 0 and ep or nil, breakdown, unknown, unparsed
end

local epCache = {} -- [specKey][link] = ep or false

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
    local ep, breakdown = self:EstimateEP(spec, link)
    if not breakdown then
        return nil -- not cached by the client yet; do not remember the miss
    end
    cache[link] = ep or false
    return ep, true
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
-- Returns isUpgrade (never for another class's or side's guide), entry (nil if the item is not listed for the spec).
function Gear:IsUpgrade(spec, itemId)
    local entry = spec.itemIndex[itemId]
    if not entry then
        return false, nil
    end
    if not ns.Util.IsOwnGuide(spec) or IsEquippedIn(entry.group, itemId) then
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
