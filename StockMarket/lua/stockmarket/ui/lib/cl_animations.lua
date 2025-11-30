-- ========================================
-- Animation Helpers
-- ========================================

StockMarket.UI.Animations = {}

function StockMarket.UI.Animations:Lerp(panel, property, target, duration, callback)
    local start = panel[property]
    local startTime = CurTime()
    
    local think = "SM_Anim_" .. property .. "_" .. math.random(1000, 9999)
    panel[think] = function(self)
        local elapsed = CurTime() - startTime
        local progress = math.min(elapsed / duration, 1)
        
        -- Easing function (easeOutCubic)
        local eased = 1 - math.pow(1 - progress, 3)
        
        self[property] = Lerp(eased, start, target)
        
        if progress >= 1 then
            self[think] = nil
            if callback then callback() end
        end
    end
end

function StockMarket.UI.Animations:FadeIn(panel, duration)
    panel:SetAlpha(0)
    self:Lerp(panel, "_alpha", 255, duration or 0.3)
end

function StockMarket.UI.Animations:SlideIn(panel, direction, duration)
    local x, y = panel:GetPos()
    local w, h = panel:GetSize()
    
    if direction == "left" then
        panel:SetPos(-w, y)
        self:Lerp(panel, "x", x, duration or 0.3)
    elseif direction == "right" then
        panel:SetPos(ScrW(), y)
        self:Lerp(panel, "x", x, duration or 0.3)
    elseif direction == "top" then
        panel:SetPos(x, -h)
        self:Lerp(panel, "y", y, duration or 0.3)
    elseif direction == "bottom" then
        panel:SetPos(x, ScrH())
        self:Lerp(panel, "y", y, duration or 0.3)
    end
end
