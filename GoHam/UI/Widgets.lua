-- =========================================================================
-- UI/Widgets.lua
-- Shared Molten Forge UI toolkit (zero Blizzard dropdown taint)
-- =========================================================================
local _, ns = ...

local UI = {}
ns.UI = UI

local BACKDROPS = {
    WINDOW = {
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        edgeSize = 20,
        insets = { left = 5, right = 5, top = 5, bottom = 5 },
        bg = { 0.06, 0.05, 0.05, 0.97 },
        border = { 0.85, 0.62, 0.18, 1.0 },
    },
    PANEL = {
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
        bg = { 0.09, 0.07, 0.07, 0.94 },
        border = { 0.48, 0.35, 0.18, 0.90 },
    },
    CARD = {
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
        bg = { 0.13, 0.10, 0.09, 0.94 },
        border = { 0.42, 0.30, 0.16, 0.85 },
    },
    PILL = {
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
        bg = { 0.14, 0.11, 0.10, 0.95 },
        border = { 0.55, 0.38, 0.18, 0.90 },
    },
    TOOLTIP = {
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
        bg = { 0.05, 0.04, 0.04, 0.98 },
        border = { 0.92, 0.68, 0.20, 1.0 },
    },
}

local BUTTON_STYLES = {
    PRIMARY = {
        bg = { 0.68, 0.28, 0.06, 0.95 },
        bgHover = { 0.88, 0.38, 0.08, 1.00 },
        bgDisabled = { 0.20, 0.17, 0.16, 0.85 },
        border = { 1.00, 0.72, 0.22, 1.00 },
        text = { 1.00, 0.95, 0.84, 1.00 },
    },
    SECONDARY = {
        bg = { 0.16, 0.13, 0.11, 0.95 },
        bgHover = { 0.24, 0.19, 0.15, 0.98 },
        bgDisabled = { 0.11, 0.10, 0.10, 0.80 },
        border = { 0.56, 0.42, 0.22, 0.95 },
        text = { 0.94, 0.88, 0.78, 1.00 },
    },
    DANGER = {
        bg = { 0.48, 0.10, 0.10, 0.95 },
        bgHover = { 0.68, 0.14, 0.14, 1.00 },
        bgDisabled = { 0.20, 0.12, 0.12, 0.80 },
        border = { 0.95, 0.32, 0.24, 1.00 },
        text = { 1.00, 0.90, 0.88, 1.00 },
    },
    TAB = {
        bg = { 0.12, 0.09, 0.08, 0.92 },
        bgHover = { 0.22, 0.16, 0.12, 0.98 },
        bgDisabled = { 0.10, 0.08, 0.08, 0.85 },
        border = { 0.44, 0.32, 0.18, 0.85 },
        text = { 0.78, 0.72, 0.65, 1.00 },
    },
}

function UI.ApplyBackdrop(frame, styleName, bgOverride, borderOverride)
    if not frame or not frame.SetBackdrop then return end
    local cfg = BACKDROPS[styleName] or BACKDROPS.CARD
    frame:SetBackdrop({
        bgFile = cfg.bgFile,
        edgeFile = cfg.edgeFile,
        edgeSize = cfg.edgeSize,
        insets = cfg.insets,
    })
    local bg = bgOverride or cfg.bg
    local bd = borderOverride or cfg.border
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4] or 1)
end

function UI.SetFontSize(fs, size, flags)
    if not fs or not fs.GetFont then return end
    local font, _, oldFlags = fs:GetFont()
    if font then
        fs:SetFont(font, size, flags or oldFlags or "")
    end
end

function UI.CreateButton(parent, width, height, text, styleName, onClick)
    local style = BUTTON_STYLES[styleName] or BUTTON_STYLES.SECONDARY
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width or 120, height or 28)
    UI.ApplyBackdrop(btn, "PILL", style.bg, style.border)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER", 0, 0)
    label:SetText(text or "")
    label:SetTextColor(style.text[1], style.text[2], style.text[3], style.text[4])
    btn.label = label
    btn._style = style
    btn._active = false

    function btn:SetLabel(t)
        self.label:SetText(t or "")
    end

    function btn:SetActiveStyle(isActive)
        self._active = isActive and true or false
        if self._active then
            self:SetBackdropColor(0.68, 0.28, 0.06, 0.98)
            self:SetBackdropBorderColor(1.00, 0.78, 0.24, 1.00)
            self.label:SetTextColor(1.00, 0.94, 0.80, 1.00)
        elseif not self:IsEnabled() then
            self:SetBackdropColor(unpack(self._style.bgDisabled))
            self:SetBackdropBorderColor(0.32, 0.28, 0.24, 0.7)
            self.label:SetTextColor(0.50, 0.46, 0.42, 1.0)
        else
            self:SetBackdropColor(unpack(self._style.bg))
            self:SetBackdropBorderColor(unpack(self._style.border))
            self.label:SetTextColor(unpack(self._style.text))
        end
    end

    function btn:SetForgedEnabled(enabled)
        if enabled then
            self:Enable()
        else
            self:Disable()
        end
        self:SetActiveStyle(self._active)
    end

    btn:SetScript("OnEnter", function(self)
        if not self:IsEnabled() or self._active then return end
        self:SetBackdropColor(unpack(self._style.bgHover))
        self:SetBackdropBorderColor(1.00, 0.78, 0.28, 1.0)
    end)

    btn:SetScript("OnLeave", function(self)
        self:SetActiveStyle(self._active)
    end)

    btn:SetScript("OnClick", function(self, mouseBtn)
        if ns.Sound then ns.Sound:Play("UI_CLICK") end
        if type(onClick) == "function" then
            onClick(self, mouseBtn)
        end
    end)

    return btn
end

function UI.CreateProgressBar(parent, width, height, color)
    local bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetSize(width or 180, height or 14)
    UI.ApplyBackdrop(bar, "PILL", { 0.05, 0.04, 0.04, 0.96 }, { 0.35, 0.28, 0.20, 0.85 })

    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 2, 2)
    fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    local c = color or ns.COLORS.EMBER
    fill:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    fill:SetWidth(1)
    bar.fill = fill

    local sheen = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    sheen:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    sheen:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
    sheen:SetHeight(math.max(2, math.floor((height or 14) * 0.35)))
    sheen:SetTexture("Interface\\Buttons\\WHITE8X8")
    sheen:SetVertexColor(1, 1, 1, 0.16)
    bar.sheen = sheen

    local text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER", bar, "CENTER", 0, 0)
    bar.text = text

    function bar:SetBarColor(r, g, b, a)
        self.fill:SetVertexColor(r, g, b, a or 1)
    end

    function bar:SetValue(val, maxVal, labelText)
        local maxV = (maxVal and maxVal > 0) and maxVal or 1
        local pct = ns.Clamp((val or 0) / maxV, 0, 1)
        local innerW = math.max(1, self:GetWidth() - 4)
        if pct <= 0.001 then
            self.fill:Hide()
            self.sheen:Hide()
        else
            self.fill:Show()
            self.sheen:Show()
            self.fill:SetWidth(math.max(2, innerW * pct))
        end
        if labelText ~= nil then
            self.text:SetText(labelText)
        end
    end

    return bar
end

function UI.CreateCheckbox(parent, labelText, initial, onChange)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(300, 24)
    row._checked = initial and true or false

    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    box:SetSize(18, 18)
    box:SetPoint("LEFT", row, "LEFT", 0, 0)
    UI.ApplyBackdrop(box, "PILL", { 0.08, 0.06, 0.06, 0.98 }, { 0.56, 0.42, 0.22, 0.95 })
    row.box = box

    local mark = box:CreateTexture(nil, "OVERLAY")
    mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    mark:SetTexture("Interface\\Buttons\\WHITE8X8")
    mark:SetVertexColor(1.00, 0.62, 0.14, 1.0)
    row.mark = mark

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    label:SetText(labelText or "")
    label:SetTextColor(0.94, 0.90, 0.84, 1.0)
    row.label = label

    local function Sync()
        if row._checked then
            mark:Show()
            box:SetBackdropBorderColor(1.00, 0.72, 0.22, 1.0)
        else
            mark:Hide()
            box:SetBackdropBorderColor(0.45, 0.35, 0.22, 0.85)
        end
    end
    Sync()

    function row:SetChecked(val)
        self._checked = val and true or false
        Sync()
    end

    function row:GetChecked()
        return self._checked
    end

    row:SetScript("OnClick", function(self)
        self._checked = not self._checked
        Sync()
        if ns.Sound then ns.Sound:Play("UI_CLICK") end
        if type(onChange) == "function" then
            onChange(self._checked)
        end
    end)

    return row
end

function UI.CreateSlider(parent, labelText, minVal, maxVal, step, initial, formatFn, onChange)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(300, 42)

    local label = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    label:SetText(labelText or "")
    label:SetTextColor(0.92, 0.86, 0.76, 1.0)

    local valText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    valText:SetTextColor(1.00, 0.82, 0.25, 1.0)

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -18)
    slider:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -18)
    slider:SetHeight(16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step or 0.05)
    slider:SetObeyStepOnDrag(true)
    UI.ApplyBackdrop(slider, "PILL", { 0.06, 0.05, 0.05, 0.96 }, { 0.42, 0.32, 0.18, 0.9 })

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(14, 18)
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(1.00, 0.65, 0.16, 1.0)
    slider:SetThumbTexture(thumb)

    local function UpdateLabel(v)
        if type(formatFn) == "function" then
            valText:SetText(formatFn(v))
        else
            valText:SetText(string.format("%.2f", v))
        end
    end

    slider._suppress = true
    slider:SetValue(initial or minVal)
    UpdateLabel(initial or minVal)
    slider._suppress = false

    slider:SetScript("OnValueChanged", function(self, value)
        local s = step or 0.05
        local snapped = math.floor(value / s + 0.5) * s
        snapped = ns.Clamp(snapped, minVal, maxVal)
        UpdateLabel(snapped)
        if not self._suppress and type(onChange) == "function" then
            onChange(snapped)
        end
    end)

    function holder:SetSliderValue(v)
        slider._suppress = true
        slider:SetValue(v)
        UpdateLabel(v)
        slider._suppress = false
    end

    holder.slider = slider
    return holder
end

function UI.CreateDropdownCycle(parent, labelText, options, initial, onChange)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(300, 32)

    local label = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", holder, "LEFT", 0, 0)
    label:SetText(labelText or "")
    label:SetTextColor(0.92, 0.86, 0.76, 1.0)

    local idx = 1
    for i = 1, #options do
        if options[i].value == initial then
            idx = i
            break
        end
    end

    local btn = UI.CreateButton(holder, 148, 24, options[idx].label, "SECONDARY", function(self)
        idx = (idx % #options) + 1
        local opt = options[idx]
        self:SetLabel(opt.label)
        if type(onChange) == "function" then
            onChange(opt.value)
        end
    end)
    btn:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    holder.button = btn

    function holder:SetValue(val)
        for i = 1, #options do
            if options[i].value == val then
                idx = i
                btn:SetLabel(options[i].label)
                return
            end
        end
    end

    return holder
end

function UI.CreateInputBox(parent, width, height, placeholder, numeric, onTextChanged, onEnter)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetSize(width or 180, height or 26)
    UI.ApplyBackdrop(box, "PILL", { 0.06, 0.05, 0.05, 0.98 }, { 0.45, 0.34, 0.20, 0.90 })

    local eb = CreateFrame("EditBox", nil, box)
    eb:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -2)
    eb:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 2)
    eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlight)
    eb:SetMaxLetters(64)
    if numeric then
        eb:SetNumeric(true)
    end

    local ph = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", eb, "LEFT", 2, 0)
    ph:SetText(placeholder or "")
    ph:SetTextColor(0.55, 0.50, 0.45, 0.9)

    local function SyncPlaceholder()
        local txt = eb:GetText() or ""
        if txt == "" and not eb:HasFocus() then
            ph:Show()
        else
            ph:Hide()
        end
    end

    eb:SetScript("OnEditFocusGained", function()
        box:SetBackdropBorderColor(1.00, 0.72, 0.22, 1.0)
        ph:Hide()
    end)

    eb:SetScript("OnEditFocusLost", function()
        box:SetBackdropBorderColor(0.45, 0.34, 0.20, 0.90)
        SyncPlaceholder()
    end)

    eb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if type(onEnter) == "function" then
            onEnter(self:GetText() or "")
        end
    end)

    eb:SetScript("OnTextChanged", function(self, userInput)
        SyncPlaceholder()
        if type(onTextChanged) == "function" then
            onTextChanged(self:GetText() or "", userInput)
        end
    end)

    SyncPlaceholder()

    function box:GetText()
        return eb:GetText() or ""
    end

    function box:SetText(val)
        eb:SetText(val or "")
        SyncPlaceholder()
    end

    function box:ClearFocus()
        eb:ClearFocus()
    end

    box.editBox = eb
    return box
end

function UI.CreateStatCard(parent, width, height, titleText, valueText, accentColor)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetSize(width or 125, height or 62)
    UI.ApplyBackdrop(card, "CARD")

    local accent = card:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", card, "TOPLEFT", 3, -3)
    accent:SetPoint("TOPRIGHT", card, "TOPRIGHT", -3, -3)
    accent:SetHeight(3)
    accent:SetTexture("Interface\\Buttons\\WHITE8X8")
    local c = accentColor or ns.COLORS.EMBER
    accent:SetVertexColor(c[1], c[2], c[3], 0.90)
    card.accent = accent

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOP", card, "TOP", 0, -9)
    title:SetText(titleText or "")
    title:SetTextColor(0.72, 0.66, 0.60, 1.0)
    card.title = title

    local val = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    val:SetPoint("BOTTOM", card, "BOTTOM", 0, 9)
    val:SetText(valueText or "0")
    val:SetTextColor(c[1], c[2], c[3], 1.0)
    card.value = val

    function card:SetValue(v, r, g, b)
        self.value:SetText(tostring(v))
        if r and g and b then
            self.value:SetTextColor(r, g, b, 1.0)
            self.accent:SetVertexColor(r, g, b, 0.90)
        end
    end

    return card
end

function UI.PulseScale(frame, peakScale, duration)
    if not frame or not frame.CreateAnimationGroup then return end
    if ns.GetSetting and ns.GetSetting("reduceMotion") then return end

    if not frame._gohamPulseAG then
        local ag = frame:CreateAnimationGroup()
        local up = ag:CreateAnimation("Scale")
        up:SetOrder(1)
        up:SetDuration(0.09)
        up:SetSmoothing("OUT")
        local down = ag:CreateAnimation("Scale")
        down:SetOrder(2)
        down:SetDuration(0.16)
        down:SetSmoothing("IN")
        frame._gohamPulseAG = ag
        frame._gohamPulseUp = up
        frame._gohamPulseDown = down
    end

    local p = peakScale or 1.25
    local d = duration or 0.25
    frame._gohamPulseUp:SetDuration(d * 0.35)
    frame._gohamPulseUp:SetScale(p, p)
    frame._gohamPulseDown:SetDuration(d * 0.65)
    frame._gohamPulseDown:SetScale(1 / p, 1 / p)
    frame._gohamPulseAG:Stop()
    frame._gohamPulseAG:Play()
end
