-- ========================================
-- Investment Group Trading
-- ========================================

StockMarket.GroupTrading = StockMarket.GroupTrading or {}

function StockMarket.GroupTrading:PlaceOrder(ply, groupId, ticker, orderType, side, shares, limitPrice)
    -- Check permissions
    if not StockMarket.Groups:CanTrade(groupId, ply) then
        return false, "Insufficient permissions"
    end
    
    local group = StockMarket.Groups:GetGroup(groupId)
    if not group then return false, "Group not found" end
    
    local currentPrice = StockMarket.StockEngine:GetPrice(ticker)
    if not currentPrice then return false, "Price unavailable" end
    
    -- Market orders only for now
    if orderType == StockMarket.Enums.OrderType.MARKET then
        if side == StockMarket.Enums.OrderSide.BUY then
            return self:ExecuteBuy(ply, groupId, ticker, shares, currentPrice)
        else
            return self:ExecuteSell(ply, groupId, ticker, shares, currentPrice)
        end
    end
    
    return false, "Order type not supported"
end

function StockMarket.GroupTrading:ExecuteBuy(ply, groupId, ticker, shares, price)
    local totalCost = shares * price
    local fee = StockMarket.Fees:Calculate(ticker, shares, price, StockMarket.Enums.OrderType.MARKET)
    local totalRequired = totalCost + fee
    
    if not StockMarket.Groups:RemoveCash(groupId, totalRequired) then
        return false, "Insufficient group funds"
    end
    
    -- Add position
    local existing = sql.Query(string.format([[
        SELECT * FROM stockmarket_group_positions WHERE group_id = %d AND ticker = %s
    ]], groupId, sql.SQLStr(ticker)))
    
    if existing and existing[1] then
        local pos = existing[1]
        local oldShares = tonumber(pos.shares)
        local oldAvg = tonumber(pos.avg_cost)
        local newAvg = ((oldShares * oldAvg) + (shares * price)) / (oldShares + shares)
        
        sql.Query(string.format([[
            UPDATE stockmarket_group_positions 
            SET shares = %d, avg_cost = %f 
            WHERE group_id = %d AND ticker = %s
        ]], oldShares + shares, newAvg, groupId, sql.SQLStr(ticker)))
    else
        sql.Query(string.format([[
            INSERT INTO stockmarket_group_positions (group_id, ticker, shares, avg_cost)
            VALUES (%d, %s, %d, %f)
        ]], groupId, sql.SQLStr(ticker), shares, price))
    end
    
    StockMarket.Groups.Cache[groupId] = nil -- Invalidate
    return true, "Group order filled"
end

function StockMarket.GroupTrading:ExecuteSell(ply, groupId, ticker, shares, price)
    local group = StockMarket.Groups:GetGroup(groupId)
    local position = group.positions[ticker]
    
    if not position or position.shares < shares then
        return false, "Insufficient group shares"
    end
    
    local totalValue = shares * price
    local fee = StockMarket.Fees:Calculate(ticker, shares, price, StockMarket.Enums.OrderType.MARKET)
    local netProceeds = totalValue - fee
    
    -- Update position
    local newShares = position.shares - shares
    if newShares > 0 then
        sql.Query(string.format([[
            UPDATE stockmarket_group_positions 
            SET shares = %d 
            WHERE group_id = %d AND ticker = %s
        ]], newShares, groupId, sql.SQLStr(ticker)))
    else
        sql.Query(string.format([[
            DELETE FROM stockmarket_group_positions 
            WHERE group_id = %d AND ticker = %s
        ]], groupId, sql.SQLStr(ticker)))
    end
    
    StockMarket.Groups:AddCash(groupId, netProceeds)
    return true, "Group shares sold"
end

net.Receive("StockMarket_GroupTrade", function(len, ply)
    local data = net.ReadTable()
    local success, message = StockMarket.GroupTrading:PlaceOrder(
        ply, data.groupId, data.ticker, data.orderType, data.side, data.shares, data.limitPrice
    )
    
    net.Start("StockMarket_GroupUpdate")
    net.WriteString(success and "trade_success" or "trade_error")
    net.WriteString(message)
    net.Send(ply)
end)
