-- ========================================
-- Individual Stock Ticker View (CLIENT)
-- ========================================


StockMarket.UI = StockMarket.UI or {}


-- Live bar cache receiver (volume/buys/sells)
StockMarket.StockData = StockMarket.StockData or {}
if CLIENT then
    StockMarket.StockData.Bar = StockMarket.StockData.Bar or {}
    net.Receive("StockMarket_BarSnapshot", function()
        local ticker = net.ReadString()
        local vol = net.ReadUInt(32)
        local buyVol = net.ReadUInt(32)
        local sellVol = net.ReadUInt(32)
        StockMarket.StockData.Bar[ticker] = {
            volume = vol,
            buyVolume = buyVol,
            sellVolume = sellVol
        }
        hook.Run("StockMarket_BarUpdated", ticker, vol, buyVol, sellVol)
    end)
end

-- Keep the API your frame expects:
-- currentView = StockMarket.UI.TickerView(parent, ticker)
function StockMarket.UI.TickerView(parent, ticker)
    local view = vgui.Create("DPanel", parent)
    view:Dock(FILL)
    view.Paint = function(self, w, h)
        draw.RoundedBox(0, 0, 0, w, h, StockMarket.UI.Colors.Background)
    end

    -- One scroll wrapping the entire ticker page
    local scroll = StockMarket.UI.Lib:ScrollPanel(view)
    scroll:Dock(FILL)
    scroll:DockMargin(20, 20, 20, 20)

    -- Header
    local header = vgui.Create("DPanel", scroll)
    header:Dock(TOP)
    header:SetTall(80)
    header:DockMargin(0, 0, 0, 20)
    header.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
        draw.SimpleText(ticker, "StockMarket_TitleFont", 20, 20, StockMarket.UI.Colors.Primary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        local pd = StockMarket.StockData:GetPrice(ticker)
        if pd then
            local px = StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(pd.price, 2))
            draw.SimpleText(px, "StockMarket_SubtitleFont", w - 20, 20, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

            local col = pd.change >= 0 and StockMarket.UI.Colors.Success or StockMarket.UI.Colors.Danger
            local sign = pd.change >= 0 and "+" or ""
            local diff = string.Format and string.Format("%s%s%.2f (%.2f%%)", sign, StockMarket.Config.CurrencySymbol, pd.change, pd.changePercent)
            if not diff then
                diff = string.format("%s%s%.2f (%.2f%%)", sign, StockMarket.Config.CurrencySymbol, pd.change, pd.changePercent)
            end
            draw.SimpleText(diff, "StockMarket_TextFont", w - 20, 50, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        end
    end

    -- Stats row (Volume/Net Flow + 24h High/Low)
    local statsPanel = vgui.Create("DPanel", scroll)
    statsPanel:Dock(TOP)
    statsPanel:SetTall(40)
    statsPanel:DockMargin(0, 0, 0, 20)
    statsPanel.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
    end

    local volLabel = vgui.Create("DLabel", statsPanel)
    volLabel:SetPos(20, 10)
    volLabel:SetFont("StockMarket_SmallFont")
    volLabel:SetTextColor(StockMarket.UI.Colors.TextSecondary)
    volLabel:SetText("Volume: 0   Net Flow: 0")
    volLabel:SizeToContents()

    local highLabel = vgui.Create("DLabel", statsPanel)
    highLabel:SetPos(320, 10)
    highLabel:SetFont("StockMarket_SmallFont")
    highLabel:SetTextColor(StockMarket.UI.Colors.TextSecondary)
    highLabel:SetText("24h High: " .. StockMarket.Config.CurrencySymbol .. "0.00")
    highLabel:SizeToContents()

    local lowLabel = vgui.Create("DLabel", statsPanel)
    lowLabel:SetPos(520, 10)
    lowLabel:SetFont("StockMarket_SmallFont")
    lowLabel:SetTextColor(StockMarket.UI.Colors.TextSecondary)
    lowLabel:SetText("24h Low: " .. StockMarket.Config.CurrencySymbol .. "0.00")
    lowLabel:SizeToContents()

    -- Chart
    local chartContainer = vgui.Create("DPanel", scroll)
    chartContainer:Dock(TOP)
    chartContainer:SetTall(400)
    chartContainer:DockMargin(0, 0, 0, 20)
    chartContainer.Paint = nil

    local chart = StockMarket.UI.Lib:Chart(chartContainer)
    chart:LoadHistory(ticker, 3600)

    local function CreateChart()
        -- Only create if module is present
        if not (StockMarket.UI.Chart and StockMarket.UI.Chart.Create) then return false end

        chart = StockMarket.UI.Chart:Create(chartContainer)
        chart:Dock(FILL)
        chart:LoadHistory(ticker, 3600)
        return true
    end

    -- Defer creation one frame so parent has valid size
    timer.Simple(0, function()
        if not IsValid(view) then return end
        if not CreateChart() then
            -- If somehow chart module still isn't present, retry shortly
            timer.Simple(0.05, function()
                if IsValid(view) then CreateChart() end
            end)
        end
    end)

    -- Compute 24h stats from chart (history + live)
    local function Update24hStats()
        if not IsValid(chart) then return end

        local series = {}
        for i, p in ipairs(chart.data or {}) do table.insert(series, p) end
        if chart.currentLivePoint then table.insert(series, chart.currentLivePoint) end

        if #series == 0 then
            highLabel:SetText("24h High: " .. StockMarket.Config.CurrencySymbol .. "0.00")
            lowLabel:SetText("24h Low: " .. StockMarket.Config.CurrencySymbol .. "0.00")
            highLabel:SizeToContents(); lowLabel:SizeToContents()
            return
        end

        local now = os.time()
        local cutoff = now - 24 * 3600
        local hi, lo = -math.huge, math.huge

        for _, p in ipairs(series) do
            local ts = p.timestamp or 0
            if ts >= cutoff then
                local hiP = p.high or p.close or 0
                local loP = p.low or p.close or 0
                hi = math.max(hi, hiP)
                lo = math.min(lo, loP)
            end
        end
        if hi == -math.huge then hi = 0 end
        if lo ==  math.huge then lo = 0 end

        highLabel:SetText("24h High: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(hi, 2)))
        lowLabel:SetText("24h Low: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(lo, 2)))
        highLabel:SizeToContents(); lowLabel:SizeToContents()
    end

    local function UpdateBarStats()
        local bar = StockMarket.StockData.Bar and StockMarket.StockData.Bar[ticker]
        local vol = bar and bar.volume or 0
        local buyV = bar and bar.buyVolume or 0
        local sellV = bar and bar.sellVolume or 0
        local netFlow = buyV - sellV

        volLabel:SetText(string.format("Volume: %s   Net Flow: %s", string.Comma(vol), string.Comma(netFlow)))
        volLabel:SizeToContents()
    end

    -- Hook updates for stats
    local histHook = "SM_TickerStats_H_" .. ticker .. "_" .. tostring(SysTime())
    local priceHook = "SM_TickerStats_P_" .. ticker .. "_" .. tostring(SysTime())
    local barHook   = "SM_TickerStats_B_" .. ticker .. "_" .. tostring(SysTime())

    hook.Add("StockMarket_HistoryUpdated", histHook, function(updatedTicker)
        if not IsValid(view) then hook.Remove("StockMarket_HistoryUpdated", histHook) return end
        if updatedTicker ~= ticker then return end
        Update24hStats()
    end)

    hook.Add("StockMarket_PriceUpdated", priceHook, function(updatedTicker)
        if not IsValid(view) then hook.Remove("StockMarket_PriceUpdated", priceHook) return end
        if updatedTicker ~= ticker then return end
        Update24hStats()
    end)

    hook.Add("StockMarket_BarUpdated", barHook, function(updatedTicker)
        if not IsValid(view) then hook.Remove("StockMarket_BarUpdated", barHook) return end
        if updatedTicker ~= ticker then return end
        UpdateBarStats()
    end)

    -- Initial stats update
    timer.Simple(0.2, function()
        if IsValid(view) then
            Update24hStats()
            UpdateBarStats()
        end
    end)

    -- Optional: periodic history refresh so bars stay authoritative
    local refreshId = "SM_ChartRefresh_" .. ticker
    timer.Create(refreshId, 120, 0, function()
        if not IsValid(view) or not IsValid(chart) then timer.Remove(refreshId) return end
        chart:LoadHistory(ticker, 3600)
    end)

    -- Trading panel (unchanged)
    local trade = vgui.Create("DPanel", scroll)
    trade:Dock(TOP)
    trade:SetTall(300)
    trade:DockMargin(0, 0, 0, 0)
    trade.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
    end

    local orderSide = "BUY"
    local buyBtn  = StockMarket.UI.Lib:Button(trade, "BUY",  function() orderSide = "BUY" end)
    buyBtn:SetPos(20, 20); buyBtn:SetSize(150, 40)
    local sellBtn = StockMarket.UI.Lib:Button(trade, "SELL", function() orderSide = "SELL" end)
    sellBtn:SetPos(180, 20); sellBtn:SetSize(150, 40)

    local orderCombo = StockMarket.UI.Lib:ComboBox(trade, {"Market Order", "Limit Order"})
    orderCombo:SetPos(20, 80); orderCombo:SetSize(310, 35)

    local sharesLabel = vgui.Create("DLabel", trade)
    sharesLabel:SetPos(20, 130)
    sharesLabel:SetFont("StockMarket_TextFont")
    sharesLabel:SetTextColor(StockMarket.UI.Colors.TextSecondary)
    sharesLabel:SetText("Number of Shares:")
    sharesLabel:SizeToContents()

    local sharesInput = vgui.Create("DTextEntry", trade)
    sharesInput:SetPos(20, 160); sharesInput:SetSize(310, 35)
    sharesInput:SetFont("StockMarket_TextFont")
    sharesInput:SetTextColor(StockMarket.UI.Colors.TextPrimary)
    sharesInput:SetDrawBackground(true)
    sharesInput:SetPaintBackground(true)
    sharesInput.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, StockMarket.UI.Colors.Background)
        self:DrawTextEntryText(StockMarket.UI.Colors.TextPrimary, StockMarket.UI.Colors.Primary, StockMarket.UI.Colors.TextPrimary)
    end

    local executeBtn = StockMarket.UI.Lib:Button(trade, "EXECUTE ORDER", function()
        local shares = tonumber(sharesInput:GetValue()) or 0
        if shares <= 0 then
            StockMarket.UI.Notifications:Add("Enter valid share amount", "error")
            return
        end

        local orderTypeText = orderCombo:GetSelected() or "Market Order"
        local orderType = orderTypeText == "Limit Order" and StockMarket.Enums.OrderType.LIMIT or StockMarket.Enums.OrderType.MARKET
        local side = orderSide == "BUY" and StockMarket.Enums.OrderSide.BUY or StockMarket.Enums.OrderSide.SELL

        net.Start("StockMarket_PlaceOrder")
        net.WriteInt(1, 8)            -- version 1
        net.WriteString(ticker)
        net.WriteInt(orderType, 8)
        net.WriteInt(side, 8)
        net.WriteInt(shares, 32)
        net.WriteFloat(0)             -- limit price (0 for market)
        net.SendToServer()
    end)
    executeBtn:SetPos(20, 215); executeBtn:SetSize(310, 45)

    local summary = vgui.Create("DPanel", trade)
    summary:SetPos(360, 20); summary:SetSize(400, 240)
    summary.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.Background)
        draw.SimpleText("Order Summary", "StockMarket_SubtitleFont", 15, 15, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        local shares = tonumber(sharesInput:GetValue()) or 0
        local pd = StockMarket.StockData:GetPrice(ticker)
        local price = pd and pd.price or 0
        local total = shares * price
        local fee = StockMarket.Fees and StockMarket.Fees.Calculate and StockMarket.Fees:Calculate(ticker, shares, price, StockMarket.Enums.OrderType.MARKET) or 0
        local grand = total + fee

        local y = 60
        draw.SimpleText("Shares: " .. shares, "StockMarket_TextFont", 15, y, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + 30
        draw.SimpleText("Price: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(price, 2)), "StockMarket_TextFont", 15, y, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + 30
        draw.SimpleText("Subtotal: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(total, 2)), "StockMarket_TextFont", 15, y, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + 30
        draw.SimpleText("Fee: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(fee, 2)), "StockMarket_TextFont", 15, y, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + 40
        draw.SimpleText("Total: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(grand, 2)), "StockMarket_SubtitleFont", 15, y, StockMarket.UI.Colors.Primary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    -- Cleanup hooks/timers when view is destroyed
    view.OnRemove = function()
        hook.Remove("StockMarket_HistoryUpdated", histHook)
        hook.Remove("StockMarket_PriceUpdated", priceHook)
        hook.Remove("StockMarket_BarUpdated", barHook)
        timer.Remove(refreshId)
    end

    return view
end