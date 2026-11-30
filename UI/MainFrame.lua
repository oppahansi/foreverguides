-- The main guide window: spec picker, page list on the left, page content on the right.
local _, ns = ...

local L = ns.L
local UI = ns.UI
local Util = ns.Util

local MainFrame = ns:NewModule("MainFrame")

local pages = {} -- ordered { key, title, render(canvas, spec) | build(parent) }
local pageByKey = {}

-- page: { key, title, order, Render = function(canvas, spec) } for canvas pages, or
--       { key, title, order, Build = function(parent) -> refresh } for custom pages.
-- refreshOn lists the internal messages that re-render the page while it is shown.
function UI:RegisterPage(page)
    pages[#pages + 1] = page
    pageByKey[page.key] = page
    table.sort(pages, function(a, b)
        return a.order < b.order
    end)
end

local frame, sidebar, body, specButton, specMenu, current

local function SelectedSpec()
    return ns.Spec:Get()
end

local function RenderPage(page, resetScroll)
    local spec = SelectedSpec()
    if page.Build then
        if not page.panel then
            -- Custom pages scroll too, so they fit at any window scale.
            local scroll = CreateFrame("ScrollFrame", nil, body, "UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT", 4, -4)
            scroll:SetPoint("BOTTOMRIGHT", -28, 4)
            local child = CreateFrame("Frame", nil, scroll)
            child:SetSize(body:GetWidth() - 36, page.height or 600)
            scroll:SetScrollChild(child)
            page.panel = scroll
            page.refresh = page.Build(child)
        end
        if page.refresh then
            page.refresh()
        end
        return
    end
    if not page.canvas then
        page.canvas = UI.CreateCanvas(body)
        page.canvas.scroll:Hide()
        page.canvas.onResize = function()
            if page.rendering then
                -- Measuring text can resize the scroll frame mid-render; redraw once afterwards
                -- instead of starting a second render inside this one (that drew the page twice).
                page.resized = true
            elseif current == page and frame:IsShown() then
                RenderPage(page, false)
            end
        end
    end
    local canvas = page.canvas
    page.rendering = true
    canvas:Reset()
    local ok, err = pcall(function()
        if spec then
            page.Render(canvas, spec)
        else
            canvas:Text(L["NO_DATA"])
        end
    end)
    canvas:Finish()
    page.rendering = false
    if not ok then
        geterrorhandler()(err)
    elseif page.resized then
        page.resized = false
        RenderPage(page, false)
        return
    end
    if resetScroll then
        canvas:ScrollToTop()
    end
end

local function ShowPage(key)
    local page = pageByKey[key] or pages[1]
    if current and current ~= page then
        if current.canvas then
            current.canvas.scroll:Hide()
        end
        if current.panel then
            current.panel:Hide()
        end
    end
    current = page
    ns.db.window.tab = page.key
    for _, button in ipairs(sidebar.buttons) do
        if button.page == page then
            button:LockHighlight()
        else
            button:UnlockHighlight()
        end
    end
    RenderPage(page, true)
    if page.canvas then
        page.canvas.scroll:Show()
    end
    if page.panel then
        page.panel:Show()
    end
end

local function UpdateSpecButton()
    local spec = SelectedSpec()
    local name = spec and spec.name or "-"
    if ns.Spec:IsAuto() then
        name = name .. " " .. Util.Color("(" .. L["auto"] .. ")", Util.GREY)
    end
    specButton:SetText(name)
    specButton:SetWidth(math.max(160, specButton:GetFontString():GetStringWidth() + 30))
end

local function BuildSpecMenu()
    specMenu = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    specMenu:SetFrameStrata("DIALOG")
    specMenu:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    specMenu:SetBackdropColor(0, 0, 0, 0.95)
    specMenu:Hide()
    specMenu:EnableMouse(true)

    local entries = { { key = false, name = L["Detect from talents"] } }
    for _, spec in ipairs(ns.Data:GetSpecs()) do
        entries[#entries + 1] = { key = spec.key, name = spec.name }
    end
    local width = 220
    for i, entry in ipairs(entries) do
        local b = CreateFrame("Button", nil, specMenu)
        b:SetSize(width - 16, 20)
        b:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 20)
        b:SetNormalFontObject("GameFontHighlight")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetText(entry.name)
        b:GetFontString():SetJustifyH("LEFT")
        b:GetFontString():SetPoint("LEFT", 4, 0)
        b:SetScript("OnClick", function()
            specMenu:Hide()
            ns.Spec:Set(entry.key)
        end)
    end
    specMenu:SetSize(width, #entries * 20 + 16)
end

local function Build()
    frame = UI.CreateWindow("ForeverGuidesMainFrame", ns.title, 780, 560, "main")
    frame:SetScale(ns.db.window.scale or 1)

    local specLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    specLabel:SetPoint("TOPLEFT", 16, -34)
    specLabel:SetText(L["Spec:"])

    specButton = UI.CreateButton(frame, "", 160, function()
        if not specMenu then
            BuildSpecMenu()
        end
        specMenu:ClearAllPoints()
        specMenu:SetPoint("TOPLEFT", specButton, "BOTTOMLEFT", 0, -2)
        specMenu:SetShown(not specMenu:IsShown())
    end)
    specButton:SetPoint("LEFT", specLabel, "RIGHT", 8, 0)

    local version = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("TOPRIGHT", -16, -38)
    local updated = ns.Data.class and ns.Data.class.updated
    version:SetText("v" .. ns.version .. (updated and ("  |  " .. L["guide data"] .. " " .. updated) or ""))

    sidebar = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    sidebar:SetPoint("TOPLEFT", 10, -62)
    sidebar:SetPoint("BOTTOMLEFT", 10, 10)
    sidebar:SetWidth(140)
    sidebar.buttons = {}
    for i, page in ipairs(pages) do
        local b = CreateFrame("Button", nil, sidebar)
        b:SetSize(128, 24)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 26)
        b:SetNormalFontObject("GameFontNormal")
        b:SetHighlightFontObject("GameFontHighlight")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetText(page.title)
        b:GetFontString():SetJustifyH("LEFT")
        b:GetFontString():SetPoint("LEFT", 8, 0)
        b.page = page
        b:SetScript("OnClick", function()
            ShowPage(page.key)
        end)
        sidebar.buttons[i] = b
    end

    body = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    body:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 6, 0)
    body:SetPoint("BOTTOMRIGHT", -10, 10)

    frame:SetScript("OnShow", function()
        UpdateSpecButton()
        ShowPage(ns.db.window.tab)
    end)
    frame:SetScript("OnHide", function()
        if specMenu then
            specMenu:Hide()
        end
    end)
    frame:RestorePosition()
end

local function RefreshIfShown(message)
    if not frame or not frame:IsShown() then
        return
    end
    UpdateSpecButton()
    if current and (not current.refreshOn or current.refreshOn[message]) then
        RenderPage(current, message == "SPEC_CHANGED")
    end
end

function MainFrame:Toggle(key)
    if not frame then
        Build()
    end
    if frame:IsShown() and (not key or (current and current.key == key)) then
        frame:Hide()
        return
    end
    if key then
        ns.db.window.tab = key
    end
    if frame:IsShown() then
        ShowPage(key)
    else
        frame:Show()
    end
end

function MainFrame:Open(key)
    if not frame then
        Build()
    end
    if key then
        ns.db.window.tab = key
    end
    if frame:IsShown() then
        ShowPage(ns.db.window.tab)
    else
        frame:Show()
    end
end

function MainFrame:SetScale(scale)
    if frame then
        frame:SetScale(scale)
    end
end

function MainFrame:HasPage(key)
    return pageByKey[key] ~= nil
end

function MainFrame:OnEnable()
    ns:On("SPEC_CHANGED", function()
        RefreshIfShown("SPEC_CHANGED")
    end)
    ns:On("GEAR_CHANGED", function()
        RefreshIfShown("GEAR_CHANGED")
    end)
    ns:On("SETTINGS_CHANGED", function()
        RefreshIfShown("SETTINGS_CHANGED")
    end)
end
