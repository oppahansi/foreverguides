-- Small window listing the upgrades in the dungeon you just entered.
local _, ns = ...

local L = ns.L
local UI = ns.UI
local Util = ns.Util

local DungeonPopup = {}
ns.DungeonPopup = DungeonPopup

local frame, canvas

local function Build()
    frame = UI.CreateWindow("ForeverGuidesDungeonPopup", ns.title, 360, 300, "popup")
    frame:SetFrameStrata("MEDIUM")
    frame:SetScale(ns.db.window.scale or 1)
    local inset = CreateFrame("Frame", nil, frame)
    inset:SetPoint("TOPLEFT", 12, -42)
    inset:SetPoint("BOTTOMRIGHT", -8, 42)
    canvas = UI.CreateCanvas(inset)

    local open = UI.CreateButton(frame, L["Open guide"], 120, function()
        ns.MainFrame:ShowOwn() -- the upgrades are for the player's spec
        ns.MainFrame:Open("dungeons")
    end)
    open:SetPoint("BOTTOMRIGHT", -12, 10)
    frame:RestorePosition()
end

function DungeonPopup:Show(dungeon, spec, bosses)
    if not frame then
        Build()
    end
    frame.title:SetText(dungeon.zone)
    frame:Show()
    canvas:Reset()
    canvas:Text(Util.ClassColored(Util.ListName(spec)) .. ": " .. L["upgrades here"], { gap = 6 })
    for _, boss in ipairs(bosses) do
        canvas:Subheading(boss.boss)
        for _, drop in ipairs(boss.items) do
            local tag = drop.entry.bis and Util.Color(L["BiS"], Util.ORANGE)
                or Util.Color(string.format(L["RANK_N"], drop.entry.rank), Util.YELLOW)
            canvas:Row({
                indent = 8,
                icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(drop.item.id) or false,
                text = Util.Color(drop.item.name, Util.QualityColor(drop.item.q)),
                right = tag .. " " .. (drop.item.slot or ""),
                item = drop.item.id,
                name = drop.item.name,
                q = drop.item.q,
            })
        end
    end
    canvas:Finish()
    canvas:ScrollToTop()
end

function DungeonPopup:SetScale(scale)
    if frame then
        frame:SetScale(scale)
    end
end

function DungeonPopup:Hide()
    if frame then
        frame:Hide()
    end
end
