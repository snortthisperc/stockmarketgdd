-- ========================================
-- Player Data Management
-- ========================================

StockMarket.PlayerData = StockMarket.PlayerData or {}
StockMarket.PlayerData.Cache = StockMarket.PlayerData.Cache or {}

function StockMarket.PlayerData:GetPortfolio(ply)
    if not IsValid(ply) then return nil end
    return self.Cache[ply:SteamID64()]
end

function StockMarket.PlayerData:SetPortfolio(ply, portfolio)
    if not IsValid(ply) then return end
    self.Cache[ply:SteamID64()] = portfolio
end

function StockMarket.PlayerData:GetPosition(ply, ticker)
    local portfolio = self:GetPortfolio(ply)
    if not portfolio then return nil end
    return portfolio.positions[ticker]
end

function StockMarket.PlayerData:AddPosition(ply, ticker, shares, price)
    local portfolio = self:GetPortfolio(ply)
    if not portfolio then return false end

    local pos = portfolio.positions[ticker]
    if pos then
        local totalCost = (pos.shares * pos.avgCost) + (shares * price)
        pos.shares = pos.shares + shares
        pos.avgCost = totalCost / pos.shares
    else
        portfolio.positions[ticker] = { shares = shares, avgCost = price }
    end

    portfolio.totalInvested = (portfolio.totalInvested or 0) + (shares * price)
    self:SyncPortfolio(ply)
    return true
end

function StockMarket.PlayerData:RemovePosition(ply, ticker, shares, price)
    local portfolio = self:GetPortfolio(ply)
    if not portfolio then return false end

    local pos = portfolio.positions[ticker]
    if not pos or pos.shares < shares then return false end

    pos.shares = pos.shares - shares

    local costBasis = shares * pos.avgCost
    local saleValue = shares * price
    local profit = saleValue - costBasis
    portfolio.realizedProfit = (portfolio.realizedProfit or 0) + profit
    portfolio.totalInvested = (portfolio.totalInvested or 0) - costBasis

    if pos.shares <= 0 then
        portfolio.positions[ticker] = nil
    end

    self:SyncPortfolio(ply)
    return true, profit
end

-- Numeric safety helper
local function num(v)
    v = tonumber(v)
    if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
    return v
end

function StockMarket.PlayerData:SyncPortfolio(ply)
    if not IsValid(ply) then return end
    local portfolio = self:GetPortfolio(ply)
    if not portfolio then return end

    local positions = {}
    local count = 0

    local function priceOf(tkr)
        local p = StockMarket.StockEngine:GetPrice(tkr)
        return num(p)
    end

    for ticker, pos in pairs(portfolio.positions or {}) do
        local shares  = num(pos.shares)
        local avgCost = num(pos.avgCost)
        local px      = priceOf(ticker)
        local value   = shares * px
        local unreal  = shares * (px - avgCost)
        local pct     = (avgCost > 0) and ((px - avgCost) / avgCost) * 100 or 0

        count = count + 1
        positions[count] = {
            ticker = ticker,
            shares = shares,
            avgCost = avgCost,
            currentPrice = px,
            marketValue = value,
            unrealizedPnL = unreal,
            unrealizedPnLPercent = pct,
        }
    end

    net.Start("StockMarket_PortfolioUpdate")
        net.WriteUInt(count, 12)
        for i = 1, count do
            local p = positions[i]
            net.WriteString(p.ticker or "")
            net.WriteInt(p.shares or 0, 32)
            net.WriteDouble(num(p.avgCost))
            net.WriteDouble(num(p.currentPrice))
            net.WriteDouble(num(p.marketValue))
            net.WriteDouble(num(p.unrealizedPnL))
            net.WriteDouble(num(p.unrealizedPnLPercent))
        end
        -- No portfolio cash here (DarkRP is used clientside)
        net.WriteDouble(num(portfolio.realizedProfit or 0))

        local totalUnrealized = 0
        for i = 1, count do
            totalUnrealized = totalUnrealized + num(positions[i].unrealizedPnL)
        end
        net.WriteDouble(totalUnrealized)
    net.Send(ply)
end

-- Hooks
hook.Add("PlayerInitialSpawn", "StockMarket_LoadPlayer", function(ply)
    timer.Simple(1, function()
        if not IsValid(ply) then return end
        StockMarket.Persistence:LoadPlayer(ply)
        StockMarket.PlayerData:SyncPortfolio(ply)
    end)
end)

hook.Add("PlayerDisconnected", "StockMarket_SavePlayer", function(ply)
    StockMarket.Persistence:SavePlayer(ply)
    StockMarket.PlayerData.Cache[ply:SteamID64()] = nil
end)
