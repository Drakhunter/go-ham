-- =========================================================================
-- UI/MinimapButton.lua
-- Draggable 32x32 Minimap Button + Addon Compartment Global Handlers
-- =========================================================================
local _, ns = ...

local MinimapMod = {}
ns.Minimap = MinimapMod

local btn
local isDragging = false

local MINIMAP_SHAPES = {
    ["ROUND"]                = { true,  true,  true,  true  },
    ["SQUARE"]               = { false, false, false, false },
    ["CORNER-TOPLEFT"]       = { false, false, false, true  },
    ["CORNER-TOPRIGHT"]      = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]    = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]   = { true,  false, false, false },
    ["SIDE-LEFT"]            = { false, true,  false, true  },
    ["SIDE-RIGHT"]           = { true,  false, true,  false },
    ["SIDE-TOP"]             = { false, false, true,  true  },
    ["SIDE-BOTTOM"]          = { true,  true,  false, false },
    ["TRICORNER-TOPLEFT"]    = { false, true,  true,  true  },
    ["TRICORNER-TOPRIGHT"]   = { true,  false, true,  true  },
    ["TRICORNER-BOTTOMLEFT"] = { true,  true,  false, true  },
    ["TRICORNER-BOTTOMRIGHT"]= { true,  true,  true,  false },
}

local function UpdatePosition(angleDeg)
    if not btn or not Minimap then return end
    local deg = tonumber(angleDeg) or 215
    local rad = math.rad(deg)
    local cos = math.cos(rad)
    local sin = math.sin(rad)

    local q = 1
    if cos < 0 then q = q + 1 end
    if sin > 0 then q = q + 2 end

    local shape = "ROUND"
    if type(GetMinimapShape) == "function" then
        local ok, s = pcall(GetMinimapShape)
        s = ok and ns.PlainString(s)
        if s and MINIMAP_SHAPES[s] then
            shape = s
        end
    end

    local isRound = MINIMAP_SHAPES[shape][q]
    local w = (ns.PlainNumber(Minimap:GetWidth()) or 140) * 0.5 + 10
    local h = (ns.PlainNumber(Minimap:GetHeight()) or 140) * 0.5 + 10

    local x, y
    if isRound then
        x = cos * w
        y = sin * h
    else
        x = ns.Clamp(cos * (w * 1.4142), -w, w)
        y = ns.Clamp(sin * (h * 1.4142), -h, h)
    end

    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function SyncVisibility()
    if not btn then return end
    local show = ns.GetSetting and ns.GetSetting("minimapButton")
    local suiteHide = ns.Suite and type(ns.Suite.ShouldHideMinimapButton) == "function"
        and ns.Suite:ShouldHideMinimapButton("GoHam")
    if show == false or suiteHide then
        btn:Hide()
    else
        btn:Show()
        UpdatePosition(ns.GetSetting and ns.GetSetting("minimapAngle") or 215)
    end
end

local function ShowTooltip(anchor)
    if not GameTooltip then return end
    GameTooltip:SetOwner(anchor, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("|cffff8811Go|r|cffffd140Ham!|r Cockpit", 1, 1, 1)

    if ns.Session and type(ns.Session.GetMetrics) == "function" then
        local m = ns.Session:GetMetrics() or {}
        local gph = m.netGoldPerHour or m.goldPerHour or 0
        if m.isMaxLevel then
            GameTooltip:AddDoubleLine("Rep / Kills per Hour:", string.format("%s / %s", ns.FormatNumber(m.repPerHour or 0), ns.FormatNumber(m.killsPerHour or 0)), 0.85, 0.85, 0.85, 0.4, 0.8, 1)
        else
            GameTooltip:AddDoubleLine("XP / Hour:", string.format("%s/h (ETA %s)", ns.FormatNumber(m.xpPerHour or 0), ns.FormatETA(m.etaToDing or m.etaSeconds or m.levelEta or m.eta)), 0.85, 0.85, 0.85, 0.4, 0.8, 1)
        end
        GameTooltip:AddDoubleLine("Net Gold / Hour:", ns.FormatMoneyShort(gph) .. "/h", 0.85, 0.85, 0.85, 1, 1, 1)
    end

    if ns.Prep and type(ns.Prep.GetReport) == "function" then
        local r = ns.Prep:GetReport() or {}
        GameTooltip:AddDoubleLine("Town Prep Readiness:", string.format("%d%% (%s)", r.score or 100, r.status or "READY"), 0.85, 0.85, 0.85, 0.3, 0.9, 0.45)
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffd140Left-Click:|r Toggle GoHam! Hub", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("|cffffd140Right-Click:|r Open Town Prep (PREP)", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("|cffffd140Shift + Left-Click:|r Pause / Resume Session", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("|cffffd140Drag:|r Move around Minimap", 0.72, 0.72, 0.72)
    GameTooltip:Show()
end

local function HandleClick(mouseBtn)
    if IsShiftKeyDown and IsShiftKeyDown() and mouseBtn == "LeftButton" then
        if ns.Session and type(ns.Session.TogglePause) == "function" then
            ns.Session:TogglePause()
        end
        return
    end
    if mouseBtn == "RightButton" then
        if ns.Hub and type(ns.Hub.ShowTab) == "function" then
            ns.Hub:ShowTab("PREP")
        end
        return
    end
    if ns.Hub and type(ns.Hub.Toggle) == "function" then
        ns.Hub:Toggle()
    end
end

local function CreateMinimapButton()
    local parent = Minimap or UIParent
    btn = CreateFrame("Button", "GoHamMinimapButton", parent)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(ns.MEDIA.ICON)
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:LockHighlight()
        self:SetScript("OnUpdate", function()
            if not Minimap then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            mx = ns.PlainNumber(mx) or 0
            my = ns.PlainNumber(my) or 0
            cx = ns.PlainNumber(cx) or 0
            cy = ns.PlainNumber(cy) or 0
            scale = ns.PlainNumber(scale) or 1
            if scale == 0 then scale = 1 end
            cx = cx / scale
            cy = cy / scale
            local deg = math.deg(math.atan2(cy - my, cx - mx))
            if deg < 0 then deg = deg + 360 end
            UpdatePosition(deg)
            if ns.db and ns.db.settings then
                ns.db.settings.minimapAngle = math.floor(deg + 0.5)
            end
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        isDragging = false
        self:UnlockHighlight()
        self:SetScript("OnUpdate", nil)
        if ns.db and ns.db.settings then
            ns.Emit("SETTINGS_CHANGED", "minimapAngle", ns.db.settings.minimapAngle)
        end
    end)

    btn:SetScript("OnClick", function(_, mouseBtn)
        if isDragging then return end
        if ns.Sound then ns.Sound:Play("UI_CLICK") end
        HandleClick(mouseBtn)
    end)

    btn:SetScript("OnEnter", function(self)
        ShowTooltip(self)
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    if ns.Suite then
        if type(ns.Suite.RegisterFrame) == "function" then
            ns.Suite:RegisterFrame("GoHam", "MinimapButton", btn, "MINIMAP")
        end
        if type(ns.Suite.RegisterMinimapData) == "function" then
            ns.Suite:RegisterMinimapData("GoHam", {
                id = "GoHam",
                name = "GoHam! Cockpit",
                shortLabel = "GoHam!",
                icon = ns.MEDIA.ICON,
                colorHex = "ff8811",
                onClick = function(arg1, arg2)
                    local mouseBtn = (type(arg1) == "string" and arg1) or (type(arg2) == "string" and arg2) or "LeftButton"
                    if ns.Sound then ns.Sound:Play("UI_CLICK") end
                    HandleClick(mouseBtn)
                end,
                onEnter = function(anchor)
                    if anchor then ShowTooltip(anchor) end
                end,
                onLeave = function()
                    if GameTooltip then GameTooltip:Hide() end
                end,
                onTooltip = ShowTooltip,
                tooltip = ShowTooltip,
            })
        end
    end
end

function MinimapMod:Init()
    if not btn then
        CreateMinimapButton()
    end
    SyncVisibility()

    ns.On("SETTINGS_CHANGED", function(key)
        if key == "minimapButton" or key == "minimapAngle" then
            SyncVisibility()
        end
    end)

    if ns.Suite and type(ns.Suite.On) == "function" then
        ns.Suite:On("UI_HOST_REGISTERED", function()
            SyncVisibility()
        end)
    end
end

-- Addon Compartment Global Callbacks (referenced in GoHam.toc)
function GoHam_OnAddonCompartmentClick(_, buttonName)
    if ns.Sound then ns.Sound:Play("UI_CLICK") end
    HandleClick(buttonName or "LeftButton")
end

function GoHam_OnAddonCompartmentEnter(_, menuButton)
    if menuButton then
        ShowTooltip(menuButton)
    end
end

function GoHam_OnAddonCompartmentLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end
