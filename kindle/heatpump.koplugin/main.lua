local DataStorage = require("datastorage")
local Device = require("device")
local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local HA = require("heatpump_ha")
local HeatpumpView = require("heatpump_view")
local NetworkMgr = require("ui/network/manager")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local _ = require("gettext")
local Screen = Device.screen

local Heatpump = WidgetContainer:extend{
    name = "heatpump",
    is_doc_only = false,
}

local autoopen_done = false

local function settings_path()
    return DataStorage:getSettingsDir() .. "/heatpump.lua"
end

local function token_path()
    return DataStorage:getSettingsDir() .. "/heatpump.token"
end

local function load_settings()
    local defaults = {
        ha_url = "http://192.168.2.51:8123",
        entity_id = "climate.heatpump_fujitsu_heat_pump",
        poll_seconds = 30,
        auto_open = false,
        min_temp = 18,
        max_temp = 30,
    }
    local ok, loaded = pcall(dofile, settings_path())
    if ok and type(loaded) == "table" then
        for key, value in pairs(loaded) do
            defaults[key] = value
        end
    end
    return defaults
end

local function keep_awake(enable)
    if Device:isKindle() then
        os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (enable and "1" or "0"))
    end
end

function Heatpump:onDispatcherRegisterActions()
    Dispatcher:registerAction("heatpump_show", {
        category = "none",
        event = "ShowHeatpump",
        title = _("Heat pump"),
        general = true,
    })
end

function Heatpump:init()
    self.settings = load_settings()
    self.ha = HA:new{
        url = self.settings.ha_url,
        timeout = 6,
    }
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
    self:scheduleAutoOpen()
end

function Heatpump:addToMainMenu(menu_items)
    menu_items.heatpump = {
        text = _("Heat pump"),
        sorting_hint = "more_tools",
        callback = function()
            self:showPanel()
        end,
    }
end

function Heatpump:scheduleAutoOpen()
    local wanted = self.settings.auto_open or os.getenv("HEATPUMP_AUTOOPEN") == "1"
    if autoopen_done or not wanted then
        return
    end
    autoopen_done = true
    UIManager:scheduleIn(1, function()
        self:showPanel()
    end)
end

function Heatpump:ensure_wifi(callback)
    if NetworkMgr:isConnected() then
        callback()
        return
    end
    NetworkMgr:enableWifi(callback, false)
end

function Heatpump:prepare_display()
    self.previous_rotation = Screen:getRotationMode()
    self.previous_lock_rotation = G_reader_settings:isTrue("lock_rotation")
    G_reader_settings:saveSetting("lock_rotation", true)
    G_reader_settings:saveSetting("fm_rotation_mode", Screen.DEVICE_ROTATED_CLOCKWISE)
    if Screen:getRotationMode() ~= Screen.DEVICE_ROTATED_CLOCKWISE then
        UIManager:broadcastEvent(Event:new("SetRotationMode", Screen.DEVICE_ROTATED_CLOCKWISE))
    end
    keep_awake(true)
end

function Heatpump:restore_display()
    keep_awake(false)
    if self.previous_lock_rotation then
        G_reader_settings:saveSetting("lock_rotation", true)
    else
        G_reader_settings:makeFalse("lock_rotation")
    end
    if self.previous_rotation and Screen:getRotationMode() ~= self.previous_rotation then
        UIManager:broadcastEvent(Event:new("SetRotationMode", self.previous_rotation))
    end
end

local function mode_label(mode)
    mode = tostring(mode or ""):lower()
    if mode == "fan_only" then
        return "FAN"
    end
    return string.upper(mode)
end

function Heatpump:pending_matches(mode, fan, preset, target)
    local pending = self.pending
    if not pending then
        return true
    end
    if pending.mode and pending.mode ~= mode then
        return false
    end
    if pending.fan and pending.fan ~= fan then
        return false
    end
    if pending.preset and pending.preset ~= preset then
        return false
    end
    if pending.target and pending.target ~= target then
        return false
    end
    return true
end

function Heatpump:refresh()
    if not self.panel then
        return
    end
    local ok, err = self.ha:load_token(token_path())
    if not ok then
        self.panel:set_status(err)
        return
    end
    local state, req_err = self.ha:get_state(self.settings.entity_id)
    if not state then
        self.panel:set_status(req_err or "Refresh failed")
        return
    end
    local attrs = state.attributes or {}
    local mode = tostring(state.state or "off"):lower()
    local fan = tostring(attrs.fan_mode or "auto"):lower()
    local preset = tostring(attrs.preset_mode or "none"):lower()
    local target = attrs.temperature
    if type(target) == "number" then
        target = math.floor(target + 0.5)
    end
    local now = os.date("%H:%M:%S")
    local status = "Updated " .. now
    if self.pending then
        if self:pending_matches(mode, fan, preset, target) or os.time() >= self.pending.expires then
            self.pending = nil
        else
            mode = self.pending.mode or mode
            fan = self.pending.fan or fan
            preset = self.pending.preset or preset
            target = self.pending.target or target
            status = self.pending.status or status
        end
    end
    self.panel:apply_state{
        mode = mode,
        fan = fan,
        preset = preset,
        target = target,
        room = attrs.current_temperature,
        status = status,
    }
end

function Heatpump:schedule_poll()
    if self.poll_task then
        UIManager:unschedule(self.poll_task)
    end
    self.poll_task = function()
        if not self.panel then
            return
        end
        self:refresh()
        UIManager:scheduleIn(self.settings.poll_seconds or 30, self.poll_task)
    end
    UIManager:scheduleIn(self.settings.poll_seconds or 30, self.poll_task)
end

function Heatpump:schedule_confirm()
    local delays = { 1, 3, 6, 10, 16 }
    for _, delay in ipairs(delays) do
        UIManager:scheduleIn(delay, function()
            if self.panel then
                self:refresh()
            end
        end)
    end
end

function Heatpump:after_command(ok, err)
    if not self.panel then
        return
    end
    if not ok then
        self.pending = nil
        self.panel:set_status(err or "Command failed")
        self:refresh()
        return
    end
    self:schedule_confirm()
end

function Heatpump:call(service, data)
    data = data or {}
    data.entity_id = self.settings.entity_id
    local ok, err = self.ha:load_token(token_path())
    if not ok then
        self:after_command(false, err)
        return
    end
    local result, req_err = self.ha:call_service("climate", service, data)
    self:after_command(result ~= nil, req_err)
end

function Heatpump:showPanel()
    if self.panel and UIManager:isWidgetShown(self.panel) then
        return
    end
    if self.opening then
        return
    end
    self.opening = true
    self:prepare_display()
    UIManager:scheduleIn(0.3, function()
        self.opening = false
        self:openPanel()
    end)
end

function Heatpump:openPanel()
    if self.panel and UIManager:isWidgetShown(self.panel) then
        return
    end
    self.panel = HeatpumpView:new{
        on_closed = function()
            self.panel = nil
            if self.poll_task then
                UIManager:unschedule(self.poll_task)
                self.poll_task = nil
            end
            self:restore_display()
        end,
        on_refresh = function()
            self:ensure_wifi(function()
                self:refresh()
            end)
        end,
        on_temp = function(delta)
            local next_temp = (self.panel.target or 23) + delta
            if next_temp < self.settings.min_temp then
                next_temp = self.settings.min_temp
            end
            if next_temp > self.settings.max_temp then
                next_temp = self.settings.max_temp
            end
            self.pending = {
                target = next_temp,
                status = "Setting " .. next_temp .. "°",
                expires = os.time() + 20,
            }
            self.panel:apply_state{
                target = next_temp,
                status = self.pending.status,
            }
            self:ensure_wifi(function()
                self:call("set_temperature", { temperature = next_temp })
            end)
        end,
        on_mode = function(mode)
            self.pending = {
                mode = mode,
                status = "Setting " .. mode_label(mode),
                expires = os.time() + 20,
            }
            self.panel:apply_state{
                mode = mode,
                status = self.pending.status,
            }
            self:ensure_wifi(function()
                self:call("set_hvac_mode", { hvac_mode = mode })
            end)
        end,
        on_fan = function(fan)
            self.pending = {
                fan = fan,
                status = "Setting fan " .. string.upper(fan),
                expires = os.time() + 20,
            }
            self.panel:apply_state{
                fan = fan,
                status = self.pending.status,
            }
            self:ensure_wifi(function()
                self:call("set_fan_mode", { fan_mode = fan })
            end)
        end,
        on_eco = function()
            local preset = (self.panel.preset == "eco") and "none" or "eco"
            self.pending = {
                preset = preset,
                status = preset == "eco" and "Setting ECO" or "Clearing ECO",
                expires = os.time() + 20,
            }
            self.panel:apply_state{
                preset = preset,
                status = self.pending.status,
            }
            self:ensure_wifi(function()
                self:call("set_preset_mode", { preset_mode = preset })
            end)
        end,
    }
    UIManager:show(self.panel, "full")
    self.panel:set_status("Connecting...")
    self:schedule_poll()
    self:ensure_wifi(function()
        self:refresh()
    end)
    UIManager:scheduleIn(6, function()
        if self.panel then
            self:refresh()
        end
    end)
    logger.info("[heatpump] panel opened")
end

function Heatpump:onShowHeatpump()
    self:showPanel()
    return true
end

return Heatpump
