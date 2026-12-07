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

local suiteBar, suiteLbl, suiteEmptyText
local suiteButtons = {}
local suiteStatusPill, suiteStatusText

local SIBLING_LABELS = {
    ForeverFriends  = "Squad",
    ChronicleWeaver = "Codex",
    RlyehUI         = "RlyehUI",
}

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

local function EnsureSuiteButton(idx)
    if suiteButtons[idx] then return suiteButtons[idx] end
    local btn = ns.UI.CreateButton(suiteBar, 72, 18, "", "SECONDARY", function(self)
        local rec = self._addonRec
        if not rec or not ns.Suite then return end
        if type(rec.isShown) == "function" then
            local ok, shown = pcall(rec.isShown)
            if ok and shown == true and type(ns.Suite.ToggleAddon) == "function" then
                ns.Suite:ToggleAddon(rec.id)
                return
            end
        end
        if type(ns.Suite.OpenAddon) == "function" then
            ns.Suite:OpenAddon(rec.id)
        elseif type(ns.Suite.ToggleAddon) == "function" then
            ns.Suite:ToggleAddon(rec.id)
        end
    end)
    ns.UI.SetFontSize(btn.label, 10)
    btn:SetScript("OnEnter", function(self)
        if not self:IsEnabled() or self._active then return end
        self:SetBackdropColor(unpack(self._style.bgHover))
        self:SetBackdropBorderColor(1.00, 0.78, 0.28, 1.0)
        local rec = self._addonRec
        if GameTooltip and rec then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            local hex = rec.colorHex or "ffd140"
            local ver = (rec.version and rec.version ~= "") and (" v" .. tostring(rec.version)) or ""
            GameTooltip:AddLine("|cff" .. hex .. tostring(rec.name or rec.id) .. "|r" .. ver, 1, 1, 1)
            if rec.slash and rec.slash ~= "" then
                GameTooltip:AddDoubleLine("Command:", rec.slash, 0.72, 0.68, 0.62, 1, 0.82, 0.25)
            end
            if type(rec.getSummary) == "function" then
                local ok, s = pcall(rec.getSummary)
                if ok and type(s) == "string" and s ~= "" then
                    GameTooltip:AddLine(s, 0.85, 0.85, 0.85, true)
                elseif ok and type(s) == "table" and type(s.text) == "string" and s.text ~= "" then
                    GameTooltip:AddLine(s.text, 0.85, 0.85, 0.85, true)
                end
            end
            GameTooltip:AddLine("Click to open / toggle", 0.40, 0.90, 0.50)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetActiveStyle(self._active)
        if GameTooltip then GameTooltip:Hide() end
    end)
    suiteButtons[idx] = btn
    return btn
end

local function RefreshSuiteBar()
    if not suiteBar then return end
    for i = 1, #suiteButtons do
        suiteButtons[i]:Hide()
    end

    if not ns.Suite then
        if suiteEmptyText then suiteEmptyText:Show() end
        if suiteStatusText then suiteStatusText:SetText("|cff9e968cSuite: Standalone|r") end
        if suiteStatusPill then suiteStatusPill:SetWidth(140) end
        return
    end

    local siblings = (type(ns.Suite.GetAddons) == "function") and ns.Suite:GetAddons("GoHam") or {}
    local anchor = suiteLbl
    for i = 1, #siblings do
        local rec = siblings[i]
        local btn = EnsureSuiteButton(i)
        local lbl = SIBLING_LABELS[rec.id] or rec.shortLabel or rec.name or rec.id
        local hex = rec.colorHex or "ffd140"
        btn._addonRec = rec
        btn:SetLabel("|cff" .. hex .. tostring(lbl) .. "|r")
        local w = math.max(62, math.min(118, math.floor((btn.label:GetStringWidth() or 40) + 18)))
        btn:SetWidth(w)
        btn:ClearAllPoints()
        btn:SetPoint("LEFT", anchor, "RIGHT", (i == 1) and 8 or 6, 0)
        btn:Show()
        anchor = btn
    end

    if suiteEmptyText then
        if #siblings == 0 then
            suiteEmptyText:Show()
        else
            suiteEmptyText:Hide()
        end
    end

    local allClaims = (type(ns.Suite.GetAllClaims) == "function") and ns.Suite:GetAllClaims() or {}
    local totalClaims = #allClaims
    local yielded = 0
    for i = 1, totalClaims do
        if allClaims[i].owner and allClaims[i].owner ~= "GoHam" then
            yielded = yielded + 1
        end
    end
    local uiHost = (type(ns.Suite.GetUIHost) == "function") and ns.Suite:GetUIHost() or nil
    local thirdParty = (type(ns.Suite.GetDetectedThirdPartyList) == "function") and ns.Suite:GetDetectedThirdPartyList() or {}

    local statusStr
    if uiHost then
        local hName = ns.PlainString(uiHost.name) or "RlyehUI"
        if yielded > 0 then
            statusStr = string.format("|cff66ccff%s|r | |cff44ee66Dedup: %d|r", hName, yielded)
        else
            statusStr = string.format("|cff66ccff%s|r | |cffffd140%d claims|r", hName, totalClaims)
        end
        suiteStatusPill:SetBackdropBorderColor(0.28, 0.66, 0.98, 0.90)
    elseif yielded > 0 then
        statusStr = string.format("|cff44ee66Dedup Active (%d yielded)|r", yielded)
        suiteStatusPill:SetBackdropBorderColor(0.26, 0.88, 0.42, 0.90)
    elseif #siblings > 0 then
        statusStr = string.format("|cffffd140Suite Linked (%d addons)|r", #siblings + 1)
        suiteStatusPill:SetBackdropBorderColor(0.85, 0.62, 0.20, 0.90)
    elseif #thirdParty > 0 then
        statusStr = string.format("|cff9e968cStandalone (%d 3rd-party)|r", #thirdParty)
        suiteStatusPill:SetBackdropBorderColor(0.44, 0.32, 0.18, 0.85)
    else
        statusStr = "|cff9e968cSuite: Standalone|r"
        suiteStatusPill:SetBackdropBorderColor(0.44, 0.32, 0.18, 0.85)
    end

    suiteStatusText:SetText(statusStr)
    local pw = math.max(136, math.min(270, math.floor((suiteStatusText:GetStringWidth() or 120) + 18)))
    suiteStatusPill:SetWidth(pw)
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
    contentHost:SetPoint("BOTTOMRIGHT", hubFrame, "BOTTOMRIGHT", -16, 40)

    -- Bottom 24px Suite Switcher Bar
    suiteBar = CreateFrame("Frame", nil, hubFrame, "BackdropTemplate")
    suiteBar:SetPoint("BOTTOMLEFT", hubFrame, "BOTTOMLEFT", 16, 10)
    suiteBar:SetPoint("BOTTOMRIGHT", hubFrame, "BOTTOMRIGHT", -16, 10)
    suiteBar:SetHeight(24)
    ns.UI.ApplyBackdrop(suiteBar, "PILL", { 0.08, 0.06, 0.06, 0.96 }, { 0.44, 0.32, 0.18, 0.85 })

    suiteLbl = suiteBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    suiteLbl:SetPoint("LEFT", suiteBar, "LEFT", 10, 0)
    suiteLbl:SetText("|cffffd140Suite:|r")
    ns.UI.SetFontSize(suiteLbl, 10)

    suiteEmptyText = suiteBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    suiteEmptyText:SetPoint("LEFT", suiteLbl, "RIGHT", 8, 0)
    suiteEmptyText:SetText("|cff888078Standalone Mode (no sibling Suite addons)|r")
    ns.UI.SetFontSize(suiteEmptyText, 10)

    suiteStatusPill = CreateFrame("Button", nil, suiteBar, "BackdropTemplate")
    suiteStatusPill:SetSize(160, 18)
    suiteStatusPill:SetPoint("RIGHT", suiteBar, "RIGHT", -6, 0)
    ns.UI.ApplyBackdrop(suiteStatusPill, "PILL", { 0.11, 0.08, 0.07, 0.96 }, { 0.44, 0.32, 0.18, 0.85 })
    suiteStatusPill:SetScript("OnClick", function()
        Hub:ShowTab("FORGE")
    end)
    suiteStatusPill:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cffff8811ForeverSuite|r Status & Dedup", 1, 0.82, 0.25)
        if ns.Suite then
            local claims = type(ns.Suite.GetAllClaims) == "function" and ns.Suite:GetAllClaims() or {}
            if #claims > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("Feature Ownership:", 0.92, 0.86, 0.76)
                for i = 1, #claims do
                    local c = claims[i]
                    local ownerTag = (c.owner == "GoHam") and "|cffff8811GoHam!|r" or ("|cff44ee66" .. tostring(c.owner) .. "|r")
                    GameTooltip:AddDoubleLine("  " .. tostring(c.key), ownerTag .. " (p" .. tostring(c.priority) .. ")", 0.75, 0.70, 0.65, 1, 1, 1)
                end
            end
            local tp = type(ns.Suite.GetDetectedThirdPartyList) == "function" and ns.Suite:GetDetectedThirdPartyList() or {}
            if #tp > 0 then
                local names = {}
                for i = 1, #tp do names[#names + 1] = tp[i].label end
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine("3rd-Party Detected:", table.concat(names, ", "), 0.72, 0.88, 1.0, 0.85, 0.85, 0.85)
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to open FORGE settings", 0.72, 0.72, 0.72)
        GameTooltip:Show()
    end)
    suiteStatusPill:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    suiteStatusText = suiteStatusPill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    suiteStatusText:SetPoint("CENTER", suiteStatusPill, "CENTER", 0, 0)
    ns.UI.SetFontSize(suiteStatusText, 10)
    suiteStatusText:SetText("|cff9e968cSuite: Standalone|r")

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

    if ns.Suite and type(ns.Suite.RegisterFrame) == "function" then
        ns.Suite:RegisterFrame("GoHam", "HubFrame", hubFrame, "WINDOW")
    end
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

    if ns.Suite and type(ns.Suite.On) == "function" then
        local function OnSuiteUpdated()
            if hubFrame and hubFrame:IsShown() then
                RefreshSuiteBar()
            end
        end
        ns.Suite:On("ADDON_REGISTERED", OnSuiteUpdated)
        ns.Suite:On("CLAIM_CHANGED", OnSuiteUpdated)
        ns.Suite:On("UI_HOST_REGISTERED", OnSuiteUpdated)
    end

    RefreshSuiteBar()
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
    RefreshSuiteBar()
    EnsureTabPage(activeTab):Show()
    RefreshActiveTab()
end

function Hub:IsShown()
    return hubFrame and hubFrame:IsShown() or false
end
