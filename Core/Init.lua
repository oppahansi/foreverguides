-- ForeverGuides: core namespace, event dispatch, internal messages, saved variables and modules.
local addonName, ns = ...

ns.name = addonName
ns.title = "ForeverGuides"

local GetAddOnMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = GetAddOnMetadata(addonName, "Version") or "dev"
if ns.version:find("@", 1, true) then
    ns.version = "dev" -- unpackaged checkout: the packager fills in the real version
end

-- ---------------------------------------------------------------------------
-- Saved variables
-- ---------------------------------------------------------------------------

local DB_VERSION = 1

local DEFAULTS = {
    global = {
        dbVersion = DB_VERSION,
        tooltip = {
            enabled = true,
            showEP = true, -- EP line for listed items
            estimateEP = true, -- estimated EP for items the guide does not list
            otherSpecs = false, -- also show ranks for your class's other specs
            otherClasses = false, -- also show ranks for the other classes' specs
            upgrade = true, -- mark items that beat what you have equipped
        },
        dungeon = {
            chat = true, -- print upgrades to chat when entering a dungeon
            popup = true, -- show the upgrade list window when entering a dungeon
            pageUpgradesOnly = false, -- Dungeons page filter
        },
        gear = {
            picks = 3, -- alternatives shown per slot in the gear page
            phase = "pre", -- gear lists: "pre" (pre-raid) or "raid"
        },
        minimap = {
            hide = false, -- LibDBIcon reads and writes this table (hide, minimapPos)
        },
        window = {
            scale = 1,
            tab = "gear",
        },
    },
    char = {
        spec = false, -- false = detect from talents
    },
}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = {}
            end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

local function Migrate(db)
    -- Add migration steps here when DB_VERSION goes up, e.g. `if db.dbVersion < 2 then ... end`.
    db.dbVersion = DB_VERSION
end

local function InitDB()
    ForeverGuidesDB = CopyDefaults(DEFAULTS.global, ForeverGuidesDB or {})
    ForeverGuidesCharDB = CopyDefaults(DEFAULTS.char, ForeverGuidesCharDB or {})
    Migrate(ForeverGuidesDB)
    ns.db = ForeverGuidesDB
    ns.cdb = ForeverGuidesCharDB
end

function ns:ResetSettings()
    wipe(ForeverGuidesDB)
    CopyDefaults(DEFAULTS.global, ForeverGuidesDB)
    self.Data:SetPhase(ForeverGuidesDB.gear.phase)
    self:Fire("SETTINGS_CHANGED")
end

-- ---------------------------------------------------------------------------
-- Errors are reported through the default handler without breaking the caller.
-- ---------------------------------------------------------------------------

local function SafeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        geterrorhandler()(err)
    end
end
ns.SafeCall = SafeCall

-- ---------------------------------------------------------------------------
-- Game events: several handlers per event, each called as handler(event, ...).
-- ---------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

local function IsEventValid(event)
    if C_EventUtils and C_EventUtils.IsEventValid then
        return C_EventUtils.IsEventValid(event)
    end
    return true
end

function ns:RegisterEvent(event, handler)
    if not IsEventValid(event) then
        return false
    end
    local list = eventHandlers[event]
    if not list then
        list = {}
        eventHandlers[event] = list
        eventFrame:RegisterEvent(event)
    end
    list[#list + 1] = handler
    return true
end

function ns:UnregisterEvent(event, handler)
    local list = eventHandlers[event]
    if not list then
        return
    end
    for i = #list, 1, -1 do
        if list[i] == handler then
            tremove(list, i)
        end
    end
    if #list == 0 then
        eventHandlers[event] = nil
        eventFrame:UnregisterEvent(event)
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then
        return
    end
    for i = 1, #list do
        SafeCall(list[i], event, ...)
    end
end)

-- ---------------------------------------------------------------------------
-- Internal messages (SPEC_CHANGED, GEAR_CHANGED, SETTINGS_CHANGED, ...)
-- ---------------------------------------------------------------------------

local listeners = {}

function ns:On(message, handler)
    local list = listeners[message]
    if not list then
        list = {}
        listeners[message] = list
    end
    list[#list + 1] = handler
end

function ns:Fire(message, ...)
    local list = listeners[message]
    if not list then
        return
    end
    for i = 1, #list do
        SafeCall(list[i], ...)
    end
end

-- ---------------------------------------------------------------------------
-- Modules: tables with optional OnInitialize (saved variables ready) and
-- OnEnable (player data ready) methods, called in registration order.
-- ---------------------------------------------------------------------------

local modules = {}

function ns:NewModule(name)
    local module = { name = name }
    modules[#modules + 1] = module
    self[name] = module
    return module
end

ns:RegisterEvent("ADDON_LOADED", function(_, loaded)
    if loaded ~= addonName then
        return
    end
    InitDB()
    for _, module in ipairs(modules) do
        if module.OnInitialize then
            SafeCall(module.OnInitialize, module)
        end
    end
end)

ns:RegisterEvent("PLAYER_LOGIN", function()
    local _, classToken = UnitClass("player")
    local faction = UnitFactionGroup("player") == "Horde" and "H" or "A"
    ns.Data:Load(classToken, faction, ns.db.gear.phase)
    for _, module in ipairs(modules) do
        if module.OnEnable then
            SafeCall(module.OnEnable, module)
        end
    end
end)
