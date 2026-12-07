-- =========================================================================
-- UI/TabPrep.lua
-- Master-Detail Town Prep Inspector: 8 Clickable Checks + Per-Check Detail Views
-- =========================================================================
local _, ns = ...

local TabPrep = {}
ns.TabPrep = TabPrep

local root
local selectedKey = "BAGS"

-- Left panel widgets
local scoreBar, statusBadge
local checkScroll, checkRows = nil, {}

-- Right panel shared header + containers
local detailHeader, detailIcon, detailTitle, detailSub, detailBadge, detailBadgeText
local bagsLayout, fullDetailLayout

-- Layout A ("BAGS"): Bag strip + Trash scroll + Protected Keep-List
local bagStripPills = {}
local trashSummaryText, trashScroll, trashRows = nil, nil, {}
local protectInput, protectScroll, protectRows = nil, nil, {}

-- Layout B (all other 7 checks): Full-height detail scroll + Hearth summary strip
local hearthCard, hearthCardBind, hearthCardCd
local detailScroll, detailEmptyText
local questRows, duraRows, itemRows = {}, {}, {}

local HEADER_TITLES = {
    DURABILITY = "ARMOR DURABILITY BREAKDOWN",
    BAGS       = "BAG SPACE & TRASH OPTIMIZER",
    HEARTH     = "HEARTHSTONE & TRAVEL ITEMS",
    MEDS       = "POTIONS, ELIXIRS & BANDAGES",
    FOODWATER  = "FOOD & WATER PROVISIONS",
    SUPPLIES   = "CLASS SUPPLIES & REAGENTS",
    GEAR       = "EQUIPMENT SLOT SANITY AUDIT",
    QUESTS     = "BAG QUEST ITEM AUDIT",
    DUNGEON    = "DUNGEON QUESTS & PREP (FDJ)",
}

local TAG_COLORS = {
    POTION   = { hex = "66ccff", border = { 0.25, 0.66, 1.00, 0.90 } },
    ELIXIR   = { hex = "cc88ff", border = { 0.72, 0.36, 0.95, 0.90 } },
    BANDAGE  = { hex = "ff9966", border = { 1.00, 0.55, 0.30, 0.90 } },
    STONE    = { hex = "44ee66", border = { 0.26, 0.88, 0.42, 0.90 } },
    FOOD     = { hex = "ffd140", border = { 1.00, 0.80, 0.22, 0.90 } },
    WATER    = { hex = "55bbff", border = { 0.25, 0.66, 1.00, 0.90 } },
    HEARTH   = { hex = "44ee66", border = { 0.26, 0.88, 0.42, 0.95 } },
    TRAVEL   = { hex = "ffd140", border = { 0.95, 0.72, 0.22, 0.90 } },
    SUPPLY   = { hex = "ff9933", border = { 1.00, 0.58, 0.18, 0.90 } },
    AMMO     = { hex = "88ee66", border = { 0.45, 0.85, 0.35, 0.90 } },
    EQUIPPED = { hex = "66ccff", border = { 0.30, 0.70, 1.00, 0.90 } },
    CLASS    = { hex = "b88cff", border = { 0.68, 0.45, 0.95, 0.90 } },
}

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
    sb:SetValueStep(20)
    ns.UI.ApplyBackdrop(sb, "PILL", { 0.05, 0.04, 0.04, 0.95 }, { 0.35, 0.26, 0.16, 0.8 })

    local thumb = sb:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 28)
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(0.85, 0.52, 0.16, 0.95)
    sb:SetThumbTexture(thumb)

    sb:SetScript("OnValueChanged", function(_, value)
        sf:SetVerticalScroll(value)
    end)

    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(_, delta)
        local _, maxV = sb:GetMinMaxValues()
        local nextV = ns.Clamp(sb:GetValue() - delta * 34, 0, maxV)
        sb:SetValue(nextV)
    end)

    sf:SetScript("OnSizeChanged", function(self, w)
        if w and w > 10 then
            child:SetWidth(w)
        end
    end)

    local function UpdateScroll(contentHeight)
        local viewH = sf:GetHeight() or 200
        local maxScroll = math.max(0, (contentHeight or 0) - viewH)
        child:SetHeight(math.max(viewH, contentHeight or 1))
        sb:SetMinMaxValues(0, maxScroll)
        if sb:GetValue() > maxScroll then
            sb:SetValue(maxScroll)
        end
        if maxScroll <= 0 then
            sb:Hide()
        else
            sb:Show()
        end
    end

    return sf, child, sb, UpdateScroll
end

local function ApplyStatusPill(badge, badgeText, statusStr)
    local st = string.upper(tostring(statusStr or "OK"))
    if st == "OK" or st == "READY" then
        badge:SetBackdropColor(0.08, 0.22, 0.10, 0.95)
        badge:SetBackdropBorderColor(0.26, 0.88, 0.42, 0.95)
        badgeText:SetText("|cff44ee66OK|r")
    elseif st == "WARN" or st == "WARNING" then
        badge:SetBackdropColor(0.24, 0.17, 0.05, 0.95)
        badge:SetBackdropBorderColor(1.0, 0.80, 0.22, 0.95)
        badgeText:SetText("|cffffd140WARN|r")
    else
        badge:SetBackdropColor(0.28, 0.07, 0.07, 0.95)
        badge:SetBackdropBorderColor(0.92, 0.22, 0.20, 0.95)
        badgeText:SetText("|cffff5555CRIT|r")
    end
end

local function ShowItemRowTooltip(frame)
    if not GameTooltip or not frame then return end
    if frame._invSlot == nil and frame._bag == nil and not frame._link and not frame._itemID then
        return
    end

    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    local ok = false
    if frame._invSlot ~= nil and GameTooltip.SetInventoryItem then
        local hasItem = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", frame._invSlot)
        ok = hasItem
    end
    if not ok and frame._bag ~= nil and frame._slot ~= nil and GameTooltip.SetBagItem then
        ok = pcall(GameTooltip.SetBagItem, GameTooltip, frame._bag, frame._slot)
    end
    if not ok and frame._link and GameTooltip.SetHyperlink then
        ok = pcall(GameTooltip.SetHyperlink, GameTooltip, frame._link)
    end
    if not ok and frame._itemID and GameTooltip.SetItemByID then
        pcall(GameTooltip.SetItemByID, GameTooltip, frame._itemID)
    end
    GameTooltip:Show()
end

local function AttachHoverTooltip(row)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.18, 0.13, 0.10, 0.96)
        self:SetBackdropBorderColor(0.92, 0.68, 0.22, 0.95)
        ShowItemRowTooltip(self)
    end)
    row:SetScript("OnLeave", function(self)
        if self._baseBg then
            self:SetBackdropColor(unpack(self._baseBg))
        else
            self:SetBackdropColor(0.11, 0.08, 0.07, 0.92)
        end
        if self._baseBorder then
            self:SetBackdropBorderColor(unpack(self._baseBorder))
        else
            self:SetBackdropBorderColor(0.36, 0.26, 0.15, 0.75)
        end
        if GameTooltip then GameTooltip:Hide() end
    end)
end

-- =========================================================================
-- Row Builders
-- =========================================================================
local function EnsureCheckRow(parent, idx)
    if checkRows[idx] then return checkRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(42)
    row:EnableMouse(true)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", row, "LEFT", 8, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local badge = CreateFrame("Frame", nil, row, "BackdropTemplate")
    badge:SetSize(48, 20)
    badge:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    ns.UI.ApplyBackdrop(badge, "PILL", { 0.12, 0.10, 0.09, 0.95 }, { 0.45, 0.35, 0.20, 0.85 })
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge.text:SetPoint("CENTER", badge, "CENTER", 0, 0)
    ns.UI.SetFontSize(badge.text, 10)
    row.badge = badge
    row.badgeText = badge.text

    local arrow = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    arrow:SetText(">")
    arrow:SetTextColor(1.0, 0.78, 0.24, 1.0)
    row.arrow = arrow

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", badge, "TOPRIGHT", 8, 2)
    title:SetPoint("RIGHT", row, "RIGHT", -22, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail:SetPoint("BOTTOMLEFT", badge, "BOTTOMRIGHT", 8, -2)
    detail:SetPoint("RIGHT", row, "RIGHT", -22, 0)
    detail:SetJustifyH("LEFT")
    detail:SetWordWrap(false)
    detail:SetTextColor(0.76, 0.71, 0.65, 1.0)
    ns.UI.SetFontSize(detail, 11)
    row.detail = detail

    row:SetScript("OnEnter", function(self)
        if not self._selected then
            self:SetBackdropColor(0.17, 0.13, 0.10, 0.95)
            self:SetBackdropBorderColor(0.75, 0.56, 0.22, 0.95)
        end
    end)
    row:SetScript("OnLeave", function(self)
        if not self._selected then
            self:SetBackdropColor(0.11, 0.08, 0.07, 0.92)
            self:SetBackdropBorderColor(0.36, 0.26, 0.15, 0.75)
        end
    end)
    row:SetScript("OnMouseUp", function(self, btn)
        if btn == "LeftButton" and self._checkKey then
            if ns.Sound then ns.Sound:Play("UI_CLICK") end
            TabPrep:SelectCheck(self._checkKey)
        end
    end)

    checkRows[idx] = row
    return row
end

local function EnsureTrashRow(parent, idx)
    if trashRows[idx] then return trashRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(28)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
    AttachHoverTooltip(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -144, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row.label = label

    local valText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("RIGHT", row, "RIGHT", -76, 0)
    valText:SetWidth(64)
    valText:SetJustifyH("RIGHT")
    row.valText = valText

    local protBtn = ns.UI.CreateButton(row, 64, 20, "Protect", "SECONDARY", function()
        if row._itemID and ns.Merchant and type(ns.Merchant.ProtectItem) == "function" then
            ns.Merchant:ProtectItem(row._itemID, row._itemName)
            TabPrep:Refresh()
        end
    end)
    protBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    ns.UI.SetFontSize(protBtn.label, 10)
    row.protBtn = protBtn

    trashRows[idx] = row
    return row
end

local function EnsureProtectRow(parent, idx)
    if protectRows[idx] then return protectRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(26)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
    AttachHoverTooltip(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -76, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    row.label = label

    local remBtn = ns.UI.CreateButton(row, 64, 20, "Remove", "DANGER", function()
        if row._itemID and ns.Merchant and type(ns.Merchant.UnprotectItem) == "function" then
            ns.Merchant:UnprotectItem(row._itemID)
            TabPrep:Refresh()
        end
    end)
    remBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    ns.UI.SetFontSize(remBtn.label, 10)
    row.remBtn = remBtn

    protectRows[idx] = row
    return row
end

local function EnsureQuestRow(parent, idx)
    if questRows[idx] then return questRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(40)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
    AttachHoverTooltip(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", row, "LEFT", 7, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 7, -2)
    title:SetPoint("RIGHT", row, "RIGHT", -136, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 7, -1)
    detail:SetPoint("RIGHT", row, "RIGHT", -72, 0)
    detail:SetJustifyH("LEFT")
    detail:SetWordWrap(false)
    detail:SetTextColor(0.74, 0.69, 0.62, 1.0)
    ns.UI.SetFontSize(detail, 10)
    row.detail = detail

    local badge = CreateFrame("Frame", nil, row, "BackdropTemplate")
    badge:SetSize(64, 17)
    badge:SetPoint("TOPRIGHT", row, "TOPRIGHT", -70, -4)
    ns.UI.ApplyBackdrop(badge, "PILL", { 0.12, 0.10, 0.09, 0.95 }, { 0.45, 0.35, 0.20, 0.85 })
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badge.text:SetPoint("CENTER", badge, "CENTER", 0, 0)
    ns.UI.SetFontSize(badge.text, 9)
    row.badge = badge

    local keepBtn = ns.UI.CreateButton(row, 58, 22, "Keep", "SECONDARY", function()
        if not row._itemID or not ns.Merchant then return end
        if row._isProtected then
            if type(ns.Merchant.UnprotectItem) == "function" then
                ns.Merchant:UnprotectItem(row._itemID)
            end
        else
            if type(ns.Merchant.ProtectItem) == "function" then
                ns.Merchant:ProtectItem(row._itemID, row._itemName)
            end
        end
        if ns.QuestAudit and type(ns.QuestAudit.Scan) == "function" then
            ns.QuestAudit:Scan()
        end
        TabPrep:Refresh()
    end)
    keepBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    ns.UI.SetFontSize(keepBtn.label, 10)
    row.keepBtn = keepBtn

    questRows[idx] = row
    return row
end

local function EnsureDuraRow(parent, idx)
    if duraRows[idx] then return duraRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(36)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
    AttachHoverTooltip(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", row, "LEFT", 7, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    title:SetPoint("RIGHT", row, "RIGHT", -150, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local sub = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, -1)
    sub:SetPoint("RIGHT", row, "RIGHT", -150, 0)
    sub:SetJustifyH("LEFT")
    sub:SetTextColor(0.70, 0.65, 0.59, 1.0)
    ns.UI.SetFontSize(sub, 10)
    row.sub = sub

    local bar = ns.UI.CreateProgressBar(row, 134, 15, ns.COLORS.GREEN)
    bar:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    ns.UI.SetFontSize(bar.text, 10)
    row.bar = bar

    duraRows[idx] = row
    return row
end

local function EnsureDetailItemRow(parent, idx)
    if itemRows[idx] then return itemRows[idx] end
    local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    row:SetHeight(32)
    ns.UI.ApplyBackdrop(row, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
    AttachHoverTooltip(row)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", row, "LEFT", 7, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetPoint("RIGHT", row, "RIGHT", -140, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local rightMeta = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rightMeta:SetPoint("RIGHT", row, "RIGHT", -84, 0)
    rightMeta:SetWidth(52)
    rightMeta:SetJustifyH("RIGHT")
    row.rightMeta = rightMeta

    local pill = CreateFrame("Frame", nil, row, "BackdropTemplate")
    pill:SetSize(68, 18)
    pill:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    ns.UI.ApplyBackdrop(pill, "PILL", { 0.12, 0.10, 0.09, 0.95 }, { 0.45, 0.35, 0.20, 0.85 })
    pill.text = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pill.text:SetPoint("CENTER", pill, "CENTER", 0, 0)
    ns.UI.SetFontSize(pill.text, 9)
    row.pill = pill

    itemRows[idx] = row
    return row
end

-- =========================================================================
-- Helpers
-- =========================================================================
local function ParseItemInput(raw)
    raw = tostring(raw or ""):match("^%s*(.-)%s*$") or ""
    if raw == "" then return nil, nil end
    local idFromLink = string.match(raw, "item:(%d+)")
    local itemID = tonumber(idFromLink or raw)
    if itemID then
        local name = ns.GetItemInfoSafe(itemID)
        return itemID, name or ("Item #" .. tostring(itemID))
    end
    local instantID = ns.GetItemInstantSafe(raw)
    if instantID then
        local name = ns.GetItemInfoSafe(instantID)
        return instantID, name or raw
    end
    return nil, nil
end

local function NormalizeProtectedList(raw)
    local out = {}
    if type(raw) ~= "table" then return out end
    if #raw > 0 then
        for i = 1, #raw do
            local e = raw[i]
            if type(e) == "table" then
                out[#out + 1] = e
            elseif type(e) == "number" then
                out[#out + 1] = { itemID = e, name = ns.GetItemInfoSafe(e) or ("Item #" .. tostring(e)) }
            end
        end
    else
        for k, v in pairs(raw) do
            local id = tonumber(k)
            if id then
                if type(v) == "table" then
                    out[#out + 1] = { itemID = v.itemID or id, name = v.name, link = v.link, icon = v.icon }
                elseif type(v) == "string" then
                    out[#out + 1] = { itemID = id, name = v }
                elseif v then
                    out[#out + 1] = { itemID = id, name = ns.GetItemInfoSafe(id) or ("Item #" .. tostring(id)) }
                end
            end
        end
        table.sort(out, function(a, b)
            return (a.itemID or 0) < (b.itemID or 0)
        end)
    end
    return out
end

local function HideAllDetailRows()
    for i = 1, #trashRows do trashRows[i]:Hide() end
    for i = 1, #protectRows do protectRows[i]:Hide() end
    for i = 1, #questRows do questRows[i]:Hide() end
    for i = 1, #duraRows do duraRows[i]:Hide() end
    for i = 1, #itemRows do itemRows[i]:Hide() end
end

local function ResetRowBaseColors(row, bg, border)
    row._baseBg = bg
    row._baseBorder = border
    row:SetBackdropColor(unpack(bg))
    row:SetBackdropBorderColor(unpack(border))
end

-- =========================================================================
-- Create UI
-- =========================================================================
function TabPrep:Create(parent)
    root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints(parent)

    -- Left Panel: Town Prep Readiness (Master List)
    local leftPanel = CreateFrame("Frame", nil, root, "BackdropTemplate")
    leftPanel:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    leftPanel:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
    leftPanel:SetWidth(388)
    ns.UI.ApplyBackdrop(leftPanel, "PANEL")

    local hdr = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 12, -12)
    hdr:SetText("|cffffd140TOWN PREP READINESS|r")

    local rescanBtn = ns.UI.CreateButton(leftPanel, 82, 24, "Rescan", "PRIMARY", function()
        if ns.Merchant and type(ns.Merchant.ScanBags) == "function" then
            ns.Merchant:ScanBags()
        end
        if ns.QuestAudit and type(ns.QuestAudit.Scan) == "function" then
            ns.QuestAudit:Scan()
        end
        if ns.Prep and type(ns.Prep.Evaluate) == "function" then
            ns.Prep:Evaluate()
        end
        TabPrep:Refresh()
    end)
    rescanBtn:SetPoint("TOPRIGHT", leftPanel, "TOPRIGHT", -10, -8)

    statusBadge = CreateFrame("Frame", nil, leftPanel, "BackdropTemplate")
    statusBadge:SetSize(80, 24)
    statusBadge:SetPoint("RIGHT", rescanBtn, "LEFT", -6, 0)
    ns.UI.ApplyBackdrop(statusBadge, "PILL", { 0.08, 0.24, 0.12, 0.95 }, { 0.26, 0.88, 0.42, 0.95 })
    statusBadge.text = statusBadge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusBadge.text:SetPoint("CENTER", statusBadge, "CENTER", 0, 0)
    statusBadge.text:SetText("READY")

    scoreBar = ns.UI.CreateProgressBar(leftPanel, 364, 18, ns.COLORS.GREEN)
    scoreBar:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 12, -40)
    scoreBar:SetPoint("TOPRIGHT", leftPanel, "TOPRIGHT", -12, -40)

    local clickHint = leftPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    clickHint:SetPoint("TOPLEFT", scoreBar, "BOTTOMLEFT", 2, -5)
    clickHint:SetText("Click any check below to inspect details on the right")

    local csf, cChild, cSb, cUpdate = CreateForgedScroll(leftPanel)
    csf:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 10, -76)
    csf:SetPoint("BOTTOMRIGHT", leftPanel, "BOTTOMRIGHT", -24, 10)
    cSb:SetPoint("TOPLEFT", csf, "TOPRIGHT", 4, 0)
    cSb:SetPoint("BOTTOMLEFT", csf, "BOTTOMRIGHT", 4, 0)
    checkScroll = { sf = csf, child = cChild, update = cUpdate }

    -- Right Unified Detail Header
    detailHeader = CreateFrame("Frame", nil, root, "BackdropTemplate")
    detailHeader:SetPoint("TOPLEFT", leftPanel, "TOPRIGHT", 10, 0)
    detailHeader:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
    detailHeader:SetHeight(56)
    ns.UI.ApplyBackdrop(detailHeader, "PANEL")

    detailIcon = detailHeader:CreateTexture(nil, "ARTWORK")
    detailIcon:SetSize(34, 34)
    detailIcon:SetPoint("LEFT", detailHeader, "LEFT", 10, 0)
    detailIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    detailIcon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")

    detailBadge = CreateFrame("Frame", nil, detailHeader, "BackdropTemplate")
    detailBadge:SetSize(64, 22)
    detailBadge:SetPoint("RIGHT", detailHeader, "RIGHT", -12, 0)
    ns.UI.ApplyBackdrop(detailBadge, "PILL", { 0.12, 0.10, 0.09, 0.95 }, { 0.45, 0.35, 0.20, 0.85 })
    detailBadgeText = detailBadge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    detailBadgeText:SetPoint("CENTER", detailBadge, "CENTER", 0, 0)
    detailBadgeText:SetText("OK")

    detailTitle = detailHeader:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    detailTitle:SetPoint("TOPLEFT", detailIcon, "TOPRIGHT", 10, -2)
    detailTitle:SetPoint("RIGHT", detailBadge, "LEFT", -8, 0)
    detailTitle:SetJustifyH("LEFT")
    detailTitle:SetText("|cffffd140BAG SPACE & TRASH OPTIMIZER|r")

    detailSub = detailHeader:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detailSub:SetPoint("BOTTOMLEFT", detailIcon, "BOTTOMRIGHT", 10, 2)
    detailSub:SetPoint("RIGHT", detailBadge, "LEFT", -8, 0)
    detailSub:SetJustifyH("LEFT")
    detailSub:SetWordWrap(false)
    detailSub:SetTextColor(0.78, 0.73, 0.67, 1.0)

    -- =====================================================================
    -- Layout A: "BAGS" (Equipped Bags Strip + Bag Trash + Protected Keep-List)
    -- =====================================================================
    bagsLayout = CreateFrame("Frame", nil, root)
    bagsLayout:SetPoint("TOPLEFT", detailHeader, "BOTTOMLEFT", 0, -8)
    bagsLayout:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)

    local bagStrip = CreateFrame("Frame", nil, bagsLayout, "BackdropTemplate")
    bagStrip:SetPoint("TOPLEFT", bagsLayout, "TOPLEFT", 0, 0)
    bagStrip:SetPoint("TOPRIGHT", bagsLayout, "TOPRIGHT", 0, 0)
    bagStrip:SetHeight(42)
    ns.UI.ApplyBackdrop(bagStrip, "PANEL")

    local pillW = 78
    for b = 1, 5 do
        local pill = CreateFrame("Frame", nil, bagStrip, "BackdropTemplate")
        pill:SetSize(pillW, 30)
        pill:SetPoint("LEFT", bagStrip, "LEFT", 8 + (b - 1) * (pillW + 5), 0)
        pill:EnableMouse(true)
        ns.UI.ApplyBackdrop(pill, "CARD", { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })

        local ic = pill:CreateTexture(nil, "ARTWORK")
        ic:SetSize(20, 20)
        ic:SetPoint("LEFT", pill, "LEFT", 5, 0)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pill.icon = ic

        local txt = pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        txt:SetPoint("LEFT", ic, "RIGHT", 4, 0)
        txt:SetPoint("RIGHT", pill, "RIGHT", -4, 0)
        txt:SetJustifyH("CENTER")
        ns.UI.SetFontSize(txt, 10)
        pill.text = txt

        pill:SetScript("OnEnter", function(self)
            if not GameTooltip or not self._bagName then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(self._bagName, 1, 0.82, 0.25)
            GameTooltip:AddLine(string.format("%d / %d free slots%s", self._free or 0, self._total or 0, self._isSpecial and " (Special Bag)" or ""), 0.85, 0.85, 0.85)
            GameTooltip:Show()
        end)
        pill:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)

        bagStripPills[b] = pill
    end

    local trashPanel = CreateFrame("Frame", nil, bagsLayout, "BackdropTemplate")
    trashPanel:SetPoint("TOPLEFT", bagStrip, "BOTTOMLEFT", 0, -8)
    trashPanel:SetPoint("TOPRIGHT", bagStrip, "BOTTOMRIGHT", 0, -8)
    trashPanel:SetHeight(162)
    ns.UI.ApplyBackdrop(trashPanel, "PANEL")

    local tHdr = trashPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tHdr:SetPoint("TOPLEFT", trashPanel, "TOPLEFT", 10, -8)
    tHdr:SetText("|cffffd140BAG TRASH & QUICK-DROP (CHEAPEST FIRST)|r")

    trashSummaryText = trashPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    trashSummaryText:SetPoint("TOPRIGHT", trashPanel, "TOPRIGHT", -12, -8)
    trashSummaryText:SetTextColor(0.74, 0.69, 0.63, 1.0)
    ns.UI.SetFontSize(trashSummaryText, 10)

    local tsf, tChild, tSb, tUpdate = CreateForgedScroll(trashPanel)
    tsf:SetPoint("TOPLEFT", trashPanel, "TOPLEFT", 10, -28)
    tsf:SetPoint("BOTTOMRIGHT", trashPanel, "BOTTOMRIGHT", -24, 8)
    tSb:SetPoint("TOPLEFT", tsf, "TOPRIGHT", 4, 0)
    tSb:SetPoint("BOTTOMLEFT", tsf, "BOTTOMRIGHT", 4, 0)
    trashScroll = { sf = tsf, child = tChild, update = tUpdate }

    local protPanel = CreateFrame("Frame", nil, bagsLayout, "BackdropTemplate")
    protPanel:SetPoint("TOPLEFT", trashPanel, "BOTTOMLEFT", 0, -8)
    protPanel:SetPoint("BOTTOMRIGHT", bagsLayout, "BOTTOMRIGHT", 0, 0)
    ns.UI.ApplyBackdrop(protPanel, "PANEL")

    local pHdr = protPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pHdr:SetPoint("TOPLEFT", protPanel, "TOPLEFT", 10, -8)
    pHdr:SetText("|cffffd140PROTECTED KEEP-LIST (NEVER AUTO-SELL)|r")

    local function AddProtectedFromBox()
        if not protectInput then return end
        local itemID, itemName = ParseItemInput(protectInput:GetText())
        if not itemID then
            ns.Print("Enter a valid numeric Item ID or paste an item link.")
            return
        end
        if ns.Merchant and type(ns.Merchant.ProtectItem) == "function" then
            ns.Merchant:ProtectItem(itemID, itemName)
            protectInput:SetText("")
            TabPrep:Refresh()
        end
    end

    protectInput = ns.UI.CreateInputBox(protPanel, 310, 23, "Item ID or Shift-Click Link...", false, nil, AddProtectedFromBox)
    protectInput:SetPoint("TOPLEFT", pHdr, "BOTTOMLEFT", 0, -5)

    local addProtBtn = ns.UI.CreateButton(protPanel, 82, 23, "Protect", "PRIMARY", AddProtectedFromBox)
    addProtBtn:SetPoint("LEFT", protectInput, "RIGHT", 8, 0)

    local psf, pChild, pSb, pUpdate = CreateForgedScroll(protPanel)
    psf:SetPoint("TOPLEFT", protPanel, "TOPLEFT", 10, -56)
    psf:SetPoint("BOTTOMRIGHT", protPanel, "BOTTOMRIGHT", -24, 8)
    pSb:SetPoint("TOPLEFT", psf, "TOPRIGHT", 4, 0)
    pSb:SetPoint("BOTTOMLEFT", psf, "BOTTOMRIGHT", 4, 0)
    protectScroll = { sf = psf, child = pChild, update = pUpdate }

    -- =====================================================================
    -- Layout B: Full-Height Detail Panel (for all other 7 checks)
    -- =====================================================================
    fullDetailLayout = CreateFrame("Frame", nil, root, "BackdropTemplate")
    fullDetailLayout:SetPoint("TOPLEFT", detailHeader, "BOTTOMLEFT", 0, -8)
    fullDetailLayout:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    ns.UI.ApplyBackdrop(fullDetailLayout, "PANEL")
    fullDetailLayout:Hide()

    hearthCard = CreateFrame("Frame", nil, fullDetailLayout, "BackdropTemplate")
    hearthCard:SetPoint("TOPLEFT", fullDetailLayout, "TOPLEFT", 10, -10)
    hearthCard:SetPoint("TOPRIGHT", fullDetailLayout, "TOPRIGHT", -10, -10)
    hearthCard:SetHeight(48)
    ns.UI.ApplyBackdrop(hearthCard, "CARD", { 0.12, 0.09, 0.08, 0.95 }, { 0.56, 0.42, 0.22, 0.90 })
    hearthCard:Hide()

    hearthCardBind = hearthCard:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hearthCardBind:SetPoint("TOPLEFT", hearthCard, "TOPLEFT", 12, -8)
    hearthCardBind:SetText("Bind: Unknown")

    hearthCardCd = hearthCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hearthCardCd:SetPoint("BOTTOMLEFT", hearthCard, "BOTTOMLEFT", 12, 8)
    hearthCardCd:SetTextColor(0.78, 0.73, 0.67, 1.0)

    local dsf, dChild, dSb, dUpdate = CreateForgedScroll(fullDetailLayout)
    dsf:SetPoint("TOPLEFT", fullDetailLayout, "TOPLEFT", 10, -10)
    dsf:SetPoint("BOTTOMRIGHT", fullDetailLayout, "BOTTOMRIGHT", -24, 10)
    dSb:SetPoint("TOPLEFT", dsf, "TOPRIGHT", 4, 0)
    dSb:SetPoint("BOTTOMLEFT", dsf, "BOTTOMRIGHT", 4, 0)
    detailScroll = { sf = dsf, child = dChild, update = dUpdate }

    detailEmptyText = fullDetailLayout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    detailEmptyText:SetPoint("CENTER", fullDetailLayout, "CENTER", 0, 0)
    detailEmptyText:SetWidth(360)
    detailEmptyText:SetJustifyH("CENTER")
    detailEmptyText:SetTextColor(0.72, 0.67, 0.61, 1.0)
    detailEmptyText:Hide()

    ns.On("PREP_UPDATED", function()
        if root and root:IsVisible() then TabPrep:Refresh() end
    end)
    ns.On("MERCHANT_SCAN_UPDATED", function()
        if root and root:IsVisible() then TabPrep:Refresh() end
    end)
    ns.On("QUEST_AUDIT_UPDATED", function()
        if root and root:IsVisible() then TabPrep:Refresh() end
    end)

    return root
end

function TabPrep:SelectCheck(key)
    selectedKey = key or "BAGS"
    if detailScroll and detailScroll.sf then
        detailScroll.sf:SetVerticalScroll(0)
    end
    self:Refresh()
end

function TabPrep:SetRightMode(mode)
    if mode == "QUESTS" then
        self:SelectCheck("QUESTS")
    else
        self:SelectCheck("BAGS")
    end
end

-- =========================================================================
-- Detail Renderers (Layout B)
-- =========================================================================
local function RenderItemCategoryList(items, emptyMsg)
    if #items == 0 then
        detailEmptyText:SetText(emptyMsg)
        detailEmptyText:Show()
        return 0
    end
    detailEmptyText:Hide()

    local yOff = 0
    for i = 1, #items do
        local it = items[i]
        local row = EnsureDetailItemRow(detailScroll.child, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", detailScroll.child, "TOPLEFT", 0, -yOff)
        row:SetPoint("TOPRIGHT", detailScroll.child, "TOPRIGHT", 0, -yOff)
        ResetRowBaseColors(row, { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })

        row._bag = it.bag
        row._slot = it.slot
        row._invSlot = it.invSlot
        row._link = it.link
        row._itemID = it.itemID
        row.icon:SetTexture(it.icon or ns.GetItemIconSafe(it.itemID))

        local disp = it.link or it.name or ("Item #" .. tostring(it.itemID or "?"))
        row.title:SetText(disp)
        row.rightMeta:SetText("|cffffd140x" .. ns.FormatNumber(it.count or 1) .. "|r")

        local tag = it.tag or "ITEM"
        local tc = TAG_COLORS[tag] or { hex = "ffd140", border = { 0.50, 0.38, 0.20, 0.90 } }
        row.pill.text:SetText(string.format("|cff%s%s|r", tc.hex, tag))
        row.pill:SetBackdropBorderColor(unpack(tc.border))

        row:Show()
        yOff = yOff + 35
    end
    return yOff
end

local function RenderDurabilityDetail(duraInfo)
    local items = (duraInfo and duraInfo.items) or {}
    if #items == 0 then
        detailEmptyText:SetText("No repairable equipment with durability found.")
        detailEmptyText:Show()
        return 0
    end
    detailEmptyText:Hide()

    local minDura = (ns.GetSetting and ns.GetSetting("prepMinDurability")) or 60
    local yOff = 0
    for i = 1, #items do
        local it = items[i]
        local row = EnsureDuraRow(detailScroll.child, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", detailScroll.child, "TOPLEFT", 0, -yOff)
        row:SetPoint("TOPRIGHT", detailScroll.child, "TOPRIGHT", 0, -yOff)

        local pct = it.pct or 100
        local isCrit = (it.cur or 0) <= 0 or pct < 30
        local isWarn = (not isCrit) and (pct < minDura)
        if isCrit then
            ResetRowBaseColors(row, { 0.18, 0.07, 0.07, 0.94 }, { 0.85, 0.24, 0.20, 0.90 })
            row.bar:SetBarColor(ns.COLORS.CRIMSON[1], ns.COLORS.CRIMSON[2], ns.COLORS.CRIMSON[3], 1)
        elseif isWarn then
            ResetRowBaseColors(row, { 0.15, 0.11, 0.06, 0.94 }, { 0.85, 0.65, 0.20, 0.88 })
            row.bar:SetBarColor(ns.COLORS.GOLD[1], ns.COLORS.GOLD[2], ns.COLORS.GOLD[3], 1)
        else
            ResetRowBaseColors(row, { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
            row.bar:SetBarColor(ns.COLORS.GREEN[1], ns.COLORS.GREEN[2], ns.COLORS.GREEN[3], 1)
        end

        row._bag = nil
        row._slot = nil
        row._invSlot = it.slotId
        row._link = it.link
        row._itemID = nil
        row.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Chest_Plate06")
        row.title:SetText(it.link or it.name or it.slotLabel)
        row.sub:SetText(string.format("%s  |  %d / %d", it.slotLabel or "", it.cur or 0, it.max or 0))
        row.bar:SetValue(pct, 100, string.format("%d%%", pct))
        row:Show()
        yOff = yOff + 39
    end
    return yOff
end

local function RenderGearDetail(gearList)
    local items = gearList or {}
    if #items == 0 then
        detailEmptyText:SetText("Unable to inspect character gear slots.")
        detailEmptyText:Show()
        return 0
    end
    detailEmptyText:Hide()

    local yOff = 0
    for i = 1, #items do
        local it = items[i]
        local row = EnsureDetailItemRow(detailScroll.child, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", detailScroll.child, "TOPLEFT", 0, -yOff)
        row:SetPoint("TOPRIGHT", detailScroll.child, "TOPRIGHT", 0, -yOff)

        row._bag = nil
        row._slot = nil
        row._invSlot = it.slotId
        row._link = it.link
        row._itemID = nil
        row.icon:SetTexture(it.icon or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")

        if it.isEmpty then
            if it.armorCore then
                ResetRowBaseColors(row, { 0.20, 0.07, 0.07, 0.94 }, { 0.92, 0.24, 0.20, 0.95 })
                row.title:SetText(string.format("|cffff6666%s (EMPTY CORE SLOT)|r", it.slotLabel or "Slot"))
                row.pill.text:SetText("|cffff5555EMPTY|r")
                row.pill:SetBackdropBorderColor(0.92, 0.22, 0.20, 0.95)
            else
                ResetRowBaseColors(row, { 0.13, 0.10, 0.07, 0.92 }, { 0.65, 0.50, 0.20, 0.80 })
                row.title:SetText(string.format("|cffffd140%s (Empty)|r", it.slotLabel or "Slot"))
                row.pill.text:SetText("|cffffd140OPEN|r")
                row.pill:SetBackdropBorderColor(0.80, 0.62, 0.20, 0.85)
            end
            row.rightMeta:SetText("")
        else
            ResetRowBaseColors(row, { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
            row.title:SetText(it.link or it.name or it.slotLabel)
            local ilv = it.iLevel and ("iLv " .. tostring(it.iLevel)) or ""
            row.rightMeta:SetText("|cff9e968c" .. ilv .. "|r")
            row.pill.text:SetText("|cffb8aa99" .. (it.slotLabel or "") .. "|r")
            row.pill:SetBackdropBorderColor(0.42, 0.32, 0.18, 0.85)
        end

        row:Show()
        yOff = yOff + 35
    end
    return yOff
end

local function RenderQuestsDetail()
    local qSummary = (ns.QuestAudit and type(ns.QuestAudit.GetSummary) == "function") and (ns.QuestAudit:GetSummary() or {}) or {}
    local qItems = qSummary.items or {}
    if #qItems == 0 then
        detailEmptyText:SetText("No quest items found in your bags!\nYour inventory is completely free of quest clutter.")
        detailEmptyText:Show()
        return 0
    end
    detailEmptyText:Hide()

    local yOff = 0
    for i = 1, #qItems do
        local item = qItems[i]
        if type(item) == "table" then
            local row = EnsureQuestRow(detailScroll.child, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", detailScroll.child, "TOPLEFT", 0, -yOff)
            row:SetPoint("TOPRIGHT", detailScroll.child, "TOPRIGHT", 0, -yOff)
            ResetRowBaseColors(row, { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })

            row._bag = item.bag
            row._slot = item.slot
            row._invSlot = nil
            row._link = item.link
            row._itemID = item.itemID
            row._itemName = item.name or item.link
            row._isProtected = item.isProtected and true or false
            row.icon:SetTexture(item.icon or ns.GetItemIconSafe(item.itemID))

            local cnt = item.count or 1
            local disp = item.link or item.name or ("Item #" .. tostring(item.itemID or "?"))
            row.title:SetText(string.format("%s |cff9e968cx%d|r", disp, cnt))
            row.detail:SetText(item.detail or "")

            local hex = item.colorHex or "ffd140"
            row.badge.text:SetText(string.format("|cff%s%s|r", hex, item.tag or "QUEST"))
            if item.verdict == "COMPLETED" or item.verdict == "ORPHANED" then
                row.badge:SetBackdropBorderColor(0.92, 0.25, 0.22, 0.95)
            elseif item.verdict == "OUTLEVELED" then
                row.badge:SetBackdropBorderColor(1.0, 0.58, 0.18, 0.95)
            elseif item.verdict == "LORE_BOOK" then
                row.badge:SetBackdropBorderColor(0.72, 0.42, 0.98, 0.95)
            elseif item.verdict == "GUIDE_ITEM" then
                row.badge:SetBackdropBorderColor(0.22, 0.74, 0.98, 0.95)
            elseif item.verdict == "ACTIVE_DONE" or item.verdict == "KEPT" then
                row.badge:SetBackdropBorderColor(0.26, 0.88, 0.42, 0.95)
            else
                row.badge:SetBackdropBorderColor(0.45, 0.65, 0.95, 0.90)
            end

            row.keepBtn:SetLabel(row._isProtected and "Unkeep" or "Keep")
            row.keepBtn:SetActiveStyle(row._isProtected)
            row:Show()
            yOff = yOff + 43
        end
    end
    return yOff
end

local function RenderDungeonDetail(dInfo)
    local quests = (dInfo and dInfo.quests) or {}
    if #quests == 0 then
        detailEmptyText:SetText("No faction quests found for this dungeon in ForeverDungeonJournal.")
        detailEmptyText:Show()
        return 0
    end
    detailEmptyText:Hide()

    local yOff = 0
    for i = 1, #quests do
        local q = quests[i]
        local row = EnsureDetailItemRow(detailScroll.child, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", detailScroll.child, "TOPLEFT", 0, -yOff)
        row:SetPoint("TOPRIGHT", detailScroll.child, "TOPRIGHT", 0, -yOff)

        row._bag = nil
        row._slot = nil
        row._invSlot = nil
        row._link = nil
        row._itemID = nil
        row.icon:SetTexture(dInfo.icon or "Interface\\Icons\\INV_Misc_Book_09")

        local lvStr = q.level and string.format("[Lv %d] ", q.level) or ""
        row.title:SetText(string.format("|cffffd140%s%s|r", lvStr, q.name or "Dungeon Quest"))
        row.rightMeta:SetText("")

        if q.status == "DONE" then
            ResetRowBaseColors(row, { 0.09, 0.15, 0.10, 0.92 }, { 0.26, 0.88, 0.42, 0.85 })
            row.pill.text:SetText("|cff44ee66DONE|r")
            row.pill:SetBackdropBorderColor(0.26, 0.88, 0.42, 0.95)
        elseif q.status == "ACTIVE" then
            ResetRowBaseColors(row, { 0.09, 0.12, 0.17, 0.92 }, { 0.28, 0.66, 0.98, 0.85 })
            row.pill.text:SetText("|cff66ccffACTIVE|r")
            row.pill:SetBackdropBorderColor(0.28, 0.66, 0.98, 0.95)
        else
            ResetRowBaseColors(row, { 0.16, 0.11, 0.06, 0.94 }, { 0.95, 0.72, 0.20, 0.90 })
            row.pill.text:SetText("|cffffd140MISSING|r")
            row.pill:SetBackdropBorderColor(1.00, 0.78, 0.22, 0.95)
        end

        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.18, 0.13, 0.10, 0.96)
            if GameTooltip and (q.pickup ~= "" or q.turnin ~= "") then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(q.name or "Dungeon Quest", 1, 0.82, 0.25)
                if q.pickup and q.pickup ~= "" then
                    GameTooltip:AddLine("Pickup: " .. q.pickup, 0.85, 0.85, 0.85, true)
                end
                if q.turnin and q.turnin ~= "" then
                    GameTooltip:AddLine("Turn-in: " .. q.turnin, 0.75, 0.90, 0.75, true)
                end
                GameTooltip:Show()
            end
        end)

        row:Show()
        yOff = yOff + 35
    end
    return yOff
end

-- =========================================================================
-- Refresh Master & Active Detail View
-- =========================================================================
function TabPrep:Refresh()
    if not root then return end

    local report = (ns.Prep and type(ns.Prep.GetReport) == "function") and (ns.Prep:GetReport() or {}) or {}
    local score = ns.Clamp(tonumber(report.score) or 100, 0, 100)
    local status = string.upper(tostring(report.status or ((score >= 85 and "READY") or (score >= 55 and "WARN") or "CRITICAL")))

    if status == "READY" or status == "OK" then
        scoreBar:SetBarColor(ns.COLORS.GREEN[1], ns.COLORS.GREEN[2], ns.COLORS.GREEN[3], 1)
        statusBadge:SetBackdropColor(0.08, 0.24, 0.12, 0.95)
        statusBadge:SetBackdropBorderColor(0.26, 0.88, 0.42, 1.0)
        statusBadge.text:SetText("|cff44ee66READY|r")
    elseif status == "WARN" or status == "WARNING" then
        scoreBar:SetBarColor(ns.COLORS.GOLD[1], ns.COLORS.GOLD[2], ns.COLORS.GOLD[3], 1)
        statusBadge:SetBackdropColor(0.26, 0.19, 0.05, 0.95)
        statusBadge:SetBackdropBorderColor(1.0, 0.80, 0.22, 1.0)
        statusBadge.text:SetText("|cffffd140WARN|r")
    else
        scoreBar:SetBarColor(ns.COLORS.CRIMSON[1], ns.COLORS.CRIMSON[2], ns.COLORS.CRIMSON[3], 1)
        statusBadge:SetBackdropColor(0.30, 0.07, 0.07, 0.95)
        statusBadge:SetBackdropBorderColor(0.92, 0.22, 0.20, 1.0)
        statusBadge.text:SetText("|cffff5555CRITICAL|r")
    end
    scoreBar:SetValue(score, 100, string.format("Readiness: %d%%", math.floor(score + 0.5)))

    -- Master Checklist Rows (Left)
    for i = 1, #checkRows do
        checkRows[i]:Hide()
    end

    local checks = report.checks or {}
    local activeCheck = nil
    local cy = 0
    for i = 1, #checks do
        local ch = checks[i]
        local cKey = ch.key or "BAGS"
        if cKey == selectedKey then
            activeCheck = ch
        end

        local row = EnsureCheckRow(checkScroll.child, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", checkScroll.child, "TOPLEFT", 0, -cy)
        row:SetPoint("TOPRIGHT", checkScroll.child, "TOPRIGHT", 0, -cy)
        row._checkKey = cKey
        row._selected = (cKey == selectedKey)

        if row._selected then
            row:SetBackdropColor(0.24, 0.15, 0.08, 0.98)
            row:SetBackdropBorderColor(1.00, 0.74, 0.22, 1.00)
            row.arrow:Show()
        else
            row:SetBackdropColor(0.11, 0.08, 0.07, 0.92)
            row:SetBackdropBorderColor(0.36, 0.26, 0.15, 0.75)
            row.arrow:Hide()
        end

        row.icon:SetTexture(ch.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        ApplyStatusPill(row.badge, row.badgeText, ch.status)
        row.title:SetText(ch.label or "Check")
        row.detail:SetText(ch.detail or "")
        row:Show()
        cy = cy + 45
    end
    checkScroll.update(cy)

    if not activeCheck and #checks > 0 then
        activeCheck = checks[1]
        selectedKey = activeCheck.key or "BAGS"
    end

    -- Unified Right Detail Header
    detailIcon:SetTexture((activeCheck and activeCheck.icon) or "Interface\\Icons\\INV_Misc_Bag_08")
    detailTitle:SetText("|cffffd140" .. (HEADER_TITLES[selectedKey] or (activeCheck and string.upper(activeCheck.label or "DETAILS")) or "DETAILS") .. "|r")
    detailSub:SetText((activeCheck and activeCheck.detail) or "")
    ApplyStatusPill(detailBadge, detailBadgeText, activeCheck and activeCheck.status or "OK")

    HideAllDetailRows()

    local details = report.details or {}

    if selectedKey == "BAGS" then
        bagsLayout:Show()
        fullDetailLayout:Hide()

        -- Bag Strip Pills
        local bagList = details.bags or {}
        for b = 1, 5 do
            local pill = bagStripPills[b]
            local info = bagList[b]
            if info then
                pill._bagName = info.name
                pill._free = info.free
                pill._total = info.total
                pill._isSpecial = info.isSpecial
                pill.icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_Bag_08")
                local fCol = (info.free == 0) and "ff5555" or ((info.free <= 2) and "ffd140" or "44ee66")
                pill.text:SetText(string.format("|cff%s%d|r/%d", fCol, info.free or 0, info.total or 0))
                if info.isSpecial then
                    pill:SetBackdropBorderColor(0.35, 0.68, 0.95, 0.90)
                else
                    pill:SetBackdropBorderColor(0.42, 0.30, 0.16, 0.85)
                end
                pill:Show()
            else
                pill._bagName = nil
                pill:Hide()
            end
        end

        -- Bag Trash & Quick-Drop
        local bags = (ns.Merchant and type(ns.Merchant.GetBagStats) == "function") and (ns.Merchant:GetBagStats() or {}) or {}
        local greyCount = bags.greyCount or 0
        local greyVal = bags.greyValueCopper or bags.greyValue or 0
        local freeSlots = bags.freeNormalSlots or bags.freeSlots or 0
        trashSummaryText:SetText(string.format("%d grey (%d free) | %s", greyCount, freeSlots, ns.FormatMoneyShort(greyVal)))

        local cheapest = (type(bags.cheapestStacks) == "table" and bags.cheapestStacks) or {}
        local ty = 0
        for i = 1, #cheapest do
            local item = cheapest[i]
            if type(item) == "table" then
                local row = EnsureTrashRow(trashScroll.child, i)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", trashScroll.child, "TOPLEFT", 0, -ty)
                row:SetPoint("TOPRIGHT", trashScroll.child, "TOPRIGHT", 0, -ty)
                ResetRowBaseColors(row, { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
                row._bag = item.bag
                row._slot = item.slot
                row._invSlot = nil
                row._link = item.link
                row._itemID = item.itemID
                row._itemName = item.name or item.link
                row.icon:SetTexture(item.icon or ns.GetItemIconSafe(item.itemID))
                local cnt = item.count or item.stackCount or 1
                local disp = item.link or item.name or ("Item #" .. tostring(item.itemID or "?"))
                row.label:SetText(string.format("%s |cff9e968cx%d|r", disp, cnt))
                local val = item.stackValue or item.totalValue or item.value or ((item.unitPrice or 0) * cnt)
                row.valText:SetText(ns.FormatMoneyShort(val))
                row:Show()
                ty = ty + 31
            end
        end
        trashScroll.update(ty)

        -- Protected Keep-List
        local rawProt = (ns.Merchant and type(ns.Merchant.GetProtectedList) == "function") and ns.Merchant:GetProtectedList() or {}
        local protList = NormalizeProtectedList(rawProt)
        local py = 0
        for i = 1, #protList do
            local p = protList[i]
            local row = EnsureProtectRow(protectScroll.child, i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", protectScroll.child, "TOPLEFT", 0, -py)
            row:SetPoint("TOPRIGHT", protectScroll.child, "TOPRIGHT", 0, -py)
            ResetRowBaseColors(row, { 0.11, 0.08, 0.07, 0.92 }, { 0.36, 0.26, 0.15, 0.75 })
            row._bag = nil
            row._slot = nil
            row._invSlot = nil
            row._link = p.link
            row._itemID = p.itemID
            row.icon:SetTexture(p.icon or ns.GetItemIconSafe(p.itemID))
            row.label:SetText(p.link or string.format("|cffffd140%s|r |cff888888(#%s)|r", p.name or "Item", tostring(p.itemID or "?")))
            row:Show()
            py = py + 29
        end
        protectScroll.update(py)
    else
        bagsLayout:Hide()
        fullDetailLayout:Show()

        if selectedKey == "HEARTH" then
            local hInfo = details.hearth or {}
            hearthCard:Show()
            hearthCardBind:SetText("Hearthstone Bound To: |cffffd140" .. tostring(hInfo.bind or report.hearthBind or "Unknown") .. "|r")
            local cd = hInfo.cd or report.hearthCd or 0
            local cdStr = (cd > 0) and ("|cffff9933Cooldown: " .. ns.FormatDuration(cd) .. "|r") or "|cff44ee66Ready to Cast|r"
            local hsState = hInfo.hasHearth and "|cff44ee66In Bags|r" or "|cffff5555MISSING FROM BAGS|r"
            hearthCardCd:SetText(string.format("Hearthstone: %s   |   %s", hsState, cdStr))
            detailScroll.sf:ClearAllPoints()
            detailScroll.sf:SetPoint("TOPLEFT", hearthCard, "BOTTOMLEFT", 0, -8)
            detailScroll.sf:SetPoint("BOTTOMRIGHT", fullDetailLayout, "BOTTOMRIGHT", -24, 10)
        else
            hearthCard:Hide()
            detailScroll.sf:ClearAllPoints()
            detailScroll.sf:SetPoint("TOPLEFT", fullDetailLayout, "TOPLEFT", 10, -10)
            detailScroll.sf:SetPoint("BOTTOMRIGHT", fullDetailLayout, "BOTTOMRIGHT", -24, 10)
        end

        local totalH = 0
        if selectedKey == "DURABILITY" then
            totalH = RenderDurabilityDetail(details.durability)
        elseif selectedKey == "GEAR" then
            totalH = RenderGearDetail(details.gear)
        elseif selectedKey == "QUESTS" then
            totalH = RenderQuestsDetail()
        elseif selectedKey == "DUNGEON" then
            totalH = RenderDungeonDetail(details.dungeon)
        elseif selectedKey == "HEARTH" then
            local hInfo = details.hearth or {}
            totalH = RenderItemCategoryList(hInfo.travelItems or {}, "No Hearthstone, mounts, or travel items found in bags.")
        elseif selectedKey == "MEDS" then
            totalH = RenderItemCategoryList(details.meds or {}, "No Potions, Elixirs, Healthstones, or Bandages found in your bags!\nRestock at a vendor or alchemist before heading out.")
        elseif selectedKey == "FOODWATER" then
            totalH = RenderItemCategoryList(details.foodWater or {}, "No Food or Water provisions found in your bags!\nVisit an innkeeper or Mage before leaving town.")
        elseif selectedKey == "SUPPLIES" then
            local sup = details.supplies or {}
            local msg
            if sup.hasRule then
                msg = string.format("No %s found in bags or equipped!\nStock up before venturing out.", tostring(sup.ruleLabel or "class supplies"))
            else
                msg = "Your class has no mandatory reagent requirement at this level."
            end
            totalH = RenderItemCategoryList(sup.items or {}, msg)
        end

        detailScroll.update(totalH)
    end
end
