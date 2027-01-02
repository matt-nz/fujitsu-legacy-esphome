--[[--
Fullscreen landscape heat-pump panel.
Designed for a Paperwhite 3 in landscape: 1448 x 1072.
]]

local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local Screen = Device.screen

local WHITE = Blitbuffer.COLOR_WHITE

local MODE_BUTTONS = {
    { id = "off", label = "OFF" },
    { id = "auto", label = "AUTO" },
    { id = "heat", label = "HEAT" },
    { id = "cool", label = "COOL" },
    { id = "fan_only", label = "FAN" },
}

local FAN_BUTTONS = {
    { id = "auto", label = "AUTO" },
    { id = "low", label = "LOW" },
    { id = "medium", label = "MED" },
    { id = "high", label = "HIGH" },
}

local HeatpumpView = InputContainer:extend{
    covers_fullscreen = true,
    name = "heatpump_view",
}

local function face(size)
    return Font:getFace("cfont", size)
end

function HeatpumpView:init()
    self.mode = "off"
    self.fan = "auto"
    self.preset = "none"
    self.target = 23
    self.room = nil
    self.status = "Connecting..."
    self:build()
end

function HeatpumpView:button(label, width, height, selected, callback)
    return Button:new{
        text = selected and (label .. " *") or label,
        width = width,
        height = height,
        bordersize = selected and 6 or 3,
        text_font_face = "cfont",
        text_font_size = 22,
        text_font_bold = true,
        callback = callback,
        show_parent = self,
    }
end

function HeatpumpView:row(buttons, width, height, gap)
    local group = HorizontalGroup:new{ align = "center" }
    for i, button in ipairs(buttons) do
        table.insert(group, button)
        if i < #buttons then
            table.insert(group, HorizontalSpan:new{ width = gap })
        end
    end
    return CenterContainer:new{
        dimen = Geom:new{ w = width, h = height },
        group,
    }
end

function HeatpumpView:build()
    local width = Screen:getWidth()
    local height = Screen:getHeight()
    local margin = 24
    local gap = 16
    local inner = width - (margin * 2)
    local header_h = 80
    local target_h = 200
    local temp_h = 160
    local mode_h = 120
    local fan_h = 120
    local extra_h = 110
    local status_h = 56

    local room_text = self.room and string.format("Room %.1f C", self.room) or "Room --"
    local header = HorizontalGroup:new{
        align = "center",
        TextWidget:new{
            text = "FUJITSU HEAT PUMP",
            face = face(28),
            bold = true,
        },
        HorizontalSpan:new{ width = 36 },
        TextWidget:new{
            text = string.format("Mode %s", string.upper(self.mode == "fan_only" and "fan" or self.mode)),
            face = face(24),
            bold = true,
        },
        HorizontalSpan:new{ width = 36 },
        TextWidget:new{
            text = room_text,
            face = face(24),
            bold = true,
        },
        HorizontalSpan:new{ width = 36 },
        self:button("CLOSE", 160, 56, false, function()
            UIManager:close(self)
        end),
    }

    local target = TextWidget:new{
        text = string.format("%d C", self.target),
        face = face(96),
        bold = true,
    }

    local temp_w = math.floor((inner - gap) / 2)
    local temp_row = self:row({
        self:button("- 1", temp_w, temp_h - 16, false, function()
            if self.on_temp then self.on_temp(-1) end
        end),
        self:button("+ 1", temp_w, temp_h - 16, false, function()
            if self.on_temp then self.on_temp(1) end
        end),
    }, inner, temp_h, gap)

    local mode_w = math.floor((inner - gap * 4) / 5)
    local mode_buttons = {}
    for _, item in ipairs(MODE_BUTTONS) do
        table.insert(mode_buttons, self:button(item.label, mode_w, mode_h - 16, self.mode == item.id, function()
            if self.on_mode then self.on_mode(item.id) end
        end))
    end

    local fan_w = math.floor((inner - gap * 3) / 4)
    local fan_buttons = {}
    for _, item in ipairs(FAN_BUTTONS) do
        table.insert(fan_buttons, self:button(item.label, fan_w, fan_h - 16, self.fan == item.id, function()
            if self.on_fan then self.on_fan(item.id) end
        end))
    end

    local extra_w = math.floor((inner - gap) / 2)
    local extra_row = self:row({
        self:button("ECO", extra_w, extra_h - 16, self.preset == "eco", function()
            if self.on_eco then self.on_eco() end
        end),
        self:button("REFRESH", extra_w, extra_h - 16, false, function()
            if self.on_refresh then self.on_refresh() end
        end),
    }, inner, extra_h, gap)

    local status = TextWidget:new{
        text = self.status or "",
        face = face(20),
        bold = true,
    }

    local body = VerticalGroup:new{
        align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = inner, h = header_h }, header },
        CenterContainer:new{ dimen = Geom:new{ w = inner, h = target_h }, target },
        temp_row,
        self:row(mode_buttons, inner, mode_h, gap),
        self:row(fan_buttons, inner, fan_h, gap),
        extra_row,
        CenterContainer:new{ dimen = Geom:new{ w = inner, h = status_h }, status },
    }

    if self[1] and self[1].free then
        self[1]:free()
    end

    self[1] = FrameContainer:new{
        background = WHITE,
        bordersize = 0,
        padding = margin,
        CenterContainer:new{
            dimen = Geom:new{ w = width, h = height },
            body,
        },
    }
    self.dimen = Geom:new{ x = 0, y = 0, w = width, h = height }
end

function HeatpumpView:apply_state(state)
    state = state or {}
    self.mode = tostring(state.mode or self.mode or "off"):lower()
    self.fan = tostring(state.fan or self.fan or "auto"):lower()
    self.preset = tostring(state.preset or self.preset or "none"):lower()
    if type(state.target) == "number" then
        self.target = math.floor(state.target + 0.5)
    end
    self.room = state.room
    if state.status then
        self.status = state.status
    end
    self:build()
    UIManager:setDirty(self, "ui")
end

function HeatpumpView:set_status(text)
    self.status = text
    self:build()
    UIManager:setDirty(self, "ui")
end

function HeatpumpView:onCloseWidget()
    if self.on_closed then
        self.on_closed()
    end
end

return HeatpumpView
