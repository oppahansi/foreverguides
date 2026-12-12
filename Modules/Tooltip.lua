-- Item tooltip lines: guide rank, EP and upgrade marker for your spec, and optionally the ranks
-- for your other specs and for other classes.
--
-- Layout (a blank line separates it from the lines above):
--   ForeverGuides
--     Marksmanship                 BiS Chest  ·  EP 61.8  ·  Upgrade
--     Hunter                       BiS BM, T0.5  ·  #3 Survival
--     Rogue                        BiS Combat SS, Mutilate  ·  #2 Hemo
local _, ns = ...

local L = ns.L
local Util = ns.Util
local format = string.format

local Tooltip = ns:NewModule("Tooltip")

local INDENT = "  "
local SEPARATOR = Util.Color("  ·  ", Util.GREY)
local NAME_COLOR = { 0.9, 0.9, 0.9 }

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local function RankLabel(bis, rank)
    if bis then
        return Util.Color(L["BiS"], Util.ORANGE)
    end
    return Util.Color(format(L["RANK_N"], rank), Util.YELLOW)
end

-- "BiS BM, T0.5  ·  #3 Survival": specs grouped by rank, best first.
-- list: { { name, rank, bis } }
local function GroupedRanks(list)
    table.sort(list, function(a, b)
        if a.bis ~= b.bis then
            return a.bis
        end
        if a.rank ~= b.rank then
            return a.rank < b.rank
        end
        return a.name < b.name
    end)
    local groups, last = {}, nil
    for _, item in ipairs(list) do
        local key = item.bis and "bis" or item.rank
        if key ~= last then
            groups[#groups + 1] = { label = RankLabel(item.bis, item.rank), names = {} }
            last = key
        end
        local names = groups[#groups].names
        names[#names + 1] = item.name
    end
    local parts = {}
    for i, group in ipairs(groups) do
        parts[i] = group.label .. " " .. table.concat(group.names, ", ")
    end
    return table.concat(parts, SEPARATOR)
end

-- Collects the lines first so the header and spacer are only added when there is something to show.
local function BuildLines(itemId, link)
    local opts = ns.db.tooltip
    local current = ns.Spec:Get()
    local lines = {}

    -- Your spec: rank, slot, EP, upgrade marker; or an estimated EP for unlisted gear.
    local entry = current.itemIndex[itemId]
    if entry then
        local parts = { RankLabel(entry.bis, entry.rank) .. " " .. entry.group.key }
        if opts.showEP and entry.pick.ep then
            parts[#parts + 1] = Util.Color(L["EP"] .. " " .. Util.FormatEP(entry.pick.ep), Util.WHITE)
        end
        if opts.upgrade and ns.Gear:IsUpgrade(current, itemId) then
            parts[#parts + 1] = Util.Color(L["Upgrade"], Util.GREEN)
        end
        lines[#lines + 1] = { Util.ClassColored(Util.ListName(current)), table.concat(parts, SEPARATOR) }
    elseif opts.estimateEP and link then
        local equipLoc = select(4, GetItemInfoInstant(link))
        if equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_BAG" then
            local ep = ns.Gear:GetEP(current, itemId, link)
            if ep then
                lines[#lines + 1] = {
                    Util.ClassColored(current.name),
                    Util.Color(L["EP"] .. " ~" .. Util.FormatEP(ep), Util.WHITE)
                        .. Util.Color(" (" .. L["estimate"] .. ")", Util.GREY),
                }
            end
        end
    end

    -- Your class's other specs, on one line.
    if opts.otherSpecs then
        local list = {}
        for _, item in ipairs(ns.Data.class.itemSpecs[itemId] or {}) do
            if item.spec ~= current then
                list[#list + 1] =
                    { name = item.spec.short or item.spec.name, rank = item.entry.rank, bis = item.entry.bis }
            end
        end
        if #list > 0 then
            lines[#lines + 1] = { Util.ClassColored(ns.Data.class.name), GroupedRanks(list) }
        end
    end

    -- Other classes, one line each.
    if opts.otherClasses then
        for _, class in ipairs(ns.Data:GetOtherClassRanks(itemId) or {}) do
            lines[#lines + 1] = { Util.Color(class.name, class.color), GroupedRanks(class.specs) }
        end
    end
    return lines
end

local function AddLines(tooltip, itemId, link)
    if not ns.db.tooltip.enabled or not ns.Data:HasData() or not ns.Spec:Get() then
        return
    end
    local lines = BuildLines(itemId, link)
    if #lines == 0 then
        return
    end
    tooltip:AddLine(" ")
    tooltip:AddLine(Util.Color(ns.title, Util.ADDON_COLOR))
    for _, line in ipairs(lines) do
        tooltip:AddDoubleLine(INDENT .. line[1], line[2], NAME_COLOR[1], NAME_COLOR[2], NAME_COLOR[3])
    end
end

local function ItemFromTooltip(tooltip, data)
    if data and data.id then
        local link = data.hyperlink
        if not link and tooltip.GetItem then
            link = select(2, tooltip:GetItem())
        end
        return data.id, link
    end
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if link then
            return GetItemInfoInstant(link), link
        end
    end
end

local function OnTooltipItem(tooltip, data)
    if not tooltip or not tooltip.AddDoubleLine then
        return
    end
    local id, link = ItemFromTooltip(tooltip, data)
    if id then
        AddLines(tooltip, id, link)
    end
end

function Tooltip:OnEnable()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2 }) do
            if tt then
                tt:HookScript("OnTooltipSetItem", function(tip)
                    OnTooltipItem(tip, nil)
                end)
            end
        end
    end
end
