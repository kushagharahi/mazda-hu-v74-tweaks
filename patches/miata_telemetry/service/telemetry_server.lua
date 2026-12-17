#!/usr/bin/lua
-- Low-CPU, demand-driven Vehicle Gauges HTTP + JSON server for Mazda Connect v74 (Lua 5.1)
-- Listens on 127.0.0.1:8787. Uses 0% CPU when closed; caches slow fields (8s) to avoid fork storms.

local socket = require("socket")
local cjson = require("cjson")

local PORT = 8787
local UI_DIR = arg[1] or "/tmp/mnt/data_persist/miata_telemetry/ui"
local ENV_PREFIX = "LD_LIBRARY_PATH=/jci/lib:/usr/lib:/lib "

local MIME = {
    html = "text/html; charset=utf-8",
    css  = "text/css; charset=utf-8",
    js   = "application/javascript; charset=utf-8",
    json = "application/json; charset=utf-8",
}

-- In-memory cache so fast gauges feel snappy (0.25s), wheel speeds poll at 1s, slow fields at 8s
local cache = {
    lastFast = 0,
    lastWheels = 0,
    lastSlow = 0,
    fast = {},
    wheels = {},
    slow = {},
}

local function exec_read(cmd)
    local h = io.popen(cmd .. " 2>/dev/null")
    if not h then return nil end
    local out = h:read("*a")
    h:close()
    return out
end

-- Batch-read multiple SMDB fields in a SINGLE shell invocation (1 fork instead of N!)
local function smdb_batch(db, fields)
    local parts = {}
    for i = 1, #fields do
        local f = fields[i]
        parts[#parts + 1] = "echo " .. f .. "=$(/jci/smdb/smdb-read -n " .. db .. " -e " .. f .. " 2>/dev/null)"
    end
    local out = exec_read(ENV_PREFIX .. "sh -c '" .. table.concat(parts, "; ") .. "'")
    local res = {}
    if not out then return res end
    for k, v in out:gmatch("([A-Za-z0-9_%-]+)=([+-]?%d+)") do
        res[k] = tonumber(v)
    end
    return res
end

local function clamp(v, lo, hi)
    if not v or v < lo or v > hi then return nil end
    return v
end

local function read_wheel_speeds()
    local out = exec_read(
        "dbus-send --address=unix:path=/tmp/dbus_service_socket --type=method_call --print-reply " ..
        "--dest=com.jci.vbs.bcm /com/jci/vbs/bcm com.jci.vbs.bcm.GetWheelSpeed"
    )
    if not out then return { fl = nil, fr = nil, rl = nil, rr = nil } end
    local nums = {}
    for v in out:gmatch("uint16%s+(%d+)") do
        nums[#nums + 1] = tonumber(v)
    end
    if #nums < 4 then
        for v in out:gmatch("int32%s+(%d+)") do
            nums[#nums + 1] = tonumber(v)
        end
    end
    -- Skip leading status/counter uint16 if 5+ values are returned
    local off = (#nums >= 5) and 1 or 0
    local function scale(v)
        if not v or v >= 65534 then return nil end
        if v >= 10000 then
            return math.floor(((v - 10000) / 100) * 10 + 0.5) / 10
        end
        return math.floor((v / 100) * 10 + 0.5) / 10
    end
    return {
        fl = scale(nums[1 + off]),
        fr = scale(nums[2 + off]),
        rl = scale(nums[3 + off]),
        rr = scale(nums[4 + off]),
    }
end

local function poll_fast()
    local raw = smdb_batch("vdm_vdt_current_data", {
        "VehicleSpeed",
        "EngineSpeed",
        "AccelPedalPosition",
        "EngineLoad",
        "SteeringWheel",
        "BrakePressure",
        "LateralAcceleration",
        "LongitudinalAccelerometer",
        "YawRate",
        "FuelPulse",
        "DR_Slope",
        "TransmissionGearPosition",
        "DR_NeutralSW",
        "DR_ClutchSW",
    })

    local steer_raw = clamp(raw["SteeringWheel"], 0, 65530)
    local lat_raw   = clamp(raw["LateralAcceleration"], 0, 4090)
    local lon_raw   = clamp(raw["LongitudinalAccelerometer"], 0, 4090)

    local function to_g(v)
        if not v then return nil end
        return math.floor(((v - 4000) / 1000) * 100 + 0.5) / 100
    end

    local speed_raw = clamp(raw["VehicleSpeed"], 0, 40000)
    local rpm_raw   = clamp(raw["EngineSpeed"], 0, 8000)
    local thr_raw   = clamp(raw["AccelPedalPosition"], 0, 250)

    cache.fast = {
        speedKph = speed_raw and (speed_raw / 100) or nil,
        rpm = rpm_raw and (rpm_raw * 2) or nil,
        throttlePct = thr_raw and math.min(100, math.floor(thr_raw * 0.5)) or nil,
        loadPct = clamp(raw["EngineLoad"], 0, 100),
        steerDeg = steer_raw and (math.floor(((steer_raw - 32768) * 0.1) * 10 + 0.5) / 10) or nil,
        brakePressure = clamp(raw["BrakePressure"], 0, 4090),
        latG = to_g(lat_raw),
        lonG = to_g(lon_raw),
        yawRate = clamp(raw["YawRate"], 0, 4090) and (clamp(raw["YawRate"], 0, 4090) - 2048) or nil,
        fuelPulse = clamp(raw["FuelPulse"], 0, 65530),
        slope = clamp(raw["DR_Slope"], 0, 254),
        gear = clamp(raw["TransmissionGearPosition"], 0, 7),
        neutral = clamp(raw["DR_NeutralSW"], 0, 1),
        clutch = clamp(raw["DR_ClutchSW"], 0, 1),
        wheels = cache.wheels,
    }
end

local function poll_slow()
    local raw = smdb_batch("vdm_vdt_current_data", {
        "EngClnt_Te_Actl",
        "DR_IntakeAirTemp",
        "Out-CarTemperature",
        "Battery_StateOfCharge",
        "FuelGaugePosition",
        "Oil_deteriorate_Level",
        "OilDtrWrnB_D_Rq",
    })

    local coolant_raw = clamp(raw["EngClnt_Te_Actl"], 1, 254)
    local intake_raw  = clamp(raw["DR_IntakeAirTemp"], 1, 254)
    local outside_raw = clamp(raw["Out-CarTemperature"], 1, 254)
    local batt_raw    = clamp(raw["Battery_StateOfCharge"], 0, 200)
    local fuel_raw    = clamp(raw["FuelGaugePosition"], 0, 254)

    -- Read Avg MPG (TotAvlFuelE from vdm_vdt_history_data, scaled as 1000/n L/100km)
    local mpg_raw = smdb_batch("vdm_vdt_history_data", { "TotAvlFuelE" })
    local tot_fe  = clamp(mpg_raw["TotAvlFuelE"], 1, 65534)
    local avg_l100 = tot_fe and (1000 / tot_fe) or nil
    local avg_mpg  = avg_l100 and (math.floor((235.214583 / avg_l100) * 10 + 0.5) / 10) or nil

    cache.slow = {
        coolantC = coolant_raw and (coolant_raw - 40) or nil,
        intakeC  = intake_raw and (intake_raw - 40) or nil,
        outsideC = outside_raw and (outside_raw - 40) or nil,
        batterySocPct = batt_raw and (batt_raw / 2) or nil,
        fuelPct = fuel_raw and math.min(100, math.floor((fuel_raw / 254) * 100 + 0.5)) or nil,
        avgMpg = avg_mpg,
        avgL100 = avg_l100 and (math.floor(avg_l100 * 10 + 0.5) / 10) or nil,
        oilLevel = clamp(raw["Oil_deteriorate_Level"], 0, 100),
        oilWarn = clamp(raw["OilDtrWrnB_D_Rq"], 0, 3),
        tpmsStatus = "OK",
    }
end

local function collect_telemetry()
    local now = socket.gettime()
    if (now - cache.lastWheels) >= 1.0 then
        cache.wheels = read_wheel_speeds()
        cache.lastWheels = now
    end
    if (now - cache.lastFast) >= 0.25 then
        poll_fast()
        cache.lastFast = now
    end
    if (now - cache.lastSlow) >= 8.0 then
        poll_slow()
        cache.lastSlow = now
    end
    return {
        ts = math.floor(now),
        source = "cmu",
        fast = cache.fast,
        slow = cache.slow,
    }
end

local function send_response(client, status, ctype, body)
    local resp = table.concat({
        "HTTP/1.1 " .. status,
        "Content-Type: " .. ctype,
        "Content-Length: " .. tostring(#body),
        "Cache-Control: no-store",
        "Access-Control-Allow-Origin: *",
        "Connection: close",
        "",
        body,
    }, "\r\n")
    client:send(resp)
end

local function serve_file(client, rel)
    if rel == "/" or rel == "" then rel = "/index.html" end
    if rel:find("%.%.") then
        send_response(client, "403 Forbidden", "text/plain", "Forbidden")
        return
    end
    local path = UI_DIR .. rel
    local f = io.open(path, "rb")
    if not f then
        send_response(client, "404 Not Found", "text/plain", "Not Found")
        return
    end
    local data = f:read("*a")
    f:close()
    local ext = rel:match("%.([a-zA-Z0-9]+)$") or "html"
    send_response(client, "200 OK", MIME[ext] or "application/octet-stream", data)
end

local server = assert(socket.bind("127.0.0.1", PORT))
server:settimeout(nil)

while true do
    local client = server:accept()
    if client then
        client:settimeout(2)
        local req = client:receive("*l")
        if req then
            while true do
                local h = client:receive("*l")
                if not h or h == "" then break end
            end
            local _, target = req:match("^(%S+)%s+(%S+)")
            local path = target and target:match("^([^?]+)") or "/"
            if path == "/api/telemetry" then
                local ok, payload = pcall(collect_telemetry)
                if ok then
                    send_response(client, "200 OK", MIME.json, cjson.encode(payload))
                else
                    send_response(client, "500 Internal Server Error", MIME.json, cjson.encode({ error = tostring(payload) }))
                end
            else
                serve_file(client, path)
            end
        end
        client:close()
    end
end
