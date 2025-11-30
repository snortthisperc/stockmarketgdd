-- ========================================
-- Portfolio View
-- ========================================

StockMarket.UI.PortfolioView = {}

function StockMarket.UI.PortfolioView:Create(parent)
    local view = vgui.Create("DPanel", parent)
    view:Dock(FILL)
    view.Paint = function(self, w, h)
        draw.RoundedBox(0, 0, 0, w, h, StockMarket.UI.Colors.Background)
    end

    local scroll = StockMarket.UI.Lib:ScrollPanel(view)
    scroll:Dock(FILL)
    scroll:DockMargin(20, 20, 20, 20)

    local headerPanel = vgui.Create("DPanel", scroll)
    headerPanel:Dock(TOP)
    headerPanel:SetTall(120)
    headerPanel:DockMargin(0, 0, 0, 10)
    headerPanel.Paint = nil

    local cards = {}
    local cardData = {
        {title = "Total Value", value = "$0.00", key = "totalValue"},
        {title = "Cash", value = "$0.00", key = "cash"},
        {title = "Realized P/L", value = "$0.00", key = "realizedProfit"},
        {title = "Unrealized P/L", value = "$0.00", key = "unrealizedProfit"}
    }

    headerPanel.PerformLayout = function(pnl, w, h)
        local padding = 20
        local eachW = math.floor((w - padding * 3) / 4)
        local x = 0
        for i = 1, 4 do
            local key = cardData[i].key
            local card = cards[key]
            if IsValid(card) then
                card:SetPos(x, 0)
                card:SetSize(eachW, h)
            end
            x = x + eachW + padding
        end
    end

    for i, data in ipairs(cardData) do
        local card = StockMarket.UI.Lib:InfoCard(headerPanel, data.title, data.value)
        cards[data.key] = card
    end

    local titleLabel = vgui.Create("DLabel", scroll)
    titleLabel:Dock(TOP)
    titleLabel:SetTall(30)
    titleLabel:DockMargin(0, 10, 0, 5)
    titleLabel:SetFont("StockMarket_SubtitleFont")
    titleLabel:SetTextColor(StockMarket.UI.Colors.TextPrimary)
    titleLabel:SetText("Your Positions")

    local listPanel = vgui.Create("DPanel", scroll)
    listPanel:Dock(TOP)
    listPanel:DockMargin(0, 0, 0, 0)
    listPanel:SetTall(0)
    listPanel.Paint = nil

    listPanel.PerformLayout = function(pnl, w, h)
        local total = 0
        for _, child in ipairs(pnl:GetChildren()) do
            total = total + child:GetTall()
            local _, t, _, b = child:GetDockMargin()
            total = total + t + b
        end
        pnl:SetTall(total)
    end

    local function num(v, fallback)
        v = tonumber(v)
        if v == nil or v ~= v or v == math.huge or v == -math.huge then return fallback or 0 end
        return v
    end

    view.Refresh = function(self, portfolio)
        if not portfolio then return end

        -- DarkRP wallet cash
        local darkRPMoney = 0
        if IsValid(LocalPlayer()) and LocalPlayer().getDarkRPVar then
            darkRPMoney = tonumber(LocalPlayer():getDarkRPVar("money")) or 0
        end
        darkRPMoney = num(darkRPMoney, 0)

        -- Positions total value
        local stocksValue = 0
        for _, pos in ipairs(portfolio.positions or {}) do
            stocksValue = stocksValue + num(pos.marketValue, 0)
        end
        local realTotalValue = num(darkRPMoney + stocksValue, 0)

        -- Total Value card
        cards.totalValue.Paint = function(pnl, w, h)
            draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
            draw.SimpleText("Total Value", "StockMarket_SmallFont", 12, 12, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText(StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(realTotalValue, 2)), "StockMarket_TitleFont", 12, 35, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        -- Cash card (DarkRP wallet)
        cards.cash.Paint = function(pnl, w, h)
            draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
            draw.SimpleText("Cash", "StockMarket_SmallFont", 12, 12, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText(StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(darkRPMoney, 2)), "StockMarket_TitleFont", 12, 35, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        -- Realized P/L
        cards.realizedProfit.Paint = function(pnl, w, h)
            draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
            draw.SimpleText("Realized P/L", "StockMarket_SmallFont", 12, 12, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            local rp = num(portfolio.realizedProfit, 0)
            local col = rp >= 0 and StockMarket.UI.Colors.Success or StockMarket.UI.Colors.Danger
            draw.SimpleText(StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(rp, 2)), "StockMarket_TitleFont", 12, 35, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        -- Unrealized P/L
        cards.unrealizedProfit.Paint = function(pnl, w, h)
            draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)
            draw.SimpleText("Unrealized P/L", "StockMarket_SmallFont", 12, 12, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            local up = num(portfolio.unrealizedProfit, 0)
            local col = up >= 0 and StockMarket.UI.Colors.Success or StockMarket.UI.Colors.Danger
            draw.SimpleText(StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(up, 2)), "StockMarket_TitleFont", 12, 35, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

        -- Rebuild positions
        listPanel:Clear()

        if #portfolio.positions == 0 then
            local empty = vgui.Create("DLabel", listPanel)
            empty:Dock(TOP)
            empty:SetTall(100)
            empty:SetFont("StockMarket_TextFont")
            empty:SetTextColor(StockMarket.UI.Colors.TextMuted)
            empty:SetText("No positions yet. Start trading!")
            empty:SetContentAlignment(5)
            return
        end

        for _, pos in ipairs(portfolio.positions) do
            local row = StockMarket.UI.Lib:Panel(listPanel)
            row:Dock(TOP)
            row:SetTall(90)
            row:DockMargin(0, 0, 0, 10)

            local actions = vgui.Create("DPanel", row)
            actions:Dock(RIGHT)
            actions:SetWide(120)
            actions.Paint = nil

            local sellBtn = StockMarket.UI.Lib:Button(actions, "SELL", function()
                StockMarket.UI.OpenTickerView(pos.ticker)
            end)
            sellBtn:Dock(BOTTOM)
            sellBtn:DockMargin(10, 10, 10, 10)
            sellBtn:SetTall(32)

            row.Paint = function(pnl, w, h)
                draw.RoundedBox(8, 0, 0, w, h, StockMarket.UI.Colors.BackgroundLight)

                draw.SimpleText(pos.ticker, "StockMarket_TickerFont", 20, 20, StockMarket.UI.Colors.Primary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                draw.SimpleText(pos.shares .. " shares @ " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(num(pos.avgCost, 0), 2)),
                    "StockMarket_SmallFont", 20, 45, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

                local cp = num(pos.currentPrice, 0)
                draw.SimpleText("Current: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(cp, 2)),
                    "StockMarket_TextFont", w - actions:GetWide() - 300, 20, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

                local mv = num(pos.marketValue, 0)
                draw.SimpleText("Value: " .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(mv, 2)),
                    "StockMarket_TextFont", w - actions:GetWide() - 300, 45, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

                local upnl = num(pos.unrealizedPnL, 0)
                local upct = num(pos.unrealizedPnLPercent, 0)
                local pnlCol = upnl >= 0 and StockMarket.UI.Colors.Success or StockMarket.UI.Colors.Danger
                local pnlSymbol = upnl >= 0 and "+" or ""
                draw.SimpleText(pnlSymbol .. StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(upnl, 2)) ..
                    string.format(" (%.2f%%)", upct),
                    "StockMarket_TextFont", w - actions:GetWide() - 20, 33, pnlCol, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end
    end

    return view
end

-- Network receiver (CLIENT, typed)
net.Receive("StockMarket_PortfolioUpdate", function()
    local positionsCount = net.ReadUInt(12)
    local positions = {}

    for i = 1, positionsCount do
        positions[i] = {
            ticker               = net.ReadString(),
            shares               = net.ReadInt(32),
            avgCost              = net.ReadDouble(),
            currentPrice         = net.ReadDouble(),
            marketValue          = net.ReadDouble(),
            unrealizedPnL        = net.ReadDouble(),
            unrealizedPnLPercent = net.ReadDouble(),
        }
    end

    local realizedProfit   = net.ReadDouble()
    local unrealizedProfit = net.ReadDouble()

    print(string.format("[SM] PortfolioUpdate: positions=%d realized=%.2f unreal=%.2f",
        positionsCount, realizedProfit, unrealizedProfit))

    local portfolio = {
        positions        = positions,
        realizedProfit   = realizedProfit,
        unrealizedProfit = unrealizedProfit,
    }

    if StockMarket.UI.MainFrame and StockMarket.UI.MainFrame.portfolioView then
        StockMarket.UI.MainFrame.portfolioView:Refresh(portfolio)
    end
end)
