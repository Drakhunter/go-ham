-- =========================================================================
-- Systems/ConsumableEngine.lua
-- Spec-Aware Best Buff Food, Elixir, Weapon Buff, Potion & Provision Picker
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Consumables = {}
ns.Consumables = Consumables

local pcall = pcall
local type = type
local tostring = tostring
local tonumber = tonumber
local math_floor = math.floor
local math_max = math.max
local string_find = string.find
local string_lower = string.lower
local string_match = string.match
local string_format = string.format
local table_sort = table.sort

local HEARTHSTONE_ID = 6948
local SOULSTONE_IDS = { [5232]=true, [16892]=true, [16893]=true, [16895]=true, [16896]=true }
local HEALTHSTONE_IDS = { [5512]=true, [5511]=true, [5509]=true, [5510]=true, [9421]=true, [19004]=true, [19005]=true, [19006]=true, [19007]=true, [19008]=true, [19009]=true, [19010]=true, [19011]=true, [19012]=true, [19013]=true }
local MANA_GEM_IDS = { [5514]=true, [5513]=true, [8007]=true, [8008]=true }
local RUNE_RESTORE_IDS = { [12662]=true, [20520]=true } -- Demonic Rune / Dark Rune
local PORTAL_RUNE_IDS = { [17031]=true, [17032]=true }

local PROFILES = {
    CASTER = {
        key = "CASTER",
        code = "CAS",
        label = "Spell DPS (Caster)",
        weights = {
            spellPower = 2.8, shadowPower = 2.6, firePower = 2.6, frostPower = 2.6,
            arcanePower = 2.6, naturePower = 2.6, crit = 20.0, hit = 24.0, haste = 20.0,
            intellect = 1.6, mp5 = 1.4, spirit = 0.8, stamina = 0.7,
            healingPower = 0.2, attackPower = 0.0, strength = 0.0, agility = 0.0,
        },
    },
    HEALER = {
        key = "HEALER",
        code = "HEAL",
        label = "Healer",
        weights = {
            healingPower = 2.8, spellPower = 1.8, mp5 = 2.6, spirit = 1.8, intellect = 1.7,
            stamina = 0.7, crit = 14.0, haste = 16.0,
            attackPower = 0.0, strength = 0.0, agility = 0.0,
        },
    },
    MELEE_STR = {
        key = "MELEE_STR",
        code = "STR",
        label = "Melee DPS (Strength)",
        weights = {
            attackPower = 1.2, strength = 2.4, agility = 1.6, crit = 22.0, hit = 24.0,
            haste = 18.0, stamina = 0.8, armor = 0.02,
            spellPower = 0.0, healingPower = 0.0, intellect = 0.0,
        },
    },
    MELEE_AGI = {
        key = "MELEE_AGI",
        code = "AGI",
        label = "Melee DPS (Agility)",
        weights = {
            attackPower = 1.1, agility = 2.5, strength = 1.5, crit = 22.0, hit = 24.0,
            haste = 18.0, stamina = 0.8,
            spellPower = 0.0, healingPower = 0.0, intellect = 0.0,
        },
    },
    RANGED = {
        key = "RANGED",
        code = "RNG",
        label = "Ranged DPS (Hunter)",
        weights = {
            rangedAP = 1.3, attackPower = 1.1, agility = 2.6, crit = 22.0, hit = 24.0,
            intellect = 0.7, mp5 = 0.6, stamina = 0.7,
            strength = 0.2, spellPower = 0.0,
        },
    },
    TANK = {
        key = "TANK",
        code = "TNK",
        label = "Tank (Mitigation)",
        weights = {
            stamina = 2.8, defense = 3.0, armor = 0.12, agility = 1.5, strength = 1.1,
            hit = 16.0, attackPower = 0.7, hp5 = 1.6, spirit = 0.3,
            spellPower = 0.2, healingPower = 0.2,
        },
    },
}

local PROFILE_ORDER = { "AUTO", "CASTER", "HEALER", "MELEE_STR", "MELEE_AGI", "RANGED", "TANK" }

local CLASS_TAB_PROFILES = {
    WARRIOR = { "MELEE_STR", "MELEE_STR", "TANK" },
    PALADIN = { "HEALER",    "TANK",      "MELEE_STR" },
    HUNTER  = { "RANGED",    "RANGED",    "RANGED" },
    ROGUE   = { "MELEE_AGI", "MELEE_AGI", "MELEE_AGI" },
    PRIEST  = { "HEALER",    "HEALER",    "CASTER" },
    SHAMAN  = { "CASTER",    "MELEE_STR", "HEALER" },
    MAGE    = { "CASTER",    "CASTER",    "CASTER" },
    WARLOCK = { "CASTER",    "CASTER",    "CASTER" },
    DRUID   = { "CASTER",    "MELEE_AGI", "HEALER" },
}

local SPEC_STRING_PROFILES = {
    arms = "MELEE_STR", fury = "MELEE_STR", protection = "TANK",
    holy = "HEALER", discipline = "HEALER", restoration = "HEALER",
    retribution = "MELEE_STR", enhancement = "MELEE_STR",
    beastmastery = "RANGED", marksmanship = "RANGED", survival = "RANGED", survivalmelee = "MELEE_AGI",
    assassination = "MELEE_AGI", combat = "MELEE_AGI", subtlety = "MELEE_AGI",
    shadow = "CASTER", elemental = "CASTER", balance = "CASTER",
    arcane = "CASTER", fire = "CASTER", frost = "CASTER",
    affliction = "CASTER", demonology = "CASTER", destruction = "CASTER",
    feral = "MELEE_AGI", bear = "TANK",
}

local CLASS_SCHOOL_BOOST = {
    WARLOCK = { shadowPower = 1.25, firePower = 1.15 },
    MAGE    = { frostPower = 1.25, firePower = 1.25, arcanePower = 1.15 },
    PRIEST  = { shadowPower = 1.15, healingPower = 1.15 },
    SHAMAN  = { naturePower = 1.20, firePower = 1.05, healingPower = 1.15 },
    DRUID   = { naturePower = 1.15, arcanePower = 1.15, healingPower = 1.15 },
    PALADIN = { healingPower = 1.15 },
}

local SLOT_DEFS = {
    { key = "BUFF_FOOD",   tag = "BUFF", label = "Best Buff Food",      needsMana = false, accent = { 1.00, 0.78, 0.22 } },
    { key = "ELIXIR",      tag = "ELIX", label = "Best Elixir / Flask", needsMana = false, accent = { 0.85, 0.45, 0.98 } },
    { key = "WEAPON_BUFF", tag = "OIL",  label = "Weapon Oil / Stone",  needsMana = false, accent = { 1.00, 0.56, 0.16 } },
    { key = "HEAL_POT",    tag = "HP",   label = "Healing Potion",      needsMana = false, accent = { 0.92, 0.24, 0.22 } },
    { key = "MANA_POT",    tag = "MP",   label = "Mana Potion / Gem",   needsMana = true,  accent = { 0.28, 0.68, 1.00 } },
    { key = "BANDAGE",     tag = "BAND", label = "Best Bandage",        needsMana = false, accent = { 0.95, 0.62, 0.34 } },
    { key = "FOOD",        tag = "FOOD", label = "Recovery Food",       needsMana = false, accent = { 0.32, 0.86, 0.44 } },
    { key = "WATER",       tag = "H2O",  label = "Drinking Water",      needsMana = true,  accent = { 0.32, 0.76, 1.00 } },
    { key = "HEARTH",      tag = "HS",   label = "Hearthstone",         needsMana = false, accent = { 0.38, 0.90, 0.52 } },
}

local initialized = false
local scanPending = false
local scanDelay = 0
local tickerFrame = nil
local lastState = {
    profile = "CASTER",
    profileDef = PROFILES.CASTER,
    isOverride = false,
    detectReason = "Default",
    slots = {},
    byKey = {},
    scannedAt = 0,
}

local function SafeHasShieldEquipped()
    if type(GetInventorySlotInfo) ~= "function" or type(GetInventoryItemLink) ~= "function" then
        return false
    end
    local okS, slotId = pcall(GetInventorySlotInfo, "SecondaryHandSlot")
    slotId = okS and ns.PlainNumber(slotId)
    if not slotId then return false end
    local okL, link = pcall(GetInventoryItemLink, "player", slotId)
    link = okL and ns.PlainString(link)
    if not link then return false end
    local _, _, _, _, _, _, subType, _, equipLoc = ns.GetItemInfoSafe(link)
    if equipLoc == "INVTYPE_SHIELD" then return true end
    local lowSub = string_lower(subType or "")
    return string_find(lowSub, "shield", 1, true) ~= nil or string_find(lowSub, "schild", 1, true) ~= nil
end

local function DetectTalentTabProfile(classFile)
    if type(GetTalentTabInfo) ~= "function" then return nil, nil end
    local bestTab = nil
    local bestPts = 0
    for tab = 1, 3 do
        local ok, a1, a2, a3, a4, a5 = pcall(GetTalentTabInfo, tab)
        if ok then
            -- Classic: (name, icon, pointsSpent, fileName) OR newer: (id, name, desc, icon, pointsSpent)
            local pts = ns.PlainNumber(a3)
            local tabName = ns.PlainString(a1)
            if pts == nil then
                pts = ns.PlainNumber(a5)
                tabName = ns.PlainString(a2)
            end
            if pts and pts > bestPts then
                bestPts = pts
                bestTab = tab
            end
        end
    end
    if bestTab and bestPts > 0 and CLASS_TAB_PROFILES[classFile] then
        local prof = CLASS_TAB_PROFILES[classFile][bestTab]
        if prof then
            return prof, "Talents"
        end
    end
    return nil, nil
end

function Consumables:GetProfile()
    local saved = (ns.charDb and ns.charDb.consumableProfile) or "AUTO"
    if saved ~= "AUTO" and PROFILES[saved] then
        return saved, PROFILES[saved], true, "Manual Override"
    end

    -- 1. ForeverLevelingBiS_API live spec + weights (highest accuracy!)
    if ns.Integrations and type(ns.Integrations.GetFLBProfileAndWeights) == "function" then
        local flb = ns.Integrations:GetFLBProfileAndWeights()
        if flb and PROFILES[flb.profileKey] then
            local base = PROFILES[flb.profileKey]
            local merged = {
                key = base.key,
                code = base.code,
                label = base.label .. " (FLB)",
                weights = flb.weights or base.weights,
            }
            return flb.profileKey, merged, false, flb.sourceLabel or "ForeverLevelingBiS"
        end
    end

    local _, classFile = ns.GetPlayerClassSafe()
    local talProf, talReason = DetectTalentTabProfile(classFile)
    if talProf and PROFILES[talProf] then
        -- Protection Paladin/Warrior check
        if classFile == "WARRIOR" and talProf == "TANK" and not SafeHasShieldEquipped() then
            -- keep TANK if deep prot talents
        end
        return talProf, PROFILES[talProf], false, talReason
    end

    -- ForeverLevelingBiS spec integration if installed
    local flbSpec = ForeverLevelingBiSChar and ns.PlainString(ForeverLevelingBiSChar.spec)
    if flbSpec and SPEC_STRING_PROFILES[flbSpec] then
        local pKey = SPEC_STRING_PROFILES[flbSpec]
        return pKey, PROFILES[pKey], false, "ForeverLevelingBiS (" .. flbSpec .. ")"
    end

    -- Clean class + gear fallback
    if classFile == "MAGE" or classFile == "WARLOCK" then
        return "CASTER", PROFILES.CASTER, false, classFile
    elseif classFile == "ROGUE" then
        return "MELEE_AGI", PROFILES.MELEE_AGI, false, classFile
    elseif classFile == "HUNTER" then
        return "RANGED", PROFILES.RANGED, false, classFile
    elseif classFile == "WARRIOR" then
        if SafeHasShieldEquipped() then
            return "TANK", PROFILES.TANK, false, "Warrior (Shield)"
        end
        return "MELEE_STR", PROFILES.MELEE_STR, false, "Warrior"
    elseif classFile == "PRIEST" then
        return "HEALER", PROFILES.HEALER, false, "Priest"
    elseif classFile == "PALADIN" then
        if SafeHasShieldEquipped() then
            return "TANK", PROFILES.TANK, false, "Paladin (Shield)"
        end
        return "MELEE_STR", PROFILES.MELEE_STR, false, "Paladin"
    elseif classFile == "SHAMAN" then
        return "CASTER", PROFILES.CASTER, false, "Shaman"
    elseif classFile == "DRUID" then
        return "MELEE_AGI", PROFILES.MELEE_AGI, false, "Druid"
    end

    return "CASTER", PROFILES.CASTER, false, "Default"
end

function Consumables:GetProfileOptions()
    local out = { { value = "AUTO", label = "Auto (Class / Spec)" } }
    for i = 2, #PROFILE_ORDER do
        local k = PROFILE_ORDER[i]
        out[#out + 1] = { value = k, label = PROFILES[k].label }
    end
    return out
end

function Consumables:SetProfile(profileKey)
    if not ns.charDb then return end
    if profileKey ~= "AUTO" and not PROFILES[profileKey] then
        profileKey = "AUTO"
    end
    ns.charDb.consumableProfile = profileKey
    self:Scan()
    ns.Emit("DB_UPDATED")
end

function Consumables:CycleProfile()
    local cur = (ns.charDb and ns.charDb.consumableProfile) or "AUTO"
    local nextIdx = 1
    for i = 1, #PROFILE_ORDER do
        if PROFILE_ORDER[i] == cur then
            nextIdx = (i % #PROFILE_ORDER) + 1
            break
        end
    end
    local nextKey = PROFILE_ORDER[nextIdx]
    self:SetProfile(nextKey)
    local activeKey, def, isOv = self:GetProfile()
    ns.Print(string_format("Consumable profile: |cffffd140%s|r (%s)",
        nextKey == "AUTO" and ("Auto -> " .. def.label) or def.label,
        isOv and "Manual" or "Auto"))
    return activeKey, def
end

-- =========================================================================
-- Tooltip & Item Stat Parser (English + German)
-- =========================================================================
local function AddStat(stats, key, amount)
    if amount and amount > 0 then
        stats[key] = (stats[key] or 0) + amount
    end
end

local function ExtractNumbersFromLine(low, stats)
    local n

    -- All stats ("all stats by X", "alle werte um X")
    n = tonumber(string_match(low, "all stats by (%d+)") or string_match(low, "alle werte um (%d+)"))
    if n then
        AddStat(stats, "strength", n)
        AddStat(stats, "agility", n)
        AddStat(stats, "intellect", n)
        AddStat(stats, "spirit", n)
        AddStat(stats, "stamina", n)
    end

    -- Combined spell power & healing ("damage and healing done by magical spells and effects by up to X")
    n = tonumber(string_match(low, "damage and healing.-by up to (%d+)")
        or string_match(low, "spell damage and healing by up to (%d+)")
        or string_match(low, "zauberschaden und heilung um bis zu (%d+)")
        or string_match(low, "spell power by (%d+)")
        or string_match(low, "zaubermacht um (%d+)"))
    if n then
        AddStat(stats, "spellPower", n)
        AddStat(stats, "healingPower", n)
    end

    -- Healing only
    n = tonumber(string_match(low, "healing done by.-up to (%d+)")
        or string_match(low, "healing power by (%d+)")
        or string_match(low, "heilung.-um bis zu (%d+)"))
    if n and not string_find(low, "damage and healing", 1, true) and not string_find(low, "zauberschaden und heilung", 1, true) then
        AddStat(stats, "healingPower", n)
    end

    -- School spell powers
    n = tonumber(string_match(low, "shadow.-up to (%d+)") or string_match(low, "schatten.-bis zu (%d+)"))
    AddStat(stats, "shadowPower", n)
    n = tonumber(string_match(low, "fire.-up to (%d+)") or string_match(low, "feuer.-bis zu (%d+)"))
    AddStat(stats, "firePower", n)
    n = tonumber(string_match(low, "frost.-up to (%d+)") or string_match(low, "frost.-bis zu (%d+)"))
    AddStat(stats, "frostPower", n)
    n = tonumber(string_match(low, "arcane.-up to (%d+)") or string_match(low, "arkan.-bis zu (%d+)"))
    AddStat(stats, "arcanePower", n)
    n = tonumber(string_match(low, "nature.-up to (%d+)") or string_match(low, "natur.-bis zu (%d+)"))
    AddStat(stats, "naturePower", n)

    -- Ranged AP / Melee AP
    n = tonumber(string_match(low, "ranged attack power by (%d+)") or string_match(low, "distanzangriffskraft um (%d+)"))
    AddStat(stats, "rangedAP", n)
    if not n then
        n = tonumber(string_match(low, "attack power by (%d+)") or string_match(low, "angriffskraft um (%d+)"))
        AddStat(stats, "attackPower", n)
    end

    -- Primary stats
    n = tonumber(string_match(low, "strength by (%d+)") or string_match(low, "stärke um (%d+)"))
    AddStat(stats, "strength", n)
    n = tonumber(string_match(low, "agility by (%d+)") or string_match(low, "beweglichkeit um (%d+)"))
    AddStat(stats, "agility", n)
    n = tonumber(string_match(low, "intellect by (%d+)") or string_match(low, "intelligenz um (%d+)"))
    AddStat(stats, "intellect", n)
    n = tonumber(string_match(low, "spirit by (%d+)") or string_match(low, "willenskraft um (%d+)"))
    AddStat(stats, "spirit", n)
    n = tonumber(string_match(low, "stamina by (%d+)") or string_match(low, "ausdauer um (%d+)"))
    AddStat(stats, "stamina", n)

    -- MP5 / HP5
    n = tonumber(string_match(low, "restores (%d+) mana per 5") or string_match(low, "stellt alle 5 sek.-(%d+) mana"))
    AddStat(stats, "mp5", n)
    n = tonumber(string_match(low, "restores (%d+) health per 5") or string_match(low, "stellt alle 5 sek.-(%d+) gesundheit"))
    AddStat(stats, "hp5", n)

    -- Crit / Hit / Haste / Armor / Defense
    n = tonumber(string_match(low, "critical.-by (%d+)%%?") or string_match(low, "kritische.-um (%d+)%%?"))
    AddStat(stats, "crit", n)
    n = tonumber(string_match(low, "hit.-by (%d+)%%?") or string_match(low, "trefferchance.-um (%d+)%%?"))
    AddStat(stats, "hit", n)
    n = tonumber(string_match(low, "haste.-by (%d+)%%?") or string_match(low, "tempowertung.-um (%d+)%%?"))
    AddStat(stats, "haste", n)
    n = tonumber(string_match(low, "armor by (%d+)") or string_match(low, "rüstung um (%d+)"))
    AddStat(stats, "armor", n)
    n = tonumber(string_match(low, "defense.-by (%d+)") or string_match(low, "verteidigung.-um (%d+)"))
    AddStat(stats, "defense", n)

    -- Weapon sharpening / weightstone ("weapon damage by +X" / "waffenschaden um X")
    n = tonumber(string_match(low, "weapon damage by %+?(%d+)") or string_match(low, "waffenschaden um %+?(%d+)"))
    if n then
        AddStat(stats, "attackPower", n * 14)
    end
end

local function InspectConsumableTooltip(bag, slot)
    local info = {
        isWellFed = false,
        isConjured = false,
        hasUse = false,
        restoreHealth = 0,
        restoreMana = 0,
        stats = {},
    }

    if not (C_TooltipInfo and type(C_TooltipInfo.GetBagItem) == "function") then
        return info
    end

    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    data = ok and ns.Plain(data)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return info
    end

    for i = 1, #data.lines do
        local ln = data.lines[i]
        local left = type(ln) == "table" and ns.PlainString(ln.leftText)
        if left and left ~= "" then
            local low = string_lower(left)

            if string_find(low, "conjured", 1, true) or string_find(low, "herbeigezaubert", 1, true) then
                info.isConjured = true
            end
            if string_find(low, "^use:") or string_find(low, "^benutzen:") then
                info.hasUse = true
            end
            if string_find(low, "well fed", 1, true)
                or string_find(low, "satt", 1, true)
                or string_find(low, "spend at least", 1, true)
                or string_find(low, "mindestens 10 sekunden", 1, true)
                or string_find(low, "increases your", 1, true)
                or string_find(low, "erhöht eure", 1, true) then
                if string_find(low, "increases", 1, true) or string_find(low, "erhöht", 1, true) or string_find(low, "well fed", 1, true) or string_find(low, "restores %d+ mana per 5") then
                    info.isWellFed = true
                end
            end

            -- Restore Health / Mana (not "per 5")
            if not string_find(low, "per 5", 1, true) and not string_find(low, "alle 5", 1, true) then
                local hp = tonumber(string_match(low, "restores (%d+) to (%d+) health")
                    or string_match(low, "restores (%d+) health")
                    or string_match(low, "stellt (%d+) bis (%d+) gesundheit")
                    or string_match(low, "stellt (%d+) gesundheit")
                    or string_match(low, "heals (%d+)"))
                if hp and hp > info.restoreHealth then
                    info.restoreHealth = hp
                end

                local mp = tonumber(string_match(low, "restores (%d+) to (%d+) mana")
                    or string_match(low, "restores (%d+) mana")
                    or string_match(low, "stellt (%d+) bis (%d+) mana")
                    or string_match(low, "stellt (%d+) mana"))
                if mp and mp > info.restoreMana then
                    info.restoreMana = mp
                end
            end

            ExtractNumbersFromLine(low, info.stats)
        end
    end

    return info
end

local function ScoreStats(stats, profileDef, classFile)
    if type(stats) ~= "table" or not profileDef then return 0 end
    local weights = profileDef.weights or {}
    local schoolBoost = CLASS_SCHOOL_BOOST[classFile] or {}
    local score = 0

    for statKey, val in pairs(stats) do
        local w = weights[statKey] or 0
        local boost = schoolBoost[statKey] or 1.0
        score = score + (val * w * boost)
    end
    return score
end

local function FormatStatSummary(stats, restoreH, restoreM)
    local parts = {}
    local order = {
        { "spellPower", "SP" }, { "healingPower", "Heal" }, { "shadowPower", "Shadow" },
        { "firePower", "Fire" }, { "frostPower", "Frost" }, { "attackPower", "AP" },
        { "rangedAP", "RAP" }, { "strength", "Str" }, { "agility", "Agi" },
        { "intellect", "Int" }, { "spirit", "Spi" }, { "stamina", "Sta" },
        { "mp5", "MP5" }, { "crit", "Crit%" }, { "hit", "Hit%" }, { "defense", "Def" },
    }
    for i = 1, #order do
        local k, lbl = order[i][1], order[i][2]
        if stats[k] and stats[k] > 0 then
            parts[#parts + 1] = string_format("+%d %s", stats[k], lbl)
            if #parts >= 3 then break end
        end
    end
    if #parts == 0 then
        if restoreH > 0 and restoreM > 0 then
            return string_format("%d HP / %d MP", restoreH, restoreM)
        elseif restoreH > 0 then
            return string_format("%d HP", restoreH)
        elseif restoreM > 0 then
            return string_format("%d MP", restoreM)
        end
    end
    return table.concat(parts, ", ")
end

-- =========================================================================
-- Categorizer
-- =========================================================================
local function ClassifyBagItem(itemID, name, itemSubType, classID, subClassID, reqLevel, tip, profileKey, profileDef, classFile)
    local lowName = string_lower(name or "")
    local lowSub = string_lower(itemSubType or "")

    -- 1. Hearthstone
    if itemID == HEARTHSTONE_ID then
        return "HEARTH", 1000, "Hearthstone"
    end
    if SOULSTONE_IDS[itemID] then
        return "HEARTH", 200, "Soulstone"
    end
    if PORTAL_RUNE_IDS[itemID] then
        return "HEARTH", 100, "Portal Rune"
    end

    -- 2. Healthstones / Mana Gems / Runes
    if HEALTHSTONE_IDS[itemID] or string_find(lowName, "healthstone", 1, true) or string_find(lowName, "gesundheitsstein", 1, true) then
        return "HEAL_POT", 5000 + (reqLevel or 0) * 20 + tip.restoreHealth, "Healthstone"
    end
    if MANA_GEM_IDS[itemID] or string_find(lowName, "mana ruby", 1, true) or string_find(lowName, "mana citrine", 1, true)
        or string_find(lowName, "mana jade", 1, true) or string_find(lowName, "mana agate", 1, true) then
        return "MANA_POT", 5000 + (reqLevel or 0) * 20 + tip.restoreMana, "Mana Gem"
    end
    if RUNE_RESTORE_IDS[itemID] then
        return "MANA_POT", 3500 + tip.restoreMana, "Mana Rune"
    end

    -- 3. Bandages
    if subClassID == 7 or string_find(lowSub, "bandage", 1, true) or string_find(lowSub, "verband", 1, true)
        or string_find(lowName, "bandage", 1, true) or string_find(lowName, "verband", 1, true) then
        local sc = tip.restoreHealth + (reqLevel or 0) * 15
        if sc <= 0 then sc = 50 end
        return "BANDAGE", sc, FormatStatSummary(tip.stats, tip.restoreHealth, 0)
    end

    -- 4. Weapon Oils / Sharpening Stones / Weightstones / Poisons
    if string_find(lowName, "wizard oil", 1, true) or string_find(lowName, "mana oil", 1, true)
        or string_find(lowName, "zauberöl", 1, true) or string_find(lowName, "manaöl", 1, true)
        or string_find(lowName, "sharpening stone", 1, true) or string_find(lowName, "wetzstein", 1, true)
        or string_find(lowName, "weightstone", 1, true) or string_find(lowName, "gewichtsstein", 1, true)
        or string_find(lowName, "poison", 1, true) or string_find(lowName, "gift", 1, true)
        or string_find(lowName, "firestone", 1, true) or string_find(lowName, "spellstone", 1, true) then
        local isCasterOil = string_find(lowName, "wizard", 1, true) or string_find(lowName, "mana", 1, true)
            or string_find(lowName, "zauber", 1, true) or string_find(lowName, "spellstone", 1, true)
        local isPoison = string_find(lowName, "poison", 1, true) or string_find(lowName, "gift", 1, true)
        local isCasterProf = (profileKey == "CASTER" or profileKey == "HEALER")
        local matchBonus = 0
        if isCasterProf and isCasterOil then
            matchBonus = 500
        elseif (not isCasterProf) and (not isCasterOil) then
            matchBonus = 500
        end
        if classFile == "ROGUE" and isPoison then
            matchBonus = 800
        end
        local statScore = ScoreStats(tip.stats, profileDef, classFile)
        return "WEAPON_BUFF", matchBonus + statScore + (reqLevel or 0) * 5, FormatStatSummary(tip.stats, 0, 0)
    end

    if classID ~= 0 then
        return nil
    end

    -- 5. Potions (Healing / Mana / Rejuv)
    local isPot = (subClassID == 1) or string_find(lowSub, "potion", 1, true) or string_find(lowName, "potion", 1, true) or string_find(lowName, "trank", 1, true)
    if isPot and not string_find(lowName, "oil", 1, true) then
        if tip.restoreHealth > 0 and tip.restoreMana == 0 then
            return "HEAL_POT", tip.restoreHealth + (reqLevel or 0) * 10, FormatStatSummary(tip.stats, tip.restoreHealth, 0)
        elseif tip.restoreMana > 0 and tip.restoreHealth == 0 then
            return "MANA_POT", tip.restoreMana + (reqLevel or 0) * 10, FormatStatSummary(tip.stats, 0, tip.restoreMana)
        elseif tip.restoreHealth > 0 and tip.restoreMana > 0 then
            if profileKey == "CASTER" or profileKey == "HEALER" then
                return "MANA_POT", tip.restoreMana + tip.restoreHealth * 0.5 + (reqLevel or 0) * 10, "Rejuvenation"
            end
            return "HEAL_POT", tip.restoreHealth + tip.restoreMana * 0.5 + (reqLevel or 0) * 10, "Rejuvenation"
        elseif string_find(lowName, "healing", 1, true) or string_find(lowName, "heil", 1, true) then
            return "HEAL_POT", 100 + (reqLevel or 0) * 15, "Healing"
        elseif string_find(lowName, "mana", 1, true) then
            return "MANA_POT", 100 + (reqLevel or 0) * 15, "Mana"
        end
    end

    -- 6. Scrolls & Elixirs & Flasks
    local isElixir = (subClassID == 2 or subClassID == 3 or subClassID == 4)
        or string_find(lowSub, "elixir", 1, true) or string_find(lowSub, "flask", 1, true) or string_find(lowSub, "scroll", 1, true)
        or string_find(lowName, "elixir", 1, true) or string_find(lowName, "elixier", 1, true)
        or string_find(lowName, "flask", 1, true) or string_find(lowName, "fläschchen", 1, true)
        or string_find(lowName, "scroll of", 1, true) or string_find(lowName, "rolle d", 1, true)
        or string_find(lowName, "rumsey", 1, true) or string_find(lowName, "juju", 1, true) or string_find(lowName, "firewater", 1, true)
    if isElixir then
        local statScore = ScoreStats(tip.stats, profileDef, classFile)
        local flaskBonus = (subClassID == 3 or string_find(lowName, "flask", 1, true) or string_find(lowName, "fläschchen", 1, true)) and 150 or 0
        local sc = statScore + flaskBonus + (reqLevel or 0) * 0.5
        if sc <= 0 then
            sc = (reqLevel or 1) * 0.4
        end
        return "ELIXIR", sc, FormatStatSummary(tip.stats, 0, 0)
    end

    -- 7. Food & Drink (split into BUFF_FOOD vs FOOD vs WATER)
    local isFoodOrDrink = (subClassID == 5)
        or string_find(lowSub, "food", 1, true) or string_find(lowSub, "drink", 1, true)
        or tip.restoreHealth > 0 or tip.restoreMana > 0 or tip.isWellFed

    if isFoodOrDrink then
        local statScore = ScoreStats(tip.stats, profileDef, classFile)
        if tip.isWellFed or statScore > 0 then
            local sc = statScore + (reqLevel or 0) * 0.25 + (tip.restoreHealth * 0.005)
            if sc <= 0 then
                sc = 10 + (reqLevel or 0) * 0.5
            end
            return "BUFF_FOOD", sc, FormatStatSummary(tip.stats, tip.restoreHealth, tip.restoreMana)
        end

        local isDrink = string_find(lowSub, "drink", 1, true)
            or (tip.restoreMana > 0 and tip.restoreHealth == 0)
            or string_find(lowName, "water", 1, true) or string_find(lowName, "wasser", 1, true)
            or string_find(lowName, "juice", 1, true) or string_find(lowName, "milk", 1, true)
            or string_find(lowName, "nectar", 1, true) or string_find(lowName, "spring", 1, true)

        if isDrink then
            local conjBonus = tip.isConjured and 200 or 0
            local sc = tip.restoreMana + conjBonus + (reqLevel or 0) * 10
            return "WATER", sc, FormatStatSummary(tip.stats, 0, tip.restoreMana)
        end

        if tip.restoreHealth > 0 or string_find(lowSub, "food", 1, true) then
            local conjBonus = tip.isConjured and 200 or 0
            local sc = tip.restoreHealth + conjBonus + (reqLevel or 0) * 10
            return "FOOD", sc, FormatStatSummary(tip.stats, tip.restoreHealth, 0)
        end
    end

    return nil
end

-- =========================================================================
-- Scan & Public API
-- =========================================================================
function Consumables:Scan()
    local profileKey, profileDef, isOverride, detectReason = self:GetProfile()
    local _, classFile = ns.GetPlayerClassSafe()
    local playerLevel = ns.UnitLevelSafe("player") or 1
    local isNonMana = ns.NON_MANA_CLASSES and ns.NON_MANA_CLASSES[classFile]

    local buckets = {}
    local seenByCatItem = {}
    for i = 1, #SLOT_DEFS do
        local k = SLOT_DEFS[i].key
        buckets[k] = {}
        seenByCatItem[k] = {}
    end

    for bag = 0, 4 do
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, numSlots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID then
                local itemID = info.itemID
                local count = math_max(1, info.stackCount or 1)
                local query = info.link or itemID
                local name, link, quality, _, reqLevel, _, itemSubType, _, _, icon, _, classID, subClassID = ns.GetItemInfoSafe(query)
                if name and (not reqLevel or reqLevel <= playerLevel) then
                    if classID == 0 or itemID == HEARTHSTONE_ID or SOULSTONE_IDS[itemID] or PORTAL_RUNE_IDS[itemID] then
                        local tip = InspectConsumableTooltip(bag, slot)
                        local cat, score, reason = ClassifyBagItem(itemID, name, itemSubType, classID, subClassID, reqLevel, tip, profileKey, profileDef, classFile)
                        if cat and buckets[cat] then
                            local existing = seenByCatItem[cat][itemID]
                            if existing then
                                existing.totalCount = existing.totalCount + count
                            else
                                local rec = {
                                    itemID = itemID,
                                    bag = bag,
                                    slot = slot,
                                    link = link or info.link,
                                    name = name,
                                    quality = quality or info.quality or 1,
                                    icon = icon or info.icon or ns.GetItemIconSafe(itemID),
                                    totalCount = count,
                                    score = score or 0,
                                    reason = (reason and reason ~= "") and reason or ("Lv " .. tostring(reqLevel or 1)),
                                }
                                seenByCatItem[cat][itemID] = rec
                                buckets[cat][#buckets[cat] + 1] = rec
                            end
                        end
                    end
                end
            end
        end
    end

    local slots = {}
    local byKey = {}
    local showHearth = (ns.GetSetting == nil) or (ns.GetSetting("consumableBarShowHearth") ~= false)

    for i = 1, #SLOT_DEFS do
        local def = SLOT_DEFS[i]
        local skip = (def.needsMana and isNonMana) or (def.key == "HEARTH" and not showHearth)
        if not skip then
            local list = buckets[def.key]
            table_sort(list, function(a, b)
                if a.score ~= b.score then return a.score > b.score end
                if a.totalCount ~= b.totalCount then return a.totalCount > b.totalCount end
                return a.itemID < b.itemID
            end)

            local slotData = {
                key = def.key,
                tag = def.tag,
                label = def.label,
                accent = def.accent,
                primary = list[1],
                secondary = list[2],
                candidates = list,
            }
            slots[#slots + 1] = slotData
            byKey[def.key] = slotData
        end
    end

    lastState = {
        profile = profileKey,
        profileDef = profileDef,
        isOverride = isOverride,
        detectReason = detectReason,
        slots = slots,
        byKey = byKey,
        scannedAt = ns.Now(),
    }

    ns.Emit("CONSUMABLES_UPDATED", lastState)
    return lastState
end

function Consumables:GetState()
    return lastState
end

local function SafeGetWeaponEnchant()
    if type(GetWeaponEnchantInfo) ~= "function" then
        return false, 0, false, 0
    end
    local ok, hasMH, mhExp, _, _, hasOH, ohExp = pcall(GetWeaponEnchantInfo)
    if not ok then
        return false, 0, false, 0
    end
    hasMH = (ns.PlainBool(hasMH) == true)
    hasOH = (ns.PlainBool(hasOH) == true)
    local mhSec = hasMH and math_floor((ns.PlainNumber(mhExp) or 0) / 1000) or 0
    local ohSec = hasOH and math_floor((ns.PlainNumber(ohExp) or 0) / 1000) or 0
    return hasMH, mhSec, hasOH, ohSec
end

function Consumables:GetActiveBuffs()
    local now = ns.Clock()
    local result = {
        BUFF_FOOD   = { active = false, remaining = 0, name = nil },
        ELIXIR      = { active = false, remaining = 0, name = nil },
        WEAPON_BUFF = { active = false, remaining = 0, name = nil },
    }

    local byKey = lastState.byKey or {}
    local elixPri = byKey.ELIXIR and byKey.ELIXIR.primary
    local elixSec = byKey.ELIXIR and byKey.ELIXIR.secondary
    local elixPriLow = elixPri and elixPri.name and string_lower(elixPri.name) or nil
    local elixSecLow = elixSec and elixSec.name and string_lower(elixSec.name) or nil

    local foodPri = byKey.BUFF_FOOD and byKey.BUFF_FOOD.primary
    local foodPriLow = foodPri and foodPri.name and string_lower(foodPri.name) or nil

    local idx = 1
    while idx <= 40 do
        local auraName, expTime, duration
        if C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", idx, "HELPFUL")
            aura = ok and ns.Plain(aura)
            if type(aura) ~= "table" then break end
            auraName = ns.PlainString(aura.name)
            expTime = ns.PlainNumber(aura.expirationTime)
            duration = ns.PlainNumber(aura.duration)
        elseif type(UnitBuff) == "function" then
            local ok, n, _, _, _, d, e = pcall(UnitBuff, "player", idx)
            if not ok then break end
            auraName = ns.PlainString(n)
            duration = ns.PlainNumber(d)
            expTime = ns.PlainNumber(e)
            if auraName == nil then break end
        else
            break
        end

        if auraName and auraName ~= "" then
            local low = string_lower(auraName)
            local rem = 0
            if expTime and expTime > 0 then
                rem = math_max(0, math_floor(expTime - now + 0.5))
            elseif duration and duration > 0 then
                rem = math_floor(duration + 0.5)
            end

            -- Buff Food detection ("Well Fed", "Satt", or food buff name)
            if string_find(low, "well fed", 1, true)
                or string_find(low, "satt", 1, true)
                or string_find(low, "food", 1, true)
                or (foodPriLow and string_find(low, foodPriLow, 1, true)) then
                if not result.BUFF_FOOD.active or rem > result.BUFF_FOOD.remaining then
                    result.BUFF_FOOD.active = true
                    result.BUFF_FOOD.remaining = rem
                    result.BUFF_FOOD.name = auraName
                end
            end

            -- Elixir / Flask / Scroll detection
            local isElixirAura = string_find(low, "elixir", 1, true)
                or string_find(low, "elixier", 1, true)
                or string_find(low, "flask", 1, true)
                or string_find(low, "fläschchen", 1, true)
                or string_find(low, "supreme power", 1, true)
                or string_find(low, "arcane power", 1, true)
                or string_find(low, "shadow power", 1, true)
                or string_find(low, "greater arcane", 1, true)
                or string_find(low, "firepower", 1, true)
                or string_find(low, "frost power", 1, true)
                or string_find(low, "mongoose", 1, true)
                or string_find(low, "fortitude", 1, true)
                or string_find(low, "juju", 1, true)
                or string_find(low, "rumsey", 1, true)
                or string_find(low, "firewater", 1, true)
                or string_find(low, "scroll of", 1, true)
                or (elixPriLow and string_find(elixPriLow, low, 1, true))
                or (elixSecLow and string_find(elixSecLow, low, 1, true))
            if isElixirAura then
                if not result.ELIXIR.active or rem > result.ELIXIR.remaining then
                    result.ELIXIR.active = true
                    result.ELIXIR.remaining = rem
                    result.ELIXIR.name = auraName
                end
            end
        end

        idx = idx + 1
    end

    local hasMH, mhSec, hasOH, ohSec = SafeGetWeaponEnchant()
    if hasMH or hasOH then
        result.WEAPON_BUFF.active = true
        result.WEAPON_BUFF.remaining = (hasMH and mhSec > 0) and mhSec or ohSec
        result.WEAPON_BUFF.name = hasMH and "Main Hand Enchant" or "Off Hand Enchant"
    end

    return result
end

local function ScheduleScan()
    scanPending = true
    scanDelay = 0.20
    if tickerFrame then
        tickerFrame:Show()
    end
end

function Consumables:Init()
    if initialized then return end
    initialized = true

    tickerFrame = CreateFrame("Frame")
    tickerFrame:Hide()
    tickerFrame:SetScript("OnUpdate", function(self, elapsed)
        if not scanPending then
            self:Hide()
            return
        end
        scanDelay = scanDelay - (elapsed or 0)
        if scanDelay <= 0 then
            scanPending = false
            self:Hide()
            Consumables:Scan()
        end
    end)

    ns.RegisterEvent("PLAYER_ENTERING_WORLD", ScheduleScan)
    ns.RegisterEvent("BAG_UPDATE_DELAYED", ScheduleScan)
    ns.RegisterEvent("PLAYER_LEVEL_UP", ScheduleScan)
    ns.RegisterEvent("CHARACTER_POINTS_CHANGED", ScheduleScan)
    ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", ScheduleScan)

    ns.On("SETTINGS_CHANGED", function(key)
        if key == "consumableBarShowHearth" then
            ScheduleScan()
        end
    end)

    if ns.Integrations and type(ns.Integrations.SubscribeFLB) == "function" then
        ns.Integrations:SubscribeFLB(ScheduleScan)
    end
end
