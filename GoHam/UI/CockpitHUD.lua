-- =========================================================================
-- UI/CockpitHUD.lua
-- Movable, Scalable Horizontal Telemetry Strip + Docked Pinned Goal Bar
-- =========================================================================
local _, ns = ...

local HUD = {}
ns.HUD = HUD

local hudFrame
local iconBtn
local pauseBtn, whisperBtn
local xpText, goldText, prepText, killsText
local sep1, sep2, sep3, sep4
local goalBarFrame, goalProgress, goalLabel, goalEtaText

local updateAccum = 0

local function ApplyPositionAndScale()
    if not hudFrame then return end
    local scale = tonumber(ns.GetSetting and ns.GetSetting("hudScale")) or 1.0
    scale = ns.Clamp(scale, 0.70, 1.50)
    hudFrame:SetScale(scale)

    local pos = ns.GetSetting and ns.GetSetting("hudPos")
    hudFrame:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        hudFrame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or -32)
    else
        hudFrame:SetPoint("TOP", UIParent, "TOP", 0, -32)
    end
end

local function ApplyLayoutMode()
    if not hudFrame then return end
    local compact = ns.GetSetting and ns.GetSetting("hudCompact")
    if compact then
        hudFrame:SetSize(340, 34)
        iconBtn:SetSize(22, 22)
        iconBtn:ClearAllPoints()
        iconBtn:SetPoint("LEFT", hudFrame, "LEFT", 7, 0)

        xpText:ClearAllPoints()
        xpText:SetPoint("LEFT", iconBtn, "RIGHT", 6, 0)
        xpText:SetWidth(96)

        sep1:SetPoint("LEFT", xpText, "RIGHT", 3, 0)

        goldText:ClearAllPoints()
        goldText:SetPoint("LEFT", sep1, "RIGHT", 4, 0)
        goldText:SetWidth(82)

        sep2:SetPoint("LEFT", goldText, "RIGHT", 3, 0)

        prepText:ClearAllPoints()
        prepText:SetPoint("LEFT", sep2, "RIGHT", 4, 0)
        prepText:SetWidth(84)

        sep3:Hide()
        killsText:Hide()
        sep4:SetPoint("RIGHT", pauseBtn, "LEFT", -4, 0)
        pauseBtn:SetSize(22, 22)
    else
        hudFrame:SetSize(540, 36)
        iconBtn:SetSize(24, 24)
        iconBtn:ClearAllPoints()
        iconBtn:SetPoint("LEFT", hudFrame, "LEFT", 8, 0)

        xpText:ClearAllPoints()
        xpText:SetPoint("LEFT", iconBtn, "RIGHT", 8, 0)
        xpText:SetWidth(150)

        sep1:SetPoint("LEFT", xpText, "RIGHT", 4, 0)

        goldText:ClearAllPoints()
        goldText:SetPoint("LEFT", sep1, "RIGHT", 5, 0)
        goldText:SetWidth(110)

        sep2:SetPoint("LEFT", goldText, "RIGHT", 4, 0)

        prepText:ClearAllPoints()
        prepText:SetPoint("LEFT", sep2, "RIGHT", 5, 0)
        prepText:SetWidth(112)

        sep3:Show()
        sep3:SetPoint("LEFT", prepText, "RIGHT", 4, 0)

        killsText:Show()
        killsText:ClearAllPoints()
        killsText:SetPoint("LEFT", sep3, "RIGHT", 5, 0)
        killsText:SetWidth(70)

        sep4:SetPoint("RIGHT", pauseBtn, "LEFT", -5, 0)
        pauseBtn:SetSize(24, 24)
    end
end

local function SyncVisibility()
    if not hudFrame then return end
    local enabled = ns.GetSetting and ns.GetSetting("hudEnabled")
    if enabled == false then
        hudFrame:Hide()
    else
        hudFrame:Show()
        HUD:Refresh()
    end
end

local function GetMetricsSafe()
    if ns.Session and type(ns.Session.GetMetrics) == "function" then
        return ns.Session:GetMetrics() or {}
    end
    return {}
end

local function GetPrepSafe()
    if ns.Prep and type(ns.Prep.GetReport) == "function" then
        return ns.Prep:GetReport() or {}
    end
    return {}
end

local function GetBagStatsSafe()
    if ns.Merchant and type(ns.Merchant.GetBagStats) == "function" then
        return ns.Merchant:GetBagStats() or {}
    end
    return {}
end

local function ShowHUDTooltip(anchor)
    if not GameTooltip then return end
    local m = GetMetricsSafe()
    local prep = GetPrepSafe()
    local bags = GetBagStatsSafe()

    GameTooltip:SetOwner(anchor, "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()

    local paused = m.paused or m.isPaused
    local stateTag = paused and "|cffff5555PAUSED|r" or "|cff44ee66LIVE|r"
    GameTooltip:AddDoubleLine("|cffff8811Go|r|cffffd140Ham!|r Cockpit", stateTag, 1, 1, 1, 1, 1, 1)

    local elapsed = m.activeSeconds or m.elapsed or m.activeSec or m.duration or 0
    local zone = m.zone or m.currentZone or "Azeroth"
    GameTooltip:AddDoubleLine("Session Time (" .. tostring(zone) .. "):", ns.FormatDuration(elapsed), 0.72, 0.68, 0.62, 1, 1, 1)
    GameTooltip:AddLine(" ")

    if m.isMaxLevel then
        if (m.repPerHour or 0) > 0 or (m.repGained or 0) > 0 then
            local repName = m.repFaction or m.watchedFaction or m.repName or "Watched Faction"
            GameTooltip:AddDoubleLine(repName .. " Rep/h:", ns.FormatNumber(m.repPerHour or 0) .. "/h", 0.75, 0.85, 1, 0.4, 0.8, 1)
        else
            GameTooltip:AddDoubleLine("Kills / Hour:", string.format("%s (%s total)", ns.FormatNumber(m.killsPerHour or 0), ns.FormatNumber(m.kills or 0)), 0.85, 0.85, 0.85, 1, 0.82, 0.25)
        end
    else
        local eta = m.etaToDing or m.etaSeconds or m.levelEta or m.xpEta or m.eta
        GameTooltip:AddDoubleLine("XP / Hour:", string.format("%s/h  (ETA %s)", ns.FormatNumber(m.xpPerHour or 0), ns.FormatETA(eta)), 0.85, 0.85, 0.85, 0.40, 0.78, 1.0)
    end

    local netGph = m.netGoldPerHour or m.goldPerHour or 0
    local netProfit = m.netProfitCopper or m.netProfit or m.netGold or 0
    GameTooltip:AddDoubleLine("Net Gold / Hour:", ns.FormatMoneyShort(netGph) .. "/h", 0.85, 0.85, 0.85, 1, 1, 1)
    GameTooltip:AddDoubleLine("Session Net Profit:", ns.FormatMoneyShort(netProfit), 0.85, 0.85, 0.85, 1, 1, 1)
    GameTooltip:AddDoubleLine("Kills (Combat %):", string.format("%s (%.0f%%)", ns.FormatNumber(m.kills or 0), m.combatPct or m.combatPercent or 0), 0.85, 0.85, 0.85, 1, 0.82, 0.25)

    if m.matsCount and m.matsCount > 0 then
        GameTooltip:AddDoubleLine("Farm Mats (Trade):", string.format("%s (%s/h | %s)", ns.FormatNumber(m.matsCount), ns.FormatNumber(math.floor((m.matsPerHour or 0) + 0.5)), ns.FormatMoneyShort(m.matsVendorCopper or 0)), 0.85, 0.85, 0.85, 0.35, 0.90, 0.55)
    end

    if ns.Integrations then
        local zStep = type(ns.Integrations.GetZygorActiveStep) == "function" and ns.Integrations:GetZygorActiveStep() or nil
        if zStep then
            GameTooltip:AddDoubleLine("Zygor Guide:", string.format("%s (Step %d/%d)", zStep.guideTitle, zStep.stepNum, zStep.totalSteps), 0.72, 0.88, 1.0, 0.22, 0.74, 0.98)
        end
        local suList = type(ns.Integrations.ScanGroupSummonersFlags) == "function" and ns.Integrations:ScanGroupSummonersFlags() or nil
        if suList and #suList > 0 then
            local names = {}
            for i = 1, math.min(3, #suList) do
                names[#names + 1] = suList[i].name
            end
            GameTooltip:AddDoubleLine("Summoners Union Flag:", table.concat(names, ", "), 1, 0.3, 0.3, 1, 0.35, 0.35)
        end
        local squad = type(ns.Integrations.GetSquadLockoutSummary) == "function" and ns.Integrations:GetSquadLockoutSummary() or nil
        if type(squad) == "table" then
            GameTooltip:AddDoubleLine("Squad Online:", tostring(squad.onlineCount or 0), 0.72, 0.88, 1.0, 0.40, 0.90, 0.50)
            local locks = tonumber(squad.lockoutCount) or 0
            local lr, lg, lb = 0.40, 0.90, 0.50
            if locks >= 5 then
                lr, lg, lb = 1.00, 0.30, 0.30
            elseif locks >= 4 then
                lr, lg, lb = 1.00, 0.78, 0.22
            end
            GameTooltip:AddDoubleLine("Instance Lockouts:", string.format("%d/5", locks), 0.72, 0.88, 1.0, lr, lg, lb)
        end
    end

    GameTooltip:AddLine(" ")
    local freeBags = bags.freeNormalSlots or bags.freeSlots or prep.freeBags or 0
    local totalBags = bags.totalNormalSlots or bags.totalSlots or prep.totalSlots or 0
    local durPct = prep.lowestDurability or prep.durabilityPct or prep.minDurability or prep.durability or 100
    local score = prep.score or 100
    GameTooltip:AddDoubleLine("Town Prep Readiness:", string.format("%d%% (%s)", score, prep.status or "READY"), 0.95, 0.82, 0.35, 0.4, 0.9, 0.5)
    GameTooltip:AddDoubleLine("Bags & Durability:", string.format("%d/%d free  |  %.0f%% dur", freeBags, totalBags, durPct), 0.85, 0.85, 0.85, 1, 1, 1)

    if ns.Goals and type(ns.Goals.GetPinned) == "function" then
        local pinned = ns.Goals:GetPinned()
        if pinned then
            GameTooltip:AddLine(" ")
            local cur = pinned.current or 0
            local tgt = math.max(1, pinned.target or 1)
            local pct = math.floor(ns.Clamp(cur / tgt, 0, 1) * 100 + 0.5)
            GameTooltip:AddDoubleLine("Pinned Goal:", pinned.title or pinned.name or pinned.label or "Goal", 1, 0.82, 0.25, 1, 1, 1)
            GameTooltip:AddDoubleLine("Progress:", string.format("%s / %s (%d%%)  ETA %s", ns.FormatNumber(cur), ns.FormatNumber(tgt), pct, ns.FormatETA(pinned.etaSeconds or pinned.eta)), 0.85, 0.85, 0.85, 0.4, 0.9, 0.5)
        end
    end

    GameTooltip:AddLine(" ")
    local locked = ns.GetSetting and ns.GetSetting("hudLocked")
    GameTooltip:AddLine("|cffffd140Left-Click:|r Toggle GoHam! Hub", 0.82, 0.82, 0.82)
    GameTooltip:AddLine("|cffffd140Right-Click:|r Pause / Resume Session", 0.82, 0.82, 0.82)
    GameTooltip:AddLine(locked and "|cff999999HUD Locked (unlock via /goham lock or FORGE)|r" or "|cffffd140Drag:|r Move Cockpit HUD", 0.72, 0.72, 0.72)
    GameTooltip:Show()
end

local function CreateSeparator(parent)
    local sep = parent:CreateTexture(nil, "ARTWORK")
    sep:SetWidth(1)
    sep:SetHeight(18)
    sep:SetTexture("Interface\\Buttons\\WHITE8X8")
    sep:SetVertexColor(0.45, 0.34, 0.18, 0.75)
    return sep
end

local function CreateHUD()
    hudFrame = CreateFrame("Frame", "GoHamCockpitHUD", UIParent, "BackdropTemplate")
    hudFrame:SetSize(540, 36)
    hudFrame:SetFrameStrata("MEDIUM")
    hudFrame:SetFrameLevel(12)
    hudFrame:SetClampedToScreen(true)
    hudFrame:EnableMouse(true)
    hudFrame:SetMovable(true)
    hudFrame:RegisterForDrag("LeftButton")
    ns.UI.ApplyBackdrop(hudFrame, "WINDOW", { 0.06, 0.05, 0.05, 0.94 }, { 0.78, 0.56, 0.18, 0.95 })

    local topGlow = hudFrame:CreateTexture(nil, "ARTWORK")
    topGlow:SetPoint("TOPLEFT", hudFrame, "TOPLEFT", 5, -4)
    topGlow:SetPoint("TOPRIGHT", hudFrame, "TOPRIGHT", -5, -4)
    topGlow:SetHeight(1)
    topGlow:SetTexture("Interface\\Buttons\\WHITE8X8")
    topGlow:SetVertexColor(1.0, 0.62, 0.16, 0.55)

    iconBtn = CreateFrame("Button", nil, hudFrame, "BackdropTemplate")
    iconBtn:SetSize(24, 24)
    iconBtn:SetPoint("LEFT", hudFrame, "LEFT", 8, 0)
    iconBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    ns.UI.ApplyBackdrop(iconBtn, "PILL", { 0.10, 0.07, 0.06, 1.0 }, { 0.92, 0.68, 0.20, 1.0 })

    local iconTex = iconBtn:CreateTexture(nil, "ARTWORK")
    iconTex:SetPoint("TOPLEFT", iconBtn, "TOPLEFT", 2, -2)
    iconTex:SetPoint("BOTTOMRIGHT", iconBtn, "BOTTOMRIGHT", -2, 2)
    iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconTex:SetTexture(ns.MEDIA.ICON)

    xpText = hudFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    xpText:SetJustifyH("LEFT")
    xpText:SetWordWrap(false)

    sep1 = CreateSeparator(hudFrame)

    goldText = hudFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    goldText:SetJustifyH("LEFT")
    goldText:SetWordWrap(false)

    sep2 = CreateSeparator(hudFrame)

    prepText = hudFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prepText:SetJustifyH("LEFT")
    prepText:SetWordWrap(false)

    sep3 = CreateSeparator(hudFrame)

    killsText = hudFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    killsText:SetJustifyH("LEFT")
    killsText:SetWordWrap(false)

    pauseBtn = ns.UI.CreateButton(hudFrame, 24, 24, "||", "SECONDARY", function()
        if ns.Session and type(ns.Session.TogglePause) == "function" then
            ns.Session:TogglePause()
            HUD:Refresh()
        end
    end)
    pauseBtn:SetPoint("RIGHT", hudFrame, "RIGHT", -6, 0)
    ns.UI.SetFontSize(pauseBtn.label, 10, "OUTLINE")

    sep4 = CreateSeparator(hudFrame)

    whisperBtn = ns.UI.CreateButton(hudFrame, 56, 24, "W: 0", "DANGER", function()
        if ns.Integrations and type(ns.Integrations.OpenWhisperMessenger) == "function" then
            ns.Integrations:OpenWhisperMessenger()
            HUD:Refresh()
        end
    end)
    whisperBtn:SetPoint("LEFT", hudFrame, "RIGHT", 4, 0)
    ns.UI.SetFontSize(whisperBtn.label, 10, "OUTLINE")
    whisperBtn:Hide()

    -- Docked Pinned Goal Strip
    goalBarFrame = CreateFrame("Frame", nil, hudFrame, "BackdropTemplate")
    goalBarFrame:SetPoint("TOPLEFT", hudFrame, "BOTTOMLEFT", 6, -2)
    goalBarFrame:SetPoint("TOPRIGHT", hudFrame, "BOTTOMRIGHT", -6, -2)
    goalBarFrame:SetHeight(20)
    ns.UI.ApplyBackdrop(goalBarFrame, "PILL", { 0.06, 0.05, 0.05, 0.93 }, { 0.62, 0.44, 0.18, 0.90 })
    goalBarFrame:Hide()

    goalProgress = ns.UI.CreateProgressBar(goalBarFrame, 120, 14, ns.COLORS.EMBER)
    goalProgress:SetPoint("TOPLEFT", goalBarFrame, "TOPLEFT", 3, -3)
    goalProgress:SetPoint("BOTTOMRIGHT", goalBarFrame, "BOTTOMRIGHT", -3, 3)

    goalLabel = goalProgress:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    goalLabel:SetPoint("LEFT", goalProgress, "LEFT", 6, 0)
    goalLabel:SetJustifyH("LEFT")
    goalLabel:SetWordWrap(false)
    ns.UI.SetFontSize(goalLabel, 10, "OUTLINE")

    goalEtaText = goalProgress:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    goalEtaText:SetPoint("RIGHT", goalProgress, "RIGHT", -6, 0)
    goalEtaText:SetJustifyH("RIGHT")
    goalEtaText:SetWordWrap(false)
    ns.UI.SetFontSize(goalEtaText, 10, "OUTLINE")
    goalProgress.text:Hide()

    -- Drag & Click Interactions
    hudFrame:SetScript("OnDragStart", function(self)
        if ns.GetSetting and ns.GetSetting("hudLocked") then return end
        self:StartMoving()
    end)

    hudFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        point = ns.PlainString(point) or "TOP"
        relPoint = ns.PlainString(relPoint) or point
        x = math.floor((ns.PlainNumber(x) or 0) + 0.5)
        y = math.floor((ns.PlainNumber(y) or 0) + 0.5)
        if ns.SetSetting then
            ns.SetSetting("hudPos", { point = point, relPoint = relPoint, x = x, y = y })
        end
    end)

    hudFrame:SetScript("OnMouseUp", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            if ns.Session and type(ns.Session.TogglePause) == "function" then
                ns.Session:TogglePause()
                HUD:Refresh()
            end
        elseif mouseBtn == "LeftButton" then
            if ns.Hub and type(ns.Hub.Toggle) == "function" then
                ns.Hub:Toggle()
            end
        end
    end)

    iconBtn:SetScript("OnClick", function(_, mouseBtn)
        if ns.Sound then ns.Sound:Play("UI_CLICK") end
        if mouseBtn == "RightButton" then
            if ns.Session and type(ns.Session.TogglePause) == "function" then
                ns.Session:TogglePause()
                HUD:Refresh()
            end
        elseif ns.Hub and type(ns.Hub.Toggle) == "function" then
            ns.Hub:Toggle()
        end
    end)

    hudFrame:SetScript("OnEnter", function(self)
        ShowHUDTooltip(self)
    end)
    hudFrame:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    iconBtn:SetScript("OnEnter", function()
        ShowHUDTooltip(hudFrame)
    end)
    iconBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    hudFrame:SetScript("OnUpdate", function(_, elapsed)
        updateAccum = updateAccum + (elapsed or 0)
        if updateAccum >= 1.0 then
            updateAccum = 0
            HUD:Refresh()
        end
    end)

    if ns.Suite and type(ns.Suite.RegisterFrame) == "function" then
        ns.Suite:RegisterFrame("GoHam", "CockpitHUD", hudFrame, "HUD")
    end
end

function HUD:Refresh()
    if not hudFrame or not hudFrame:IsShown() then return end

    local m = GetMetricsSafe()
    local prep = GetPrepSafe()
    local bags = GetBagStatsSafe()
    local compact = ns.GetSetting and ns.GetSetting("hudCompact")
    local paused = m.paused or m.isPaused

    -- Pause button & subtle border cue
    if paused then
        pauseBtn:SetLabel(">")
        pauseBtn:SetActiveStyle(true)
        hudFrame:SetBackdropBorderColor(0.85, 0.35, 0.20, 0.90)
    else
        pauseBtn:SetLabel("||")
        pauseBtn:SetActiveStyle(false)
        hudFrame:SetBackdropBorderColor(0.78, 0.56, 0.18, 0.95)
    end

    -- 1) XP/h & ETA (or Rep/h / Kills/h at max level)
    if m.isMaxLevel then
        if (m.repPerHour or 0) > 0 or (m.repGained or 0) > 0 then
            if compact then
                xpText:SetText(string.format("|cff66ccff%s|r Rep/h", ns.FormatNumber(m.repPerHour or 0)))
            else
                xpText:SetText(string.format("|cff66ccff%s|r Rep/h", ns.FormatNumber(m.repPerHour or 0)))
            end
        else
            xpText:SetText(string.format("|cffffb347%s|r Kills/h", ns.FormatNumber(m.killsPerHour or 0)))
        end
    else
        local xph = ns.FormatNumber(m.xpPerHour or 0)
        local eta = ns.FormatETA(m.etaToDing or m.etaSeconds or m.levelEta or m.xpEta or m.eta)
        if compact then
            xpText:SetText(string.format("|cff66ccff%s|r/h |cffaaaaaa%s|r", xph, eta))
        else
            xpText:SetText(string.format("|cff66ccff%s|r XP/h |cffb0a89c(%s)|r", xph, eta))
        end
    end

    -- 2) Net Gold/h
    local netGph = m.netGoldPerHour or m.goldPerHour or 0
    local gStr = ns.FormatMoneyShort(netGph)
    if netGph < 0 then
        goldText:SetText("|cffff5555" .. gStr .. "/h|r")
    elseif netGph > 0 then
        goldText:SetText(gStr .. "|cff44ee66/h|r")
    else
        goldText:SetText("|cffb0a89c0c/h|r")
    end

    -- 3) Bags & Durability
    local freeBags = bags.freeNormalSlots or bags.freeSlots or prep.freeBags or 0
    local totalBags = bags.totalNormalSlots or bags.totalSlots or prep.totalSlots or 0
    local durPct = math.floor((prep.lowestDurability or prep.durabilityPct or prep.minDurability or prep.durability or 100) + 0.5)
    local minFree = tonumber(ns.GetSetting and ns.GetSetting("prepMinFreeBags")) or 8
    local minDur = tonumber(ns.GetSetting and ns.GetSetting("prepMinDurability")) or 60

    local bagHex = (freeBags <= math.max(2, math.floor(minFree * 0.5))) and "ff4444" or ((freeBags < minFree) and "ffd140" or "44ee66")
    local durHex = (durPct <= math.max(20, math.floor(minDur * 0.6))) and "ff4444" or ((durPct < minDur) and "ffd140" or "44ee66")

    if compact then
        prepText:SetText(string.format("|cff%s%d|rB |cff%s%d%%|r", bagHex, freeBags, durHex, durPct))
    else
        prepText:SetText(string.format("|cff%s%d/%d|r | |cff%s%d%%|r", bagHex, freeBags, totalBags, durHex, durPct))
    end

    -- 4) Kills/h (non-compact)
    if not compact then
        killsText:SetText(string.format("|cffffd140%s|r K/h", ns.FormatNumber(m.killsPerHour or 0)))
    end

    -- 5) Docked Pinned Goal Bar
    local pinned = (ns.Goals and type(ns.Goals.GetPinned) == "function") and ns.Goals:GetPinned() or nil
    if pinned then
        local cur = pinned.current or 0
        local tgt = math.max(1, pinned.target or 1)
        local pct = math.floor(ns.Clamp(cur / tgt, 0, 1) * 100 + 0.5)
        local done = pinned.completed or pinned.isComplete or (cur >= tgt)

        if done then
            goalProgress:SetBarColor(ns.COLORS.GREEN[1], ns.COLORS.GREEN[2], ns.COLORS.GREEN[3], 1)
        else
            goalProgress:SetBarColor(ns.COLORS.EMBER[1], ns.COLORS.EMBER[2], ns.COLORS.EMBER[3], 1)
        end

        goalProgress:SetValue(cur, tgt)
        local name = pinned.title or pinned.name or pinned.label or "Goal"
        if compact then
            goalLabel:SetText(string.format("%s (%d%%)", name, pct))
            goalEtaText:SetText(done and "|cff44ee66DONE|r" or ns.FormatETA(pinned.etaSeconds or pinned.eta))
        else
            goalLabel:SetText(string.format("%s: %s / %s (%d%%)", name, ns.FormatNumber(cur), ns.FormatNumber(tgt), pct))
            goalEtaText:SetText(done and "|cff44ee66COMPLETE|r" or ("ETA " .. ns.FormatETA(pinned.etaSeconds or pinned.eta)))
        end
        goalBarFrame:Show()
    else
        goalBarFrame:Hide()
    end

    -- 6) Unread Whisper Badge (WhisperMessenger or fallback)
    if whisperBtn then
        local showW = (ns.GetSetting == nil) or (ns.GetSetting("showWhisperBadge") ~= false)
        local unread = (showW and ns.Integrations and type(ns.Integrations.GetUnreadWhisperCount) == "function")
            and ns.Integrations:GetUnreadWhisperCount()
            or 0
        if unread > 0 then
            whisperBtn:SetLabel("W: " .. tostring(unread))
            whisperBtn:Show()
        else
            whisperBtn:Hide()
        end
    end
end

function HUD:Init()
    if not hudFrame then
        CreateHUD()
    end
    ApplyPositionAndScale()
    ApplyLayoutMode()
    SyncVisibility()

    ns.On("SESSION_UPDATED", function() HUD:Refresh() end)
    ns.On("MERCHANT_SCAN_UPDATED", function() HUD:Refresh() end)
    ns.On("PREP_UPDATED", function() HUD:Refresh() end)
    ns.On("GOALS_UPDATED", function() HUD:Refresh() end)
    ns.On("DB_UPDATED", function() HUD:Refresh() end)

    ns.On("SETTINGS_CHANGED", function(key)
        if key == "hudEnabled" then
            SyncVisibility()
        elseif key == "hudScale" or key == "hudPos" then
            ApplyPositionAndScale()
        elseif key == "hudCompact" then
            ApplyLayoutMode()
            HUD:Refresh()
        elseif key == "prepMinFreeBags" or key == "prepMinDurability" or key == "hudLocked" then
            HUD:Refresh()
        end
    end)
end

function HUD:Toggle()
    local cur = ns.GetSetting and ns.GetSetting("hudEnabled")
    local nextVal = (cur == false)
    if ns.SetSetting then
        ns.SetSetting("hudEnabled", nextVal)
    end
    ns.Print("Cockpit HUD " .. (nextVal and "|cff44ee66shown|r." or "|cffff5555hidden|r."))
end

function HUD:ToggleLock()
    local cur = ns.GetSetting and ns.GetSetting("hudLocked")
    local nextVal = not (cur and true or false)
    if ns.SetSetting then
        ns.SetSetting("hudLocked", nextVal)
    end
    ns.Print("Cockpit HUD " .. (nextVal and "|cffffd140locked|r." or "|cff44ee66unlocked|r (drag to move)."))
end
