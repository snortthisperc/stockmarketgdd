-- ========================================
-- Chat Commands
-- ========================================

if CLIENT then
    hook.Add("OnPlayerChat", "StockMarket_Commands", function(ply, text)
        if not IsValid(ply) or ply ~= LocalPlayer() then return end
        
        text = string.lower(string.Trim(text))
        
        if text == "!stocks" or text == "/stocks" then
            StockMarket.UI.OpenMainFrame()
            return true
        end
        
        if text == "!portfolio" or text == "/portfolio" then
            StockMarket.UI.OpenMainFrame()
            timer.Simple(0.1, function()
                -- Switch to portfolio tab
                if IsValid(StockMarket.UI.MainFrame) then
                    -- Trigger portfolio view
                end
            end)
            return true
        end
        
        if string.StartWith(text, "!stock ") or string.StartWith(text, "/stock ") then
            local ticker = string.upper(string.Trim(string.sub(text, 8)))
            StockMarket.UI.OpenTickerView(ticker)
            return true
        end
    end)

    hook.Add("PlayerSay", "StockMarket_AdminPanelCommand", function(ply, text)
        if string.lower(text) == "!smadmin" or string.lower(text) == "/smadmin" then
            if ply:IsSuperAdmin() then
                ply:ConCommand("sm_admin")
            else
                ply:ChatPrint("[StockMarket] Superadmin only.")
            end
            return ""
        end
    end)   
end

