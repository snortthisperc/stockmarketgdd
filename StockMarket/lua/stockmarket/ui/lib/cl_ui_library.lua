-- ========================================
-- UI Component Library (OLD base + safe fixes)
-- ========================================

StockMarket.UI.Lib = {}
StockMarket.UI = StockMarket.UI or {}
StockMarket.UI.Icons = StockMarket.UI.Icons or {}
StockMarket.UI.Icons.UpTrend   = StockMarket.UI.Icons.UpTrend   or Material("stockmarket/icons/up_trend.png", "smooth")
StockMarket.UI.Icons.DownTrend = StockMarket.UI.Icons.DownTrend or Material("stockmarket/icons/down_trend.png", "smooth")

StockMarket.UI.Materials = StockMarket.UI.Materials or {}
function StockMarket.UI.GetMat(path)
    if not StockMarket.UI.Materials[path] then
        StockMarket.UI.Materials[path] = Material(path, "smooth")
    end
    return StockMarket.UI.Materials[path]
end

-- Button
function StockMarket.UI.Lib:Button(parent, text, onClick)
    local btn = vgui.Create("DButton", parent)
    btn:SetText("")
    btn.text = text
    btn.hovered = false
    
    btn.Paint = function(self, w, h)
        local col = self.hovered and StockMarket.UI.Colors.PrimaryHover or StockMarket.UI.Colors.Primary
        draw.RoundedBox(6, 0, 0, w, h, col)
        draw.SimpleText(self.text, "StockMarket_ButtonFont", w/2, h/2, 
            StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    
    btn.OnCursorEntered = function(self)
        self.hovered = true
    end
    
    btn.OnCursorExited = function(self)
        self.hovered = false
    end
    
    if onClick then
        btn.DoClick = onClick
    end
    
    return btn
end

-- Input field
function StockMarket.UI.Lib:TextEntry(parent, placeholder)
    local entry = vgui.Create("DTextEntry", parent)
    entry:SetPlaceholderText(placeholder or "")
    entry:SetFont("StockMarket_TextFont")
    entry:SetTextColor(StockMarket.UI.Colors.TextPrimary)
    entry:SetCursorColor(StockMarket.UI.Colors.Primary)
    
    entry.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, StockMarket.UI.Colors.BackgroundDark)
        draw.RoundedBox(6, 1, 1, w-2, h-2, StockMarket.UI.Colors.BackgroundLight)
        self:DrawTextEntryText(self:GetTextColor(), self:GetHighlightColor(), self:GetCursorColor())
    end
    
    return entry
end

-- Panel with rounded corners
function StockMarket.UI.Lib:Panel(parent, color)
    local panel = vgui.Create("DPanel", parent)
    panel.bgColor = color or StockMarket.UI.Colors.BackgroundLight
    
    panel.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, self.bgColor)
    end
    
    return panel
end

-- Scroll panel
function StockMarket.UI.Lib:ScrollPanel(parent)
    local scroll = vgui.Create("DScrollPanel", parent)
    
    local sbar = scroll:GetVBar()
    sbar:SetWide(8)
    sbar.Paint = function(self, w, h)
        draw.RoundedBox(4, 0, 0, w, h, StockMarket.UI.Colors.BackgroundDark)
    end
    
    sbar.btnGrip.Paint = function(self, w, h)
        draw.RoundedBox(4, 0, 0, w, h, StockMarket.UI.Colors.Primary)
    end
    
    sbar.btnUp.Paint = function() end
    sbar.btnDown.Paint = function() end
    
    return scroll
end

-- Stock price label with color coding
function StockMarket.UI.Lib:PriceLabel(parent, ticker)
    local label = vgui.Create("DPanel", parent)
    label.ticker = ticker
    label.price = 0
    label.change = 0
    label.changePercent = 0

    label.Paint = function(self, w, h)
        local priceData = StockMarket.StockData:GetPrice(self.ticker)
        if priceData then
            self.price = priceData.price
            self.change = priceData.change
            self.changePercent = priceData.changePercent
        end

        -- Price (top)
        draw.SimpleText(
            StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(self.price, 2)),
            "StockMarket_PriceFont", 0, 0,
            StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP
        )

        -- Change line: icon + text
        local up = (self.change or 0) >= 0
        local col = up and StockMarket.UI.Colors.Positive or StockMarket.UI.Colors.Negative
        local icon = up and StockMarket.UI.Icons.UpTrend or StockMarket.UI.Icons.DownTrend

        -- Draw arrow icon 14x14
        local iy = 28
        surface.SetMaterial(icon)
        surface.SetDrawColor(col.r, col.g, col.b, 255)
        surface.DrawTexturedRect(0, iy + 1, 14, 14)

        -- Change text next to icon
        local ctext = string.format("%s%.2f (%.2f%%)", up and "+" or "", math.abs(self.change or 0), math.abs(self.changePercent or 0))
        draw.SimpleText(ctext, "StockMarket_SmallFont", 18, iy, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    return label
end

-- Info card
function StockMarket.UI.Lib:InfoCard(parent, title, value, icon)
    local card = self:Panel(parent)
    
    card.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
        
        draw.SimpleText(title, "StockMarket_SmallFont", 12, 12, 
            StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        
        draw.SimpleText(value, "StockMarket_TitleFont", 12, 35, 
            StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end
    
    return card
end

-- Tab button (enhanced to allow icon path or IMaterial)
function StockMarket.UI.Lib:TabButton(parent, text, iconPath)
    local btn = vgui.Create("DButton", parent)
    btn:SetText("")
    btn.text = text

    -- Accept string path or IMaterial; fallback to nil
    if isstring(iconPath) and iconPath ~= "" then
        btn.iconMat = StockMarket.UI.GetMat(iconPath)
    elseif iconPath and type(iconPath) == "IMaterial" then
        btn.iconMat = iconPath
    else
        btn.iconMat = nil
    end

    btn.active = false
    btn.hovered = false

    btn.Paint = function(self, w, h)
        local bgColor = self.active and StockMarket.UI.Colors.Primary or 
                        (self.hovered and StockMarket.UI.Colors.BackgroundLight or Color(0,0,0,0))
        draw.RoundedBox(6, 0, 0, w, h, bgColor)

        local textCol = self.active and StockMarket.UI.Colors.TextPrimary or StockMarket.UI.Colors.TextSecondary
        if self.iconMat then
            surface.SetMaterial(self.iconMat)
            surface.SetDrawColor(255,255,255,255)
            local s = 18
            surface.DrawTexturedRect(12, h/2 - s/2, s, s)
            draw.SimpleText(self.text, "StockMarket_TabFont", 12 + s + 8, h/2, textCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        else
            draw.SimpleText(self.text, "StockMarket_TabFont", w/2, h/2, textCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    return btn
end

-- Chart wrapper (safe: fallback if chart lib not ready)
function StockMarket.UI.Lib:Chart(parent)
    if not StockMarket.UI.Chart or not StockMarket.UI.Chart.Create then
        ErrorNoHalt("[StockMarket] Chart library not loaded before Lib:Chart call.\n")
        local fallback = vgui.Create("DPanel", parent)
        fallback.Paint = function(self, w, h)
            draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
            draw.SimpleText("Chart not loaded (load order)", "StockMarket_TextFont", w/2, h/2, StockMarket.UI.Colors.Danger, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
        function fallback:LoadHistory() end
        function fallback:SetData() end
        return fallback
    end
    return StockMarket.UI.Chart:Create(parent)
end

function StockMarket.UI.Lib:ComboBox(parent, defaultOrChoices)
    local combo = vgui.Create("DComboBox", parent)
    combo:SetTall(32)
    combo:SetFont("StockMarket_TextFont")
    combo:SetSortItems(false)

    -- Palette paint
    combo.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, StockMarket.UI.Colors.BackgroundDark)
        draw.RoundedBox(6, 1, 1, w - 2, h - 2, StockMarket.UI.Colors.BackgroundLight)
        -- Draw current text in our color
        local val = self:GetValue() or ""
        draw.SimpleText(val, "StockMarket_TextFont", 10, (h - 16) / 2, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    -- Helper: safe SetValue (always string)
    local function safeSetValue(v)
        if istable(v) then
            v = v.label or v.name or v.text or ""
        end
        combo:SetValue(tostring(v or ""))
    end

    -- Populate if we were passed a list of choices
    if istable(defaultOrChoices) then
        local choices = defaultOrChoices
        for _, ch in ipairs(choices) do
            combo:AddChoice(tostring(ch))
        end
        -- auto select first choice if provided
        if #choices > 0 then
            safeSetValue(choices[1])
        else
            safeSetValue("Select...")
        end
    else
        -- Simple default string case
        safeSetValue(defaultOrChoices or "Select...")
    end

    -- Back-compat helpers
    function combo:GetSelected()
        return self:GetValue()
    end

    return combo
end

-- Create fonts
surface.CreateFont("StockMarket_TitleFont", {
    font = "Roboto",
    size = 28,
    weight = 700
})

surface.CreateFont("StockMarket_SubtitleFont", {
    font = "Roboto",
    size = 20,
    weight = 600
})

surface.CreateFont("StockMarket_ButtonFont", {
    font = "Roboto",
    size = 16,
    weight = 600
})

surface.CreateFont("StockMarket_TextFont", {
    font = "Roboto",
    size = 16,
    weight = 400
})

surface.CreateFont("StockMarket_SmallFont", {
    font = "Roboto",
    size = 14,
    weight = 400
})

surface.CreateFont("StockMarket_TabFont", {
    font = "Roboto",
    size = 15,
    weight = 500
})

surface.CreateFont("StockMarket_PriceFont", {
    font = "Roboto",
    size = 24,
    weight = 700
})

surface.CreateFont("StockMarket_TickerFont", {
    font = "Roboto Mono",
    size = 18,
    weight = 700
})
