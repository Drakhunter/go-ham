-- =========================================================================
-- Systems/SessionEngine.lua
-- Live XP/h, Gold/h, Loot Ledger, Zone Breakdown, AFK Auto-Pause & History
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Session = {}
ns.Session = Session

local math_floor = math.floor
local math_ceil = math.ceil
local math_max = math.max
local math_min = math.min

local MAX_HISTORY = 30
local AFK_TIMEOUT_SEC = 180
local KILL_DEDUPE_SEC = 0.45
local MERCHANT_DELTA_TTL = 2.0

local tickerFrame = nil
local tickAccum = 0
local lastKillClock = -10
local expectedMerchantDelta = 0
local expectedMerchantClock = 0
local initialized = false

local state = {
    startedAt = 0,
    activeSeconds = 0,
    isPaused = false,
    pauseReason = nil,
    lastActivityClock = 0,
    startLevel = 1,
    lastXP = 0,
    lastMaxXP = 1,
    xpInitialized = false,
    xpGained = 0,
    mobKills = 0,
    mobXpSum = 0,
    mobXpCount = 0,
    repGained = 0,
    repFaction = nil,
    rawCoinGained = 0,
    vendorSalesGained = 0,
    lootVendorValue = 0,
    expensesCopper = 0,
    matsCount = 0,
    matsVendorCopper = 0,
    combatSeconds = 0,
    inCombat = false,
    atMerchant = false,
    lastMoney = 0,
    moneyInitialized = false,
    currentZone = "Azeroth",
    lootLedger = {},
    zones = {},
    activeRun = nil,
}

Session.state = state

local function GetZoneNameSafe()
    local z = nil
    if type(GetRealZoneText) == "function" then
        local ok, val = pcall(GetRealZoneText)
        if ok then
            z = ns.PlainString(val)
        end
    end
    if not z or z == "" then
        if type(GetZoneText) == "function" then
            local ok, val = pcall(GetZoneText)
            if ok then
                z = ns.PlainString(val)
            end
        end
    end
    if not z or z == "" then
        z = "Azeroth"
    end
    return z
end

local function EnsureZone(zoneName)
    local name = (type(zoneName) == "string" and zoneName ~= "") and zoneName or "Azeroth"
    local z = state.zones[name]
    if not z then
        z = {
            name = name,
            seconds = 0,
            kills = 0,
            xp = 0,
            netCopper = 0,
            lootValue = 0,
        }
        state.zones[name] = z
    end
    return z
end

local function GetMaxPlayerLevelSafe()
    if type(GetMaxPlayerLevel) == "function" then
        local ok, lvl = pcall(GetMaxPlayerLevel)
        lvl = ok and ns.PlainNumber(lvl)
        if lvl and lvl > 0 then
            return lvl
        end
    end
    if type(MAX_PLAYER_LEVEL) == "number" and MAX_PLAYER_LEVEL > 0 then
        return MAX_PLAYER_LEVEL
    end
    return 60
end

local function ReadPlayerXPSafe()
    local curXP, maxXP = nil, nil
    if type(UnitXP) == "function" then
        local ok, v = pcall(UnitXP, "player")
        if ok then curXP = ns.PlainNumber(v) end
    end
    if type(UnitXPMax) == "function" then
        local ok, v = pcall(UnitXPMax, "player")
        if ok then maxXP = ns.PlainNumber(v) end
    end
    return curXP, maxXP
end

local function TouchActivity()
    state.lastActivityClock = ns.Clock()
    if state.isPaused and state.pauseReason == "AFK" then
        state.isPaused = false
        state.pauseReason = nil
    end
end

local function ArchiveDungeonRun(run)
    if type(run) ~= "table" or not ns.db then return end
    if (run.seconds or 0) < 30 and (run.kills or 0) <= 0 then return end
    if type(ns.db.dungeonRuns) ~= "table" then
        ns.db.dungeonRuns = {}
    end
    local netProfit = (run.rawCoin or 0) + (run.lootValue or 0) - (run.expenses or 0)
    local hours = (run.seconds and run.seconds > 0) and (run.seconds / 3600) or 0
    local gph = hours > 0 and math_floor(netProfit / hours + 0.5) or 0
    table.insert(ns.db.dungeonRuns, 1, {
        dungeon = run.dungeon or "Dungeon",
        startedAt = run.startedAt or ns.Now(),
        endedAt = ns.Now(),
        duration = run.seconds or 0,
        kills = run.kills or 0,
        xp = run.xp or 0,
        netProfitCopper = netProfit,
        goldPerHour = gph,
        expenses = run.expenses or 0,
    })
    while #ns.db.dungeonRuns > 20 do
        table.remove(ns.db.dungeonRuns)
    end
    ns.Emit("DB_UPDATED")
end

local function SyncInstanceRunState()
    local inInst, instType = false, "none"
    if type(IsInInstance) == "function" then
        local ok, i1, i2 = pcall(IsInInstance)
        if ok then
            inInst = (ns.PlainBool(i1) == true)
            instType = ns.PlainString(i2) or "none"
        end
    end

    if inInst and (instType == "party" or instType == "raid") then
        local dName = nil
        if type(GetInstanceInfo) == "function" then
            local ok, n = pcall(GetInstanceInfo)
            dName = ok and ns.PlainString(n)
        end
        if not dName or dName == "" then
            dName = GetZoneNameSafe()
        end
        if state.activeRun and state.activeRun.dungeon ~= dName then
            ArchiveDungeonRun(state.activeRun)
            state.activeRun = nil
        end
        if not state.activeRun then
            state.activeRun = {
                dungeon = dName,
                startedAt = ns.Now(),
                seconds = 0,
                kills = 0,
                xp = 0,
                rawCoin = 0,
                lootValue = 0,
                expenses = 0,
            }
        end
    elseif state.activeRun then
        ArchiveDungeonRun(state.activeRun)
        state.activeRun = nil
    end
end

local function SyncBaselines()
    local zone = GetZoneNameSafe()
    state.currentZone = zone
    EnsureZone(zone)
    SyncInstanceRunState()

    local curXP, maxXP = ReadPlayerXPSafe()
    if curXP and maxXP and maxXP > 0 then
        if not state.xpInitialized then
            state.lastXP = curXP
            state.lastMaxXP = maxXP
            state.xpInitialized = true
        end
    end

    if not state.moneyInitialized then
        state.lastMoney = ns.GetMoneySafe()
        state.moneyInitialized = true
    end

    if not state.startLevel or state.startLevel <= 0 then
        state.startLevel = ns.UnitLevelSafe("player") or 1
    end

    if not state.repFaction then
        local wf = ns.GetWatchedFactionSafe()
        if wf and wf.name then
            state.repFaction = wf.name
        end
    end
end

local function ResetStateFields()
    local nowClock = ns.Clock()
    local zone = GetZoneNameSafe()
    local curXP, maxXP = ReadPlayerXPSafe()

    state.startedAt = ns.Now()
    state.activeSeconds = 0
    state.isPaused = false
    state.pauseReason = nil
    state.lastActivityClock = nowClock
    state.startLevel = ns.UnitLevelSafe("player") or 1
    state.lastXP = curXP or 0
    state.lastMaxXP = (maxXP and maxXP > 0) and maxXP or 1
    state.xpInitialized = (curXP ~= nil and maxXP ~= nil and maxXP > 0)
    state.xpGained = 0
    state.mobKills = 0
    state.mobXpSum = 0
    state.mobXpCount = 0
    state.repGained = 0
    state.repFaction = nil
    state.rawCoinGained = 0
    state.vendorSalesGained = 0
    state.lootVendorValue = 0
    state.expensesCopper = 0
    state.matsCount = 0
    state.matsVendorCopper = 0
    state.combatSeconds = 0
    state.inCombat = (type(UnitAffectingCombat) == "function" and ns.PlainBool(select(2, pcall(UnitAffectingCombat, "player")))) or false
    state.lastMoney = ns.GetMoneySafe()
    state.moneyInitialized = true
    state.currentZone = zone
    state.lootLedger = {}
    state.zones = {}
    state.activeRun = nil

    EnsureZone(zone)
    SyncInstanceRunState()

    local wf = ns.GetWatchedFactionSafe()
    if wf and wf.name then
        state.repFaction = wf.name
    end

    lastKillClock = -10
    expectedMerchantDelta = 0
    expectedMerchantClock = 0
    tickAccum = 0
end

local function ProcessXPGain()
    local curXP, maxXP = ReadPlayerXPSafe()
    if not curXP or not maxXP or maxXP <= 0 then
        return 0
    end

    if not state.xpInitialized then
        state.lastXP = curXP
        state.lastMaxXP = maxXP
        state.xpInitialized = true
        return 0
    end

    local delta = 0
    if maxXP == state.lastMaxXP and curXP >= state.lastXP then
        delta = curXP - state.lastXP
    elseif curXP < state.lastXP or maxXP ~= state.lastMaxXP then
        delta = math_max(0, (state.lastMaxXP - state.lastXP) + curXP)
    end

    state.lastXP = curXP
    state.lastMaxXP = maxXP

    if delta > 0 then
        state.xpGained = state.xpGained + delta
        EnsureZone(state.currentZone).xp = EnsureZone(state.currentZone).xp + delta
        if state.activeRun then
            state.activeRun.xp = state.activeRun.xp + delta
        end
        TouchActivity()
    end

    return delta
end

local function RecordKill()
    local now = ns.Clock()
    if (now - lastKillClock) < KILL_DEDUPE_SEC then
        return false
    end
    lastKillClock = now
    state.mobKills = state.mobKills + 1
    EnsureZone(state.currentZone).kills = EnsureZone(state.currentZone).kills + 1
    if state.activeRun then
        state.activeRun.kills = state.activeRun.kills + 1
    end
    TouchActivity()
    ns.Emit("SESSION_UPDATED", Session:GetMetrics())
    return true
end

local function ParseLootMessage(msg)
    local isSelfLoot = string.find(msg, "You receive loot:", 1, true)
        or string.find(msg, "Ihr erhaltet Beute:", 1, true)
        or string.find(msg, "You won:", 1, true)
    if not isSelfLoot then
        return
    end

    local itemLink = string.match(msg, "(|c[^|]+|Hitem:[^|]+|h%[.-%]|h|r)")
        or string.match(msg, "(|Hitem:[^|]+|h%[.-%]|h)")
    if not itemLink then
        return
    end

    local itemID = tonumber(string.match(itemLink, "Hitem:(%d+)"))
    local instantID, _, _, _, instantIcon = ns.GetItemInstantSafe(itemLink)
    itemID = itemID or instantID
    if not itemID then
        return
    end

    local name, resolvedLink, quality, _, _, _, _, _, _, infoIcon, sellPrice, classID = ns.GetItemInfoSafe(itemLink)
    if not name then
        name = string.match(itemLink, "%[(.-)%]") or ("Item #" .. tostring(itemID))
    end
    local icon = infoIcon or instantIcon or ns.GetItemIconSafe(itemID)
    quality = quality or 1
    local unitPrice = sellPrice or 0

    local qtyStr = string.match(msg, "|h%[.-%]|h|?r?%s*x(%d+)") or string.match(msg, "x(%d+)%.?$")
    local qty = tonumber(qtyStr) or 1
    if qty < 1 then qty = 1 end

    local entry = state.lootLedger[itemID]
    if not entry then
        entry = {
            itemID = itemID,
            name = name,
            link = resolvedLink or itemLink,
            icon = icon,
            quality = quality,
            unitPrice = unitPrice,
            count = 0,
            totalPrice = 0,
            lastSeen = ns.Now(),
        }
        state.lootLedger[itemID] = entry
    else
        if resolvedLink then entry.link = resolvedLink end
        if name and name ~= "" then entry.name = name end
        if icon then entry.icon = icon end
        if quality then entry.quality = quality end
        if unitPrice > 0 then entry.unitPrice = unitPrice end
        entry.lastSeen = ns.Now()
    end

    entry.count = entry.count + qty
    entry.totalPrice = entry.unitPrice * entry.count

    local addedValue = entry.unitPrice * qty
    if addedValue > 0 then
        state.lootVendorValue = state.lootVendorValue + addedValue
        local z = EnsureZone(state.currentZone)
        z.lootValue = z.lootValue + addedValue
        if state.activeRun then
            state.activeRun.lootValue = state.activeRun.lootValue + addedValue
        end
    end

    if classID == 7 then
        state.matsCount = state.matsCount + qty
        state.matsVendorCopper = state.matsVendorCopper + addedValue
    end

    TouchActivity()
    ns.Emit("LOOT_RECORDED", entry)
    ns.Emit("SESSION_UPDATED", Session:GetMetrics())

    if quality >= 4 then
        if ns.Sound then
            ns.Sound:Play("LOOT_EPIC")
        end
        ns.Emit("CALLOUT", {
            kind = (quality >= 5) and "LEGENDARY LOOT" or "EPIC LOOT",
            title = entry.name,
            subtitle = (qty > 1)
                and string.format("x%d looted in %s", qty, state.currentZone)
                or string.format("Looted in %s", state.currentZone),
            color = (quality >= 5) and ns.COLORS.ORANGE or ns.COLORS.PURPLE,
            icon = entry.icon,
            duration = 3.2,
        })
    end
end

local function ParseFactionMessage(msg)
    if string.find(msg, "decreased", 1, true) or string.find(msg, "verringert", 1, true) then
        return
    end

    local repStr = string.match(msg, "increased by (%d+)")
        or string.match(msg, "um (%d+) verbessert")
        or string.match(msg, "(%d+)")
    local amount = tonumber(repStr)
    if not amount or amount <= 0 then
        return
    end

    local faction = string.match(msg, "Reputation with (.-) increased")
        or string.match(msg, "Your reputation with (.-) has increased")
        or string.match(msg, "Euer Ruf bei (.-) hat")
    if faction then
        faction = string.match(faction, "^%s*(.-)%s*$")
    end

    if not faction or faction == "" then
        local wf = ns.GetWatchedFactionSafe()
        if wf and wf.name then
            faction = wf.name
        end
    end

    state.repGained = state.repGained + amount
    if faction and faction ~= "" then
        state.repFaction = faction
    end

    TouchActivity()
    ns.Emit("SESSION_UPDATED", Session:GetMetrics())
end

local function HandleMoneyChanged()
    local curMoney = ns.GetMoneySafe()
    if not state.moneyInitialized then
        state.lastMoney = curMoney
        state.moneyInitialized = true
        return
    end

    local delta = curMoney - state.lastMoney
    state.lastMoney = curMoney
    if delta == 0 then
        return
    end

    local now = ns.Clock()
    if (now - expectedMerchantClock) > MERCHANT_DELTA_TTL then
        expectedMerchantDelta = 0
    end

    if state.atMerchant then
        local residual = delta
        if delta > 0 and expectedMerchantDelta > 0 then
            local consumed = math_min(delta, expectedMerchantDelta)
            expectedMerchantDelta = expectedMerchantDelta - consumed
            residual = delta - consumed
        elseif delta < 0 and expectedMerchantDelta < 0 then
            local consumed = math_min(-delta, -expectedMerchantDelta)
            expectedMerchantDelta = expectedMerchantDelta + consumed
            residual = delta + consumed
        end

        if residual > 0 then
            state.vendorSalesGained = state.vendorSalesGained + residual
            local z = EnsureZone(state.currentZone)
            z.netCopper = z.netCopper + residual
            TouchActivity()
            ns.Emit("SESSION_UPDATED", Session:GetMetrics())
        elseif residual < 0 then
            local cost = -residual
            state.expensesCopper = state.expensesCopper + cost
            local z = EnsureZone(state.currentZone)
            z.netCopper = z.netCopper - cost
            if state.activeRun then
                state.activeRun.expenses = state.activeRun.expenses + cost
            end
            TouchActivity()
            ns.Emit("SESSION_UPDATED", Session:GetMetrics())
        end
    elseif delta > 0 then
        state.rawCoinGained = state.rawCoinGained + delta
        local z = EnsureZone(state.currentZone)
        z.netCopper = z.netCopper + delta
        if state.activeRun then
            state.activeRun.rawCoin = state.activeRun.rawCoin + delta
        end
        TouchActivity()
        ns.Emit("SESSION_UPDATED", Session:GetMetrics())
    end
end

local function OnTickerUpdate(_, elapsed)
    elapsed = math_min(elapsed or 0, 1.0)
    tickAccum = tickAccum + elapsed
    if tickAccum < 1.0 then
        return
    end
    tickAccum = tickAccum - 1.0
    if tickAccum >= 1.0 then
        tickAccum = 0
    end

    if not state.isPaused then
        state.activeSeconds = state.activeSeconds + 1
        local z = EnsureZone(state.currentZone)
        z.seconds = z.seconds + 1
        if state.activeRun then
            state.activeRun.seconds = state.activeRun.seconds + 1
        end

        if state.inCombat then
            state.combatSeconds = state.combatSeconds + 1
        elseif ns.GetSetting and ns.GetSetting("afkAutoPause") then
            if (ns.Clock() - state.lastActivityClock) > AFK_TIMEOUT_SEC then
                state.isPaused = true
                state.pauseReason = "AFK"
            end
        end
    end

    ns.Emit("SESSION_UPDATED", Session:GetMetrics())
end

local function FormatMoneyPlain(copper)
    copper = tonumber(copper) or 0
    local neg = copper < 0
    if neg then copper = -copper end
    copper = math_floor(copper + 0.5)
    local g = math_floor(copper / 10000)
    local s = math_floor((copper % 10000) / 100)
    local c = copper % 100
    local out
    if g > 0 then
        out = string.format("%dg %ds %dc", g, s, c)
    elseif s > 0 then
        out = string.format("%ds %dc", s, c)
    else
        out = string.format("%dc", c)
    end
    return neg and ("-" .. out) or out
end

function Session:Init()
    if initialized then return end
    initialized = true

    ResetStateFields()

    if not tickerFrame then
        tickerFrame = CreateFrame("Frame")
        tickerFrame:SetScript("OnUpdate", OnTickerUpdate)
    end

    ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        SyncBaselines()
        ns.Emit("SESSION_UPDATED", Session:GetMetrics())
    end)

    ns.RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
        local zone = GetZoneNameSafe()
        state.currentZone = zone
        EnsureZone(zone)
        SyncBaselines()
        ns.Emit("SESSION_UPDATED", Session:GetMetrics())
    end)

    ns.RegisterEvent("PLAYER_XP_UPDATE", function()
        ProcessXPGain()
        ns.Emit("SESSION_UPDATED", Session:GetMetrics())
    end)

    ns.RegisterEvent("PLAYER_LEVEL_UP", function(_, rawLevel)
        local newLevel = ns.PlainNumber(rawLevel) or ns.UnitLevelSafe("player")
        ProcessXPGain()
        TouchActivity()

        if ns.Sound then
            ns.Sound:Play("LEVEL_UP")
        end

        ns.Emit("CALLOUT", {
            kind = "LEVEL UP",
            title = "DING! LEVEL UP!",
            subtitle = newLevel
                and string.format("Reached Level %d in %s", newLevel, state.currentZone)
                or string.format("Level Up in %s!", state.currentZone),
            color = ns.COLORS.GOLD,
            icon = ns.MEDIA.EMBLEM,
            duration = 3.2,
        })

        ns.Emit("SESSION_UPDATED", Session:GetMetrics())
    end)

    ns.RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN", function(_, rawMsg)
        local msg = ns.PlainString(rawMsg)
        if not msg then return end

        local xpStr = string.match(msg, "gain (%d+)")
            or string.match(msg, "erhaltet (%d+)")
            or string.match(msg, "(%d+) experience")
            or string.match(msg, "(%d+) Erfahrung")
            or string.match(msg, "(%d+)")
        local xp = tonumber(xpStr)
        if xp and xp > 0 then
            state.mobXpSum = state.mobXpSum + xp
            state.mobXpCount = state.mobXpCount + 1
        end

        RecordKill()
    end)

    ns.RegisterEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH", function(_, rawMsg)
        local msg = ns.PlainString(rawMsg)
        if not msg then return end
        RecordKill()
    end)

    ns.RegisterEvent("PARTY_KILL", function()
        RecordKill()
    end)

    ns.RegisterEvent("CHAT_MSG_LOOT", function(_, rawMsg)
        local msg = ns.PlainString(rawMsg)
        if not msg then return end
        ParseLootMessage(msg)
    end)

    ns.RegisterEvent("MERCHANT_SHOW", function()
        state.atMerchant = true
        state.lastMoney = ns.GetMoneySafe()
        state.moneyInitialized = true
    end)

    ns.RegisterEvent("MERCHANT_CLOSED", function()
        state.atMerchant = false
        state.lastMoney = ns.GetMoneySafe()
        state.moneyInitialized = true
    end)

    ns.RegisterEvent("PLAYER_MONEY", function()
        HandleMoneyChanged()
    end)

    ns.RegisterEvent("CHAT_MSG_COMBAT_FACTION_CHANGE", function(_, rawMsg)
        local msg = ns.PlainString(rawMsg)
        if not msg then return end
        ParseFactionMessage(msg)
    end)

    ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
        state.inCombat = true
        TouchActivity()
    end)

    ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
        state.inCombat = false
        TouchActivity()
    end)

    ns.RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, rawUnit)
        local unit = ns.PlainString(rawUnit)
        if unit == "player" then
            TouchActivity()
        end
    end)
end

function Session:GetMetrics()
    local active = state.activeSeconds
    local hours = (active > 0) and (active / 3600) or 0

    local curLevel = ns.UnitLevelSafe("player") or state.startLevel or 1
    local maxLevel = GetMaxPlayerLevelSafe()
    local xpDisabled = (type(IsXPUserDisabled) == "function") and ns.PlainBool(IsXPUserDisabled())
    local curXP, maxXP = ReadPlayerXPSafe()
    curXP = curXP or state.lastXP or 0
    maxXP = (maxXP and maxXP > 0) and maxXP or state.lastMaxXP or 1

    local isMaxLevel = (curLevel >= maxLevel) or xpDisabled or false
    local xpPerHour = (hours > 0) and (state.xpGained / hours) or 0

    local xpRemaining = math_max(0, maxXP - curXP)
    local etaToDing = nil
    if not isMaxLevel and xpPerHour > 0 and xpRemaining > 0 then
        etaToDing = (xpRemaining / xpPerHour) * 3600
    end

    local avgMobXp = (state.mobXpCount > 0) and (state.mobXpSum / state.mobXpCount) or 0
    local mobsToDing = nil
    if not isMaxLevel and avgMobXp > 0 and xpRemaining > 0 then
        mobsToDing = math_ceil(xpRemaining / avgMobXp)
    end

    local repPerHour = (hours > 0) and (state.repGained / hours) or 0
    local repFaction = state.repFaction
    if not repFaction then
        local wf = ns.GetWatchedFactionSafe()
        if wf and wf.name then
            repFaction = wf.name
        end
    end

    -- Never double-count looted items that were later sold at a vendor
    local netProfitCopper = state.rawCoinGained + math_max(state.vendorSalesGained, state.lootVendorValue) - state.expensesCopper
    local goldPerHour = (hours > 0) and (netProfitCopper / hours) or 0
    local killsPerHour = (hours > 0) and (state.mobKills / hours) or 0
    local combatPct = (active > 0) and ns.Clamp((state.combatSeconds / active) * 100, 0, 100) or 0
    local matsPerHour = (hours > 0) and (state.matsCount / hours) or 0
    local matsGoldPerHour = (hours > 0) and (state.matsVendorCopper / hours) or 0

    return {
        activeSeconds = active,
        isPaused = state.isPaused,
        pauseReason = state.pauseReason,
        xpGained = state.xpGained,
        xpPerHour = xpPerHour,
        etaToDing = etaToDing,
        mobsToDing = mobsToDing,
        avgMobXp = avgMobXp,
        isMaxLevel = isMaxLevel,
        xpCur = curXP,
        xpMax = maxXP,
        repGained = state.repGained,
        repPerHour = repPerHour,
        repFaction = repFaction,
        netProfitCopper = netProfitCopper,
        goldPerHour = goldPerHour,
        rawCoinGained = state.rawCoinGained,
        vendorSalesGained = state.vendorSalesGained,
        lootVendorValue = state.lootVendorValue,
        expensesCopper = state.expensesCopper,
        matsCount = state.matsCount,
        matsPerHour = matsPerHour,
        matsVendorCopper = state.matsVendorCopper,
        matsGoldPerHour = matsGoldPerHour,
        kills = state.mobKills,
        killsPerHour = killsPerHour,
        combatPct = combatPct,
        currentZone = state.currentZone,
    }
end

function Session:TogglePause()
    if state.isPaused then
        state.isPaused = false
        state.pauseReason = nil
        state.lastActivityClock = ns.Clock()
    else
        state.isPaused = true
        state.pauseReason = "MANUAL"
    end
    ns.Emit("SESSION_UPDATED", self:GetMetrics())
    return state.isPaused
end

function Session:Reset(archiveCurrent)
    if archiveCurrent and state.activeSeconds >= 10 and ns.db then
        if type(ns.db.sessionHistory) ~= "table" then
            ns.db.sessionHistory = {}
        end
        local m = self:GetMetrics()
        local summary = {
            startedAt = state.startedAt,
            endedAt = ns.Now(),
            duration = state.activeSeconds,
            zone = state.currentZone,
            xpGained = state.xpGained,
            xpPerHour = math_floor(m.xpPerHour + 0.5),
            netProfitCopper = math_floor(m.netProfitCopper + 0.5),
            goldPerHour = math_floor(m.goldPerHour + 0.5),
            kills = state.mobKills,
            killsPerHour = math_floor(m.killsPerHour + 0.5),
            repGained = state.repGained,
            repFaction = m.repFaction,
        }
        table.insert(ns.db.sessionHistory, 1, summary)
        while #ns.db.sessionHistory > MAX_HISTORY do
            table.remove(ns.db.sessionHistory)
        end
        ns.Emit("DB_UPDATED")
    end

    ResetStateFields()
    ns.Emit("SESSION_UPDATED", self:GetMetrics())
end

function Session:GetLootList(sortBy)
    local list = {}
    for _, entry in pairs(state.lootLedger) do
        list[#list + 1] = entry
    end

    local mode = string.upper(tostring(sortBy or "VALUE"))
    table.sort(list, function(a, b)
        if mode == "TIME" then
            if a.lastSeen ~= b.lastSeen then
                return (a.lastSeen or 0) > (b.lastSeen or 0)
            end
            return (a.totalPrice or 0) > (b.totalPrice or 0)
        elseif mode == "QUALITY" then
            if (a.quality or 0) ~= (b.quality or 0) then
                return (a.quality or 0) > (b.quality or 0)
            end
            return (a.totalPrice or 0) > (b.totalPrice or 0)
        else
            if (a.totalPrice or 0) ~= (b.totalPrice or 0) then
                return (a.totalPrice or 0) > (b.totalPrice or 0)
            end
            return (a.lastSeen or 0) > (b.lastSeen or 0)
        end
    end)

    return list
end

function Session:GetZoneList()
    local list = {}
    for _, z in pairs(state.zones) do
        list[#list + 1] = z
    end
    table.sort(list, function(a, b)
        if (a.seconds or 0) ~= (b.seconds or 0) then
            return (a.seconds or 0) > (b.seconds or 0)
        end
        return ((a.netCopper or 0) + (a.lootValue or 0)) > ((b.netCopper or 0) + (b.lootValue or 0))
    end)
    return list
end

function Session:GetHistory()
    if ns.db and type(ns.db.sessionHistory) == "table" then
        return ns.db.sessionHistory
    end
    return {}
end

function Session:GetDungeonRuns()
    local out = {}
    if state.activeRun then
        local r = state.activeRun
        local net = (r.rawCoin or 0) + (r.lootValue or 0) - (r.expenses or 0)
        local hrs = (r.seconds and r.seconds > 0) and (r.seconds / 3600) or 0
        out[#out + 1] = {
            dungeon = r.dungeon,
            duration = r.seconds or 0,
            kills = r.kills or 0,
            xp = r.xp or 0,
            netProfitCopper = net,
            goldPerHour = hrs > 0 and math_floor(net / hrs + 0.5) or 0,
            isActive = true,
        }
    end
    if ns.db and type(ns.db.dungeonRuns) == "table" then
        for i = 1, #ns.db.dungeonRuns do
            out[#out + 1] = ns.db.dungeonRuns[i]
        end
    end
    return out
end

function Session:ReportToChat(channel)
    if type(SendChatMessage) ~= "function" then return false end

    local ch = string.upper(tostring(channel or "SAY"))
    if ch == "PARTY" then
        local inParty = (type(IsInGroup) == "function" and IsInGroup()) or (GetNumPartyMembers and GetNumPartyMembers() > 0)
        if not inParty then
            ns.Print("You are not in a party.")
            return false
        end
    elseif ch == "GUILD" then
        local inGuild = type(IsInGuild) == "function" and IsInGuild()
        if not inGuild then
            ns.Print("You are not in a guild.")
            return false
        end
    elseif ch ~= "SAY" and ch ~= "RAID" and ch ~= "INSTANCE_CHAT" then
        ch = "SAY"
    end

    local m = self:GetMetrics()
    local text = string.format(
        "[GoHam!] %s | %s | Kills: %d (%d/h) | XP: %s (%s/h) | Profit: %s (%s/h)",
        ns.FormatDuration(m.activeSeconds),
        m.currentZone or "Azeroth",
        m.kills,
        math_floor(m.killsPerHour + 0.5),
        ns.FormatNumber(m.xpGained),
        ns.FormatNumber(math_floor(m.xpPerHour + 0.5)),
        FormatMoneyPlain(m.netProfitCopper),
        FormatMoneyPlain(m.goldPerHour)
    )

    local ok = pcall(SendChatMessage, text, ch)
    return ok
end

function Session:RecordExpense(copper, _reason)
    copper = ns.PlainNumber(copper) or tonumber(copper) or 0
    if copper <= 0 then return end
    copper = math_floor(copper + 0.5)

    state.expensesCopper = state.expensesCopper + copper
    local z = EnsureZone(state.currentZone)
    z.netCopper = z.netCopper - copper
    if state.activeRun then
        state.activeRun.expenses = state.activeRun.expenses + copper
    end

    expectedMerchantDelta = expectedMerchantDelta - copper
    expectedMerchantClock = ns.Clock()

    ns.Emit("SESSION_UPDATED", self:GetMetrics())
end

function Session:RecordVendorSale(copper)
    copper = ns.PlainNumber(copper) or tonumber(copper) or 0
    if copper <= 0 then return end
    copper = math_floor(copper + 0.5)

    state.vendorSalesGained = state.vendorSalesGained + copper
    local z = EnsureZone(state.currentZone)
    z.netCopper = z.netCopper + copper

    expectedMerchantDelta = expectedMerchantDelta + copper
    expectedMerchantClock = ns.Clock()

    TouchActivity()
    ns.Emit("SESSION_UPDATED", self:GetMetrics())
end

function Session:GetItemSessionCount(itemID)
    itemID = ns.PlainNumber(itemID) or tonumber(itemID)
    if itemID and state.lootLedger[itemID] then
        return state.lootLedger[itemID].count or 0
    end
    return 0
end
