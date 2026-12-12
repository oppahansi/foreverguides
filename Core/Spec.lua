-- Current spec: a manual choice saved per character, or detected from talent points.
local _, ns = ...

local Spec = ns:NewModule("Spec")

local current -- spec table from the guide data
local detected -- spec detected from talents (may be nil)

-- WoW Forever (client 1.60) uses the trait system: the class tree's node groups are the three
-- talent trees in order, and each group's currency info holds the points spent in it.
local function TraitSplit()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) then
        return nil
    end
    local configID = C_ClassTalents.GetActiveConfigID()
    local config = configID and C_Traits.GetConfigInfo(configID)
    local treeID = config and config.treeIDs and config.treeIDs[1]
    local groups = treeID and C_Traits.GetGroupDisplayInfoByTreeID(treeID)
    if type(groups) ~= "table" or #groups == 0 then
        return nil
    end
    local groupIDs, indexOf = {}, {}
    for i, group in ipairs(groups) do
        groupIDs[i] = group.groupID
        indexOf[group.groupID] = i
    end
    local split = {}
    for i = 1, #groupIDs do
        split[i] = 0
    end
    for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(configID, groupIDs) or {}) do
        local currency = info.currencyInfos and info.currencyInfos[1]
        local index = indexOf[info.traitNodeGroupID]
        if index and currency then
            split[index] = currency.spent or 0
        end
    end
    return split
end

-- Older clients: GetTalentTabInfo returns either `name, icon, pointsSpent, ...`
-- or `id, name, description, icon, pointsSpent, ...`.
local function TabSplit()
    if not GetTalentTabInfo then
        return nil
    end
    local split = {}
    for tab = 1, GetNumTalentTabs and GetNumTalentTabs() or 3 do
        local a, _, c, _, e = GetTalentTabInfo(tab)
        split[tab] = tonumber(type(a) == "number" and e or c) or 0
    end
    return split
end

function Spec:GetTalentSplit()
    local ok, split = pcall(TraitSplit)
    if not ok or not split then
        split = TabSplit() or {}
    end
    local total = 0
    for _, points in ipairs(split) do
        total = total + points
    end
    return split, total
end

-- The spec whose raid build's point split is closest to the player's.
function Spec:Detect()
    local split, total = self:GetTalentSplit()
    if total == 0 then
        return nil
    end
    local best, bestDistance
    for _, spec in ipairs(ns.Data:GetSpecs()) do
        if spec.split then
            local distance = 0
            for i = 1, math.max(#split, #spec.split) do
                distance = distance + math.abs((split[i] or 0) - (spec.split[i] or 0))
            end
            if not bestDistance or distance < bestDistance then
                best, bestDistance = spec, distance
            end
        end
    end
    return best
end

function Spec:Get()
    return current
end

function Spec:GetDetected()
    return detected
end

function Spec:IsAuto()
    return not ns.cdb.spec
end

local function Update()
    detected = Spec:Detect()
    local chosen = ns.cdb.spec and ns.Data:GetSpec(ns.cdb.spec)
    local new = chosen or detected or ns.Data:GetSpecs()[1]
    if new ~= current then
        current = new
        ns:Fire("SPEC_CHANGED", current)
    end
end

-- key: a spec key, or false/nil for automatic detection.
function Spec:Set(key)
    if key and not ns.Data:GetSpec(key) then
        return false
    end
    ns.cdb.spec = key or false
    Update()
    return true
end

function Spec:OnEnable()
    if not ns.Data:HasData() then
        return
    end
    Update()
    -- The class was rebuilt with the other gear lists: pick the same spec from the new tables.
    ns:On("PHASE_CHANGED", function()
        current = nil
        Update()
    end)
    local onTalents = ns.Util.Debounce(0.5, Update)
    ns:RegisterEvent("CHARACTER_POINTS_CHANGED", onTalents)
    ns:RegisterEvent("PLAYER_TALENT_UPDATE", onTalents)
    ns:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", onTalents)
    ns:RegisterEvent("SPELLS_CHANGED", onTalents)
    ns:RegisterEvent("TRAIT_CONFIG_UPDATED", onTalents)
    ns:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", onTalents)
end
