-- UI building blocks. A Canvas is a scrollable page that lays out text, item/spell rows and copy
-- boxes top to bottom; its widgets are pooled and reused on every render.
local _, ns = ...

local Util = ns.Util
local Skin = ns.Skin
local C = Skin.C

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

-- A movable window with a title strip (frame.header, frame.title), close button and ESC support. Position is saved in
-- ns.db.window[positionKey].
function UI.CreateWindow(name, title, width, height, positionKey)
    local frame = CreateFrame("Frame", name, UIParent)
    frame:SetSize(width, height)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:Hide()

    Skin.Fill(frame, C.bg)
    Skin.Border(frame)

    frame.header = CreateFrame("Frame", nil, frame)
    frame.header:SetPoint("TOPLEFT", 1, -1)
    frame.header:SetPoint("TOPRIGHT", -1, -1)
    frame.header:SetHeight(32)
    Skin.Fill(frame.header, C.side)
    frame.title = Skin.Text(frame.header, "heading")
    frame.title:SetPoint("LEFT", 12, 0)
    frame.title:SetText(title)

    local close = UI.CreateButton(frame, "x", 22, function()
        frame:Hide()
    end)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetFrameLevel(frame.header:GetFrameLevel() + 5)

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
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 100, 22)
    Skin.Fill(button, C.row)
    Skin.Border(button)
    button:SetNormalFontObject(Skin.Font("normal"))
    button:SetText(text)
    button:SetScript("OnEnter", function(self)
        self:SetBorderColor(C.accent)
    end)
    button:SetScript("OnLeave", function(self)
        self:SetBorderColor(C.border)
    end)
    if onClick then
        button:SetScript("OnClick", onClick)
    end
    return button
end

-- An on/off switch with a label.
function UI.CreateCheckbox(parent, label, tooltip, get, set)
    local check = CreateFrame("Button", nil, parent)
    local box = CreateFrame("Frame", nil, check)
    box:SetSize(32, 16)
    box:SetPoint("LEFT")
    local fill = Skin.Fill(box, C.row)
    Skin.Border(box)
    local knob = box:CreateTexture(nil, "ARTWORK")
    knob:SetSize(12, 12)
    check.label = Skin.Text(check)
    check.label:SetPoint("LEFT", box, "RIGHT", 10, 0)
    check.label:SetText(label)
    check:SetSize(42 + check.label:GetStringWidth(), 24)

    function check:Refresh()
        local on = get()
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
        knob:SetColorTexture(unpack(on and C.onAccent or C.dim))
        fill:SetColorTexture(unpack(on and C.accent or C.row))
    end
    check:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    check:SetScript("OnEnter", function(self)
        box:SetBorderColor(C.accent)
        if tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(label, 1, 1, 1)
            GameTooltip:AddLine(tooltip, nil, nil, nil, true)
            GameTooltip:Show()
        end
    end)
    check:SetScript("OnLeave", function()
        box:SetBorderColor(C.border)
        GameTooltip_Hide()
    end)
    return check
end

-- A number chooser with - and + buttons.
function UI.CreateStepper(parent, label, minValue, maxValue, step, get, set, fmt)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(300, 24)
    local text = Skin.Text(frame)
    text:SetPoint("LEFT")
    text:SetText(label)
    local value = Skin.Text(frame, "normal", C.accent)
    value:SetJustifyH("CENTER")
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
        row.icon:SetPoint("LEFT", 2, 0)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        Skin.Fill(row, C.row)
        row.right = Skin.Text(row, "small")
        row.right:SetPoint("RIGHT", -6, 0)
        row.right:SetJustifyH("RIGHT")
        row.label = Skin.Text(row)
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.label:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        Skin.Hover(row, C.accent, 0.12)
        row:SetScript("OnEnter", RowOnEnter)
        row:SetScript("OnLeave", GameTooltip_Hide)
        row:SetScript("OnClick", RowOnClick)
        return row
    end,
    edit = function(content)
        local box = CreateFrame("EditBox", nil, content)
        box:SetHeight(20)
        box:SetAutoFocus(false)
        box:SetFontObject(Skin.Font("small"))
        box:SetTextInsets(7, 7, 0, 0)
        Skin.Fill(box, C.input)
        Skin.Border(box)
        box:SetScript("OnEditFocusGained", function(self)
            self:SetBorderColor(C.accent)
            self:HighlightText()
        end)
        box:SetScript("OnEditFocusLost", function(self)
            self:SetBorderColor(C.border)
            self:HighlightText(0, 0)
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
        return UI.CreateButton(content, "")
    end,
    bar = function(content) -- accent bar left of a heading
        local bar = content:CreateTexture(nil, "ARTWORK")
        bar:SetColorTexture(unpack(C.accent))
        bar:SetSize(3, 14)
        return bar
    end,
}

UI.Canvas = Canvas

-- Lets other files add pooled widget kinds and Canvas methods that use them.
function UI.RegisterWidget(kind, create)
    creators[kind] = create
end

function UI.CreateCanvas(parent)
    local scroll = Skin.ScrollFrame(parent)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -14, 0)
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

-- opts: font (a Skin.Font size), color {r,g,b}, indent, gap
function Canvas:Text(text, opts)
    opts = opts or {}
    local indent = opts.indent or 0
    local fs = self:Acquire("text")
    fs:SetFontObject(Skin.Font(opts.font or "normal"))
    fs:SetTextColor(unpack(opts.color or C.text))
    fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent, -self.y)
    fs:SetWidth(self:Width() - indent - 4)
    fs:SetText(text or "")
    self.y = self.y + fs:GetStringHeight() + (opts.gap or 4)
    return fs
end

-- The first heading of a page is its title; later ones get an accent bar.
function Canvas:Heading(text)
    if self.y == 0 then
        return self:Text(text, { font = "title", gap = 8 })
    end
    self:Gap(8)
    self:Acquire("bar"):SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -self.y)
    return self:Text(text, { font = "heading", indent = 11, gap = 6 })
end

function Canvas:Subheading(text, indent)
    return self:Text(text, { color = C.accent, indent = indent, gap = 3 })
end

function Canvas:Note(text, indent)
    return self:Text(text, { font = "small", color = C.dim, indent = indent })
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
    box:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent, -self.y)
    box:SetWidth(self:Width() - indent - 4)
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
