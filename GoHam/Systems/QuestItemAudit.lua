-- =========================================================================
-- Systems/QuestItemAudit.lua
-- Smart Bag Quest Item Auditor: Active, Turn-In, Starts-Quest, Out-Leveled,
-- Completed & Orphaned Leftover detection + Reusable Key safe-list
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local QuestAudit = {}
ns.QuestAudit = QuestAudit

local pcall = pcall
local type = type
local tostring = tostring
local tonumber = tonumber
local math_floor = math.floor
local string_find = string.find
local string_lower = string.lower
local string_format = string.format
local table_sort = table.sort

-- Reusable dungeon/raid keys, mallets & attunement items (never flag as clutter)
local REUSABLE_IDS = {
    [4103]  = true, -- Shackle Key
    [4882]  = true, -- Benedict's Key
    [5089]  = true, -- Console Key
    [5396]  = true, -- Key to Searing Gorge
    [6893]  = true, -- Workshop Key (Gnomeregan)
    [7146]  = true, -- The Scarlet Key
    [9240]  = true, -- Mallet of Zul'Farrak
    [11000] = true, -- Shadowforge Key
    [11122] = true, -- Carrot on a Stick / utility
    [12344] = true, -- Seal of Ascension
    [12382] = true, -- Key to the City (Stratholme)
    [12846] = true, -- Argent Dawn Commission
    [13544] = true, -- Spectral Essence
    [13704] = true, -- Skeleton Key (Scholomance)
    [16309] = true, -- Drakefire Amulet
    [17191] = true, -- Scepter of Celebras
    [18249] = true, -- Crescent Key (Dire Maul)
    [18266] = true, -- Gordok Courtyard Key
    [18268] = true, -- Gordok Inner Door Key
    [19812] = true, -- Master Angler / Utility
    [21986] = true, -- Banner of Provocation
    [22057] = true, -- Brazier of Invocation
}

local REUSABLE_PATTERNS = {
    "key",
    "schlüssel",
    "scepter",
    "szepter",
    "mallet",
    "amulet",
    "amulett",
    "seal of",
    "siegel d",
}

local VERDICT_META = {
    COMPLETED    = { priority = 1, tag = "DONE",     hex = "ff5555", status = "WARN" },
    ORPHANED     = { priority = 2, tag = "LEFTOVER", hex = "ff5555", status = "WARN" },
    OUTLEVELED   = { priority = 3, tag = "GREY Q",   hex = "ff9933", status = "WARN" },
    LORE_BOOK    = { priority = 4, tag = "LORE",     hex = "c88cff", status = "OK" },
    GUIDE_ITEM   = { priority = 4, tag = "GUIDE",    hex = "38bdf8", status = "OK" },
    STARTS_QUEST = { priority = 5, tag = "STARTS Q", hex = "ffd140", status = "OK" },
    ACTIVE_DONE  = { priority = 6, tag = "TURN IN",  hex = "44ee66", status = "OK" },
    ACTIVE       = { priority = 7, tag = "ACTIVE",   hex = "66ccff", status = "OK" },
    KEY          = { priority = 8, tag = "KEY",      hex = "b8aa99", status = "OK" },
    KEPT         = { priority = 9, tag = "KEPT",     hex = "8fd19e", status = "OK" },
}

local initialized = false
local scanPending = false
local scanDelay = 0
local tickerFrame = nil
local lastSummary = {
    items = {},
    byItemID = {},
    total = 0,
    leftoverCount = 0,
    outleveledCount = 0,
    startsCount = 0,
    activeCount = 0,
    keyCount = 0,
    scannedAt = 0,
}

local function IsQuestCompletedSafe(questID)
    questID = ns.PlainNumber(questID)
    if not questID or questID <= 0 then return false end
    local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    if type(fn) ~= "function" then return false end
    local ok, done = pcall(fn, questID)
    return ok and (ns.PlainBool(done) == true)
end

local function IsQuestLevelGrey(questLevel, playerLevel)
    questLevel = ns.PlainNumber(questLevel)
    playerLevel = ns.PlainNumber(playerLevel) or 1
    if not questLevel or questLevel <= 0 then return false end
    if questLevel >= 60 or playerLevel >= 60 then
        -- At level cap, low-level quests may still be intentionally farmed (rep/lore/gold),
        -- unless GetQuestDifficultyColor explicitly marks them grey? Actually on 60, green/grey quests
        -- are often intentionally held; still check difficulty color only below 60, or >= 12 level gap.
        if playerLevel >= 60 then
            return (playerLevel - questLevel) >= 15
        end
    end

    if type(GetQuestDifficultyColor) == "function" then
        local ok, col = pcall(GetQuestDifficultyColor, questLevel)
        col = ok and ns.Plain(col)
        if type(col) == "table" then
            local r = ns.PlainNumber(col.r) or 1
            local g = ns.PlainNumber(col.g) or 1
            local b = ns.PlainNumber(col.b) or 1
            if math.abs(r - g) < 0.08 and math.abs(g - b) < 0.08 and r < 0.72 then
                return true
            end
            return false
        end
    end

    local greyRange = 10
    if playerLevel < 10 then
        greyRange = 5
    elseif playerLevel < 20 then
        greyRange = 7
    elseif playerLevel < 40 then
        greyRange = 9
    end
    return (playerLevel - questLevel) >= greyRange
end

local function MatchesReusablePattern(name)
    if not name or name == "" then return false end
    local low = string_lower(name)
    for i = 1, #REUSABLE_PATTERNS do
        if string_find(low, REUSABLE_PATTERNS[i], 1, true) then
            return true
        end
    end
    return false
end

local function ScanActiveQuests()
    local quests = {}
    local byQuestID = {}
    local bySpecialItemID = {}
    local playerLevel = ns.UnitLevelSafe("player") or 1

    local useNew = C_QuestLog and type(C_QuestLog.GetNumQuestLogEntries) == "function" and type(C_QuestLog.GetInfo) == "function"
    local numEntries = 0
    if useNew then
        local ok, n = pcall(C_QuestLog.GetNumQuestLogEntries)
        numEntries = (ok and ns.PlainNumber(n)) or 0
    elseif type(GetNumQuestLogEntries) == "function" then
        local ok, n = pcall(GetNumQuestLogEntries)
        numEntries = (ok and ns.PlainNumber(n)) or 0
    end

    for i = 1, numEntries do
        local title, level, questID, isComplete, isHeader

        if useNew then
            local ok, info = pcall(C_QuestLog.GetInfo, i)
            info = ok and ns.Plain(info)
            if type(info) == "table" then
                isHeader = ns.PlainBool(info.isHeader)
                title = ns.PlainString(info.title)
                level = ns.PlainNumber(info.level)
                questID = ns.PlainNumber(info.questID)
                if questID and C_QuestLog.IsComplete then
                    local okC, comp = pcall(C_QuestLog.IsComplete, questID)
                    isComplete = okC and ns.PlainBool(comp)
                end
            end
        elseif type(GetQuestLogTitle) == "function" then
            local ok, t, lvl, _, hdr, _, comp, _, qid = pcall(GetQuestLogTitle, i)
            if ok then
                title = ns.PlainString(t)
                level = ns.PlainNumber(lvl)
                isHeader = ns.PlainBool(hdr)
                isComplete = (ns.PlainNumber(comp) == 1) or (ns.PlainBool(comp) == true)
                questID = ns.PlainNumber(qid)
            end
        end

        if not isHeader and title and title ~= "" then
            local objectives = {}
            if questID and C_QuestLog and type(C_QuestLog.GetQuestObjectives) == "function" then
                local okO, objs = pcall(C_QuestLog.GetQuestObjectives, questID)
                objs = okO and ns.Plain(objs)
                if type(objs) == "table" then
                    for j = 1, #objs do
                        local o = objs[j]
                        if type(o) == "table" then
                            objectives[#objectives + 1] = {
                                text = ns.PlainString(o.text) or "",
                                finished = ns.PlainBool(o.finished) or false,
                                numFulfilled = ns.PlainNumber(o.numFulfilled),
                                numRequired = ns.PlainNumber(o.numRequired),
                            }
                        end
                    end
                end
            elseif type(GetNumQuestLeaderBoards) == "function" and type(GetQuestLogLeaderBoard) == "function" then
                local okB, nb = pcall(GetNumQuestLeaderBoards, i)
                nb = (okB and ns.PlainNumber(nb)) or 0
                for j = 1, nb do
                    local okL, txt, _, fin = pcall(GetQuestLogLeaderBoard, j, i)
                    if okL then
                        local line = ns.PlainString(txt) or ""
                        local cur, req = string.match(line, "(%d+)%s*/%s*(%d+)")
                        objectives[#objectives + 1] = {
                            text = line,
                            finished = ns.PlainBool(fin) or false,
                            numFulfilled = tonumber(cur),
                            numRequired = tonumber(req),
                        }
                    end
                end
            end

            local specialItemID = nil
            if type(GetQuestLogSpecialItemInfo) == "function" then
                local okS, sLink = pcall(GetQuestLogSpecialItemInfo, i)
                sLink = okS and ns.PlainString(sLink)
                if sLink then
                    specialItemID = ns.GetItemInstantSafe(sLink)
                end
            end

            local rec = {
                questID = questID,
                logIndex = i,
                title = title,
                level = level or playerLevel,
                isComplete = isComplete and true or false,
                isGrey = IsQuestLevelGrey(level, playerLevel),
                objectives = objectives,
            }
            quests[#quests + 1] = rec
            if questID then
                byQuestID[questID] = rec
            end
            if specialItemID then
                bySpecialItemID[specialItemID] = rec
            end
        end
    end

    return quests, byQuestID, bySpecialItemID
end

local function GetContainerQuestInfoSafe(bag, slot)
    if C_Container and type(C_Container.GetContainerItemQuestInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
        info = ok and ns.Plain(info)
        if type(info) == "table" then
            return ns.PlainBool(info.isQuestItem) or false,
                ns.PlainNumber(info.questID),
                ns.PlainBool(info.isActive) or false
        end
    end
    if type(GetContainerItemQuestInfo) == "function" then
        local ok, isQuest, questID, isActive = pcall(GetContainerItemQuestInfo, bag, slot)
        if ok then
            return ns.PlainBool(isQuest) or false,
                ns.PlainNumber(questID),
                ns.PlainBool(isActive) or false
        end
    end
    return false, nil, false
end

local function InspectBagTooltipFlags(bag, slot)
    local isQuestLine = false
    local startsQuestLine = false
    local hasUse = false
    local lines = {}

    if not (C_TooltipInfo and type(C_TooltipInfo.GetBagItem) == "function") then
        return isQuestLine, startsQuestLine, hasUse, lines
    end

    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    data = ok and ns.Plain(data)
    if type(data) ~= "table" or type(data.lines) ~= "table" then
        return isQuestLine, startsQuestLine, hasUse, lines
    end

    local bindQuestConst = ns.PlainString(ITEM_BIND_QUEST)
    local startsConst = ns.PlainString(ITEM_STARTS_QUEST)

    for i = 1, #data.lines do
        local ln = data.lines[i]
        local left = type(ln) == "table" and ns.PlainString(ln.leftText)
        if left and left ~= "" then
            lines[#lines + 1] = left
            local low = string_lower(left)
            if (bindQuestConst and left == bindQuestConst)
                or string_find(low, "quest item", 1, true)
                or string_find(low, "questgegenstand", 1, true) then
                isQuestLine = true
            end
            if (startsConst and left == startsConst)
                or string_find(low, "begins a quest", 1, true)
                or string_find(low, "this item begins", 1, true)
                or string_find(low, "startet eine quest", 1, true) then
                startsQuestLine = true
            end
            if string_find(low, "^use:") or string_find(low, "^benutzen:") then
                hasUse = true
            end
        end
    end

    return isQuestLine, startsQuestLine, hasUse, lines
end

local function FindMatchingActiveQuest(itemName, questID, itemID, quests, byQuestID, bySpecialItemID)
    if questID and byQuestID[questID] then
        return byQuestID[questID], nil
    end
    if itemID and bySpecialItemID[itemID] then
        return bySpecialItemID[itemID], nil
    end
    if not itemName or itemName == "" then
        return nil, nil
    end

    local lowName = string_lower(itemName)
    local stem = string.gsub(lowName, "s$", "")

    for i = 1, #quests do
        local q = quests[i]
        for j = 1, #q.objectives do
            local obj = q.objectives[j]
            local lowObj = string_lower(obj.text or "")
            if string_find(lowObj, lowName, 1, true) or (#stem >= 5 and string_find(lowObj, stem, 1, true)) then
                return q, obj
            end
        end
    end

    for i = 1, #quests do
        local q = quests[i]
        local lowTitle = string_lower(q.title or "")
        if string_find(lowTitle, lowName, 1, true) then
            return q, nil
        end
    end

    return nil, nil
end

local function ClassifyQuestItem(entry, quests, byQuestID, bySpecialItemID)
    local itemID = entry.itemID
    local questID = entry.questID
    local isProtected = ns.Merchant and type(ns.Merchant.IsProtected) == "function" and ns.Merchant:IsProtected(itemID)

    local verdict, detail

    local activeQ, matchedObj = FindMatchingActiveQuest(entry.name, questID, itemID, quests, byQuestID, bySpecialItemID)

    if entry.isLibraryBook then
        if entry.isLibraryCompleted then
            verdict = "COMPLETED"
            detail = "Library Book already turned in (ChronicleWeaver — safe to toss)"
        else
            verdict = "LORE_BOOK"
            if type(entry.libraryDeliveryText) == "string" and entry.libraryDeliveryText ~= "" then
                detail = "Deliverable Library Book — " .. entry.libraryDeliveryText
            else
                detail = "Deliverable Library Book (turn in for XP & Comprehension Charm!)"
            end
        end
    elseif questID and IsQuestCompletedSafe(questID) then
        verdict = "COMPLETED"
        detail = string_format("Starts quest #%d (already completed — safe to toss)", questID)
    elseif (questID and not activeQ) or (entry.startsQuestLine and not activeQ) then
        verdict = "STARTS_QUEST"
        detail = questID and string_format("Right-click to start quest #%d", questID) or "Right-click to start a new quest"
    elseif REUSABLE_IDS[itemID] or (MatchesReusablePattern(entry.name) and not activeQ) then
        verdict = "KEY"
        detail = "Reusable dungeon key / attunement item"
    elseif activeQ then
        if activeQ.isGrey then
            verdict = "OUTLEVELED"
            detail = string_format("Lv %d (Out-leveled): %s", activeQ.level, activeQ.title)
        elseif activeQ.isComplete or (matchedObj and matchedObj.finished) then
            verdict = "ACTIVE_DONE"
            local extra = ""
            if matchedObj and matchedObj.numRequired and entry.count > matchedObj.numRequired then
                extra = string_format(" (need %d, have %d)", matchedObj.numRequired, entry.count)
            end
            detail = string_format("Ready to turn in: %s%s", activeQ.title, extra)
        else
            verdict = "ACTIVE"
            if matchedObj and matchedObj.numFulfilled and matchedObj.numRequired then
                detail = string_format("%s (%d/%d)", activeQ.title, matchedObj.numFulfilled, matchedObj.numRequired)
            else
                detail = string_format("Active quest: %s", activeQ.title)
            end
        end
    else
        local zygorNeeded, zygorStep = false, nil
        if ns.Integrations and type(ns.Integrations.IsNeededByZygor) == "function" then
            zygorNeeded, zygorStep = ns.Integrations:IsNeededByZygor(itemID, entry.name)
        end
        if zygorNeeded then
            verdict = "GUIDE_ITEM"
            detail = string_format("Needed by Zygor Guide (Step #%d)", tonumber(zygorStep) or 1)
        else
            verdict = "ORPHANED"
            if entry.hasUse then
                detail = "No active quest in log (has Use effect — check before tossing)"
            else
                detail = "No active quest in log (likely completed or abandoned)"
            end
        end
    end

    local effectiveVerdict = verdict
    if isProtected and (verdict == "ORPHANED" or verdict == "COMPLETED" or verdict == "OUTLEVELED") then
        effectiveVerdict = "KEPT"
    end

    local meta = VERDICT_META[effectiveVerdict] or VERDICT_META.ORPHANED
    entry.verdict = effectiveVerdict
    entry.rawVerdict = verdict
    entry.tag = meta.tag
    entry.colorHex = meta.hex
    entry.priority = meta.priority
    entry.detail = detail
    entry.isProtected = isProtected and true or false
end

function QuestAudit:Scan()
    local quests, byQuestID, bySpecialItemID = ScanActiveQuests()
    local byItemID = {}
    local items = {}

    for bag = 0, 4 do
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, numSlots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID then
                local itemID = info.itemID
                local count = math.max(1, info.stackCount or 1)
                local query = info.link or itemID
                local name, link, quality, _, _, _, _, _, _, icon, _, classID = ns.GetItemInfoSafe(query)
                local isQuestInfo, questID, isActive = GetContainerQuestInfoSafe(bag, slot)
                local isQuestLine, startsQuestLine, hasUse, tipLines = InspectBagTooltipFlags(bag, slot)
                local isLibraryBook, isLibraryDone, deliveryText = false, false, nil
                if ns.Integrations and type(ns.Integrations.CheckLibraryBook) == "function" then
                    isLibraryBook, isLibraryDone, deliveryText = ns.Integrations:CheckLibraryBook(itemID, tipLines)
                end

                if classID == 12 or isQuestInfo or questID or isQuestLine or startsQuestLine or isLibraryBook then
                    local existing = byItemID[itemID]
                    if existing then
                        existing.count = existing.count + count
                        if questID and not existing.questID then
                            existing.questID = questID
                        end
                        existing.isActiveInfo = existing.isActiveInfo or isActive
                        existing.startsQuestLine = existing.startsQuestLine or startsQuestLine
                        existing.hasUse = existing.hasUse or hasUse
                        existing.isLibraryBook = existing.isLibraryBook or isLibraryBook
                        existing.isLibraryCompleted = existing.isLibraryCompleted or isLibraryDone
                        if type(deliveryText) == "string" and deliveryText ~= ""
                            and (not existing.libraryDeliveryText or existing.libraryDeliveryText == "") then
                            existing.libraryDeliveryText = deliveryText
                        end
                    else
                        local entry = {
                            bag = bag,
                            slot = slot,
                            itemID = itemID,
                            link = link or info.link,
                            name = name or ("Item #" .. tostring(itemID)),
                            icon = icon or info.icon or ns.GetItemIconSafe(itemID),
                            quality = quality or info.quality or 1,
                            count = count,
                            questID = questID,
                            isActiveInfo = isActive,
                            startsQuestLine = startsQuestLine,
                            hasUse = hasUse,
                            isLibraryBook = isLibraryBook,
                            isLibraryCompleted = isLibraryDone,
                            libraryDeliveryText = deliveryText,
                        }
                        byItemID[itemID] = entry
                        items[#items + 1] = entry
                    end
                end
            end
        end
    end

    local leftoverCount = 0
    local outleveledCount = 0
    local startsCount = 0
    local activeCount = 0
    local keyCount = 0

    for i = 1, #items do
        local entry = items[i]
        ClassifyQuestItem(entry, quests, byQuestID, bySpecialItemID)
        local v = entry.verdict
        if v == "ORPHANED" or v == "COMPLETED" then
            leftoverCount = leftoverCount + 1
        elseif v == "OUTLEVELED" then
            outleveledCount = outleveledCount + 1
        elseif v == "STARTS_QUEST" then
            startsCount = startsCount + 1
        elseif v == "ACTIVE" or v == "ACTIVE_DONE" then
            activeCount = activeCount + 1
        elseif v == "KEY" then
            keyCount = keyCount + 1
        end
    end

    table_sort(items, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        return (a.name or "") < (b.name or "")
    end)

    lastSummary = {
        items = items,
        byItemID = byItemID,
        total = #items,
        leftoverCount = leftoverCount,
        outleveledCount = outleveledCount,
        startsCount = startsCount,
        activeCount = activeCount,
        keyCount = keyCount,
        scannedAt = ns.Now(),
    }

    ns.Emit("QUEST_AUDIT_UPDATED", lastSummary)
    return lastSummary
end

function QuestAudit:GetSummary()
    return lastSummary
end

function QuestAudit:GetItemStatus(itemID)
    itemID = ns.PlainNumber(itemID)
    if not itemID then return nil end
    return lastSummary.byItemID[itemID]
end

local function ScheduleScan()
    scanPending = true
    scanDelay = 0.20
    if tickerFrame then
        tickerFrame:Show()
    end
end

function QuestAudit:Init()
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
            QuestAudit:Scan()
        end
    end)

    ns.RegisterEvent("PLAYER_ENTERING_WORLD", ScheduleScan)
    ns.RegisterEvent("BAG_UPDATE_DELAYED", ScheduleScan)
    ns.RegisterEvent("QUEST_LOG_UPDATE", ScheduleScan)
    ns.RegisterEvent("QUEST_TURNED_IN", ScheduleScan)
    ns.RegisterEvent("QUEST_ACCEPTED", ScheduleScan)
    ns.RegisterEvent("QUEST_REMOVED", ScheduleScan)
    ns.RegisterEvent("PLAYER_LEVEL_UP", ScheduleScan)

    ns.On("MERCHANT_SCAN_UPDATED", function()
        -- Re-classify quickly if protected list changed
        if lastSummary.total > 0 then
            ScheduleScan()
        end
    end)
end
