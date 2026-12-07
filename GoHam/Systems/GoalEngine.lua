-- =========================================================================
-- Systems/GoalEngine.lua
-- Persistent Farm Goals (Gold, Item, Level, Reputation, Kills) + Live ETA
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local Goals = {}
ns.Goals = Goals

local math_floor = math.floor
local math_max = math.max

local VALID_KINDS = {
    GOLD  = true,
    ITEM  = true,
    LEVEL = true,
    REP   = true,
    KILLS = true,
}

local DEFAULT_ICONS = {
    GOLD  = "Interface\\Icons\\INV_Misc_Coin_02",
    ITEM  = "Interface\\Icons\\INV_Misc_Bag_08",
    LEVEL = "Interface\\Icons\\Spell_Holy_BlessedRecovery",
    REP   = "Interface\\Icons\\Achievement_Reputation_01",
    KILLS = "Interface\\Icons\\Ability_Warrior_Rampage",
}

local initialized = false
local idSeq = 0

local function EnsureGoalsTable()
    if ns.db then
        if type(ns.db.goals) ~= "table" then
            ns.db.goals = {}
        end
        return ns.db.goals
    end
    return {}
end

local function NextGoalId()
    idSeq = idSeq + 1
    return string.format("goal_%d_%d", ns.Now(), idSeq)
end

local function ScanBagsItemCount(itemID)
    itemID = ns.PlainNumber(itemID) or tonumber(itemID)
    if not itemID then return 0 end

    local total = 0
    for bag = 0, 4 do
        local slots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, slots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID == itemID then
                total = total + (info.stackCount or 1)
            end
        end
    end
    return total
end

local function GetCurrentItemCountSafe(itemID)
    if ns.Alts and type(ns.Alts.GetCurrentItemCount) == "function" then
        local ok, count = pcall(ns.Alts.GetCurrentItemCount, ns.Alts, itemID)
        count = ok and (ns.PlainNumber(count) or tonumber(count))
        if count then
            return count
        end
    end
    return ScanBagsItemCount(itemID)
end

local function ResolveItemInput(raw)
    raw = ns.Plain(raw)
    if not raw then return nil end

    if type(raw) == "number" then
        local id = math_floor(raw)
        if id > 0 then
            local name, link, _, _, _, _, _, _, _, icon = ns.GetItemInfoSafe(id)
            return id, name, link, icon or ns.GetItemIconSafe(id)
        end
        return nil
    end

    if type(raw) ~= "string" then
        return nil
    end

    local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
    if trimmed == "" then return nil end

    local num = tonumber(trimmed)
    if num and num > 0 then
        local id = math_floor(num)
        local name, link, _, _, _, _, _, _, _, icon = ns.GetItemInfoSafe(id)
        return id, name, link, icon or ns.GetItemIconSafe(id)
    end

    local linkID = tonumber(string.match(trimmed, "Hitem:(%d+)"))
    if linkID and linkID > 0 then
        local name, link, _, _, _, _, _, _, _, icon = ns.GetItemInfoSafe(trimmed)
        return linkID, name, link or trimmed, icon or ns.GetItemIconSafe(linkID)
    end

    local instantID, _, _, _, instantIcon = ns.GetItemInstantSafe(trimmed)
    if instantID and instantID > 0 then
        local name, link, _, _, _, _, _, _, _, icon = ns.GetItemInfoSafe(instantID)
        return instantID, name, link, icon or instantIcon or ns.GetItemIconSafe(instantID)
    end

    local infoName, infoLink, _, _, _, _, _, _, _, infoIcon = ns.GetItemInfoSafe(trimmed)
    if infoName and infoLink then
        local id = tonumber(string.match(infoLink, "Hitem:(%d+)"))
        if id and id > 0 then
            return id, infoName, infoLink, infoIcon or ns.GetItemIconSafe(id)
        end
    end

    -- Fallback: match item name inside player's bags (case-insensitive)
    local queryLower = string.lower(trimmed)
    local partialMatch = nil
    for bag = 0, 4 do
        local slots = ns.GetContainerNumSlotsSafe(bag)
        for slot = 1, slots do
            local info = ns.GetContainerItemInfoSafe(bag, slot)
            if info and info.itemID then
                local bName, bLink, _, _, _, _, _, _, _, bIcon = ns.GetItemInfoSafe(info.link or info.itemID)
                if bName then
                    local lowerName = string.lower(bName)
                    if lowerName == queryLower then
                        return info.itemID, bName, bLink or info.link, bIcon or info.icon or ns.GetItemIconSafe(info.itemID)
                    elseif not partialMatch and string.find(lowerName, queryLower, 1, true) then
                        partialMatch = {
                            id = info.itemID,
                            name = bName,
                            link = bLink or info.link,
                            icon = bIcon or info.icon or ns.GetItemIconSafe(info.itemID),
                        }
                    end
                end
            end
        end
    end

    if partialMatch then
        return partialMatch.id, partialMatch.name, partialMatch.link, partialMatch.icon
    end

    return nil
end

local function EnsureValidPin(goals)
    if #goals == 0 then
        if ns.charDb then
            ns.charDb.lastPinnedGoal = nil
        end
        return nil
    end

    local pinnedId = ns.charDb and ns.charDb.lastPinnedGoal
    if pinnedId then
        for i = 1, #goals do
            if goals[i].id == pinnedId then
                return pinnedId
            end
        end
    end

    local firstId = goals[1].id
    if ns.charDb then
        ns.charDb.lastPinnedGoal = firstId
    end
    return firstId
end

local function EvaluateSingleGoal(goal, metrics, pinnedId)
    local kind = goal.kind or "GOLD"
    local target = math_max(1, tonumber(goal.target) or 1)
    local current = 0
    local pct = 0
    local etaSeconds = nil
    local detailText = ""

    if kind == "GOLD" then
        local moneyCopper = ns.GetMoneySafe()
        local targetCopper = target * 10000
        current = math_floor(moneyCopper / 10000)
        pct = ns.Clamp(moneyCopper / targetCopper, 0, 1)
        if moneyCopper < targetCopper and metrics.goldPerHour and metrics.goldPerHour > 0 then
            etaSeconds = ((targetCopper - moneyCopper) / metrics.goldPerHour) * 3600
        end
        detailText = string.format("%s / %s", ns.FormatMoneyShort(moneyCopper), ns.FormatMoneyShort(targetCopper))

    elseif kind == "ITEM" then
        local itemID = tonumber(goal.itemID)
        current = itemID and GetCurrentItemCountSafe(itemID) or 0
        pct = ns.Clamp(current / target, 0, 1)
        if current < target and itemID and ns.Session and ns.Session.GetItemSessionCount then
            local looted = ns.Session:GetItemSessionCount(itemID)
            if looted > 0 and metrics.activeSeconds and metrics.activeSeconds > 0 then
                local ratePerSec = looted / metrics.activeSeconds
                if ratePerSec > 0 then
                    etaSeconds = (target - current) / ratePerSec
                end
            end
        end
        local itemLabel = goal.itemName or goal.title or "Item"
        local squadCount = 0
        local squadExtra = ""
        if itemID and ns.Integrations and type(ns.Integrations.GetSquadItemCount) == "function" then
            squadCount = ns.Integrations:GetSquadItemCount(itemID)
            if squadCount > 0 then
                squadExtra = string.format(" (+%s Squad)", ns.FormatNumber(squadCount))
            end
        end
        goal.squadCount = squadCount
        detailText = string.format("%s: %s / %s%s", itemLabel, ns.FormatNumber(current), ns.FormatNumber(target), squadExtra)

    elseif kind == "LEVEL" then
        local curLevel = ns.UnitLevelSafe("player") or 1
        current = curLevel
        if curLevel >= target then
            pct = 1
        else
            local xpFrac = 0
            if metrics.xpMax and metrics.xpMax > 0 then
                xpFrac = ns.Clamp((metrics.xpCur or 0) / metrics.xpMax, 0, 1)
            end
            local baseLevel = tonumber(goal.startLevel) or curLevel
            if baseLevel >= target or baseLevel > curLevel then
                baseLevel = curLevel
            end
            local span = math_max(1, target - baseLevel)
            pct = ns.Clamp(((curLevel + xpFrac) - baseLevel) / span, 0, 0.999)

            if target == (curLevel + 1) then
                etaSeconds = metrics.etaToDing
            elseif metrics.xpPerHour and metrics.xpPerHour > 0 and metrics.xpMax and metrics.xpMax > 0 then
                -- Estimate remaining XP on current level plus approximate full levels
                local curRem = math_max(0, metrics.xpMax - (metrics.xpCur or 0))
                local extraLevels = math_max(0, target - (curLevel + 1))
                local totalApproxXP = curRem + (extraLevels * metrics.xpMax)
                etaSeconds = (totalApproxXP / metrics.xpPerHour) * 3600
            end
        end
        if curLevel < target and metrics.xpMax and metrics.xpMax > 0 then
            local xpPct = math_floor(ns.Clamp((metrics.xpCur or 0) / metrics.xpMax, 0, 1) * 100)
            detailText = string.format("Level %d (%d%%) / %d", curLevel, xpPct, target)
        else
            detailText = string.format("Level %d / %d", curLevel, target)
        end

    elseif kind == "REP" then
        local wf = ns.GetWatchedFactionSafe()
        if target <= 8 and target >= 2 then
            current = wf and wf.standingID or 1
            pct = ns.Clamp(current / target, 0, 1)
            if wf then
                local curLabel = ns.STANDING_LABELS[current] or tostring(current)
                local tgtLabel = ns.STANDING_LABELS[target] or tostring(target)
                detailText = string.format("%s: %s / %s", wf.name, curLabel, tgtLabel)
            else
                detailText = "Watch a faction in Reputation tab"
            end
        else
            if wf then
                current = math_max(0, (wf.curVal or 0) - (wf.minVal or 0))
                local standLabel = ns.STANDING_LABELS[wf.standingID] or ""
                detailText = string.format("%s (%s): %s / %s", wf.name, standLabel, ns.FormatNumber(current), ns.FormatNumber(target))
            else
                current = metrics.repGained or 0
                detailText = string.format("Session Rep: %s / %s", ns.FormatNumber(current), ns.FormatNumber(target))
            end
            pct = ns.Clamp(current / target, 0, 1)
            if current < target and metrics.repPerHour and metrics.repPerHour > 0 then
                etaSeconds = ((target - current) / metrics.repPerHour) * 3600
            end
        end

    elseif kind == "KILLS" then
        current = metrics.kills or 0
        pct = ns.Clamp(current / target, 0, 1)
        if current < target and metrics.killsPerHour and metrics.killsPerHour > 0 then
            etaSeconds = ((target - current) / metrics.killsPerHour) * 3600
        end
        detailText = string.format("%s / %s kills", ns.FormatNumber(current), ns.FormatNumber(target))
    end

    local isComplete = (current >= target)
    local changed = (goal.current ~= current) or (goal.detailText ~= detailText) or (goal.pinned ~= (goal.id == pinnedId))

    goal.current = current
    goal.target = target
    goal.pct = pct
    goal.etaSeconds = etaSeconds
    goal.detailText = detailText
    goal.isComplete = isComplete
    goal.pinned = (goal.id == pinnedId)

    local newlyCompleted = false
    if isComplete and not goal.completedAt then
        goal.completedAt = ns.Now()
        newlyCompleted = true
        changed = true
    end

    return changed, newlyCompleted
end

function Goals:Init()
    if initialized then return end
    initialized = true

    local goals = EnsureGoalsTable()
    if #goals == 0 then
        local curLevel = ns.UnitLevelSafe("player") or 1
        if curLevel < 60 then
            self:AddGoal({
                kind = "LEVEL",
                target = curLevel + 1,
                title = string.format("Reach Level %d", curLevel + 1),
            })
        else
            self:AddGoal({
                kind = "GOLD",
                target = 50,
                title = "Reach 50g",
            })
        end
    else
        EnsureValidPin(goals)
        self:Evaluate()
    end

    ns.On("SESSION_UPDATED", function()
        self:Evaluate()
    end)

    ns.RegisterEvent("BAG_UPDATE", function()
        self:Evaluate()
    end)

    ns.RegisterEvent("PLAYER_MONEY", function()
        self:Evaluate()
    end)

    ns.RegisterEvent("PLAYER_XP_UPDATE", function()
        self:Evaluate()
    end)

    ns.RegisterEvent("PLAYER_LEVEL_UP", function()
        self:Evaluate()
    end)

    ns.RegisterEvent("UPDATE_FACTION", function()
        self:Evaluate()
    end)
end

function Goals:AddGoal(def)
    if type(def) ~= "table" then
        return nil, "Invalid goal definition"
    end

    local kind = string.upper(tostring(def.kind or "GOLD"))
    if not VALID_KINDS[kind] then
        return nil, "Unsupported goal kind"
    end

    local target = math_floor(tonumber(def.target) or 0)
    if target < 1 then
        return nil, "Target must be at least 1"
    end

    local goals = EnsureGoalsTable()
    local curLevel = ns.UnitLevelSafe("player") or 1
    local title = ns.PlainString(def.title)
    if title then
        title = string.match(title, "^%s*(.-)%s*$")
    end

    local itemID, itemName, itemLink, itemIcon = nil, nil, nil, nil
    if kind == "ITEM" then
        local rawItem = def.itemID or def.item or def.itemText or def.query or def.name
        itemID, itemName, itemLink, itemIcon = ResolveItemInput(rawItem)
        if not itemID then
            return nil, "Could not resolve item (enter item ID, link, or bag item name)"
        end
        itemName = itemName or ("Item #" .. tostring(itemID))
        if not title or title == "" then
            title = string.format("Collect %dx %s", target, itemName)
        end
    elseif kind == "GOLD" then
        if not title or title == "" then
            title = string.format("Reach %sg", ns.FormatNumber(target))
        end
    elseif kind == "LEVEL" then
        if not title or title == "" then
            title = string.format("Reach Level %d", target)
        end
    elseif kind == "REP" then
        local wf = ns.GetWatchedFactionSafe()
        local fName = ns.PlainString(def.factionName) or (wf and wf.name) or "Watched Faction"
        if not title or title == "" then
            if target <= 8 and target >= 2 then
                title = string.format("%s: %s", fName, ns.STANDING_LABELS[target] or "Standing")
            else
                title = string.format("%s: %s Rep", fName, ns.FormatNumber(target))
            end
        end
    elseif kind == "KILLS" then
        if not title or title == "" then
            title = string.format("Slay %s Enemies", ns.FormatNumber(target))
        end
    end

    local goal = {
        id = NextGoalId(),
        kind = kind,
        title = title,
        target = target,
        itemID = itemID,
        itemName = itemName,
        itemLink = itemLink,
        icon = itemIcon or DEFAULT_ICONS[kind] or ns.MEDIA.ICON,
        startLevel = (kind == "LEVEL") and curLevel or nil,
        createdAt = ns.Now(),
        completedAt = nil,
    }

    goals[#goals + 1] = goal

    if #goals == 1 or not EnsureValidPin(goals) then
        if ns.charDb then
            ns.charDb.lastPinnedGoal = goal.id
        end
    end

    self:Evaluate()
    ns.Emit("GOALS_UPDATED")
    return goal
end

function Goals:RemoveGoal(goalId)
    if not goalId then return false end
    local goals = EnsureGoalsTable()
    local removed = false

    for i = #goals, 1, -1 do
        if goals[i].id == goalId then
            table.remove(goals, i)
            removed = true
            break
        end
    end

    if not removed then return false end

    if ns.charDb and ns.charDb.lastPinnedGoal == goalId then
        ns.charDb.lastPinnedGoal = goals[1] and goals[1].id or nil
    else
        EnsureValidPin(goals)
    end

    self:Evaluate()
    ns.Emit("GOALS_UPDATED")
    return true
end

function Goals:SetPinned(goalId)
    local goals = EnsureGoalsTable()
    local found = false
    for i = 1, #goals do
        if goals[i].id == goalId then
            found = true
            break
        end
    end
    if not found then return false end

    if ns.charDb then
        ns.charDb.lastPinnedGoal = goalId
    end
    self:Evaluate()
    ns.Emit("GOALS_UPDATED")
    return true
end

function Goals:GetGoals()
    local goals = EnsureGoalsTable()
    return goals
end

function Goals:GetPinned()
    local goals = EnsureGoalsTable()
    if #goals == 0 then return nil end
    local pinnedId = EnsureValidPin(goals)
    for i = 1, #goals do
        if goals[i].id == pinnedId then
            return goals[i]
        end
    end
    return goals[1]
end

function Goals:Evaluate()
    local goals = EnsureGoalsTable()
    local pinnedId = EnsureValidPin(goals)
    local metrics = (ns.Session and ns.Session.GetMetrics) and ns.Session:GetMetrics() or {}

    local anyChanged = false
    for i = 1, #goals do
        local g = goals[i]
        local changed, newlyCompleted = EvaluateSingleGoal(g, metrics, pinnedId)
        if changed then
            anyChanged = true
        end
        if newlyCompleted then
            if ns.Sound then
                ns.Sound:Play("GOAL_DONE")
            end
            ns.Emit("GOAL_COMPLETED", g)
            ns.Emit("CALLOUT", {
                kind = "GOAL COMPLETE",
                title = g.title or "Farm Goal Complete!",
                subtitle = g.detailText or "",
                color = ns.COLORS.GREEN,
                icon = g.icon or ns.MEDIA.EMBLEM,
                duration = 3.2,
            })
        end
    end

    if anyChanged then
        ns.Emit("GOALS_UPDATED")
    end

    return goals
end
