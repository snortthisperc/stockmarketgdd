-- ========================================
-- Admin Panel - Stocks/Category Manager (Auto-size sections + Stat Pills)
-- ========================================

if not CLIENT then return end

StockMarket.UI = StockMarket.UI or {}
StockMarket.UI.Admin = StockMarket.UI.Admin or {}
StockMarket.UI.AdminMonitor = StockMarket.UI.AdminMonitor or nil

local ICON_SIZE = 18
local ICONS = {
    edit   = Material("stockmarket/icons/edit.png", "smooth"),   -- reuse any, or add a dedicated edit icon
    delete = Material("stockmarket/icons/delete.png", "smooth"),        -- reuse any, or add a dedicated trash icon
    add    = Material("stockmarket/icons/create.png", "smooth"),  -- reuse any, or add a dedicated plus icon
    preview= Material("stockmarket/icons/preview.png", "smooth")
}

-- Constants and quick colors
local ROW_H = 60          -- was 56
local CAT_H = 68          -- was 64
local PAD_X = 14          -- was 12
local PAD_Y = 10
local ACTION_RAIL_W = 120 -- fits three 32px icon buttons + gaps

local function WriteSaveEventPayload(payload)
    net.WriteString(payload.ticker or "")
    net.WriteString(payload.handle or "")
    net.WriteString(payload.type or "")
    net.WriteDouble(tonumber(payload.weight or 1.0) or 1.0)
    net.WriteDouble(tonumber(payload.magnitude or 0) or 0)
    net.WriteInt(tonumber(payload.duration or 60) or 60, 32)
    net.WriteInt(tonumber(payload.preAlertSeconds or 0) or 0, 32)
    net.WriteString(payload.message or "")
end

local function SmallButton(parent, label, C, onClick, w)
    local b = vgui.Create("DButton", parent)
    b:SetText("")
    b:SetTall(32)
    b:SetWide(w or 90)
    local hover = false
    b.Paint = function(self, w2, h2)
        draw.RoundedBox(6, 0, 0, w2, h2, hover and C.PrimaryHover or C.Primary)
        draw.SimpleText(label, "StockMarket_ButtonFont", w2/2, h2/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    b.OnCursorEntered = function() hover = true end
    b.OnCursorExited  = function() hover = false end
    b.DoClick = function() if onClick then onClick() end end
    return b
end

local function AdminPredictiveMonitor(C)
    if IsValid(StockMarket.UI.AdminMonitor) then
        local fr = StockMarket.UI.AdminMonitor
        fr:MakePopup(); fr:MoveToFront()
        return fr
    end

    local fr = vgui.Create("DFrame")
    fr:SetSize(math.min(ScrW() * 0.75, 1120), math.min(ScrH() * 0.8, 720))
    fr:Center()
    fr:SetTitle("Admin Predictive Monitor")
    fr:MakePopup()
    fr:SetSizable(true)
    StockMarket.UI.AdminMonitor = fr

    -- Toolbar
    local bar = vgui.Create("DPanel", fr)
    bar:Dock(TOP)
    bar:SetTall(48)
    bar:DockMargin(8, 8, 8, 6)
    bar.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        draw.SimpleText("Monitor multiple tickers. Simulate time to validate configs.", "StockMarket_SmallFont", 12, h/2, C.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local ctrl = vgui.Create("Panel", bar)
    ctrl:Dock(RIGHT)
    ctrl:SetWide(600)

    local horizon = vgui.Create("DComboBox", ctrl)
    horizon:Dock(RIGHT); horizon:SetWide(110)
    horizon:AddChoice("30m", 30, true)
    horizon:AddChoice("1h", 60)
    horizon:AddChoice("4h", 240)
    horizon:AddChoice("24h", 1440)

    local step = vgui.Create("DComboBox", ctrl)
    step:Dock(RIGHT); step:SetWide(110); step:DockMargin(6, 0, 0, 0)
    step:AddChoice("1m", 60)
    step:AddChoice("2m", 120, true)
    step:AddChoice("5m", 300)

    local function getHorizonMins()
        local id = horizon:GetSelectedID() or 1
        return tonumber(horizon:GetOptionData(id)) or 30
    end
    local function getStepSecs()
        local id = step:GetSelectedID() or 2
        return tonumber(step:GetOptionData(id)) or 120
    end

    -- Skip and reset controls
    local function addSkip(label, mins)
        local b = vgui.Create("DButton", ctrl)
        b:Dock(RIGHT); b:SetWide(66); b:DockMargin(6, 6, 0, 6); b:SetText(label)
        b.Paint = function(self,w,h)
            draw.RoundedBox(6, 0, 0, w, h, C.Primary)
            draw.SimpleText(label, "StockMarket_ButtonFont", w/2, h/2, color_white, 1, 1)
        end
        b.DoClick = function()
            if not fr.cards then return end
            for _, card in pairs(fr.cards) do
                if IsValid(card) and card._skip then card:_skip(mins) end
            end
        end
        return b
    end
    addSkip("+5m", 5)
    addSkip("+30m", 30)
    addSkip("+2h", 120)
    addSkip("+1d", 1440)

    local btnReset = vgui.Create("DButton", ctrl)
    btnReset:Dock(RIGHT); btnReset:SetWide(84); btnReset:DockMargin(8, 6, 8, 6); btnReset:SetText("Reset")
    btnReset.Paint = function(self,w,h)
        draw.RoundedBox(6, 0, 0, w, h, C.BackgroundDark or Color(20,22,28))
        draw.SimpleText("Reset", "StockMarket_ButtonFont", w/2, h/2, C.TextPrimary, 1, 1)
    end
    btnReset.DoClick = function()
        if not fr.cards then return end
        for _, card in pairs(fr.cards) do
            if IsValid(card) and card._refresh then card:_refresh(true) end
        end
    end

    -- Grid
    local scroll = vgui.Create("DScrollPanel", fr)
    scroll:Dock(FILL)
    scroll:DockMargin(8, 0, 8, 8)

    local grid = vgui.Create("DIconLayout", scroll)
    grid:Dock(FILL)
    grid:SetSpaceX(8)
    grid:SetSpaceY(8)
    grid:DockMargin(0, 0, 2, 2)

    fr.cards = fr.cards or {}

    -- Responsive columns
    local function computeColumns(w)
        local columns = 3
        if w < 980 then columns = 2 end
        if w < 670 then columns = 1 end
        return columns
    end
    local function applyCardWidths()
        local w = fr:GetWide() - 32 -- margins/padding rough
        local columns = computeColumns(w)
        local cw = math.max(280, math.floor((w - (grid:GetSpaceX() * (columns - 1))) / columns))
        for _, card in pairs(fr.cards) do
            if IsValid(card) then card:SetWide(cw) end
        end
    end
    fr.OnSizeChanged = function() timer.Simple(0, applyCardWidths) end

    function fr:AddTickerCard(t)
        local key = t.stockPrefix or t.stockName or "UNKNOWN"
        if IsValid(self.cards[key]) then
            self.cards[key]._params = t
            self.cards[key]:_refresh()
            return self.cards[key]
        end

        local card = vgui.Create("DPanel")
        card:SetSize(340, 280) -- temporary; will be resized by applyCardWidths
        grid:Add(card)
        self.cards[key] = card

        card._params = t
        card._offsetMins = 0

        -- Header
        card.Paint = function(self, w, h)
            draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
            draw.SimpleText((t.stockName or "Stock") .. " (" .. (t.stockPrefix or "TICK") .. ")", "StockMarket_TextFont", 12, 10, C.TextPrimary)
        end

        -- Close (remove) button
        local close = vgui.Create("DButton", card)
        close:SetText("")
        close:SetSize(24, 24)
        close.Paint = function(self,w,h)
            draw.RoundedBox(6,0,0,w,h, C.BackgroundDark or Color(20,22,28))
            draw.SimpleText("×", "StockMarket_SubtitleFont", w/2, h/2, C.TextPrimary, 1, 1)
        end
        close.DoClick = function()
            grid:RemoveItem(card)
            fr.cards[key] = nil
            card:Remove()
        end

        -- Collapse toggle
        local collapse = vgui.Create("DButton", card)
        collapse:SetText("")
        collapse:SetSize(24, 24)
        local collapsed = false
        collapse.Paint = function(self,w,h)
            draw.RoundedBox(6,0,0,w,h, C.BackgroundDark or Color(20,22,28))
            draw.SimpleText(collapsed and "+" or "–", "StockMarket_SubtitleFont", w/2, h/2, C.TextPrimary, 1, 1)
        end
        collapse.DoClick = function()
            collapsed = not collapsed
            if IsValid(chartHolder) then chartHolder:SetVisible(not collapsed) end
            if IsValid(footer) then footer:SetVisible(not collapsed) end
            card:SetTall(collapsed and 56 or 280)
            card:InvalidateLayout(true)
        end

        card.PerformLayout = function(self, w, h)
            if IsValid(close) then close:SetPos(w - 30, 6) end
            if IsValid(collapse) then collapse:SetPos(w - 60, 6) end
        end

        -- Chart holder
        local chartHolder = vgui.Create("DPanel", card)
        chartHolder:SetPos(12, 40)
        chartHolder:SetSize(card:GetWide() - 24, 160)
        chartHolder.Paint = nil
        chartHolder.PerformLayout = function(self, w, h)
            if IsValid(self.chart) then self.chart:SetSize(w, h) end
        end

        local chart = StockMarket.UI.Lib:Chart(chartHolder)
        chart:Dock(FILL)
        chartHolder.chart = chart

        -- Footer with stats
        local footer = vgui.Create("DPanel", card)
        footer:Dock(BOTTOM)
        footer:SetTall(64)
        footer:DockMargin(12, 6, 12, 10)
        footer.Paint = function(self,w,h)
            draw.RoundedBox(6, 0, 0, w, h, C.Background)
            local p = card._params
            local s = StockMarket.UI.Admin.ComputeQuickStats and StockMarket.UI.Admin.ComputeQuickStats(
                tonumber(p.newStockValue or 1) or 1,
                tonumber(p.drift or 0) or 0,
                tonumber(p.volatility or 1) or 1,
                getHorizonMins()
            ) or { driftPer=0, sigma=1, riskScore=0 }

            draw.SimpleText(string.format("Drift: %.3f   Vol: %.2f   Horizon: %dm", tonumber(p.drift or 0) or 0, tonumber(p.volatility or 1) or 1, getHorizonMins()),
                "StockMarket_SmallFont", 10, 10, C.TextSecondary)

            -- Risk badge
            local rtxt = s.riskScore >= 25 and "HIGH" or (s.riskScore >= 15 and "MED" or "LOW")
            local rcol = s.riskScore >= 25 and StockMarket.UI.Colors.Danger or (s.riskScore >= 15 and StockMarket.UI.Colors.Warning or StockMarket.UI.Colors.Success)
            surface.SetFont("StockMarket_SmallFont")
            local tw, th = surface.GetTextSize(rtxt)
            local pw, ph = tw + 12, th + 6
            local x = w - pw - 10
            draw.RoundedBox(6, x, 8, pw, ph, rcol)
            draw.SimpleText(rtxt, "StockMarket_SmallFont", x + pw/2, 8 + ph/2, color_white, 1, 1)
        end

        function card:_refresh(resetOffset)
            if resetOffset then self._offsetMins = 0 end
            local p = self._params
            local cfg = {
                startPrice  = tonumber(p.newStockValue or 1) or 1,
                drift       = tonumber(p.drift or 0) or 0,
                sigma       = tonumber(p.volatility or 1) or 1,
                minTick     = tonumber(p.minTick or nil),
                maxTick     = tonumber(p.maxTick or nil),
                horizonMins = getHorizonMins() + (self._offsetMins or 0),
                stepSecs    = getStepSecs()
            }
            local series = StockMarket.UI.Admin.BuildPredictionSeries and StockMarket.UI.Admin.BuildPredictionSeries(cfg) or {}
            if chart.SetData then chart:SetData(series) end
            footer:InvalidateLayout(true)
            chartHolder:InvalidateLayout(true)
        end

        function card:_skip(mins)
            self._offsetMins = (self._offsetMins or 0) + mins
            self:_refresh()
        end

        card:_refresh(true)
        applyCardWidths()
        return card
    end

    -- Refresh all when controls change
    horizon.OnSelect = function()
        if not fr.cards then return end
        for _, card in pairs(fr.cards) do if IsValid(card) then card:_refresh() end end
    end
    step.OnSelect = function()
        if not fr.cards then return end
        for _, card in pairs(fr.cards) do if IsValid(card) then card:_refresh() end end
    end

    -- First resize pass
    timer.Simple(0, applyCardWidths)

    return fr
end

local function IconButton(parent, iconMat, tip, onClick)
    local btn = vgui.Create("DButton", parent)
    btn:SetText("")
    btn:SetSize(32, 32)
    btn.hovered = false
    btn.icon = iconMat

    btn.Paint = function(self, w, h)
        -- tiny hover shade
        local alpha = self.hovered and 28 or 0
        draw.RoundedBox(6, 0, 0, w, h, Color(255,255,255, alpha))
        if self.icon then
            surface.SetMaterial(self.icon)
            surface.SetDrawColor(255,255,255, self.hovered and 255 or 220)
            local s = ICON_SIZE
            surface.DrawTexturedRect(math.floor((w - s)/2), math.floor((h - s)/2), s, s)
        end
    end
    btn.OnCursorEntered = function(self) self.hovered = true end
    btn.OnCursorExited  = function(self) self.hovered = false end
    btn.DoClick = function() if onClick then onClick(self) end end

    if tip and StockMarket.UI.Lib and StockMarket.UI.Lib.AddTooltip then
        StockMarket.UI.Lib:AddTooltip(btn, tip)
    end

    return btn
end

local function asColor(c, fallback)
    if istable(c) and c.r and c.g and c.b then return c end
    return fallback or Color(255, 255, 255)
end

local function ShowPreviewPopover(anchor, sectorKey, t, C)
    if not IsValid(anchor) then return end

    -- close existing
    if IsValid(StockMarket.UI._RowPreview) then
        StockMarket.UI._RowPreview:Remove()
    end

    local p = vgui.Create("DPanel")
    p:SetSize(320, 220)
    p:MakePopup()
    p:SetMouseInputEnabled(false)
    p:SetKeyboardInputEnabled(false)
    p:ParentToHUD()
    StockMarket.UI._RowPreview = p

    local mx, my = gui.MousePos()
    local scrW, scrH = ScrW(), ScrH()
    local w, h = 320, 220
    local px = math.min(mx + 16, scrW - w - 8)
    local py = math.min(my + 16, scrH - h - 8)
    p:SetPos(px, py)

    p.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        draw.SimpleText((t.stockName or "Stock") .. " (" .. (t.stockPrefix or "TICK") .. ")", "StockMarket_SmallFont", 10, 8, C.TextPrimary)
    end

    -- chart container
    local chartHolder = vgui.Create("DPanel", p)
    chartHolder:SetPos(10, 28)
    chartHolder:SetSize(300, 120)
    chartHolder.Paint = nil

    local chart = StockMarket.UI.Lib:Chart(chartHolder)
    chart:SetPos(0, 0)
    chart:SetSize(300, 120)

    -- Predictor
    local startPrice = tonumber(t.newStockValue or 1) or 1
    local mu = tonumber(t.drift or 0) or 0
    local sigma = tonumber(t.volatility or 1) or 1
    local minTickV = tonumber(t.minTick or nil)
    local maxTickV = tonumber(t.maxTick or nil)

    local function buildSeries()
        local p0 = math.max(0.01, startPrice)
        local N, dt = 30, 120 -- 30 points, 2-min steps (~1 hour)
        local now = os.time()
        local price = p0
        local out = {}
        table.insert(out, {timestamp = now - N*dt, open=price, high=price, low=price, close=price, volume=0})
        for i=1,N do
            local rand = (math.Rand(-1,1)+math.Rand(-1,1)+math.Rand(-1,1))/3
            local move
            if minTickV and maxTickV then
                move = math.Clamp(rand * sigma * (maxTickV - minTickV), minTickV, maxTickV) + (mu * (maxTickV - minTickV))
            else
                move = price * (mu + (sigma * 0.01) * rand)
            end
            local nextP = math.max(0.01, price + move)
            local ts = now - (N - i) * dt
            local hi = math.max(price, nextP)
            local lo = math.min(price, nextP)
            table.insert(out, {timestamp=ts, open=price, high=hi, low=lo, close=nextP, volume=0})
            price = nextP
        end
        return out
    end

    local series = buildSeries()
    if chart.SetData then chart:SetData(series) end

    -- quick stats area
    local stats = vgui.Create("DPanel", p)
    stats:SetPos(10, 152)
    stats:SetSize(300, 58)
    stats.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, C.Background)

        -- Estimate: implied range ~ sigma percentage band for 1h (very rough)
        local baseBlue = StockMarket.UI.Colors.Info or Color(59,130,246)
        local driftPer = mu * 100
        local sigmaPer = sigma * 1.0 -- interpret as percentage-ish scaling
        local riskScore = math.abs(driftPer) + sigmaPer * 10

        -- Texts
        local line1 = string.format("Drift: %.3f   Vol: %.2f", mu, sigma)
        local line2 = string.format("OP Check: risk %.0f", riskScore)

        draw.SimpleText(line1, "StockMarket_SmallFont", 8, 6, C.TextSecondary)
        -- Badge for risk
        local badgeCol = riskScore >= 25 and StockMarket.UI.Colors.Danger or
                         (riskScore >= 15 and StockMarket.UI.Colors.Warning or StockMarket.UI.Colors.Success)
        local txt = riskScore >= 25 and "HIGH" or (riskScore >= 15 and "MED" or "LOW")
        -- pill
        surface.SetFont("StockMarket_SmallFont")
        local tw, th = surface.GetTextSize(txt)
        local pw, ph = tw + 10, th + 6
        draw.RoundedBox(6, w - pw - 8, 4, pw, ph, badgeCol)
        draw.SimpleText(txt, "StockMarket_SmallFont", w - pw/2 - 8, 4 + ph/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        draw.SimpleText(line2, "StockMarket_SmallFont", 8, 28, C.TextSecondary)
    end

    -- close on cursor out or click
    anchor.OnCursorExited = function()
        if IsValid(p) then p:Remove() end
    end
    p.OnMousePressed = function() if IsValid(p) then p:Remove() end end
end

local function DrawPill(x, y, text, bg, fg, padX, padY, font)
    text = text or ""
    padX = padX or 10
    padY = padY or 6
    font = font or "StockMarket_SmallFont"

    surface.SetFont(font)
    local tw, th = surface.GetTextSize(text)
    local w, h = tw + padX, th + padY

    -- Coerce colors (fixes nil color crash)
    local bgCol = asColor(bg, Color(45, 78, 120))
    local fgCol = asColor(fg, color_white)

    draw.RoundedBox(6, x, y, w, h, bgCol)
    draw.SimpleText(text, font, x + w/2, y + h/2, fgCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    return w, h
end

-- Category header with title and stat pills + fixed action rail
local function CategoryHeader(parent, sectorKey, sectorData, C, onAddTicker, onEditCategory, onDeleteCategory)
    local pnl = vgui.Create("DPanel", parent)
    pnl:Dock(TOP)
    pnl:SetTall(CAT_H)
    pnl:DockMargin(0, 0, 0, 8)
    pnl.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
    end

    -- Left info + pills
    local left = vgui.Create("DPanel", pnl)
    left:Dock(FILL)
    left:DockMargin(PAD_X, PAD_Y, 4, PAD_Y)
    left.Paint = function(self, w, h)
        local name = (sectorData.sectorName or sectorKey) .. "  (" .. sectorKey .. ")"
        draw.SimpleText(name, "StockMarket_SubtitleFont", 0, 0, C.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        local px = 0
        local py = 34  -- slightly lower baseline so pills don’t crowd title

        -- Volatility pill (blue)
        local vol = tonumber(sectorData.sectorVolatility or 1) or 1
        local volText = string.format("Vol x%.2f", vol)
        local volW = select(1, DrawPill(px, py, volText, Color(45, 78, 120), color_white, 12, 6, "StockMarket_SmallFont"))
        px = px + volW + 8

        -- Enabled pill
        local isEnabled = sectorData.enabled ~= false
        local stText = isEnabled and "Enabled" or "Disabled"
        local stBg = isEnabled and Color(34, 197, 94) or Color(239, 68, 68)
        local stW = select(1, DrawPill(px, py, stText, stBg, color_white, 12, 6, "StockMarket_SmallFont"))
        px = px + stW + 8

        -- OP risk pill from sector vol
        local risk = vol * 10
        local opText = risk >= 20 and "DP HIGH" or (risk >= 12 and "DP MED" or "DP LOW")
        local opCol = risk >= 20 and StockMarket.UI.Colors.Danger
                  or (risk >= 12 and StockMarket.UI.Colors.Warning or StockMarket.UI.Colors.Success)
        DrawPill(px, py, opText, opCol, color_white, 12, 6, "StockMarket_SmallFont")
    end

    -- Right action rail
    local rail = vgui.Create("Panel", pnl)
    rail:Dock(RIGHT)
    rail:SetWide(ACTION_RAIL_W)
    rail:DockMargin(4, PAD_Y, PAD_X, PAD_Y)

    local btnAdd  = IconButton(rail, ICONS.add,   "Add Stock", function() onAddTicker(sectorKey) end)
    local btnEdit = IconButton(rail, ICONS.edit,  "Edit Category", function() onEditCategory(sectorKey, sectorData) end)
    local btnDel  = IconButton(rail, ICONS.delete,"Delete Category", function()
        Derma_Query("Delete category ".. (sectorData.sectorName or sectorKey) .." ?", "Confirm",
            "Delete", function()
                net.Start("StockMarket_Admin_DeleteCategory")
                net.WriteString(sectorKey)
                net.SendToServer()
                timer.Simple(0.15, function()
                    net.Start("StockMarket_Admin_GetState"); net.SendToServer()
                end)
            end, "Cancel"
        )
    end)

    btnDel:Dock(RIGHT);  btnDel:DockMargin(6,0,0,0)
    btnEdit:Dock(RIGHT); btnEdit:DockMargin(6,0,0,0)
    btnAdd:Dock(RIGHT)

    return pnl
end

-- One stock row (left info, right action rail)
local DRAG_NAME = "SM_Admin_StockRow"
local function StockRow(parent, sectorKey, t, C, onEdit, onDelete)
    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:SetTall(ROW_H)
    row:DockMargin(0, 0, 0, 6)
    row:SetCursor("sizeall")
    row.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
    end

    local left = vgui.Create("DPanel", row)
    left:Dock(FILL)
    left:DockMargin(PAD_X, PAD_Y, 4, PAD_Y)
    left.Paint = function(self, w, h)
        local nameText = (t.stockName or "Stock") .. " (" .. (t.stockPrefix or "TICK") .. ")"
        draw.SimpleText(nameText, "StockMarket_TextFont", 0, 0, C.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        local priceText = string.format("Price: %s%s", StockMarket.Config.CurrencySymbol, tostring(t.newStockValue or 0))
        local drift = tonumber(t.drift or 0) or 0
        local vol = tonumber(t.volatility or 1) or 1

        local driftCol = drift > 0 and StockMarket.UI.Colors.Success
                      or (drift < 0 and StockMarket.UI.Colors.Danger or StockMarket.UI.Colors.TextSecondary)

        local y = 24  -- was 22
        local x = 0

        surface.SetFont("StockMarket_SmallFont")
        draw.SimpleText(priceText, "StockMarket_SmallFont", x, y, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        local priceW = surface.GetTextSize(priceText)
        x = x + priceW + 12

        local driftText = string.format("• Drift %.3f", drift)
        draw.SimpleText(driftText, "StockMarket_SmallFont", x, y, driftCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        local driftW = surface.GetTextSize(driftText)
        x = x + driftW + 12

        local baseBlue = StockMarket.UI.Colors.Info or Color(59,130,246)
        local alpha = math.Clamp(80 + (vol - 1) * 70, 60, 180)
        local volBg = Color(baseBlue.r, baseBlue.g, baseBlue.b, alpha)
        local volText = string.format("Vol %.2f", vol)

        surface.SetFont("StockMarket_SmallFont")
        local tw, th = surface.GetTextSize(volText)
        local padx, pady = 12, 4  -- slightly slimmer pill
        local pw, ph = tw + padx, th + pady
        draw.RoundedBox(6, x, y - 1, pw, ph, volBg)
        draw.SimpleText(volText, "StockMarket_SmallFont", x + pw/2, y - 1 + ph/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    local rail = vgui.Create("Panel", row)
    rail:Dock(RIGHT)
    rail:SetWide(ACTION_RAIL_W)
    rail:DockMargin(4, PAD_Y, PAD_X, PAD_Y)

    local btnDel   = IconButton(rail, ICONS.delete, "Delete", function() onDelete(sectorKey, t) end)
    local btnEdit  = IconButton(rail, ICONS.edit,   "Edit",   function() onEdit(sectorKey, t) end)
    local btnPrev  = IconButton(rail, ICONS.preview,"Open Monitor", function()
        local mon = AdminPredictiveMonitor(C)  -- center, top-most
        -- Add or update this ticker card
        mon:AddTickerCard(t)
    end)

    btnDel:Dock(RIGHT);  btnDel:DockMargin(8,0,0,0)
    btnEdit:Dock(RIGHT); btnEdit:DockMargin(8,0,0,0)
    btnPrev:Dock(RIGHT)

    return row
end

-- Self-sizing list that grows to fit its children
local function SelfSizingList(parent)
    local list = vgui.Create("DPanel", parent)
    list:Dock(TOP)
    list:DockMargin(0, 0, 0, 12)
    list:SetTall(0)
    list.Paint = nil

    function list:PerformLayout(w, h)
        local total = 0
        for _, child in ipairs(self:GetChildren()) do
            if IsValid(child) then
                total = total + child:GetTall()
                local l,t,r,b = child:GetDockMargin()
                total = total + t + b
            end
        end
        -- Add a tiny buffer so rounded corners don't clip
        self:SetTall(total + 2)
    end

    -- Recompute when children added/removed
    function list:OnChildAdded() self:InvalidateLayout(true) end
    function list:OnChildRemoved() self:InvalidateLayout(true) end

    return list
end

-- Simple labeled input
local function InputRow(form, label, default)
    local row = vgui.Create("DPanel", form)
    row:Dock(TOP)
    row:SetTall(42)
    row:DockMargin(0, 4, 0, 6)
    row.Paint = nil

    local lbl = vgui.Create("DLabel", row)
    lbl:Dock(LEFT)
    lbl:SetWide(170)
    lbl:SetText(label)
    lbl:SetFont("StockMarket_TextFont")
    lbl:SetTextColor(Color(220,220,220))
    lbl:SetContentAlignment(4)

    local ent = vgui.Create("DTextEntry", row)
    ent:Dock(FILL)
    ent:SetFont("StockMarket_TextFont")
    ent:SetText(default or "")
    ent:SetTextColor(Color(255,255,255))
    ent:SetDrawBackground(true)
    ent:SetPaintBackground(true)
    ent.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(35,38,46))
        self:DrawTextEntryText(Color(255,255,255), Color(220,50,50), Color(255,255,255))
    end

    return ent
end

-- Dialogs (unchanged except consistent margins)
function StockMarket.UI.Admin._OpenCategoryDialog(mode, sectorKey, sectorData, C)
    local fr = vgui.Create("DFrame")
    fr:SetSize(520, 420); fr:Center(); fr:SetTitle(""); fr:MakePopup()
    fr.Paint = function(self,w,h) draw.RoundedBox(8,0,0,w,h, Color(28,31,38)) end

    local form = vgui.Create("DPanel", fr)
    form:Dock(FILL); form:DockMargin(10,10,10,50); form.Paint = nil

    local name = InputRow(form, "Sector Name", sectorData and sectorData.sectorName or "")
    local vol  = InputRow(form, "Sector Volatility (0.1-3.0)", (sectorData and tostring(sectorData.sectorVolatility or 1) or "1.0"))

    local enabled = vgui.Create("DCheckBoxLabel", form)
    enabled:Dock(TOP); enabled:DockMargin(170,6,0,0); enabled:SetText("Enabled")
    enabled:SetChecked(sectorData and sectorData.enabled ~= false or true)
    enabled:SetTextColor(Color(220,220,220)); enabled:SetFont("StockMarket_TextFont")

    local save = SmallButton(fr, "Save", {Primary=Color(220,38,38),PrimaryHover=Color(248,113,113)}, function()
        local payload = {
            sectorKey = sectorKey or "",
            sectorName = name:GetValue(),
            sectorVolatility = tonumber(vol:GetValue()) or 1.0,
            enabled = enabled:GetChecked()
        }
            net.Start("StockMarket_Admin_SaveCategory")
            net.WriteString(payload.sectorKey or "")
            net.WriteString(payload.sectorName or "")
            net.WriteDouble(tonumber(payload.sectorVolatility or 1.0) or 1.0)
            net.WriteBool(payload.enabled ~= false)
            net.SendToServer()
        fr:Close()
        timer.Simple(0.15, function()
            net.Start("StockMarket_Admin_GetState")
            net.SendToServer()
        end)
    end)
    save:Dock(BOTTOM); save:DockMargin(10,0,10,10); save:SetTall(38)
end

function StockMarket.UI.Admin.BuildPredictionSeries(params)
    local p0 = math.max(0.01, tonumber(params.startPrice) or 1)
    local mu = tonumber(params.drift) or 0
    local sigma = tonumber(params.sigma) or 1
    local minTickV = tonumber(params.minTick)
    local maxTickV = tonumber(params.maxTick)
    local horizonMins = math.max(1, tonumber(params.horizonMins) or 60)
    local stepSecs = math.max(1, tonumber(params.stepSecs) or 60)
    local now = os.time()
    local steps = math.floor((horizonMins * 60) / stepSecs)

    local series = {}
    local price = p0
    table.insert(series, {timestamp = now - steps * stepSecs, open = price, high = price, low = price, close = price, volume = 0})

    for i = 1, steps do
        local rand = (math.Rand(-1,1) + math.Rand(-1,1) + math.Rand(-1,1)) / 3
        local move
        if minTickV and maxTickV then
            move = math.Clamp(rand * sigma * (maxTickV - minTickV), minTickV, maxTickV) + (mu * (maxTickV - minTickV))
        else
            move = price * (mu + (sigma * 0.01) * rand)
        end
        local nextP = math.max(0.01, price + move)
        local ts = now - (steps - i) * stepSecs
        local hi = math.max(price, nextP)
        local lo = math.min(price, nextP)
        table.insert(series, {timestamp = ts, open = price, high = hi, low = lo, close = nextP, volume = 0})
        price = nextP
    end

    return series
end

function StockMarket.UI.Admin.ComputeQuickStats(startPrice, mu, sigma, horizonMins)
    local driftPer = (tonumber(mu) or 0) * 100
    local sig = tonumber(sigma) or 1
    local riskScore = math.abs(driftPer) + sig * 10
    return {
        driftPer = driftPer,
        sigma = sig,
        riskScore = riskScore,
        horizonMins = horizonMins
    }
end

function StockMarket.UI.Admin._OpenTickerDialog(mode, sectorKey, t, C)
    local fr = vgui.Create("DFrame")
    fr:SetSize(940, 660) -- wider to fit chart
    fr:Center(); fr:SetTitle(""); fr:MakePopup()
    fr.Paint = function(self,w,h) draw.RoundedBox(8,0,0,w,h, Color(28,31,38)) end

    -- Split: left form, right chart
    local container = vgui.Create("DPanel", fr)
    container:Dock(FILL)
    container:DockMargin(10,10,10,50)
    container.Paint = nil

    local form = vgui.Create("DPanel", container)
    form:Dock(LEFT)
    form:SetWide(480)
    form.Paint = nil
    form:DockMargin(0,0,10,0)

    local right = vgui.Create("DPanel", container)
    right:Dock(FILL)
    right.Paint = function(self,w,h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        draw.SimpleText("Predicted Path (Preview)", "StockMarket_SmallFont", 12, 8, C.TextSecondary)
    end
    right:DockPadding(10, 26, 10, 10)

    -- Inputs
    local function InputRow(parent, label, default)
        local row = vgui.Create("DPanel", parent)
        row:Dock(TOP); row:SetTall(42); row:DockMargin(0, 4, 0, 6); row.Paint = nil

        local lbl = vgui.Create("DLabel", row)
        lbl:Dock(LEFT); lbl:SetWide(170)
        lbl:SetText(label); lbl:SetFont("StockMarket_TextFont")
        lbl:SetTextColor(Color(220,220,220)); lbl:SetContentAlignment(4)

        local ent = vgui.Create("DTextEntry", row)
        ent:Dock(FILL); ent:SetFont("StockMarket_TextFont")
        ent:SetText(default or ""); ent:SetTextColor(Color(255,255,255))
        ent:SetDrawBackground(true); ent:SetPaintBackground(true)
        ent.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, Color(35,38,46))
            self:DrawTextEntryText(Color(255,255,255), Color(220,50,50), Color(255,255,255))
        end

        return ent
    end

    local name   = InputRow(form, "Stock Name", t and t.stockName or "")
    local prefix = InputRow(form, "Ticker Prefix", t and t.stockPrefix or "")
    local float  = InputRow(form, "Shares Outstanding (float)", t and tostring(t.marketStocks or 0) or "0")
    local start  = InputRow(form, "Starting Price", t and tostring(t.newStockValue or 1) or "1")
    local drift  = InputRow(form, "Drift (e.g., 0.008)", t and tostring(t.drift or 0) or "0")
    local vol    = InputRow(form, "Volatility (e.g., 0.8)", t and tostring(t.volatility or 1) or "1")
    local minT   = InputRow(form, "Min Tick (optional)", t and tostring(t.minTick or "") or "")
    local maxT   = InputRow(form, "Max Tick (optional)", t and tostring(t.maxTick or "") or "")

    local diff   = InputRow(form, "Difficulty", t and tostring(t.stockDifficulty or 2000) or "2000")

    local enabled = vgui.Create("DCheckBoxLabel", form)
    enabled:Dock(TOP); enabled:DockMargin(170,6,0,0); enabled:SetText("Enabled")
    enabled:SetChecked(t and t.enabled ~= false or true)
    enabled:SetTextColor(Color(220,220,220)); enabled:SetFont("StockMarket_TextFont")

    -- CHART AREA
    local chartContainer = vgui.Create("DPanel", right)
    chartContainer:Dock(FILL)
    chartContainer.Paint = nil

    local chart = StockMarket.UI.Lib:Chart(chartContainer)   -- safe wrapper; returns fallback if chart lib not yet loaded
    chart:Dock(FILL)

    -- Predictive series builder

    local function refreshChart()
        if not IsValid(chart) then return end
        local series = buildPredictionSeries()

        -- The chart API in your lib fallback has SetData/LoadHistory as no-ops; real chart should support SetData
        if chart.SetData then
            chart:SetData(series)  -- preferred
        elseif chart.LoadHistory then
            -- fallback: reuse LoadHistory style with table if your chart expects data there;
            -- if not supported, we at least won’t crash due to fallback stubs.
            chart:LoadHistory()
        end

        -- Optional: broadcast a hint to recompute scales if your chart has it
        if chart.RebuildAxes then chart:RebuildAxes() end
    end

    -- Live update handlers
    local function bindUpdate(entry)
        entry.OnChange = function() refreshChart() end
        entry.OnEnter  = function() refreshChart() end
        entry.OnLoseFocus = function() refreshChart() end
    end
    bindUpdate(start); bindUpdate(drift); bindUpdate(vol); bindUpdate(minT); bindUpdate(maxT)

    -- Initial render
    timer.Simple(0, refreshChart)

    -- SAVE
    local save = SmallButton(fr, "Save", {Primary=Color(220,38,38),PrimaryHover=Color(248,113,113)}, function()
        local payload = {
            sectorKey = sectorKey,
            stockName = name:GetValue(),
            stockPrefix = prefix:GetValue(),
            marketStocks = tonumber(float:GetValue()) or 0,
            newStockValue = tonumber(start:GetValue()) or 1,
            minTick = tonumber(minT:GetValue()) or (t and t.minTick) or nil,
            maxTick = tonumber(maxT:GetValue()) or (t and t.maxTick) or nil,
            drift = tonumber(drift:GetValue()) or 0,
            volatility = tonumber(vol:GetValue()) or 1,
            stockDifficulty = tonumber(diff:GetValue()) or 2000,
            enabled = enabled:GetChecked()
        }
        if mode == "edit" and t and t.stockPrefix then payload.oldPrefix = t.stockPrefix end


        net.Start("StockMarket_Admin_SaveTicker")
        net.WriteString(payload.sectorKey or "")
        net.WriteString(payload.stockName or "")
        net.WriteString(payload.stockPrefix or "")
        net.WriteDouble(tonumber(payload.marketStocks or 0) or 0)
        net.WriteDouble(tonumber(payload.newStockValue or 1) or 1)
        -- min/max tick: send bool + value to support nil
        local hasMin = payload.minTick ~= nil
        local hasMax = payload.maxTick ~= nil
        net.WriteBool(hasMin)
        if hasMin then net.WriteDouble(tonumber(payload.minTick) or 0) end
        net.WriteBool(hasMax)
        if hasMax then net.WriteDouble(tonumber(payload.maxTick) or 0) end
        net.WriteDouble(tonumber(payload.drift or 0) or 0)
        net.WriteDouble(tonumber(payload.volatility or 1) or 1)
        net.WriteDouble(tonumber(payload.stockDifficulty or 2000) or 2000)
        net.WriteBool(payload.enabled ~= false)
        -- edit support
        local hasOld = payload.oldPrefix ~= nil
        net.WriteBool(hasOld)
        if hasOld then net.WriteString(payload.oldPrefix or "") end
        net.SendToServer()
        fr:Close()
        timer.Simple(0.15, function()
            net.Start("StockMarket_Admin_GetState")
            net.SendToServer()
        end)
    end)
    save:Dock(BOTTOM); save:DockMargin(10,0,10,10); save:SetTall(38)
end

-- Main
function StockMarket.UI.Admin.Stocks(content, C)
    -- Top bar with title and button
    local top = vgui.Create("DPanel", content)
    top:Dock(TOP); top:SetTall(54); top:DockMargin(0, 0, 0, 10)
    top.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        draw.SimpleText("Stocks & Categories", "StockMarket_SubtitleFont", PAD_X, h/2, C.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
    local topRail = vgui.Create("Panel", top)
    topRail:Dock(RIGHT); topRail:SetWide(200); topRail:DockMargin(0, PAD_Y, PAD_X, PAD_Y)
    local addCat = SmallButton(topRail, "+ Create Category", C, function()
        StockMarket.UI.Admin._OpenCategoryDialog("create", nil, nil, C)
    end, 160)
    addCat:Dock(RIGHT)

        local addAll = SmallButton(topRail, "Monitor All", C, function()
        local mon = AdminPredictiveMonitor(C)
        -- Walk over last known state if you have it cached; otherwise request and then add
        -- If you store the "state" from net.Receive locally:
        if StockMarket.UI.__LastAdminState then
            for sectorKey, sectorData in pairs(StockMarket.UI.__LastAdminState) do
                for _, tk in ipairs(sectorData.tickers or {}) do
                    mon:AddTickerCard(tk)
                end
            end
        end
    end, 120)
    addAll:Dock(RIGHT); addAll:DockMargin(6,0,0,0)

    -- Scroll container
    local scroll = vgui.Create("DScrollPanel", content)
    scroll:Dock(FILL)

    -- Request state
    net.Start("StockMarket_Admin_GetState")
    net.SendToServer()

    net.Receive("StockMarket_Admin_State", function()
        local state = net.ReadTable() or {}

        -- Cache the latest admin state so other features (e.g., Monitor All) can use it
        StockMarket.UI.__LastAdminState = state

        scroll:Clear()

        -- Ordered by display name
        local ordered = {}
        for key, data in pairs(state) do
            table.insert(ordered, { key = key, name = data.sectorName or key, data = data })
        end
        table.sort(ordered, function(a,b) return string.lower(a.name) < string.lower(b.name) end)

        for _, it in ipairs(ordered) do
            local sectorKey = it.key
            local sectorData = it.data

            -- Category header
            CategoryHeader(scroll, sectorKey, sectorData, C,
                function(sKey) StockMarket.UI.Admin._OpenTickerDialog("create", sKey, nil, C) end,
                function(sKey, data) StockMarket.UI.Admin._OpenCategoryDialog("edit", sKey, data, C) end,
                function(sKey, data)
                    Derma_Query("Delete category ".. (data.sectorName or sKey) .." ?", "Confirm",
                        "Delete", function()
                            net.Start("StockMarket_Admin_DeleteCategory")
                            net.WriteString(sKey)
                            net.SendToServer()
                            timer.Simple(0.15, function()
                                net.Start("StockMarket_Admin_GetState")
                                net.SendToServer()
                            end)
                        end, "Cancel"
                    )
                end
            )

            -- Self-sizing rows list; automatically grows to show all rows
            local rows = SelfSizingList(scroll)
            rows._sectorKey = sectorKey

            -- Add stock rows
            for _, t in ipairs(sectorData.tickers or {}) do
                StockRow(rows, sectorKey, t, C,
                    function(sKey, ticker) StockMarket.UI.Admin._OpenTickerDialog("edit", sKey, ticker, C) end,
                    function(sKey, ticker)
                        Derma_Query("Delete ticker ".. (ticker.stockName or "?") .." (".. (ticker.stockPrefix or "?") ..") ?", "Confirm",
                            "Delete", function()
                                net.Start("StockMarket_Admin_DeleteTicker"); net.WriteString(sKey); net.WriteString(ticker.stockPrefix or ""); net.SendToServer()
                                timer.Simple(0.15, function()
                                    net.Start("StockMarket_Admin_GetState"); net.SendToServer()
                                end)
                            end, "Cancel"
                        )
                    end
                )
            end

            -- Allow drop-move into this sector
            rows:Receiver(DRAG_NAME, function(self, panels, bDoDrop)
                if not bDoDrop or not panels or #panels == 0 then return end
                local dragged = panels[1]
                if not IsValid(dragged) then return end
                local fromSector = dragged._sectorKey
                local prefix     = dragged._tickerPrefix
                local toSector   = self._sectorKey
                if not fromSector or not prefix or fromSector == toSector then return end
                net.Start("StockMarket_Admin_Reorder")
                net.WriteString(fromSector); net.WriteString(toSector); net.WriteString(prefix)
                net.SendToServer()
                timer.Simple(0.15, function()
                    net.Start("StockMarket_Admin_GetState"); net.SendToServer()
                end)
            end)
        end
    end)
end