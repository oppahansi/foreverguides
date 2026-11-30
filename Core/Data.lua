-- Guide data registry and lookup indexes.
--
-- Data/<Class>.lua files register a loader per class. On login only the player's class is built;
-- the other loaders are dropped so their tables are never created.
local _, ns = ...

local Data = {}
ns.Data = Data

local loaders = {}

-- Guide slot name -> slot group. Paired slots share one group so either ring or trinket slot can
-- hold either pick.
local SLOT_GROUPS = {
    ["Head"] = { key = "Head", inv = { INVSLOT_HEAD or 1 } },
    ["Neck"] = { key = "Neck", inv = { INVSLOT_NECK or 2 } },
    ["Shoulders"] = { key = "Shoulders", inv = { INVSLOT_SHOULDER or 3 } },
    ["Back"] = { key = "Back", inv = { INVSLOT_BACK or 15 } },
    ["Chest"] = { key = "Chest", inv = { INVSLOT_CHEST or 5 } },
    ["Wrists"] = { key = "Wrists", inv = { INVSLOT_WRIST or 9 } },
    ["Hands"] = { key = "Hands", inv = { INVSLOT_HAND or 10 } },
    ["Waist"] = { key = "Waist", inv = { INVSLOT_WAIST or 6 } },
    ["Legs"] = { key = "Legs", inv = { INVSLOT_LEGS or 7 } },
    ["Feet"] = { key = "Feet", inv = { INVSLOT_FEET or 8 } },
    ["Ring 1"] = { key = "Rings", inv = { INVSLOT_FINGER1 or 11, INVSLOT_FINGER2 or 12 } },
    ["Ring 2"] = { key = "Rings", inv = { INVSLOT_FINGER1 or 11, INVSLOT_FINGER2 or 12 } },
    ["Trinket 1"] = { key = "Trinkets", inv = { INVSLOT_TRINKET1 or 13, INVSLOT_TRINKET2 or 14 } },
    ["Trinket 2"] = { key = "Trinkets", inv = { INVSLOT_TRINKET1 or 13, INVSLOT_TRINKET2 or 14 } },
    ["Main hand"] = { key = "Main hand", inv = { INVSLOT_MAINHAND or 16 } },
    ["Off hand"] = { key = "Off hand", inv = { INVSLOT_OFFHAND or 17 } },
    ["Ranged"] = { key = "Ranged", inv = { INVSLOT_RANGED or 18 } },
    ["Relic"] = { key = "Relic", inv = { INVSLOT_RANGED or 18 } },
}
Data.SLOT_GROUPS = SLOT_GROUPS

function Data:RegisterClass(token, loader)
    loaders[token] = loader
end

-- Builds per spec:
--   spec.groups[]            ordered slot groups: { key, slots = {guide slot names}, inv, picks, bis = {id=true} }
--   spec.groupByKey[key]
--   spec.itemIndex[itemId] = { group, rank, pick, bis }
-- and for the class:
--   class.specByKey[key], class.itemSpecs[itemId] = { {spec, entry}, ... }
local function BuildSpecIndex(spec)
    spec.groups, spec.groupByKey, spec.itemIndex = {}, {}, {}

    for _, gear in ipairs(spec.gear) do
        local def = SLOT_GROUPS[gear.slot]
        if def then
            local group = spec.groupByKey[def.key]
            if not group then
                group = { key = def.key, slots = {}, inv = def.inv, picks = {}, bis = {}, seen = {} }
                spec.groupByKey[def.key] = group
                spec.groups[#spec.groups + 1] = group
            end
            group.slots[#group.slots + 1] = gear.slot
            local first = gear.picks[1]
            if first then
                group.bis[first.id] = true
            end
        end
    end

    -- Each group's ranked list: the BiS pick of every slot in the group first, then the
    -- remaining picks by EP. Ranks count over that merged list.
    for _, gear in ipairs(spec.gear) do
        local def = SLOT_GROUPS[gear.slot]
        local group = def and spec.groupByKey[def.key]
        if group then
            for _, pick in ipairs(gear.picks) do
                if not group.seen[pick.id] then
                    group.seen[pick.id] = true
                    group.picks[#group.picks + 1] = pick
                end
            end
        end
    end

    for _, group in ipairs(spec.groups) do
        local bis = group.bis
        table.sort(group.picks, function(a, b)
            local ab, bb = bis[a.id] and 1 or 0, bis[b.id] and 1 or 0
            if ab ~= bb then
                return ab > bb
            end
            return (a.ep or 0) > (b.ep or 0)
        end)
        group.seen = nil
        for rank, pick in ipairs(group.picks) do
            spec.itemIndex[pick.id] = { group = group, rank = rank, pick = pick, bis = bis[pick.id] or false }
        end
    end
end

local function BuildDungeonIndex(class)
    class.dungeonByInstance, class.dungeonByName = {}, {}
    for _, dungeon in ipairs(class.dungeons) do
        if dungeon.instance then
            class.dungeonByInstance[dungeon.instance] = dungeon
        end
        class.dungeonByName[dungeon.zone:lower()] = dungeon
        class.dungeonByName[dungeon.zone:lower():gsub("^the ", "")] = dungeon
    end
end

function Data:Load(token)
    local loader = loaders[token]
    wipe(loaders)
    if not loader then
        return
    end

    local class = loader()
    class.token = token
    class.specByKey = {}
    class.itemSpecs = {}

    for _, spec in ipairs(class.specs) do
        class.specByKey[spec.key] = spec
        BuildSpecIndex(spec)
        for itemId, entry in pairs(spec.itemIndex) do
            local list = class.itemSpecs[itemId]
            if not list then
                list = {}
                class.itemSpecs[itemId] = list
            end
            list[#list + 1] = { spec = spec, entry = entry }
        end
    end
    BuildDungeonIndex(class)

    self.class = class
end

-- ---------------------------------------------------------------------------
-- Cross-class item ranks (Data/ItemIndex.lua), built on first use.
-- ---------------------------------------------------------------------------

local indexLoader, itemIndex
local parsed = {} -- [itemId] = list or false

function Data:RegisterItemIndex(loader)
    indexLoader = loader
end

-- Ranks of an item for every class except the player's:
-- { { token, name, color, specs = { { name, rank, bis } } } } in class order, or nil.
function Data:GetOtherClassRanks(itemId)
    if not itemIndex then
        if not indexLoader then
            return nil
        end
        itemIndex = indexLoader()
        indexLoader = nil
    end
    local cached = parsed[itemId]
    if cached ~= nil then
        return cached or nil
    end
    local encoded = itemIndex.items[itemId]
    local result = false
    if encoded then
        local own = self.class and self.class.token
        local byClass = {}
        result = {}
        for specIndex, flag, rank in encoded:gmatch("(%d+):(b?)(%d+)") do
            local spec = itemIndex.specs[tonumber(specIndex)]
            local token = spec[1]
            if token ~= own then
                local entry = byClass[token]
                if not entry then
                    local class = itemIndex.classes[token]
                    entry = { token = token, name = class.name, color = class.color, specs = {} }
                    byClass[token] = entry
                    result[#result + 1] = entry
                end
                entry.specs[#entry.specs + 1] = { name = spec[4] or spec[3], rank = tonumber(rank), bis = flag == "b" }
            end
        end
        if #result == 0 then
            result = false
        end
    end
    parsed[itemId] = result
    return result or nil
end

function Data:HasData()
    return self.class ~= nil
end

function Data:GetSpec(key)
    return self.class and self.class.specByKey[key]
end

function Data:GetSpecs()
    return self.class and self.class.specs or {}
end

function Data:FindDungeon(instanceId, name)
    local class = self.class
    if not class then
        return nil
    end
    if instanceId and class.dungeonByInstance[instanceId] then
        return class.dungeonByInstance[instanceId]
    end
    if name then
        return class.dungeonByName[name:lower()]
    end
end
