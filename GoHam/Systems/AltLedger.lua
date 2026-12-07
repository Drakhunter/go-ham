-- =========================================================================
-- Systems/AltLedger.lua
-- Cross-Character Alt Ledger, Bank Snapshot, Rested Estimator & Tooltips
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Alts = {}
ns.Alts = Alts

local math_floor = math.floor
local math_max = math.max
local table_sort = table.sort
local string_lower = string.lower
local string_find = string.find
local string_format = string.format

local EIGHT_HOURS_SEC = 28800
local RESTED_CAP_PCT = 150
local BANK_CONTAINER_ID = BANK_CONTAINER or -1
local NUM_BAGS = NUM_BAG_SLOTS or 4
local NUM_BANK_BAGS = NUM_BANKBAGSLOTS or 6

local initialized = false
local bankOpen = false
local tooltipHooked = false

local function SafeGetZone()
    if type(GetRealZoneText) == "function" then
        local ok, z = pcall(GetRealZoneText)
        z = ok and ns.PlainString(z)
        if z and z ~= "" then return z end
    end
    if type(GetZoneText) == "function" then
        local ok, z = pcall(GetZoneText)
        z = ok and ns.PlainString(z)
        if z and z ~= "" then return z end
    end
    return "Azeroth"
end

local function SafeGetBindLocation()
    if type(GetBindLocation) ~= "function" then return "Unknown" end
    local ok, bind = pcall(GetBindLocation)
    bind = ok and ns.PlainString(bind)
    if bind and bind ~= "" then return bind end
    return "Unknown"
end

local function SafeGetXPInfo()
    local xp = 0
    local xpMax = 1
    local rested = 0
    local isResting = false

    if type(UnitXP) == "function" then
        local ok, v = pcall(UnitXP, "player")
        xp = (ok and ns.PlainNumber(v)) or 0
    end
    if type(UnitXPMax) == "function" then
        local ok, v = pcall(UnitXPMax, "player")
        xpMax = math_max(1, (ok and ns.PlainNumber(v)) or 1)
    end
    if type(GetXPExhaustion) == "function" then
        local ok, v = pcall(GetXPExhaustion)
        rested = (ok and ns.PlainNumber(v)) or 0
    end
    if type(IsResting) == "function" then
        local ok, v = pcall(IsResting)
        isResting = ok and (ns.PlainBool(v) == true)
    end

    return xp, xpMax, rested, isResting
end

local SECONDARY_PROFS = {
    ["First Aid"] = true,
    ["Cooking"] = true,
    ["Fishing"] = true,
    ["Riding"] = true,
}

local function ScanProfessions()
    local profs = {}

    if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
        local okCount, numLines = pcall(GetNumSkillLines)
        numLines = (okCount and ns.PlainNumber(numLines)) or 0
        local currentHeader = ""

        for i = 1, numLines do
            local ok, skillName, isHeader, _, skillRank, _, _, skillMaxRank, isAbandonable = pcall(GetSkillLineInfo, i)
            if ok then
                skillName = ns.PlainString(skillName)
                local headerFlag = ns.PlainBool(isHeader)
                if headerFlag then
                    currentHeader = skillName or ""
                elseif skillName and skillName ~= "" then
                    local rank = ns.PlainNumber(skillRank) or 0
                    local maxRank = ns.PlainNumber(skillMaxRank) or 0
                    local abandon = ns.PlainBool(isAbandonable) == true
                    local lowHeader = string_lower(currentHeader)
                    local isProfHeader = string_find(lowHeader, "profession", 1, true)
                        or string_find(lowHeader, "secondary", 1, true)
                        or string_find(lowHeader, "berufe", 1, true)
                    if (isProfHeader or abandon or SECONDARY_PROFS[skillName]) and maxRank > 1 then
                        profs[#profs + 1] = {
                            name = skillName,
                            rank = rank,
                            maxRank = maxRank,
                            isPrimary = abandon or (string_find(lowHeader, "profession", 1, true) ~= nil),
                        }
                    end
                end
            end
        end
    end

    if #profs == 0 and type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local okP, p1, p2, arch, fish, cook, firstAid = pcall(GetProfessions)
        if okP then
            local indices = { ns.PlainNumber(p1), ns.PlainNumber(p2), ns.PlainNumber(arch), ns.PlainNumber(fish), ns.PlainNumber(cook), ns.PlainNumber(firstAid) }
            for idx = 1, 6 do
                local profIndex = indices[idx]
                if profIndex then
                    local okI, name, _, rank, maxRank = pcall(GetProfessionInfo, profIndex)
                    name = okI and ns.PlainString(name)
                    if name and name ~= "" then
                        profs[#profs + 1] = {
                            name = name,
                            rank = ns.PlainNumber(rank) or 0,
                            maxRank = ns.PlainNumber(maxRank) or 0,
                            isPrimary = (idx <= 2),
                        }
                    end
                end
            end
        end
    end

    return profs
end

local function ScanLockouts()
    local list = {}
    if type(GetNumSavedInstances) ~= "function" or type(GetSavedInstanceInfo) ~= "function" then
        return list
    end

    local okN, num = pcall(GetNumSavedInstances)
    num = (okN and ns.PlainNumber(num)) or 0
    local now = ns.Now()

    for i = 1, num do
        local ok, name, id, reset, _, locked, extended, _, _, _, diffName, numEnc, encProg = pcall(GetSavedInstanceInfo, i)
        if ok then
            name = ns.PlainString(name)
            local resetSec = ns.PlainNumber(reset) or 0
            local isLocked = ns.PlainBool(locked) == true
            local isExtended = ns.PlainBool(extended) == true
            if name and name ~= "" and (isLocked or isExtended) and resetSec > 0 then
                list[#list + 1] = {
                    name = name,
                    id = ns.PlainNumber(id) or 0,
                    reset = resetSec,
                    expiresAt = now + resetSec,
                    difficultyName = ns.PlainString(diffName) or "",
                    numEncounters = ns.PlainNumber(numEnc) or 0,
                    encounterProgress = ns.PlainNumber(encProg) or 0,
                }
            end
        end
    end

    return list
end

local function ScanBagRange(bagList, itemNames)
    local counts = {}
    for idx = 1, #bagList do
        local bag = bagList[idx]
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, numSlots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID then
                local itemID = info.itemID
                local stack = math_max(1, info.stackCount or 1)
                counts[itemID] = (counts[itemID] or 0) + stack

                if itemNames and not itemNames[itemID] then
                    local name, _, quality = ns.GetItemInfoSafe(info.link or itemID)
                    if name then
                        itemNames[itemID] = {
                            name = name,
                            quality = quality or info.quality or 1,
                        }
                    end
                elseif itemNames and itemNames[itemID] and not itemNames[itemID].name then
                    local name, _, quality = ns.GetItemInfoSafe(info.link or itemID)
                    if name then
                        itemNames[itemID].name = name
                        itemNames[itemID].quality = quality or info.quality or 1
                    end
                end
            end
        end
    end
    return counts
end

local function GetRealmTable()
    if not ns.db then return nil, nil, nil end
    if type(ns.db.alts) ~= "table" then
        ns.db.alts = {}
    end
    local realm, charName = ns.GetPlayerRealmChar()
    if type(ns.db.alts[realm]) ~= "table" then
        ns.db.alts[realm] = {}
    end
    return ns.db.alts[realm], realm, charName
end

function Alts:CaptureCurrent()
    local realmTbl, realm, charName = GetRealmTable()
    if not realmTbl or not charName then return nil end

    local existing = realmTbl[charName]
    local itemNames = (type(existing) == "table" and type(existing.itemNames) == "table") and existing.itemNames or {}

    local freeBags = 0
    local totalBags = 0
    local bagIDs = {}
    for bag = 0, NUM_BAGS do
        bagIDs[#bagIDs + 1] = bag
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        if numSlots > 0 then
            local freeSlots, bagType = ns.GetContainerFreeSlotsSafe(bag)
            if bagType == 0 then
                totalBags = totalBags + numSlots
                freeBags = freeBags + freeSlots
            end
        end
    end

    local bags = ScanBagRange(bagIDs, itemNames)

    -- Refresh names for items currently in bags in case quality/name cached later
    for itemID in pairs(bags) do
        local name, _, quality = ns.GetItemInfoSafe(itemID)
        if name then
            itemNames[itemID] = { name = name, quality = quality or 1 }
        end
    end

    -- Preserve bank snapshot when bank is NOT open
    local bank = (type(existing) == "table" and type(existing.bank) == "table") and existing.bank or {}
    if bankOpen then
        local bankIDs = { BANK_CONTAINER_ID }
        for b = NUM_BAGS + 1, NUM_BAGS + NUM_BANK_BAGS do
            bankIDs[#bankIDs + 1] = b
        end
        bank = ScanBagRange(bankIDs, itemNames)
    end

    local _, classFile = ns.GetPlayerClassSafe()
    local xp, xpMax, rested, isResting = SafeGetXPInfo()

    local record = {
        name = charName,
        realm = realm,
        classFile = classFile,
        level = ns.UnitLevelSafe("player") or 1,
        zone = SafeGetZone(),
        bind = SafeGetBindLocation(),
        money = ns.GetMoneySafe(),
        freeBags = freeBags,
        totalBags = totalBags,
        xp = xp,
        xpMax = xpMax,
        rested = rested,
        isResting = isResting,
        lastSeen = ns.Now(),
        professions = ScanProfessions(),
        lockouts = ScanLockouts(),
        bags = bags,
        bank = bank,
        itemNames = itemNames,
    }

    realmTbl[charName] = record
    ns.Emit("ALTS_UPDATED")
    return record
end

function Alts:EstimateRestedPct(charData)
    if type(charData) ~= "table" then return 0 end
    local xpMax = math_max(1, tonumber(charData.xpMax) or 1)
    local rested = math_max(0, tonumber(charData.rested) or 0)
    local basePct = (rested / xpMax) * 100

    local curRealm, curName = ns.GetPlayerRealmChar()
    if charData.name == curName and charData.realm == curRealm then
        return ns.Clamp(basePct, 0, RESTED_CAP_PCT)
    end

    local lastSeen = tonumber(charData.lastSeen) or ns.Now()
    local elapsed = math_max(0, ns.Now() - lastSeen)
    local ratePer8h = charData.isResting and 5.0 or 1.25
    local gainedPct = (elapsed / EIGHT_HOURS_SEC) * ratePer8h

    return ns.Clamp(basePct + gainedPct, 0, RESTED_CAP_PCT)
end

function Alts:GetCurrentItemCount(itemID)
    itemID = ns.PlainNumber(tonumber(itemID))
    if not itemID or itemID <= 0 then return 0, 0, 0 end

    local inBags = 0
    for bag = 0, NUM_BAGS do
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, numSlots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID == itemID then
                inBags = inBags + math_max(1, info.stackCount or 1)
            end
        end
    end

    local inBank = 0
    if bankOpen then
        local bankIDs = { BANK_CONTAINER_ID }
        for b = NUM_BAGS + 1, NUM_BAGS + NUM_BANK_BAGS do
            bankIDs[#bankIDs + 1] = b
        end
        for idx = 1, #bankIDs do
            local bag = bankIDs[idx]
            local numSlots = ns.GetContainerNumSlotsSafe(bag)
            for slot = 1, numSlots do
                local info = ns.GetContainerItemInfoSafe(bag, slot)
                if info and info.itemID == itemID then
                    inBank = inBank + math_max(1, info.stackCount or 1)
                end
            end
        end
    else
        local realmTbl, _, charName = GetRealmTable()
        local rec = realmTbl and charName and realmTbl[charName]
        if rec and type(rec.bank) == "table" then
            inBank = tonumber(rec.bank[itemID]) or 0
        end
    end

    return inBags + inBank, inBags, inBank
end

function Alts:GetOwnershipSummary(itemID)
    itemID = ns.PlainNumber(tonumber(itemID))
    if not itemID or itemID <= 0 then return 0, {} end

    local realmTbl = GetRealmTable()
    if not realmTbl then return 0, {} end

    local owners = {}
    local total = 0

    for charName, data in pairs(realmTbl) do
        if type(data) == "table" then
            local bagCount = (type(data.bags) == "table" and tonumber(data.bags[itemID])) or 0
            local bankCount = (type(data.bank) == "table" and tonumber(data.bank[itemID])) or 0
            local charTotal = bagCount + bankCount
            if charTotal > 0 then
                total = total + charTotal
                owners[#owners + 1] = {
                    charName = data.name or charName,
                    classFile = data.classFile or "WARRIOR",
                    bags = bagCount,
                    bank = bankCount,
                    total = charTotal,
                }
            end
        end
    end

    table_sort(owners, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.charName < b.charName
    end)

    return total, owners
end

function Alts:SearchItems(query)
    local q = string_lower(ns.PlainString(query) or "")
    q = q:match("^%s*(.-)%s*$") or ""

    local realmTbl = GetRealmTable()
    if not realmTbl then return {} end

    local byItem = {}

    for charName, data in pairs(realmTbl) do
        if type(data) == "table" then
            local namesTbl = type(data.itemNames) == "table" and data.itemNames or {}
            local seenOnChar = {}

            local function Accumulate(sourceTbl, field)
                if type(sourceTbl) ~= "table" then return end
                for rawID, cnt in pairs(sourceTbl) do
                    local id = tonumber(rawID)
                    local count = tonumber(cnt) or 0
                    if id and count > 0 then
                        local meta = namesTbl[id]
                        local itemName = meta and meta.name
                        local itemQuality = meta and meta.quality
                        if not itemName then
                            local n, _, qual = ns.GetItemInfoSafe(id)
                            itemName = n
                            itemQuality = qual
                        end
                        itemName = itemName or ("Item #" .. tostring(id))

                        if q == "" or string_find(string_lower(itemName), q, 1, true) or tostring(id) == q then
                            local entry = byItem[id]
                            if not entry then
                                entry = {
                                    itemID = id,
                                    name = itemName,
                                    quality = itemQuality or 1,
                                    icon = ns.GetItemIconSafe(id),
                                    totalCount = 0,
                                    owners = {},
                                }
                                byItem[id] = entry
                            end
                            local ownerRec = seenOnChar[id]
                            if not ownerRec then
                                ownerRec = {
                                    charName = data.name or charName,
                                    classFile = data.classFile or "WARRIOR",
                                    bags = 0,
                                    bank = 0,
                                    total = 0,
                                }
                                seenOnChar[id] = ownerRec
                                entry.owners[#entry.owners + 1] = ownerRec
                            end
                            ownerRec[field] = ownerRec[field] + count
                            ownerRec.total = ownerRec.total + count
                            entry.totalCount = entry.totalCount + count
                        end
                    end
                end
            end

            Accumulate(data.bags, "bags")
            Accumulate(data.bank, "bank")
        end
    end

    local results = {}
    for _, entry in pairs(byItem) do
        table_sort(entry.owners, function(a, b)
            if a.total ~= b.total then return a.total > b.total end
            return a.charName < b.charName
        end)
        results[#results + 1] = entry
    end

    table_sort(results, function(a, b)
        if a.totalCount ~= b.totalCount then return a.totalCount > b.totalCount end
        return a.name < b.name
    end)

    return results
end

function Alts:GetRealmRoster()
    local realmTbl, realm, curName = GetRealmTable()
    local roster = {}
    if not realmTbl then return roster end

    local now = ns.Now()
    for charName, data in pairs(realmTbl) do
        if type(data) == "table" then
            local activeLockouts = {}
            if type(data.lockouts) == "table" then
                for i = 1, #data.lockouts do
                    local lo = data.lockouts[i]
                    if lo and (lo.expiresAt or 0) > now then
                        activeLockouts[#activeLockouts + 1] = lo
                    end
                end
            end

            roster[#roster + 1] = {
                name = data.name or charName,
                realm = data.realm or realm,
                classFile = data.classFile or "WARRIOR",
                level = data.level or 1,
                zone = data.zone or "Unknown",
                bind = data.bind or "Unknown",
                money = data.money or 0,
                freeBags = data.freeBags or 0,
                totalBags = data.totalBags or 0,
                xp = data.xp or 0,
                xpMax = data.xpMax or 1,
                rested = data.rested or 0,
                isResting = data.isResting and true or false,
                lastSeen = data.lastSeen or now,
                professions = data.professions or {},
                lockouts = activeLockouts,
                estimatedRestedPct = self:EstimateRestedPct(data),
                isCurrent = (data.name == curName),
            }
        end
    end

    table_sort(roster, function(a, b)
        if a.isCurrent ~= b.isCurrent then
            return a.isCurrent
        end
        if a.level ~= b.level then
            return a.level > b.level
        end
        return (a.lastSeen or 0) > (b.lastSeen or 0)
    end)

    return roster
end

local function EnsureClearHooks(tooltip)
    if tooltip._gohamClearHooked then return end
    tooltip._gohamClearHooked = true
    if tooltip.HasScript and tooltip:HasScript("OnTooltipCleared") then
        tooltip:HookScript("OnTooltipCleared", function(self)
            self._gohamStamp = nil
        end)
    end
    if tooltip.HasScript and tooltip:HasScript("OnHide") then
        tooltip:HookScript("OnHide", function(self)
            self._gohamStamp = nil
        end)
    end
end

local function ResolveTooltipItemID(tooltip, data)
    if type(data) == "table" then
        local id = ns.PlainNumber(data.id)
        if id and id > 0 then
            return id
        end
    end
    if tooltip and type(tooltip.GetItem) == "function" then
        local ok, _, link = pcall(tooltip.GetItem, tooltip)
        if ok then
            link = ns.PlainString(link)
            if link then
                local itemID = ns.GetItemInstantSafe(link)
                if itemID then
                    return itemID
                end
            end
        end
    end
    return nil
end

local function AppendTooltipInfo(tooltip, data)
    if not tooltip or not tooltip.AddLine then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end

    EnsureClearHooks(tooltip)

    local itemID = ResolveTooltipItemID(tooltip, data)
    if not itemID then return end

    if tooltip._gohamStamp == itemID then
        return
    end
    tooltip._gohamStamp = itemID

    local showAlts = ns.GetSetting and ns.GetSetting("tooltipAltCounts")
    local showVendor = ns.GetSetting and ns.GetSetting("tooltipVendorPrice")
    local showQuest = ns.GetSetting and ns.GetSetting("tooltipQuestStatus")
    local added = false

    if showQuest and ns.QuestAudit and type(ns.QuestAudit.GetItemStatus) == "function" then
        local qInfo = ns.QuestAudit:GetItemStatus(itemID)
        local suppressLore = qInfo and qInfo.isLibraryBook
            and ns.Suite and type(ns.Suite.IsFeatureOwnedByOther) == "function"
            and ns.Suite:IsFeatureOwnedByOther("tooltip.loreHints", "GoHam")
        if qInfo and not suppressLore then
            tooltip:AddLine(string_format("|cffff8811GoHam! Quest:|r |cff%s[%s]|r %s",
                qInfo.colorHex or "ffd140", qInfo.tag or "QUEST", qInfo.detail or ""), 1, 1, 1, true)
            added = true
        end
    end

    if showAlts and not (ns.Integrations and ns.Integrations.ShouldSuppressAltTooltip and ns.Integrations:ShouldSuppressAltTooltip()) then
        local total, owners = Alts:GetOwnershipSummary(itemID)
        if total > 0 and #owners > 0 then
            local parts = {}
            local limit = math.min(4, #owners)
            for i = 1, limit do
                local o = owners[i]
                local hex = ns.GetClassHex(o.classFile)
                parts[#parts + 1] = string_format("|cff%s%s|r x%d", hex, o.charName, o.total)
            end
            if #owners > limit then
                parts[#parts + 1] = string_format("+%d more", #owners - limit)
            end
            tooltip:AddLine(string_format("|cffff8811GoHam! Alts:|r %s |cffb8aa99(Total %d)|r", table.concat(parts, ", "), total), 1, 1, 1, true)
            added = true
        end
    end

    local suppressVendor = ns.Suite and type(ns.Suite.IsFeatureOwnedByOther) == "function"
        and ns.Suite:IsFeatureOwnedByOther("tooltip.vendorPrice", "GoHam")
    if showVendor and not suppressVendor then
        local _, _, _, _, _, _, _, maxStack, _, _, sellPrice = ns.GetItemInfoSafe(itemID)
        if sellPrice and sellPrice > 0 then
            local line = "|cffffd140Vendor:|r " .. ns.FormatMoneyShort(sellPrice)
            if maxStack and maxStack > 1 then
                line = line .. string_format(" |cffb8aa99(Stack x%d: %s)|r", maxStack, ns.FormatMoneyShort(sellPrice * maxStack))
            end
            tooltip:AddLine(line, 1, 1, 1, false)
            added = true
        end
    end

    if added and tooltip.Show then
        pcall(tooltip.Show, tooltip)
    end
end

local function SetupTooltipHooks()
    if tooltipHooked then return end
    tooltipHooked = true

    if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
            AppendTooltipInfo(tooltip, data)
        end)
    end

    if GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetItem") then
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            AppendTooltipInfo(tooltip, nil)
        end)
    end
    if ItemRefTooltip and ItemRefTooltip.HasScript and ItemRefTooltip:HasScript("OnTooltipSetItem") then
        ItemRefTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            AppendTooltipInfo(tooltip, nil)
        end)
    end
end

function Alts:Init()
    if initialized then return end
    initialized = true

    SetupTooltipHooks()

    local function OnCapture()
        Alts:CaptureCurrent()
    end

    ns.RegisterEvent("PLAYER_ENTERING_WORLD", OnCapture)
    ns.RegisterEvent("BAG_UPDATE_DELAYED", OnCapture)
    ns.RegisterEvent("PLAYER_MONEY", OnCapture)
    ns.RegisterEvent("PLAYER_XP_UPDATE", OnCapture)
    ns.RegisterEvent("PLAYER_LEVEL_UP", OnCapture)
    ns.RegisterEvent("PLAYER_UPDATE_RESTING", OnCapture)
    ns.RegisterEvent("ZONE_CHANGED_NEW_AREA", OnCapture)
    ns.RegisterEvent("UPDATE_INSTANCE_INFO", OnCapture)
    ns.RegisterEvent("SKILL_LINES_CHANGED", OnCapture)
    ns.RegisterEvent("PLAYER_LOGOUT", OnCapture)

    ns.RegisterEvent("BANKFRAME_OPENED", function()
        bankOpen = true
        Alts:CaptureCurrent()
    end)
    ns.RegisterEvent("BANKFRAME_CLOSED", function()
        bankOpen = false
    end)
    ns.RegisterEvent("PLAYERBANKSLOTS_CHANGED", function()
        if bankOpen then
            Alts:CaptureCurrent()
        end
    end)
end
