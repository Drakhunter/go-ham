-- =========================================================================
-- UI/TabForge.lua
-- 2-Column QoL, Consumable Bar & Cockpit Settings Studio (Zero-Taint)
-- =========================================================================
local _, ns = ...

local TabForge = {}
ns.TabForge = TabForge

local root
local checkboxes = {}
local sliders = {}
local soundCycle, profileCycle, orientCycle

local SOUND_PACK_OPTIONS = {
    { value = "GLADIATOR", label = "Gladiator (War)" },
    { value = "ARCANE",    label = "Arcane (Chime)" },
    { value = "MUTED",     label = "Muted" },
}

local ORIENT_OPTIONS = {
    { value = "HORIZONTAL", label = "Horizontal" },
    { value = "VERTICAL",   label = "Vertical" },
}

local function BindCheckbox(parent, key, label, x, y)
    local initial = ns.GetSetting and ns.GetSetting(key)
    local cb = ns.UI.CreateCheckbox(parent, label, initial, function(val)
        if ns.SetSetting then
            ns.SetSetting(key, val)
        end
    end)
    cb:SetSize(370, 22)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    ns.UI.SetFontSize(cb.label, 12)
    checkboxes[key] = cb
    return cb
end

local function CreateRightScroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, sf)
    child:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, 0)
    child:SetWidth(368)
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
        sb:SetValue(ns.Clamp(sb:GetValue() - delta * 34, 0, maxV))
    end)

    return sf, child, sb
end

function TabForge:Create(parent)
    root = CreateFrame("Frame", nil, parent)
    root:SetAllPoints(parent)

    -- Left Column: Merchant, QoL & Town Prep
    local leftCol = CreateFrame("Frame", nil, root, "BackdropTemplate")
    leftCol:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    leftCol:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
    leftCol:SetWidth(409)
    ns.UI.ApplyBackdrop(leftCol, "PANEL")

    local leftHdr = leftCol:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    leftHdr:SetPoint("TOPLEFT", leftCol, "TOPLEFT", 14, -12)
    leftHdr:SetText("|cffffd140MERCHANT, QOL & TOWN PREP|r")

    local leftDefs = {
        { key = "autoRepair",           label = "Auto-Repair Gear at Merchant" },
        { key = "guildRepair",          label = "Use Guild Bank Funds for Repair (when available)" },
        { key = "autoSellGreys",        label = "Auto-Sell Unprotected Poor (Grey) Items" },
        { key = "buybackSafeLimit",     label = "Buyback Safety Cap (Max 12 Greys per Visit)" },
        { key = "fasterAutoLoot",       label = "Turbo Auto-Loot Speedup" },
        { key = "tooltipAltCounts",     label = "Show Cross-Character Alt Counts in Tooltips" },
        { key = "tooltipVendorPrice",   label = "Show Stack Vendor Value in Tooltips" },
        { key = "tooltipQuestStatus",         label = "Show Quest Item Audit Status in Tooltips" },
        { key = "dedupForeverFriendsTooltip", label = "Avoid Duplicate Alt Tooltip if ForeverFriends Active" },
        { key = "cityPrepReminder",           label = "Town Prep Radar Callout on Entering Cities" },
        { key = "autoAcceptQuests",     label = "Auto-Accept Available Quests" },
        { key = "autoTurnInQuests",     label = "Auto-Turn-In Completed Quests (Single Reward)" },
        { key = "autoSkipSingleGossip", label = "Auto-Skip Single Non-Quest Gossip" },
        { key = "afkAutoPause",         label = "Auto-Pause Session Timer When AFK" },
    }

    local ly = -36
    for i = 1, #leftDefs do
        local d = leftDefs[i]
        BindCheckbox(leftCol, d.key, d.label, 14, ly)
        ly = ly - 21
    end

    sliders.prepMinDurability = ns.UI.CreateSlider(leftCol, "Town Prep Min Durability Threshold", 20, 95, 5,
        (ns.GetSetting and ns.GetSetting("prepMinDurability")) or 60,
        function(v) return string.format("%d%%", math.floor(v + 0.5)) end,
        function(val)
            if ns.SetSetting then ns.SetSetting("prepMinDurability", math.floor(val + 0.5)) end
        end)
    sliders.prepMinDurability:SetSize(376, 40)
    sliders.prepMinDurability:SetPoint("TOPLEFT", leftCol, "TOPLEFT", 14, ly - 4)

    sliders.prepMinFreeBags = ns.UI.CreateSlider(leftCol, "Town Prep Min Free Bag Slots", 2, 24, 1,
        (ns.GetSetting and ns.GetSetting("prepMinFreeBags")) or 8,
        function(v) return string.format("%d slots", math.floor(v + 0.5)) end,
        function(val)
            if ns.SetSetting then ns.SetSetting("prepMinFreeBags", math.floor(val + 0.5)) end
        end)
    sliders.prepMinFreeBags:SetSize(376, 40)
    sliders.prepMinFreeBags:SetPoint("TOPLEFT", leftCol, "TOPLEFT", 14, ly - 48)

    -- Right Column: Consumable Bar, Cockpit HUD & Audio (Scrollable above Diagnostics)
    local rightCol = CreateFrame("Frame", nil, root, "BackdropTemplate")
    rightCol:SetPoint("TOPLEFT", leftCol, "TOPRIGHT", 10, 0)
    rightCol:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    ns.UI.ApplyBackdrop(rightCol, "PANEL")

    local rightHdr = rightCol:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rightHdr:SetPoint("TOPLEFT", rightCol, "TOPLEFT", 14, -12)
    rightHdr:SetText("|cffffd140CONSUMABLE BAR, HUD & AUDIO|r")

    local utilCard = CreateFrame("Frame", nil, rightCol, "BackdropTemplate")
    utilCard:SetPoint("BOTTOMLEFT", rightCol, "BOTTOMLEFT", 12, 10)
    utilCard:SetPoint("BOTTOMRIGHT", rightCol, "BOTTOMRIGHT", -12, 10)
    utilCard:SetHeight(84)
    ns.UI.ApplyBackdrop(utilCard, "CARD")

    local utilTip = utilCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    utilTip:SetPoint("TOPLEFT", utilCard, "TOPLEFT", 12, -10)
    utilTip:SetPoint("RIGHT", utilCard, "RIGHT", -12, 0)
    utilTip:SetJustifyH("LEFT")
    utilTip:SetTextColor(0.74, 0.69, 0.63, 1.0)
    utilTip:SetText("Commands: /goham, /gh bar, /gh prep, /gh q, /gh goals, /gh hud, /gh reset")

    local testBtn = ns.UI.CreateButton(utilCard, 174, 28, "Test Banner", "PRIMARY", function()
        if ns.Callout and type(ns.Callout.ShowTest) == "function" then
            ns.Callout:ShowTest()
        end
    end)
    testBtn:SetPoint("BOTTOMLEFT", utilCard, "BOTTOMLEFT", 12, 10)

    local resetBtn = ns.UI.CreateButton(utilCard, 174, 28, "Reset Positions", "DANGER", function()
        if ns.ResetPositions then
            ns.ResetPositions()
            ns.Print("Cockpit HUD, Consumable Bar & Hub positions reset.")
        end
    end)
    resetBtn:SetPoint("BOTTOMRIGHT", utilCard, "BOTTOMRIGHT", -12, 10)

    local rsf, rChild, rSb = CreateRightScroll(rightCol)
    rsf:SetPoint("TOPLEFT", rightCol, "TOPLEFT", 12, -34)
    rsf:SetPoint("BOTTOMRIGHT", utilCard, "TOPRIGHT", -14, 8)
    rSb:SetPoint("TOPLEFT", rsf, "TOPRIGHT", 4, 0)
    rSb:SetPoint("BOTTOMLEFT", rsf, "BOTTOMRIGHT", 4, 0)

    local ry = -2
    local barDefs = {
        { key = "consumableBarEnabled",    label = "Show Smart Consumable Bar (1-Click)" },
        { key = "consumableBarLocked",     label = "Lock Consumable Bar Position" },
        { key = "consumableBarShowEmpty",  label = "Show Empty Slots on Consumable Bar" },
        { key = "consumableBarShowHearth", label = "Include Hearthstone Slot on Bar" },
    }
    for i = 1, #barDefs do
        BindCheckbox(rChild, barDefs[i].key, barDefs[i].label, 0, ry)
        ry = ry - 23
    end

    local profOpts = (ns.Consumables and type(ns.Consumables.GetProfileOptions) == "function")
        and ns.Consumables:GetProfileOptions()
        or { { value = "AUTO", label = "Auto (Class / Spec)" } }

    profileCycle = ns.UI.CreateDropdownCycle(rChild, "Spec Profile:", profOpts,
        (ns.charDb and ns.charDb.consumableProfile) or "AUTO",
        function(val)
            if ns.Consumables and type(ns.Consumables.SetProfile) == "function" then
                ns.Consumables:SetProfile(val)
            end
        end)
    profileCycle:SetSize(364, 30)
    profileCycle.button:SetWidth(182)
    profileCycle:SetPoint("TOPLEFT", rChild, "TOPLEFT", 0, ry - 2)
    ry = ry - 34

    orientCycle = ns.UI.CreateDropdownCycle(rChild, "Bar Layout:", ORIENT_OPTIONS,
        (ns.GetSetting and ns.GetSetting("consumableBarOrientation")) or "HORIZONTAL",
        function(val)
            if ns.SetSetting then ns.SetSetting("consumableBarOrientation", val) end
        end)
    orientCycle:SetSize(364, 30)
    orientCycle.button:SetWidth(182)
    orientCycle:SetPoint("TOPLEFT", rChild, "TOPLEFT", 0, ry)
    ry = ry - 34

    sliders.consumableBarScale = ns.UI.CreateSlider(rChild, "Consumable Bar Scale", 0.75, 1.40, 0.05,
        (ns.GetSetting and ns.GetSetting("consumableBarScale")) or 1.0,
        function(v) return string.format("%.2fx", v) end,
        function(val)
            if ns.SetSetting then ns.SetSetting("consumableBarScale", val) end
        end)
    sliders.consumableBarScale:SetSize(364, 40)
    sliders.consumableBarScale:SetPoint("TOPLEFT", rChild, "TOPLEFT", 0, ry - 2)
    ry = ry - 52

    local hudDefs = {
        { key = "hudEnabled",           label = "Show Live Cockpit Telemetry Strip" },
        { key = "hudLocked",            label = "Lock Cockpit HUD Position" },
        { key = "hudCompact",           label = "Compact HUD Mode (340px Narrow Strip)" },
        { key = "showWhisperBadge",     label = "Show Unread Whisper Badge on Cockpit HUD" },
        { key = "summonersUnionAlerts", label = "Summoners Union Party / Target Alerts" },
        { key = "zygorQuestProtect",    label = "Protect Zygor Upcoming Guide Items in Audit" },
        { key = "calloutsEnabled",      label = "Enable Top-Center Callout Banners" },
        { key = "reduceMotion",         label = "Reduce Banner & UI Motion Animations" },
        { key = "minimapButton",        label = "Show Draggable Minimap Button" },
    }
    for i = 1, #hudDefs do
        BindCheckbox(rChild, hudDefs[i].key, hudDefs[i].label, 0, ry)
        ry = ry - 23
    end

    sliders.hudScale = ns.UI.CreateSlider(rChild, "Cockpit HUD Scale", 0.70, 1.50, 0.05,
        (ns.GetSetting and ns.GetSetting("hudScale")) or 1.0,
        function(v) return string.format("%.2fx", v) end,
        function(val)
            if ns.SetSetting then ns.SetSetting("hudScale", val) end
        end)
    sliders.hudScale:SetSize(364, 40)
    sliders.hudScale:SetPoint("TOPLEFT", rChild, "TOPLEFT", 0, ry - 4)
    ry = ry - 50

    soundCycle = ns.UI.CreateDropdownCycle(rChild, "Audio Sound Pack:", SOUND_PACK_OPTIONS,
        (ns.GetSetting and ns.GetSetting("soundPack")) or "GLADIATOR",
        function(val)
            if ns.SetSetting then
                ns.SetSetting("soundPack", val)
            end
            if ns.Sound and val ~= "MUTED" then
                ns.Sound:Play("GOAL_DONE")
            end
        end)
    soundCycle:SetSize(364, 30)
    soundCycle.button:SetWidth(182)
    soundCycle:SetPoint("TOPLEFT", rChild, "TOPLEFT", 0, ry)
    ry = ry - 36

    local contentH = math.abs(ry) + 8
    rChild:SetHeight(contentH)
    rsf:SetScript("OnShow", function(self)
        local viewH = self:GetHeight() or 300
        local maxS = math.max(0, contentH - viewH)
        rSb:SetMinMaxValues(0, maxS)
        if maxS <= 0 then rSb:Hide() else rSb:Show() end
    end)

    ns.On("SETTINGS_CHANGED", function()
        if root and root:IsVisible() then
            TabForge:Refresh()
        end
    end)
    ns.On("CONSUMABLES_UPDATED", function()
        if root and root:IsVisible() then
            TabForge:Refresh()
        end
    end)

    return root
end

function TabForge:Refresh()
    if not root or not ns.GetSetting then return end

    for key, cb in pairs(checkboxes) do
        cb:SetChecked(ns.GetSetting(key) and true or false)
    end
    if sliders.prepMinDurability then
        sliders.prepMinDurability:SetSliderValue(ns.GetSetting("prepMinDurability") or 60)
    end
    if sliders.prepMinFreeBags then
        sliders.prepMinFreeBags:SetSliderValue(ns.GetSetting("prepMinFreeBags") or 8)
    end
    if sliders.hudScale then
        sliders.hudScale:SetSliderValue(ns.GetSetting("hudScale") or 1.0)
    end
    if sliders.consumableBarScale then
        sliders.consumableBarScale:SetSliderValue(ns.GetSetting("consumableBarScale") or 1.0)
    end
    if soundCycle then
        soundCycle:SetValue(ns.GetSetting("soundPack") or "GLADIATOR")
    end
    if orientCycle then
        orientCycle:SetValue(ns.GetSetting("consumableBarOrientation") or "HORIZONTAL")
    end
    if profileCycle then
        profileCycle:SetValue((ns.charDb and ns.charDb.consumableProfile) or "AUTO")
    end
end
