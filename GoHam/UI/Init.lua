-- =========================================================================
-- UI/Init.lua
-- Addon Lifecycle, v2.0 Module Bootstrapping, Settings Panel & Slash Cmds
-- =========================================================================
local ADDON_NAME, ns = ...

local initialized = false

local function RegisterSettingsCanvas()
    local panel = CreateFrame("Frame", "GoHamBlizzardSettingsPanel", UIParent, "BackdropTemplate")
    panel.name = "GoHam!"
    panel:Hide()

    local icon = panel:CreateTexture(nil, "ARTWORK")
    icon:SetSize(48, 48)
    icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -20)
    icon:SetTexture(ns.MEDIA.ICON)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -4)
    title:SetText("|cffff8811Go|r|cffffd140Ham!|r  |cff9ea6b3v" .. (ns.GetAddonVersion and ns.GetAddonVersion() or "2.0.0") .. "|r")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    desc:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(true)
    desc:SetText("Session Cockpit (XP/h & Gold/h), Town Prep Radar, Smart Merchant & Bag Optimizer, Farm Goals & Cross-Character Alt Ledger for WoW: Forever.")

    local card = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    card:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -20)
    card:SetSize(520, 178)
    ns.UI.ApplyBackdrop(card, "PANEL")

    local cardHdr = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cardHdr:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -14)
    cardHdr:SetText("|cffffd140QUICK LAUNCH & COMMANDS|r")

    local openBtn = ns.UI.CreateButton(card, 224, 32, "Open GoHam! Command Hub", "PRIMARY", function()
        if ns.Hub and type(ns.Hub.Toggle) == "function" then
            ns.Hub:Toggle()
        end
    end)
    openBtn:SetPoint("TOPLEFT", cardHdr, "BOTTOMLEFT", 0, -14)

    local prepBtn = ns.UI.CreateButton(card, 224, 32, "Town Prep Radar (PREP)", "SECONDARY", function()
        if ns.Hub and type(ns.Hub.ShowTab) == "function" then
            ns.Hub:ShowTab("PREP")
        end
    end)
    prepBtn:SetPoint("LEFT", openBtn, "RIGHT", 16, 0)

    local forgeBtn = ns.UI.CreateButton(card, 224, 30, "Cockpit Settings (FORGE)", "SECONDARY", function()
        if ns.Hub and type(ns.Hub.ShowTab) == "function" then
            ns.Hub:ShowTab("FORGE")
        end
    end)
    forgeBtn:SetPoint("TOPLEFT", openBtn, "BOTTOMLEFT", 0, -12)

    local resetBtn = ns.UI.CreateButton(card, 224, 30, "Reset HUD & Hub Positions", "DANGER", function()
        if ns.ResetPositions then
            ns.ResetPositions()
            ns.Print("Cockpit HUD and Hub positions reset to defaults.")
        end
    end)
    resetBtn:SetPoint("LEFT", forgeBtn, "RIGHT", 16, 0)

    local hint = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 16, 14)
    hint:SetText("Tip: Configure Merchant, Prep, HUD & QoL options inside the |cffff8811FORGE|r tab (|cffffd140/goham forge|r).")

    if Settings and type(Settings.RegisterCanvasLayoutCategory) == "function" then
        local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, panel, "GoHam!")
        if ok and category then
            if type(Settings.RegisterAddOnCategory) == "function" then
                pcall(Settings.RegisterAddOnCategory, category)
            end
            ns.settingsCategory = category
        end
    elseif type(InterfaceOptions_AddCategory) == "function" then
        pcall(InterfaceOptions_AddCategory, panel)
    end
end

local function PrintHelp()
    ns.Print("Commands (|cffffd140/goham|r, |cffffd140/ham|r, |cffffd140/gh|r):")
    ns.Print("  |cffffd140/goham|r - Toggle Command Hub")
    ns.Print("  |cffffd140/goham session|r - Open Session Cockpit tab")
    ns.Print("  |cffffd140/goham prep|r - Open Town Prep & Bag Optimizer tab")
    ns.Print("  |cffffd140/goham quests|r - Open Bag Quest Item Audit")
    ns.Print("  |cffffd140/goham goals|r - Open Farm Goals tab")
    ns.Print("  |cffffd140/goham alts|r - Open Alt Ledger & Search tab")
    ns.Print("  |cffffd140/goham forge|r - Open QoL & Cockpit Settings tab")
    ns.Print("  |cffffd140/goham pause|r - Pause / Resume live session timer")
    ns.Print("  |cffffd140/goham bar|r - Toggle Smart Consumable Bar")
    ns.Print("  |cffffd140/goham hud|r - Toggle Cockpit Telemetry HUD")
    ns.Print("  |cffffd140/goham lock|r - Lock / Unlock Cockpit HUD position")
    ns.Print("  |cffffd140/goham reset|r - Reset HUD & Hub positions")
    ns.Print("  |cffffd140/goham help|r - Show this command list")
end

local function RegisterSlashCommands()
    _G.SLASH_GOHAM1 = "/goham"
    _G.SLASH_GOHAM2 = "/ham"
    _G.SLASH_GOHAM3 = "/gh"

    _G.SlashCmdList["GOHAM"] = function(rawMsg)
        local msg = ns.PlainString(rawMsg) or ""
        local cmd = string.lower(msg:match("^%s*(.-)%s*$") or "")

        if cmd == "" then
            if ns.Hub and type(ns.Hub.Toggle) == "function" then
                ns.Hub:Toggle()
            end
        elseif cmd == "session" then
            if ns.Hub and type(ns.Hub.ShowTab) == "function" then
                ns.Hub:ShowTab("SESSION")
            end
        elseif cmd == "prep" then
            if ns.Hub and type(ns.Hub.ShowTab) == "function" then
                ns.Hub:ShowTab("PREP")
            end
        elseif cmd == "quests" or cmd == "quest" or cmd == "q" then
            if ns.Hub and type(ns.Hub.ShowTab) == "function" then
                ns.Hub:ShowTab("PREP")
            end
            if ns.TabPrep and type(ns.TabPrep.SetRightMode) == "function" then
                ns.TabPrep:SetRightMode("QUESTS")
            end
        elseif cmd == "goals" then
            if ns.Hub and type(ns.Hub.ShowTab) == "function" then
                ns.Hub:ShowTab("GOALS")
            end
        elseif cmd == "alts" then
            if ns.Hub and type(ns.Hub.ShowTab) == "function" then
                ns.Hub:ShowTab("ALTS")
            end
        elseif cmd == "forge" or cmd == "config" or cmd == "settings" then
            if ns.Hub and type(ns.Hub.ShowTab) == "function" then
                ns.Hub:ShowTab("FORGE")
            end
        elseif cmd == "pause" then
            if ns.Session and type(ns.Session.TogglePause) == "function" then
                ns.Session:TogglePause()
            end
        elseif cmd == "bar" or cmd == "cons" or cmd == "consumables" then
            if ns.ConsumableBar and type(ns.ConsumableBar.Toggle) == "function" then
                ns.ConsumableBar:Toggle()
            end
        elseif cmd == "hud" then
            if ns.HUD and type(ns.HUD.Toggle) == "function" then
                ns.HUD:Toggle()
            end
        elseif cmd == "lock" then
            if ns.HUD and type(ns.HUD.ToggleLock) == "function" then
                ns.HUD:ToggleLock()
            end
        elseif cmd == "reset" then
            if ns.ResetPositions then
                ns.ResetPositions()
                ns.Print("Cockpit HUD and Hub positions reset to defaults.")
            end
        elseif cmd == "test" or cmd == "banner" then
            if ns.Callout and type(ns.Callout.ShowTest) == "function" then
                ns.Callout:ShowTest()
            end
        else
            PrintHelp()
        end
    end
end

local function SafeInit(mod)
    if mod and type(mod.Init) == "function" then
        mod:Init()
    end
end

ns.RegisterEvent("ADDON_LOADED", function(_, addonName)
    if initialized then return end
    local name = ns.PlainString(addonName)
    if name ~= ADDON_NAME then return end
    initialized = true

    if type(ns.InitDatabase) == "function" then
        ns.InitDatabase()
    end

    SafeInit(ns.Integrations)
    SafeInit(ns.Session)
    SafeInit(ns.Goals)
    SafeInit(ns.Merchant)
    SafeInit(ns.QuestAudit)
    SafeInit(ns.Consumables)
    SafeInit(ns.Prep)
    SafeInit(ns.Alts)
    SafeInit(ns.QoL)

    SafeInit(ns.HUD)
    SafeInit(ns.ConsumableBar)
    SafeInit(ns.Callout)
    SafeInit(ns.Hub)
    SafeInit(ns.Minimap)

    RegisterSettingsCanvas()
    RegisterSlashCommands()
end)

ns.RegisterEvent("PLAYER_LOGIN", function()
    local ver = ns.GetAddonVersion and ns.GetAddonVersion() or "2.0.0"
    ns.Print(string.format("v%s Cockpit ready! Type |cffffd140/goham|r to open the Hub or |cffffd140/goham help|r for commands.", ver))
end)
