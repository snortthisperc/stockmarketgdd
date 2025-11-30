-- ========================================
-- Admin Panel - Events/Triggers (Step-by-step Builder + Cards)
-- ========================================

if not CLIENT then return end

StockMarket.UI.Admin = StockMarket.UI.Admin or {}

-- Network messages are handled server-side in sv_admin_net.lua

-- Small primary button
local function SmallButton(parent, label, C, onClick)
    local b = vgui.Create("DButton", parent)
    b:SetText("")
    b:SetTall(30)
    local hover = false
    b.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, hover and C.PrimaryHover or C.Primary)
        draw.SimpleText(label, "StockMarket_ButtonFont", w/2, h/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    b.OnCursorEntered = function() hover = true end
    b.OnCursorExited  = function() hover = false end
    b.DoClick = function() if onClick then onClick() end end
    return b
end

local function WriteSaveEventPayload(payload)
    net.WriteString(payload.ticker or "")
    net.WriteString(payload.handle or "")
    net.WriteString(payload.type or "")
    net.WriteDouble(tonumber(payload.weight or 1.0) or 1.0)
    net.WriteDouble(tonumber(payload.magnitude or 0) or 0)
    net.WriteInt(tonumber(payload.duration or 60) or 60, 32)
    net.WriteInt(tonumber(payload.preAlertSeconds or 0) or 0, 32)
    net.WriteString(payload.message or "")
end

-- Subtle box container
local function Card(parent, C)
    local pnl = vgui.Create("DPanel", parent)
    pnl:Dock(TOP)
    pnl:DockMargin(0, 0, 0, 10)
    pnl:SetTall(110)
    pnl.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
    end
    return pnl
end

-- Input row helper
local function InputRow(parent, label, default, C)
    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:SetTall(40)
    row:DockMargin(0, 4, 0, 4)
    row.Paint = nil

    local lbl = vgui.Create("DLabel", row)
    lbl:Dock(LEFT)
    lbl:SetWide(200)
    lbl:SetText(label)
    lbl:SetFont("StockMarket_TextFont")
    lbl:SetTextColor(StockMarket.UI.Colors.TextSecondary)

    local ent = vgui.Create("DTextEntry", row)
    ent:Dock(FILL)
    ent:SetFont("StockMarket_TextFont")
    ent:SetText(default or "")
    ent:SetTextColor(StockMarket.UI.Colors.TextPrimary)
    ent:SetDrawBackground(true)
    ent:SetPaintBackground(true)
    ent.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, StockMarket.UI.Colors.BackgroundDark)
        draw.RoundedBox(6, 1, 1, w-2, h-2, C.Background)
        self:DrawTextEntryText(StockMarket.UI.Colors.TextPrimary, C.Primary, StockMarket.UI.Colors.TextPrimary)
    end
    return ent
end

-- Combo row helper
local function ComboRow(parent, label, choices, default, C)
    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:SetTall(40)
    row:DockMargin(0, 4, 0, 4)
    row.Paint = nil

    local lbl = vgui.Create("DLabel", row)
    lbl:Dock(LEFT)
    lbl:SetWide(200)
    lbl:SetText(label)
    lbl:SetFont("StockMarket_TextFont")
    lbl:SetTextColor(StockMarket.UI.Colors.TextSecondary)

    local cb = vgui.Create("DComboBox", row)
    cb:Dock(FILL)
    cb:SetFont("StockMarket_TextFont")
    cb:SetSortItems(false)
    cb.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, StockMarket.UI.Colors.BackgroundDark)
        draw.RoundedBox(6, 1, 1, w-2, h-2, C.Background)
    end
    for _, ch in ipairs(choices) do
        cb:AddChoice(ch, ch, ch == default)
    end
    if default then cb:SetValue(default) end
    return cb
end

-- Live preview card for event alert
local function PreviewCard(parent, C)
    local p = vgui.Create("DPanel", parent)
    p:SetTall(120)
    p:Dock(TOP)
    p:DockMargin(0, 8, 0, 8)
    p.ticker = ""
    p.message = ""
    p.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        draw.SimpleText("Preview", "StockMarket_SmallFont", 12, 8, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText("BREAKING NEWS", "StockMarket_SubtitleFont", w/2, 32, C.Primary, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.DrawText(self.message ~= "" and self.message or "Message will appear here...", "StockMarket_TextFont", 16, 60, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT)
        local tag = self.ticker ~= "" and self.ticker or "TICK"
        surface.SetFont("StockMarket_SmallFont")
        local tw, th = surface.GetTextSize(tag)
        local bx, by, bw, bh = w - (tw + 12) - 12, h - th - 16, tw + 12, th + 8
        draw.RoundedBox(6, bx, by, bw, bh, C.Primary)
        draw.SimpleText(tag, "StockMarket_SmallFont", bx + bw/2, by + bh/2, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    function p:SetData(ticker, message)
        self.ticker = ticker or ""
        self.message = message or ""
        self:InvalidateLayout(true)
    end
    return p
end

-- One event card in the list
local function EventCard(parent, ev, ticker, C)
    local row = vgui.Create("DPanel", parent)
    row:Dock(TOP)
    row:SetTall(96)
    row:DockMargin(0, 0, 0, 8)
    row.Paint = function(self, w, h)
        draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
        -- Title
        draw.SimpleText(string.format("%s  [%s]", ev.handle or "Unnamed", (ev.type or "?"):upper()), "StockMarket_TextFont", 12, 10, StockMarket.UI.Colors.TextPrimary)
        -- Details
        draw.SimpleText(
            string.format("weight %.2f | magnitude %s | duration %ds | pre %ds", ev.weight or 1.0, tostring(ev.magnitude or 0), ev.duration or 0, ev.preAlertSeconds or 0),
            "StockMarket_SmallFont", 12, 36, StockMarket.UI.Colors.TextSecondary
        )
        draw.SimpleText(ev.message or "", "StockMarket_SmallFont", 12, 58, StockMarket.UI.Colors.TextSecondary)
    end

    -- Right-side actions panel
    local right = vgui.Create("Panel", row)
    right:Dock(RIGHT)
    right:SetWide(360)

    local btnTrigger = SmallButton(right, "Trigger Now", C, function()
        net.Start("StockMarket_Admin_TriggerEvent")
        net.WriteString(ticker)
        net.WriteString(ev.handle or "")
        net.SendToServer()
    end)
    btnTrigger:Dock(RIGHT)
    btnTrigger:SetWide(110)
    btnTrigger:DockMargin(8, 8, 8, 8)

    local btnDelete = SmallButton(right, "Delete", C, function()
        Derma_Query("Delete event ".. (ev.handle or "?") .." ?", "Confirm", "Delete", function()
            net.Start("StockMarket_Admin_DeleteEvent")
            net.WriteString(ticker)
            net.WriteString(ev.handle or "")
            net.SendToServer()
        end, "Cancel")
    end)
    btnDelete:Dock(RIGHT)
    btnDelete:SetWide(90)
    btnDelete:DockMargin(0, 8, 0, 8)

    -- Quick inline edit/save (message only, on purpose to keep neat)
    local btnSave = SmallButton(right, "Save", C, function()
        -- Pop dialog for quick edits (weight/mag/dur/pre/message)
        local fr = vgui.Create("DFrame")
        fr:SetSize(520, 360); fr:Center(); fr:SetTitle("Edit Event: " .. (ev.handle or "")); fr:MakePopup()
        local inner = vgui.Create("DPanel", fr)
        inner:Dock(FILL); inner:DockMargin(10,10,10,50); inner.Paint = nil

        local eType  = ComboRow(inner, "Type", {"JUMP","DRIFT","PUMP","CRASH","CHAOS","VOLATILITY"}, (ev.type or ""):upper(), C)
        local eWeight= InputRow(inner, "Weight (e.g., 1.0)", tostring(ev.weight or 1.0), C)
        local eMag   = InputRow(inner, "Magnitude (e.g., 5 or -6)", tostring(ev.magnitude or 0), C)
        local eDur   = InputRow(inner, "Duration (seconds)", tostring(ev.duration or 60), C)
        local ePre   = InputRow(inner, "Pre-Alert (seconds)", tostring(ev.preAlertSeconds or 0), C)
        local eMsg   = InputRow(inner, "Message", ev.message or "", C)

        local save = SmallButton(fr, "Save", C, function()
            local payload = {
                ticker = ticker,
                handle = ev.handle or "",
                type = string.upper(eType:GetSelected() or eType:GetValue() or ev.type or ""),
                weight = tonumber(eWeight:GetValue()) or ev.weight or 1.0,
                magnitude = tonumber(eMag:GetValue()) or ev.magnitude or 0,
                duration = tonumber(eDur:GetValue()) or ev.duration or 60,
                preAlertSeconds = tonumber(ePre:GetValue()) or ev.preAlertSeconds or 0,
                message = eMsg:GetValue() or ev.message or ""
            }
            net.Start("StockMarket_Admin_SaveEvent")
            net.WriteTable(payload)
            net.SendToServer()
            fr:Close()
        end)
        save:Dock(BOTTOM); save:DockMargin(10,0,10,10); save:SetTall(36)
    end)
    btnSave:Dock(RIGHT)
    btnSave:SetWide(80)
    btnSave:DockMargin(0, 8, 0, 8)

    -- Schedule button
    local btnSchedule = SmallButton(row, "Schedule…", C, function()
        -- Simple scheduler: pick relative seconds (safe for GMod UI)
        local fr = vgui.Create("DFrame")
        fr:SetSize(380, 170); fr:Center(); fr:SetTitle("Schedule Event"); fr:MakePopup()
        local inner = vgui.Create("DPanel", fr)
        inner:Dock(FILL); inner:DockMargin(10,10,10,50); inner.Paint = nil

        local seconds = InputRow(inner, "Seconds from now", "60", C)

        local sBtn = SmallButton(fr, "Schedule", C, function()
            local s = math.max(0, math.floor(tonumber(seconds:GetValue()) or 0))
            if s == 0 then
                StockMarket.UI.Lib:Notify("Enter a number > 0", "warning")
                return
            end
            -- Client-side schedule via timer; at fire time, send trigger
            timer.Simple(s, function()
                net.Start("StockMarket_Admin_TriggerEvent")
                net.WriteString(ticker)
                net.WriteString(ev.handle or "")
                net.SendToServer()
            end)
            StockMarket.UI.Lib:Notify("Event scheduled in " .. s .. "s", "success")
            fr:Close()
        end)
        sBtn:Dock(BOTTOM); sBtn:DockMargin(10,0,10,10); sBtn:SetTall(36)
    end)
    btnSchedule:Dock(RIGHT)
    btnSchedule:SetWide(110)
    btnSchedule:DockMargin(0, 8, 8, 8)

    return row
end

function StockMarket.UI.Admin.Events(content, C)
    -- Header
    local header = vgui.Create("DPanel", content)
    header:Dock(TOP)
    header:SetTall(56)
    header:DockMargin(0,0,0,8)
    header.Paint = function(self,w,h)
        draw.RoundedBox(8,0,0,w,h,C.BackgroundLight)
        draw.SimpleText("Event & Trigger Manager", "StockMarket_SubtitleFont", 12, h/2, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    -- Builder container (left form + right preview)
    local builder = vgui.Create("DPanel", content)
    builder:Dock(TOP)
    builder:SetTall(300)
    builder:DockMargin(0, 0, 0, 12)
    builder.Paint = nil

    local left = vgui.Create("DPanel", builder)
    left:Dock(LEFT)
    left:SetWide(math.floor(content:GetWide() * 0.55))
    left:DockMargin(0,0,12,0)
    left.Paint = function(self,w,h) draw.RoundedBox(8,0,0,w,h,C.BackgroundLight) end
    left:DockPadding(12,10,12,10)

    local right = vgui.Create("DPanel", builder)
    right:Dock(FILL)
    right.Paint = function(self,w,h) draw.RoundedBox(8,0,0,w,h,C.BackgroundLight) end
    right:DockPadding(12,10,12,10)

    -- Left: step-by-step fields
    local tickerEntry = InputRow(left, "Ticker (e.g., EGS)", "", C)
    local typeCombo   = ComboRow(left, "Type", {"JUMP","DRIFT","PUMP","CRASH","CHAOS","VOLATILITY"}, "PUMP", C)
    local weightEnt   = InputRow(left, "Weight (0.1-5.0)", "1.0", C)
    local magEnt      = InputRow(left, "Magnitude (e.g., 4 or -6)", "4", C)
    local durEnt      = InputRow(left, "Duration (seconds)", "300", C)
    local preEnt      = InputRow(left, "Pre-Alert (seconds)", "20", C)
    local msgEnt      = InputRow(left, "Message", "Event announcement here...", C)

    -- Right: live preview
    local preview = PreviewCard(right, C)

    local function updatePreview()
        preview:SetData(tickerEntry:GetValue() or "", msgEnt:GetValue() or "")
    end
    tickerEntry.OnChange = updatePreview
    msgEnt.OnChange = updatePreview
    timer.Simple(0, updatePreview)

    -- Builder actions
    local actions = vgui.Create("DPanel", left)
    actions:Dock(BOTTOM)
    actions:SetTall(40)
    actions.Paint = nil

    local btnSave = SmallButton(actions, "Save Event", C, function()
        local payload = {
            ticker = (tickerEntry:GetValue() or ""):upper(),
            handle = string.gsub(string.upper((typeCombo:GetSelected() or typeCombo:GetValue() or "EVENT") .. "_" .. math.random(100,999)), "%s+", "_"),
            type = string.upper(typeCombo:GetSelected() or typeCombo:GetValue() or "PUMP"),
            weight = tonumber(weightEnt:GetValue()) or 1.0,
            magnitude = tonumber(magEnt:GetValue()) or 0,
            duration = tonumber(durEnt:GetValue()) or 60,
            preAlertSeconds = tonumber(preEnt:GetValue()) or 0,
            message = msgEnt:GetValue() or ""
        }
        if payload.ticker == "" then
            StockMarket.UI.Lib:Notify("Please enter a ticker.", "warning")
            return
        end
        net.Start("StockMarket_Admin_SaveEvent")
        net.WriteTable(payload)
        net.SendToServer()
        StockMarket.UI.Lib:Notify("Event saved for "..payload.ticker, "success")
    end)
    btnSave:Dock(LEFT); btnSave:SetWide(140)

    local btnTrigger = SmallButton(actions, "Trigger Now", C, function()
        local ticker = (tickerEntry:GetValue() or ""):upper()
        if ticker == "" then
            StockMarket.UI.Lib:Notify("Please enter a ticker.", "warning")
            return
        end
        -- Save lightweight temp (so it exists) then trigger by handle
        local handle = "ADMIN_QUICK_" .. math.random(100,999)
        local payload = {
            ticker = ticker,
            handle = handle,
            type = string.upper(typeCombo:GetSelected() or typeCombo:GetValue() or "PUMP"),
            weight = tonumber(weightEnt:GetValue()) or 1.0,
            magnitude = tonumber(magEnt:GetValue()) or 0,
            duration = tonumber(durEnt:GetValue()) or 60,
            preAlertSeconds = tonumber(preEnt:GetValue()) or 0,
            message = msgEnt:GetValue() or ""
        }
        net.Start("StockMarket_Admin_SaveEvent")
        net.WriteTable(payload)
        net.SendToServer()

        timer.Simple(0.05, function()
            net.Start("StockMarket_Admin_TriggerEvent")
            net.WriteString(ticker)
            net.WriteString(handle)
            net.SendToServer()
        end)
    end)
    btnTrigger:Dock(LEFT); btnTrigger:DockMargin(8,0,0,0); btnTrigger:SetWide(140)

    -- Divider
    local divider = vgui.Create("DPanel", content)
    divider:Dock(TOP)
    divider:SetTall(40)
    divider:DockMargin(0, 0, 0, 6)
    divider.Paint = function(self,w,h)
        draw.SimpleText("Existing Events", "StockMarket_SubtitleFont", 0, h-24, StockMarket.UI.Colors.TextPrimary, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        surface.SetDrawColor(StockMarket.UI.Colors.Border)
        surface.DrawLine(0, h-2, w, h-2)
    end

    -- Filter/load bar
    local bar = vgui.Create("DPanel", content)
    bar:Dock(TOP); bar:SetTall(40); bar:DockMargin(0,0,0,8); bar.Paint = nil

    local filterTicker = vgui.Create("DTextEntry", bar)
    filterTicker:Dock(LEFT); filterTicker:SetWide(180); filterTicker:SetFont("StockMarket_TextFont")
    filterTicker:SetText("Ticker (e.g., EGS)")
    filterTicker:SetTextColor(StockMarket.UI.Colors.TextPrimary)
    filterTicker.Paint = function(self,w,h)
        draw.RoundedBox(6, 0, 0, w, h, StockMarket.UI.Colors.BackgroundDark)
        draw.RoundedBox(6, 1, 1, w-2, h-2, C.Background)
        self:DrawTextEntryText(StockMarket.UI.Colors.TextPrimary, C.Primary, StockMarket.UI.Colors.TextPrimary)
    end

    local btnLoad = SmallButton(bar, "Load Events", C, function()
        local t = (filterTicker:GetValue() or ""):upper()
        if t == "" then
            StockMarket.UI.Lib:Notify("Enter a ticker to load.", "warning")
            return
        end
        net.Start("StockMarket_Admin_GetEvents")
        net.WriteString(t)
        net.SendToServer()
        bar._lastTicker = t
    end)
    btnLoad:Dock(LEFT); btnLoad:SetWide(120); btnLoad:DockMargin(8,0,0,0)

    -- Event cards list
    local list = vgui.Create("DScrollPanel", content)
    list:Dock(FILL)

    net.Receive("StockMarket_Admin_GetEvents", function()
        local count = net.ReadUInt(16) or 0
        local data = {}

        for i = 1, count do
            local ev = {
                handle = net.ReadString(),
                type   = net.ReadString(),
                weight = net.ReadDouble(),
                magnitude = net.ReadDouble(),
                duration = net.ReadInt(32),
                preAlertSeconds = net.ReadInt(32),
                message = net.ReadString()
            }
            data[i] = ev
        end

        list:Clear()
        if count == 0 then
            local empty = vgui.Create("DPanel", list)
            empty:Dock(TOP); empty:SetTall(120); empty:DockMargin(0,10,0,0)
            empty.Paint = function(self, w, h)
                draw.RoundedBox(8, 0, 0, w, h, C.BackgroundLight)
                draw.SimpleText("No events found for this ticker.", "StockMarket_TextFont", w/2, h/2 - 8, StockMarket.UI.Colors.TextMuted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("Create a new one above or load a different ticker.", "StockMarket_SmallFont", w/2, h/2 + 16, StockMarket.UI.Colors.TextSecondary, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            return
        end

        for _, ev in ipairs(data) do
            EventCard(list, ev, bar._lastTicker or "", C)
        end
    end)
end
