-- =========================================================================
-- UI/HubFrame.lua
-- Main 860x580 Molten Forge Command Center & 5-Tab Navigation
-- =========================================================================
local _, ns = ...

local Hub = {}
ns.Hub = Hub

local hubFrame
local contentHost
local tabButtons = {}
local tabPages = {}
local activeTab = "SESSION"

local readinessPill, readinessText
local profitPill, profitText

local TABS = {
    { key = "SESSION", label = "SESSION" },
    { key = "PREP",    label = "PREP" },
    { key = "GOALS",   label = "GOALS" },
    { key = "ALTS",    label = "ALTS" },
    { key = "FORGE",   label = "FORGE" },
}

local function ApplyPosition()
    if not hubFrame then return end
    local pos = ns.GetSetting and ns.GetSetting("hubPos")
    hubFrame:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        hubFrame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 20)
    else
        hubFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
end

local function EnsureTabPage(key)
    if tabPages[key] then
        return tabPages[key]
    end
    local page = CreateFrame("Frame", nil, contentHost)
    page:SetAllPoints(contentHost)
    page:Hide()
    tabPages[key] = page

    if key == "SESSION" and ns.TabSession and type(ns.TabSession.Create) == "function" then
        ns.TabSession:Create(page)
    elseif key == "PREP" and ns.TabPrep and type(ns.TabPrep.Create) == "function" then
        ns.TabPrep:Create(page)
    elseif key == "GOALS" and ns.TabGoals and type(ns.TabGoals.Create) == "function" then
        ns.TabGoals:Create(page)
    elseif key == "ALTS" and ns.TabAlts and type(ns.TabAlts.Create) == "function" then
        ns.TabAlts:Create(page)
    elseif key == "FORGE" and ns.TabForge and type(ns.TabForge.Create) == "function" then
        ns.TabForge:Create(page)
    end

    return page
end

local function RefreshActiveTab()
    if activeTab == "SESSION" and ns.TabSession and type(ns.TabSession.Refresh) == "function" then
        ns.TabSession:Refresh()
    elseif activeTab == "PREP" and ns.TabPrep and type(ns.TabPrep.Refresh) == "function" then
        ns.TabPrep:Refresh()
    elseif activeTab == "GOALS" and ns.TabGoals and type(ns.TabGoals.Refresh) == "function" then
        ns.TabGoals:Refresh()
    elseif activeTab == "ALTS" and ns.TabAlts and type(ns.TabAlts.Refresh) == "function" then
        ns.TabAlts:Refresh()
    elseif activeTab == "FORGE" and ns.TabForge and type(ns.TabForge.Refresh) == "function" then
        ns.TabForge:Refresh()
    end
end

local function RefreshHeaderPills()
    if not hubFrame then return end

    local report = (ns.Prep and type(ns.Prep.GetReport) == "function") and (ns.Prep:GetReport() or {}) or {}
    local score = math.floor(ns.Clamp(tonumber(report.score) or 100, 0, 100) + 0.5)
    local status = string.upper(tostring(report.status or ((score >= 85 and "READY") or (score >= 55 and "WARN") or "CRITICAL")))

    if status == "READY" or status == "OK" then
        readinessPill:SetBackdropBorderColor(0.26, 0.88, 0.42, 0.95)
        readinessText:SetText(string.format("Readiness: |cff44ee66%d%% READY|r", score))
    elseif status == "WARN" or status == "WARNING" then
        readinessPill:SetBackdropBorderColor(1.00, 0.80, 0.22, 0.95)
        readinessText:SetText(string.format("Readiness: |cffffd140%d%% WARN|r", score))
    else
        readinessPill:SetBackdropBorderColor(0.92, 0.22, 0.20, 0.95)
        readinessText:SetText(string.format("Readiness: |cffff5555%d%% CRIT|r", score))
    end

    local m = (ns.Session and type(ns.Session.GetMetrics) == "function") and (ns.Session:GetMetrics() or {}) or {}
    local profit = m.netProfitCopper or m.netProfit or m.netGold or 0
    if profit < 0 then
        profitPill:SetBackdropBorderColor(0.92, 0.22, 0.20, 0.95)
    else
        profitPill:SetBackdropBorderColor(1.00, 0.74, 0.22, 0.95)
    end
    profitText:SetText("Session Profit: " .. ns.FormatMoneyShort(profit))
end

local function CreateHubFrame()
    hubFrame = CreateFrame("Frame", "GoHamHubFrame", UIParent, "BackdropTemplate")
    hubFrame:SetSize(860, 580)
    hubFrame:SetFrameStrata("HIGH")
    hubFrame:SetFrameLevel(10)
    hubFrame:SetClampedToScreen(true)
    hubFrame:EnableMouse(true)
    hubFrame:SetMovable(true)
    hubFrame:RegisterForDrag("LeftButton")
    ns.UI.ApplyBackdrop(hubFrame, "WINDOW")
    hubFrame:Hide()

    if type(UISpecialFrames) == "table" then
        local found = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "GoHamHubFrame" then
                found = true
                break
            end
        end
        if not found then
            table.insert(UISpecialFrames, "GoHamHubFrame")
        end
    end

    -- Header Bar
    local header = CreateFrame("Frame", nil, hubFrame, "BackdropTemplate")
    header:SetPoint("TOPLEFT", hubFrame, "TOPLEFT", 14, -14)
    header:SetPoint("TOPRIGHT", hubFrame, "TOPRIGHT", -14, -14)
    header:SetHeight(60)
    ns.UI.ApplyBackdrop(header, "PANEL", { 0.10, 0.07, 0.06, 0.96 }, { 0.68, 0.48, 0.20, 0.95 })

    local iconFrame = CreateFrame("Frame", nil, header, "BackdropTemplate")
    iconFrame:SetSize(44, 44)
    iconFrame:SetPoint("LEFT", header, "LEFT", 10, 0)
    ns.UI.ApplyBackdrop(iconFrame, "PILL", { 0.06, 0.05, 0.05, 1.0 }, { 1.00, 0.72, 0.22, 1.0 })

    local iconTex = iconFrame:CreateTexture(nil, "ARTWORK")
    iconTex:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 3, -3)
    iconTex:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -3, 3)
    iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconTex:SetTexture(ns.MEDIA.ICON)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 10, -2)
    ns.UI.SetFontSize(title, 20, "OUTLINE")
    title:SetText("|cffff8811Go|r|cffffd140Ham!|r")

    local ver = ns.GetAddonVersion and ns.GetAddonVersion() or "2.0.0"
    local subtitle = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subtitle:SetPoint("BOTTOMLEFT", iconFrame, "BOTTOMRIGHT", 10, 2)
    subtitle:SetText("|cff9ea6b3Cockpit Command Center v" .. ver .. "|r")

    -- Readiness Score Pill
    readinessPill = CreateFrame("Button", nil, header, "BackdropTemplate")
    readinessPill:SetSize(196, 34)
    readinessPill:SetPoint("RIGHT", header, "RIGHT", -262, 0)
    ns.UI.ApplyBackdrop(readinessPill, "PILL", { 0.08, 0.06, 0.06, 0.96 }, { 0.26, 0.88, 0.42, 0.95 })
    readinessPill:SetScript("OnClick", function()
        Hub:ShowTab("PREP")
    end)

    readinessText = readinessPill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    readinessText:SetPoint("CENTER", readinessPill, "CENTER", 0, 0)
    readinessText:SetText("Readiness: 100% READY")

    -- Session Net Profit Pill
    profitPill = CreateFrame("Button", nil, header, "BackdropTemplate")
    profitPill:SetSize(206, 34)
    profitPill:SetPoint("RIGHT", header, "RIGHT", -48, 0)
    ns.UI.ApplyBackdrop(profitPill, "PILL", { 0.14, 0.10, 0.06, 0.98 }, { 1.00, 0.74, 0.22, 0.95 })
    profitPill:SetScript("OnClick", function()
        Hub:ShowTab("SESSION")
    end)

    profitText = profitPill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    profitText:SetPoint("CENTER", profitPill, "CENTER", 0, 0)
    profitText:SetText("Session Profit: 0c")

    -- Close Button
    local closeBtn = ns.UI.CreateButton(header, 30, 30, "X", "DANGER", function()
        hubFrame:Hide()
    end)
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -10, 0)

    -- Tab Bar
    local tabBar = CreateFrame("Frame", nil, hubFrame)
    tabBar:SetPoint("TOPLEFT", hubFrame, "TOPLEFT", 16, -80)
    tabBar:SetPoint("TOPRIGHT", hubFrame, "TOPRIGHT", -16, -80)
    tabBar:SetHeight(32)

    local btnW = 158
    local gap = 9
    for i = 1, #TABS do
        local spec = TABS[i]
        local btn = ns.UI.CreateButton(tabBar, btnW, 30, spec.label, "TAB", function()
            Hub:ShowTab(spec.key)
        end)
        btn._tabKey = spec.key
        btn:SetPoint("LEFT", tabBar, "LEFT", (i - 1) * (btnW + gap), 0)
        tabButtons[spec.key] = btn
    end

    -- Content Host
    contentHost = CreateFrame("Frame", nil, hubFrame)
    contentHost:SetPoint("TOPLEFT", hubFrame, "TOPLEFT", 16, -120)
    contentHost:SetPoint("BOTTOMRIGHT", hubFrame, "BOTTOMRIGHT", -16, 16)

    -- Dragging
    hubFrame:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)

    hubFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        point = ns.PlainString(point) or "CENTER"
        relPoint = ns.PlainString(relPoint) or point
        x = math.floor((ns.PlainNumber(x) or 0) + 0.5)
        y = math.floor((ns.PlainNumber(y) or 0) + 0.5)
        if ns.SetSetting then
            ns.SetSetting("hubPos", { point = point, relPoint = relPoint, x = x, y = y })
        end
    end)

    hubFrame:SetScript("OnShow", function()
        Hub:Refresh()
    end)
end

function Hub:Init()
    if not hubFrame then
        CreateHubFrame()
    end
    ApplyPosition()

    ns.On("DB_UPDATED", function()
        if hubFrame and hubFrame:IsShown() then Hub:Refresh() end
    end)
    ns.On("SESSION_UPDATED", function()
        if hubFrame and hubFrame:IsShown() then RefreshHeaderPills() end
    end)
    ns.On("PREP_UPDATED", function()
        if hubFrame and hubFrame:IsShown() then RefreshHeaderPills() end
    end)
    ns.On("SETTINGS_CHANGED", function(key)
        if key == "hubPos" then
            ApplyPosition()
        end
    end)

    for i = 1, #TABS do
        local spec = TABS[i]
        local btn = tabButtons[spec.key]
        if btn then
            btn:SetActiveStyle(spec.key == activeTab)
        end
    end
end

function Hub:ShowTab(key)
    if not hubFrame then
        CreateHubFrame()
        ApplyPosition()
    end

    local upper = key and string.upper(tostring(key)) or "SESSION"
    local valid = false
    for i = 1, #TABS do
        if TABS[i].key == upper then
            valid = true
            break
        end
    end
    if not valid then
        upper = "SESSION"
    end

    activeTab = upper

    for k, page in pairs(tabPages) do
        if k ~= activeTab then
            page:Hide()
        end
    end

    local targetPage = EnsureTabPage(activeTab)
    targetPage:Show()

    for k, btn in pairs(tabButtons) do
        btn:SetActiveStyle(k == activeTab)
    end

    if not hubFrame:IsShown() then
        hubFrame:Show()
    end

    self:Refresh()
end

function Hub:Toggle()
    if not hubFrame then
        CreateHubFrame()
        ApplyPosition()
    end
    if hubFrame:IsShown() then
        hubFrame:Hide()
    else
        self:ShowTab(activeTab or "SESSION")
    end
end

function Hub:Refresh()
    if not hubFrame then return end
    RefreshHeaderPills()
    EnsureTabPage(activeTab):Show()
    RefreshActiveTab()
end

function Hub:IsShown()
    return hubFrame and hubFrame:IsShown() or false
end
