-- Minimap button (LibDataBroker launcher + LibDBIcon), using the Equipment Manager icon.
local _, ns = ...

local L = ns.L
local Util = ns.Util

local MinimapButton = ns:NewModule("MinimapButton")

local LDB_NAME = "ForeverGuides"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_Book_11"

-- The Equipment Manager tab icon from the character sheet. Its texture and crop are read from the
-- game's own frame, so the button matches whatever this client draws there.
local function EquipmentManagerIcon()
    local tab = _G.PaperDollSidebarTab3
    local icon = tab and tab.Icon
    local texture = icon and icon.GetTexture and icon:GetTexture()
    if texture then
        local ulx, uly, _, lly, urx = icon:GetTexCoord()
        return texture, { ulx, urx, uly, lly }
    end
    -- The same tab image on clients without that frame; checked so a missing file never shows a green box.
    local path = "Interface\\PaperDollInfoFrame\\PaperDollSidebarTabs"
    local probe = UIParent:CreateTexture()
    local ok = probe:SetTexture(path)
    probe:Hide()
    if ok then
        return path, { 0.015625, 0.53125, 0.46875, 0.60546875 }
    end
    return FALLBACK_ICON, nil
end

local DBIcon

function MinimapButton:OnEnable()
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not LDB or not DBIcon then
        return
    end
    local icon, coords = EquipmentManagerIcon()
    local launcher = LDB:NewDataObject(LDB_NAME, {
        type = "launcher",
        text = ns.title,
        icon = icon,
        iconCoords = coords,
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.MainFrame:Open("options")
            else
                ns.MainFrame:Toggle()
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine(Util.Color(ns.title, Util.ADDON_COLOR))
            local spec = ns.Spec:Get()
            if spec then
                tooltip:AddLine(Util.ClassColored(spec.name), 1, 1, 1)
            end
            tooltip:AddLine(" ")
            tooltip:AddLine(L["Left-click: open the guide"], 0.8, 0.8, 0.8)
            tooltip:AddLine(L["Right-click: options"], 0.8, 0.8, 0.8)
            tooltip:AddLine(L["Drag: move the button"], 0.8, 0.8, 0.8)
        end,
    })
    DBIcon:Register(LDB_NAME, launcher, ns.db.minimap)
end

function MinimapButton:SetShown(shown)
    ns.db.minimap.hide = not shown
    if not DBIcon then
        return
    end
    if shown then
        DBIcon:Show(LDB_NAME)
    else
        DBIcon:Hide(LDB_NAME)
    end
end
