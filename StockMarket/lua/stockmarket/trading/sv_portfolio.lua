-- ========================================
-- Portfolio Management
-- ========================================

StockMarket.Portfolio = StockMarket.Portfolio or {}

function StockMarket.Portfolio:GetSummary(ply)
    local portfolio = StockMarket.PlayerData:GetPortfolio(ply)
    if not portfolio then return nil end
    
    local positions = {}
    local totalValue = portfolio.cash
    local totalUnrealizedPnL = 0
    
    for ticker, pos in pairs(portfolio.positions) do
        local currentPrice = StockMarket.StockEngine:GetPrice(ticker)
        if currentPrice then
            local marketValue = pos.shares * currentPrice
            local costBasis = pos.shares * pos.avgCost
            local unrealizedPnL = marketValue - costBasis
            local unrealizedPnLPercent = (unrealizedPnL / costBasis) * 100
            
            totalValue = totalValue + marketValue
            totalUnrealizedPnL = totalUnrealizedPnL + unrealizedPnL
            
            table.insert(positions, {
                ticker = ticker,
                shares = pos.shares,
                avgCost = pos.avgCost,
                currentPrice = currentPrice,
                marketValue = marketValue,
                costBasis = costBasis,
                unrealizedPnL = unrealizedPnL,
                unrealizedPnLPercent = unrealizedPnLPercent
            })
        end
    end
    
    return {
        cash = portfolio.cash,
        totalValue = totalValue,
        totalInvested = portfolio.totalInvested,
        realizedProfit = portfolio.realizedProfit,
        unrealizedProfit = totalUnrealizedPnL,
        positions = positions
    }
end

net.Receive("StockMarket_RequestPortfolio", function(len, ply)
    local summary = StockMarket.Portfolio:GetSummary(ply)
    if summary then
        net.Start("StockMarket_PortfolioUpdate")
        net.WriteTable(summary)
        net.Send(ply)
    end
end)
