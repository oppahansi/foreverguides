-- Small shared helpers: chat output, colors, links and icons.
local _, ns = ...

local format = string.format

local Util = {}
ns.Util = Util

Util.ADDON_COLOR = "ff21b3db"
Util.GREEN = "ff40ff40"
Util.YELLOW = "ffffd100"
Util.GREY = "ff9d9d9d"
Util.ORANGE = "ffff8000"
Util.WHITE = "ffffffff"
Util.FACTION_COLORS = { A = "ff4a9eff", H = "ffe0403a" }

function Util.Color(text, argb)
    return format("|c%s%s|r", argb, text)
end

function Util.Print(fmt, ...)
    local msg = select("#", ...) > 0 and format(fmt, ...) or fmt
    DEFAULT_CHAT_FRAME:AddMessage(Util.Color(ns.title, Util.ADDON_COLOR) .. ": " .. msg)
end

function Util.QualityColor(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and c.hex then
        return (c.hex:gsub("^|c", ""))
    end
    return Util.WHITE
end

-- An item hyperlink built from guide data, so it works before the client has cached the item.
function Util.ItemLink(id, name, q)
    return format("|c%s|Hitem:%d::::::::::::|h[%s]|h|r", Util.QualityColor(q), id, name or ("item:" .. id))
end

function Util.IconPath(icon)
    if not icon then
        return 134400 -- question mark
    end
    if type(icon) == "number" then
        return icon
    end
    return "Interface\\Icons\\" .. icon
end

function Util.IconString(icon, size)
    return format("|T%s:%d|t", Util.IconPath(icon), size or 14)
end

function Util.FormatEP(ep)
    if not ep then
        return "-"
    end
    return format("%.1f", ep)
end

-- Hex "#RRGGBB" to "ffrrggbb".
function Util.HexToARGB(hex)
    hex = (hex or "#ffffff"):gsub("#", "")
    return "ff" .. hex:lower()
end

function Util.ClassColored(text, class)
    class = class or (ns.Data and ns.Data.class)
    return Util.Color(text, class and Util.HexToARGB(class.color) or Util.WHITE)
end

-- "Fury (raid list)" while the raid lists are shown and the spec has one; plain otherwise.
function Util.ListName(spec)
    if spec.raidList then
        return spec.name .. " " .. Util.Color("(" .. ns.L["raid list"] .. ")", Util.GREY)
    end
    return spec.name
end

-- Whether a spec belongs to the player's class and side. Other guides can be browsed, but the player's gear and
-- upgrades are not compared with them.
function Util.IsOwnGuide(spec)
    return spec.class == ns.Data.class
end

-- "30303213002-0505300451221-" -> { {3,0,3,...}, {0,5,0,...}, {} }: ranks per tree in layout order.
function Util.ParseTalentString(str)
    local trees = { {}, {}, {} }
    local tree = 1
    for char in (str or ""):gmatch(".") do
        if char == "-" then
            tree = tree + 1
        elseif trees[tree] then
            local ranks = trees[tree]
            ranks[#ranks + 1] = tonumber(char) or 0
        end
    end
    return trees
end

-- Debounce: the call runs once, `delay` seconds after the last request.
function Util.Debounce(delay, fn)
    local pending
    return function()
        if pending then
            pending:Cancel()
        end
        pending = C_Timer.NewTimer(delay, function()
            pending = nil
            fn()
        end)
    end
end
