-- Dungeon helper: on entering a guide dungeon, list the bosses that drop upgrades for your spec. With the raid lists
-- chosen, the raids (Hyjal Summit, The Barrow Deeps, Onyxia's Lair) work the same way.
local _, ns = ...

local L = ns.L
local Util = ns.Util

local Dungeon = ns:NewModule("Dungeon")

local lastInstance -- instance announced most recently; reset when leaving instances

-- Bosses of `dungeon` with items listed for `spec`.
-- Returns { { boss = name, items = { { item, entry, upgrade } } } }, upgradeCount
function Dungeon:GetDrops(dungeon, spec, upgradesOnly)
    local bosses, upgrades = {}, 0
    for _, boss in ipairs(dungeon.bosses) do
        local items = {}
        for _, item in ipairs(boss.items) do
            local isUpgrade, entry = ns.Gear:IsUpgrade(spec, item.id)
            if entry and (isUpgrade or not upgradesOnly) then
                items[#items + 1] = { item = item, entry = entry, upgrade = isUpgrade }
                if isUpgrade then
                    upgrades = upgrades + 1
                end
            end
        end
        if #items > 0 then
            bosses[#bosses + 1] = { boss = boss.boss, items = items }
        end
    end
    return bosses, upgrades
end

function Dungeon:GetCurrent()
    local name, instanceType, _, _, _, _, _, instanceId = GetInstanceInfo()
    if instanceType ~= "party" and instanceType ~= "raid" then
        return nil
    end
    return ns.Data:FindDungeon(instanceId, name), instanceId
end

function Dungeon:Announce(force)
    local spec = ns.Spec:Get()
    local dungeon = self:GetCurrent()
    if not dungeon or not spec then
        if force then
            Util.Print(L["NOT_IN_DUNGEON"])
        end
        return
    end

    local bosses, count = self:GetDrops(dungeon, spec, true)
    local opts = ns.db.dungeon
    if opts.chat or force then
        if count == 0 then
            Util.Print(L["DUNGEON_NONE"], dungeon.zone, Util.ListName(spec))
        else
            Util.Print(L["DUNGEON_UPGRADES"], dungeon.zone, count, Util.ClassColored(Util.ListName(spec)))
            for _, boss in ipairs(bosses) do
                local links = {}
                for _, drop in ipairs(boss.items) do
                    local tag = drop.entry.bis and L["BiS"] or ("#" .. drop.entry.rank)
                    links[#links + 1] = Util.ItemLink(drop.item.id, drop.item.name, drop.item.q) .. " (" .. tag .. ")"
                end
                Util.Print("  %s: %s", Util.Color(boss.boss, Util.YELLOW), table.concat(links, ", "))
            end
        end
    end
    if (opts.popup or force) and count > 0 and ns.DungeonPopup then
        ns.DungeonPopup:Show(dungeon, spec, bosses)
    end
end

local function OnZone()
    local dungeon, instanceId = Dungeon:GetCurrent()
    if not dungeon then
        lastInstance = nil
        if ns.DungeonPopup then
            ns.DungeonPopup:Hide()
        end
        return
    end
    if instanceId ~= lastInstance then
        lastInstance = instanceId
        -- Give the client a moment so equipment and instance info are settled after loading.
        C_Timer.After(3, function()
            Dungeon:Announce(false)
        end)
    end
end

function Dungeon:OnEnable()
    if not ns.Data:HasData() then
        return
    end
    ns:RegisterEvent("PLAYER_ENTERING_WORLD", OnZone)
    ns:RegisterEvent("ZONE_CHANGED_NEW_AREA", OnZone)
end
