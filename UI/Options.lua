-- Settings: an Options page in the main window and the same controls in the game's AddOns settings.
local _, ns = ...

local L = ns.L
local UI = ns.UI
local Skin = ns.Skin

local Options = ns:NewModule("Options")

local function Setter(tbl, key)
    return function(value)
        ns.db[tbl][key] = value
        ns:Fire("SETTINGS_CHANGED")
    end
end

local function Getter(tbl, key)
    return function()
        return ns.db[tbl][key]
    end
end

-- Builds the controls into `parent` and returns a function that refreshes them from the settings.
local function BuildControls(parent)
    local controls = {}
    local y = -16

    local function Header(text)
        local bar = parent:CreateTexture(nil, "ARTWORK")
        bar:SetColorTexture(unpack(Skin.C.accent))
        bar:SetSize(3, 14)
        bar:SetPoint("TOPLEFT", 0, y)
        local fs = Skin.Text(parent, "heading")
        fs:SetPoint("LEFT", bar, "RIGHT", 8, 0)
        fs:SetText(text)
        y = y - 26
    end

    local function Check(tbl, key, label, tooltip)
        local check = UI.CreateCheckbox(parent, label, tooltip, Getter(tbl, key), Setter(tbl, key))
        check:SetPoint("TOPLEFT", 20, y)
        controls[#controls + 1] = check
        y = y - 26
    end

    Header(L["Tooltips"])
    Check("tooltip", "enabled", L["Add guide lines to item tooltips"])
    Check(
        "tooltip",
        "showEP",
        L["Show the item's EP"],
        L["EP is the stat value from the guide's weights for your spec."]
    )
    Check(
        "tooltip",
        "estimateEP",
        L["Estimate EP for items the guide does not list"],
        L["Calculated from the item's stats and your spec's weights; shown with a ~."]
    )
    Check("tooltip", "upgrade", L["Mark upgrades over your equipped items"])
    Check("tooltip", "otherSpecs", L["Also show ranks for your class's other specs"])
    Check(
        "tooltip",
        "otherClasses",
        L["Also show ranks for other classes"],
        L["One line per class that lists the item, e.g. for gear you could pass on to a friend or an alt."]
    )

    y = y - 8
    Header(L["Gear lists"])
    local raid = UI.CreateCheckbox(parent, L["Use the raid gear lists"], L["RAID_LISTS_TIP"], function()
        return ns.Data.phase == "raid"
    end, function(value)
        ns.Data:SetPhase(value and "raid" or "pre")
    end)
    raid:SetPoint("TOPLEFT", 20, y)
    controls[#controls + 1] = raid
    y = y - 26

    y = y - 8
    Header(L["Dungeons"])
    Check("dungeon", "chat", L["List upgrades in chat when you enter a dungeon"])
    Check("dungeon", "popup", L["Show the upgrade window when you enter a dungeon"])

    y = y - 8
    Header(L["Window"])
    local minimap = UI.CreateCheckbox(parent, L["Show the minimap button"], nil, function()
        return not ns.db.minimap.hide
    end, function(value)
        ns.MinimapButton:SetShown(value)
    end)
    minimap:SetPoint("TOPLEFT", 20, y)
    controls[#controls + 1] = minimap
    y = y - 30
    local picks = UI.CreateStepper(
        parent,
        L["Guide picks shown per slot"],
        1,
        8,
        1,
        Getter("gear", "picks"),
        Setter("gear", "picks")
    )
    picks:SetPoint("TOPLEFT", 22, y)
    controls[#controls + 1] = picks
    y = y - 30
    local scale = UI.CreateStepper(parent, L["Window scale"], 0.5, 2, 0.05, Getter("window", "scale"), function(v)
        ns.db.window.scale = v
        ns.MainFrame:SetScale(v)
        ns.DungeonPopup:SetScale(v)
    end, "%.2f")
    scale:SetPoint("TOPLEFT", 22, y)
    controls[#controls + 1] = scale
    y = y - 40

    local reset = UI.CreateButton(parent, L["Reset settings"], 140, function()
        ns:ResetSettings()
        ns.MainFrame:SetScale(ns.db.window.scale)
        ns.DungeonPopup:SetScale(ns.db.window.scale)
        ns.MinimapButton:SetShown(not ns.db.minimap.hide)
        for _, control in ipairs(controls) do
            control:Refresh()
        end
    end)
    reset:SetPoint("TOPLEFT", 20, y)

    local function Refresh()
        for _, control in ipairs(controls) do
            control:Refresh()
        end
    end
    parent:HookScript("OnShow", Refresh)
    return Refresh
end

UI:RegisterPage({ key = "options", title = L["Options"], order = 100, height = 680, Build = BuildControls })

local category

function Options:OnEnable()
    local panel = CreateFrame("Frame")
    panel.name = ns.title
    BuildControls(panel)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, ns.title)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        category = panel
    end
end

-- Opens the game's settings window on this addon's panel.
function Options:OpenBlizzard()
    if not category then
        return
    end
    if Settings and Settings.OpenToCategory and category.GetID then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(category)
    end
end
