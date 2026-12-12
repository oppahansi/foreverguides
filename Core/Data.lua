-- Guide data registry and lookup indexes.
--
-- Data/<Class>.lua files register a loader per class. On login only the player's class is built;
-- the others are built when they are first browsed in the guide window.
--
-- A loader returns the guide for both sides: entries with fac = "A" or "H" belong to one side, and a text
-- { A = ..., H = ... } differs per side. GetClass resolves that for one side, so the rest of the addon
-- only sees what the side can use.
--
-- Each spec has a pre-raid list and most have a raid list (Hyjal Summit, The Barrow Deeps, Onyxia's Lair loot). The
-- list chosen in the options (Data.phase) becomes spec.gear when a class is built, so gear check, tooltips, pages and
-- the dungeon helper all read the same list. A spec without a raid list keeps its pre-raid list, as on the website.
local _, ns = ...

local Data = {}
ns.Data = Data

local loaders = {}
local classes = {} -- [token .. side .. phase] = built class

Data.faction = "A" -- the player's side: "A" or "H"
Data.phase = "pre" -- gear lists shown: "pre" (pre-raid) or "raid"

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
            -- Paired slots: the first pick the other slot does not already have; it leads the slot's list.
            for i, pick in ipairs(gear.picks) do
                if not group.bis[pick.id] then
                    group.bis[pick.id] = true
                    table.insert(gear.picks, 1, tremove(gear.picks, i))
                    break
                end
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

-- Keeps the entries of a list that a side can use.
local function ForSide(list, faction)
    local out = {}
    for _, entry in ipairs(list) do
        if not entry.fac or entry.fac == faction then
            out[#out + 1] = entry
        end
    end
    return out
end

local function SideText(text, faction)
    if type(text) == "table" then
        return text[faction]
    end
    return text
end

local function SideSteps(steps, faction)
    local out = {}
    for _, step in ipairs(ForSide(steps, faction)) do
        if step.steps then
            step.steps = SideSteps(step.steps, faction)
        end
        if not step.steps or #step.steps > 0 then -- a group left without steps goes too
            out[#out + 1] = step
        end
    end
    return out
end

-- Reduces a freshly loaded class to what one side can use, with the gear lists of one phase.
local function ResolveSide(class, faction, phase)
    for _, spec in ipairs(class.specs) do
        if phase == "raid" and spec.raid then
            spec.gear, spec.gearNote, spec.raidList = spec.raid.gear, spec.raid.note, true
        else
            -- A side's own set replaces the gear when the best set needs an item only the other side can get.
            local own = spec.byFaction and spec.byFaction[faction]
            if own then
                spec.gear, spec.gearNote = own.gear, own.note
            end
        end
        spec.raid, spec.byFaction = nil, nil
        for _, gear in ipairs(spec.gear) do
            gear.picks = ForSide(gear.picks, faction)
            for _, pick in ipairs(gear.picks) do
                pick.src = SideText(pick.src, faction)
            end
        end
        for _, slot in ipairs(spec.enchants) do
            for _, pick in ipairs(slot.picks) do
                pick.src = SideText(pick.src, faction)
            end
        end
        local rotation = spec.rotation
        for i, line in ipairs(rotation.summary) do
            rotation.summary[i] = SideText(line, faction)
        end
        rotation.prepull = SideSteps(rotation.prepull, faction)
        rotation.priority = SideSteps(rotation.priority, faction)
    end
    local dungeons = {}
    for _, dungeon in ipairs(class.dungeons) do
        -- Raids only list items from the raid lists.
        if phase == "raid" or not dungeon.raid then
            dungeons[#dungeons + 1] = dungeon
        end
    end
    class.dungeons = dungeons
    for _, dungeon in ipairs(class.dungeons) do
        local bosses = {}
        for _, boss in ipairs(ForSide(dungeon.bosses, faction)) do
            boss.items = ForSide(boss.items, faction)
            if #boss.items > 0 then
                bosses[#bosses + 1] = boss
            end
        end
        dungeon.bosses = bosses
    end
end

-- Guide data of a class for a side ("A" or "H", default the player's) with the gear lists of the chosen phase,
-- built on first use; nil if there is none.
function Data:GetClass(token, faction)
    faction = faction or self.faction
    local phase = self.phase
    local key = token .. faction .. phase
    if classes[key] then
        return classes[key]
    end
    local loader = loaders[token]
    if not loader then
        return nil
    end

    local class = loader()
    class.token = token
    class.faction = faction
    class.phase = phase
    ResolveSide(class, faction, phase)
    class.specByKey = {}
    class.itemSpecs = {}

    for _, spec in ipairs(class.specs) do
        class.specByKey[spec.key] = spec
        spec.class = class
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

    classes[key] = class
    return class
end

-- Builds the player's class for the player's side.
function Data:Load(token, faction, phase)
    self.faction = faction
    self.phase = phase == "raid" and "raid" or "pre"
    self.class = self:GetClass(token)
end

-- Switches between the pre-raid ("pre") and raid ("raid") gear lists: rebuilds the player's class and fires
-- PHASE_CHANGED. Classes built for the other phase are dropped, so only one phase stays in memory.
function Data:SetPhase(phase)
    phase = phase == "raid" and "raid" or "pre"
    ns.db.gear.phase = phase
    if phase == self.phase then
        return
    end
    self.phase = phase
    for key, class in pairs(classes) do
        if class.phase ~= phase then
            classes[key] = nil
        end
    end
    if self.class then
        self.class = self:GetClass(self.class.token)
    end
    ns:Fire("PHASE_CHANGED", phase)
end

-- ---------------------------------------------------------------------------
-- Class list and cross-class item ranks (Data/ItemIndex.lua), built on first use.
-- ---------------------------------------------------------------------------

local indexLoader, itemIndex
local parsed = {} -- [list key][itemId] = list or false

function Data:RegisterItemIndex(loader)
    indexLoader = loader
end

local function Index()
    if not itemIndex and indexLoader then
        itemIndex = indexLoader()
        indexLoader = nil
    end
    return itemIndex
end

-- Every class with guide data, by name: { { token, name, color } }. Does not build the classes.
function Data:GetClassList()
    local list = {}
    local index = Index()
    for token, class in pairs(index and index.classes or {}) do
        list[#list + 1] = { token = token, name = class.name, color = class.color }
    end
    table.sort(list, function(a, b)
        return a.name < b.name
    end)
    return list
end

-- Ranks of an item for every class except the player's:
-- { { token, name, color, specs = { { name, rank, bis } } } } in class order, or nil.
function Data:GetOtherClassRanks(itemId)
    if not Index() then
        return nil
    end
    -- "A"/"H" for the pre-raid lists, "raidA"/"raidH" for the raid lists.
    local listKey = (self.phase == "raid" and "raid" or "") .. self.faction
    local cache = parsed[listKey]
    if not cache then
        cache = {}
        parsed[listKey] = cache
    end
    local cached = cache[itemId]
    if cached ~= nil then
        return cached or nil
    end
    local encoded = itemIndex.items[listKey][itemId]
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
    cache[itemId] = result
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
