-- =========================================================================
-- Systems/Integrations.lua
-- Optional Zero-Dependency Bridges for ForeverLevelingBiS, ForeverFriends,
-- and ChronicleWeaver (100% pcall & secret-value safe)
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Integrations = {}
ns.Integrations = Integrations

local pcall = pcall
local type = type
local tonumber = tonumber
local string_find = string.find
local string_lower = string.lower
local string_format = string.format

local flbSubscribed = false
local initialized = false
local alertedSUFlags = {}
local fallbackUnreadWhispers = 0

-- =========================================================================
-- 1. ForeverLevelingBiS_API (v5) Bridge
-- =========================================================================
local FLB_SPEC_TO_PROFILE = {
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

function Integrations:HasFLB()
    return type(_G.ForeverLevelingBiS_API) == "table"
end

function Integrations:GetFLBProfileAndWeights()
    local api = _G.ForeverLevelingBiS_API
    if type(api) ~= "table" then return nil end
    if type(api.GetSpec) ~= "function" or type(api.GetWeights) ~= "function" then
        return nil
    end

    local okS, specKey, setupName, classFile = pcall(api.GetSpec)
    specKey = okS and ns.PlainString(specKey)
    setupName = okS and ns.PlainString(setupName)
    classFile = okS and ns.PlainString(classFile)
    if not specKey then return nil end

    local okW, rawW, info = pcall(api.GetWeights)
    rawW = okW and ns.Plain(rawW)
    info = okW and ns.Plain(info)
    if type(rawW) ~= "table" then return nil end

    -- Check Hit Cap & Defense Cap status from FLB
    local hitNeeded = true
    if type(api.GetHit) == "function" then
        local okH, hitTable = pcall(api.GetHit)
        hitTable = okH and ns.Plain(hitTable)
        if type(hitTable) == "table" and #hitTable > 0 then
            hitNeeded = false
            for i = 1, #hitTable do
                local h = hitTable[i]
                if type(h) == "table" and (tonumber(h.missing) or 0) > 0 then
                    hitNeeded = true
                    break
                end
            end
        end
    end

    local defNeeded = false
    if type(api.GetDefense) == "function" then
        local okD, defTbl = pcall(api.GetDefense)
        defTbl = okD and ns.Plain(defTbl)
        if type(defTbl) == "table" and (tonumber(defTbl.defense) or 0) < (tonumber(defTbl.cap) or 0) then
            defNeeded = true
        end
    end

    local sp = tonumber(rawW.splpwr) or 0
    local sd = tonumber(rawW.spldmg) or 0
    local sh = tonumber(rawW.splheal) or 0
    local ap = tonumber(rawW.atkpwr) or 0
    local rap = tonumber(rawW.rgdatkpwr) or 0
    local hitW = hitNeeded and (tonumber(rawW.hitPct) or 0) or (tonumber(rawW.hitPctOver) or 0)
    local defW = tonumber(rawW.defrtng) or 0
    if defNeeded and defW > 0 then
        defW = defW * 1.4
    end

    local weights = {
        strength     = tonumber(rawW.str) or 0,
        agility      = tonumber(rawW.agi) or 0,
        stamina      = tonumber(rawW.sta) or 0,
        intellect    = tonumber(rawW.int) or 0,
        spirit       = tonumber(rawW.spi) or 0,
        attackPower  = ap,
        rangedAP     = rap > 0 and rap or ap,
        spellPower   = math.max(sp, sd),
        healingPower = sh > 0 and sh or sp,
        arcanePower  = tonumber(rawW.arcsplpwr) or math.max(sp, sd),
        firePower    = tonumber(rawW.firsplpwr) or math.max(sp, sd),
        frostPower   = tonumber(rawW.frosplpwr) or math.max(sp, sd),
        naturePower  = tonumber(rawW.natsplpwr) or math.max(sp, sd),
        shadowPower  = tonumber(rawW.shasplpwr) or math.max(sp, sd),
        defense      = defW,
        armor        = (tonumber(rawW.armor) or 0) + (tonumber(rawW.armorbonus) or 0),
        mp5          = tonumber(rawW.manargn) or 0,
        hp5          = tonumber(rawW.healthrgn) or 0,
        crit         = tonumber(rawW.critPct) or 0,
        hit          = hitW,
        haste        = 16.0,
    }

    local profileKey = FLB_SPEC_TO_PROFILE[specKey]
    if not profileKey then
        if weights.healingPower > weights.spellPower and weights.healingPower > weights.attackPower then
            profileKey = "HEALER"
        elseif weights.defense > 1.5 or weights.stamina > (weights.strength + 1.0) then
            profileKey = "TANK"
        elseif weights.rangedAP > weights.attackPower and classFile == "HUNTER" then
            profileKey = "RANGED"
        elseif weights.agility > weights.strength and weights.agility > weights.spellPower then
            profileKey = "MELEE_AGI"
        elseif weights.strength > weights.spellPower then
            profileKey = "MELEE_STR"
        else
            profileKey = "CASTER"
        end
    end

    local src = (type(info) == "table" and ns.PlainString(info.source)) or specKey
    return {
        profileKey = profileKey,
        spec = specKey,
        setup = setupName,
        sourceLabel = "FLB: " .. tostring(src),
        weights = weights,
    }
end

function Integrations:IsFLBUpgrade(linkOrId)
    local api = _G.ForeverLevelingBiS_API
    if type(api) ~= "table" or not linkOrId then return false, nil end

    if type(api.IsUpgrade) == "function" then
        local ok, upg = pcall(api.IsUpgrade, linkOrId)
        if ok and ns.PlainBool(upg) == true then
            local gain = nil
            if type(api.GetGain) == "function" then
                local okG, g = pcall(api.GetGain, linkOrId, nil, { carried = true })
                if okG then gain = ns.PlainNumber(g) end
            end
            return true, gain
        end
    end

    if type(api.GetGain) == "function" then
        local okG, g = pcall(api.GetGain, linkOrId, nil, { carried = true })
        g = okG and ns.PlainNumber(g)
        if g and g > (tonumber(api.UPGRADE_GAIN) or 0) then
            return true, g
        end
    end

    return false, nil
end

function Integrations:SubscribeFLB(callback)
    if flbSubscribed or type(callback) ~= "function" then return end
    local api = _G.ForeverLevelingBiS_API
    if type(api) == "table" and type(api.OnChanged) == "function" then
        flbSubscribed = true
        pcall(api.OnChanged, callback)
    end
end

-- =========================================================================
-- 2. ForeverFriends Bridge (Tooltip Dedup + Squad Item Counts)
-- =========================================================================
function Integrations:HasForeverFriends()
    return type(_G.ForeverFriendsDB) == "table"
end

function Integrations:ShouldSuppressAltTooltip()
    if ns.GetSetting and ns.GetSetting("dedupForeverFriendsTooltip") == false then
        return false
    end
    if ns.Suite and type(ns.Suite.IsFeatureOwnedByOther) == "function"
        and ns.Suite:IsFeatureOwnedByOther("tooltip.altInventory", "GoHam") then
        return true
    end
    local ffdb = _G.ForeverFriendsDB
    if type(ffdb) ~= "table" or type(ffdb.inventory) ~= "table" then
        return false
    end
    return (ffdb.inventory.enabled ~= false)
        and (ffdb.inventory.showTooltip ~= false)
        and (ffdb.inventory.tooltipShowOwnChars ~= false)
end

local function ReadSquadItemCount(tbl, itemID, strID)
    if type(tbl) ~= "table" then return 0 end
    local v = tbl[itemID]
    if v == nil then v = tbl[strID] end
    if type(v) == "table" then
        v = v.count or v.total or v.qty
    end
    return tonumber(v) or 0
end

function Integrations:GetSquadItemCount(itemID)
    itemID = ns.PlainNumber(itemID)
    if not itemID or itemID <= 0 then return 0, 0 end

    if ns.Suite and type(ns.Suite.Query) == "function" then
        local qTotal, qOwners = ns.Suite:Query("ForeverFriends", "GetSquadItemCount", itemID)
        local nTotal = ns.PlainNumber(qTotal)
        if nTotal ~= nil then
            return nTotal, ns.PlainNumber(qOwners) or 0
        end
        qTotal = ns.Plain(qTotal)
        if type(qTotal) == "table" then
            return ns.PlainNumber(qTotal.total or qTotal.count) or 0, ns.PlainNumber(qTotal.owners) or 0
        end
    end

    local ffdb = _G.ForeverFriendsDB
    local squadChars = type(ffdb) == "table" and ffdb.squadCharacters
    if type(squadChars) ~= "table" then
        return 0, 0
    end

    local _, curName = ns.GetPlayerRealmChar()
    local lowCur = string_lower(curName or "")
    local lowFullSelf = lowCur
    if type(UnitName) == "function" then
        local okP, pFirst, pSecond = pcall(UnitName, "player")
        if okP then
            local f = ns.PlainString(pFirst)
            local s = ns.PlainString(pSecond)
            if f and f ~= "" and s and s ~= "" then
                lowFullSelf = string_lower(f .. " " .. s)
            end
        end
    end

    local total = 0
    local owners = 0
    local strID = tostring(itemID)

    for charKey, rec in pairs(squadChars) do
        if type(rec) == "table" and not rec.isSelf then
            local recName = ns.PlainString(rec.name) or tostring(charKey)
            local short = string.match(recName, "^([^%-]+)") or recName
            local lowShort = string_lower(short)
            if lowShort ~= lowCur and lowShort ~= lowFullSelf then
                local b1 = ReadSquadItemCount(rec.bags, itemID, strID)
                local b2 = ReadSquadItemCount(rec.bank, itemID, strID)
                local sub = b1 + b2
                if sub == 0 and type(rec.items) == "table" then
                    sub = ReadSquadItemCount(rec.items, itemID, strID)
                end
                if sub > 0 then
                    total = total + sub
                    owners = owners + 1
                end
            end
        end
    end

    return total, owners
end

function Integrations:IsOnSquadWishlist(itemID)
    itemID = ns.PlainNumber(tonumber(itemID))
    if not itemID or itemID <= 0 then return false end

    if ns.Suite and type(ns.Suite.Query) == "function" then
        local res = ns.Suite:Query("ForeverFriends", "IsWishlistItem", itemID)
        if res ~= nil then
            res = ns.Plain(res)
            if type(res) == "table" then
                return (res.onWishlist == true) or (res.isWishlist == true) or (res.needed == true) or (res.itemID ~= nil)
            end
            return res == true
        end
    end

    local ffdb = _G.ForeverFriendsDB
    if type(ffdb) == "table" and type(ffdb.wishlist) == "table" then
        if ffdb.wishlist[itemID] or ffdb.wishlist[tostring(itemID)] then
            return true
        end
    end
    return false
end

function Integrations:GetSquadLockoutSummary()
    if not (ns.Suite and type(ns.Suite.Query) == "function") then
        return nil
    end
    local res = ns.Suite:Query("ForeverFriends", "GetSummary")
    res = ns.Plain(res)
    if type(res) ~= "table" then
        return nil
    end
    return {
        onlineCount = ns.PlainNumber(res.onlineCount or res.online) or 0,
        lockoutCount = ns.PlainNumber(res.lockoutCount or res.lockouts) or 0,
        wishlistCount = ns.PlainNumber(res.wishlistCount or res.wishlist) or 0,
    }
end

-- =========================================================================
-- 3. ChronicleWeaver Bridge (Library Books & Lore Item Protection)
-- =========================================================================
function Integrations:HasChronicleWeaver()
    return type(_G.ChronicleWeaverDB) == "table"
end

function Integrations:CheckLibraryBook(itemID, tooltipLines)
    itemID = ns.PlainNumber(itemID)

    local isCompleted = false
    local isLibraryBook = false
    local deliveryText = nil

    if itemID and ns.Suite and type(ns.Suite.Query) == "function" then
        local info = ns.Suite:Query("ChronicleWeaver", "GetLibraryBookInfo", itemID)
        info = ns.Plain(info)
        if type(info) == "table" and info.isLibraryBook ~= nil then
            if info.isLibraryBook == true then
                return true, (info.isCompleted == true), ns.PlainString(info.deliveryText)
            elseif type(tooltipLines) ~= "table" or #tooltipLines == 0 then
                return false, (info.isCompleted == true), ns.PlainString(info.deliveryText)
            end
            deliveryText = ns.PlainString(info.deliveryText)
        end
    end

    local cwdb = _G.ChronicleWeaverDB
    if type(cwdb) == "table" then
        if itemID and type(cwdb.completedLibraryBooks) == "table" and cwdb.completedLibraryBooks[itemID] then
            isLibraryBook = true
            isCompleted = true
        end
        if itemID and type(cwdb.items) == "table" then
            local rec = cwdb.items["item:" .. tostring(itemID)] or cwdb.items[itemID]
            if type(rec) == "table" and rec.isLibraryBook then
                isLibraryBook = true
                if rec.isCompleted == true then
                    isCompleted = true
                end
                if not deliveryText then
                    deliveryText = ns.PlainString(rec.deliveryText)
                end
            end
        end
    end

    if not isLibraryBook and type(tooltipLines) == "table" then
        for i = 1, #tooltipLines do
            local line = tooltipLines[i]
            if type(line) == "string" and line ~= "" then
                local low = string_lower(line)
                if string_find(low, "library's collection", 1, true)
                    or string_find(low, "fine addition to any library", 1, true)
                    or string_find(low, "bibliothek", 1, true) then
                    isLibraryBook = true
                    break
                end
            end
        end
    end

    return isLibraryBook, isCompleted, deliveryText
end

-- =========================================================================
-- 4. ForeverDungeonJournal Bridge (Dungeon Quests & Run Prep)
-- =========================================================================
function Integrations:HasFDJ()
    local fdj = _G.ForeverDungeonJournal_NS
    return type(fdj) == "table" and type(fdj.DB) == "table"
end

local function SafeIsOnQuest(questID)
    if not questID then return false end
    if C_QuestLog and type(C_QuestLog.IsOnQuest) == "function" then
        local ok, onQ = pcall(C_QuestLog.IsOnQuest, questID)
        if ok and ns.PlainBool(onQ) == true then return true end
    end
    if C_QuestLog and type(C_QuestLog.GetLogIndexForQuestID) == "function" then
        local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, questID)
        idx = ok and ns.PlainNumber(idx)
        if idx and idx > 0 then return true end
    end
    return false
end

local function SafeIsQuestDone(questID)
    if not questID then return false end
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if type(fn) ~= "function" then return false end
    local ok, done = pcall(fn, questID)
    return ok and (ns.PlainBool(done) == true)
end

function Integrations:GetCurrentDungeonInfo()
    local fdj = _G.ForeverDungeonJournal_NS
    if type(fdj) ~= "table" or type(fdj.DB) ~= "table" then return nil end

    local inInst, instType = false, "none"
    if type(IsInInstance) == "function" then
        local ok, i1, i2 = pcall(IsInInstance)
        if ok then
            inInst = (ns.PlainBool(i1) == true)
            instType = ns.PlainString(i2) or "none"
        end
    end
    if not inInst or (instType ~= "party" and instType ~= "raid") then
        return nil
    end

    local instName = nil
    if type(GetInstanceInfo) == "function" then
        local ok, n = pcall(GetInstanceInfo)
        instName = ok and ns.PlainString(n)
    end
    if (not instName or instName == "") and type(GetRealZoneText) == "function" then
        local ok, n = pcall(GetRealZoneText)
        instName = ok and ns.PlainString(n)
    end
    if not instName or instName == "" then return nil end

    local matchedKey, matchedEntry = nil, nil
    if type(fdj.DB[instName]) == "table" then
        matchedKey = instName
        matchedEntry = fdj.DB[instName]
    else
        local lowInst = string_lower(instName)
        for k, v in pairs(fdj.DB) do
            if type(k) == "string" and type(v) == "table" then
                local lowK = string_lower(k)
                if lowK == lowInst or string_find(lowInst, lowK, 1, true) or string_find(lowK, lowInst, 1, true) then
                    matchedKey = k
                    matchedEntry = v
                    break
                end
            end
        end
    end

    if not matchedEntry then return nil end

    local playerFaction = "Both"
    if type(UnitFactionGroup) == "function" then
        local ok, f = pcall(UnitFactionGroup, "player")
        f = ok and ns.PlainString(f)
        if f and f ~= "" then playerFaction = f end
    end

    local quests = {}
    local activeCount, doneCount, missingCount = 0, 0, 0
    if type(matchedEntry.quests) == "table" then
        for i = 1, #matchedEntry.quests do
            local q = matchedEntry.quests[i]
            if type(q) == "table" then
                local qFac = q.faction or "Both"
                if qFac == "Both" or qFac == playerFaction then
                    local qid = tonumber(q.id)
                    local st = "MISSING"
                    if qid and SafeIsQuestDone(qid) then
                        st = "DONE"
                        doneCount = doneCount + 1
                    elseif qid and SafeIsOnQuest(qid) then
                        st = "ACTIVE"
                        activeCount = activeCount + 1
                    else
                        missingCount = missingCount + 1
                    end
                    quests[#quests + 1] = {
                        id = qid,
                        name = q.name or ("Quest #" .. tostring(qid or "?")),
                        level = q.level,
                        status = st,
                        pickup = q.pickup or "",
                        turnin = q.turnin or "",
                    }
                end
            end
        end
    end

    return {
        name = matchedKey,
        level = matchedEntry.level or "",
        location = matchedEntry.location or "",
        icon = matchedEntry.icon or "Interface\\Icons\\INV_Misc_Book_09",
        quests = quests,
        activeCount = activeCount,
        doneCount = doneCount,
        missingCount = missingCount,
    }
end

-- =========================================================================
-- 5. TheSummonersUnion Bridge (Party & Target Warlock Safety Flags)
-- =========================================================================
function Integrations:HasSummonersUnion()
    return type(_G.SummonersUnionDB) == "table"
end

local function LookupSUEntry(tbl, key)
    if type(tbl) ~= "table" or not key then return nil end
    local rec = tbl[key]
    if type(rec) == "table" then
        return rec
    end
    local low = string_lower(key)
    for k, v in pairs(tbl) do
        if type(k) == "string" and type(v) == "table" then
            if string_lower(k) == low then
                return v
            end
            local shortK = string.match(string_lower(k), "^([^%-@]+)")
            if shortK and shortK == low then
                return v
            end
        end
    end
    return nil
end

function Integrations:CheckUnitSummonersFlag(unit)
    local sudb = _G.SummonersUnionDB
    if type(sudb) ~= "table" then return nil end
    if type(UnitExists) ~= "function" or not UnitExists(unit) then return nil end
    if type(UnitIsPlayer) == "function" and not UnitIsPlayer(unit) then return nil end

    local okN, name, realm = pcall(UnitName, unit)
    if not okN then return nil end
    name = ns.PlainString(name)
    realm = ns.PlainString(realm)
    if not name or name == "" then return nil end

    local fullKey = (realm and realm ~= "") and (name .. "-" .. realm) or name
    local retracted = type(sudb.retracted) == "table" and sudb.retracted or {}

    local pRec = LookupSUEntry(sudb.players, fullKey) or LookupSUEntry(sudb.players, name)
    if not pRec and type(sudb.community) == "table" then
        pRec = LookupSUEntry(sudb.community.players, fullKey) or LookupSUEntry(sudb.community.players, name)
    end
    if pRec and not retracted[string_lower(fullKey)] and not retracted[string_lower(name)] then
        return {
            flagged = true,
            isGuild = false,
            name = pRec.name or name,
            reason = pRec.reason or "summon-kicked",
            times = tonumber(pRec.times) or 1,
        }
    end

    if type(GetGuildInfo) == "function" then
        local okG, guildName = pcall(GetGuildInfo, unit)
        guildName = okG and ns.PlainString(guildName)
        if guildName and guildName ~= "" then
            local gRec = LookupSUEntry(sudb.guilds, guildName)
            if not gRec and type(sudb.community) == "table" then
                gRec = LookupSUEntry(sudb.community.guilds, guildName)
            end
            if gRec then
                return {
                    flagged = true,
                    isGuild = true,
                    name = name,
                    guild = gRec.guild or guildName,
                    reason = gRec.reason or "guild flagged",
                    times = tonumber(gRec.times) or 1,
                }
            end
        end
    end

    return nil
end

function Integrations:ScanGroupSummonersFlags()
    local flagged = {}
    if type(_G.SummonersUnionDB) ~= "table" then return flagged end

    local inRaid = type(IsInRaid) == "function" and IsInRaid()
    if inRaid then
        for i = 1, 40 do
            local hit = self:CheckUnitSummonersFlag("raid" .. i)
            if hit then flagged[#flagged + 1] = hit end
        end
    elseif type(IsInGroup) == "function" and IsInGroup() then
        for i = 1, 4 do
            local hit = self:CheckUnitSummonersFlag("party" .. i)
            if hit then flagged[#flagged + 1] = hit end
        end
    end
    return flagged
end

-- =========================================================================
-- 6. ZygorGuidesViewerForever Bridge (Active Step & Upcoming Item Guard)
-- =========================================================================
function Integrations:HasZygor()
    return type(_G.ZGV) == "table"
end

function Integrations:GetZygorActiveStep()
    local zgv = _G.ZGV
    if type(zgv) ~= "table" then return nil end

    local guide = zgv.CurrentGuide
    local step = zgv.CurrentStep
    if type(guide) ~= "table" or type(step) ~= "table" then return nil end

    local title = ns.PlainString(guide.title_short) or ns.PlainString(guide.title) or ns.PlainString(zgv.CurrentGuideName)
    local stepNum = ns.PlainNumber(step.num) or ns.PlainNumber(zgv.CurrentStepNum) or 1
    local totalSteps = (type(guide.steps) == "table" and #guide.steps) or stepNum

    local goalText = nil
    if type(step.goals) == "table" then
        for i = 1, #step.goals do
            local g = step.goals[i]
            if type(g) == "table" then
                local txt = ns.PlainString(g.text) or ns.PlainString(g.target) or ns.PlainString(g.quest) or ns.PlainString(g.item)
                if txt and txt ~= "" then
                    goalText = string.gsub(txt, "|c%x%x%x%x%x%x%x%x", "")
                    goalText = string.gsub(goalText, "|r", "")
                    break
                end
            end
        end
    end

    if not title or title == "" then return nil end
    return {
        guideTitle = title,
        stepNum = stepNum,
        totalSteps = totalSteps,
        goalText = goalText or "Follow guide step",
    }
end

function Integrations:IsNeededByZygor(itemID, itemName)
    if ns.GetSetting and ns.GetSetting("zygorQuestProtect") == false then
        return false, nil
    end
    local zgv = _G.ZGV
    if type(zgv) ~= "table" or type(zgv.CurrentGuide) ~= "table" or type(zgv.CurrentGuide.steps) ~= "table" then
        return false, nil
    end

    local steps = zgv.CurrentGuide.steps
    local curNum = (type(zgv.CurrentStep) == "table" and ns.PlainNumber(zgv.CurrentStep.num))
        or ns.PlainNumber(zgv.CurrentStepNum)
        or 1
    local endNum = math.min(#steps, curNum + 5)
    local lowName = itemName and string_lower(itemName) or nil

    for sIdx = math.max(1, curNum), endNum do
        local st = steps[sIdx]
        if type(st) == "table" and type(st.goals) == "table" then
            for gIdx = 1, #st.goals do
                local g = st.goals[gIdx]
                if type(g) == "table" then
                    local gItem = ns.PlainNumber(g.itemid)
                    if itemID and gItem and gItem == itemID then
                        return true, sIdx
                    end
                    if lowName and lowName ~= "" then
                        local gItemName = ns.PlainString(g.item)
                        local gText = ns.PlainString(g.text)
                        local gTarget = ns.PlainString(g.target)
                        if (gItemName and string_find(string_lower(gItemName), lowName, 1, true))
                            or (gText and string_find(string_lower(gText), lowName, 1, true))
                            or (gTarget and string_find(string_lower(gTarget), lowName, 1, true)) then
                            return true, sIdx
                        end
                    end
                end
            end
        end
    end

    return false, nil
end

function Integrations:IsZygorHandlingQuest(mode)
    if ns.GetSetting and ns.GetSetting("respectExternalAutomation") == false then
        return false
    end
    local zgv = _G.ZGV
    if type(zgv) ~= "table" then
        return false
    end
    local ok, rawVal = pcall(function()
        local db = zgv.db
        if type(db) ~= "table" then return nil end
        local prof = db.profile
        if type(prof) ~= "table" then return nil end
        if mode == "accept" then
            return prof.autoaccept
        elseif mode == "turnin" then
            return prof.autoturnin
        end
        return nil
    end)
    if not ok then
        return false
    end
    return ns.PlainBool(rawVal) == true
end

-- =========================================================================
-- 7. WhisperMessenger & Sparkles_Forever Bridge
-- =========================================================================
function Integrations:HasWhisperMessenger()
    return type(_G.WhisperMessengerAPI) == "table" or type(_G.WhisperMessenger_Toggle) == "function"
end

function Integrations:GetUnreadWhisperCount()
    local api = _G.WhisperMessengerAPI
    if type(api) == "table" and type(api.GetUnreadCount) == "function" then
        local ok, count = pcall(api.GetUnreadCount)
        count = ok and ns.PlainNumber(count)
        if count and count >= 0 then
            return count
        end
    end
    return fallbackUnreadWhispers
end

function Integrations:ClearFallbackWhispers()
    fallbackUnreadWhispers = 0
    ns.Emit("DB_UPDATED")
end

function Integrations:OpenWhisperMessenger()
    self:ClearFallbackWhispers()
    if type(_G.WhisperMessenger_Toggle) == "function" then
        pcall(_G.WhisperMessenger_Toggle)
        return true
    end
    local api = _G.WhisperMessengerAPI
    if type(api) == "table" and type(api.ToggleWindow) == "function" then
        pcall(api.ToggleWindow)
        return true
    end
    ns.Print("Unread whispers cleared (check your chat window).")
    return false
end

function Integrations:HasSparkles()
    return type(_G.SparklesDB) == "table"
end

-- =========================================================================
-- Init & Live Event Monitors (#5 SummonersUnion + #7 Whispers)
-- =========================================================================
local function AlertSummonersFlag(hit, sourceTag)
    if not hit then return end
    if ns.GetSetting and ns.GetSetting("summonersUnionAlerts") == false then return end
    local key = string_lower((hit.name or "") .. "|" .. (hit.guild or ""))
    if alertedSUFlags[key] then return end
    alertedSUFlags[key] = true

    local sub = hit.isGuild
        and string_format("%s (Guild <%s> flagged: %s)", hit.name, hit.guild or "?", hit.reason or "flagged")
        or string_format("%s flagged (%s x%d) [%s]", hit.name, hit.reason or "flagged", hit.times or 1, sourceTag)

    ns.Print("|cffff4444Summoners Union Warning:|r " .. sub)
    ns.Emit("CALLOUT", {
        kind = "ALERT",
        title = "SUMMONERS UNION FLAG!",
        subtitle = sub,
        color = ns.COLORS.CRIMSON,
        icon = "Interface\\Icons\\Spell_Shadow_Twilight",
        sound = "PREP_WARN",
        duration = 4.5,
    })
end

local function SetSuiteClaim(featureKey, enabled, priority, label)
    if not ns.Suite then return end
    if enabled then
        local group = type(ns.Suite.claims) == "table" and ns.Suite.claims[featureKey]
        local existing = type(group) == "table" and group["GoHam"]
        if not existing or existing.priority ~= priority or existing.label ~= label then
            if type(ns.Suite.ClaimFeature) == "function" then
                ns.Suite:ClaimFeature(featureKey, "GoHam", priority, label)
            end
        end
    else
        if type(ns.Suite.ReleaseFeature) == "function" then
            ns.Suite:ReleaseFeature(featureKey, "GoHam")
        end
    end
end

function Integrations:SyncSuiteClaims()
    if not ns.Suite then return end
    local function IsOn(key)
        return (ns.GetSetting and ns.GetSetting(key) == true) or false
    end

    SetSuiteClaim("tooltip.altInventory", IsOn("tooltipAltCounts"), 10, "GoHam!")
    SetSuiteClaim("tooltip.vendorPrice", IsOn("tooltipVendorPrice"), 20, "GoHam!")
    SetSuiteClaim("tooltip.loreHints", IsOn("tooltipQuestStatus"), 10, "GoHam!")
    SetSuiteClaim("merchant.autoRepair", IsOn("autoRepair"), 20, "GoHam!")
    SetSuiteClaim("merchant.autoSellGreys", IsOn("autoSellGreys"), 20, "GoHam!")
    SetSuiteClaim("loot.fasterAutoLoot", IsOn("fasterAutoLoot"), 20, "GoHam!")
    SetSuiteClaim("quest.autoAutomation", IsOn("autoAcceptQuests") or IsOn("autoTurnInQuests"), 10, "GoHam!")
    SetSuiteClaim("gossip.autoSkip", IsOn("autoSkipSingleGossip"), 10, "GoHam!")
end

function Integrations:Init()
    if initialized then return end
    initialized = true

    if ns.Suite then
        self:SyncSuiteClaims()
        ns.On("SETTINGS_CHANGED", function()
            Integrations:SyncSuiteClaims()
        end)

        if type(ns.Suite.RegisterAddon) == "function" then
            ns.Suite:RegisterAddon("GoHam", {
                id = "GoHam",
                name = "GoHam! Cockpit",
                shortLabel = "GoHam!",
                colorHex = "ff8811",
                icon = ns.MEDIA.ICON,
                version = (ns.GetAddonVersion and ns.GetAddonVersion()) or "2.0.0",
                order = 10,
                slash = "/goham",
                toggle = function()
                    if ns.Hub and ns.Hub.Toggle then
                        ns.Hub:Toggle()
                    end
                end,
                open = function(tab)
                    if ns.Hub and ns.Hub.ShowTab then
                        ns.Hub:ShowTab(type(tab) == "string" and tab or "SESSION")
                    end
                end,
                isShown = function()
                    return ns.Hub and ns.Hub.IsShown and ns.Hub:IsShown() or false
                end,
                getSummary = function()
                    local m = (ns.Session and type(ns.Session.GetMetrics) == "function") and ns.Session:GetMetrics() or {}
                    local p = (ns.Prep and type(ns.Prep.GetReport) == "function") and ns.Prep:GetReport() or {}
                    local gphText = (ns.FormatMoneyShort and ns.FormatMoneyShort(m.netGoldPerHour or m.goldPerHour or 0)) or "0c"
                    local rateStr
                    if m.isMaxLevel then
                        rateStr = string.format("%s Rep/h | %s/h",
                            ns.FormatNumber and ns.FormatNumber(m.repPerHour or 0) or "0", gphText)
                    else
                        rateStr = string.format("%s XP/h | %s/h",
                            ns.FormatNumber and ns.FormatNumber(m.xpPerHour or 0) or "0", gphText)
                    end
                    return {
                        text = string.format("%s | Prep: %d%%", rateStr, p.score or 100),
                        xpPerHour = m.xpPerHour or 0,
                        goldPerHour = m.goldPerHour or 0,
                        netProfitCopper = m.netProfitCopper or 0,
                        activeSeconds = m.activeSeconds or 0,
                        isPaused = m.isPaused and true or false,
                        prepScore = p.score or 100,
                        prepStatus = p.status or "READY",
                    }
                end,
            })
        end

        if type(ns.Suite.RegisterQuery) == "function" then
            ns.Suite:RegisterQuery("GoHam", "GetSessionSummary", function()
                if ns.Session and type(ns.Session.GetMetrics) == "function" then
                    return ns.Session:GetMetrics()
                end
                return nil
            end)
            ns.Suite:RegisterQuery("GoHam", "GetPrepSummary", function()
                if ns.Prep and type(ns.Prep.GetReport) == "function" then
                    return ns.Prep:GetReport()
                end
                return nil
            end)
            ns.Suite:RegisterQuery("GoHam", "IsItemProtected", function(itemID)
                if ns.Merchant and type(ns.Merchant.IsProtected) == "function" then
                    return ns.Merchant:IsProtected(itemID) == true
                end
                return false
            end)
        end
    end

    ns.RegisterEvent("GROUP_ROSTER_UPDATE", function()
        local list = Integrations:ScanGroupSummonersFlags()
        for i = 1, #list do
            AlertSummonersFlag(list[i], "Party/Raid")
        end
    end)

    ns.RegisterEvent("PLAYER_TARGET_CHANGED", function()
        local hit = Integrations:CheckUnitSummonersFlag("target")
        if hit then
            AlertSummonersFlag(hit, "Target")
        end
    end)

    ns.RegisterEvent("CHAT_MSG_WHISPER", function()
        fallbackUnreadWhispers = fallbackUnreadWhispers + 1
        ns.Emit("DB_UPDATED")
    end)

    ns.RegisterEvent("CHAT_MSG_BN_WHISPER", function()
        fallbackUnreadWhispers = fallbackUnreadWhispers + 1
        ns.Emit("DB_UPDATED")
    end)

    ns.RegisterEvent("CHAT_MSG_WHISPER_INFORM", function()
        if fallbackUnreadWhispers > 0 then
            fallbackUnreadWhispers = 0
            ns.Emit("DB_UPDATED")
        end
    end)
end
