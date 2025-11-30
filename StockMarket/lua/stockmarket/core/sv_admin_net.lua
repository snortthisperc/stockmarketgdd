-- ========================================
-- Admin Net Messages & Dispatch
-- ========================================

if not SERVER then return end

util.AddNetworkString("StockMarket_Admin_GetState")
util.AddNetworkString("StockMarket_Admin_State")

util.AddNetworkString("StockMarket_Admin_SaveCategory")
util.AddNetworkString("StockMarket_Admin_DeleteCategory")
util.AddNetworkString("StockMarket_Admin_SaveTicker")
util.AddNetworkString("StockMarket_Admin_DeleteTicker")
util.AddNetworkString("StockMarket_Admin_Reorder")

util.AddNetworkString("StockMarket_Admin_GetServerStats")
util.AddNetworkString("StockMarket_Admin_PlayerList")
util.AddNetworkString("StockMarket_Admin_GetPortfolio")
util.AddNetworkString("StockMarket_Admin_RollbackPlayer")

util.AddNetworkString("StockMarket_Admin_GetEvents")
util.AddNetworkString("StockMarket_Admin_SaveEvent")
util.AddNetworkString("StockMarket_Admin_DeleteEvent")
util.AddNetworkString("StockMarket_Admin_TriggerEvent")

local function IsSuper(ply)
    return IsValid(ply) and ply:IsSuperAdmin()
end

-- State snapshot of sectors/tickers (runtime view)
net.Receive("StockMarket_Admin_GetState", function(_, ply)
    if not IsSuper(ply) then return end
    local out = {}
    for key, sector in pairs(StockMarket.Config.Markets or {}) do
        out[key] = {
            sectorName = sector.sectorName,
            sectorVolatility = sector.sectorVolatility,
            enabled = sector.enabled ~= false,
            tickers = {}
        }
        for _, t in ipairs(sector.tickers or {}) do
            table.insert(out[key].tickers, {
                stockName = t.stockName, stockPrefix = t.stockPrefix,
                marketStocks = t.marketStocks, newStockValue = t.newStockValue,
                minTick = t.minTick, maxTick = t.maxTick, drift = t.drift, volatility = t.volatility,
                stockDifficulty = t.stockDifficulty, enabled = t.enabled ~= false
            })
        end
    end
    net.Start("StockMarket_Admin_State")
    net.WriteTable(out)
    net.Send(ply)
end)

-- Save/Add/Edit Category
net.Receive("StockMarket_Admin_SaveCategory", function(_, ply)
    if not IsSuper(ply) then return end
    local payload = {
        sectorKey       = net.ReadString(),
        sectorName      = net.ReadString(),
        sectorVolatility= net.ReadDouble(),
        enabled         = net.ReadBool()
    }
    StockMarket.AdminRuntime.SaveCategory(payload)
end)

net.Receive("StockMarket_Admin_DeleteCategory", function(_, ply)
    if not IsSuper(ply) then return end
    local sectorKey = net.ReadString()
    StockMarket.AdminRuntime.DeleteCategory(sectorKey)
end)

-- Save/Edit Ticker
net.Receive("StockMarket_Admin_SaveTicker", function(_, ply)
    if not IsSuper(ply) then return end

    local payload = {
        sectorKey     = net.ReadString(),
        stockName     = net.ReadString(),
        stockPrefix   = net.ReadString(),
        marketStocks  = net.ReadDouble(),
        newStockValue = net.ReadDouble(),
    }

    local hasMin = net.ReadBool()
    if hasMin then payload.minTick = net.ReadDouble() end
    local hasMax = net.ReadBool()
    if hasMax then payload.maxTick = net.ReadDouble() end

    payload.drift          = net.ReadDouble()
    payload.volatility     = net.ReadDouble()
    payload.stockDifficulty= net.ReadDouble()
    payload.enabled        = net.ReadBool()

    local hasOld = net.ReadBool()
    if hasOld then payload.oldPrefix = net.ReadString() end

    StockMarket.AdminRuntime.SaveTicker(payload)
end)

net.Receive("StockMarket_Admin_DeleteTicker", function(_, ply)
    if not IsSuper(ply) then return end
    local sectorKey = net.ReadString()
    local prefix = net.ReadString()
    StockMarket.AdminRuntime.DeleteTicker(sectorKey, prefix)
end)

-- Reorder / move ticker between sectors
net.Receive("StockMarket_Admin_Reorder", function(_, ply)
    if not IsSuper(ply) then return end
    local fromSector = net.ReadString()
    local toSector   = net.ReadString()
    local prefix     = net.ReadString()
    StockMarket.AdminRuntime.MoveTicker(fromSector, toSector, prefix)
end)

-- Server stats
net.Receive("StockMarket_Admin_GetServerStats", function(_, ply)
    if not IsSuper(ply) then return end
    local s = StockMarket.Persistence:GetServerStats() or {}
    -- expected: strings + doubles
    net.Start("StockMarket_Admin_GetServerStats")
        net.WriteString(s.totalValueText or "$0")
        net.WriteString(s.onlineDarkRPText or "$0")
        net.WriteString(s.avgRealizedText or "$0")
        net.WriteDouble(tonumber(s.avgRealizedRaw or 0) or 0)
        net.WriteString(s.avgUnrealizedText or "$0")
        net.WriteDouble(tonumber(s.avgUnrealizedRaw or 0) or 0)
    net.Send(ply)
end)

-- Player listing
net.Receive("StockMarket_Admin_PlayerList", function(_, ply)
    if not IsSuper(ply) then return end
    local list = StockMarket.Persistence:GetOnlinePlayersSnapshot() or {}
    net.Start("StockMarket_Admin_PlayerList")
        net.WriteUInt(#list, 12)
        for i=1, #list do
            local p = list[i]
            net.WriteString(p.name or "Unknown")
            net.WriteString(p.steamid or "")
            net.WriteString(p.net or "$0") -- formatted text
        end
    net.Send(ply)
end)

-- Portfolio view
net.Receive("StockMarket_Admin_GetPortfolio", function(_, ply)
    if not IsSuper(ply) then return end
    local sid = net.ReadString()
    local data = StockMarket.Persistence:GetPlayerPortfolioSnapshot(sid) or {}
    local pos = data.positions or {}

    net.Start("StockMarket_Admin_GetPortfolio")
        net.WriteUInt(#pos, 12)
        for i=1,#pos do
            local p = pos[i]
            net.WriteString(p.ticker or "")
            net.WriteInt(tonumber(p.shares or 0) or 0, 32)
            net.WriteDouble(tonumber(p.avgCost or 0) or 0)
            net.WriteDouble(tonumber(p.price or 0) or 0)
            net.WriteDouble(tonumber(p.marketValue or 0) or 0)
            net.WriteDouble(tonumber(p.unrealized or 0) or 0)
        end
        net.WriteString(data.steamid or sid or "")
        net.WriteDouble(tonumber(data.realized or 0) or 0)
        net.WriteDouble(tonumber(data.unrealized or 0) or 0)
    net.Send(ply)
end)

-- Rollback player to last restart snapshot
net.Receive("StockMarket_Admin_RollbackPlayer", function(_, ply)
    if not IsSuper(ply) then return end
    local sid = net.ReadString()
    StockMarket.AdminSnapshots:RollbackPlayerToRestart(sid)
end)

-- Events
net.Receive("StockMarket_Admin_GetEvents", function(_, ply)
    if not IsSuper(ply) then return end
    local prefix = net.ReadString()
    local events = StockMarket.AdminRuntime:GetTickerEvents(prefix) or {}

    net.Start("StockMarket_Admin_GetEvents")
        net.WriteUInt(#events, 16)
        for i=1,#events do
            local ev = events[i]
            net.WriteString(ev.handle or "")
            net.WriteString((ev.type or ""):upper())
            net.WriteDouble(tonumber(ev.weight or 1.0) or 1.0)
            net.WriteDouble(tonumber(ev.magnitude or 0) or 0)
            net.WriteInt(tonumber(ev.duration or 60) or 60, 32)
            net.WriteInt(tonumber(ev.preAlertSeconds or 0) or 0, 32)
            net.WriteString(ev.message or "")
        end
    net.Send(ply)
end)

net.Receive("StockMarket_Admin_SaveEvent", function(_, ply)
    if not IsSuper(ply) then return end
    local e = {
        ticker          = net.ReadString(),
        handle          = net.ReadString(),
        type            = net.ReadString(),
        weight          = net.ReadDouble(),
        magnitude       = net.ReadDouble(),
        duration        = net.ReadInt(32),
        preAlertSeconds = net.ReadInt(32),
        message         = net.ReadString()
    }
    StockMarket.AdminRuntime:SaveEvent(e)
end)

net.Receive("StockMarket_Admin_DeleteEvent", function(_, ply)
    if not IsSuper(ply) then return end
    local prefix = net.ReadString()
    local handle = net.ReadString()
    StockMarket.AdminRuntime:DeleteEvent(prefix, handle)
end)

net.Receive("StockMarket_Admin_TriggerEvent", function(_, ply)
    if not IsSuper(ply) then return end
    local prefix = net.ReadString()
    local handle = net.ReadString()
    StockMarket.AdminRuntime:TriggerEvent(prefix, handle)
end)
