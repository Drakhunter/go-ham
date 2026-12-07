-- =========================================================================
-- UI/TabAlts.lua
-- Realm Character Roster, Offline Rested XP & Cross-Alt Item Search
-- =========================================================================
local _, ns = ...

local TabAlts = {}
ns.TabAlts = TabAlts

local root
local totalGoldText, searchBox, modeLabel
local listScroll, altRows = nil, {}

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
        sb:SetValue(ns.Clamp(cur - (delta * 36), 0, maxV or 0))
    end)

    sf:SetScript("OnSizeChanged", function(_, w)
        if w and w > 0 then child:SetWidth(w) end
    end)

    local function UpdateRange(contentH)
        local viewH = sf:GetHeight() or 1
        local maxScroll = math.max(0, (contentH or 0) - viewH)
        child:SetHeight(math.max(viewH, contentH or 1))
        sb:SetMinMaxValues(0, maxScroll)
        if sb:GetValue() > maxScroll then sb:SetValue(maxScroll) end
        if maxScroll > 0 then sb:Show() else sb:Hide(); sb:SetValue(0) end
    end

    return sf, child, sb, UpdateRange
end

local function EnsureAltRow(parent, idx)
    if altRows[idx] then return altRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(62)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.12, 0.09, 0.08, 0.94 }, { 0.42, 0.30, 0.16, 0.85 })

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("LEFT", row, "LEFT", 10, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local topLeft = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    topLeft:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
    topLeft:SetWidth(310)
    topLeft:SetJustifyH("LEFT")
    topLeft:SetWordWrap(false)
    row.topLeft = topLeft

    local restedBar = ns.UI.CreateProgressBar(row, 190, 14, ns.COLORS.BLUE)
    restedBar:SetPoint("TOPLEFT", row, "TOPLEFT", 330, -8)
    row.restedBar = restedBar

    local topRight = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    topRight:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -9)
    topRight:SetWidth(240)
    topRight:SetJustifyH("RIGHT")
    topRight:SetWordWrap(false)
    row.topRight = topRight

    local botLeft = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    botLeft:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 8)
    botLeft:SetPoint("RIGHT", row, "RIGHT", -240, 0)
    botLeft:SetJustifyH("LEFT")
    botLeft:SetWordWrap(false)
    botLeft:SetTextColor(0.76, 0.71, 0.65, 1.0)
    row.botLeft = botLeft

    local botRight = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    botRight:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 8)
    botRight:SetWidth(220)
    botRight:SetJustifyH("RIGHT")
    botRight:SetWordWrap(false)
    botRight:SetTextColor(0.84, 0.78, 0.66, 1.0)
    row.botRight = botRight

    altRows[idx] = row
    return row
end

local function FormatProfessions(profs)
    if type(profs) == "string" then return profs end
    if type(profs) ~= "table" or #profs == 0 then return "No Professions" end
    local parts = {}
    for i = 1, #profs do
        local p = profs[i]
        if type(p) == "table" then
            if p.rank and p.maxRank then
                parts[#parts + 1] = string.format("%s %d/%d", p.name or "Prof", p.rank, p.maxRank)
            else
                parts[#parts + 1] = tostring(p.name or "Prof")
            end
        elseif type(p) == "string" then
            parts[#parts + 1] = p
        end
    end
    return #parts > 0 and table.concat(parts, " | ") or "No Professions"
end

local function FormatLockouts(locks)
    if type(locks) == "number" then
        return locks > 0 and (tostring(locks) .. " Lockout(s)") or "No Lockouts"
    end
    if type(locks) == "string" then
        return locks ~= "" and locks or "No Lockouts"
    end
    if type(locks) ~= "table" or #locks == 0 then
        return "No Lockouts"
    end
    local names = {}
    for i = 1, math.min(#locks, 3) do
        local l = locks[i]
        if type(l) == "table" then
            names[#names + 1] = l.name or l.instance or "Raid"
        else
            names[#names + 1] = tostring(l)
        end
    end
    local suffix = (#locks > 3) and (" +" .. tostring(#locks - 3)) or ""
    return table.concat(names, ", ") .. suffix
end

local function ExtractRosterData()
    if not ns.Alts or type(ns.Alts.GetRealmRoster) ~= "function" then
        return {}, 0
    end
    local raw, totalGoldRet = ns.Alts:GetRealmRoster()
    if type(raw) ~= "table" then return {}, 0 end

    local chars = raw.chars or raw.roster or raw.characters or raw
    if type(chars) ~= "table" then chars = {} end

    local totalGold = tonumber(totalGoldRet) or tonumber(raw.totalGold)
    if not totalGold then
        totalGold = 0
        for i = 1, #chars do
            totalGold = totalGold + (chars[i].gold or chars[i].money or 0)
        end
    end
    return chars, totalGold
end

function TabAlts:Create(parent)
    root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints(parent)

    -- Top Bar: Realm Gold Pill + Bag/Bank Search
    local topBar = CreateFrame("Frame", nil, root, "BackdropTemplate")
    topBar:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    topBar:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
    topBar:SetHeight(52)
    ns.UI.ApplyBackdrop(topBar, "PANEL")

    local goldPill = CreateFrame("Frame", nil, topBar, "BackdropTemplate")
    goldPill:SetSize(248, 32)
    goldPill:SetPoint("LEFT", topBar, "LEFT", 10, 0)
    ns.UI.ApplyBackdrop(goldPill, "PILL", { 0.14, 0.10, 0.06, 0.96 }, { 0.95, 0.72, 0.22, 0.95 })

    totalGoldText = goldPill:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    totalGoldText:SetPoint("CENTER", goldPill, "CENTER", 0, 0)
    totalGoldText:SetText("Realm Gold: 0c")

    local searchLbl = topBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchLbl:SetPoint("LEFT", goldPill, "RIGHT", 16, 0)
    searchLbl:SetText("Bag & Bank Search:")
    searchLbl:SetTextColor(0.92, 0.86, 0.76, 1.0)

    searchBox = ns.UI.CreateInputBox(topBar, 336, 26, "Search items across all characters...", false, function()
        TabAlts:Refresh()
    end, function()
        TabAlts:Refresh()
    end)
    searchBox:SetPoint("LEFT", searchLbl, "RIGHT", 10, 0)

    local clearBtn = ns.UI.CreateButton(topBar, 74, 26, "Clear", "SECONDARY", function()
        if searchBox then
            searchBox:SetText("")
            searchBox:ClearFocus()
        end
        TabAlts:Refresh()
    end)
    clearBtn:SetPoint("LEFT", searchBox, "RIGHT", 8, 0)

    -- Results / Roster Panel
    local body = CreateFrame("Frame", nil, root, "BackdropTemplate")
    body:SetPoint("TOPLEFT", topBar, "BOTTOMLEFT", 0, -10)
    body:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    ns.UI.ApplyBackdrop(body, "PANEL")

    modeLabel = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    modeLabel:SetPoint("TOPLEFT", body, "TOPLEFT", 12, -10)
    modeLabel:SetText("|cffffd140REALM CHARACTER ROSTER|r")

    local asf, aChild, aSb, aUpdate = CreateForgedScroll(body)
    asf:SetPoint("TOPLEFT", body, "TOPLEFT", 10, -34)
    asf:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -24, 10)
    aSb:SetPoint("TOPLEFT", asf, "TOPRIGHT", 4, 0)
    aSb:SetPoint("BOTTOMLEFT", asf, "BOTTOMRIGHT", 4, 0)
    listScroll = { sf = asf, child = aChild, update = aUpdate }

    ns.On("ALTS_UPDATED", function()
        if root and root:IsVisible() then TabAlts:Refresh() end
    end)

    return root
end

function TabAlts:Refresh()
    if not root then return end

    for i = 1, #altRows do
        altRows[i]:Hide()
    end

    local chars, totalGold = ExtractRosterData()
    totalGoldText:SetText("Realm Gold: " .. ns.FormatMoneyShort(totalGold))

    local query = (searchBox and searchBox:GetText() or ""):match("^%s*(.-)%s*$") or ""
    local yOff = 0

    if query ~= "" then
        local hits = (ns.Alts and type(ns.Alts.SearchItems) == "function") and (ns.Alts:SearchItems(query) or {}) or {}
        modeLabel:SetText(string.format("|cffffd140ACCOUNT-WIDE SEARCH:|r \"%s\" (%d match%s)", query, #hits, #hits == 1 and "" or "es"))

        for i = 1, #hits do
            local hit = hits[i]
            local row = EnsureAltRow(listScroll.child, i)
            row:SetHeight(52)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", 0, -yOff)

            row.icon:Show()
            row.icon:SetTexture(hit.icon or ns.GetItemIconSafe(hit.itemID))
            row.restedBar:Hide()
            row.botRight:SetText("")

            row.topLeft:ClearAllPoints()
            row.topLeft:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 2)
            row.topLeft:SetWidth(480)
            local qHex = (ns.QUALITY_COLORS[hit.quality or 1] and ns.QUALITY_COLORS[hit.quality or 1].hex) or "ffffff"
            row.topLeft:SetText(hit.link or ("|cff" .. qHex .. (hit.name or "Item") .. "|r"))

            row.topRight:SetText(string.format("Total: |cffffd140x%s|r", ns.FormatNumber(hit.totalCount or 0)))

            local owners = hit.owners or hit.locations or hit.breakdown or {}
            local parts = {}
            for j = 1, #owners do
                local o = owners[j]
                local hex = ns.GetClassHex(o.classFile or o.class)
                local b1 = o.bags or o.bagCount or 0
                local b2 = o.bank or o.bankCount or 0
                parts[#parts + 1] = string.format("|cff%s%s|r (%d/%d)", hex, o.name or o.charName or "Alt", b1, b2)
            end
            row.botLeft:ClearAllPoints()
            row.botLeft:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, -2)
            row.botLeft:SetPoint("RIGHT", row, "RIGHT", -12, 0)
            row.botLeft:SetText(#parts > 0 and ("Owners (Bags/Bank): " .. table.concat(parts, ", ")) or "No owner breakdown")

            row:Show()
            yOff = yOff + 56
        end
    else
        modeLabel:SetText(string.format("|cffffd140REALM CHARACTER ROSTER|r (%d character%s)", #chars, #chars == 1 and "" or "s"))

        for i = 1, #chars do
            local c = chars[i]
            local row = EnsureAltRow(listScroll.child, i)
            row:SetHeight(62)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", listScroll.child, "TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", listScroll.child, "TOPRIGHT", 0, -yOff)

            row.icon:Hide()
            row.topLeft:ClearAllPoints()
            row.topLeft:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
            row.topLeft:SetWidth(310)

            local hex = ns.GetClassHex(c.classFile or c.class)
            local lvl = c.level or 1
            local zone = c.zone or "Azeroth"
            row.topLeft:SetText(string.format("|cff%s%s|r  |cffffd140Lv %d|r  |cff9e968c(%s)|r", hex, c.name or c.charName or "Unknown", lvl, zone))

            local restedPct = (ns.Alts and type(ns.Alts.EstimateRestedPct) == "function") and ns.Alts:EstimateRestedPct(c) or (c.restedPct or 0)
            restedPct = ns.Clamp(tonumber(restedPct) or 0, 0, 150)
            row.restedBar:Show()
            if c.isMaxLevel then
                row.restedBar:SetBarColor(ns.COLORS.GOLD[1], ns.COLORS.GOLD[2], ns.COLORS.GOLD[3], 1)
                row.restedBar:SetValue(1, 1, "Max Level")
            else
                row.restedBar:SetBarColor(ns.COLORS.BLUE[1], ns.COLORS.BLUE[2], ns.COLORS.BLUE[3], 1)
                row.restedBar:SetValue(restedPct, 150, string.format("Rested: %.0f%%", restedPct))
            end

            local freeB = c.freeBags or c.freeSlots or 0
            local totB = c.totalBags or c.totalSlots or 0
            row.topRight:SetText(string.format("%s  |  Bags: %d/%d", ns.FormatMoneyShort(c.gold or c.money or 0), freeB, totB))

            row.botLeft:ClearAllPoints()
            row.botLeft:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 12, 8)
            row.botLeft:SetPoint("RIGHT", row, "RIGHT", -240, 0)
            row.botLeft:SetText("Professions: " .. FormatProfessions(c.professions))

            row.botRight:SetText("Lockouts: " .. FormatLockouts(c.lockouts or c.instances))
            row:Show()
            yOff = yOff + 66
        end
    end

    listScroll.update(yOff)
end
