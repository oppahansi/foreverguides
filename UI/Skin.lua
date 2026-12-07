-- Flat dark skin: palette, fonts and the plain-texture pieces the widgets are built from.
local _, ns = ...

local Skin = {}
ns.Skin = Skin

-- The palette of VG Loot, so the windows match. VG Consumables has the same flat layout in charcoal and orange.
Skin.C = {
    bg = { 0.043, 0.051, 0.067, 0.97 },
    side = { 0.063, 0.071, 0.090, 1 },
    panel = { 0.086, 0.098, 0.122, 1 },
    row = { 0.102, 0.114, 0.141, 1 },
    border = { 0.165, 0.184, 0.220, 1 },
    input = { 0.027, 0.033, 0.045, 1 },
    text = { 0.90, 0.93, 0.97, 1 },
    dim = { 0.53, 0.58, 0.65, 1 },
    accent = { 0.13, 0.70, 0.86, 1 },
    onAccent = { 0.03, 0.07, 0.10, 1 },
}
local C = Skin.C

-- ---------------------------------------------------------------------------
-- Fonts
-- ---------------------------------------------------------------------------

local SIZES = { title = 18, heading = 14, normal = 12, small = 11, tiny = 10 }

-- Expressway is not shipped (its license does not allow that); these are the copies VG Loot looks for.
local FONT_FILES = {
    "Interface\\AddOns\\VGLoot\\Media\\Expressway.ttf",
    "Interface\\AddOns\\VGConsumables\\Media\\Expressway.ttf",
    "Interface\\AddOns\\ElvUI\\Core\\Media\\Fonts\\Expressway.ttf",
    "Interface\\AddOns\\ElvUI\\Media\\Fonts\\Expressway.ttf",
}

local fontPath
local fonts = {}

local function FontPath()
    if fontPath then
        return fontPath
    end
    local probe = CreateFont("ForeverGuidesFontProbe")
    local function Works(path)
        if not path then
            return false
        end
        local ok, result = pcall(probe.SetFont, probe, path, 12, "")
        local set = ok and result ~= false and probe:GetFont()
        return set and set:lower() == path:lower()
    end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local shared = media and media:Fetch("font", "Expressway", true)
    if Works(shared) then
        fontPath = shared
    else
        for _, path in ipairs(FONT_FILES) do
            if Works(path) then
                fontPath = path
                break
            end
        end
    end
    fontPath = fontPath or STANDARD_TEXT_FONT
    return fontPath
end

-- Font object by size name. Created on first use, when every addon that could register a font has loaded.
function Skin.Font(size)
    local font = fonts[size]
    if not font then
        font = CreateFont("ForeverGuidesFont_" .. size)
        font:SetFont(FontPath(), SIZES[size], "")
        font:SetTextColor(unpack(C.text))
        fonts[size] = font
    end
    return font
end

function Skin.Text(parent, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(Skin.Font(size or "normal"))
    fs:SetTextColor(unpack(color or C.text))
    fs:SetJustifyH("LEFT")
    return fs
end

-- ---------------------------------------------------------------------------
-- Surfaces
-- ---------------------------------------------------------------------------

function Skin.Fill(frame, color, layer)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(unpack(color))
    return texture
end

-- Adds a 1px border; frame:SetBorderColor(color) recolors it.
function Skin.Border(frame, color)
    local edges = {}
    local function Edge(from, to, setSize)
        local texture = frame:CreateTexture(nil, "BORDER")
        texture:SetPoint(from)
        texture:SetPoint(to)
        texture[setSize](texture, 1)
        edges[#edges + 1] = texture
    end
    Edge("TOPLEFT", "TOPRIGHT", "SetHeight")
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight")
    Edge("TOPLEFT", "BOTTOMLEFT", "SetWidth")
    Edge("TOPRIGHT", "BOTTOMRIGHT", "SetWidth")
    function frame:SetBorderColor(c)
        for _, texture in ipairs(edges) do
            texture:SetColorTexture(unpack(c))
        end
    end
    frame:SetBorderColor(color or C.border)
end

-- Highlight shown while the mouse is over a button.
function Skin.Hover(button, color, alpha)
    local texture = button:CreateTexture(nil, "HIGHLIGHT")
    texture:SetAllPoints()
    texture:SetColorTexture(color[1], color[2], color[3], alpha)
end

-- ---------------------------------------------------------------------------
-- Scrolling
-- ---------------------------------------------------------------------------

local WHEEL_STEP = 40
local BAR_WIDTH = 6

-- A scroll frame with a thin bar in the 12px right of it. The caller anchors it and sets the child.
function Skin.ScrollFrame(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local bar = CreateFrame("Slider", nil, scroll)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(BAR_WIDTH)
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
    Skin.Fill(bar, C.side)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.6)
    thumb:SetSize(BAR_WIDTH, 30)
    bar:SetThumbTexture(thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetValue(0)
    bar:Hide()

    bar:SetScript("OnValueChanged", function(_, value)
        scroll:SetVerticalScroll(value)
    end)
    scroll:SetScript("OnVerticalScroll", function(_, offset)
        if math.abs(bar:GetValue() - offset) > 0.5 then
            bar:SetValue(offset)
        end
    end)
    scroll:SetScript("OnScrollRangeChanged", function(self, _, range)
        range = range or 0
        local height = self:GetHeight()
        bar:SetMinMaxValues(0, range)
        thumb:SetHeight(math.max(20, height * height / math.max(1, height + range)))
        bar:SetShown(range > 0.5)
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local target = self:GetVerticalScroll() - delta * WHEEL_STEP
        bar:SetValue(math.max(0, math.min(self:GetVerticalScrollRange(), target)))
    end)
    return scroll
end
