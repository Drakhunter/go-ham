-- =========================================================================
-- UI/CalloutBanner.lua
-- Top-Center FIFO Molten Forge Callout Queue (Goal, Town Prep, Loot, Level)
-- =========================================================================
local _, ns = ...

local Callout = {}
ns.Callout = Callout

local bannerFrame
local queue = {}
local activePayload = nil
local phase = "IDLE" -- "IDLE", "IN", "HOLD", "OUT"
local timer = 0

local BASE_Y = -112
local activeBaseY = BASE_Y
local IN_DUR = 0.22
local OUT_DUR = 0.34
local MAX_QUEUE = 8

local KIND_DEFAULTS = {
    GOAL_COMPLETED = { label = "GOAL COMPLETED", color = ns.COLORS.GREEN,  sound = "GOAL_DONE" },
    GOAL           = { label = "GOAL COMPLETED", color = ns.COLORS.GREEN,  sound = "GOAL_DONE" },
    TOWN_PREP      = { label = "TOWN PREP RADAR", color = ns.COLORS.GOLD,   sound = "PREP_WARN" },
    PREP           = { label = "TOWN PREP RADAR", color = ns.COLORS.GOLD,   sound = "PREP_WARN" },
    PREP_REMINDER  = { label = "TOWN PREP RADAR", color = ns.COLORS.GOLD,   sound = "PREP_WARN" },
    EPIC_DROP      = { label = "EPIC LOOT",      color = ns.COLORS.PURPLE, sound = "LOOT_EPIC" },
    LEGENDARY_DROP = { label = "LEGENDARY LOOT", color = ns.COLORS.ORANGE, sound = "LOOT_EPIC" },
    RARE_DROP      = { label = "RARE LOOT",      color = ns.COLORS.BLUE,   sound = "LOOT_RARE" },
    LEVEL_UP       = { label = "LEVEL UP!",      color = ns.COLORS.GOLD,   sound = "LEVEL_UP" },
}

local function ResolveKindPreset(kind)
    if not kind then return nil end
    local key = string.upper(tostring(kind)):gsub("[%s%-]+", "_")
    return KIND_DEFAULTS[key]
end

local function StartNext()
    if #queue == 0 then
        activePayload = nil
        activeBaseY = BASE_Y
        phase = "IDLE"
        if bannerFrame then
            bannerFrame:Hide()
            bannerFrame:SetAlpha(0)
        end
        return
    end

    activePayload = table.remove(queue, 1)
    if not bannerFrame then return end

    local preset = ResolveKindPreset(activePayload.kind)
    local c = activePayload.color or (preset and preset.color) or ns.COLORS.GOLD
    local r, g, b = c[1] or 1.0, c[2] or 0.82, c[3] or 0.25

    bannerFrame:SetBackdropBorderColor(r, g, b, 1.0)
    bannerFrame.topAccent:SetVertexColor(r, g, b, 0.95)
    bannerFrame.botAccent:SetVertexColor(r, g, b, 0.72)
    bannerFrame.glow:SetVertexColor(r, g, b, 0.40)

    bannerFrame.icon:SetTexture(activePayload.icon or ns.MEDIA.ICON)
    bannerFrame.iconBorder:SetBackdropBorderColor(r, g, b, 1.0)

    local kindText = (preset and preset.label) or (activePayload.kind and tostring(activePayload.kind)) or ""
    if kindText ~= "" then
        bannerFrame.kindLabel:SetText(string.upper(kindText))
        bannerFrame.kindLabel:SetTextColor(r, g, b, 0.95)
        bannerFrame.kindLabel:Show()
    else
        bannerFrame.kindLabel:Hide()
    end

    bannerFrame.title:SetText(activePayload.title or "GoHam!")
    bannerFrame.title:SetTextColor(r, g, b, 1.0)
    bannerFrame.subtitle:SetText(activePayload.subtitle or "")

    local cue = activePayload.sound or (preset and preset.sound)
    if cue and ns.Sound then
        ns.Sound:Play(cue)
    end

    activeBaseY = (ns.Suite and type(ns.Suite.GetToastYOffset) == "function"
        and ns.Suite:GetToastYOffset("GoHam", BASE_Y)) or BASE_Y
    timer = 0
    local reduce = ns.GetSetting and ns.GetSetting("reduceMotion")
    bannerFrame:Show()
    if reduce then
        phase = "HOLD"
        bannerFrame:SetAlpha(1.0)
        bannerFrame:ClearAllPoints()
        bannerFrame:SetPoint("TOP", UIParent, "TOP", 0, activeBaseY)
    else
        phase = "IN"
        bannerFrame:SetAlpha(0)
        bannerFrame:ClearAllPoints()
        bannerFrame:SetPoint("TOP", UIParent, "TOP", 0, activeBaseY + 12)
        ns.UI.PulseScale(bannerFrame.iconBorder, 1.24, 0.28)
    end
end

local function OnBannerUpdate(_, elapsed)
    if phase == "IDLE" or not activePayload or not bannerFrame then
        return
    end

    elapsed = math.min(elapsed or 0, 0.1)
    timer = timer + elapsed

    local reduce = ns.GetSetting and ns.GetSetting("reduceMotion")
    local holdDur = tonumber(activePayload.duration) or 2.8

    if phase == "IN" then
        local t = ns.Clamp(timer / IN_DUR, 0, 1)
        local inv = 1 - t
        local eased = 1 - inv * inv * inv
        bannerFrame:SetAlpha(eased)
        local yOff = activeBaseY + (1 - eased) * 12
        bannerFrame:ClearAllPoints()
        bannerFrame:SetPoint("TOP", UIParent, "TOP", 0, yOff)
        if t >= 1 then
            phase = "HOLD"
            timer = 0
            bannerFrame:SetAlpha(1.0)
            bannerFrame:ClearAllPoints()
            bannerFrame:SetPoint("TOP", UIParent, "TOP", 0, activeBaseY)
        end
    elseif phase == "HOLD" then
        if timer >= holdDur then
            if reduce then
                StartNext()
            else
                phase = "OUT"
                timer = 0
            end
        end
    elseif phase == "OUT" then
        local t = ns.Clamp(timer / OUT_DUR, 0, 1)
        bannerFrame:SetAlpha(1 - t)
        local yOff = activeBaseY + t * 14
        bannerFrame:ClearAllPoints()
        bannerFrame:SetPoint("TOP", UIParent, "TOP", 0, yOff)
        if t >= 1 then
            StartNext()
        end
    end
end

local function CreateBanner()
    bannerFrame = CreateFrame("Frame", "GoHamCalloutFrame", UIParent, "BackdropTemplate")
    bannerFrame:SetSize(450, 76)
    bannerFrame:SetPoint("TOP", UIParent, "TOP", 0, BASE_Y)
    bannerFrame:SetFrameStrata("DIALOG")
    bannerFrame:SetFrameLevel(20)
    bannerFrame:EnableMouse(false)
    ns.UI.ApplyBackdrop(bannerFrame, "WINDOW", { 0.06, 0.04, 0.04, 0.95 }, { 1.00, 0.72, 0.22, 1.0 })
    bannerFrame:Hide()

    local topAccent = bannerFrame:CreateTexture(nil, "ARTWORK")
    topAccent:SetPoint("TOPLEFT", bannerFrame, "TOPLEFT", 6, -5)
    topAccent:SetPoint("TOPRIGHT", bannerFrame, "TOPRIGHT", -6, -5)
    topAccent:SetHeight(2)
    topAccent:SetTexture("Interface\\Buttons\\WHITE8X8")
    bannerFrame.topAccent = topAccent

    local botAccent = bannerFrame:CreateTexture(nil, "ARTWORK")
    botAccent:SetPoint("BOTTOMLEFT", bannerFrame, "BOTTOMLEFT", 6, 5)
    botAccent:SetPoint("BOTTOMRIGHT", bannerFrame, "BOTTOMRIGHT", -6, 5)
    botAccent:SetHeight(2)
    botAccent:SetTexture("Interface\\Buttons\\WHITE8X8")
    bannerFrame.botAccent = botAccent

    local iconBorder = CreateFrame("Frame", nil, bannerFrame, "BackdropTemplate")
    iconBorder:SetSize(48, 48)
    iconBorder:SetPoint("LEFT", bannerFrame, "LEFT", 14, 0)
    ns.UI.ApplyBackdrop(iconBorder, "PILL", { 0.08, 0.06, 0.06, 1.0 }, { 1.00, 0.72, 0.22, 1.0 })
    bannerFrame.iconBorder = iconBorder

    local glow = bannerFrame:CreateTexture(nil, "BACKGROUND")
    glow:SetSize(92, 92)
    glow:SetPoint("CENTER", iconBorder, "CENTER", 0, 0)
    glow:SetTexture(ns.MEDIA.GLOW)
    glow:SetBlendMode("ADD")
    bannerFrame.glow = glow

    local icon = iconBorder:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", iconBorder, "TOPLEFT", 4, -4)
    icon:SetPoint("BOTTOMRIGHT", iconBorder, "BOTTOMRIGHT", -4, 4)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(ns.MEDIA.ICON)
    bannerFrame.icon = icon

    local kindLabel = bannerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    kindLabel:SetPoint("TOPRIGHT", bannerFrame, "TOPRIGHT", -14, -10)
    kindLabel:SetJustifyH("RIGHT")
    bannerFrame.kindLabel = kindLabel

    local title = bannerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", iconBorder, "TOPRIGHT", 12, -2)
    title:SetPoint("RIGHT", bannerFrame, "RIGHT", -118, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    ns.UI.SetFontSize(title, 17, "OUTLINE")
    bannerFrame.title = title

    local subtitle = bannerFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    subtitle:SetPoint("RIGHT", bannerFrame, "RIGHT", -16, 0)
    subtitle:SetJustifyH("LEFT")
    subtitle:SetWordWrap(false)
    subtitle:SetTextColor(0.92, 0.88, 0.82, 1.0)
    bannerFrame.subtitle = subtitle

    bannerFrame:SetScript("OnUpdate", OnBannerUpdate)

    if ns.Suite then
        if type(ns.Suite.RegisterToastFrame) == "function" then
            ns.Suite:RegisterToastFrame("GoHam", bannerFrame, BASE_Y, 76)
        end
        if type(ns.Suite.RegisterFrame) == "function" then
            ns.Suite:RegisterFrame("GoHam", "CalloutBanner", bannerFrame, "TOAST")
        end
    end
end

function Callout:Init()
    if not bannerFrame then
        CreateBanner()
    end

    ns.On("CALLOUT", function(payload)
        self:Show(payload)
    end)
end

function Callout:Show(payload)
    if type(payload) ~= "table" then return end
    if ns.GetSetting and not ns.GetSetting("calloutsEnabled") then
        return
    end
    if not bannerFrame then
        CreateBanner()
    end
    if #queue >= MAX_QUEUE then
        table.remove(queue, 1)
    end
    queue[#queue + 1] = payload
    if phase == "IDLE" then
        StartNext()
    end
end

function Callout:ClearQueue()
    queue = {}
end

function Callout:ShowTest()
    self:Show({
        kind = "GOAL_COMPLETED",
        title = "GoHam! Cockpit Ready",
        subtitle = "Molten Forge Callout Banner - Goal, Prep, Epic Loot & Level Alerts",
        color = ns.COLORS.GOLD,
        icon = ns.MEDIA.ICON,
        sound = "GOAL_DONE",
        duration = 2.8,
    })
end
