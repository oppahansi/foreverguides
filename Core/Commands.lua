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
        Util.ClassColored(spec.name),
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
    elseif cmd == "check" then
        GearCheck()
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
