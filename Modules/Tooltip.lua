-- Item tooltip lines: guide rank, EP and upgrade marker for your spec.
local _, ns = ...

local L = ns.L
local Util = ns.Util
local format = string.format

local Tooltip = ns:NewModule("Tooltip")

local function RankText(entry)
    if entry.bis then
        return Util.Color(L["BiS"], Util.ORANGE)
    end
    return Util.Color(format(L["RANK_N"], entry.rank), Util.YELLOW)
end

local function SpecLine(tooltip, spec, entry, isCurrent, upgrade)
    local opts = ns.db.tooltip
    local left = Util.Color(ns.title, Util.ADDON_COLOR)
        .. " "
        .. (isCurrent and Util.ClassColored(spec.name) or spec.name)
    local right = RankText(entry) .. " " .. entry.group.key
    if opts.showEP and entry.pick.ep then
        right = right .. Util.Color(" EP " .. Util.FormatEP(entry.pick.ep), Util.GREY)
    end
    if upgrade then
        right = right .. " " .. Util.Color(L["Upgrade"], Util.GREEN)
    end
    tooltip:AddDoubleLine(left, right)
end

local function AddLines(tooltip, itemId, link)
    local opts = ns.db.tooltip
    if not opts.enabled or not ns.Data:HasData() then
        return
    end
    local current = ns.Spec:Get()
    if not current then
        return
    end

    local entry = current.itemIndex[itemId]
    if entry then
        local upgrade = opts.upgrade and ns.Gear:IsUpgrade(current, itemId)
        SpecLine(tooltip, current, entry, true, upgrade)
    elseif opts.estimateEP and link then
        local equipLoc = select(4, (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(link))
        if equipLoc and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE" and equipLoc ~= "INVTYPE_BAG" then
            local ep = ns.Gear:GetEP(current, itemId, link)
            if ep then
                tooltip:AddDoubleLine(
                    Util.Color(ns.title, Util.ADDON_COLOR) .. " " .. Util.ClassColored(current.name),
                    Util.Color(L["EP"] .. " ~" .. Util.FormatEP(ep), Util.GREY)
                )
            end
        end
    end

    if opts.otherSpecs then
        local list = ns.Data.class.itemSpecs[itemId]
        if list then
            for _, item in ipairs(list) do
                if item.spec ~= current then
                    SpecLine(tooltip, item.spec, item.entry, false, false)
                end
            end
        end
    end

    if opts.otherClasses then
        local classes = ns.Data:GetOtherClassRanks(itemId)
        for _, class in ipairs(classes or {}) do
            local parts = {}
            for _, spec in ipairs(class.specs) do
                local rank = spec.bis and Util.Color(L["BiS"], Util.ORANGE)
                    or Util.Color(format(L["RANK_N"], spec.rank), Util.YELLOW)
                parts[#parts + 1] = spec.name .. " " .. rank
            end
            tooltip:AddLine(
                Util.Color(class.name, class.color) .. ": " .. table.concat(parts, ", "),
                0.8,
                0.8,
                0.8,
                true
            )
        end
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
            local id = (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(link)
            return id, link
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
