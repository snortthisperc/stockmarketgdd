-- ========================================
-- Order Management & Execution (SERVER)
-- ========================================

StockMarket = StockMarket or {}
StockMarket.Orders = StockMarket.Orders or {}

-- Helpers for net reads
local function safeReadString() local ok,v=pcall(net.ReadString); return ok and v or nil end
local function safeReadInt(b)  local ok,v=pcall(net.ReadInt,b);   return ok and v or nil end
local function safeReadFloat() local ok,v=pcall(net.ReadFloat);   return ok and v or nil end

-- Execute BUY (market)
function StockMarket.Orders:ExecuteBuy(ply, ticker, shares, price)
    local totalCost = shares * price
    local fee = StockMarket.Fees:Calculate(ticker, shares, price, StockMarket.Enums.OrderType.MARKET)
    local totalRequired = totalCost + fee

    -- Funds source: DarkRP wallet by default
    if StockMarket.Config.UseDarkRPWallet and DarkRP and ply.canAfford and ply.addMoney then
        if not ply:canAfford(math.ceil(totalRequired)) then
            return false, "Insufficient funds"
        end
        ply:addMoney(-math.ceil(totalRequired))
    else
        local cash = StockMarket.PlayerData:GetCash(ply)
        if cash < totalRequired then
            return false, "Insufficient funds"
        end
        if not StockMarket.PlayerData:RemoveCash(ply, totalRequired) then
            return false, "Transaction failed"
        end
    end

    -- Update position and logs
    StockMarket.PlayerData:AddPosition(ply, ticker, shares, price)
    StockMarket.Transactions:Log(ply, ticker, StockMarket.Enums.TransactionType.BUY, shares, price, fee)

    -- Volume update (track buy volume too)
    local bar = StockMarket.StockEngine.CurrentBars[ticker]
    if bar then
        bar.volume = (bar.volume or 0) + shares
        bar.buyVolume = (bar.buyVolume or 0) + shares
    end

    -- Immediate portfolio sync
    StockMarket.PlayerData:SyncPortfolio(ply)

    -- Success notify to client
    net.Start("StockMarket_OrderFilled")
    net.WriteString(ticker)
    net.WriteInt(shares, 32)
    net.WriteFloat(price)
    net.WriteFloat(fee)
    net.WriteBool(true) -- isBuy
    net.Send(ply)

    if StockMarket.Config.EnableSounds then
        ply:EmitSound("stockmarket/buy.wav", 50, 100, 0.5)
    end

    return true, "Order filled"
end

-- Execute SELL (market)
function StockMarket.Orders:ExecuteSell(ply, ticker, shares, price)
    local position = StockMarket.PlayerData:GetPosition(ply, ticker)
    if not position or position.shares < shares then
        return false, "Insufficient shares"
    end

    local totalValue = shares * price
    local fee = StockMarket.Fees:Calculate(ticker, shares, price, StockMarket.Enums.OrderType.MARKET)
    local netProceeds = totalValue - fee

    local success, profit = StockMarket.PlayerData:RemovePosition(ply, ticker, shares, price)
    if not success then
        return false, "Transaction failed"
    end

    -- Pay proceeds
    if StockMarket.Config.UseDarkRPWallet and DarkRP and ply.addMoney then
        ply:addMoney(math.floor(netProceeds))
    else
        StockMarket.PlayerData:AddCash(ply, netProceeds)
    end

    StockMarket.Transactions:Log(ply, ticker, StockMarket.Enums.TransactionType.SELL, shares, price, fee)

    -- Volume update (track sell volume too)
    local bar = StockMarket.StockEngine.CurrentBars[ticker]
    if bar then
        bar.volume = (bar.volume or 0) + shares
        bar.sellVolume = (bar.sellVolume or 0) + shares
    end

    -- Immediate portfolio sync
    StockMarket.PlayerData:SyncPortfolio(ply)

    net.Start("StockMarket_OrderFilled")
    net.WriteString(ticker)
    net.WriteInt(shares, 32)
    net.WriteFloat(price)
    net.WriteFloat(fee)
    net.WriteBool(false) -- isSell
    net.Send(ply)

    if StockMarket.Config.EnableSounds then
        ply:EmitSound("stockmarket/sell.wav", 50, 100, 0.5)
    end

    return true, string.format("Sold! Profit: %s%.2f", StockMarket.Config.CurrencySymbol, profit)
end

-- Place Order (routes to execute paths)
function StockMarket.Orders:PlaceOrder(ply, ticker, orderType, side, shares, limitPrice)
    if not IsValid(ply) then return false, "Invalid player" end
    if (tonumber(shares) or 0) <= 0 then return false, "Invalid share amount" end

    local tickerConfig = StockMarket.Config:GetTickerByPrefix(ticker)
    if not tickerConfig then return false, "Invalid ticker" end

    local currentPrice = StockMarket.StockEngine:GetPrice(ticker)
    if not currentPrice then return false, "Price unavailable" end

    if StockMarket.CircuitBreaker:IsHalted(ticker) then
        return false, "Trading halted for this stock"
    end

    if orderType == StockMarket.Enums.OrderType.MARKET then
        if side == StockMarket.Enums.OrderSide.BUY then
            return self:ExecuteBuy(ply, ticker, shares, currentPrice)
        elseif side == StockMarket.Enums.OrderSide.SELL then
            return self:ExecuteSell(ply, ticker, shares, currentPrice)
        else
            return false, "Invalid side"
        end
    end

    return false, "Limit orders not yet implemented"
end

-- ========================================
-- Receiver: versioned, explicit fields
-- ========================================
net.Receive("StockMarket_PlaceOrder", function(len, ply)
    -- [int8 ver=1][string ticker][int8 orderType][int8 side][int32 shares][float limitPrice]
    local ver = safeReadInt(8)
    if ver ~= 1 then
        net.Start("StockMarket_OrderRejected"); net.WriteString("Malformed order payload"); net.Send(ply); return
    end

    local ticker     = safeReadString()
    local orderType  = safeReadInt(8)
    local side       = safeReadInt(8)
    local shares     = safeReadInt(32)
    local limitPrice = safeReadFloat() or 0

    if not ticker or not orderType or not side or not shares then
        net.Start("StockMarket_OrderRejected"); net.WriteString("Malformed order payload"); net.Send(ply); return
    end

    -- Validate enums
    local OT = StockMarket.Enums.OrderType
    local OS = StockMarket.Enums.OrderSide
    if orderType ~= OT.MARKET and orderType ~= OT.LIMIT then
        orderType = OT.MARKET
    end
    if side ~= OS.BUY and side ~= OS.SELL then
        net.Start("StockMarket_OrderRejected"); net.WriteString("Invalid side"); net.Send(ply); return
    end
    if shares <= 0 then
        net.Start("StockMarket_OrderRejected"); net.WriteString("Invalid share amount"); net.Send(ply); return
    end

    local ok, msg = StockMarket.Orders:PlaceOrder(ply, ticker, orderType, side, shares, limitPrice)
    if not ok then
        net.Start("StockMarket_OrderRejected"); net.WriteString(msg or "Order rejected"); net.Send(ply)
        return
    end
    -- Success path handled in ExecuteBuy/ExecuteSell
end)

