-- =========================================================================
-- UI/TabGoals.lua
-- Farm Goals Creator & Live Progress Cards with HUD Pinning
-- =========================================================================
local _, ns = ...

local TabGoals = {}
ns.TabGoals = TabGoals

local root
local selectedType = "GOLD"
local typeCycle, nameInput, targetInput
local goalScroll, goalRows = nil, {}
local zygorStrip, zygorText

local TYPE_META = {
    GOLD  = { icon = "Interface\\Icons\\INV_Misc_Coin_02",        tag = "GOLD",  color = ns.COLORS.GOLD },
    ITEM  = { icon = "Interface\\Icons\\INV_Box_01",              tag = "ITEM",  color = ns.COLORS.PURPLE },
    LEVEL = { icon = "Interface\\Icons\\Spell_Holy_BlessingOfStrength", tag = "LEVEL", color = ns.COLORS.BLUE },
    REP   = { icon = "Interface\\Icons\\INV_Misc_Trophy_Argent",  tag = "REP",   color = ns.COLORS.GREEN },
    KILLS = { icon = "Interface\\Icons\\Ability_Warrior_Rampage", tag = "KILLS", color = ns.COLORS.EMBER },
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

local function EnsureGoalCard(parent, idx)
    if goalRows[idx] then return goalRows[idx] end
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetHeight(66)
    ns.UI.ApplyBackdrop(card, "CARD", { 0.12, 0.09, 0.08, 0.95 }, { 0.44, 0.32, 0.18, 0.85 })

    local iconBox = CreateFrame("Frame", nil, card, "BackdropTemplate")
    iconBox:SetSize(44, 44)
    iconBox:SetPoint("LEFT", card, "LEFT", 10, 0)
    ns.UI.ApplyBackdrop(iconBox, "PILL", { 0.07, 0.05, 0.05, 1.0 }, { 0.62, 0.45, 0.22, 0.95 })
    card.iconBox = iconBox

    local icon = iconBox:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", iconBox, "TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", iconBox, "BOTTOMRIGHT", -3, 3)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.icon = icon

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", iconBox, "TOPRIGHT", 12, -1)
    title:SetPoint("RIGHT", card, "RIGHT", -240, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    card.title = title

    local etaText = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    etaText:SetPoint("TOPRIGHT", card, "TOPRIGHT", -176, -10)
    etaText:SetJustifyH("RIGHT")
    card.etaText = etaText

    local bar = ns.UI.CreateProgressBar(card, 380, 18, ns.COLORS.EMBER)
    bar:SetPoint("BOTTOMLEFT", iconBox, "BOTTOMRIGHT", 12, 1)
    bar:SetPoint("RIGHT", card, "RIGHT", -176, 0)
    card.bar = bar

    local pinBtn = ns.UI.CreateButton(card, 88, 26, "Pin to HUD", "SECONDARY", function()
        if not card._goalId or not ns.Goals or type(ns.Goals.SetPinned) ~= "function" then return end
        if card._isPinned then
            ns.Goals:SetPinned(nil)
        else
            ns.Goals:SetPinned(card._goalId)
        end
        TabGoals:Refresh()
    end)
    pinBtn:SetPoint("RIGHT", card, "RIGHT", -78, 0)
    card.pinBtn = pinBtn

    local delBtn = ns.UI.CreateButton(card, 62, 26, "Delete", "DANGER", function()
        if not card._goalId or not ns.Goals or type(ns.Goals.RemoveGoal) ~= "function" then return end
        ns.Goals:RemoveGoal(card._goalId)
        TabGoals:Refresh()
    end)
    delBtn:SetPoint("RIGHT", card, "RIGHT", -10, 0)
    card.delBtn = delBtn

    goalRows[idx] = card
    return card
end

local function SubmitNewGoal()
    if not ns.Goals or type(ns.Goals.AddGoal) ~= "function" then return end
    local rawName = (nameInput and nameInput:GetText() or ""):match("^%s*(.-)%s*$") or ""
    local rawTarget = tonumber(targetInput and targetInput:GetText() or "")

    if not rawTarget or rawTarget <= 0 then
        ns.Print("Enter a positive numeric target for the goal.")
        return
    end

    local def = {
        kind = selectedType,
        type = selectedType,
        target = rawTarget,
        name = rawName ~= "" and rawName or nil,
    }

    if selectedType == "ITEM" then
        local linkId = string.match(rawName, "item:(%d+)")
        local numId = tonumber(linkId or rawName)
        if numId then
            def.itemID = numId
            def.name = ns.GetItemInfoSafe(numId) or ("Item #" .. tostring(numId))
        elseif rawName ~= "" then
            local instId = ns.GetItemInstantSafe(rawName)
            if instId then
                def.itemID = instId
                def.name = ns.GetItemInfoSafe(instId) or rawName
            else
                def.itemName = rawName
            end
        else
            ns.Print("Enter an Item ID, item link, or item name for Item goals.")
            return
        end
    elseif selectedType == "GOLD" then
        def.name = def.name or (tostring(rawTarget) .. "g Reserve")
    elseif selectedType == "LEVEL" then
        def.name = def.name or ("Reach Level " .. tostring(rawTarget))
    elseif selectedType == "REP" then
        local watched = ns.GetWatchedFactionSafe and ns.GetWatchedFactionSafe()
        def.name = def.name or (watched and watched.name) or "Watched Faction"
    elseif selectedType == "KILLS" then
        def.name = def.name or (tostring(rawTarget) .. " Session Kills")
    end

    def.title = def.name
    ns.Goals:AddGoal(def)
    if nameInput then nameInput:SetText("") end
    if targetInput then targetInput:SetText("") end
    TabGoals:Refresh()
end

function TabGoals:Create(parent)
    root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints(parent)

    -- Top Creator Bar
    local creator = CreateFrame("Frame", nil, root, "BackdropTemplate")
    creator:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    creator:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
    creator:SetHeight(82)
    ns.UI.ApplyBackdrop(creator, "PANEL")

    local hdr = creator:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hdr:SetPoint("TOPLEFT", creator, "TOPLEFT", 12, -10)
    hdr:SetText("|cffffd140NEW FARM GOAL|r")

    local hint = creator:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPRIGHT", creator, "TOPRIGHT", -12, -11)
    hint:SetTextColor(0.68, 0.63, 0.57, 1.0)
    hint:SetText("Pin any goal to dock its live progress bar onto your Cockpit HUD")

    typeCycle = ns.UI.CreateDropdownCycle(creator, "Type:", ns.GOAL_TYPES or {
        { value = "GOLD", label = "Gold Target (g)" },
        { value = "ITEM", label = "Item / Material" },
    }, selectedType, function(val)
        selectedType = val
    end)
    typeCycle:SetWidth(214)
    typeCycle.button:SetWidth(156)
    typeCycle:SetPoint("TOPLEFT", creator, "TOPLEFT", 12, -38)

    nameInput = ns.UI.CreateInputBox(creator, 276, 26, "Name, Item ID or Shift-Click Link...", false, nil, SubmitNewGoal)
    nameInput:SetPoint("LEFT", typeCycle, "RIGHT", 12, 0)

    local tgtLbl = creator:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tgtLbl:SetPoint("LEFT", nameInput, "RIGHT", 12, 0)
    tgtLbl:SetText("Target:")
    tgtLbl:SetTextColor(0.92, 0.86, 0.76, 1.0)

    targetInput = ns.UI.CreateInputBox(creator, 108, 26, "e.g. 100", true, nil, SubmitNewGoal)
    targetInput:SetPoint("LEFT", tgtLbl, "RIGHT", 8, 0)

    local addBtn = ns.UI.CreateButton(creator, 118, 26, "Add Goal", "PRIMARY", SubmitNewGoal)
    addBtn:SetPoint("RIGHT", creator, "RIGHT", -12, -9)

    -- Goals Scroll Panel
    local listPanel = CreateFrame("Frame", nil, root, "BackdropTemplate")
    listPanel:SetPoint("TOPLEFT", creator, "BOTTOMLEFT", 0, -10)
    listPanel:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    ns.UI.ApplyBackdrop(listPanel, "PANEL")

    local listHdr = listPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    listHdr:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 12, -10)
    listHdr:SetText("|cffffd140ACTIVE & COMPLETED GOALS|r")

    local gsf, gChild, gSb, gUpdate = CreateForgedScroll(listPanel)
    gsf:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 10, -34)
    gsf:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -24, 34)
    gSb:SetPoint("TOPLEFT", gsf, "TOPRIGHT", 4, 0)
    gSb:SetPoint("BOTTOMLEFT", gsf, "BOTTOMRIGHT", 4, 0)
    goalScroll = { sf = gsf, child = gChild, update = gUpdate }

    zygorStrip = CreateFrame("Frame", nil, listPanel, "BackdropTemplate")
    zygorStrip:SetPoint("BOTTOMLEFT", listPanel, "BOTTOMLEFT", 10, 6)
    zygorStrip:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -10, 6)
    zygorStrip:SetHeight(24)
    ns.UI.ApplyBackdrop(zygorStrip, "PILL", { 0.08, 0.11, 0.14, 0.95 }, { 0.22, 0.65, 0.90, 0.85 })
    zygorStrip:Hide()

    zygorText = zygorStrip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    zygorText:SetPoint("LEFT", zygorStrip, "LEFT", 8, 0)
    zygorText:SetPoint("RIGHT", zygorStrip, "RIGHT", -8, 0)
    zygorText:SetJustifyH("LEFT")
    zygorText:SetWordWrap(false)

    ns.On("GOALS_UPDATED", function()
        if root and root:IsVisible() then TabGoals:Refresh() end
    end)
    ns.On("GOAL_COMPLETED", function()
        if root and root:IsVisible() then TabGoals:Refresh() end
    end)
    ns.On("SESSION_UPDATED", function()
        if root and root:IsVisible() then TabGoals:Refresh() end
    end)

    return root
end

function TabGoals:Refresh()
    if not root then return end

    for i = 1, #goalRows do
        goalRows[i]:Hide()
    end

    local goals = (ns.Goals and type(ns.Goals.GetGoals) == "function") and (ns.Goals:GetGoals() or {}) or {}
    local pinned = (ns.Goals and type(ns.Goals.GetPinned) == "function") and ns.Goals:GetPinned() or nil
    local pinnedId = pinned and pinned.id

    local gy = 0
    for i = 1, #goals do
        local g = goals[i]
        local card = EnsureGoalCard(goalScroll.child, i)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", goalScroll.child, "TOPLEFT", 0, -gy)
        card:SetPoint("TOPRIGHT", goalScroll.child, "TOPRIGHT", 0, -gy)

        local meta = TYPE_META[g.kind or g.type or "GOLD"] or TYPE_META.GOLD
        local cur = g.current or 0
        local tgt = math.max(1, g.target or 1)
        local pct = math.floor(ns.Clamp(cur / tgt, 0, 1) * 100 + 0.5)
        local done = g.completed or g.isComplete or (cur >= tgt)
        local isPinned = g.pinned or (pinnedId ~= nil and g.id == pinnedId)

        card._goalId = g.id
        card._isPinned = isPinned and true or false

        local iconTex = g.icon or (g.itemID and ns.GetItemIconSafe(g.itemID)) or meta.icon
        card.icon:SetTexture(iconTex)

        local statusTag = done and "|cff44ee66[COMPLETE]|r " or string.format("|cffffd140[%s]|r ", meta.tag)
        card.title:SetText(statusTag .. (g.title or g.name or g.label or "Farm Goal"))

        if done then
            card.bar:SetBarColor(ns.COLORS.GREEN[1], ns.COLORS.GREEN[2], ns.COLORS.GREEN[3], 1)
            card.etaText:SetText("|cff44ee66COMPLETE|r")
        else
            local c = meta.color
            card.bar:SetBarColor(c[1], c[2], c[3], 1)
            card.etaText:SetText("ETA: |cffffd140" .. ns.FormatETA(g.etaSeconds or g.eta) .. "|r")
        end

        local squadTag = (g.squadCount and g.squadCount > 0) and string.format(" (+%s Squad)", ns.FormatNumber(g.squadCount)) or ""
        card.bar:SetValue(cur, tgt, string.format("%s / %s (%d%%)%s", ns.FormatNumber(cur), ns.FormatNumber(tgt), pct, squadTag))

        card.pinBtn:SetLabel(isPinned and "Pinned" or "Pin to HUD")
        card.pinBtn:SetActiveStyle(isPinned)

        card:Show()
        gy = gy + 72
    end

    goalScroll.update(gy)

    local zStep = (ns.Integrations and type(ns.Integrations.GetZygorActiveStep) == "function")
        and ns.Integrations:GetZygorActiveStep()
        or nil
    if zStep and zygorStrip and zygorText then
        zygorText:SetText(string.format("|cff38bdf8Zygor:|r %s [Step %d/%d] — %s",
            zStep.guideTitle, zStep.stepNum, zStep.totalSteps, zStep.goalText))
        zygorStrip:Show()
    elseif zygorStrip then
        zygorStrip:Hide()
    end
end
