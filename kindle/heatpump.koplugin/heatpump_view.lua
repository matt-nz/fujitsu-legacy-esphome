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
    { id = "cool", label = "COOL", icon = "cool" },
    { id = "fan_only", label = "FAN", icon = "fan" },
    { id = "heat", label = "HEAT", icon = "heat" },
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

local function split_widths(total, count, gap)
    local usable = total - (gap * (count - 1))
    local base = math.floor(usable / count)
    local rem = usable - (base * count)
    local widths = {}
    for i = 1, count do
        widths[i] = base + ((i > count - rem) and 1 or 0)
    end
    return widths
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
                -- Always draw the black artwork. Selected buttons invert the
                -- flattened icon so the glyph stays visible on a black fill.
                -- White "-on" SVGs flatten onto white and become a blank square.
                file = icon_file(self.icon, false),
                width = self.icon_size or 42,
                height = self.icon_size or 42,
                invert = self.selected and true or false,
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
        width = self.width,
        height = self.height,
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
    if self.on_activity then
        self.on_activity()
    end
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
    self.outdoor = nil
    self.running = nil
    self.status = "Connecting..."
    self:build()
end

function HeatpumpView:note_activity()
    if self.on_activity then
        self.on_activity()
    end
end

function HeatpumpView:button(opts)
    opts.on_activity = function()
        self:note_activity()
    end
    return KioskButton:new(opts)
end

function HeatpumpView:label(text, width)
    return LeftContainer:new{
        dimen = Geom:new{ w = width, h = 34 },
        TextWidget:new{
            text = text,
            face = face(22),
            bold = true,
        },
    }
end

function HeatpumpView:row(buttons, widths, gap)
    local row = HorizontalGroup:new{ align = "center" }
    for i, button in ipairs(buttons) do
        table.insert(row, button)
        if i < #buttons then
            table.insert(row, HorizontalSpan:new{ width = gap })
        end
    end
    return row
end

function HeatpumpView:info_tile(text, width, height, font_size)
    return FrameContainer:new{
        background = WHITE,
        color = BLACK,
        bordersize = 4,
        padding = 8,
        margin = 0,
        width = width,
        height = height,
        CenterContainer:new{
            dimen = Geom:new{
                w = width - 24,
                h = height - 24,
            },
            TextWidget:new{
                text = text,
                face = face(font_size or 72),
                bold = true,
            },
        },
    }
end

function HeatpumpView:header_text()
    local parts = { "HEAT PUMP" }
    if self.room then
        table.insert(parts, string.format("Room  %.1f°", self.room))
    else
        table.insert(parts, "Room  --")
    end
    if type(self.outdoor) == "number" then
        table.insert(parts, string.format("Out  %.1f°", self.outdoor))
    end
    if self.running == true then
        table.insert(parts, "Running")
    elseif self.running == false then
        table.insert(parts, "Idle")
    end
    return table.concat(parts, "    ")
end

function HeatpumpView:build()
    local width = Screen:getWidth()
    local height = Screen:getHeight()
    local margin = 32
    local gap = 16
    local inner_w = width - (margin * 2)
    local inner_h = height - (margin * 2)
    local header_h = 68
    local footer_h = 36
    local label_h = 34
    local label_gap = 8
    local section_gap = 18
    local leftover = inner_h - header_h - footer_h - gap - ((label_h + label_gap) * 3) - (section_gap * 2)
    if leftover < 360 then
        leftover = 360
    end
    local mode_h = math.floor(leftover * 0.34)
    local fan_h = math.floor(leftover * 0.28)
    local target_h = leftover - mode_h - fan_h

    self.dimen = Geom:new{ x = 0, y = 0, w = width, h = height }
    self.ges_events = {
        TapActivity = {
            GestureRange:new{
                ges = "tap",
                range = self.dimen,
            },
        },
    }

    local header = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = inner_w - 72, h = header_h },
            TextWidget:new{
                text = self:header_text(),
                face = face(28),
                bold = true,
            },
        },
        RightContainer:new{
            dimen = Geom:new{ w = 72, h = header_h },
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

    local mode_widths = split_widths(inner_w, #MODE_BUTTONS, gap)
    local mode_buttons = {}
    for i, item in ipairs(MODE_BUTTONS) do
        table.insert(mode_buttons, self:button{
            text = item.label,
            icon = item.icon,
            icon_size = 44,
            font_size = 22,
            width = mode_widths[i],
            height = mode_h,
            selected = self.mode == item.id,
            callback = function()
                if self.on_mode then self.on_mode(item.id) end
            end,
        })
    end

    local fan_widths = split_widths(inner_w, #FAN_BUTTONS, gap)
    local fan_buttons = {}
    for i, item in ipairs(FAN_BUTTONS) do
        table.insert(fan_buttons, self:button{
            text = item.label,
            font_size = 28,
            width = fan_widths[i],
            height = fan_h,
            selected = self.fan == item.id,
            callback = function()
                if self.on_fan then self.on_fan(item.id) end
            end,
        })
    end

    local target_widths = split_widths(inner_w, 4, gap)
    local target_row = HorizontalGroup:new{
        align = "center",
        self:button{
            text = "−",
            width = target_widths[1],
            height = target_h,
            font_size = 64,
            callback = function()
                if self.on_temp then self.on_temp(-1) end
            end,
        },
        HorizontalSpan:new{ width = gap },
        self:info_tile(string.format("%d°", self.target), target_widths[2], target_h, 84),
        HorizontalSpan:new{ width = gap },
        self:button{
            text = "+",
            width = target_widths[3],
            height = target_h,
            font_size = 64,
            callback = function()
                if self.on_temp then self.on_temp(1) end
            end,
        },
        HorizontalSpan:new{ width = gap },
        self:button{
            text = "ECO",
            icon = "eco",
            icon_size = 40,
            width = target_widths[4],
            height = target_h,
            font_size = 24,
            selected = self.preset == "eco",
            callback = function()
                if self.on_eco then self.on_eco() end
            end,
        },
    }

    local status_text = self.status or ""
    local body = VerticalGroup:new{
        align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = inner_w, h = header_h }, header },
        VerticalSpan:new{ width = gap },
        self:label("MODE", inner_w),
        VerticalSpan:new{ width = label_gap },
        self:row(mode_buttons, mode_widths, gap),
        VerticalSpan:new{ width = section_gap },
        self:label("FAN SPEED", inner_w),
        VerticalSpan:new{ width = label_gap },
        self:row(fan_buttons, fan_widths, gap),
        VerticalSpan:new{ width = section_gap },
        self:label("TARGET", inner_w),
        VerticalSpan:new{ width = label_gap },
        target_row,
        CenterContainer:new{
            dimen = Geom:new{ w = inner_w, h = footer_h },
            TextWidget:new{
                text = status_text,
                face = face(20),
                bold = true,
            },
        },
    }

    if self[1] and self[1].free then
        self[1]:free()
    end

    -- Size the inner body to the screen minus margins, then let FrameContainer
    -- add the same padding on every side. A full-screen child plus padding
    -- previously overflowed and clipped the right edge.
    self[1] = FrameContainer:new{
        background = WHITE,
        bordersize = 0,
        padding = margin,
        margin = 0,
        CenterContainer:new{
            dimen = Geom:new{ w = inner_w, h = inner_h },
            body,
        },
    }
end

function HeatpumpView:onTapActivity()
    self:note_activity()
    return true
end

function HeatpumpView:apply_state(state)
    state = state or {}
    self.mode = tostring(state.mode or self.mode or "off"):lower()
    self.fan = tostring(state.fan or self.fan or "auto"):lower()
    self.preset = tostring(state.preset or self.preset or "none"):lower()
    if type(state.target) == "number" then
        self.target = math.floor(state.target + 0.5)
    end
    if state.room ~= nil then
        self.room = state.room
    end
    if state.outdoor ~= nil then
        self.outdoor = state.outdoor
    end
    if state.running ~= nil then
        self.running = state.running
    end
    if state.status ~= nil then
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
