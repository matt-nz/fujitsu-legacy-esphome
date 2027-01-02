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
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Screen = Device.screen

local BLACK = Blitbuffer.COLOR_BLACK
local WHITE = Blitbuffer.COLOR_WHITE
local GRAY = Blitbuffer.COLOR_GRAY
local DARK_GRAY = Blitbuffer.COLOR_DARK_GRAY

local MODE_BUTTONS = {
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
    local border = BLACK
    if self.muted then
        if self.selected then
            fg = WHITE
            bg = DARK_GRAY
            border = DARK_GRAY
        else
            fg = DARK_GRAY
            bg = WHITE
            border = GRAY
        end
    end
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
        color = border,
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

local TitleHold = InputContainer:extend{}

function TitleHold:init()
    self.width = self.width or 240
    self.height = self.height or 56
    self.dimen = Geom:new{ w = self.width, h = self.height }
    self.ges_events = {
        HoldExit = {
            GestureRange:new{
                ges = "hold",
                range = self.dimen,
            },
        },
        TapTitle = {
            GestureRange:new{
                ges = "tap",
                range = self.dimen,
            },
        },
    }
    self[1] = LeftContainer:new{
        dimen = Geom:new{ w = self.width, h = self.height },
        TextWidget:new{
            text = "HEAT PUMP",
            face = face(28),
            bold = true,
        },
    }
end

function TitleHold:onTapTitle()
    if self.on_activity then
        self.on_activity()
    end
    return true
end

function TitleHold:onHoldExit()
    if self.on_activity then
        self.on_activity()
    end
    if self.callback then
        self.callback()
    end
    return true
end

function TitleHold:paintTo(bb, x, y)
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

function HeatpumpView:header_labels()
    local labels = {}
    if self.room then
        table.insert(labels, string.format("Room  %.1f°", self.room))
    else
        table.insert(labels, "Room  --")
    end
    if type(self.outdoor) == "number" then
        table.insert(labels, string.format("Out  %.1f°", self.outdoor))
    end
    if self.running == true then
        table.insert(labels, "Running")
    elseif self.running == false then
        table.insert(labels, "Idle")
    end
    return labels
end

local function bold_text(text, size)
    return TextWidget:new{
        text = text,
        face = face(size),
        bold = true,
    }
end

function HeatpumpView:build()
    local width = Screen:getWidth()
    local height = Screen:getHeight()
    local margin = 32
    local gap = 16
    local col_gap = 24
    local inner_w = width - (margin * 2)
    local inner_h = height - (margin * 2)
    local header_h = 68
    local footer_h = 36
    local label_h = 34
    local label_gap = 8
    local section_gap = 18
    local left_w = 500
    local right_w = inner_w - left_w - col_gap
    local body_h = inner_h - header_h - footer_h - gap
    local mode_h = 248
    local fan_h = 108
    local target_h = 168
    local temp_h = 120
    local eco_h = 84
    local off_h = 108
    local left_primary = label_h + label_gap + target_h + section_gap + temp_h
    local right_primary = label_h + label_gap + mode_h
    local primary_h = math.max(left_primary, right_primary)
    local bottom_h = eco_h + section_gap + off_h
    local free_h = math.max(0, body_h - primary_h - bottom_h)
    local top_space = math.floor(free_h * 0.42)
    local left_mid_space = body_h - top_space - left_primary - bottom_h
    local right_mid_space = body_h - top_space - right_primary - bottom_h
    local fan_muted = self.mode == "off"
    local eco_muted = self.mode == "fan_only"

    self.dimen = Geom:new{ x = 0, y = 0, w = width, h = height }
    self.ges_events = {
        TapActivity = {
            GestureRange:new{
                ges = "tap",
                range = self.dimen,
            },
        },
    }

    local title_probe = bold_text("HEAT PUMP", 28)
    local title_w = title_probe:getSize().w + 12
    title_probe:free()

    local status_widgets = {}
    local status_w = 0
    for _, label in ipairs(self:header_labels()) do
        local widget = bold_text(label, 28)
        table.insert(status_widgets, widget)
        status_w = status_w + widget:getSize().w
    end

    local gap_count = math.max(#status_widgets, 1)
    local free_w = inner_w - title_w - status_w
    local header_span = math.max(24, math.floor(free_w / gap_count))
    local used_w = title_w + status_w + (header_span * #status_widgets)
    local last_span = header_span + math.max(0, inner_w - used_w)

    local header_row = HorizontalGroup:new{ align = "center" }
    table.insert(header_row, TitleHold:new{
        width = title_w,
        height = header_h,
        on_activity = function()
            self:note_activity()
        end,
        callback = function()
            UIManager:close(self)
        end,
    })
    for i, widget in ipairs(status_widgets) do
        local span = (i == #status_widgets) and last_span or header_span
        table.insert(header_row, HorizontalSpan:new{ width = span })
        table.insert(header_row, widget)
    end

    local header = LeftContainer:new{
        dimen = Geom:new{ w = inner_w, h = header_h },
        header_row,
    }

    local mode_widths = split_widths(right_w, #MODE_BUTTONS, gap)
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

    local fan_widths = split_widths(right_w, #FAN_BUTTONS, gap)
    local fan_buttons = {}
    for i, item in ipairs(FAN_BUTTONS) do
        table.insert(fan_buttons, self:button{
            text = item.label,
            font_size = 24,
            width = fan_widths[i],
            height = fan_h,
            selected = self.fan == item.id,
            muted = fan_muted,
            callback = function()
                if self.on_fan then self.on_fan(item.id) end
            end,
        })
    end

    local temp_widths = split_widths(left_w, 2, gap)
    local left = VerticalGroup:new{
        align = "center",
        VerticalSpan:new{ width = top_space },
        self:label("TARGET", left_w),
        VerticalSpan:new{ width = label_gap },
        CenterContainer:new{
            dimen = Geom:new{ w = left_w, h = target_h },
            TextWidget:new{
                text = string.format("%d°", self.target),
                face = face(108),
                bold = true,
            },
        },
        VerticalSpan:new{ width = section_gap },
        HorizontalGroup:new{
            align = "center",
            self:button{
                text = "−",
                width = temp_widths[1],
                height = temp_h,
                font_size = 56,
                callback = function()
                    if self.on_temp then self.on_temp(-1) end
                end,
            },
            HorizontalSpan:new{ width = gap },
            self:button{
                text = "+",
                width = temp_widths[2],
                height = temp_h,
                font_size = 56,
                callback = function()
                    if self.on_temp then self.on_temp(1) end
                end,
            },
        },
        VerticalSpan:new{ width = left_mid_space },
        self:button{
            text = "ECO",
            icon = "eco",
            icon_size = 28,
            width = left_w,
            height = eco_h,
            font_size = 20,
            selected = self.preset == "eco",
            muted = eco_muted,
            callback = (not eco_muted) and function()
                if self.on_eco then self.on_eco() end
            end or nil,
        },
        VerticalSpan:new{ width = section_gap },
        self:button{
            text = "OFF",
            icon = "off",
            icon_size = 36,
            width = left_w,
            height = off_h,
            font_size = 22,
            selected = self.mode == "off",
            callback = function()
                if self.on_mode then self.on_mode("off") end
            end,
        },
    }

    local right = VerticalGroup:new{
        align = "left",
        VerticalSpan:new{ width = top_space },
        self:label("MODE", right_w),
        VerticalSpan:new{ width = label_gap },
        self:row(mode_buttons, mode_widths, gap),
        VerticalSpan:new{ width = right_mid_space },
        LeftContainer:new{
            dimen = Geom:new{ w = right_w, h = eco_h },
            TextWidget:new{
                text = "FAN SPEED",
                face = face(22),
                bold = true,
            },
        },
        VerticalSpan:new{ width = section_gap },
        self:row(fan_buttons, fan_widths, gap),
    }

    local columns = HorizontalGroup:new{
        align = "top",
        left,
        HorizontalSpan:new{ width = col_gap },
        right,
    }

    local status_text = self.status or ""
    local body = VerticalGroup:new{
        align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = inner_w, h = header_h }, header },
        VerticalSpan:new{ width = gap },
        columns,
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
