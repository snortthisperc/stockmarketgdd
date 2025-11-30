-- ========================================
-- Admin Panel - Server Stats & Player Portfolios (Enhanced)
-- ========================================

if not CLIENT then return end

StockMarket.UI.Admin = StockMarket.UI.Admin or {}

-- Cache trend icons
local MatUp   = Material("stockmarket/icons/up_trend.png", "smooth")
local MatDown = Material("stockmarket/icons/down_trend.png", "smooth")

-- Pill utility (kept for other uses)
local function DrawPill(x, y, text, bg, fg, padX, padY, font)
    font = font or "StockMarket_SmallFont"
    padX = padX or 10
    padY = padY or 6
    surface.SetFont(font)
    local tw, th = surface.GetTextSize(text or "")
    local w, h = tw + padX, th + padY
    draw.RoundedBox(6, x, y, w, h, bg or Color(55, 65, 81))
    draw.SimpleText(text or "", font, x + w/2, y + h/2, fg or color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    return w, h
end

-- StatCard draws a top-right accent. Now supports icon accent (up/down).
-- Accent function may return:
--  - nil to draw nothing
--  - { sign = 1|-1, color = Color } to draw icon
--  - or legacy: { label = "txt", color = Color } to draw pill text (fallback)
local function StatCard(parent, label, value, C, accentFn)
    local card = vgui.Create("DPanel", parent)
    card:SetTall(86)
    card:Dock(LEFT)
    card:DockMargin(0, 0, 12, 0)
    card.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        draw.SimpleText(label, "StockMarket_SmallFont", 12, 10, C.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(value(), "StockMarket_TitleFont", 12, 35, C.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        if accentFn then
            local a = accentFn()
            if a then
                -- New icon mode
                if a.sign and (a.sign == 1 or a.sign == -1) then
                    local ic = (a.sign == 1) and MatUp or MatDown
                    local col = a.color or color_white
                    local s = 18
                    surface.SetMaterial(ic)
                    surface.SetDrawColor(col.r or 255, col.g or 255, col.b or 255, 255)
                    surface.DrawTexturedRect(w - s - 10, 10, s, s)
                -- Legacy text mode fallback
                elseif a.label then
                    local txt = tostring(a.label)
                    local bg = a.color or C.Primary
                    local pw, ph = 0, 0
                    surface.SetFont("StockMarket_SmallFont")
                    local tw, th = surface.GetTextSize(txt)
                    pw, ph = tw + 12, th + 6
                    DrawPill(w - pw - 10, 10, txt, bg, color_white, 12, 6, "StockMarket_SmallFont")
                end
            end
        end
    end
    return card
end

function StockMarket.UI.Admin.Stats(content, C)
    local top = vgui.Create("DPanel", content)
    top:Dock(TOP)
    top:SetTall(100)
    top:DockMargin(0,0,0,10)
    top.Paint = nil

    -- Stats with accent providers
    local stats = {
        { "Total Server Value",
          function() return (StockMarket.UI._AdminStats and StockMarket.UI._AdminStats.totalValueText) or "$0" end },

        { "Online DarkRP Money",
          function() return (StockMarket.UI._AdminStats and StockMarket.UI._AdminStats.onlineDarkRPText) or "$0" end,
          function() return { label = "LIVE", color = Color(59,130,246) } end },

        { "Avg Realized P/L",
          function() return (StockMarket.UI._AdminStats and StockMarket.UI._AdminStats.avgRealizedText) or "$0" end,
          function()
              if not StockMarket.UI._AdminStats then return end
              local v = (StockMarket.UI._AdminStats.avgRealizedRaw or 0)
              return {
                  sign = (v >= 0) and 1 or -1,
                  color = (v >= 0) and Color(34,197,94) or Color(239,68,68)
              }
          end },

        { "Avg Unrealized P/L",
          function() return (StockMarket.UI._AdminStats and StockMarket.UI._AdminStats.avgUnrealizedText) or "$0" end,
          function()
              if not StockMarket.UI._AdminStats then return end
              local v = (StockMarket.UI._AdminStats.avgUnrealizedRaw or 0)
              return {
                  sign = (v >= 0) and 1 or -1,
                  color = (v >= 0) and Color(34,197,94) or Color(239,68,68)
              }
          end },
    }

    for _, s in ipairs(stats) do
        local card = StatCard(top, s[1], s[2], C, s[3])
        card:SetWide((content:GetWide() - 36) / 4)
    end

    local list = vgui.Create("DScrollPanel", content)
    list:Dock(FILL)

    -- Request server stats & online players
    net.Start("StockMarket_Admin_GetServerStats")
    net.SendToServer()

    net.Start("StockMarket_Admin_PlayerList")
    net.SendToServer()

    -- Apply stats
    net.Receive("StockMarket_Admin_GetServerStats", function()
    local t = {
        totalValueText     = net.ReadString(),
        onlineDarkRPText   = net.ReadString(),
        avgRealizedText    = net.ReadString(),
        avgRealizedRaw     = net.ReadDouble(),
        avgUnrealizedText  = net.ReadString(),
        avgUnrealizedRaw   = net.ReadDouble(),
    }
    StockMarket.UI._AdminStats = t
    content:InvalidateLayout(true)
end)

    -- Player rows with richer portfolio viewer
    net.Receive("StockMarket_Admin_PlayerList", function()
        local count = net.ReadUInt(12) or 0
        local players = {}
        for i = 1, count do
            players[i] = {
                name    = net.ReadString(),
                steamid = net.ReadString(),
                net     = net.ReadString(),   -- formatted text as per your current UI
            }
        end

        list:Clear()
        for _, p in ipairs(players) do
            -- existing row build unchanged...
            local row = vgui.Create("DPanel", list)
            row:SetTall(78)
            row:Dock(TOP)
            row:DockMargin(0,0,0,8)
            row.Paint = function(self, w, h)
                draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
                draw.SimpleText(p.name .. " (".. p.steamid ..")", "StockMarket_TextFont", 12, 10, C.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
                draw.SimpleText("Net Worth: ".. p.net, "StockMarket_SmallFont", 12, 40, C.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            end

            local view = vgui.Create("DButton", row)
            view:SetText("")
            view:SetWide(80)
            view:Dock(RIGHT)
            local hov = false
            view.Paint = function(self,w,h)
                draw.RoundedBox(6, 0, 0, w, h, hov and C.PrimaryHover or C.Primary)
                draw.SimpleText("View", "StockMarket_ButtonFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            view.OnCursorEntered = function() hov = true end
            view.OnCursorExited = function() hov = false end
            view.DoClick = function()
                net.Start("StockMarket_Admin_GetPortfolio")
                net.WriteString(p.steamid)
                net.SendToServer()
            end

            local rollback = vgui.Create("DButton", row)
            rollback:SetText("")
            rollback:SetWide(120)
            rollback:Dock(RIGHT)
            rollback:DockMargin(6,0,0,0)
            local hov2 = false
            rollback.Paint = function(self,w,h)
                draw.RoundedBox(6, 0, 0, w, h, hov2 and C.PrimaryHover or C.Primary)
                draw.SimpleText("Rollback", "StockMarket_ButtonFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            rollback.OnCursorEntered = function() hov2 = true end
            rollback.OnCursorExited = function() hov2 = false end
            rollback.DoClick = function()
                Derma_Query("Rollback this player's portfolio to the last restart snapshot?", "Confirm", "Rollback", function()
                    net.Start("StockMarket_Admin_RollbackPlayer")
                    net.WriteString(p.steamid)
                    net.SendToServer()
                end, "Cancel")
            end
        end
    end)

    -- Enhanced Portfolio Modal (unchanged below) ...
    net.Receive("StockMarket_Admin_GetPortfolio", function()
        local count = net.ReadUInt(12) or 0
        local positions = {}
        for i = 1, count do
            positions[i] = {
                ticker      = net.ReadString(),
                shares      = net.ReadInt(32),
                avgCost     = net.ReadDouble(),
                price       = StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(net.ReadDouble(), 2)),
                marketValue = net.ReadDouble(),
                unrealized  = net.ReadDouble(),
            }
        end
        local data = {
            steamid    = net.ReadString(),
            realized   = net.ReadDouble(),
            unrealized = net.ReadDouble(),
            positions  = positions,
            net        = nil, -- optional formatted net if you also send it
        }
        local positions = data.positions or {}

        local win = vgui.Create("DFrame")
        win:SetSize(760, 560)
        win:Center()
        win:SetTitle("Player Portfolio")
        win:MakePopup()

        local header = vgui.Create("DPanel", win)
        header:Dock(TOP)
        header:SetTall(110)
        header:DockMargin(10,10,10,6)
        header.Paint = function(self, w, h)
            draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
            draw.SimpleText("Net Worth: ".. (data.net or "$0"), "StockMarket_SubtitleFont", 14, 12, C.TextPrimary)
            local px, py = 14, 52
            local countText = string.format("Positions %d", #positions)
            local pw = select(1, DrawPill(px, py, countText, Color(55,65,81), C.TextPrimary, 12, 6))
            px = px + pw + 8

            if data.realized then
                local rv = tonumber(data.realized) or 0
                local rtxt = "Realized " .. (StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(rv, 2)))
                local rbg = rv >= 0 and Color(34,197,94) or Color(239,68,68)
                pw = select(1, DrawPill(px, py, rtxt, rbg, color_white, 12, 6))
                px = px + pw + 8
            end

            if data.unrealized then
                local uv = tonumber(data.unrealized) or 0
                local utxt = "Unrealized " .. (StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(uv, 2)))
                local ubg = uv >= 0 and Color(34,197,94) or Color(239,68,68)
                pw = select(1, DrawPill(px, py, utxt, ubg, color_white, 12, 6))
            end
        end

        local list = vgui.Create("DScrollPanel", win)
        list:Dock(FILL)
        list:DockMargin(10,0,10,10)

        for _, pos in ipairs(positions) do
            local row = vgui.Create("DPanel", list)
            row:Dock(TOP)
            row:SetTall(84)
            row:DockMargin(0, 0, 0, 8)
            row.Paint = function(self, w, h)
                draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
                draw.SimpleText(pos.ticker or "TICK", "StockMarket_TickerFont", 12, 10, C.Primary)
                local line = string.format("%d sh @ %s    |    Current %s    |    Value %s",
                    tonumber(pos.shares or 0),
                    StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(tonumber(pos.avgCost or 0), 2)),
                    pos.price or (StockMarket.Config.CurrencySymbol .. "0.00"),
                    StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(tonumber(pos.marketValue or 0), 2))
                )
                draw.SimpleText(line, "StockMarket_SmallFont", 12, 36, C.TextSecondary)

                local pnlVal = tonumber(pos.unrealized or 0) or 0
                local col = pnlVal >= 0 and Color(34,197,94) or Color(239,68,68)
                local txt = (pnlVal >= 0 and "+" or "") ..
                            StockMarket.Config.CurrencySymbol .. string.Comma(math.Round(pnlVal, 2))
                local x = w - 220
                DrawPill(x, 12, txt, col, color_white, 12, 6)
            end

            local rail = vgui.Create("Panel", row)
            rail:Dock(RIGHT)
            rail:SetWide(200)
            rail:DockMargin(0, 8, 8, 8)

            local function SendAdjust(kind)
                local dlg = vgui.Create("DFrame")
                dlg:SetSize(320, 160); dlg:Center(); dlg:SetTitle(kind == "set_shares" and "Set Shares" or "Set Avg Cost"); dlg:MakePopup()
                local entry = vgui.Create("DTextEntry", dlg)
                entry:Dock(FILL); entry:DockMargin(10,10,10,50); entry:SetText("")
                local ok = vgui.Create("DButton", dlg)
                ok:Dock(BOTTOM); ok:SetTall(30); ok:SetText("Apply")
                ok.DoClick = function()
                    local val = tonumber(entry:GetValue())
                    if not val then
                        chat.AddText(Color(255,100,100), "[StockMarket] Enter a number")
                        return
                    end
                    net.Start("StockMarket_Admin_AdjustPosition")
                    net.WriteString(data.steamid or "")
                    net.WriteString(pos.ticker or "")
                    net.WriteString(kind)
                    net.WriteFloat(val)
                    net.SendToServer()
                    dlg:Close()
                    timer.Simple(0.15, function()
                        net.Start("StockMarket_Admin_GetPortfolio")
                        net.WriteString(data.steamid or "")
                        net.SendToServer()
                    end)
                end
            end

            local btnAdj = vgui.Create("DButton", rail)
            btnAdj:Dock(TOP); btnAdj:SetTall(28); btnAdj:DockMargin(0,0,0,6); btnAdj:SetText("Set Shares")
            btnAdj.Paint = function(self,w,h) draw.RoundedBox(6,0,0,w,h,C.Primary); draw.SimpleText("Set Shares","StockMarket_ButtonFont",w/2,h/2,color_white,1,1) end
            btnAdj.DoClick = function() SendAdjust("set_shares") end

            local btnAvg = vgui.Create("DButton", rail)
            btnAvg:Dock(TOP); btnAvg:SetTall(28); btnAvg:DockMargin(0,0,0,6); btnAvg:SetText("Set Avg Cost")
            btnAvg.Paint = function(self,w,h) draw.RoundedBox(6,0,0,w,h,C.Primary); draw.SimpleText("Set Avg Cost","StockMarket_ButtonFont",w/2,h/2,color_white,1,1) end
            btnAvg.DoClick = function() SendAdjust("set_avg") end

            local btnSell = vgui.Create("DButton", rail)
            btnSell:Dock(TOP); btnSell:SetTall(28); btnSell:DockMargin(0,0,0,6); btnSell:SetText("Force Sell")
            btnSell.Paint = function(self,w,h) draw.RoundedBox(6,0,0,w,h,Color(239,68,68)); draw.SimpleText("Force Sell","StockMarket_ButtonFont",w/2,h/2,color_white,1,1) end
            btnSell.DoClick = function()
                Derma_Query("Force sell ALL shares of ".. (pos.ticker or "?") .." ?", "Confirm", "Sell All", function()
                    net.Start("StockMarket_Admin_AdjustPosition")
                    net.WriteString(data.steamid or "")
                    net.WriteString(pos.ticker or "")
                    net.WriteString("sell_all")
                    net.WriteFloat(0)
                    net.SendToServer()
                    timer.Simple(0.15, function()
                        net.Start("StockMarket_Admin_GetPortfolio")
                        net.WriteString(data.steamid or "")
                        net.SendToServer()
                    end)
                end, "Cancel")
            end

            local btnRem = vgui.Create("DButton", rail)
            btnRem:Dock(TOP); btnRem:SetTall(28); btnRem:SetText("Remove Pos")
            btnRem.Paint = function(self,w,h) draw.RoundedBox(6,0,0,w,h,Color(239,68,68)); draw.SimpleText("Remove Pos","StockMarket_ButtonFont",w/2,h/2,color_white,1,1) end
            btnRem.DoClick = function()
                Derma_Query("Remove position ".. (pos.ticker or "?") .." ?", "Confirm", "Remove", function()
                    net.Start("StockMarket_Admin_AdjustPosition")
                    net.WriteString(data.steamid or "")
                    net.WriteString(pos.ticker or "")
                    net.WriteString("remove")
                    net.WriteFloat(0)
                    net.SendToServer()
                    timer.Simple(0.15, function()
                        net.Start("StockMarket_Admin_GetPortfolio")
                        net.WriteString(data.steamid or "")
                        net.SendToServer()
                    end)
                end, "Cancel")
            end
        end
    end)
end
