-- ========================================
-- Notification System
-- ========================================

StockMarket.UI.Notifications = {}
StockMarket.UI.Notifications.Queue = {}

function StockMarket.UI.Notifications:Add(message, type, duration)
    local notif = {
        message = message,
        type = type or "info",
        duration = duration or 5,
        createdAt = CurTime(),
        alpha = 0
    }
    
    table.insert(self.Queue, notif)
    
    if StockMarket.Config.EnableSounds then
        surface.PlaySound("stockmarket/notification.wav")
    end
end

function StockMarket.UI.Notifications:Draw()
    local x = ScrW() - 320
    local y = 20
    local w = 300
    
    for i = #self.Queue, 1, -1 do
        local notif = self.Queue[i]
        local elapsed = CurTime() - notif.createdAt
        
        if elapsed > notif.duration then
            table.remove(self.Queue, i)
            continue
        end
        
        -- Fade in/out
        if elapsed < 0.3 then
            notif.alpha = Lerp(elapsed / 0.3, 0, 255)
        elseif elapsed > notif.duration - 0.5 then
            notif.alpha = Lerp((notif.duration - elapsed) / 0.5, 0, 255)
        else
            notif.alpha = 255
        end
        
        local h = 60
        local col = StockMarket.UI.Colors.BackgroundLight
        local accentCol = StockMarket.UI.Colors.Primary
        
        if notif.type == "success" then
            accentCol = StockMarket.UI.Colors.Success
        elseif notif.type == "error" then
            accentCol = StockMarket.UI.Colors.Danger
        elseif notif.type == "warning" then
            accentCol = StockMarket.UI.Colors.Warning
        end
        
        -- Background
        draw.RoundedBox(8, x, y, w, h, ColorAlpha(col, notif.alpha))
        draw.RoundedBox(8, x, y, 6, h, ColorAlpha(accentCol, notif.alpha))
        
        -- Text
        draw.SimpleText(notif.message, "StockMarket_TextFont", x + 20, y + h/2, 
            ColorAlpha(StockMarket.UI.Colors.TextPrimary, notif.alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        
        y = y + h + 10
    end
end

hook.Add("HUDPaint", "StockMarket_DrawNotifications", function()
    StockMarket.UI.Notifications:Draw()
end)

-- Network receivers
net.Receive("StockMarket_OrderFilled", function()
    local ticker = net.ReadString()
    local shares = net.ReadInt(32)
    local price = net.ReadFloat()
    local fee = net.ReadFloat()
    local isBuy = net.ReadBool()
    
    local action = isBuy and "Bought" or "Sold"
    local message = string.format("%s %d shares of %s @ %s%.2f", 
        action, shares, ticker, StockMarket.Config.CurrencySymbol, price)
    
    StockMarket.UI.Notifications:Add(message, "success", 6)
end)

net.Receive("StockMarket_OrderRejected", function()
    local message = net.ReadString()
    StockMarket.UI.Notifications:Add("Order rejected: " .. message, "error", 5)
end)
