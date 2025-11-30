-- ========================================
-- Stock Engine - Main Update Loop
-- ========================================

StockMarket.StockEngine = StockMarket.StockEngine or {}
StockMarket.StockEngine.Prices = {}
StockMarket.StockEngine.PreviousPrices = {}
StockMarket.StockEngine.CurrentBars = {}

function StockMarket.StockEngine:Start()
    -- Initialize prices from config or database
    local tickers = StockMarket.Config:GetAllTickers()

    for _, ticker in ipairs(tickers) do
        local saved = StockMarket.Persistence:LoadStockState(ticker.stockPrefix)
        if saved then
            self.Prices[ticker.stockPrefix] = saved.price
        else
            self.Prices[ticker.stockPrefix] = ticker.newStockValue
        end
        self.PreviousPrices[ticker.stockPrefix] = self.Prices[ticker.stockPrefix]

        -- Initialize bar
        self.CurrentBars[ticker.stockPrefix] = {
            open = self.Prices[ticker.stockPrefix],
            high = self.Prices[ticker.stockPrefix],
            low = self.Prices[ticker.stockPrefix],
            close = self.Prices[ticker.stockPrefix],
            volume = 0,
            buyVolume = 0,
            sellVolume = 0,
            timestamp = os.time()
        }
    end

    -- Seed one initial bar so charts have at least one point immediately
    for prefix, bar in pairs(self.CurrentBars) do
        StockMarket.Persistence:SavePriceBar(prefix, {
            timestamp = os.time(),
            open = bar.open,
            high = bar.high,
            low  = bar.low,
            close = bar.close,
            volume = bar.volume or 0
        })
    end

    -- Start update loop
    timer.Create("StockMarket_PriceUpdate", StockMarket.Config.TickRateSeconds, 0, function()
        self:UpdatePrices()
    end)

    -- Bar completion (every 60s for 1m bars)
    timer.Create("StockMarket_BarComplete", 60, 0, function()
        self:CompleteBars()
    end)
end

function StockMarket.StockEngine:UpdatePrices()
    local tickers = StockMarket.Config:GetAllTickers()

    for _, ticker in ipairs(tickers) do
        local prefix = ticker.stockPrefix

        -- Check if halted
        if StockMarket.CircuitBreaker:IsHalted(prefix) then
            goto continue_ticker
        end

        local currentPrice = tonumber(self.Prices[prefix])
        if not currentPrice then
            -- Initialize from config if missing
            currentPrice = tonumber(ticker.newStockValue) or 0
            self.Prices[prefix] = currentPrice
            self.PreviousPrices[prefix] = currentPrice
        end

        local sectorData = StockMarket.Config.Markets[ticker.sectorName] or {}
        local sectorVolatility = tonumber(sectorData.sectorVolatility) or 1.0
        local activeEvent = StockMarket.Events:GetActiveEvent(prefix)

        -- Generate new price (guard nil)
        local newPrice, change = StockMarket.RandomWalk:Generate(
            prefix, currentPrice, ticker, sectorVolatility, activeEvent
        )

        if newPrice == nil or not isnumber(newPrice) then
            -- ensure a sane bar exists so next tick can recover
            local bar = self.CurrentBars[prefix]
            if not bar then
                self.CurrentBars[prefix] = {
                    open = currentPrice or 0,
                    high = currentPrice or 0,
                    low  = currentPrice or 0,
                    close= currentPrice or 0,
                    volume = 0, buyVolume = 0, sellVolume = 0,
                    timestamp = os.time()
                }
            end
            goto continue_ticker
        end

        -- Circuit breaker after newPrice computed
        local halted = StockMarket.CircuitBreaker:Check(prefix, newPrice, ticker)
        if halted then
            goto continue_ticker
        end

        self.PreviousPrices[prefix] = currentPrice
        self.Prices[prefix] = newPrice

        -- Update bar (sanitize first)
        local bar = self.CurrentBars[prefix]
        if not bar then
            bar = {
                open = newPrice, high = newPrice, low = newPrice, close = newPrice,
                volume = 0, buyVolume = 0, sellVolume = 0, timestamp = os.time()
            }
            self.CurrentBars[prefix] = bar
        else
            bar.open = tonumber(bar.open) or newPrice
            bar.high = tonumber(bar.high) or newPrice
            bar.low  = tonumber(bar.low)  or newPrice
            bar.close= tonumber(bar.close)or newPrice
        end

        bar.close = newPrice
        bar.high  = math.max(bar.high, newPrice)
        bar.low   = math.min(bar.low,  newPrice)

        -- Broadcast price update
        self:BroadcastPriceUpdate(prefix, newPrice, change or (newPrice - currentPrice))

        -- Broadcast live bar snapshot
        net.Start("StockMarket_BarSnapshot")
            net.WriteString(prefix)
            net.WriteUInt(bar.volume or 0, 32)
            net.WriteUInt(bar.buyVolume or 0, 32)
            net.WriteUInt(bar.sellVolume or 0, 32)
        net.Broadcast()

        -- Occasionally save state
        if math.random() < 0.1 then
            StockMarket.Persistence:SaveStockState(prefix, {
                price = newPrice,
                halted = false,
                activeEvent = activeEvent and activeEvent.handle or nil
            })
        end

        ::continue_ticker::
    end
end

function StockMarket.StockEngine:CompleteBars()
    for prefix, bar in pairs(self.CurrentBars) do
        -- Save bar to history
        StockMarket.Persistence:SavePriceBar(prefix, bar)

        -- Start new bar
        self.CurrentBars[prefix] = {
            open = bar.close,
            high = bar.close,
            low  = bar.close,
            close = bar.close,
            volume = 0,
            buyVolume = 0,
            sellVolume = 0,
            timestamp = os.time()
        }
    end

    -- Cleanup old history every hour
    if os.time() % 3600 < 60 then
        StockMarket.Persistence:CleanupHistory()
    end
end

function StockMarket.StockEngine:BroadcastPriceUpdate(ticker, price, change)
    local prevPrice = self.PreviousPrices[ticker] or price
    local changePercent = prevPrice > 0 and ((price - prevPrice) / prevPrice) * 100 or 0

    net.Start("StockMarket_PriceUpdate")
    net.WriteString(ticker)
    net.WriteFloat(price)
    net.WriteFloat(price - prevPrice)
    net.WriteFloat(changePercent)
    net.Broadcast()
end

function StockMarket.StockEngine:GetPrice(ticker)
    return self.Prices[ticker]
end

function StockMarket.StockEngine:SetPrice(ticker, price)
    self.Prices[ticker] = price
    self:BroadcastPriceUpdate(ticker, price, 0)
end

function StockMarket.StockEngine:SyncAll(ply)
    -- Build flat list for typed net
    local flat = {}
    for ticker, price in pairs(self.Prices) do
        local prev = self.PreviousPrices[ticker] or price
        flat[#flat+1] = {
            ticker = ticker,
            price = price,
            change = price - prev,
            changePercent = (prev > 0) and ((price - prev) / prev) * 100 or 0
        }
    end

    net.Start("StockMarket_FullSync")
        net.WriteUInt(#flat, 16)
        for i = 1, #flat do
            local r = flat[i]
            net.WriteString(r.ticker)
            net.WriteDouble(r.price)
            net.WriteDouble(r.change)
            net.WriteDouble(r.changePercent)
        end
    net.Send(ply)
end

-- Sync on player join
hook.Add("PlayerInitialSpawn", "StockMarket_SyncPrices", function(ply)
    timer.Simple(2, function()
        if IsValid(ply) then
            StockMarket.StockEngine:SyncAll(ply)
        end
    end)
end)

-- When config changes via admin, rebuild internal caches
hook.Add("StockMarket_ConfigChanged", "StockEngine_Reload", function()
    -- Rebuild tickers list
    StockMarket.StockEngine.allTickers = {}
    for sectorKey, sector in pairs(StockMarket.Config.Markets or {}) do
        for _, ticker in ipairs(sector.tickers or {}) do
            if ticker.enabled ~= false then
                table.insert(StockMarket.StockEngine.allTickers, ticker)
            end
        end
    end
    
    print("[StockMarket] Stock engine reloaded after config change. Active tickers: " .. #StockMarket.StockEngine.allTickers)
end)