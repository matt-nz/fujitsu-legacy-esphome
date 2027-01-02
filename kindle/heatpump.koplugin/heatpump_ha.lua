--[[--
Home Assistant REST client for the heat-pump panel.
The token is read from a file on the Kindle and is never logged.
]]

local json = require("json")

local HA = {}
HA.__index = HA

local function trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function read_file(path)
    local file = io.open(path, "r")
    if not file then
        return nil
    end
    local text = file:read("*a") or ""
    file:close()
    return trim(text)
end

local function exchange(req, timeout_s)
    local http = require("socket.http")
    local ltn12 = require("ltn12")
    local socketutil = require("socketutil")
    local sink = {}
    local block = timeout_s or 6
    socketutil:set_timeout(block, block)
    local headers = {}
    if req.headers then
        for key, value in pairs(req.headers) do
            headers[key] = value
        end
    end
    local source
    if req.body then
        source = ltn12.source.string(req.body)
        headers["content-length"] = tostring(#req.body)
        headers["content-type"] = "application/json"
    end
    local ok, first, second = pcall(http.request, {
        url = req.url,
        method = req.method or "GET",
        headers = headers,
        source = source,
        sink = socketutil.table_sink(sink),
        redirect = false,
    })
    socketutil:reset_timeout()
    if not ok then
        return nil, tostring(first)
    end
    if first == nil then
        return nil, tostring(second or "offline")
    end
    return second, table.concat(sink)
end

function HA:new(opts)
    opts = opts or {}
    local obj = {
        url = tostring(opts.url or ""):gsub("/+$", ""),
        token = opts.token or "",
        timeout = opts.timeout or 6,
    }
    return setmetatable(obj, self)
end

function HA:load_token(path)
    local token = read_file(path)
    if not token or token == "" then
        return false, "missing token file"
    end
    self.token = token
    return true
end

function HA:_request(method, path, body)
    if self.url == "" then
        return nil, "Home Assistant URL is empty"
    end
    if self.token == "" then
        return nil, "Home Assistant token is missing"
    end
    local payload
    if body ~= nil then
        payload = json.encode(body)
    end
    local status, resp = exchange({
        method = method,
        url = self.url .. path,
        headers = {
            Authorization = "Bearer " .. self.token,
        },
        body = payload,
    }, self.timeout)
    if type(status) ~= "number" then
        return nil, tostring(resp or "offline")
    end
    if status == 401 then
        return nil, "Home Assistant rejected the token"
    end
    if status < 200 or status >= 300 then
        return nil, "HTTP " .. tostring(status)
    end
    if not resp or resp == "" then
        return {}
    end
    local ok, decoded = pcall(json.decode, resp)
    if not ok or type(decoded) ~= "table" then
        return nil, "invalid JSON from Home Assistant"
    end
    return decoded
end

function HA:get_state(entity_id)
    return self:_request("GET", "/api/states/" .. entity_id)
end

function HA:call_service(domain, service, data)
    return self:_request("POST", "/api/services/" .. domain .. "/" .. service, data or {})
end

return HA
