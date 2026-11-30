-- Current spec: a manual choice saved per character, or detected from talent points.
local _, ns = ...

local Spec = ns:NewModule("Spec")

local current -- spec table from the guide data
local detected -- spec detected from talents (may be nil)

-- Points spent in a talent tab. Clients return either
-- `name, icon, pointsSpent, ...` or `id, name, description, icon, pointsSpent, ...`.
local function TabPoints(tab)
    local a, _, c, _, e = GetTalentTabInfo(tab)
    if type(a) == "number" then
        return tonumber(e) or 0
    end
    return tonumber(c) or 0
end

function Spec:GetTalentSplit()
    local split, total = {}, 0
    local tabs = GetNumTalentTabs and GetNumTalentTabs() or 3
    for tab = 1, tabs do
        local points = TabPoints(tab)
        split[tab] = points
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
    local onTalents = ns.Util.Debounce(0.5, Update)
    ns:RegisterEvent("CHARACTER_POINTS_CHANGED", onTalents)
    ns:RegisterEvent("PLAYER_TALENT_UPDATE", onTalents)
    ns:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", onTalents)
    ns:RegisterEvent("SPELLS_CHANGED", onTalents)
end
