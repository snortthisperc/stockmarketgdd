-- ========================================
-- Admin Runtime Mutations (DB-backed)
-- ========================================

if not SERVER then return end

StockMarket.AdminRuntime = StockMarket.AdminRuntime or {}

-- Utility: persist config changes in SQLite tables to survive restarts
-- Tables:
--   stockmarket_cfg_sectors (key TEXT PRIMARY KEY, json TEXT)
--   stockmarket_cfg_tickers (sector TEXT, prefix TEXT, json TEXT, PRIMARY KEY (sector, prefix))
--   stockmarket_cfg_events  (prefix TEXT, handle TEXT, json TEXT, PRIMARY KEY (prefix, handle))

local function EnsureTables()
    sql.Query([[
        CREATE TABLE IF NOT EXISTS stockmarket_cfg_sectors (
            key TEXT PRIMARY KEY,
            json TEXT
        )
    ]])
    sql.Query([[
        CREATE TABLE IF NOT EXISTS stockmarket_cfg_tickers (
            sector TEXT,
            prefix TEXT,
            json TEXT,
            PRIMARY KEY (sector, prefix)
        )
    ]])
    sql.Query([[
        CREATE TABLE IF NOT EXISTS stockmarket_cfg_events (
            prefix TEXT,
            handle TEXT,
            json TEXT,
            PRIMARY KEY (prefix, handle)
        )
    ]])
end

hook.Add("Initialize", "SM_AdminRuntime_EnsureTables", EnsureTables)

-- Serialize helpers
local function toJSON(tbl) return util.TableToJSON(tbl or {}, false) end
local function fromJSON(str) return util.JSONToTable(str or "") or {} end

-- Sector persistence
function StockMarket.AdminRuntime.SaveCategory(payload)
    local key = payload.sectorKey
    local sectorName = payload.sectorName or key or "New Sector"
    local vol = tonumber(payload.sectorVolatility) or 1.0
    local enabled = payload.enabled ~= false

    if (not key) or key == "" then
        -- create a new unique key
        key = string.gsub(string.lower(sectorName), "[^%w_]", "_")
        if StockMarket.Config.Markets[key] then
            key = key .. "_" .. math.random(100,999)
        end
    end

    StockMarket.Config.Markets[key] = StockMarket.Config.Markets[key] or {tickers = {}}
    local ref = StockMarket.Config.Markets[key]
    ref.sectorName = sectorName
    ref.sectorVolatility = vol
    ref.enabled = enabled
    ref.tickers = ref.tickers or {}

    -- DB persist
    sql.Query(string.format([[
        REPLACE INTO stockmarket_cfg_sectors (key, json)
        VALUES (%s, %s)
    ]], sql.SQLStr(key), sql.SQLStr(toJSON({
        sectorName = sectorName,
        sectorVolatility = vol,
        enabled = enabled
    })) ))

    print("[StockMarket] Sector saved: " .. key)
end

function StockMarket.AdminRuntime.DeleteCategory(sectorKey)
    if not StockMarket.Config.Markets[sectorKey] then return end
    StockMarket.Config.Markets[sectorKey] = nil
    sql.Query(string.format("DELETE FROM stockmarket_cfg_sectors WHERE key = %s", sql.SQLStr(sectorKey)))
    sql.Query(string.format("DELETE FROM stockmarket_cfg_tickers  WHERE sector = %s", sql.SQLStr(sectorKey)))
    print("[StockMarket] Sector deleted: " .. sectorKey)
end

-- Ticker persistence
function StockMarket.AdminRuntime.SaveTicker(p)
    local sectorKey = p.sectorKey
    if not StockMarket.Config.Markets[sectorKey] then return end

    local t = {
        stockName = p.stockName or "New Stock",
        stockPrefix = p.stockPrefix or "",
        marketStocks = tonumber(p.marketStocks) or 0,
        newStockValue = tonumber(p.newStockValue) or 1,
        minTick = tonumber(p.minTick) or -1,
        maxTick = tonumber(p.maxTick) or 1,
        drift = tonumber(p.drift) or 0,
        volatility = tonumber(p.volatility) or 1,
        stockDifficulty = tonumber(p.stockDifficulty) or 2000,
        circuitBreaker = { dropPercent = 15, haltSeconds = 60 },
        dividend = { enabled = false, yieldPercent = 0.0, periodSeconds = 0 },
        tradeFees = nil,
        stockEvents = {},
        persistence = { key = p.stockPrefix or "", historyRetentionPoints = 2880 },
        enabled = p.enabled ~= false
    }

    -- Handle rename (oldPrefix) or create
    local sector = StockMarket.Config.Markets[sectorKey]
    local existed = false
    if p.oldPrefix and p.oldPrefix ~= t.stockPrefix then
        -- rename: delete old, insert new
        for i=#sector.tickers,1,-1 do
            if sector.tickers[i].stockPrefix == p.oldPrefix then
                table.remove(sector.tickers, i)
                break
            end
        end
    else
        -- update in place if exists
        for i, ex in ipairs(sector.tickers) do
            if ex.stockPrefix == t.stockPrefix then
                sector.tickers[i] = t
                existed = true
                break
            end
        end
    end
    if not existed then
        table.insert(sector.tickers, t)
    end

    -- DB: upsert ticker row
    sql.Query(string.format([[
        REPLACE INTO stockmarket_cfg_tickers (sector, prefix, json)
        VALUES (%s, %s, %s)
    ]], sql.SQLStr(sectorKey), sql.SQLStr(t.stockPrefix), sql.SQLStr(toJSON(t)) ))

    print(string.format("[StockMarket] Ticker saved: %s/%s", sectorKey, t.stockPrefix))
end

function StockMarket.AdminRuntime.DeleteTicker(sectorKey, prefix)
    local sector = StockMarket.Config.Markets[sectorKey]
    if not sector then return end
    for i=#sector.tickers,1,-1 do
        if sector.tickers[i].stockPrefix == prefix then
            table.remove(sector.tickers, i)
            break
        end
    end
    sql.Query(string.format([[
        DELETE FROM stockmarket_cfg_tickers WHERE sector = %s AND prefix = %s
    ]], sql.SQLStr(sectorKey), sql.SQLStr(prefix)))
    sql.Query(string.format([[
        DELETE FROM stockmarket_cfg_events WHERE prefix = %s
    ]], sql.SQLStr(prefix)))
    print(string.format("[StockMarket] Ticker deleted: %s/%s", sectorKey, prefix))
end

-- Move ticker between sectors
function StockMarket.AdminRuntime.MoveTicker(fromSector, toSector, prefix)
    if not StockMarket.Config.Markets[fromSector] or not StockMarket.Config.Markets[toSector] then return end
    local moving
    for i=#StockMarket.Config.Markets[fromSector].tickers,1,-1 do
        local t = StockMarket.Config.Markets[fromSector].tickers[i]
        if t.stockPrefix == prefix then
            moving = t
            table.remove(StockMarket.Config.Markets[fromSector].tickers, i)
            break
        end
    end
    if not moving then return end
    table.insert(StockMarket.Config.Markets[toSector].tickers, moving)

    -- Update DB rows
    sql.Query(string.format([[
        UPDATE stockmarket_cfg_tickers
        SET sector = %s
        WHERE sector = %s AND prefix = %s
    ]], sql.SQLStr(toSector), sql.SQLStr(fromSector), sql.SQLStr(prefix)))

    print(string.format("[StockMarket] Moved ticker %s from %s to %s", prefix, fromSector, toSector))
end

-- Events CRUD
function StockMarket.AdminRuntime:GetTickerEvents(prefix)
    local rows = sql.Query(string.format([[
        SELECT json FROM stockmarket_cfg_events WHERE prefix = %s
    ]], sql.SQLStr(prefix))) or {}

    local out = {}
    for _, r in ipairs(rows) do
        local e = fromJSON(r.json)
        table.insert(out, e)
    end

    -- Also merge with config base (stockEvents) if not in DB
    local t, sData = StockMarket.Config:GetTickerByPrefix(prefix)
    if t then
        local exists = {}
        for _, e in ipairs(out) do exists[e.handle] = true end
        for _, e in ipairs(t.stockEvents or {}) do
            if not exists[e.handle] then
                table.insert(out, {
                    handle = e.handle, type = e.impact and e.impact.type or "DRIFT",
                    weight = e.weight or 1.0,
                    magnitude = (e.impact and e.impact.magnitude) or 0,
                    duration = (e.impact and e.impact.duration) or 60,
                    preAlertSeconds = e.preAlertSeconds or 0,
                    message = e.message or ""
                })
            end
        end
    end

    return out
end

function StockMarket.AdminRuntime:SaveEvent(e)
    if not e or not e.ticker or not e.handle then return end
    local row = {
        prefix = e.ticker,
        handle = e.handle,
        type = e.type,
        weight = tonumber(e.weight) or 1.0,
        magnitude = tonumber(e.magnitude) or 0,
        duration = tonumber(e.duration) or 60,
        preAlertSeconds = tonumber(e.preAlertSeconds) or 0,
        message = e.message or ""
    }
    sql.Query(string.format([[
        REPLACE INTO stockmarket_cfg_events (prefix, handle, json)
        VALUES (%s, %s, %s)
    ]], sql.SQLStr(row.prefix), sql.SQLStr(row.handle), sql.SQLStr(toJSON(row)) ))
    print("[StockMarket] Event saved: " .. row.prefix .. "/" .. row.handle)
end

function StockMarket.AdminRuntime:DeleteEvent(prefix, handle)
    sql.Query(string.format([[
        DELETE FROM stockmarket_cfg_events WHERE prefix = %s AND handle = %s
    ]], sql.SQLStr(prefix), sql.SQLStr(handle)))
    print("[StockMarket] Event deleted: " .. prefix .. "/" .. handle)
end

function StockMarket.AdminRuntime:TriggerEvent(prefix, handle)
    local t = StockMarket.Config:GetTickerByPrefix(prefix)
    if not t then return end
    -- Find event definition (DB > config)
    local eRow = sql.QueryRow(string.format([[
        SELECT json FROM stockmarket_cfg_events WHERE prefix = %s AND handle = %s
    ]], sql.SQLStr(prefix), sql.SQLStr(handle)))
    local ev
    if eRow and eRow.json then
        ev = fromJSON(eRow.json)
    else
        for _, e in ipairs(t.stockEvents or {}) do
            if e.handle == handle then
                ev = {
                    handle = e.handle, type = e.impact.type, weight = e.weight or 1.0,
                    magnitude = e.impact.magnitude, duration = e.impact.duration,
                    preAlertSeconds = e.preAlertSeconds or 0, message = e.message or ""
                }
                break
            end
        end
    end
    if not ev then return end

    -- Build config-like event to reuse existing TriggerEvent code
    local cfgEvent = {
        handle = ev.handle,
        weight = ev.weight,
        impact = { type = ev.type, magnitude = ev.magnitude, duration = ev.duration },
        message = ev.message,
        preAlertSeconds = ev.preAlertSeconds
    }
    -- Use existing dispatcher:
    timer.Simple(0, function()
        -- Pre-alert
        StockMarket.Events:SendPreAlert(prefix, cfgEvent)
        timer.Simple(cfgEvent.preAlertSeconds or 0, function()
            StockMarket.Events:TriggerEvent(prefix, cfgEvent)
        end)
    end)

    print("[StockMarket] Event triggered via admin: " .. prefix .. "/" .. handle)
end
