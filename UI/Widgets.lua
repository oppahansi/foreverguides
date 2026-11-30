-- UI building blocks. A Canvas is a scrollable page that lays out text, item/spell rows and copy
-- boxes top to bottom; its widgets are pooled and reused on every render.
local _, ns = ...

local Util = ns.Util

local UI = {}
ns.UI = UI

local ROW_HEIGHT = 18
local ICON_SIZE = 16

local GetSpellLink = (C_Spell and C_Spell.GetSpellLink) or GetSpellLink
local GetSpellTexture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
local GetItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

-- Icon for a row: its own icon, else the icon of its spell or item.
local function RowIcon(info)
    if info.icon ~= nil then
        return info.icon
    end
    if info.spell and GetSpellTexture then
        return GetSpellTexture(info.spell)
    end
    if info.item and GetItemIcon then
        return GetItemIcon(info.item)
    end
end

-- ---------------------------------------------------------------------------
-- Frames
-- ---------------------------------------------------------------------------

-- A movable window with title, close button and ESC support. Position is saved in
-- ns.db.window[positionKey].
function UI.CreateWindow(name, title, width, height, positionKey)
    local frame = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(width, height)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.title:SetPoint("TOP", 0, -5)
    frame.title:SetText(title)

    local function RestorePosition()
        frame:ClearAllPoints()
        local pos = ns.db.window[positionKey]
        if pos then
            frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        else
            frame:SetPoint("CENTER")
        end
    end

    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.window[positionKey] = { point, relPoint, x, y }
    end)

    frame.RestorePosition = RestorePosition
    if name then
        tinsert(UISpecialFrames, name) -- close with ESC
    end
    return frame
end

function UI.CreateButton(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 100, 22)
    button:SetText(text)
    if onClick then
        button:SetScript("OnClick", onClick)
    end
    return button
end

function UI.CreateCheckbox(parent, label, tooltip, get, set)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check.label = check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check.label:SetText(label)
    check:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    if tooltip then
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", GameTooltip_Hide)
    end
    function check:Refresh()
        self:SetChecked(get())
    end
    return check
end

-- A number chooser with - and + buttons.
function UI.CreateStepper(parent, label, minValue, maxValue, step, get, set, fmt)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(300, 24)
    local text = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT")
    text:SetText(label)
    local value = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    local minus = UI.CreateButton(frame, "-", 24)
    local plus = UI.CreateButton(frame, "+", 24)
    minus:SetPoint("LEFT", text, "RIGHT", 10, 0)
    value:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    value:SetWidth(40)
    plus:SetPoint("LEFT", value, "RIGHT", 6, 0)

    function frame:Refresh()
        value:SetText(string.format(fmt or "%d", get()))
    end
    local function Change(delta)
        local v = math.min(maxValue, math.max(minValue, get() + delta))
        v = math.floor(v / step + 0.5) * step
        set(v)
        frame:Refresh()
    end
    minus:SetScript("OnClick", function()
        Change(-step)
    end)
    plus:SetScript("OnClick", function()
        Change(step)
    end)
    return frame
end

-- ---------------------------------------------------------------------------
-- Canvas
-- ---------------------------------------------------------------------------

local Canvas = {}
Canvas.__index = Canvas

local function RowOnEnter(self)
    local info = self.info
    if not info then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if info.item then
        GameTooltip:SetItemByID(info.item)
    elseif info.spell then
        GameTooltip:SetSpellByID(info.spell)
    elseif info.tip then
        GameTooltip:SetText(info.tipTitle or info.text or "", 1, 1, 1)
        GameTooltip:AddLine(info.tip, nil, nil, nil, true)
    else
        GameTooltip:SetText(info.text or "", 1, 1, 1)
    end
    if info.extra then -- extra lines under the item/spell tooltip
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(info.extra, 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end

local function RowOnClick(self)
    local info = self.info
    if not info then
        return
    end
    if info.item then
        local link = select(2, (C_Item and C_Item.GetItemInfo or GetItemInfo)(info.item))
            or Util.ItemLink(info.item, info.name, info.q)
        HandleModifiedItemClick(link)
    elseif info.spell and IsModifiedClick("CHATLINK") then
        local link = GetSpellLink and GetSpellLink(info.spell)
        if link then
            ChatEdit_InsertLink(link)
        end
    end
    if info.onClick then
        info.onClick(self)
    end
end

local creators = {
    text = function(content)
        local fs = content:CreateFontString(nil, "ARTWORK")
        fs:SetJustifyH("LEFT")
        fs:SetJustifyV("TOP")
        return fs
    end,
    row = function(content)
        local row = CreateFrame("Button", nil, content)
        row:SetHeight(ROW_HEIGHT)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ICON_SIZE, ICON_SIZE)
        row.icon:SetPoint("LEFT", 0, 0)
        row.right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.right:SetPoint("RIGHT", -2, 0)
        row.right:SetJustifyH("RIGHT")
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.label:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        row:SetScript("OnEnter", RowOnEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", RowOnClick)
        return row
    end,
    edit = function(content)
        local box = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
        box:SetHeight(20)
        box:SetAutoFocus(false)
        box:SetFontObject("GameFontHighlightSmall")
        box:SetScript("OnEditFocusGained", function(self)
            self:HighlightText()
        end)
        box:SetScript("OnEscapePressed", box.ClearFocus)
        box:SetScript("OnEnterPressed", box.ClearFocus)
        box:SetScript("OnTextChanged", function(self, userInput)
            if userInput then -- read-only: put the original text back
                self:SetText(self.value or "")
                self:HighlightText()
            end
        end)
        return box
    end,
    button = function(content)
        return CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    end,
}

UI.Canvas = Canvas

-- Lets other files add pooled widget kinds and Canvas methods that use them.
function UI.RegisterWidget(kind, create)
    creators[kind] = create
end

function UI.CreateCanvas(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local canvas = setmetatable({ scroll = scroll, content = content, y = 0, used = {}, free = {} }, Canvas)
    scroll:SetScript("OnSizeChanged", function(_, width)
        if width == canvas.lastWidth then
            return
        end
        canvas.lastWidth = width
        content:SetWidth(width)
        if canvas.onResize then
            canvas.onResize()
        end
    end)
    return canvas
end

function Canvas:Width()
    return math.max(200, self.scroll:GetWidth())
end

function Canvas:Acquire(kind)
    local free = self.free[kind]
    local widget = free and tremove(free)
    if not widget then
        widget = creators[kind](self.content)
        widget.kind = kind
    end
    widget:ClearAllPoints()
    widget:Show()
    self.used[#self.used + 1] = widget
    return widget
end

function Canvas:Reset()
    for i = #self.used, 1, -1 do
        local widget = self.used[i]
        widget:Hide()
        widget.info = nil
        local free = self.free[widget.kind]
        if not free then
            free = {}
            self.free[widget.kind] = free
        end
        free[#free + 1] = widget
        self.used[i] = nil
    end
    self.y = 0
end

function Canvas:Finish()
    self.content:SetHeight(math.max(1, self.y + 8))
end

function Canvas:ScrollToTop()
    self.scroll:SetVerticalScroll(0)
end

function Canvas:Gap(px)
    self.y = self.y + (px or 8)
end

-- opts: font, color {r,g,b}, indent, gap
function Canvas:Text(text, opts)
    opts = opts or {}
    local indent = opts.indent or 0
    local fs = self:Acquire("text")
    fs:SetFontObject(opts.font or "GameFontHighlight")
    fs:SetTextColor(unpack(opts.color or { 1, 1, 1 }))
    fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent, -self.y)
    fs:SetWidth(self:Width() - indent - 4)
    fs:SetText(text or "")
    self.y = self.y + fs:GetStringHeight() + (opts.gap or 4)
    return fs
end

function Canvas:Heading(text)
    if self.y > 0 then
        self:Gap(8)
    end
    return self:Text(text, { font = "GameFontNormalLarge", color = { 1, 0.82, 0 }, gap = 6 })
end

function Canvas:Subheading(text, indent)
    return self:Text(text, { font = "GameFontNormal", color = { 1, 0.82, 0 }, indent = indent, gap = 3 })
end

function Canvas:Note(text, indent)
    return self:Text(text, { font = "GameFontHighlightSmall", color = { 0.65, 0.65, 0.65 }, indent = indent })
end

-- info: { icon, text, right, indent, item = id | spell = id | tip = text, name, q, onClick }
function Canvas:Row(info)
    self:PlaceRow(info, info.indent or 0, self:Width() - (info.indent or 0) - 4)
    self.y = self.y + ROW_HEIGHT + 2
end

function Canvas:PlaceRow(info, x, width)
    local row = self:Acquire("row")
    row.info = info
    row:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -self.y)
    row:SetWidth(width)
    local icon = RowIcon(info)
    if icon ~= false then
        row.icon:SetTexture(Util.IconPath(icon))
        row.icon:SetWidth(ICON_SIZE)
        row.icon:Show()
    else
        row.icon:SetWidth(1)
        row.icon:Hide()
    end
    row.label:SetText(info.text or "")
    row.right:SetText(info.right or "")
    return row
end

-- Rows in `columns` columns, filled top to bottom then left to right (reading order of a list).
function Canvas:RowGrid(infos, columns, indent)
    indent = indent or 0
    local gap = 16
    local width = (self:Width() - indent - 4 - gap * (columns - 1)) / columns
    local perColumn = math.ceil(#infos / columns)
    local top = self.y
    for i, info in ipairs(infos) do
        local column = math.floor((i - 1) / perColumn)
        self.y = top + ((i - 1) % perColumn) * (ROW_HEIGHT + 2)
        self:PlaceRow(info, indent + column * (width + gap), width)
    end
    self.y = top + perColumn * (ROW_HEIGHT + 2)
end

-- A read-only box with selectable text (talent strings, links).
function Canvas:CopyBox(value, indent)
    indent = indent or 0
    local box = self:Acquire("edit")
    box.value = value
    box:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent + 6, -self.y)
    box:SetWidth(self:Width() - indent - 16)
    box:SetText(value)
    box:SetCursorPosition(0)
    self.y = self.y + 24
    return box
end

function Canvas:Button(text, onClick, width, indent)
    local button = self:Acquire("button")
    button:SetSize(width or 140, 22)
    button:SetText(text)
    button:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent or 0, -self.y)
    button:SetScript("OnClick", onClick)
    self.y = self.y + 26
    return button
end
