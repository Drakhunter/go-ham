-- =========================================================================
-- Core/Compat.lua
-- Secret-value guards, Lua 5.1 compatibility, formatting, and 1.60.1 wrappers
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local ADDON_NAME, ns = ...

ns.ADDON_NAME = ADDON_NAME

local issecret = issecretvalue
local pcall = pcall
local type = type
local tostring = tostring
local math_floor = math.floor
local math_max = math.max

function ns.Plain(v)
    if type(issecret) == "function" and issecret(v) then
        return nil
    end
    return v
end

function ns.PlainString(v)
    v = ns.Plain(v)
    if type(v) == "string" then
        return v
    end
    return nil
end

function ns.PlainNumber(v)
    v = ns.Plain(v)
    if type(v) == "number" then
        return v
    end
    return nil
end

function ns.PlainBool(v)
    v = ns.Plain(v)
    if type(v) == "boolean" then
        return v
    end
    return nil
end

function ns.SafeRegisterEvent(frame, event)
    if not frame or not frame.RegisterEvent then return false end
    local ok = pcall(frame.RegisterEvent, frame, event)
    return ok
end

function ns.Now()
    if GetServerTime then
        local ok, t = pcall(GetServerTime)
        t = ok and ns.PlainNumber(t)
        if t then return t end
    end
    return time()
end

function ns.Clock()
    if GetTime then
        local ok, t = pcall(GetTime)
        t = ok and ns.PlainNumber(t)
        if t then return t end
    end
    return 0
end

function ns.GetAddonVersion()
    local getter = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if type(getter) == "function" then
        local ok, v = pcall(getter, ADDON_NAME, "Version")
        v = ok and ns.PlainString(v)
        if v and v ~= "" then
            return v
        end
    end
    return "2.0.0"
end

function ns.GetSpellName(spellID)
    spellID = ns.PlainNumber(spellID)
    if not spellID then return nil end
    if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        info = ok and ns.Plain(info)
        if type(info) == "table" then
            return ns.PlainString(info.name)
        end
    end
    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, spellID)
        if ok then
            return ns.PlainString(name)
        end
    end
    return nil
end

function ns.GetUnitNameSafe(unit)
    if type(UnitName) ~= "function" then return nil end
    local ok, name = pcall(UnitName, unit)
    if ok then
        return ns.PlainString(name)
    end
    return nil
end

function ns.UnitLevelSafe(unit)
    if type(UnitLevel) ~= "function" then return nil end
    local ok, lvl = pcall(UnitLevel, unit)
    if ok then
        return ns.PlainNumber(lvl)
    end
    return nil
end

function ns.GetPlayerClassSafe()
    if type(UnitClass) ~= "function" then
        return "Adventurer", "WARRIOR"
    end
    local ok, loc, file = pcall(UnitClass, "player")
    if ok then
        return ns.PlainString(loc) or "Adventurer", ns.PlainString(file) or "WARRIOR"
    end
    return "Adventurer", "WARRIOR"
end

function ns.GetPlayerRealmChar()
    local realm = (type(GetRealmName) == "function" and ns.PlainString(select(2, pcall(GetRealmName)))) or "Forever"
    local name = ns.GetUnitNameSafe("player") or "Adventurer"
    return realm, name, name .. "-" .. realm
end

function ns.GetMoneySafe()
    if type(GetMoney) ~= "function" then return 0 end
    local ok, m = pcall(GetMoney)
    return (ok and ns.PlainNumber(m)) or 0
end

function ns.GetItemInfoSafe(item)
    item = ns.Plain(item)
    if not item then return nil end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(fn) ~= "function" then return nil end
    local ok, name, link, quality, iLevel, reqLevel, itemType, itemSubType, maxStack, equipLoc, icon, sellPrice, classID, subClassID = pcall(fn, item)
    if not ok then return nil end
    name = ns.PlainString(name)
    if not name then return nil end
    return name,
        ns.PlainString(link),
        ns.PlainNumber(quality),
        ns.PlainNumber(iLevel),
        ns.PlainNumber(reqLevel),
        ns.PlainString(itemType),
        ns.PlainString(itemSubType),
        ns.PlainNumber(maxStack),
        ns.PlainString(equipLoc),
        ns.Plain(icon),
        ns.PlainNumber(sellPrice),
        ns.PlainNumber(classID),
        ns.PlainNumber(subClassID)
end

function ns.GetItemInstantSafe(item)
    item = ns.Plain(item)
    if not item then return nil end
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(fn) ~= "function" then return nil end
    local ok, itemID, itemType, itemSubType, equipLoc, icon, classID, subClassID = pcall(fn, item)
    if not ok then return nil end
    itemID = ns.PlainNumber(itemID)
    if not itemID then return nil end
    return itemID,
        ns.PlainString(itemType),
        ns.PlainString(itemSubType),
        ns.PlainString(equipLoc),
        ns.Plain(icon),
        ns.PlainNumber(classID),
        ns.PlainNumber(subClassID)
end

function ns.GetItemIconSafe(itemID)
    itemID = ns.PlainNumber(itemID)
    if not itemID then return "Interface\\Icons\\INV_Misc_QuestionMark" end
    if C_Item and type(C_Item.GetItemIconByID) == "function" then
        local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
        icon = ok and ns.Plain(icon)
        if icon then return icon end
    end
    local _, _, _, _, icon = ns.GetItemInstantSafe(itemID)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.GetContainerNumSlotsSafe(bag)
    local fn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    if type(fn) ~= "function" then return 0 end
    local ok, n = pcall(fn, bag)
    return (ok and ns.PlainNumber(n)) or 0
end

function ns.GetContainerFreeSlotsSafe(bag)
    local fn = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if type(fn) ~= "function" then return 0, 0 end
    local ok, free, bagType = pcall(fn, bag)
    if not ok then return 0, 0 end
    return ns.PlainNumber(free) or 0, ns.PlainNumber(bagType) or 0
end

function ns.GetContainerItemInfoSafe(bag, slot)
    if C_Container and type(C_Container.GetContainerItemInfo) == "function" then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        info = ok and ns.Plain(info)
        if type(info) == "table" then
            return {
                itemID     = ns.PlainNumber(info.itemID),
                link       = ns.PlainString(info.hyperlink),
                icon       = ns.Plain(info.iconFileID),
                stackCount = ns.PlainNumber(info.stackCount) or 1,
                quality    = ns.PlainNumber(info.quality),
                isLocked   = ns.PlainBool(info.isLocked) or false,
                isNoValue  = ns.PlainBool(info.hasNoValue) or false,
            }
        end
        return nil
    end

    if type(GetContainerItemInfo) == "function" then
        local ok, icon, count, locked, quality, _, _, link, _, noValue, itemID = pcall(GetContainerItemInfo, bag, slot)
        if not ok or not icon then return nil end
        return {
            itemID     = ns.PlainNumber(itemID),
            link       = ns.PlainString(link),
            icon       = ns.Plain(icon),
            stackCount = ns.PlainNumber(count) or 1,
            quality    = ns.PlainNumber(quality),
            isLocked   = ns.PlainBool(locked) or false,
            isNoValue  = ns.PlainBool(noValue) or false,
        }
    end
    return nil
end

function ns.UseContainerItemSafe(bag, slot)
    local fn = (C_Container and C_Container.UseContainerItem) or UseContainerItem
    if type(fn) ~= "function" then return false end
    local ok = pcall(fn, bag, slot)
    return ok
end

function ns.GetWatchedFactionSafe()
    if C_Reputation and type(C_Reputation.GetWatchedFactionData) == "function" then
        local ok, data = pcall(C_Reputation.GetWatchedFactionData)
        data = ok and ns.Plain(data)
        if type(data) == "table" and ns.PlainString(data.name) then
            return {
                name       = ns.PlainString(data.name),
                standingID = ns.PlainNumber(data.reaction) or 4,
                minVal     = ns.PlainNumber(data.currentReactionThreshold) or 0,
                maxVal     = ns.PlainNumber(data.nextReactionThreshold) or 1,
                curVal     = ns.PlainNumber(data.currentStanding) or 0,
            }
        end
    end
    if type(GetWatchedFactionInfo) == "function" then
        local ok, name, standingID, minVal, maxVal, curVal = pcall(GetWatchedFactionInfo)
        if ok and ns.PlainString(name) then
            return {
                name       = ns.PlainString(name),
                standingID = ns.PlainNumber(standingID) or 4,
                minVal     = ns.PlainNumber(minVal) or 0,
                maxVal     = ns.PlainNumber(maxVal) or 1,
                curVal     = ns.PlainNumber(curVal) or 0,
            }
        end
    end
    return nil
end

function ns.FormatNumber(n)
    n = tonumber(n) or 0
    local neg = n < 0
    if neg then n = -n end
    local out
    if n >= 1000000 then
        out = string.format("%.2fM", n / 1000000)
    elseif n >= 10000 then
        out = string.format("%.1fK", n / 1000)
    else
        local s = tostring(math_floor(n + 0.5))
        while true do
            local replaced, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
            s = replaced
            if k == 0 then break end
        end
        out = s
    end
    return neg and ("-" .. out) or out
end

function ns.FormatMoney(copper)
    copper = tonumber(copper) or 0
    local neg = copper < 0
    if neg then copper = -copper end
    copper = math_floor(copper + 0.5)
    local g = math_floor(copper / 10000)
    local s = math_floor((copper % 10000) / 100)
    local c = copper % 100
    local str
    if g > 0 then
        str = string.format("|cffffd700%dg|r |cffc7c7cf%ds|r |cffeda55f%dc|r", g, s, c)
    elseif s > 0 then
        str = string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
    else
        str = string.format("|cffeda55f%dc|r", c)
    end
    return neg and ("|cffff5555-|r" .. str) or str
end

function ns.FormatMoneyShort(copper)
    copper = tonumber(copper) or 0
    local neg = copper < 0
    if neg then copper = -copper end
    copper = math_floor(copper + 0.5)
    local g = math_floor(copper / 10000)
    local s = math_floor((copper % 10000) / 100)
    local c = copper % 100
    local str
    if g >= 10 then
        str = string.format("|cffffd700%dg|r |cffc7c7cf%ds|r", g, s)
    elseif g > 0 then
        str = string.format("|cffffd700%dg|r |cffc7c7cf%ds|r", g, s)
    elseif s > 0 then
        str = string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
    else
        str = string.format("|cffeda55f%dc|r", c)
    end
    return neg and ("|cffff5555-|r" .. str) or str
end

function ns.FormatDuration(sec)
    sec = math_max(0, math_floor(tonumber(sec) or 0))
    local h = math_floor(sec / 3600)
    local m = math_floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%dh %02dm", h, m)
    end
    return string.format("%02d:%02d", m, s)
end

function ns.FormatETA(sec)
    sec = tonumber(sec)
    if not sec or sec <= 0 then return "--" end
    if sec > 356400 then return ">99h" end
    sec = math_floor(sec + 0.5)
    local h = math_floor(sec / 3600)
    local m = math_floor((sec % 3600) / 60)
    if h > 0 then
        return string.format("%dh %dm", h, m)
    elseif m > 0 then
        return string.format("%dm", m)
    end
    return string.format("%ds", sec)
end

function ns.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function ns.Lerp(a, b, t)
    return a + (b - a) * t
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff8811[Go|r|cffffd140Ham!]|r " .. tostring(msg))
    else
        print("|cffff8811[Go|r|cffffd140Ham!]|r " .. tostring(msg))
    end
end

function ns.SafePlaySound(soundID, channel)
    if not soundID or type(PlaySound) ~= "function" then return false end
    local ok = pcall(PlaySound, soundID, channel or "SFX")
    return ok
end

function ns.SafeSetKeyboardPropagate(frame, propagate)
    if not frame or not frame.SetPropagateKeyboardInput then return false end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    local ok = pcall(frame.SetPropagateKeyboardInput, frame, propagate)
    return ok
end
