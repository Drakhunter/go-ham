-- =========================================================================
-- Core/Database.lua
-- SavedVariables v2 schema: Protected Items, Farm Goals, Session History, Alt Ledger
-- =========================================================================
local _, ns = ...

local DB_VERSION = 2

local DB_DEFAULTS = {
    version = DB_VERSION,
    protectedItems = {},
    goals = {},
    sessionHistory = {},
    dungeonRuns = {},
    alts = {},
    settings = {
        hudEnabled = true,
        hudLocked = false,
        hudScale = 1.0,
        hudCompact = false,
        hudPos = { point = "TOP", relPoint = "TOP", x = 0, y = -32 },

        consumableBarEnabled = true,
        consumableBarLocked = false,
        consumableBarScale = 1.0,
        consumableBarOrientation = "HORIZONTAL",
        consumableBarShowEmpty = false,
        consumableBarShowHearth = true,
        consumableBarPos = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 145 },

        autoRepair = true,
        guildRepair = false,
        autoSellGreys = true,
        buybackSafeLimit = true,
        fasterAutoLoot = true,
        tooltipAltCounts = true,
        tooltipVendorPrice = true,
        tooltipQuestStatus = true,
        dedupForeverFriendsTooltip = true,
        summonersUnionAlerts = true,
        showWhisperBadge = true,
        zygorQuestProtect = true,
        respectExternalAutomation = true,
        preserveChronicleLore = true,

        cityPrepReminder = true,
        prepMinDurability = 60,
        prepMinFreeBags = 8,
        autoAcceptQuests = false,
        autoTurnInQuests = false,
        autoSkipSingleGossip = false,
        afkAutoPause = true,

        calloutsEnabled = true,
        soundPack = "GLADIATOR",
        reduceMotion = false,
        minimapButton = true,
        minimapAngle = 215,
        hubPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 20 },
    },
}

local CHAR_DEFAULTS = {
    lastPinnedGoal = nil,
    consumableProfile = "AUTO",
}

local function DeepMerge(target, source)
    for k, v in pairs(source) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            DeepMerge(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

function ns.InitDatabase()
    if type(GoHamDB) ~= "table" then
        GoHamDB = {}
    end
    if type(GoHamCharDB) ~= "table" then
        GoHamCharDB = {}
    end

    -- Clean migration if an old v1 arcade DB was present
    if GoHamDB.version ~= DB_VERSION then
        local preserved = {}
        if type(GoHamDB.settings) == "table" then
            preserved.minimapAngle  = GoHamDB.settings.minimapAngle
            preserved.minimapButton = GoHamDB.settings.minimapButton
            preserved.soundPack     = GoHamDB.settings.soundPack
            preserved.reduceMotion  = GoHamDB.settings.reduceMotion
            preserved.hubPos        = GoHamDB.settings.hubPos
        end
        GoHamDB = { version = DB_VERSION, settings = preserved }
    end

    DeepMerge(GoHamDB, DB_DEFAULTS)
    DeepMerge(GoHamCharDB, CHAR_DEFAULTS)

    ns.db = GoHamDB
    ns.charDb = GoHamCharDB
end

function ns.GetSetting(key)
    if ns.db and ns.db.settings then
        return ns.db.settings[key]
    end
    return DB_DEFAULTS.settings[key]
end

function ns.SetSetting(key, value)
    if not ns.db or not ns.db.settings then return end
    ns.db.settings[key] = value
    ns.Emit("SETTINGS_CHANGED", key, value)
    ns.Emit("DB_UPDATED")
end

function ns.ResetPositions()
    if not ns.db or not ns.db.settings then return end
    ns.db.settings.hudPos = { point = "TOP", relPoint = "TOP", x = 0, y = -32 }
    ns.db.settings.hubPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = 20 }
    ns.db.settings.consumableBarPos = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 145 }
    ns.Emit("SETTINGS_CHANGED", "hudPos", ns.db.settings.hudPos)
    ns.Emit("SETTINGS_CHANGED", "hubPos", ns.db.settings.hubPos)
    ns.Emit("SETTINGS_CHANGED", "consumableBarPos", ns.db.settings.consumableBarPos)
end
