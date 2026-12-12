-- The main guide window: side, class and spec pickers, page list on the left, page content on the right.
local _, ns = ...

local L = ns.L
local UI = ns.UI
local Util = ns.Util
local Skin = ns.Skin
local C = Skin.C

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

local frame, sidebar, body, sideButton, classButton, specButton, menu, current
local browsed -- spec of another class or side shown in the window; nil = the player's spec

local function SelectedSpec()
    return browsed or ns.Spec:Get()
end

local function RenderPage(page, resetScroll)
    local spec = SelectedSpec()
    if page.Build then
        if not page.panel then
            -- Custom pages scroll too, so they fit at any window scale.
            local scroll = Skin.ScrollFrame(body)
            scroll:SetPoint("TOPLEFT", 0, 0)
            scroll:SetPoint("BOTTOMRIGHT", -14, 0)
            local child = CreateFrame("Frame", nil, scroll)
            child:SetSize(body:GetWidth() - 14, page.height or 600)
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
        button:SetSelected(button.page == page)
    end
    RenderPage(page, true)
    if page.canvas then
        page.canvas.scroll:Show()
    end
    if page.panel then
        page.panel:Show()
    end
end

local function SetButtonText(button, text)
    button:SetText(text)
    button:SetWidth(math.max(90, button:GetFontString():GetStringWidth() + 30))
end

local FACTION_NAMES = { A = "Alliance", H = "Horde" }

local function UpdatePickers()
    local spec = SelectedSpec()
    if not spec then
        SetButtonText(sideButton, "-")
        SetButtonText(classButton, "-")
        SetButtonText(specButton, "-")
        return
    end
    local faction = spec.class.faction
    SetButtonText(sideButton, Util.Color(L[FACTION_NAMES[faction]], Util.FACTION_COLORS[faction]))
    SetButtonText(classButton, Util.ClassColored(spec.class.name, spec.class))
    local name = spec.name
    if not browsed and ns.Spec:IsAuto() then
        name = name .. " " .. Util.Color("(" .. L["auto"] .. ")", Util.GREY)
    end
    SetButtonText(specButton, name)
end

-- Shows another class's or side's spec in the window, or the player's own (nil). Tooltips, gear check and the dungeon helper
-- keep using the player's spec.
local function Browse(spec)
    browsed = spec
    if frame and frame:IsShown() then
        UpdatePickers()
        if current then
            RenderPage(current, true)
        end
    end
end

-- Shows a class's guide for a side; the player's own class and side shows the player's spec again.
local function BrowseClass(token, faction, specKey)
    local class = ns.Data:GetClass(token, faction)
    if not class or class == ns.Data.class then
        Browse(nil)
        return
    end
    if not specKey and token == ns.Data.class.token then
        specKey = ns.Spec:Get().key
    end
    Browse(class.specByKey[specKey] or class.specs[1])
end

local MENU_WIDTH, MENU_ROW = 220, 22

local function CreateMenuRow(index)
    local b = CreateFrame("Button", nil, menu)
    b:SetSize(MENU_WIDTH - 2, MENU_ROW)
    b:SetPoint("TOPLEFT", 1, -1 - (index - 1) * MENU_ROW)
    Skin.Hover(b, C.accent, 0.18)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetColorTexture(unpack(C.accent))
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    b.bar:SetWidth(3)
    b.text = Skin.Text(b)
    b.text:SetPoint("LEFT", 12, 0)
    b:SetScript("OnClick", function(self)
        menu:Hide()
        self.entry.onClick()
    end)
    return b
end

-- Opens the menu under a button, or closes it if it is open there. entries: { { text, selected, onClick } }
local function ToggleMenu(button, entries)
    if not menu then
        menu = CreateFrame("Frame", nil, frame)
        menu:SetFrameStrata("DIALOG")
        Skin.Fill(menu, C.side)
        Skin.Border(menu, C.accent)
        menu:EnableMouse(true)
        menu:Hide()
        menu.rows = {}
    end
    if menu:IsShown() and menu.owner == button then
        menu:Hide()
        return
    end
    menu.owner = button
    for i, entry in ipairs(entries) do
        local row = menu.rows[i] or CreateMenuRow(i)
        menu.rows[i] = row
        row.entry = entry
        row.text:SetText(entry.text)
        row.bar:SetShown(entry.selected)
        row:Show()
    end
    for i = #entries + 1, #menu.rows do
        menu.rows[i]:Hide()
    end
    menu:SetSize(MENU_WIDTH, #entries * MENU_ROW + 2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    menu:Show()
end

local function SideEntries()
    local spec = SelectedSpec()
    local entries = {}
    if not spec then
        return entries
    end
    for i, faction in ipairs({ "A", "H" }) do
        entries[i] = {
            text = Util.Color(L[FACTION_NAMES[faction]], Util.FACTION_COLORS[faction]),
            selected = faction == spec.class.faction,
            onClick = function()
                BrowseClass(spec.class.token, faction, spec.key)
            end,
        }
    end
    return entries
end

local function ClassEntries()
    local spec = SelectedSpec()
    local entries = {}
    if not spec then
        return entries
    end
    for _, class in ipairs(ns.Data:GetClassList()) do
        entries[#entries + 1] = {
            text = Util.Color(class.name, class.color),
            selected = class.token == spec.class.token,
            onClick = function()
                BrowseClass(class.token, spec.class.faction)
            end,
        }
    end
    return entries
end

local function SpecEntries()
    local shown = SelectedSpec()
    local entries = {}
    if not browsed then
        entries[1] = {
            text = L["Detect from talents"],
            selected = ns.Spec:IsAuto(),
            onClick = function()
                ns.Spec:Set(false)
                UpdatePickers()
            end,
        }
    end
    for _, spec in ipairs(shown and shown.class.specs or {}) do
        entries[#entries + 1] = {
            text = spec.name,
            selected = spec == shown and (browsed ~= nil or not ns.Spec:IsAuto()),
            onClick = function()
                if not Util.IsOwnGuide(spec) then
                    Browse(spec)
                    return
                end
                ns.Spec:Set(spec.key)
                UpdatePickers() -- also when the detected spec is picked: only "(auto)" goes away then
            end,
        }
    end
    return entries
end

-- Sidebar entry: dim text, with an accent bar and tint while its page is shown.
local function CreateNavButton(page)
    local b = CreateFrame("Button", nil, sidebar)
    b:SetHeight(30)
    local tint = b:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints()
    tint:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.10)
    local bar = b:CreateTexture(nil, "ARTWORK")
    bar:SetColorTexture(unpack(C.accent))
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(3)
    Skin.Hover(b, C.text, 0.04)
    local text = Skin.Text(b)
    text:SetPoint("LEFT", 18, 0)
    text:SetText(page.title)
    b.page = page
    function b:SetSelected(selected)
        tint:SetShown(selected)
        bar:SetShown(selected)
        text:SetTextColor(unpack(selected and C.text or C.dim))
    end
    b:SetSelected(false)
    b:SetScript("OnClick", function()
        ShowPage(page.key)
    end)
    return b
end

local function Build()
    frame = UI.CreateWindow("ForeverGuidesMainFrame", ns.title, 860, 560, "main")
    frame:SetScale(ns.db.window.scale or 1)
    frame.header:Hide() -- the title is in the sidebar instead

    sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", 1, -1)
    sidebar:SetPoint("BOTTOMLEFT", 1, 1)
    sidebar:SetWidth(170)
    Skin.Fill(sidebar, C.side)
    local edge = sidebar:CreateTexture(nil, "BORDER")
    edge:SetColorTexture(unpack(C.border))
    edge:SetPoint("TOPRIGHT")
    edge:SetPoint("BOTTOMRIGHT")
    edge:SetWidth(1)

    local logo = sidebar:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\Icons\\INV_Misc_Book_11")
    logo:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    logo:SetSize(34, 34)
    logo:SetPoint("TOPLEFT", 14, -14)
    local title = Skin.Text(sidebar, "heading")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, -3)
    title:SetText("Forever" .. Util.Color("Guides", Util.ADDON_COLOR))
    local version = Skin.Text(sidebar, "tiny", C.dim)
    version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    version:SetPoint("RIGHT", sidebar, "RIGHT", -6, 0)
    version:SetWordWrap(false)
    version:SetText("v" .. ns.version)
    local updated = ns.Data.class and ns.Data.class.updated
    if updated then
        local dataText = Skin.Text(sidebar, "tiny", C.dim)
        dataText:SetPoint("BOTTOMLEFT", 18, 14)
        dataText:SetText(L["guide data"] .. " " .. updated)
    end

    sidebar.buttons = {}
    for i, page in ipairs(pages) do
        local b = CreateNavButton(page)
        b:SetPoint("TOPLEFT", 0, -76 - (i - 1) * 31)
        b:SetPoint("RIGHT", -1, 0)
        sidebar.buttons[i] = b
    end

    local sideLabel = Skin.Text(frame, "normal", C.dim)
    sideLabel:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 22, -20)
    sideLabel:SetText(L["Side:"])
    sideButton = UI.CreateButton(frame, "", 90, function(self)
        ToggleMenu(self, SideEntries())
    end)
    sideButton:SetPoint("LEFT", sideLabel, "RIGHT", 8, 0)

    local classLabel = Skin.Text(frame, "normal", C.dim)
    classLabel:SetPoint("LEFT", sideButton, "RIGHT", 14, 0)
    classLabel:SetText(L["Class:"])
    classButton = UI.CreateButton(frame, "", 90, function(self)
        ToggleMenu(self, ClassEntries())
    end)
    classButton:SetPoint("LEFT", classLabel, "RIGHT", 8, 0)

    local specLabel = Skin.Text(frame, "normal", C.dim)
    specLabel:SetPoint("LEFT", classButton, "RIGHT", 14, 0)
    specLabel:SetText(L["Spec:"])
    specButton = UI.CreateButton(frame, "", 90, function(self)
        ToggleMenu(self, SpecEntries())
    end)
    specButton:SetPoint("LEFT", specLabel, "RIGHT", 8, 0)

    body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 22, -50)
    body:SetPoint("BOTTOMRIGHT", -12, 14)

    frame:SetScript("OnShow", function()
        UpdatePickers()
        ShowPage(ns.db.window.tab)
    end)
    frame:SetScript("OnHide", function()
        if menu then
            menu:Hide()
        end
    end)
    frame:RestorePosition()
end

local function RefreshIfShown(message)
    if not frame or not frame:IsShown() then
        return
    end
    UpdatePickers()
    if current and (not current.refreshOn or current.refreshOn[message]) then
        RenderPage(current, message == "SPEC_CHANGED" and not browsed)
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

-- Shows the player's own spec again after browsing.
function MainFrame:ShowOwn()
    Browse(nil)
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
    -- The classes were rebuilt with the other gear lists. The player's spec is redrawn on SPEC_CHANGED;
    -- a browsed spec is looked up again in its rebuilt class.
    ns:On("PHASE_CHANGED", function()
        if browsed then
            BrowseClass(browsed.class.token, browsed.class.faction, browsed.key)
        else
            RefreshIfShown("PHASE_CHANGED")
        end
    end)
end
