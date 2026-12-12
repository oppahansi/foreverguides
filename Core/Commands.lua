-- Slash commands (/fg, /foreverguides) and the AddOns compartment entry.
local _, ns = ...

local L = ns.L
local Util = ns.Util

local function SpecKeys()
    local keys = {}
    for _, spec in ipairs(ns.Data:GetSpecs()) do
        keys[#keys + 1] = spec.key
    end
    return table.concat(keys, ", ")
end

local function GearCheck()
    local spec = ns.Spec:Get()
    if not spec then
        Util.Print(L["NO_DATA"])
        return
    end
    local rows, counts = ns.Gear:Evaluate(spec)
    Util.Print(
        L["GEAR_SUMMARY"],
        Util.ClassColored(Util.ListName(spec)),
        counts.bis,
        #rows,
        counts.listed,
        counts.offlist,
        counts.empty
    )
    for _, row in ipairs(rows) do
        if row.status ~= "bis" and row.bis then
            local bis = row.bis
            Util.Print("  %s: %s -> %s", row.slot, row.link or L["Empty"], Util.ItemLink(bis.id, bis.name, bis.q))
        end
    end
end

-- /fg ep <item link>: how the EP estimate for an item is made, next to the guide's value.
local function ExplainEP(arg)
    local spec = ns.Spec:Get()
    local link = arg:match("|H(item:[^|]+)|h")
    if not spec or not link then
        Util.Print(L["EP_USAGE"])
        return
    end
    local itemId = tonumber(link:match("item:(%d+)"))
    local ep, breakdown, unknown, unparsed = ns.Gear:EstimateEP(spec, link)
    if not breakdown then
        Util.Print(L["EP_NOT_CACHED"])
        return
    end
    local entry = spec.itemIndex[itemId]
    local guide = ""
    if entry then
        guide = string.format(
            ", %s %s (%s)",
            L["guide"],
            Util.FormatEP(entry.pick.ep),
            entry.bis and L["BiS"] or ("#" .. entry.rank)
        )
    end
    Util.Print("%s %s: %s ~%s%s", arg, Util.ClassColored(spec.name), L["estimate"], Util.FormatEP(ep), guide)
    for _, b in ipairs(breakdown) do
        Util.Print("  %s %g x %.2f = %.1f", b.stat, b.value, b.weight, b.value * b.weight)
    end
    if #unknown > 0 then
        Util.Print("  %s: %s", L["unmapped stats"], table.concat(unknown, ", "))
    end
    if #unparsed > 0 then
        Util.Print("  %s: %s", L["unparsed Equip lines"], table.concat(unparsed, " | "))
    end
end

local function SetSpec(arg)
    if arg == "" then
        Util.Print(L["SPEC_UNKNOWN"], "", SpecKeys())
    elseif arg == "auto" then
        ns.Spec:Set(false)
        local spec = ns.Spec:Get()
        Util.Print(L["SPEC_AUTO"], spec and spec.name or "-")
    elseif ns.Spec:Set(arg) then
        Util.Print(L["SPEC_SET"], ns.Spec:Get().name)
    else
        Util.Print(L["SPEC_UNKNOWN"], arg, SpecKeys())
    end
end

local function HandleSlash(input)
    local cmd, arg = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()

    if not ns.Data:HasData() then
        Util.Print(L["NO_DATA"])
        return
    end

    if cmd == "" then
        ns.MainFrame:Toggle()
    elseif cmd == "options" or cmd == "config" or cmd == "settings" then
        ns.MainFrame:Open("options")
    elseif ns.MainFrame:HasPage(cmd) then
        ns.MainFrame:Open(cmd)
    elseif cmd == "spec" then
        SetSpec(arg:lower())
    elseif cmd == "raid" or cmd == "preraid" or cmd == "pre" then
        ns.Data:SetPhase(cmd == "raid" and "raid" or "pre")
        Util.Print(cmd == "raid" and L["PHASE_SET_RAID"] or L["PHASE_SET_PRE"])
    elseif cmd == "check" then
        GearCheck()
    elseif cmd == "ep" then
        ExplainEP(arg)
    elseif cmd == "dungeon" then
        ns.Dungeon:Announce(true)
    else
        Util.Print(L["SLASH_HELP"])
    end
end

SLASH_FOREVERGUIDES1 = "/fg"
SLASH_FOREVERGUIDES2 = "/foreverguides"
SlashCmdList.FOREVERGUIDES = HandleSlash

-- Referenced by ## AddonCompartmentFunc in the TOC.
function ForeverGuides_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then
        ns.MainFrame:Open("options")
    else
        ns.MainFrame:Toggle()
    end
end
