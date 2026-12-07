-- =========================================================================
-- UI/TabSession.lua
-- Live Session Cockpit: 5 KPI Cards, Loot/Zone Ledger, Actions & Archive
-- =========================================================================
local _, ns = ...

local TabSession = {}
ns.TabSession = TabSession

local root
local cards = {}
local ledgerMode = "LOOT" -- "LOOT" or "ZONE"
local toggleBtn, ledgerTitle, ledgerSub
local pauseBtn
local ledgerScroll, ledgerRows = nil, {}
local archiveScroll, archiveRows = nil, {}

local function CreateForgedScroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, sf)
    child:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, 0)
    child:SetWidth(100)
    child:SetHeight(1)
    sf:SetScrollChild(child)

    local sb = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    sb:SetWidth(10)
    sb:SetOrientation("VERTICAL")
    sb:SetMinMaxValues(0, 0)
    sb:SetValue(0)
    ns.UI.ApplyBackdrop(sb, "PILL", { 0.05, 0.04, 0.04, 0.95 }, { 0.35, 0.26, 0.16, 0.85 })

    local thumb = sb:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 28)
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(0.88, 0.56, 0.16, 0.95)
    sb:SetThumbTexture(thumb)

    sb:SetScript("OnValueChanged", function(_, val)
        sf:SetVerticalScroll(val)
    end)

    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, delta)
        local cur = sb:GetValue() or 0
        local _, maxV = sb:GetMinMaxValues()
        local step = 32
        local nextV = ns.Clamp(cur - (delta * step), 0, maxV or 0)
        sb:SetValue(nextV)
    end)

    sf:SetScript("OnSizeChanged", function(self, w)
        if w and w > 0 then
            child:SetWidth(w)
        end
    end)

    local function UpdateRange(contentH)
        local viewH = sf:GetHeight() or 1
        local maxScroll = math.max(0, (contentH or 0) - viewH)
        child:SetHeight(math.max(viewH, contentH or 1))
        sb:SetMinMaxValues(0, maxScroll)
        if sb:GetValue() > maxScroll then
            sb:SetValue(maxScroll)
        end
        if maxScroll > 0 then
            sb:Show()
        else
            sb:Hide()
            sb:SetValue(0)
        end
    end

    return sf, child, sb, UpdateRange
end

local function EnsureLedgerRow(parent, idx)
    if ledgerRows[idx] then return ledgerRows[idx] end
    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetHeight(28)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.70 })

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local mainText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mainText:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    mainText:SetPoint("RIGHT", row, "RIGHT", -135, 0)
    mainText:SetJustifyH("LEFT")
    mainText:SetWordWrap(false)
    row.mainText = mainText

    local qtyText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    qtyText:SetPoint("RIGHT", row, "RIGHT", -84, 0)
    qtyText:SetWidth(46)
    qtyText:SetJustifyH("RIGHT")
    row.qtyText = qtyText

    local valText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    valText:SetWidth(74)
    valText:SetJustifyH("RIGHT")
    row.valText = valText

    row:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(0.95, 0.70, 0.22, 1.0)
        if GameTooltip and self._linkOrId then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if type(self._linkOrId) == "string" and string.find(self._linkOrId, "|H") then
                pcall(GameTooltip.SetHyperlink, GameTooltip, self._linkOrId)
            elseif tonumber(self._linkOrId) then
                pcall(GameTooltip.SetItemByID, GameTooltip, tonumber(self._linkOrId))
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0.36, 0.26, 0.15, 0.70)
        if GameTooltip then GameTooltip:Hide() end
    end)

    ledgerRows[idx] = row
    return row
end

local function EnsureArchiveRow(parent, idx)
    if archiveRows[idx] then return archiveRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(44)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.38, 0.28, 0.16, 0.75 })

    local topLeft = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    topLeft:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -6)
    topLeft:SetPoint("RIGHT", row, "RIGHT", -85, 0)
    topLeft:SetJustifyH("LEFT")
    topLeft:SetWordWrap(false)
    row.topLeft = topLeft

    local topRight = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topRight:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
    topRight:SetJustifyH("RIGHT")
    row.topRight = topRight

    local botLeft = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    botLeft:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 6)
    botLeft:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    botLeft:SetJustifyH("LEFT")
    botLeft:SetWordWrap(false)
    botLeft:SetTextColor(0.72, 0.67, 0.61, 1.0)
    row.botLeft = botLeft

    archiveRows[idx] = row
    return row
end

function TabSession:Create(parent)
    root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints(parent)

    -- Top KPI Row: 5 stat cards across 828px
    local cardW, cardH, gap = 158, 64, 9
    local specs = {
        { key = "xp",     title = "XP / HOUR",         color = ns.COLORS.BLUE },
        { key = "gph",    title = "NET GOLD / HOUR",   color = ns.COLORS.GOLD },
        { key = "profit", title = "SESSION PROFIT",    color = ns.COLORS.GREEN },
        { key = "kills",  title = "KILLS/H & COMBAT",  color = ns.COLORS.EMBER },
        { key = "prep",   title = "BAGS & DURABILITY", color = ns.COLORS.ORANGE },
    }
    for i = 1, #specs do
        local s = specs[i]
        local c = ns.UI.CreateStatCard(root, cardW, cardH, s.title, "--", s.color)
        c:SetPoint("TOPLEFT", root, "TOPLEFT", (i - 1) * (cardW + gap), 0)
        ns.UI.SetFontSize(c.value, 14, "OUTLINE")
        cards[s.key] = c
    end

    -- Left Panel: Loot & Zone Ledger
    local leftPanel = CreateFrame("Frame", nil, root, "BackdropTemplate")
    leftPanel:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -72)
    leftPanel:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
    leftPanel:SetWidth(452)
    ns.UI.ApplyBackdrop(leftPanel, "PANEL")

    ledgerTitle = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ledgerTitle:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 12, -10)
    ledgerTitle:SetText("|cffffd140LOOT DROPS LEDGER|r")

    ledgerSub = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ledgerSub:SetPoint("TOPLEFT", ledgerTitle, "BOTTOMLEFT", 0, -2)
    ledgerSub:SetTextColor(0.68, 0.63, 0.57, 1.0)
    ledgerSub:SetText("0 drops recorded")

    toggleBtn = ns.UI.CreateButton(leftPanel, 134, 24, "Zone Breakdown", "SECONDARY", function()
        if ledgerMode == "LOOT" then
            ledgerMode = "ZONE"
        elseif ledgerMode == "ZONE" then
            ledgerMode = "DUNGEON"
        else
            ledgerMode = "LOOT"
        end
        TabSession:Refresh()
    end)
    toggleBtn:SetPoint("TOPRIGHT", leftPanel, "TOPRIGHT", -10, -10)

    local sf, lChild, lSb, lUpdate = CreateForgedScroll(leftPanel)
    sf:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 10, -44)
    sf:SetPoint("BOTTOMRIGHT", leftPanel, "BOTTOMRIGHT", -24, 10)
    lSb:SetPoint("TOPLEFT", sf, "TOPRIGHT", 4, 0)
    lSb:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 4, 0)
    ledgerScroll = { sf = sf, child = lChild, update = lUpdate }

    -- Right Top: Action Bar
    local actionPanel = CreateFrame("Frame", nil, root, "BackdropTemplate")
    actionPanel:SetPoint("TOPLEFT", leftPanel, "TOPRIGHT", 10, 0)
    actionPanel:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, -72)
    actionPanel:SetHeight(92)
    ns.UI.ApplyBackdrop(actionPanel, "PANEL")

    local actHdr = actionPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    actHdr:SetPoint("TOPLEFT", actionPanel, "TOPLEFT", 12, -8)
    actHdr:SetText("|cffffd140SESSION CONTROLS & REPORT|r")

    pauseBtn = ns.UI.CreateButton(actionPanel, 166, 26, "Pause Session", "PRIMARY", function()
        if ns.Session and type(ns.Session.TogglePause) == "function" then
            ns.Session:TogglePause()
            TabSession:Refresh()
        end
    end)
    pauseBtn:SetPoint("TOPLEFT", actHdr, "BOTTOMLEFT", 0, -6)

    local resetBtn = ns.UI.CreateButton(actionPanel, 166, 26, "Reset & Archive", "DANGER", function()
        if ns.Session and type(ns.Session.Reset) == "function" then
            ns.Session:Reset(true)
            TabSession:Refresh()
        end
    end)
    resetBtn:SetPoint("LEFT", pauseBtn, "RIGHT", 10, 0)

    local repLabel = actionPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    repLabel:SetPoint("BOTTOMLEFT", actionPanel, "BOTTOMLEFT", 12, 13)
    repLabel:SetText("Report to Chat:")
    repLabel:SetTextColor(0.80, 0.75, 0.68, 1.0)

    local sayBtn = ns.UI.CreateButton(actionPanel, 72, 22, "Say", "SECONDARY", function()
        if ns.Session and type(ns.Session.ReportToChat) == "function" then
            ns.Session:ReportToChat("SAY")
        end
    end)
    sayBtn:SetPoint("LEFT", repLabel, "RIGHT", 10, 0)

    local partyBtn = ns.UI.CreateButton(actionPanel, 72, 22, "Party", "SECONDARY", function()
        if ns.Session and type(ns.Session.ReportToChat) == "function" then
            ns.Session:ReportToChat("PARTY")
        end
    end)
    partyBtn:SetPoint("LEFT", sayBtn, "RIGHT", 6, 0)

    local guildBtn = ns.UI.CreateButton(actionPanel, 72, 22, "Guild", "SECONDARY", function()
        if ns.Session and type(ns.Session.ReportToChat) == "function" then
            ns.Session:ReportToChat("GUILD")
        end
    end)
    guildBtn:SetPoint("LEFT", partyBtn, "RIGHT", 6, 0)

    -- Right Bottom: Session Archive
    local archPanel = CreateFrame("Frame", nil, root, "BackdropTemplate")
    archPanel:SetPoint("TOPLEFT", actionPanel, "BOTTOMLEFT", 0, -8)
    archPanel:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    ns.UI.ApplyBackdrop(archPanel, "PANEL")

    local archHdr = archPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    archHdr:SetPoint("TOPLEFT", archPanel, "TOPLEFT", 12, -10)
    archHdr:SetText("|cffffd140SESSION ARCHIVE|r")

    local asf, aChild, aSb, aUpdate = CreateForgedScroll(archPanel)
    asf:SetPoint("TOPLEFT", archPanel, "TOPLEFT", 10, -32)
    asf:SetPoint("BOTTOMRIGHT", archPanel, "BOTTOMRIGHT", -24, 10)
    aSb:SetPoint("TOPLEFT", asf, "TOPRIGHT", 4, 0)
    aSb:SetPoint("BOTTOMLEFT", asf, "BOTTOMRIGHT", 4, 0)
    archiveScroll = { sf = asf, child = aChild, update = aUpdate }

    ns.On("SESSION_UPDATED", function()
        if root and root:IsVisible() then TabSession:Refresh() end
    end)
    ns.On("LOOT_RECORDED", function()
        if root and root:IsVisible() then TabSession:Refresh() end
    end)
    ns.On("MERCHANT_SCAN_UPDATED", function()
        if root and root:IsVisible() then TabSession:Refresh() end
    end)
    ns.On("PREP_UPDATED", function()
        if root and root:IsVisible() then TabSession:Refresh() end
    end)

    return root
end

function TabSession:Refresh()
    if not root then return end

    local m = (ns.Session and type(ns.Session.GetMetrics) == "function") and (ns.Session:GetMetrics() or {}) or {}
    local prep = (ns.Prep and type(ns.Prep.GetReport) == "function") and (ns.Prep:GetReport() or {}) or {}
    local bags = (ns.Merchant and type(ns.Merchant.GetBagStats) == "function") and (ns.Merchant:GetBagStats() or {}) or {}

    local paused = m.paused or m.isPaused
    pauseBtn:SetLabel(paused and "Resume Session" or "Pause Session")
    pauseBtn:SetActiveStyle(paused)

    -- 1. XP/h & ETA (or Rep/h)
    if m.isMaxLevel then
        cards.xp.title:SetText("REP / HOUR")
        cards.xp:SetValue(ns.FormatNumber(m.repPerHour or 0) .. "/h", 0.35, 0.72, 1.0)
    else
        cards.xp.title:SetText("XP/H & ETA")
        local eta = ns.FormatETA(m.etaToDing or m.etaSeconds or m.levelEta or m.xpEta or m.eta)
        cards.xp:SetValue(ns.FormatNumber(m.xpPerHour or 0) .. " (" .. eta .. ")", 0.35, 0.72, 1.0)
    end

    -- 2. Net Gold/h
    local netGph = m.netGoldPerHour or m.goldPerHour or 0
    if netGph < 0 then
        cards.gph:SetValue(ns.FormatMoneyShort(netGph) .. "/h", 0.92, 0.25, 0.22)
    else
        cards.gph:SetValue(ns.FormatMoneyShort(netGph) .. "/h", 1.0, 0.82, 0.25)
    end

    -- 3. Session Net Profit
    local netProfit = m.netProfitCopper or m.netProfit or m.netGold or 0
    if netProfit < 0 then
        cards.profit:SetValue(ns.FormatMoneyShort(netProfit), 0.92, 0.25, 0.22)
    else
        cards.profit:SetValue(ns.FormatMoneyShort(netProfit), 0.26, 0.88, 0.42)
    end

    -- 4. Kills/h & Combat%
    local kph = ns.FormatNumber(m.killsPerHour or 0)
    local comb = math.floor((m.combatPct or m.combatPercent or 0) + 0.5)
    cards.kills:SetValue(string.format("%s/h  %d%%", kph, comb), 1.0, 0.52, 0.14)

    -- 5. Bags & Durability
    local freeB = bags.freeNormalSlots or bags.freeSlots or prep.freeBags or 0
    local totB = bags.totalNormalSlots or bags.totalSlots or prep.totalSlots or 0
    local dur = math.floor((prep.lowestDurability or prep.durabilityPct or prep.minDurability or prep.durability or 100) + 0.5)
    cards.prep:SetValue(string.format("%d/%d | %d%%", freeB, totB, dur), 0.96, 0.88, 0.72)

    -- Ledger List
    for i = 1, #ledgerRows do
        ledgerRows[i]:Hide()
    end

    local elapsed = m.activeSeconds or m.elapsed or m.duration or 0
    local yOff = 0
    if ledgerMode == "LOOT" then
        ledgerTitle:SetText("|cffffd140LOOT DROPS LEDGER|r")
        toggleBtn:SetLabel("Zone Breakdown")
        local items = (ns.Session and type(ns.Session.GetLootList) == "function") and (ns.Session:GetLootList("VALUE") or {}) or {}
        local matsPart = (m.matsCount and m.matsCount > 0)
            and string.format(" | Mats: %s (%s/h)", ns.FormatNumber(m.matsCount), ns.FormatNumber(math.floor((m.matsPerHour or 0) + 0.5)))
            or ""
        ledgerSub:SetText(string.format("%d item(s) | %s%s", #items, ns.FormatDuration(elapsed), matsPart))

        for i = 1, #items do
            local it = items[i]
            local row = EnsureLedgerRow(ledgerScroll.child, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ledgerScroll.child, "TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", ledgerScroll.child, "TOPRIGHT", 0, -yOff)
            row.icon:SetTexture(it.icon or ns.GetItemIconSafe(it.itemID))
            local q = it.quality or 1
            local qHex = (ns.QUALITY_COLORS[q] and ns.QUALITY_COLORS[q].hex) or "ffffff"
            local display = it.link or ("|cff" .. qHex .. (it.name or ("Item #" .. tostring(it.itemID or "?"))) .. "|r")
            row.mainText:SetText(display)
            local cnt = it.count or it.stackCount or 1
            row.qtyText:SetText("x" .. ns.FormatNumber(cnt))
            local val = it.totalPrice or it.totalValue or it.value or ((it.unitPrice or it.vendorPrice or 0) * cnt)
            row.valText:SetText(val > 0 and ns.FormatMoneyShort(val) or "|cff777777--|r")
            row._linkOrId = it.link or it.itemID
            row:Show()
            yOff = yOff + 31
        end
    elseif ledgerMode == "ZONE" then
        ledgerTitle:SetText("|cffffd140ZONE BREAKDOWN|r")
        toggleBtn:SetLabel("Dungeon Runs")
        local zones = (ns.Session and type(ns.Session.GetZoneList) == "function") and (ns.Session:GetZoneList() or {}) or {}
        ledgerSub:SetText(string.format("%d zone(s) visited | Elapsed: %s", #zones, ns.FormatDuration(elapsed)))

        for i = 1, #zones do
            local z = zones[i]
            local row = EnsureLedgerRow(ledgerScroll.child, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ledgerScroll.child, "TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", ledgerScroll.child, "TOPRIGHT", 0, -yOff)
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
            row.mainText:SetText(string.format("|cffffd140%s|r  |cff999999(%s)|r", z.zone or z.name or "Unknown", ns.FormatDuration(z.seconds or z.duration or z.elapsed or 0)))
            row.qtyText:SetText(ns.FormatNumber(z.kills or 0) .. " K")
            local zVal = z.netCopper or z.netProfit or z.gold or z.lootValue or 0
            row.valText:SetText(ns.FormatMoneyShort(zVal))
            row._linkOrId = nil
            row:Show()
            yOff = yOff + 31
        end
    else
        ledgerTitle:SetText("|cffffd140DUNGEON RUN ECONOMICS|r")
        toggleBtn:SetLabel("Loot Drops")
        local runs = (ns.Session and type(ns.Session.GetDungeonRuns) == "function") and (ns.Session:GetDungeonRuns() or {}) or {}
        ledgerSub:SetText(string.format("%d dungeon run(s) tracked (FDJ companion)", #runs))

        for i = 1, #runs do
            local r = runs[i]
            local row = EnsureLedgerRow(ledgerScroll.child, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ledgerScroll.child, "TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", ledgerScroll.child, "TOPRIGHT", 0, -yOff)
            row.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
            local liveTag = r.isActive and "|cff44ee66[LIVE]|r " or ""
            row.mainText:SetText(string.format("%s|cffffd140%s|r |cff999999(%s)|r", liveTag, r.dungeon or "Dungeon", ns.FormatDuration(r.duration or 0)))
            row.qtyText:SetText(ns.FormatNumber(r.kills or 0) .. " K")
            row.valText:SetText(ns.FormatMoneyShort(r.netProfitCopper or 0))
            row._linkOrId = nil
            row:Show()
            yOff = yOff + 31
        end
    end
    ledgerScroll.update(yOff)

    -- Session Archive
    for i = 1, #archiveRows do
        archiveRows[i]:Hide()
    end

    local history = (ns.Session and type(ns.Session.GetHistory) == "function") and (ns.Session:GetHistory() or {}) or {}
    local ay = 0
    for i = 1, #history do
        local h = history[i]
        local row = EnsureArchiveRow(archiveScroll.child, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", archiveScroll.child, "TOPLEFT", 0, -ay)
        row:SetPoint("TOPRIGHT", archiveScroll.child, "TOPRIGHT", 0, -ay)

        local zName = h.zone or "Session"
        local durStr = ns.FormatDuration(h.duration or h.elapsed or 0)
        row.topLeft:SetText(string.format("|cffffd140%s|r |cff9e968c(%s)|r", zName, durStr))
        row.topRight:SetText(ns.FormatMoneyShort(h.netProfitCopper or h.netProfit or 0))
        row.botLeft:SetText(string.format("%s kills | %s XP/h | %s/h",
            ns.FormatNumber(h.kills or 0),
            ns.FormatNumber(h.xpPerHour or 0),
            ns.FormatMoneyShort(h.goldPerHour or 0)))
        row:Show()
        ay = ay + 48
    end
    archiveScroll.update(ay)
end
