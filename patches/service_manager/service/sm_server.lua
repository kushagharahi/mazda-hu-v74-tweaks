#!/usr/bin/lua
-- Mazda Connect v74 Service Manager HTTP + JSON server (Lua 5.1, loopback-only 127.0.0.1:8088)
-- Serves ui/ (index.html, style.css, app.js) and /api/{status,apply,restore}.
-- Uses 0% CPU when closed; always regenerates sm_WCP.conf from clean stock backup.
-- Local CLI test mode: lua service/sm_server.lua --test <stock_xml> <out_xml> [k=0|1 ...]

local STOCK_SM = "/tmp/mnt/data_persist/stock_backup/sm_WCP.conf"
local LIVE_SM  = "/jci/sm/sm_WCP.conf"
local TMP_SM   = "/tmp/sm_WCP.conf.new"
local HOST     = "127.0.0.1"
local PORT     = 8088
local UI_DIR   = (arg and arg[1] ~= "--test" and arg[1]) or "/tmp/mnt/data_persist/service_manager/ui"

local MIME = {
    html = "text/html; charset=utf-8",
    css  = "text/css; charset=utf-8",
    js   = "application/javascript; charset=utf-8",
    json = "application/json; charset=utf-8",
}

local GROUPS = {
    { id = "vehicle_gauges",    label = "Vehicle Gauges Data",       probe = "jciblmVdt",        services = { "jciblmVdt" } },
    { id = "fuel_economy",      label = "Fuel Economy Monitor",      probe = "jciEem",           services = { "jciEem" } },
    { id = "warning_guidance",  label = "Warning Guidance",          probe = "jciVwm",           services = { "jciVwm" } },
    { id = "android_auto",      label = "Android Auto",              probe = "jciAAPA",          services = { "aap_service", "jciAAPA" } },
    { id = "usb_music",         label = "USB Music Browser",         probe = "jciUSBMS",         services = { "jciUSBMS", "jciUSBM", "jciITT", "jciITTS" } },
    { id = "siriusxm",          label = "SiriusXM Satellite Radio",  probe = "jciSXMS",          services = { "jciSXMS", "jciXMMGR", "jciXMDATA", "jcixmad", "jcixm" } },
    { id = "navigation",        label = "Built-in Navigation",       probe = "jcinavi",          services = { "stage_navi", "jcinavi", "NNG", "JVMM" } },
    { id = "hd_traffic",        label = "HD Traffic",                probe = "jcitraffic",       services = { "jcitraffic" } },
    { id = "gracenote",         label = "Gracenote Music DB",        probe = "gracenote_server", services = { "gracenote_server" } },
    { id = "voice_recognition", label = "Voice Recognition / TTS",   probe = "natp",             services = { "stage_vr", "natp", "jciTTSPlayer", "jciVUI", "kapture" } },
    { id = "sms",               label = "Built-in SMS",              probe = "jciMSGS",          services = { "jciMSGS", "jciMSG" } },
    { id = "phonebook",         label = "Built-in Phonebook",        probe = "pbs",              services = { "jciPB", "pbs", "jcibteca" } },
    { id = "drive_record",      label = "Drive Record / i-DM",       probe = "jciIdm",           services = { "jciIdm", "jciDriverid", "jciVdtcon" } },
}

-- Hardware absent on US ND Miata + discontinued internet radio services (always kept OFF)
local ALWAYS_DISABLE = {
    "jciDAB", "jcidvd", "jcitv",
    "stage_ir", "irs_server", "irsstitcher_server", "offboard_service",
    "blm_ira_pandora", "blm_ira_stitcher", "blm_ira_aha",
}

local DUAL_CORE = {
    Opera = true, jciMMUI = true, bds = true, devicemanager = true,
    carplayd = true, jciCARPLAY = true, jciCDRP = true, NMS_svc = true, blm_nms_svc = true,
}

local function read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function write_file(path, data)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(data)
    f:close()
    return true
end

local function parse_enabled_map(xml)
    local map = {}
    for attrs in xml:gmatch("<service%s+([^>]-)/?>") do
        local name = attrs:match('name="([^"]+)"')
        if name then
            local auto = attrs:match('autorun="([^"]+)"') or "yes"
            map[name] = (auto == "yes")
        end
    end
    return map
end

local function get_status(sm_path)
    local xml = read_file(sm_path or LIVE_SM)
    if not xml then return nil, "Cannot read " .. (sm_path or LIVE_SM) end
    local enabled = parse_enabled_map(xml)
    local items = {}
    for _, g in ipairs(GROUPS) do
        items[#items + 1] = {
            id = g.id,
            label = g.label,
            enabled = enabled[g.probe] and true or false,
        }
    end
    return { ok = true, groups = items }
end

local function set_attr(attrs, key, val)
    if attrs:match(key .. '="[^"]*"') then
        return (attrs:gsub(key .. '="[^"]*"', key .. '="' .. val .. '"', 1))
    else
        return attrs .. ' ' .. key .. '="' .. val .. '"'
    end
end

local function build_sm_xml(stock_xml, desired)
    local disable = {}
    for _, s in ipairs(ALWAYS_DISABLE) do
        disable[s] = true
    end
    for _, g in ipairs(GROUPS) do
        if desired[g.id] == false then
            for _, s in ipairs(g.services) do
                disable[s] = true
            end
        end
    end
    local need_gap2 = (desired.vehicle_gauges ~= false)
        or (desired.fuel_economy ~= false)
        or (desired.warning_guidance ~= false)
        or (desired.drive_record ~= false)
    if not need_gap2 then
        disable["stage_gap2"] = true
    end

    local function transform_service(open_attrs, body, close_tag)
        local name = open_attrs:match('name="([^"]+)"')
        if not name then
            return "<service " .. open_attrs .. (close_tag or "")
        end

        local attrs = open_attrs
        if disable[name] then
            attrs = set_attr(attrs, "autorun", "no")
            return "<service " .. attrs .. (body and (">" .. body .. "</service>") or "/>")
        end

        if name == "stage_wifi" then
            body = '\n            <dependency type="service" value="jciBCA"/>\n        '
        elseif name == "stage_gap2" and body then
            body = body:gsub('<dependency[^>]-value="blm_ira_aha"[^>]-/>', '')
        elseif name == "jciLDS" and body then
            body = body:gsub('value="stage_navi"', 'value="stage_2"')
        elseif name == "blm_nms_svc" and body then
            if not body:match('value="jciBCA"') then
                body = body .. '\n            <dependency type="service" value="jciBCA"/>\n        '
            end
        elseif name == "jciBTMUSIC" and body then
            body = body:gsub('<dependency[^>]-value="gracenote_server"[^>]-/>', '')
        elseif name == "start_network" then
            body = '\n            <dependency type="service" value="usb_drivers"/>\n        '
        elseif (name == "bds" or name == "stage_bt" or name == "emmc_mount") and body then
            body = body:gsub('value="stage_3"', 'value="stage_2"')
        elseif name == "stage_vr" and body then
            body = body:gsub('<dependency[^>]-value="blm_ira_aha"[^>]-/>', '')
        elseif name == "jciVUI" and body then
            if disable["pbs"] then
                body = body:gsub('<dependency[^>]-value="pbs"[^>]-/>', '')
            end
            if disable["jciUSBM"] then
                body = body:gsub('<dependency[^>]-value="jciUSBM"[^>]-/>', '')
            end
        end

        if DUAL_CORE[name] then
            attrs = set_attr(attrs, "affinity_mask", "0x03")
        end

        if body then
            return "<service " .. attrs .. ">" .. body .. "</service>"
        else
            return "<service " .. attrs .. "/>"
        end
    end

    local out = stock_xml:gsub("<service%s+([^>]-)>(.-)</service>", function(a, b)
        return transform_service(a, b, "</service>")
    end)
    out = out:gsub("<service%s+([^>]-)/>", function(a)
        return transform_service(a, nil, "/>")
    end)
    return out
end

if arg and arg[1] == "--test" then
    local stock_path = arg[2]
    local out_path = arg[3]
    local desired = {}
    for _, g in ipairs(GROUPS) do desired[g.id] = false end
    desired.vehicle_gauges = true
    desired.fuel_economy = true
    desired.warning_guidance = true
    for i = 4, #arg do
        local k, v = arg[i]:match("^([^=]+)=([01])$")
        if k then desired[k] = (v == "1") end
    end
    local stock = read_file(stock_path)
    assert(stock, "Failed to read stock XML: " .. tostring(stock_path))
    local out = build_sm_xml(stock, desired)
    assert(write_file(out_path, out), "Failed to write out XML: " .. tostring(out_path))
    print("Wrote " .. out_path .. " (" .. #out .. " bytes)")
    os.exit(0)
end

local socket = require("socket")
local cjson  = require("cjson")

local function send_response(client, status, ctype, body)
    local resp = table.concat({
        "HTTP/1.1 " .. status,
        "Content-Type: " .. ctype,
        "Content-Length: " .. tostring(#body),
        "Cache-Control: no-store",
        "Access-Control-Allow-Origin: *",
        "Access-Control-Allow-Methods: GET, POST, OPTIONS",
        "Access-Control-Allow-Headers: Content-Type",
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
    local data = read_file(UI_DIR .. rel)
    if not data then
        send_response(client, "404 Not Found", "text/plain", "Not Found")
        return
    end
    local ext = rel:match("%.([a-zA-Z0-9]+)$") or "html"
    send_response(client, "200 OK", MIME[ext] or "application/octet-stream", data)
end

local function apply_config(desired, do_reboot)
    local stock = read_file(STOCK_SM)
    if not stock then
        return { ok = false, error = "Stock backup missing at " .. STOCK_SM }
    end
    local out = build_sm_xml(stock, desired)
    if not out:match("<sm_config>") or not out:match("</sm_config>") or not out:match("jciCARPLAY") then
        return { ok = false, error = "Sanity check failed on generated sm_WCP.conf" }
    end
    if not write_file(TMP_SM, out) then
        return { ok = false, error = "Failed to write " .. TMP_SM }
    end
    local rc = os.execute("mount -o rw,remount / && cp -f " .. TMP_SM .. " " .. LIVE_SM .. " && chmod 644 " .. LIVE_SM .. " && sync && mount -o ro,remount / && sync")
    if rc ~= 0 then
        return { ok = false, error = "Failed to install " .. LIVE_SM .. " (rc=" .. tostring(rc) .. ")" }
    end
    if do_reboot then
        os.execute("(sleep 2; reboot) >/dev/null 2>&1 &")
    end
    return { ok = true, rebooting = do_reboot and true or false }
end

local function restore_stock(do_reboot)
    local stock = read_file(STOCK_SM)
    if not stock then
        return { ok = false, error = "Stock backup missing at " .. STOCK_SM }
    end
    local rc = os.execute("mount -o rw,remount / && cp -f " .. STOCK_SM .. " " .. LIVE_SM .. " && chmod 644 " .. LIVE_SM .. " && sync && mount -o ro,remount / && sync")
    if rc ~= 0 then
        return { ok = false, error = "Failed to restore stock (rc=" .. tostring(rc) .. ")" }
    end
    if do_reboot then
        os.execute("(sleep 2; reboot) >/dev/null 2>&1 &")
    end
    return { ok = true, restored = true, rebooting = do_reboot and true or false }
end

local server = assert(socket.bind(HOST, PORT))
server:settimeout(nil)

while true do
    local client = server:accept()
    if client then
        client:settimeout(5)
        local req_line = client:receive("*l")
        if req_line then
            local method, target = req_line:match("^(%u+)%s+([^%s]+)")
            local path = target and target:match("^([^?]+)") or "/"
            local content_len = 0
            while true do
                local hdr = client:receive("*l")
                if not hdr or hdr == "" then break end
                local cl = hdr:match("^[Cc]ontent%-[Ll]ength:%s*(%d+)")
                if cl then content_len = tonumber(cl) or 0 end
            end
            local body = ""
            if content_len > 0 and content_len < 65536 then
                body = client:receive(content_len) or ""
            end

            if method == "OPTIONS" then
                send_response(client, "200 OK", MIME.json, '{"ok":true}')
            elseif method == "GET" and path == "/api/status" then
                local st, err = get_status(LIVE_SM)
                if st then send_response(client, "200 OK", MIME.json, cjson.encode(st))
                else send_response(client, "500 Internal Server Error", MIME.json, cjson.encode({ ok = false, error = err })) end
            elseif method == "POST" and path == "/api/apply" then
                local ok_dec, payload = pcall(cjson.decode, body)
                if ok_dec and type(payload) == "table" and type(payload.groups) == "table" then
                    send_response(client, "200 OK", MIME.json, cjson.encode(apply_config(payload.groups, payload.reboot)))
                else
                    send_response(client, "400 Bad Request", MIME.json, '{"ok":false,"error":"Invalid JSON payload"}')
                end
            elseif method == "POST" and path == "/api/restore" then
                send_response(client, "200 OK", MIME.json, cjson.encode(restore_stock(true)))
            else
                serve_file(client, path)
            end
        end
        client:close()
    end
end
