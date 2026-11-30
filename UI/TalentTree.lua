-- Talent trees drawn like the game's talent frame: three trees side by side, each talent's icon at
-- its row and column, rank badges, untaken talents greyed out and lines to prerequisites.
local _, ns = ...

local UI = ns.UI
local Util = ns.Util

local ROWS = 7
local COLS = 4
local MAX_CELL = 46
local TITLE_HEIGHT = 22
local TREE_GAP = 10

local GOLD = { 1, 0.82, 0 }
local GREEN = { 0.25, 1, 0.25 }
local GREY = { 0.55, 0.55, 0.55 }

local function TalentOnEnter(self)
    local talent = self.talent
    if not talent then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if talent.spell then
        GameTooltip:SetSpellByID(talent.spell)
    else
        GameTooltip:SetText(talent.name, 1, 1, 1)
    end
    local color = self.rank == 0 and GREY or (self.rank == talent.max and GOLD or GREEN)
    GameTooltip:AddLine(string.format(ns.L["Rank %d/%d"], self.rank, talent.max), color[1], color[2], color[3])
    GameTooltip:Show()
end

local function CreateTalentButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button.border = button:CreateTexture(nil, "BACKGROUND")
    button.border:SetPoint("TOPLEFT", -1, 1)
    button.border:SetPoint("BOTTOMRIGHT", 1, -1)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.badge = button:CreateTexture(nil, "OVERLAY")
    button.badge:SetColorTexture(0, 0, 0, 0.8)
    button.rankText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.rankText:SetPoint("BOTTOMRIGHT", 3, -3)
    button.badge:SetPoint("TOPLEFT", button.rankText, "TOPLEFT", -2, 1)
    button.badge:SetPoint("BOTTOMRIGHT", button.rankText, "BOTTOMRIGHT", 2, -1)
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.15)
    button:SetScript("OnEnter", TalentOnEnter)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

local function CreateTree(parent)
    local tree = CreateFrame("Frame", nil, parent)
    tree.bg = tree:CreateTexture(nil, "BACKGROUND", nil, -2)
    tree.bg:SetAllPoints()
    tree.bg:SetColorTexture(0, 0, 0, 0.35)
    tree.title = tree:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    tree.title:SetPoint("TOP", 0, -4)
    tree.buttons, tree.lines = {}, {}
    return tree
end

UI.RegisterWidget("talents", function(content)
    local frame = CreateFrame("Frame", nil, content)
    frame.trees = { CreateTree(frame), CreateTree(frame), CreateTree(frame) }
    return frame
end)

local function Line(tree, index)
    local line = tree.lines[index]
    if not line and tree.CreateLine then
        line = tree:CreateLine(nil, "BACKGROUND", nil, -1)
        if line then
            line:SetThickness(3)
            tree.lines[index] = line
        end
    end
    return line
end

local function LayoutTree(tree, def, ranks, cell, points)
    tree.title:SetText(string.format("%s %s", def.tree, Util.Color("(" .. points .. ")", Util.WHITE)))
    local iconSize = cell - 10
    local offsetX = (tree:GetWidth() - cell * COLS) / 2
    local byPos = {}

    for i, talent in ipairs(def.talents) do
        local button = tree.buttons[i]
        if not button then
            button = CreateTalentButton(tree)
            tree.buttons[i] = button
        end
        local rank = ranks[i] or 0
        button.talent, button.rank = talent, rank
        button:SetSize(iconSize, iconSize)
        button:ClearAllPoints()
        button:SetPoint(
            "TOPLEFT",
            tree,
            "TOPLEFT",
            offsetX + talent.col * cell + 5,
            -(TITLE_HEIGHT + talent.row * cell + 5)
        )
        button.icon:SetTexture(Util.IconPath(talent.icon))
        button.icon:SetDesaturated(rank == 0)
        button.icon:SetAlpha(rank == 0 and 0.45 or 1)
        local color = rank == 0 and GREY or (rank == talent.max and GOLD or GREEN)
        button.border:SetColorTexture(color[1], color[2], color[3], rank == 0 and 0.3 or 0.9)
        button.rankText:SetText(rank .. "/" .. talent.max)
        button.rankText:SetTextColor(color[1], color[2], color[3])
        button:Show()
        byPos[talent.row * COLS + talent.col] = button
    end
    for i = #def.talents + 1, #tree.buttons do
        tree.buttons[i]:Hide()
    end

    -- Prerequisite lines, from the required talent to the one that needs it.
    local used = 0
    for i, talent in ipairs(def.talents) do
        local from = talent.req and byPos[talent.req[1] * COLS + talent.req[2]]
        if from then
            used = used + 1
            local line = Line(tree, used)
            if line then
                local to = tree.buttons[i]
                local active = (ranks[i] or 0) > 0
                local c = active and GOLD or GREY
                line:SetColorTexture(c[1], c[2], c[3], active and 0.9 or 0.35)
                line:SetStartPoint("CENTER", from)
                line:SetEndPoint("CENTER", to)
                line:Show()
            end
        end
    end
    for i = used + 1, #tree.lines do
        tree.lines[i]:Hide()
    end
end

-- Draws a class's talent trees with the ranks of a talent string ("30303213002-05053...").
function UI.Canvas:TalentTrees(layout, talentString, indent)
    if not layout or #layout == 0 then
        return
    end
    indent = indent or 0
    local width = self:Width() - indent - 4
    local treeWidth = (width - TREE_GAP * (#layout - 1)) / #layout
    local cell = math.min(MAX_CELL, math.floor(treeWidth / COLS))
    local height = TITLE_HEIGHT + ROWS * cell + 6

    local frame = self:Acquire("talents")
    frame:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent, -self.y)
    frame:SetSize(width, height)

    local ranks = Util.ParseTalentString(talentString)
    for i, tree in ipairs(frame.trees) do
        local def = layout[i]
        if def then
            tree:ClearAllPoints()
            tree:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) * (treeWidth + TREE_GAP), 0)
            tree:SetSize(treeWidth, height)
            local points = 0
            for _, r in ipairs(ranks[i]) do
                points = points + r
            end
            LayoutTree(tree, def, ranks[i], cell, points)
            tree:Show()
        else
            tree:Hide()
        end
    end
    self.y = self.y + height + 6
    return frame
end
