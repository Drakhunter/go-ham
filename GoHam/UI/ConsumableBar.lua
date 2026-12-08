-- =========================================================================
-- UI/ConsumableBar.lua
-- Combat-Safe 1-Click Spec-Aware Consumable Bar (SecureActionButtonTemplate)
-- Target Client: World of Warcraft: Forever (Interface: 16001, Client 1.60.1)
-- =========================================================================
local _, ns = ...

local ConsumableBar = {}
ns.ConsumableBar = ConsumableBar

local pcall = pcall
local tostring = tostring
local math_floor = math.floor

local BAR_MAX_SLOTS = 9
local BTN_SIZE = 38
local BTN_GAP = 4
local GRIP_LONG = 38
local GRIP_SHORT = 26

local barFrame
local gripBtn, gripIcon, gripCode
local buttons = {}
local pendingSecureRefresh = false
local cdTickerAccum = 0
local isDragging = false

local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function SafeGetItemCooldown(itemID)
    if not itemID then return 0, 0 end
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if type(fn) ~= "function" then return 0, 0 end
    local ok, startTime, duration, enable = pcall(fn, itemID)
    if not ok then return 0, 0 end
    local s = ns.PlainNumber(startTime) or 0
    local d = ns.PlainNumber(duration) or 0
    local en = ns.PlainNumber(enable)
    if en == 0 then return 0, 0 end
    return s, d
end

local function ApplyPositionAndScale()
    if not barFrame then return end
    if InCombat() then
        pendingSecureRefresh = true
        return
    end

    local scale = tonumber(ns.GetSetting and ns.GetSetting("consumableBarScale")) or 1.0
    barFrame:SetScale(ns.Clamp(scale, 0.75, 1.40))

    local pos = ns.GetSetting and ns.GetSetting("consumableBarPos")
    barFrame:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        barFrame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 145)
    else
        barFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 145)
    end
end

local function ShowGripTooltip(anchor)
    if not GameTooltip then return end
    local st = (ns.Consumables and type(ns.Consumables.GetState) == "function") and (ns.Consumables:GetState() or {}) or {}
    local profDef = st.profileDef or { label = "Auto" }

    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("|cffff8811Go|r|cffffd140Ham!|r Smart Consumable Bar", 1, 1, 1)
    GameTooltip:AddDoubleLine("Active Spec Profile:", string.format("|cffffd140%s|r (%s)", profDef.label or "Auto", st.isOverride and "Manual" or ("Auto: " .. tostring(st.detectReason or "Class"))), 0.85, 0.85, 0.85, 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffd140Left-Click:|r Cycle Spec Profile", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("|cffffd140Right-Click:|r Toggle Horizontal / Vertical", 0.85, 0.85, 0.85)
    local locked = ns.GetSetting and ns.GetSetting("consumableBarLocked")
    GameTooltip:AddLine(locked and "|cff999999Locked (unlock in FORGE tab)|r" or "|cffffd140Drag:|r Move Consumable Bar", 0.72, 0.72, 0.72)
    GameTooltip:Show()
end

local function ShowSlotTooltip(btn)
    if not GameTooltip or not btn then return end
    local slotData = btn._slotData
    if not slotData then return end

    local st = (ns.Consumables and type(ns.Consumables.GetState) == "function") and (ns.Consumables:GetState() or {}) or {}
    local profLabel = (st.profileDef and st.profileDef.label) or "Auto"

    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:ClearLines()

    local pri = slotData.primary
    local sec = slotData.secondary

    if pri then
        local ok = false
        if pri.bag ~= nil and pri.slot ~= nil and GameTooltip.SetBagItem then
            ok = pcall(GameTooltip.SetBagItem, GameTooltip, pri.bag, pri.slot)
        end
        if not ok and pri.itemID and GameTooltip.SetItemByID then
            pcall(GameTooltip.SetItemByID, GameTooltip, pri.itemID)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("|cffff8811GoHam! Slot:|r " .. tostring(slotData.label), "|cffffd140" .. tostring(profLabel) .. "|r", 1, 1, 1, 1, 0.82, 0.25)
        if pri.reason and pri.reason ~= "" then
            GameTooltip:AddDoubleLine("Left-Click Best:", string.format("%s (%s)", pri.name or "Item", pri.reason), 0.75, 0.90, 0.75, 0.45, 0.92, 0.50)
        else
            GameTooltip:AddDoubleLine("Left-Click Best:", pri.name or "Item", 0.75, 0.90, 0.75, 0.45, 0.92, 0.50)
        end
        if sec then
            GameTooltip:AddDoubleLine("Right-Click Alt:", string.format("%s (x%d)", sec.name or "Item", sec.totalCount or 1), 0.75, 0.85, 1.0, 1.0, 0.82, 0.25)
        end

        if slotData.key == "BUFF_FOOD" or slotData.key == "ELIXIR" or slotData.key == "WEAPON_BUFF" then
            local buffs = (ns.Consumables and type(ns.Consumables.GetActiveBuffs) == "function") and ns.Consumables:GetActiveBuffs() or nil
            local b = buffs and buffs[slotData.key]
            if b and b.active then
                local rem = b.remaining or 0
                local timeStr = (rem > 0) and ns.FormatDuration(rem) or "Active"
                if rem > 0 and rem <= 300 then
                    GameTooltip:AddDoubleLine("Buff Status:", string.format("Expiring soon (%s)", timeStr), 0.85, 0.85, 0.85, 1.0, 0.62, 0.14)
                else
                    GameTooltip:AddDoubleLine("Buff Status:", string.format("Active (%s)", timeStr), 0.85, 0.85, 0.85, 0.26, 0.90, 0.44)
                end
            else
                GameTooltip:AddDoubleLine("Buff Status:", "Missing — Click to apply", 0.85, 0.85, 0.85, 1.0, 0.82, 0.25)
            end
        end

        local cands = slotData.candidates or {}
        if #cands > 2 then
            GameTooltip:AddLine("Other ranked items in bags:", 0.65, 0.60, 0.55)
            local limit = math.min(5, #cands)
            for i = 3, limit do
                local c = cands[i]
                GameTooltip:AddLine(string.format("  #%d %s x%d (%s)", i, c.name or "Item", c.totalCount or 1, c.reason or ""), 0.72, 0.68, 0.62)
            end
        end
    else
        GameTooltip:AddLine(slotData.label or "Consumable Slot", 1, 0.82, 0.25)
        GameTooltip:AddLine("None available for your current level/profile in bags.", 0.75, 0.70, 0.65)
    end

    GameTooltip:Show()
end

local function FormatBuffShort(sec)
    sec = math_floor(tonumber(sec) or 0)
    if sec <= 0 then return "ON" end
    if sec >= 3600 then
        return tostring(math_floor(sec / 3600 + 0.5)) .. "h"
    elseif sec >= 60 then
        return tostring(math_floor(sec / 60)) .. "m"
    end
    return tostring(sec) .. "s"
end

local function RefreshVisualsOnly()
    if not barFrame then return end
    local st = (ns.Consumables and type(ns.Consumables.GetState) == "function") and (ns.Consumables:GetState() or {}) or {}
    if gripCode and st.profileDef then
        gripCode:SetText(st.profileDef.code or "AUTO")
    end

    local activeBuffs = (ns.Consumables and type(ns.Consumables.GetActiveBuffs) == "function")
        and ns.Consumables:GetActiveBuffs()
        or nil
    local pulse = 0.72 + 0.28 * math.sin(ns.Clock() * 6.0)

    for i = 1, BAR_MAX_SLOTS do
        local btn = buttons[i]
        if btn and btn:IsShown() then
            local slotData = btn._slotData
            local pri = slotData and slotData.primary
            if pri then
                btn.icon:SetTexture(pri.icon or ns.GetItemIconSafe(pri.itemID))
                btn.icon:SetDesaturated(false)
                btn.icon:SetAlpha(1.0)
                btn.count:SetText((pri.totalCount and pri.totalCount > 1) and tostring(pri.totalCount) or "")
                local s, d = SafeGetItemCooldown(pri.itemID)
                if btn.cooldown and s > 0 and d > 0 then
                    btn.cooldown:SetCooldown(s, d)
                elseif btn.cooldown and btn.cooldown.Clear then
                    btn.cooldown:Clear()
                end

                local bInfo = activeBuffs and slotData.key and activeBuffs[slotData.key]
                if bInfo and bInfo.active then
                    local rem = bInfo.remaining or 0
                    if rem > 0 and rem <= 300 then
                        btn:SetBackdropBorderColor(1.0, 0.58 * pulse, 0.10, 1.0)
                        btn.buffTime:SetText("|cffffaa22" .. FormatBuffShort(rem) .. "|r")
                    else
                        btn:SetBackdropBorderColor(0.22, 0.88, 0.42, 0.98)
                        btn.buffTime:SetText("|cff44ee66" .. FormatBuffShort(rem) .. "|r")
                    end
                    btn.buffTime:Show()
                else
                    btn.buffTime:Hide()
                    local acc = slotData.accent or { 0.78, 0.56, 0.18 }
                    btn:SetBackdropBorderColor(acc[1], acc[2], acc[3], 0.95)
                end
            else
                btn.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                btn.icon:SetDesaturated(true)
                btn.icon:SetAlpha(0.35)
                btn.count:SetText("")
                btn.buffTime:Hide()
                btn:SetBackdropBorderColor(0.32, 0.25, 0.18, 0.65)
                if btn.cooldown and btn.cooldown.Clear then
                    btn.cooldown:Clear()
                end
            end
        end
    end
end

local function RefreshSecure()
    if not barFrame then return end
    if InCombat() then
        pendingSecureRefresh = true
        RefreshVisualsOnly()
        return
    end
    pendingSecureRefresh = false

    local enabled = ns.GetSetting and ns.GetSetting("consumableBarEnabled")
    if enabled == false then
        barFrame:Hide()
        return
    end

    local st = (ns.Consumables and type(ns.Consumables.GetState) == "function") and (ns.Consumables:GetState() or {}) or {}
    local slots = st.slots or {}
    local showEmpty = ns.GetSetting and ns.GetSetting("consumableBarShowEmpty")
    local isVert = (ns.GetSetting and ns.GetSetting("consumableBarOrientation")) == "VERTICAL"

    local visibleList = {}
    for i = 1, #slots do
        local sd = slots[i]
        if sd.primary or showEmpty then
            visibleList[#visibleList + 1] = sd
        end
    end

    if #visibleList == 0 then
        -- Always keep grip + empty slots if nothing in bags yet? If showEmpty is false & 0 items, keep grip small so user knows bar exists
        if showEmpty == false then
            -- Show at least grip if bar is enabled? Better: show grip only so user can still drag/right-click/configure!
            visibleList = {}
        end
    end

    gripBtn:ClearAllPoints()
    if isVert then
        gripBtn:SetSize(GRIP_LONG, GRIP_SHORT)
        gripBtn:SetPoint("TOP", barFrame, "TOP", 0, -5)
    else
        gripBtn:SetSize(GRIP_SHORT, GRIP_LONG)
        gripBtn:SetPoint("LEFT", barFrame, "LEFT", 5, 0)
    end

    if gripCode and st.profileDef then
        gripCode:SetText(st.profileDef.code or "AUTO")
    end

    for i = 1, BAR_MAX_SLOTS do
        local btn = buttons[i]
        local sd = visibleList[i]
        if sd then
            btn._slotData = sd
            btn:ClearAllPoints()
            local offset = 5 + (isVert and GRIP_SHORT or GRIP_LONG) + BTN_GAP + (i - 1) * (BTN_SIZE + BTN_GAP)
            if isVert then
                btn:SetPoint("TOP", barFrame, "TOP", 0, -offset)
            else
                btn:SetPoint("LEFT", barFrame, "LEFT", offset, 0)
            end

            btn.tag:SetText(sd.tag or "")

            local pri = sd.primary
            local sec = sd.secondary
            if pri and pri.itemID then
                btn:SetAttribute("type1", "item")
                btn:SetAttribute("item1", "item:" .. tostring(pri.itemID))
            else
                btn:SetAttribute("type1", nil)
                btn:SetAttribute("item1", nil)
            end

            if sec and sec.itemID then
                btn:SetAttribute("type2", "item")
                btn:SetAttribute("item2", "item:" .. tostring(sec.itemID))
                btn.secDot:Show()
            else
                btn:SetAttribute("type2", nil)
                btn:SetAttribute("item2", nil)
                btn.secDot:Hide()
            end

            local acc = sd.accent or { 0.78, 0.56, 0.18 }
            if pri then
                btn:SetBackdropBorderColor(acc[1], acc[2], acc[3], 0.95)
            else
                btn:SetBackdropBorderColor(0.32, 0.25, 0.18, 0.65)
            end

            btn:Show()
        else
            btn._slotData = nil
            btn:SetAttribute("type1", nil)
            btn:SetAttribute("item1", nil)
            btn:SetAttribute("type2", nil)
            btn:SetAttribute("item2", nil)
            btn:Hide()
        end
    end

    local count = #visibleList
    local totalSpan = 10 + (isVert and GRIP_SHORT or GRIP_LONG) + (count > 0 and (BTN_GAP + count * BTN_SIZE + (count - 1) * BTN_GAP) or 0)
    if isVert then
        barFrame:SetSize(BTN_SIZE + 10, totalSpan)
    else
        barFrame:SetSize(totalSpan, BTN_SIZE + 10)
    end

    barFrame:Show()
    RefreshVisualsOnly()
end

local function CreateConsumableBar()
    barFrame = CreateFrame("Frame", "GoHamConsumableBar", UIParent, "BackdropTemplate")
    barFrame:SetSize(420, BTN_SIZE + 10)
    barFrame:SetFrameStrata("MEDIUM")
    barFrame:SetFrameLevel(15)
    barFrame:SetClampedToScreen(true)
    barFrame:SetMovable(true)
    barFrame:EnableMouse(true)
    ns.UI.ApplyBackdrop(barFrame, "WINDOW", { 0.06, 0.05, 0.05, 0.92 }, { 0.76, 0.55, 0.18, 0.95 })

    gripBtn = CreateFrame("Button", nil, barFrame, "BackdropTemplate")
    gripBtn:SetSize(GRIP_SHORT, GRIP_LONG)
    gripBtn:SetPoint("LEFT", barFrame, "LEFT", 5, 0)
    gripBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    gripBtn:RegisterForDrag("LeftButton")
    ns.UI.ApplyBackdrop(gripBtn, "PILL", { 0.14, 0.10, 0.08, 0.95 }, { 0.85, 0.62, 0.20, 0.90 })

    gripIcon = gripBtn:CreateTexture(nil, "ARTWORK")
    gripIcon:SetSize(16, 16)
    gripIcon:SetPoint("TOP", gripBtn, "TOP", 0, -3)
    gripIcon:SetTexture(ns.MEDIA.ICON)

    gripCode = gripBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    gripCode:SetPoint("BOTTOM", gripBtn, "BOTTOM", 0, 2)
    gripCode:SetText("AUTO")
    gripCode:SetTextColor(1.0, 0.82, 0.25, 1.0)
    ns.UI.SetFontSize(gripCode, 9, "OUTLINE")

    gripBtn:SetScript("OnDragStart", function()
        if ns.GetSetting and ns.GetSetting("consumableBarLocked") then return end
        if InCombat() then return end
        isDragging = true
        barFrame:StartMoving()
    end)

    gripBtn:SetScript("OnDragStop", function()
        if not isDragging then return end
        isDragging = false
        if InCombat() then
            pendingSecureRefresh = true
            return
        end
        barFrame:StopMovingOrSizing()
        local point, _, relPoint, x, y = barFrame:GetPoint(1)
        point = ns.PlainString(point) or "BOTTOM"
        relPoint = ns.PlainString(relPoint) or point
        x = math_floor((ns.PlainNumber(x) or 0) + 0.5)
        y = math_floor((ns.PlainNumber(y) or 0) + 0.5)
        if ns.SetSetting then
            ns.SetSetting("consumableBarPos", { point = point, relPoint = relPoint, x = x, y = y })
        end
    end)

    gripBtn:SetScript("OnClick", function(self, mouseBtn)
        if isDragging then return end
        if InCombat() then
            ns.Print("Cannot change Consumable Bar profile or layout during combat.")
            return
        end
        if ns.Sound then ns.Sound:Play("UI_CLICK") end
        if mouseBtn == "RightButton" then
            local cur = (ns.GetSetting and ns.GetSetting("consumableBarOrientation")) or "HORIZONTAL"
            local nextOr = (cur == "HORIZONTAL") and "VERTICAL" or "HORIZONTAL"
            if ns.SetSetting then
                ns.SetSetting("consumableBarOrientation", nextOr)
            end
        else
            if ns.Consumables and type(ns.Consumables.CycleProfile) == "function" then
                ns.Consumables:CycleProfile()
            end
        end
        ShowGripTooltip(self)
    end)

    gripBtn:SetScript("OnEnter", function(self)
        ShowGripTooltip(self)
    end)
    gripBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    for i = 1, BAR_MAX_SLOTS do
        local btn = CreateFrame("Button", "GoHamConsBtn" .. i, barFrame, "SecureActionButtonTemplate,BackdropTemplate")
        btn:SetSize(BTN_SIZE, BTN_SIZE)
        btn:RegisterForClicks("AnyUp", "AnyDown")
        ns.UI.ApplyBackdrop(btn, "PILL", { 0.08, 0.06, 0.06, 0.95 }, { 0.65, 0.48, 0.20, 0.90 })

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
        icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn.icon = icon

        local cd = CreateFrame("Cooldown", "GoHamConsBtn" .. i .. "CD", btn, "CooldownFrameTemplate")
        cd:SetAllPoints(icon)
        btn.cooldown = cd

        local tag = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tag:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -2)
        tag:SetTextColor(1.0, 0.88, 0.55, 0.95)
        ns.UI.SetFontSize(tag, 8, "OUTLINE")
        btn.tag = tag

        local count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 2)
        count:SetTextColor(1.0, 1.0, 1.0, 1.0)
        ns.UI.SetFontSize(count, 11, "OUTLINE")
        btn.count = count

        local buffTime = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        buffTime:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -2)
        ns.UI.SetFontSize(buffTime, 9, "OUTLINE")
        buffTime:Hide()
        btn.buffTime = buffTime

        local secDot = btn:CreateTexture(nil, "OVERLAY")
        secDot:SetSize(6, 6)
        secDot:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 3, 3)
        secDot:SetTexture("Interface\\Buttons\\WHITE8X8")
        secDot:SetVertexColor(1.0, 0.82, 0.25, 0.95)
        secDot:Hide()
        btn.secDot = secDot

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(icon)
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1.0, 0.82, 0.35, 0.18)

        btn:SetScript("OnEnter", function(self)
            ShowSlotTooltip(self)
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        btn:Hide()
        buttons[i] = btn
    end

    barFrame:SetScript("OnUpdate", function(_, elapsed)
        cdTickerAccum = cdTickerAccum + (elapsed or 0)
        if cdTickerAccum >= 0.50 then
            cdTickerAccum = 0
            RefreshVisualsOnly()
        end
    end)

    if ns.Suite and type(ns.Suite.RegisterFrame) == "function" then
        ns.Suite:RegisterFrame("GoHam", "ConsumableBar", barFrame, "ACTIONBAR")
    end
end

function ConsumableBar:Refresh()
    RefreshSecure()
end

function ConsumableBar:Toggle()
    local cur = ns.GetSetting and ns.GetSetting("consumableBarEnabled")
    if ns.SetSetting then
        ns.SetSetting("consumableBarEnabled", cur == false)
    end
end

function ConsumableBar:ToggleLock()
    local cur = ns.GetSetting and ns.GetSetting("consumableBarLocked")
    local nextVal = not (cur and true or false)
    if ns.SetSetting then
        ns.SetSetting("consumableBarLocked", nextVal)
    end
    ns.Print(nextVal and "Consumable Bar locked." or "Consumable Bar unlocked (drag grip handle to move).")
end

function ConsumableBar:Init()
    if not barFrame then
        CreateConsumableBar()
    end
    ApplyPositionAndScale()
    RefreshSecure()

    ns.On("CONSUMABLES_UPDATED", function()
        RefreshSecure()
    end)

    ns.On("SETTINGS_CHANGED", function(key)
        if key == "consumableBarPos" or key == "consumableBarScale" then
            ApplyPositionAndScale()
        elseif key == "consumableBarEnabled" or key == "consumableBarOrientation" or key == "consumableBarShowEmpty" or key == "consumableBarShowHearth" then
            RefreshSecure()
        end
    end)

    ns.RegisterEvent("PLAYER_REGEN_DISABLED", function()
        if isDragging and barFrame then
            isDragging = false
            if not InCombat() then
                barFrame:StopMovingOrSizing()
            else
                pendingSecureRefresh = true
            end
        end
    end)

    ns.RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if pendingSecureRefresh then
            if barFrame and barFrame.StopMovingOrSizing then
                pcall(barFrame.StopMovingOrSizing, barFrame)
            end
            ApplyPositionAndScale()
            RefreshSecure()
        end
    end)

    ns.RegisterEvent("UNIT_AURA", function(_, unit)
        if ns.PlainString(unit) == "player" then
            RefreshVisualsOnly()
        end
    end)
end
