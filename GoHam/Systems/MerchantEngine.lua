-- =========================================================================
-- Systems/MerchantEngine.lua
-- Smart Merchant Quick-Bar, Auto-Repair, Safe Auto-Sell Greys & Bag Scanner
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Merchant = {}
ns.Merchant = Merchant

local math_floor = math.floor
local math_max = math.max
local table_sort = table.sort
local string_format = string.format

local HEARTHSTONE_ID = 6948
local QUEST_CLASS_ID = 12
local BUYBACK_CAP_STACKS = 12

local initialized = false
local quickBar = nil
local lastStats = {
    freeNormalSlots = 0,
    totalNormalSlots = 0,
    specialSlots = 0,
    greyCount = 0,
    greyStacks = 0,
    greyValueCopper = 0,
    totalBagVendorCopper = 0,
    cheapestStacks = {},
}

local function SortCheapest(a, b)
    if a.stackValue ~= b.stackValue then
        return a.stackValue < b.stackValue
    end
    if a.itemID ~= b.itemID then
        return a.itemID < b.itemID
    end
    if a.bag ~= b.bag then
        return a.bag < b.bag
    end
    return a.slot < b.slot
end

local function SortProtected(a, b)
    if a.name ~= b.name then
        return a.name < b.name
    end
    return a.itemID < b.itemID
end

local function SafeCanMerchantRepair()
    if type(CanMerchantRepair) ~= "function" then return false end
    local ok, canRepair = pcall(CanMerchantRepair)
    return ok and (ns.PlainBool(canRepair) == true)
end

local function SafeGetRepairAllCost()
    if type(GetRepairAllCost) ~= "function" then return 0, false end
    local ok, cost, canRepair = pcall(GetRepairAllCost)
    if not ok then return 0, false end
    return ns.PlainNumber(cost) or 0, (ns.PlainBool(canRepair) == true)
end

local function SafeCanGuildBankRepair()
    if type(CanGuildBankRepair) ~= "function" then return false end
    local ok, canGuild = pcall(CanGuildBankRepair)
    return ok and (ns.PlainBool(canGuild) == true)
end

local function SafeGetGuildWithdrawBudget()
    local withdraw = nil
    if type(GetGuildBankWithdrawMoney) == "function" then
        local ok, w = pcall(GetGuildBankWithdrawMoney)
        withdraw = ok and ns.PlainNumber(w)
    end
    local bankMoney = nil
    if type(GetGuildBankMoney) == "function" then
        local ok, m = pcall(GetGuildBankMoney)
        bankMoney = ok and ns.PlainNumber(m)
    end
    return withdraw, bankMoney
end

local function CanGuildAfford(cost)
    if cost <= 0 then return false end
    if not SafeCanGuildBankRepair() then return false end
    local withdraw, bankMoney = SafeGetGuildWithdrawBudget()
    if withdraw ~= nil and withdraw >= 0 and withdraw < cost then
        return false
    end
    if bankMoney ~= nil and bankMoney < cost then
        return false
    end
    return true
end

local function IsExternallyProtected(itemID, query, itemName)
    if not ns.Integrations then return false end
    if type(ns.Integrations.IsFLBUpgrade) == "function" and ns.Integrations:IsFLBUpgrade(query or itemID) then
        return true
    end
    if type(ns.Integrations.CheckLibraryBook) == "function" then
        local isLib, isDone = ns.Integrations:CheckLibraryBook(itemID, nil)
        if isLib and not isDone then
            return true
        end
    end
    if type(ns.Integrations.IsOnSquadWishlist) == "function" and ns.Integrations:IsOnSquadWishlist(itemID) then
        return true
    end
    if type(ns.Integrations.IsNeededByZygor) == "function" and ns.Integrations:IsNeededByZygor(itemID, itemName) then
        return true
    end
    return false
end

function Merchant:IsProtected(itemID)
    itemID = ns.PlainNumber(tonumber(itemID))
    if not itemID or itemID <= 0 then return false end
    local tbl = ns.db and ns.db.protectedItems
    if type(tbl) ~= "table" then return false end
    return tbl[itemID] ~= nil
end

function Merchant:ProtectItem(itemID, name)
    itemID = ns.PlainNumber(tonumber(itemID))
    if not itemID or itemID <= 0 then return false end
    if not ns.db then return false end
    if type(ns.db.protectedItems) ~= "table" then
        ns.db.protectedItems = {}
    end

    local resolvedName = ns.PlainString(name)
    if not resolvedName or resolvedName == "" then
        local itemName = ns.GetItemInfoSafe(itemID)
        resolvedName = itemName or ("Item #" .. tostring(itemID))
    end

    ns.db.protectedItems[itemID] = {
        itemID = itemID,
        name = resolvedName,
        addedAt = ns.Now(),
    }

    self:ScanBags()
    ns.Emit("DB_UPDATED")
    return true
end

function Merchant:UnprotectItem(itemID)
    itemID = ns.PlainNumber(tonumber(itemID))
    if not itemID or itemID <= 0 then return false end
    local tbl = ns.db and ns.db.protectedItems
    if type(tbl) ~= "table" or tbl[itemID] == nil then
        return false
    end
    tbl[itemID] = nil
    self:ScanBags()
    ns.Emit("DB_UPDATED")
    return true
end

function Merchant:GetProtectedList()
    local list = {}
    local tbl = ns.db and ns.db.protectedItems
    if type(tbl) ~= "table" then return list end

    for k, entry in pairs(tbl) do
        local itemID = ns.PlainNumber(tonumber(k))
        if itemID then
            local name
            local addedAt = 0
            if type(entry) == "table" then
                name = ns.PlainString(entry.name)
                addedAt = ns.PlainNumber(entry.addedAt) or 0
            end
            if not name or name == "" then
                name = ns.GetItemInfoSafe(itemID) or ("Item #" .. tostring(itemID))
            end
            list[#list + 1] = {
                itemID = itemID,
                name = name,
                icon = ns.GetItemIconSafe(itemID),
                addedAt = addedAt,
            }
        end
    end

    table_sort(list, SortProtected)
    return list
end

function Merchant:ScanBags()
    local freeNormal = 0
    local totalNormal = 0
    local specialSlots = 0
    local greyCount = 0
    local greyStacks = 0
    local greyValue = 0
    local totalVendor = 0
    local candidates = {}

    for bag = 0, 4 do
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        if numSlots > 0 then
            local freeSlots, bagType = ns.GetContainerFreeSlotsSafe(bag)
            if bagType == 0 then
                totalNormal = totalNormal + numSlots
                freeNormal = freeNormal + freeSlots
            else
                specialSlots = specialSlots + numSlots
            end

            for slot = 1, numSlots do
                local info = ns.GetContainerItemInfoSafe(bag, slot)
                if info and info.itemID then
                    local itemID = info.itemID
                    local count = math_max(1, info.stackCount or 1)
                    local query = info.link or itemID
                    local name, link, quality, _, _, _, _, _, _, icon, sellPrice, classID = ns.GetItemInfoSafe(query)

                    local q = quality
                    if q == nil then q = info.quality end
                    local unitPrice = sellPrice or 0
                    local isSellable = (not info.isNoValue) and (unitPrice > 0)
                    local stackValue = isSellable and (unitPrice * count) or 0
                    local isProtected = self:IsProtected(itemID)

                    if stackValue > 0 then
                        totalVendor = totalVendor + stackValue
                    end

                    local skipExternal = false
                    if isSellable and not isProtected and (q == 0 or q == 1) then
                        skipExternal = IsExternallyProtected(itemID, query, name)
                    end

                    if q == 0 and isSellable and not isProtected and not skipExternal then
                        greyCount = greyCount + count
                        greyStacks = greyStacks + 1
                        greyValue = greyValue + stackValue
                    end

                    if isSellable and not isProtected and not skipExternal and (q == 0 or q == 1)
                        and itemID ~= HEARTHSTONE_ID and classID ~= QUEST_CLASS_ID then
                        candidates[#candidates + 1] = {
                            bag = bag,
                            slot = slot,
                            itemID = itemID,
                            link = link or info.link,
                            name = name or ("Item #" .. tostring(itemID)),
                            icon = icon or info.icon or ns.GetItemIconSafe(itemID),
                            count = count,
                            quality = q,
                            stackValue = stackValue,
                        }
                    end
                end
            end
        end
    end

    table_sort(candidates, SortCheapest)

    lastStats = {
        freeNormalSlots = freeNormal,
        totalNormalSlots = totalNormal,
        specialSlots = specialSlots,
        greyCount = greyCount,
        greyStacks = greyStacks,
        greyValueCopper = greyValue,
        totalBagVendorCopper = totalVendor,
        cheapestStacks = candidates,
    }

    self:UpdateQuickBar()
    ns.Emit("MERCHANT_SCAN_UPDATED", lastStats)
    return lastStats
end

function Merchant:GetBagStats()
    return lastStats
end

function Merchant:RepairGear(isAuto)
    if not MerchantFrame or not MerchantFrame:IsShown() then
        if not isAuto then
            ns.Print("Visit a merchant to repair gear.")
        end
        return 0
    end

    if not SafeCanMerchantRepair() then
        if not isAuto then
            ns.Print("This merchant cannot repair gear.")
        end
        return 0
    end

    local cost, canRepair = SafeGetRepairAllCost()
    if not canRepair or cost <= 0 then
        if not isAuto then
            ns.Print("Gear is already at full durability.")
        end
        return 0
    end

    local useGuild = (ns.GetSetting and ns.GetSetting("guildRepair")) and CanGuildAfford(cost)
    local guildPaid = 0
    local personalPaid = 0

    if useGuild then
        pcall(RepairAllItems, true)
        guildPaid = cost
    else
        if ns.GetMoneySafe() < cost then
            ns.Print("Not enough gold to repair (" .. ns.FormatMoney(cost) .. ").")
            return 0
        end
        pcall(RepairAllItems)
        personalPaid = cost
    end

    local totalPaid = guildPaid + personalPaid
    if totalPaid <= 0 then
        return 0
    end

    if personalPaid > 0 and ns.Session and type(ns.Session.RecordExpense) == "function" then
        ns.Session:RecordExpense(personalPaid, "Repair")
    end

    if ns.Sound then
        ns.Sound:Play("REPAIR")
    end

    if guildPaid > 0 and personalPaid > 0 then
        ns.Print(string_format("Repaired gear: %s (Guild) + %s (Personal).", ns.FormatMoney(guildPaid), ns.FormatMoney(personalPaid)))
    elseif guildPaid > 0 then
        ns.Print(string_format("Repaired gear via Guild Bank for %s.", ns.FormatMoney(guildPaid)))
    else
        ns.Print(string_format("Repaired all gear for %s.", ns.FormatMoney(personalPaid)))
    end

    if ns.Suite then
        ns.Suite:Emit("REPAIR_EXECUTED", {
            cost = totalPaid,
            guildBank = (guildPaid > 0),
            source = "GoHam",
        })
    end

    self:UpdateQuickBar()
    return totalPaid
end

function Merchant:SellGreys(isAuto)
    if not MerchantFrame or not MerchantFrame:IsShown() then
        if not isAuto then
            ns.Print("Visit a merchant to sell grey items.")
        end
        return 0, 0
    end

    local useCap = ns.GetSetting and ns.GetSetting("buybackSafeLimit")
    local maxStacks = useCap and BUYBACK_CAP_STACKS or 999
    local soldStacks = 0
    local soldItems = 0
    local totalCopper = 0
    local hitCap = false

    for bag = 0, 4 do
        local numSlots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, numSlots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID and not info.isLocked and not info.isNoValue then
                local itemID = info.itemID
                if not self:IsProtected(itemID) then
                    local query = info.link or itemID
                    local name, _, quality, _, _, _, _, _, _, _, sellPrice = ns.GetItemInfoSafe(query)
                    local q = quality
                    if q == nil then q = info.quality end
                    local unitPrice = sellPrice or 0

                    if q == 0 and unitPrice > 0 and not IsExternallyProtected(itemID, query, name) then
                        if soldStacks >= maxStacks then
                            hitCap = true
                            break
                        end
                        if ns.UseContainerItemSafe(bag, slot) then
                            local count = math_max(1, info.stackCount or 1)
                            soldStacks = soldStacks + 1
                            soldItems = soldItems + count
                            totalCopper = totalCopper + (unitPrice * count)
                        end
                    end
                end
            end
        end
        if hitCap then
            break
        end
    end

    if soldStacks > 0 then
        if totalCopper > 0 and ns.Session and type(ns.Session.RecordVendorSale) == "function" then
            ns.Session:RecordVendorSale(totalCopper)
        end
        if ns.Sound then
            ns.Sound:Play("SELL_JUNK")
        end
        if hitCap then
            ns.Print(string_format("Sold %d grey stacks (%d items) for %s (12-stack buyback cap).", soldStacks, soldItems, ns.FormatMoney(totalCopper)))
        else
            ns.Print(string_format("Sold %d grey items (%d stacks) for %s.", soldItems, soldStacks, ns.FormatMoney(totalCopper)))
        end
        self:ScanBags()
    elseif not isAuto then
        ns.Print("No unprotected grey items to sell.")
    end

    return totalCopper, soldStacks
end

function Merchant:EnsureQuickBar()
    if quickBar then return quickBar end
    if not MerchantFrame then return nil end

    local bar = CreateFrame("Frame", "GoHamMerchantQuickBar", MerchantFrame, "BackdropTemplate")
    bar:SetHeight(42)
    bar:SetPoint("BOTTOMLEFT", MerchantFrame, "TOPLEFT", 0, 4)
    bar:SetPoint("BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", 0, 4)
    bar:SetFrameStrata("HIGH")
    if ns.UI and ns.UI.ApplyBackdrop then
        ns.UI.ApplyBackdrop(bar, "PANEL")
    end

    local accent = bar:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", bar, "TOPLEFT", 3, -3)
    accent:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -3, -3)
    accent:SetHeight(2)
    accent:SetTexture("Interface\\Buttons\\WHITE8X8")
    accent:SetVertexColor(1.0, 0.56, 0.12, 0.9)

    local brand = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    brand:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -7)
    brand:SetText("|cffff8811Go|r|cffffd140Ham!|r")
    bar.brand = brand

    local readout = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    readout:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 10, 7)
    readout:SetPoint("RIGHT", bar, "RIGHT", -186, 0)
    readout:SetJustifyH("LEFT")
    readout:SetWordWrap(false)
    bar.readout = readout

    local repairBtn = ns.UI.CreateButton(bar, 82, 26, "Repair", "SECONDARY", function()
        Merchant:RepairGear(false)
    end)
    repairBtn:SetPoint("RIGHT", bar, "RIGHT", -8, 0)
    bar.repairBtn = repairBtn

    local sellBtn = ns.UI.CreateButton(bar, 88, 26, "Sell Greys", "PRIMARY", function()
        Merchant:SellGreys(false)
    end)
    sellBtn:SetPoint("RIGHT", repairBtn, "LEFT", -6, 0)
    bar.sellBtn = sellBtn

    quickBar = bar
    return quickBar
end

function Merchant:UpdateQuickBar()
    if not quickBar or not MerchantFrame or not MerchantFrame:IsShown() then
        return
    end

    local stats = lastStats
    local greyVal = stats.greyValueCopper or 0
    local freeBags = stats.freeNormalSlots or 0
    local totalBags = stats.totalNormalSlots or 0
    local totalBagVal = stats.totalBagVendorCopper or 0

    local repairCost, canRepair = SafeGetRepairAllCost()
    local canMerchantRep = SafeCanMerchantRepair()

    if stats.greyStacks > 0 then
        quickBar.sellBtn:SetForgedEnabled(true)
        quickBar.sellBtn:SetLabel(string_format("Sell (%d)", stats.greyStacks))
    else
        quickBar.sellBtn:SetForgedEnabled(false)
        quickBar.sellBtn:SetLabel("Sell Greys")
    end

    if canMerchantRep and canRepair and repairCost > 0 then
        quickBar.repairBtn:SetForgedEnabled(true)
        quickBar.repairBtn:SetLabel("Repair")
    else
        quickBar.repairBtn:SetForgedEnabled(false)
        quickBar.repairBtn:SetLabel("Repaired")
    end

    local parts = {}
    if stats.greyStacks > 0 then
        parts[#parts + 1] = "Greys: " .. ns.FormatMoneyShort(greyVal)
    else
        parts[#parts + 1] = "Bag Val: " .. ns.FormatMoneyShort(totalBagVal)
    end
    if canMerchantRep and canRepair and repairCost > 0 then
        parts[#parts + 1] = "Rep: " .. ns.FormatMoneyShort(repairCost)
    end
    parts[#parts + 1] = string_format("Bags: %d/%d", freeBags, totalBags)

    quickBar.readout:SetText(table.concat(parts, "  |cff7a6e63||r "))
end

local function OnMerchantShow()
    Merchant:EnsureQuickBar()
    Merchant:ScanBags()

    if ns.GetSetting and ns.GetSetting("autoRepair")
        and not (ns.Suite and ns.Suite:IsFeatureOwnedByOther("merchant.autoRepair", "GoHam")) then
        Merchant:RepairGear(true)
    end
    if ns.GetSetting and ns.GetSetting("autoSellGreys")
        and not (ns.Suite and ns.Suite:IsFeatureOwnedByOther("merchant.autoSellGreys", "GoHam")) then
        Merchant:SellGreys(true)
    end

    Merchant:UpdateQuickBar()
end

function Merchant:Init()
    if initialized then return end
    initialized = true

    ns.RegisterEvent("MERCHANT_SHOW", OnMerchantShow)
    ns.RegisterEvent("MERCHANT_CLOSED", function()
        Merchant:ScanBags()
    end)
    ns.RegisterEvent("BAG_UPDATE_DELAYED", function()
        Merchant:ScanBags()
    end)
    ns.RegisterEvent("UPDATE_INVENTORY_DURABILITY", function()
        Merchant:UpdateQuickBar()
    end)
    ns.RegisterEvent("PLAYER_MONEY", function()
        Merchant:UpdateQuickBar()
    end)
    ns.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        Merchant:ScanBags()
    end)
end
