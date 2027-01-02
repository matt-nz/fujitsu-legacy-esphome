--[[--
Fullscreen landscape heat-pump kiosk panel.
Designed for a Paperwhite 3 in landscape: 1448 x 1072.
]]

local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local IconWidget = require("ui/widget/iconwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local RightContainer = require("ui/widget/container/rightcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Screen = Device.screen

local BLACK = Blitbuffer.COLOR_BLACK
local WHITE = Blitbuffer.COLOR_WHITE

local MODE_BUTTONS = {
    { id = "off", label = "OFF", icon = "off" },
    { id = "auto", label = "AUTO", icon = "auto" },
    { id = "heat", label = "HEAT", icon = "heat" },
    { id = "cool", label = "COOL", icon = "cool" },
    { id = "fan_only", label = "FAN", icon = "fan" },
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

local KioskButton = InputContainer:extend{}

local function face(size)
    return Font:getFace("cfont", size)
end

local PLUGIN_DIR = ((debug.getinfo(1, "S").source or ""):match("^@(.+)/[^/]+$"))
    or "/mnt/us/koreader/plugins/heatpump.koplugin"

local function icon_file(name, selected)
    local suffix = selected and "-on" or ""
    return PLUGIN_DIR .. "/icons/" .. name .. suffix .. ".svg"
end

function KioskButton:init()
    self.width = self.width or 120
    self.height = self.height or 80
    self.dimen = Geom:new{ w = self.width, h = self.height }
    if self.callback then
        self.ges_events = {
            TapSelect = {
                GestureRange:new{
                    ges = "tap",
                    range = self.dimen,
                },
            },
        }
    end

    local fg = self.selected and WHITE or BLACK
    local bg = self.selected and BLACK or WHITE
    local bordersize = 4
    local padding = 8
    local inner_w = self.width - (padding * 2) - (bordersize * 2)
    local inner_h = self.height - (padding * 2) - (bordersize * 2)
    local content
    if self.icon then
        content = VerticalGroup:new{
            align = "center",
            IconWidget:new{
                file = icon_file(self.icon, self.selected),
                width = self.icon_size or 42,
                height = self.icon_size or 42,
            },
            VerticalSpan:new{ width = 6 },
            TextWidget:new{
                text = self.text,
                face = face(self.font_size or 22),
                bold = true,
                fgcolor = fg,
            },
        }
    else
        content = TextWidget:new{
            text = self.text,
            face = face(self.font_size or 28),
            bold = true,
            fgcolor = fg,
        }
    end

    self[1] = FrameContainer:new{
        background = bg,
        color = BLACK,
        bordersize = bordersize,
        padding = padding,
        margin = 0,
        CenterContainer:new{
            dimen = Geom:new{
                w = inner_w,
                h = inner_h,
            },
            content,
        },
    }
end

function KioskButton:onTapSelect()
    if self.callback then
        self.callback()
    end
    return true
end

function KioskButton:paintTo(bb, x, y)
    self.dimen.x = x
    self.dimen.y = y
    InputContainer.paintTo(self, bb, x, y)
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

function HeatpumpView:button(opts)
    return KioskButton:new(opts)
end

function HeatpumpView:label(text, width)
    return LeftContainer:new{
        dimen = Geom:new{ w = width, h = 36 },
        TextWidget:new{
            text = text,
            face = face(22),
            bold = true,
        },
    }
end

function HeatpumpView:grid(buttons, columns, gap)
    local rows = VerticalGroup:new{ align = "center" }
    local row
    for i, button in ipairs(buttons) do
        if (i - 1) % columns == 0 then
            if row then
                table.insert(rows, row)
                table.insert(rows, VerticalSpan:new{ width = gap })
            end
            row = HorizontalGroup:new{ align = "center" }
        end
        table.insert(row, button)
        if i % columns ~= 0 and i < #buttons then
            table.insert(row, HorizontalSpan:new{ width = gap })
        end
    end
    if row then
        table.insert(rows, row)
    end
    return rows
end

function HeatpumpView:build()
    local width = Screen:getWidth()
    local height = Screen:getHeight()
    local margin = 20
    local gap = 14
    local inner = width - (margin * 2)
    local header_h = 64
    local footer_h = 40
    local body_h = height - (margin * 2) - header_h - footer_h - gap
    local left_w = math.floor(inner * 0.40)
    local right_w = inner - left_w - gap

    local room_text = self.room and string.format("Room  %.1f°", self.room) or "Room  --"
    local header = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = math.floor(inner * 0.55), h = header_h },
            HorizontalGroup:new{
                align = "center",
                TextWidget:new{
                    text = "HEAT PUMP",
                    face = face(32),
                    bold = true,
                },
                HorizontalSpan:new{ width = 28 },
                TextWidget:new{
                    text = room_text,
                    face = face(26),
                    bold = true,
                },
            },
        },
        RightContainer:new{
            dimen = Geom:new{ w = inner - math.floor(inner * 0.55), h = header_h },
            self:button{
                text = "×",
                width = 56,
                height = 56,
                font_size = 32,
                selected = false,
                callback = function()
                    UIManager:close(self)
                end,
            },
        },
    }

    local target = TextWidget:new{
        text = string.format("%d°", self.target),
        face = face(108),
        bold = true,
    }
    local target_caption = TextWidget:new{
        text = "TARGET",
        face = face(20),
        bold = true,
    }

    local temp_w = math.floor((left_w - gap) / 2)
    local temp_row = HorizontalGroup:new{
        align = "center",
        self:button{
            text = "−",
            width = temp_w,
            height = 120,
            font_size = 56,
            callback = function()
                if self.on_temp then self.on_temp(-1) end
            end,
        },
        HorizontalSpan:new{ width = gap },
        self:button{
            text = "+",
            width = temp_w,
            height = 120,
            font_size = 56,
            callback = function()
                if self.on_temp then self.on_temp(1) end
            end,
        },
    }

    local eco = self:button{
        text = "ECO",
        icon = "eco",
        icon_size = 36,
        width = left_w,
        height = 92,
        font_size = 22,
        selected = self.preset == "eco",
        callback = function()
            if self.on_eco then self.on_eco() end
        end,
    }

    local left = VerticalGroup:new{
        align = "center",
        target_caption,
        VerticalSpan:new{ width = 8 },
        CenterContainer:new{
            dimen = Geom:new{ w = left_w, h = 150 },
            target,
        },
        temp_row,
        VerticalSpan:new{ width = 18 },
        eco,
    }

    local mode_w = math.floor((right_w - gap * 2) / 3)
    local fan_w = math.floor((right_w - gap) / 2)
    local mode_buttons = {}
    for _, item in ipairs(MODE_BUTTONS) do
        table.insert(mode_buttons, self:button{
            text = item.label,
            icon = item.icon,
            icon_size = 40,
            font_size = 20,
            width = mode_w,
            height = 118,
            selected = self.mode == item.id,
            callback = function()
                if self.on_mode then self.on_mode(item.id) end
            end,
        })
    end

    local fan_buttons = {}
    for _, item in ipairs(FAN_BUTTONS) do
        table.insert(fan_buttons, self:button{
            text = item.label,
            font_size = 24,
            width = fan_w,
            height = 92,
            selected = self.fan == item.id,
            callback = function()
                if self.on_fan then self.on_fan(item.id) end
            end,
        })
    end

    local right = VerticalGroup:new{
        align = "left",
        self:label("MODE", right_w),
        VerticalSpan:new{ width = 8 },
        self:grid(mode_buttons, 3, gap),
        VerticalSpan:new{ width = 20 },
        self:label("FAN SPEED", right_w),
        VerticalSpan:new{ width = 8 },
        self:grid(fan_buttons, 2, gap),
    }

    local columns = HorizontalGroup:new{
        align = "top",
        CenterContainer:new{
            dimen = Geom:new{ w = left_w, h = body_h },
            left,
        },
        HorizontalSpan:new{ width = gap },
        CenterContainer:new{
            dimen = Geom:new{ w = right_w, h = body_h },
            right,
        },
    }

    local status = TextWidget:new{
        text = self.status or "",
        face = face(20),
        bold = true,
    }

    local body = VerticalGroup:new{
        align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = inner, h = header_h }, header },
        VerticalSpan:new{ width = gap },
        columns,
        CenterContainer:new{ dimen = Geom:new{ w = inner, h = footer_h }, status },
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
