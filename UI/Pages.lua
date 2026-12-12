-- Guide pages shown in the main window.
local _, ns = ...

local L = ns.L
local UI = ns.UI
local Util = ns.Util
local format = string.format

local GetInventoryItemTexture = GetInventoryItemTexture

local STATUS_TEXT = {
    bis = { "BiS", Util.ORANGE },
    listed = { "Listed", Util.YELLOW },
    offlist = { "Not in guide", Util.GREY },
    empty = { "Empty", Util.GREY },
}

local function RankTag(entry)
    if not entry then
        return ""
    end
    if entry.bis then
        return Util.Color(L["BiS"], Util.ORANGE)
    end
    return Util.Color(format(L["RANK_N"], entry.rank), Util.YELLOW)
end

local function ItemText(id, name, q)
    return Util.Color(name or ("item " .. id), Util.QualityColor(q))
end

local function LinkInfo(link)
    if not link then
        return nil
    end
    if link.t == "item" then
        return { item = link.id }
    end
    return { spell = link.id }
end

-- ---------------------------------------------------------------------------
-- Gear
-- ---------------------------------------------------------------------------

-- The guide's first picks for a slot; the one equipped in it is marked.
local function PickRows(canvas, spec, gear, equippedId, indent)
    for i = 1, math.min(ns.db.gear.picks, #gear.picks) do
        local pick = gear.picks[i]
        local entry = spec.itemIndex[pick.id]
        local mark = pick.id == equippedId and (Util.Color(" " .. L["(equipped)"], Util.GREEN)) or ""
        canvas:Row({
            indent = indent,
            icon = pick.icon,
            text = ItemText(pick.id, pick.name, pick.q) .. mark,
            right = RankTag(entry)
                .. Util.Color(format("  EP %s  %s", Util.FormatEP(pick.ep), pick.src or ""), Util.GREY),
            item = pick.id,
            name = pick.name,
            q = pick.q,
        })
    end
end

-- Pre-raid / Raid switch, as on the website: chooses the gear lists for every page, the tooltips and the dungeon helper.
local function PhaseSwitch(canvas, spec)
    local raid = ns.Data.phase == "raid"
    local function Label(text, on)
        return on and Util.Color(text, Util.ADDON_COLOR) or Util.Color(text, Util.GREY)
    end
    canvas:Button(Label(L["Pre-raid"], not raid), function()
        ns.Data:SetPhase("pre")
    end, 90)
    canvas.y = canvas.y - 26 -- second button on the same line
    canvas:Button(Label(L["Raid"], raid), function()
        ns.Data:SetPhase("raid")
    end, 90, 96)
    if raid and not spec.raidList then
        local other = spec.raidSpec and spec.class.specByKey[spec.raidSpec]
        canvas:Note(other and format(L["NO_RAID_LIST_OTHER"], other.name) or L["NO_RAID_LIST"])
    elseif raid then
        canvas:Note(L["RAID_LIST_NOTE"])
    end
end

local function RenderGear(canvas, spec)
    canvas:Heading(Util.ClassColored(spec.name, spec.class) .. " - " .. L["Gear"])
    PhaseSwitch(canvas, spec)
    if spec.summary then
        canvas:Note(spec.summary)
    end
    if spec.gearNote then
        canvas:Note(spec.gearNote)
    end
    if not Util.IsOwnGuide(spec) then
        canvas:Note(L["Ranks count over both slots for rings and trinkets. Shift-click an item to link it."])
        for _, gear in ipairs(spec.gear) do
            canvas:Heading(gear.slot)
            PickRows(canvas, spec, gear, nil, 0)
        end
        return
    end

    local rows, counts = ns.Gear:Evaluate(spec)
    canvas:Text(
        format(L["GEAR_SUMMARY"], L["Equipped"], counts.bis, #rows, counts.listed, counts.offlist, counts.empty)
    )
    canvas:Note(L["Ranks count over both slots for rings and trinkets. Shift-click an item to link it."])

    for _, row in ipairs(rows) do
        canvas:Heading(row.slot)
        local status = STATUS_TEXT[row.status]
        local right = Util.Color(L[status[1]], status[2])
        if row.entry and not row.entry.bis then
            right = RankTag(row.entry) .. " " .. right
        end
        if row.ep then
            right = right
                .. Util.Color(format("  EP %s%s", row.estimate and "~" or "", Util.FormatEP(row.ep)), Util.GREY)
        end
        canvas:Row({
            icon = row.id and GetInventoryItemTexture("player", row.inv) or false,
            text = row.link or Util.Color(L["Nothing equipped"], Util.GREY),
            right = right,
            item = row.id,
        })

        for _, gear in ipairs(spec.gear) do
            if gear.slot == row.slot then
                PickRows(canvas, spec, gear, row.id, 18)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Talents
-- ---------------------------------------------------------------------------

local function TalentURL(class, talentString)
    return format("https://www.wowhead.com/classic/talent-calc/%s/%s", class.token:lower(), talentString)
end

-- Leveling order as rows: consecutive points into the same talent share one row
-- ("10-12  Improved Rend  3/3"), with the talent's icon and its rank after those points.
local function LevelingSteps(order, layout)
    local byName = {}
    for _, tree in ipairs(layout or {}) do
        for _, talent in ipairs(tree.talents) do
            byName[talent.name] = talent
        end
    end
    local steps, ranks = {}, {}
    local i = 1
    while i <= #order do
        local name = order[i]
        local last = i
        while order[last + 1] == name do
            last = last + 1
        end
        ranks[name] = (ranks[name] or 0) + (last - i + 1)
        local talent = byName[name]
        local first, final = 9 + i, 9 + last
        local levels = first == final and tostring(first) or (first .. "-" .. final)
        steps[#steps + 1] = {
            icon = talent and talent.icon or false,
            spell = talent and talent.spell,
            text = Util.Color(levels, Util.YELLOW) .. "  " .. name,
            right = talent and Util.Color(ranks[name] .. "/" .. talent.max, Util.GREY) or nil,
        }
        i = last + 1
    end
    return steps
end

local USE_LABELS = { raid = "Raid", pvp = "PvP", leveling = "Leveling" }

local function RenderBuild(canvas, class, build)
    local tag = USE_LABELS[build.use]
    canvas:Heading(
        format(
            "%s  %s%s",
            build.name,
            tag and Util.Color("[" .. L[tag] .. "] ", Util.ADDON_COLOR) or "",
            Util.Color(build.split or "", Util.GREY)
        )
    )
    if build.string then
        canvas:CopyBox(TalentURL(class, build.string))
        canvas:TalentTrees(class.talentTrees, build.string)
    end
end

local function RenderTalents(canvas, spec)
    local class = spec.class
    local layout = class.talentTrees
    canvas:Heading(Util.ClassColored(spec.name, spec.class) .. " - " .. L["Talents"])
    canvas:Note(L["Hover a talent for its tooltip. Copy the link to open the build in the Wowhead talent calculator."])
    -- Leveling builds also appear in every spec's list; they are shown once, in the leveling section.
    local leveling = class.leveling or {}
    local levelingStrings = {}
    for _, build in ipairs(leveling) do
        if build.string then
            levelingStrings[build.string] = true
        end
    end
    for _, build in ipairs(spec.talents) do
        if not (build.use == "leveling" and levelingStrings[build.string]) then
            RenderBuild(canvas, class, build)
        end
    end

    if #leveling > 0 then
        canvas:Heading(L["Leveling talent orders"])
        canvas:Note(L["The first talent point comes at level 10 (level 5 with the Talented Legacy perk at 5/5)."])
        for _, build in ipairs(leveling) do
            canvas:Heading(build.name)
            if build.string then
                canvas:CopyBox(TalentURL(class, build.string))
                canvas:TalentTrees(layout, build.string)
            end
            canvas:Subheading(L["Order"], 4)
            canvas:RowGrid(LevelingSteps(build.order, layout), 2, 8)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Rotation
-- ---------------------------------------------------------------------------

local SHORT_CONDITION = 50

local function StepRow(canvas, step, indent, prefix)
    local info = LinkInfo(step.link) or { icon = false }
    info.indent = indent
    info.text = (prefix or "") .. step.text
    -- Short conditions sit on the row; long ones are in the row's tooltip.
    local when = step.when
    if step.at then
        info.right = Util.Color(step.at, Util.YELLOW)
    elseif when and #when <= SHORT_CONDITION then
        info.right = Util.Color(when, Util.GREY)
        when = nil
    elseif when then
        info.right = Util.Color(L["condition: hover"], Util.GREY)
    end
    if when then
        info.extra = L["When:"] .. " " .. when
    end
    canvas:Row(info)
    if step.steps then
        for _, sub in ipairs(step.steps) do
            StepRow(canvas, sub, indent + 18, "- ")
        end
    end
end

local function RenderRotation(canvas, spec)
    local rot = spec.rotation
    canvas:Heading(Util.ClassColored(spec.name, spec.class) .. " - " .. L["Rotation"])
    for _, line in ipairs(rot.summary) do
        canvas:Text("- " .. line, { indent = 4 })
    end
    if #rot.prepull > 0 then
        canvas:Heading(L["Before the pull"])
        for _, step in ipairs(rot.prepull) do
            StepRow(canvas, step, 4)
        end
    end
    if #rot.priority > 0 then
        canvas:Heading(L["Priority"])
        canvas:Note(L["ROTATION_NOTE"])
        for i, step in ipairs(rot.priority) do
            StepRow(canvas, step, 4, format("%d. ", i))
        end
    end
end

-- ---------------------------------------------------------------------------
-- Enchants and consumables
-- ---------------------------------------------------------------------------

local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount

-- What an enchant takes, in two columns: "4x Large Brilliant Shard" with how many are in the bags and bank.
local function MatRows(canvas, pick, indent)
    if not pick.mats or #pick.mats == 0 then
        return
    end
    local rows = {}
    for _, mat in ipairs(pick.mats) do
        local have = GetItemCount and GetItemCount(mat.id, true) or 0
        rows[#rows + 1] = {
            text = format("%dx %s", mat.n, mat.name),
            right = Util.Color(
                format("%d/%d", math.min(have, mat.n), mat.n),
                have >= mat.n and Util.GREEN or Util.GREY
            ),
            item = mat.id,
            name = mat.name,
        }
    end
    canvas:RowGrid(rows, 2, indent)
    if pick.gold then
        canvas:Note(format(L["Plus %d gold for the quest."], pick.gold), indent)
    end
    canvas:Gap(4)
end

local function RenderEnchants(canvas, spec)
    canvas:Heading(Util.ClassColored(spec.name, spec.class) .. " - " .. L["Enchants"])
    canvas:Note(L["Materials are listed under each enchant, with how many you have in your bags and bank."])
    for _, slot in ipairs(spec.enchants) do
        canvas:Subheading(slot.slot)
        for i, pick in ipairs(slot.picks) do
            canvas:Row({
                indent = 12,
                icon = pick.icon,
                text = (i == 1 and Util.Color(pick.name, Util.ORANGE) or pick.name),
                right = Util.Color(format("%s  EP %s", pick.stats or "", Util.FormatEP(pick.ep)), Util.GREY),
                item = pick.item,
                spell = not pick.item and pick.spell or nil,
            })
            if pick.src then
                canvas:Note(pick.src, 34)
            end
            MatRows(canvas, pick, 34)
        end
    end
end

local function RenderConsumables(canvas, spec)
    canvas:Heading(Util.ClassColored(spec.name, spec.class) .. " - " .. L["Consumables"])

    -- What does not stack, for the items in this spec's list.
    local all = {}
    for _, group in ipairs(spec.consumables) do
        for _, item in ipairs(group.items) do
            all[#all + 1] = item
        end
    end
    local conflicts = ns.Stacking:Conflicts(all)
    if #conflicts > 0 then
        canvas:Subheading(L["What does not stack"])
        for _, conflict in ipairs(conflicts) do
            canvas:Text(
                Util.Color("- " .. conflict.rule .. ":", Util.ORANGE) .. " " .. conflict.names,
                { font = "small", indent = 8, gap = 3 }
            )
        end
        canvas:Note(
            L["Tags in brackets show which rule an item falls under; items without a tag stack with everything."],
            8
        )
    end

    for _, group in ipairs(spec.consumables) do
        canvas:Heading(group.group)
        if group.note then
            canvas:Note(group.note)
        end
        for _, item in ipairs(group.items) do
            local tag = item.id and ns.Stacking:Tag(item.id)
            canvas:Row({
                indent = 8,
                text = item.name .. (tag and Util.Color("  [" .. tag .. "]", Util.ORANGE) or ""),
                right = Util.Color(item.what or "", Util.GREY),
                item = item.id,
                icon = not item.id and false or nil,
                name = item.name,
            })
            if item.note then
                canvas:Note(item.note, 30)
            end
            local later = item.later
            if later then
                canvas:Row({
                    indent = 30,
                    text = Util.Color(L["Later:"], Util.GREY) .. " " .. later.name,
                    right = Util.Color(later.what or "", Util.GREY),
                    item = later.id,
                    icon = not later.id and false or nil,
                    name = later.name,
                })
                if later.when then
                    canvas:Note(format(L["LATER_WHEN"], later.when), 52)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Dungeons
-- ---------------------------------------------------------------------------

local function RenderDungeons(canvas, spec)
    local own = Util.IsOwnGuide(spec)
    local upgradesOnly = own and ns.db.dungeon.pageUpgradesOnly
    canvas:Heading(Util.ClassColored(spec.name, spec.class) .. " - " .. L["Dungeons"])
    PhaseSwitch(canvas, spec)
    if ns.Data.phase == "raid" then
        canvas:Note(L["RAID_DROPS_NOTE"])
    end
    if own then
        canvas:Button(upgradesOnly and L["Show all listed drops"] or L["Show upgrades only"], function()
            ns.db.dungeon.pageUpgradesOnly = not upgradesOnly
            ns:Fire("SETTINGS_CHANGED")
        end, 180)
        canvas:Note(L["Upgrade = ranks above what you have equipped in that slot."])
    end

    local current = ns.Dungeon:GetCurrent()
    local any = false
    for _, dungeon in ipairs(spec.class.dungeons) do
        local bosses, count = ns.Dungeon:GetDrops(dungeon, spec, upgradesOnly)
        if #bosses > 0 then
            any = true
            local title = dungeon.zone
            if count > 0 then
                title = title .. Util.Color(format("  (%d %s)", count, L["upgrades"]), Util.GREEN)
            end
            if current and dungeon.zone == current.zone then
                title = title .. Util.Color("  " .. L["you are here"], Util.ADDON_COLOR)
            end
            canvas:Heading(title)
            for _, boss in ipairs(bosses) do
                canvas:Subheading(boss.boss, 4)
                for _, drop in ipairs(boss.items) do
                    canvas:Row({
                        indent = 18,
                        icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(drop.item.id) or false,
                        text = ItemText(drop.item.id, drop.item.name, drop.item.q),
                        right = RankTag(drop.entry) .. " " .. (drop.item.slot or "") .. (drop.upgrade and Util.Color(
                            "  " .. L["Upgrade"],
                            Util.GREEN
                        ) or ""),
                        item = drop.item.id,
                        name = drop.item.name,
                        q = drop.item.q,
                    })
                end
            end
        end
    end
    if not any then
        canvas:Text(L["No listed drops left to show."])
    end
end

-- ---------------------------------------------------------------------------
-- Legacy perks
-- ---------------------------------------------------------------------------

local function RenderLegacy(canvas, spec)
    local legacy = spec.class.legacy
    canvas:Heading(L["Legacy perks"])
    if legacy.intro then
        canvas:Text(legacy.intro)
    end
    for _, build in ipairs(legacy.builds) do
        canvas:Heading(build.name)
        if build.note then
            canvas:Note(build.note)
        end
        for _, perk in ipairs(build.perks) do
            local def = legacy.perks[perk[1]]
            canvas:Row({
                indent = 8,
                icon = false,
                text = perk[1],
                right = def and format("%d/%d  %s", perk[2], def.max, Util.Color(def.tree, Util.GREY))
                    or tostring(perk[2]),
                tip = def and def.desc,
                tipTitle = perk[1],
            })
        end
    end

    canvas:Heading(L["All perks"])
    local trees, byTree = {}, {}
    for name, def in pairs(legacy.perks) do
        if not byTree[def.tree] then
            byTree[def.tree] = {}
            trees[#trees + 1] = def.tree
        end
        table.insert(byTree[def.tree], { name = name, def = def })
    end
    table.sort(trees)
    for _, tree in ipairs(trees) do
        local list = byTree[tree]
        table.sort(list, function(a, b)
            if a.def.tier ~= b.def.tier then
                return a.def.tier < b.def.tier
            end
            return a.name < b.name
        end)
        canvas:Subheading(tree)
        for _, perk in ipairs(list) do
            canvas:Row({
                indent = 8,
                icon = false,
                text = format("%s %s", Util.Color(format("T%d", perk.def.tier), Util.GREY), perk.name),
                right = format("0/%d", perk.def.max),
                tip = perk.def.desc,
                tipTitle = perk.name,
            })
        end
    end
end

-- ---------------------------------------------------------------------------

local GEAR_EVENTS = { SPEC_CHANGED = true, GEAR_CHANGED = true, SETTINGS_CHANGED = true }
local SPEC_EVENTS = { SPEC_CHANGED = true, SETTINGS_CHANGED = true }

UI:RegisterPage({ key = "gear", title = L["Gear"], order = 10, Render = RenderGear, refreshOn = GEAR_EVENTS })
UI:RegisterPage({ key = "talents", title = L["Talents"], order = 20, Render = RenderTalents, refreshOn = SPEC_EVENTS })
UI:RegisterPage({
    key = "rotation",
    title = L["Rotation"],
    order = 30,
    Render = RenderRotation,
    refreshOn = SPEC_EVENTS,
})
UI:RegisterPage({
    key = "enchants",
    title = L["Enchants"],
    order = 40,
    Render = RenderEnchants,
    refreshOn = SPEC_EVENTS,
})
UI:RegisterPage({
    key = "consumables",
    title = L["Consumables"],
    order = 50,
    Render = RenderConsumables,
    refreshOn = SPEC_EVENTS,
})
UI:RegisterPage({
    key = "dungeons",
    title = L["Dungeons"],
    order = 60,
    Render = RenderDungeons,
    refreshOn = GEAR_EVENTS,
})
UI:RegisterPage({ key = "legacy", title = L["Legacy"], order = 70, Render = RenderLegacy, refreshOn = {} })
