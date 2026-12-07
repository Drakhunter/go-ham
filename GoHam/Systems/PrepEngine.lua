-- =========================================================================
-- Systems/PrepEngine.lua
-- Town Prep Radar: Durability, Bag Space, Hearthstone, Consumables & Supplies
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Prep = {}
ns.Prep = Prep

local math_floor = math.floor
local math_max = math.max
local string_lower = string.lower
local string_find = string.find
local string_format = string.format

local HEARTHSTONE_ID = 6948
local REMINDER_COOLDOWN_SEC = 600
local PROJECTILE_CLASS_ID = 6
local CONSUMABLE_CLASS_ID = 0

local initialized = false
local lastReminderByZone = {}
local lastReport = {
    score = 100,
    status = "READY",
    checks = {},
    details = {},
    lowestDurability = 100,
    worstSlotName = "None",
    brokenCount = 0,
    hearthBind = "Unknown",
    hearthCd = 0,
    evaluatedAt = 0,
}

local function SafeIsResting()
    if type(IsResting) ~= "function" then return false end
    local ok, resting = pcall(IsResting)
    return ok and (ns.PlainBool(resting) == true)
end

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

local function SafeGetItemCooldown(itemID)
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if type(fn) ~= "function" then return 0 end
    local ok, startTime, duration = pcall(fn, itemID)
    if not ok then return 0 end
    local s = ns.PlainNumber(startTime) or 0
    local d = ns.PlainNumber(duration) or 0
    if s > 0 and d > 1.5 then
        local rem = (s + d) - ns.Clock()
        if rem > 0 then
            return math_floor(rem + 0.5)
        end
    end
    return 0
end

local function SafeGetSlotId(slotName)
    if type(GetInventorySlotInfo) ~= "function" then return nil end
    local ok, slotId = pcall(GetInventorySlotInfo, slotName)
    return ok and ns.PlainNumber(slotId)
end

local function SafeGetDurability(slotId)
    if not slotId or type(GetInventoryItemDurability) ~= "function" then return nil, nil end
    local ok, cur, maxVal = pcall(GetInventoryItemDurability, slotId)
    if not ok then return nil, nil end
    return ns.PlainNumber(cur), ns.PlainNumber(maxVal)
end

local function SafeGetInventoryLink(slotId)
    if not slotId or type(GetInventoryItemLink) ~= "function" then return nil end
    local ok, link = pcall(GetInventoryItemLink, "player", slotId)
    return ok and ns.PlainString(link)
end

local function SafeGetInventoryCount(slotId)
    if not slotId or type(GetInventoryItemCount) ~= "function" then return 0 end
    local ok, count = pcall(GetInventoryItemCount, "player", slotId)
    return (ok and ns.PlainNumber(count)) or 0
end

local function MatchesAnyPattern(text, patterns)
    if not text or text == "" then return false end
    local low = string_lower(text)
    for i = 1, #patterns do
        if string_find(low, patterns[i], 1, true) then
            return true
        end
    end
    return false
end

local POTION_PATTERNS = {
    "potion", "elixir", "bandage", "trank", "verband", "draught", "flask", "healing", "mana", "rejuvenation",
}

local DRINK_PATTERNS = {
    "water", "milk", "juice", "tea", "spring", "dew", "nectar", "ale", "wine", "cider", "drink", "wasser", "mana", "conjured water",
}

local FOOD_PATTERNS = {
    "food", "bread", "cheese", "meat", "fish", "melon", "jerky", "feast", "pie", "cake", "mutton", "boar", "strider", "apple", "mushroom", "egg", "essen", "conjured",
}

local TRAVEL_PATTERNS = {
    "hearthstone", "ruhestein", "teleporter", "transporter", "portal", "mount", "reittier",
    "bridle", "whistle", "kodo", "ram", "mechanostrider", "steed", "charger", "rocket boots",
}

local STONE_PATTERNS = {
    "healthstone", "gesundheitsstein", "soulstone", "seelenstein", "mana jade", "mana agate",
    "mana citrine", "mana ruby",
}

local function SafeGetBagName(bag)
    if bag == 0 then return "Backpack" end
    local fn = (C_Container and C_Container.GetBagName) or GetBagName
    if type(fn) == "function" then
        local ok, n = pcall(fn, bag)
        n = ok and ns.PlainString(n)
        if n and n ~= "" then return n end
    end
    return "Bag " .. tostring(bag)
end

local function SafeGetBagIcon(bag)
    if bag == 0 then
        return "Interface\\Buttons\\Button-Backpack-Up"
    end
    local conv = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
    if type(conv) == "function" and type(GetInventoryItemTexture) == "function" then
        local okId, invId = pcall(conv, bag)
        invId = okId and ns.PlainNumber(invId)
        if invId then
            local okTex, tex = pcall(GetInventoryItemTexture, "player", invId)
            tex = okTex and ns.Plain(tex)
            if tex then return tex end
        end
    end
    return "Interface\\Icons\\INV_Misc_Bag_08"
end

local function SafeGetSlotTexture(slotId)
    if not slotId or type(GetInventoryItemTexture) ~= "function" then return nil end
    local ok, tex = pcall(GetInventoryItemTexture, "player", slotId)
    return ok and ns.Plain(tex)
end

local function ScanBagConsumablesAndSupplies(supplyRule, classFile)
    local hasHearth = false
    local hearthLoc = nil
    local potionCount = 0
    local bandageCount = 0
    local foodCount = 0
    local waterCount = 0
    local supplyCount = 0
    local freeNormal = 0
    local totalNormal = 0

    local bagList = {}
    local medsList = {}
    local foodWaterList = {}
    local supplyList = {}
    local travelList = {}

    local supplyLookup = nil
    if supplyRule and supplyRule.itemIDs then
        supplyLookup = {}
        for i = 1, #supplyRule.itemIDs do
            supplyLookup[supplyRule.itemIDs[i]] = true
        end
    end

    for bag = 0, 4 do
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        if numSlots > 0 then
            local freeSlots, bagType = ns.GetContainerFreeSlotsSafe(bag)
            if bagType == 0 then
                totalNormal = totalNormal + numSlots
                freeNormal = freeNormal + freeSlots
            end
            bagList[#bagList + 1] = {
                bag = bag,
                name = SafeGetBagName(bag),
                icon = SafeGetBagIcon(bag),
                free = freeSlots,
                total = numSlots,
                bagType = bagType,
                isSpecial = (bagType ~= 0),
            }

            for slot = 1, numSlots do
                local info = ns.GetContainerItemInfoSafe(bag, slot)
                if info and info.itemID then
                    local itemID = info.itemID
                    local count = math_max(1, info.stackCount or 1)
                    local query = info.link or itemID
                    local name, link, _, _, _, _, itemSubType, _, _, icon, _, classID, subClassID = ns.GetItemInfoSafe(query)
                    local dispName = name or ("Item #" .. tostring(itemID))
                    local dispIcon = icon or info.icon or ns.GetItemIconSafe(itemID)
                    local dispLink = link or info.link
                    local lowSub = string_lower(itemSubType or "")

                    local function MakeEntry(tag)
                        return {
                            bag = bag,
                            slot = slot,
                            itemID = itemID,
                            link = dispLink,
                            name = dispName,
                            icon = dispIcon,
                            count = count,
                            tag = tag,
                        }
                    end

                    if itemID == HEARTHSTONE_ID then
                        hasHearth = true
                        hearthLoc = MakeEntry("HEARTH")
                        travelList[#travelList + 1] = hearthLoc
                    elseif itemID == 17031 or itemID == 17032 or MatchesAnyPattern(dispName, TRAVEL_PATTERNS) then
                        travelList[#travelList + 1] = MakeEntry("TRAVEL")
                    end

                    local matchedSupply = false
                    if supplyLookup and supplyLookup[itemID] then
                        supplyCount = supplyCount + count
                        matchedSupply = true
                        supplyList[#supplyList + 1] = MakeEntry("SUPPLY")
                    elseif supplyRule and supplyRule.checkType == "PROJECTILE" and classID == PROJECTILE_CLASS_ID then
                        supplyCount = supplyCount + count
                        matchedSupply = true
                        supplyList[#supplyList + 1] = MakeEntry("AMMO")
                    end

                    if classID == CONSUMABLE_CLASS_ID then
                        if string_find(lowSub, "bandage", 1, true) or string_find(lowSub, "verband", 1, true) or subClassID == 7 then
                            bandageCount = bandageCount + count
                            medsList[#medsList + 1] = MakeEntry("BANDAGE")
                        elseif string_find(lowSub, "potion", 1, true) or string_find(lowSub, "elixir", 1, true) or string_find(lowSub, "flask", 1, true)
                            or subClassID == 1 or subClassID == 2 or subClassID == 3 then
                            potionCount = potionCount + count
                            local pTag = (subClassID == 2 or subClassID == 3 or string_find(lowSub, "elixir", 1, true) or string_find(lowSub, "flask", 1, true)) and "ELIXIR" or "POTION"
                            medsList[#medsList + 1] = MakeEntry(pTag)
                        elseif string_find(lowSub, "food", 1, true) or string_find(lowSub, "drink", 1, true) or subClassID == 5 then
                            if MatchesAnyPattern(dispName, DRINK_PATTERNS) or string_find(lowSub, "drink", 1, true) then
                                waterCount = waterCount + count
                                foodWaterList[#foodWaterList + 1] = MakeEntry("WATER")
                            else
                                foodCount = foodCount + count
                                foodWaterList[#foodWaterList + 1] = MakeEntry("FOOD")
                            end
                        elseif MatchesAnyPattern(dispName, STONE_PATTERNS) then
                            potionCount = potionCount + count
                            medsList[#medsList + 1] = MakeEntry("STONE")
                            if classFile == "WARLOCK" and not matchedSupply then
                                supplyList[#supplyList + 1] = MakeEntry("CLASS")
                            end
                        elseif MatchesAnyPattern(dispName, POTION_PATTERNS) then
                            if string_find(string_lower(dispName), "bandage", 1, true) or string_find(string_lower(dispName), "verband", 1, true) then
                                bandageCount = bandageCount + count
                                medsList[#medsList + 1] = MakeEntry("BANDAGE")
                            else
                                potionCount = potionCount + count
                                medsList[#medsList + 1] = MakeEntry("POTION")
                            end
                        elseif MatchesAnyPattern(dispName, DRINK_PATTERNS) then
                            waterCount = waterCount + count
                            foodWaterList[#foodWaterList + 1] = MakeEntry("WATER")
                        elseif MatchesAnyPattern(dispName, FOOD_PATTERNS) then
                            foodCount = foodCount + count
                            foodWaterList[#foodWaterList + 1] = MakeEntry("FOOD")
                        end
                    elseif MatchesAnyPattern(dispName, STONE_PATTERNS) then
                        potionCount = potionCount + count
                        medsList[#medsList + 1] = MakeEntry("STONE")
                        if classFile == "WARLOCK" and not matchedSupply then
                            supplyList[#supplyList + 1] = MakeEntry("CLASS")
                        end
                    end
                end
            end
        end
    end

    if supplyRule and supplyRule.checkType == "PROJECTILE" then
        local ammoSlot = SafeGetSlotId("AmmoSlot")
        if ammoSlot then
            local equippedAmmo = SafeGetInventoryCount(ammoSlot)
            if equippedAmmo > 0 then
                supplyCount = supplyCount + equippedAmmo
                local ammoLink = SafeGetInventoryLink(ammoSlot)
                local ammoName = ammoLink and ns.GetItemInfoSafe(ammoLink) or "Equipped Ammo"
                supplyList[#supplyList + 1] = {
                    invSlot = ammoSlot,
                    link = ammoLink,
                    name = ammoName,
                    icon = SafeGetSlotTexture(ammoSlot) or "Interface\\Icons\\INV_Ammo_Arrow_02",
                    count = equippedAmmo,
                    tag = "EQUIPPED",
                }
            end
        end
    end

    return {
        hasHearth = hasHearth,
        hearthLoc = hearthLoc,
        potionCount = potionCount,
        bandageCount = bandageCount,
        foodCount = foodCount,
        waterCount = waterCount,
        supplyCount = supplyCount,
        freeNormal = freeNormal,
        totalNormal = totalNormal,
        bagList = bagList,
        medsList = medsList,
        foodWaterList = foodWaterList,
        supplyList = supplyList,
        travelList = travelList,
    }
end

local function EvaluateDurabilityAndGear()
    local lowest = 100
    local worstName = "None"
    local broken = 0
    local missingSlots = {}
    local duraList = {}
    local gearList = {}
    local duraSum = 0
    local duraCount = 0

    for i = 1, #ns.EQUIP_SLOTS do
        local slotDef = ns.EQUIP_SLOTS[i]
        local slotId = SafeGetSlotId(slotDef.slotName)
        if slotId then
            local link = SafeGetInventoryLink(slotId)
            local name, _, quality, iLevel, _, _, _, _, _, icon = link and ns.GetItemInfoSafe(link)
            local cur, maxVal = SafeGetDurability(slotId)
            local pct = nil

            if cur ~= nil and maxVal ~= nil and maxVal > 0 then
                pct = math_floor((cur / maxVal) * 100 + 0.5)
                duraSum = duraSum + pct
                duraCount = duraCount + 1
                if cur <= 0 then
                    broken = broken + 1
                end
                if pct < lowest then
                    lowest = pct
                    worstName = slotDef.label
                end
                duraList[#duraList + 1] = {
                    slotId = slotId,
                    slotLabel = slotDef.label,
                    link = link,
                    name = name or slotDef.label,
                    icon = icon or SafeGetSlotTexture(slotId) or "Interface\\Icons\\INV_Chest_Plate06",
                    cur = cur,
                    max = maxVal,
                    pct = pct,
                }
            end

            if slotDef.armorCore and not link then
                missingSlots[#missingSlots + 1] = slotDef.label
            end

            gearList[#gearList + 1] = {
                slotId = slotId,
                slotLabel = slotDef.label,
                armorCore = slotDef.armorCore and true or false,
                isEmpty = (link == nil),
                link = link,
                name = name or (link and "Equipped Item" or "Empty Slot"),
                icon = icon or SafeGetSlotTexture(slotId) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot",
                iLevel = iLevel,
                quality = quality or 1,
                cur = cur,
                max = maxVal,
                pct = pct,
            }
        end
    end

    table.sort(duraList, function(a, b)
        if a.pct ~= b.pct then return a.pct < b.pct end
        return a.slotLabel < b.slotLabel
    end)

    table.sort(gearList, function(a, b)
        if a.isEmpty ~= b.isEmpty then return a.isEmpty end
        if a.isEmpty and b.isEmpty and (a.armorCore ~= b.armorCore) then
            return a.armorCore
        end
        return a.slotId < b.slotId
    end)

    local avgPct = duraCount > 0 and math_floor((duraSum / duraCount) + 0.5) or 100
    return lowest, worstName, broken, missingSlots, duraList, gearList, avgPct
end

local function WeightForStatus(status, weight)
    if status == "OK" then return weight end
    if status == "WARN" then return weight * 0.5 end
    return 0
end

function Prep:Evaluate()
    local _, classFile = ns.GetPlayerClassSafe()
    local level = ns.UnitLevelSafe("player") or 1
    local minDura = (ns.GetSetting and ns.GetSetting("prepMinDurability")) or 60
    local minBags = (ns.GetSetting and ns.GetSetting("prepMinFreeBags")) or 8

    local rawRule = ns.CLASS_SUPPLY_RULES and ns.CLASS_SUPPLY_RULES[classFile]
    local activeRule = (rawRule and level >= (rawRule.minLevel or 1)) and rawRule or nil

    local scan = ScanBagConsumablesAndSupplies(activeRule, classFile)
    local lowestDura, worstSlot, brokenCount, missingGear, duraList, gearList, avgDuraPct = EvaluateDurabilityAndGear()

    local bagFree = scan.freeNormal
    local bagTotal = scan.totalNormal
    if ns.Merchant and type(ns.Merchant.GetBagStats) == "function" then
        local mStats = ns.Merchant:GetBagStats()
        if mStats and (mStats.totalNormalSlots or 0) > 0 then
            bagFree = mStats.freeNormalSlots or bagFree
            bagTotal = mStats.totalNormalSlots or bagTotal
        end
    end

    local hearthBind = SafeGetBindLocation()
    local hearthCd = SafeGetItemCooldown(HEARTHSTONE_ID)

    local checks = {}

    -- 1. Armor Durability (25 pts)
    local duraStatus = "OK"
    if brokenCount > 0 or lowestDura < 30 then
        duraStatus = "CRIT"
    elseif lowestDura < minDura then
        duraStatus = "WARN"
    end
    local duraDetail = brokenCount > 0
        and string_format("%d broken! Lowest: %d%% (%s)", brokenCount, lowestDura, worstSlot)
        or string_format("Lowest: %d%% (%s) | Target >= %d%%", lowestDura, worstSlot, minDura)
    checks[#checks + 1] = {
        key = "DURABILITY",
        label = "Armor Durability",
        status = duraStatus,
        detail = duraDetail,
        value = lowestDura,
        target = minDura,
        weight = 25,
        icon = "Interface\\Icons\\Trade_BlackSmithing",
    }

    -- 2. Bag Space (20 pts)
    local bagStatus = "OK"
    if bagFree < math_max(2, math_floor(minBags * 0.5)) then
        bagStatus = "CRIT"
    elseif bagFree < minBags then
        bagStatus = "WARN"
    end
    checks[#checks + 1] = {
        key = "BAGS",
        label = "Bag Space",
        status = bagStatus,
        detail = string_format("%d / %d free normal slots (Target >= %d)", bagFree, bagTotal, minBags),
        value = bagFree,
        target = minBags,
        weight = 20,
        icon = "Interface\\Icons\\INV_Misc_Bag_08",
    }

    -- 3. Hearthstone & Bind (5 pts)
    local hearthStatus = scan.hasHearth and "OK" or "WARN"
    local hearthDetail
    if scan.hasHearth then
        local cdText = (hearthCd > 0) and ("CD " .. ns.FormatDuration(hearthCd)) or "Ready"
        hearthDetail = string_format("Bind: %s (%s)", hearthBind, cdText)
    else
        hearthDetail = string_format("Missing Hearthstone! Bind: %s", hearthBind)
    end
    checks[#checks + 1] = {
        key = "HEARTH",
        label = "Hearthstone & Bind",
        status = hearthStatus,
        detail = hearthDetail,
        value = scan.hasHearth and 1 or 0,
        target = 1,
        weight = 5,
        icon = "Interface\\Icons\\INV_Misc_Rune_01",
    }

    -- 4. Potions & Bandages (10 pts)
    local medTotal = scan.potionCount + scan.bandageCount
    local medStatus = "OK"
    if medTotal == 0 then
        medStatus = (level >= 10) and "CRIT" or "WARN"
    elseif medTotal < 5 then
        medStatus = "WARN"
    end
    checks[#checks + 1] = {
        key = "MEDS",
        label = "Potions & Bandages",
        status = medStatus,
        detail = string_format("%d Potions, %d Bandages", scan.potionCount, scan.bandageCount),
        value = medTotal,
        target = 5,
        weight = 10,
        icon = "Interface\\Icons\\INV_Potion_54",
    }

    -- 5. Food & Water (10 pts)
    local isNonMana = ns.NON_MANA_CLASSES and ns.NON_MANA_CLASSES[classFile]
    local fwStatus = "OK"
    local fwDetail
    if isNonMana then
        if scan.foodCount == 0 then
            fwStatus = "WARN"
        elseif scan.foodCount < 5 then
            fwStatus = "WARN"
        end
        fwDetail = string_format("%d Food (Water skipped for %s)", scan.foodCount, classFile)
    else
        if scan.foodCount == 0 and scan.waterCount == 0 then
            fwStatus = "CRIT"
        elseif scan.foodCount < 3 or scan.waterCount < 3 then
            fwStatus = "WARN"
        end
        fwDetail = string_format("%d Food, %d Water", scan.foodCount, scan.waterCount)
    end
    checks[#checks + 1] = {
        key = "FOODWATER",
        label = "Food & Water",
        status = fwStatus,
        detail = fwDetail,
        value = scan.foodCount + scan.waterCount,
        target = isNonMana and 5 or 6,
        weight = 10,
        icon = "Interface\\Icons\\INV_Drink_07",
    }

    -- 6. Class Supplies (10 pts)
    local supStatus = "OK"
    local supLabel = rawRule and rawRule.label or "Class Supplies"
    local supIcon = (rawRule and rawRule.icon) or "Interface\\Icons\\INV_Misc_Rune_06"
    local supDetail = "No class reagents required"
    local supVal = 1
    local supTarget = 1

    if activeRule then
        supVal = scan.supplyCount
        supTarget = activeRule.minCount or 1
        if supVal == 0 then
            supStatus = "CRIT"
        elseif supVal < supTarget then
            supStatus = "WARN"
        end
        supDetail = string_format("%d / %d %s", supVal, supTarget, activeRule.label)
    elseif rawRule then
        supDetail = string_format("Unlocks at Lv %d (%s)", rawRule.minLevel or 1, rawRule.label)
    end

    checks[#checks + 1] = {
        key = "SUPPLIES",
        label = supLabel,
        status = supStatus,
        detail = supDetail,
        value = supVal,
        target = supTarget,
        weight = 10,
        icon = supIcon,
    }

    -- 7. Gear Sanity (20 pts)
    local gearStatus = "OK"
    local gearDetail = "All core armor & weapon slots equipped"
    if #missingGear >= 2 then
        gearStatus = "CRIT"
        gearDetail = "Missing: " .. table.concat(missingGear, ", ")
    elseif #missingGear == 1 then
        gearStatus = "WARN"
        gearDetail = "Empty slot: " .. missingGear[1]
    end
    checks[#checks + 1] = {
        key = "GEAR",
        label = "Gear Sanity",
        status = gearStatus,
        detail = gearDetail,
        value = #missingGear,
        target = 0,
        weight = 20,
        icon = "Interface\\Icons\\INV_Chest_Plate06",
    }

    -- 8. Quest Item Clutter Audit
    if ns.QuestAudit and type(ns.QuestAudit.GetSummary) == "function" then
        local qs = ns.QuestAudit:GetSummary() or {}
        local leftovers = qs.leftoverCount or 0
        local outleveled = qs.outleveledCount or 0
        local starts = qs.startsCount or 0
        local totalQ = qs.total or 0
        local qStatus = "OK"
        local qDetail
        if leftovers > 0 or outleveled > 0 then
            qStatus = "WARN"
            local parts = {}
            if leftovers > 0 then
                parts[#parts + 1] = string_format("%d leftover", leftovers)
            end
            if outleveled > 0 then
                parts[#parts + 1] = string_format("%d out-leveled", outleveled)
            end
            qDetail = table.concat(parts, ", ") .. " quest item(s) in bags (check PREP > Quest Items)"
        elseif starts > 0 then
            qDetail = string_format("%d quest-starter item(s) ready in bags (%d total)", starts, totalQ)
        elseif totalQ > 0 then
            qDetail = string_format("All %d quest item(s) active or reusable keys", totalQ)
        else
            qDetail = "No quest item clutter in bags"
        end
        checks[#checks + 1] = {
            key = "QUESTS",
            id = "quest_items",
            label = "Quest Item Clutter",
            status = qStatus,
            detail = qDetail,
            value = leftovers + outleveled,
            target = 0,
            weight = 10,
            icon = "Interface\\Icons\\INV_Misc_Note_01",
        }
    end

    -- 9. ForeverDungeonJournal Dungeon Quests Check (when inside a dungeon)
    local dungeonInfo = nil
    if ns.Integrations and type(ns.Integrations.GetCurrentDungeonInfo) == "function" then
        dungeonInfo = ns.Integrations:GetCurrentDungeonInfo()
        if dungeonInfo then
            local dStatus = (dungeonInfo.missingCount > 0) and "WARN" or "OK"
            local dDetail = string_format("%s: %d active, %d done, %d missing quest(s)",
                dungeonInfo.name or "Dungeon",
                dungeonInfo.activeCount or 0,
                dungeonInfo.doneCount or 0,
                dungeonInfo.missingCount or 0)
            checks[#checks + 1] = {
                key = "DUNGEON",
                id = "dungeon_quests",
                label = "Dungeon Quests (FDJ)",
                status = dStatus,
                detail = dDetail,
                value = dungeonInfo.activeCount + dungeonInfo.doneCount,
                target = #(dungeonInfo.quests or {}),
                weight = 10,
                icon = dungeonInfo.icon or "Interface\\Icons\\INV_Misc_Book_09",
            }
        end
    end

    local earned = 0
    local maxScore = 0
    local hasCrit = false
    local hasWarn = false

    for i = 1, #checks do
        local c = checks[i]
        maxScore = maxScore + c.weight
        earned = earned + WeightForStatus(c.status, c.weight)
        if c.status == "CRIT" then
            hasCrit = true
        elseif c.status == "WARN" then
            hasWarn = true
        end
    end

    local score = maxScore > 0 and math_floor((earned / maxScore) * 100 + 0.5) or 100
    local status = "READY"
    if hasCrit or score < 55 then
        status = "CRITICAL"
    elseif hasWarn or score < 85 then
        status = "WARN"
    end

    lastReport = {
        score = score,
        status = status,
        checks = checks,
        details = {
            durability = { items = duraList, avgPct = avgDuraPct, lowestPct = lowestDura, brokenCount = brokenCount },
            bags = scan.bagList,
            hearth = {
                hasHearth = scan.hasHearth,
                hearthLoc = scan.hearthLoc,
                bind = hearthBind,
                cd = hearthCd,
                travelItems = scan.travelList,
            },
            meds = scan.medsList,
            foodWater = scan.foodWaterList,
            supplies = {
                ruleLabel = supLabel,
                count = supVal,
                target = supTarget,
                classFile = classFile,
                hasRule = (rawRule ~= nil),
                items = scan.supplyList,
            },
            gear = gearList,
            dungeon = dungeonInfo,
        },
        lowestDurability = lowestDura,
        worstSlotName = worstSlot,
        brokenCount = brokenCount,
        hearthBind = hearthBind,
        hearthCd = hearthCd,
        evaluatedAt = ns.Now(),
    }

    ns.Emit("PREP_UPDATED", lastReport)
    return lastReport
end

function Prep:GetReport()
    return lastReport
end

local function CheckCityPrepReminder()
    local report = Prep:Evaluate()
    if not SafeIsResting() then return end
    if ns.GetSetting and not ns.GetSetting("cityPrepReminder") then return end
    if report.score >= 80 then return end

    local zone = SafeGetZone()
    local now = ns.Now()
    local prev = lastReminderByZone[zone] or 0
    if (now - prev) < REMINDER_COOLDOWN_SEC then
        return
    end
    lastReminderByZone[zone] = now

    ns.Emit("CALLOUT", {
        kind = "PREP",
        title = "PREP CHECK NEEDED!",
        subtitle = string_format("Readiness %d%% (%s) in %s", report.score, report.status, zone),
        color = ns.COLORS.ORANGE,
        icon = ns.MEDIA.ICON,
        sound = "PREP_WARN",
        duration = 4.2,
    })

    if ns.Sound then
        ns.Sound:Play("PREP_WARN")
    end
end

function Prep:Init()
    if initialized then return end
    initialized = true

    ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        Prep:Evaluate()
    end)
    ns.RegisterEvent("UPDATE_INVENTORY_DURABILITY", function()
        Prep:Evaluate()
    end)
    ns.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function()
        Prep:Evaluate()
    end)
    ns.RegisterEvent("BAG_UPDATE_DELAYED", function()
        Prep:Evaluate()
    end)
    ns.RegisterEvent("PLAYER_UPDATE_RESTING", CheckCityPrepReminder)
    ns.RegisterEvent("ZONE_CHANGED_NEW_AREA", CheckCityPrepReminder)
    ns.On("SETTINGS_CHANGED", function(key)
        if key == "prepMinDurability" or key == "prepMinFreeBags" then
            Prep:Evaluate()
        end
    end)
    ns.On("QUEST_AUDIT_UPDATED", function()
        Prep:Evaluate()
    end)
end
