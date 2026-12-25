-- SPDX-License-Identifier: GPL-3.0-or-later
-- Part of an unofficial WADAMESH app emulator; provided as is, with no ongoing maintenance.
-- wada_shim.lua: a mock of the WADAMESH Lua SDK (API v1) for the browser emulator.
-- Runs in full Lua; the app itself runs in a sandboxed env like on the device.
-- JS_* functions are provided by emulator/emu.js. The test-script side (sim.*) is at the end.

local sethook, tointeger = debug.sethook, math.tointeger
local function I(x) if type(x) == "number" then return tointeger(x) or x end return x end

local App, APP_ID
local crashed = false
local cbs = {}          -- widget id -> press fn
local list_cbs = {}     -- list id -> { row -> fn }
local heartbeat         -- { period, next }
local timers = {}       -- handle -> { period|nil, next, fn }
local pending = {}      -- deferred callbacks (emoji, net)
local input_cb          -- the open ui.input prompt's callback
local ring = {}         -- rx_log ring, newest first
local last_send_ms = -1e9

-- ---------- budget-guarded calls ----------
local function guarded(name, f, ...)
  if crashed or not f then return true end
  local budget = (name == "on_open" or name == "load") and 500000 or 100000
  local count = 0
  sethook(function()
    count = count + 1000
    if count > budget then error("instruction budget exceeded (app tick too long)", 2) end
  end, "", 1000)
  local ok, err = pcall(f, ...)
  sethook()
  JS_ops(name, count)
  if not ok then
    crashed = true
    JS_error(name, tostring(err))
  end
  return ok
end

-- ---------- wada.ui ----------
local ui = {}
ui.colors = { bg = 0x000000, panel = 0x16191F, text = 0xF2F4F7, sub = 0x8A919C,
              accent = 0x3DD6C6, good = 0x4CD964, bad = 0xFF5A5F, warn = 0xE8A33D, border = 0x2A2F38 }

local function handle(id)
  local h = {}
  function h:set(t) JS_w(id, "set", tostring(t)) end
  function h:color(c) JS_w(id, "color", c) end
  function h:pos(x, y) JS_w(id, "pos", x, y) end
  function h:bg(f, b) JS_w(id, "bg", f, b) end
  function h:width(px, al) JS_w(id, "width", px, al) end
  function h:on_press(fn) cbs[id] = fn; JS_w(id, "press") end
  function h:remove() JS_w(id, "remove") end
  return h
end

function ui.label(text, x, y, size, color, bold)
  return handle(I(JS_new("label", tostring(text), x or 0, y or 0, size or 14, color or ui.colors.text, bold and 1 or 0)))
end
function ui.button(text, x, y, w, h, fn)
  local id = I(JS_new("button", tostring(text), x, y, w, h))
  cbs[id] = fn
  return handle(id)
end
function ui.panel(x, y, w, h, c, r)
  local id = I(JS_new("panel", "", x, y, w, h, c or ui.colors.panel, r or 8))
  local p = {}
  function p:pos(a, b) JS_w(id, "pos", a, b) end
  function p:color(f, b) JS_w(id, "color", f, b) end
  function p:size(a, b) JS_w(id, "size", a, b) end
  return p
end
function ui.canvas(w, h)
  local id = I(JS_new("canvas", "", 0, 0, w, h))
  local cv = {}
  -- strict like a C binding using luaL_checkinteger (3.0 passes, 3.5 is an error).
  -- The check runs in JS so it does not eat the app's instruction budget.
  for _, op in ipairs({ "fill", "rect", "line", "circle", "text", "pos" }) do
    cv[op] = function(self, ...)
      local e = JS_cv(id, op, ...)
      if e then error(e, 2) end
    end
  end
  return cv
end
function ui.list(x, y, w, h)
  local id = I(JS_new("list", "", x, y, w, h))
  list_cbs[id] = {}
  local L = {}
  function L:add(text, fn) local i = I(JS_w(id, "add", tostring(text))); list_cbs[id][i] = fn; return i end
  function L:set(i, t) JS_w(id, "set", i, tostring(t)) end
  function L:color(i, c) JS_w(id, "color", i, c) end
  function L:select(i) JS_w(id, "select", i) end
  function L:selected() return I(JS_w(id, "selected")) end
  function L:count() return I(JS_w(id, "count")) end
  function L:clear() JS_w(id, "clear"); list_cbs[id] = {} end
  function L:pos(a, b) JS_w(id, "pos", a, b) end
  return L
end
function ui.chart(points)
  local id = I(JS_new("chart", ""))
  local ch = {}
  function ch:push(v) JS_w(id, "push", v) end
  function ch:fill(t) JS_w(id, "clearpts"); for _, v in ipairs(t) do JS_w(id, "push", v) end end
  function ch:range(a, b) JS_w(id, "range", a, b) end
  function ch:axis() end
  function ch:pos(x, y) JS_w(id, "pos", x, y) end
  if points then ch:fill(points) end
  return ch
end
function ui.input(title, initial, cb, max_len)
  if type(cb) ~= "function" then error("input: cb must be a function", 2) end
  if input_cb then error("an input prompt is already open", 2) end
  input_cb = cb
  JS_input(tostring(title or ""), tostring(initial or ""), math.max(1, math.min(2000, max_len or 63)))
end
function __input_done(text) local cb = input_cb; input_cb = nil; guarded("input callback", cb, text) end
function ui.emoji(cb) pending[#pending + 1] = function() guarded("emoji callback", cb, nil) end end
function ui.text_w(t, size) return I(JS_textw(tostring(t), size or 14)) end
function ui.text_lines(t, width, size) return I(JS_textlines(tostring(t), width, size or 14)) end
local TH = { [12] = 15, [14] = 17, [16] = 20, [24] = 29 }
function ui.text_h(size) return TH[size or 14] or 17 end
local map_open = false
function ui.clear() JS_clear(); cbs = {}; list_cbs = {}; map_open = false end
function ui.scroll(on) end
function ui.image() return nil, "unsupported format" end

-- ---------- wada.sys ----------
local sys = {}
function sys.millis() return I(JS_millis()) end
function sys.epoch() return I(JS_epoch()) end
function sys.datetime()
  local s = JS_dt()
  if not s then return nil end
  local t, k = {}, { "year", "month", "day", "hour", "min", "sec", "wday" }
  local i = 1
  for n in s:gmatch("%-?%d+") do t[k[i]] = I(tonumber(n)); i = i + 1 end
  return t
end
function sys.toast(m) JS_toast(tostring(m)) end
function sys.board() return { w = 320, h = 216, touch = not JS_notouch(), keyboard = true, trackball = not JS_notouch(), gps = true } end
local CAPS = { sdk_ext = true, keyboard = true, touch = true, sd = true, sd_list = false, sd_clean = false,
  audio = false, audio_wav = false, audio_mp3 = false, audio_sd = false, compass = false, accel = false,
  discover = true, input = true, rx_identity = true, list = true, packets = true, paths = true, last_hop = true,
  i2c = false, gps_nmea = false, ping = true, sensors = false, map = true, measure = false, widget = true,
  panel = true, audio_events = false, image = false, input_len = 2000, epaper = false, request = false,
  https = false, press = true, export = true, tap = true }
function sys.caps()
  local c = {}; for k, v in pairs(CAPS) do c[k] = v end
  if JS_notouch() then c.touch, c.tap = false, false end   -- M9 mode: a board with no touch screen
  if JS_oldfw() then c.tap, c.export = nil, nil end                        -- beta_112: no app.on_tap yet
  return c
end
function __has_input() return App ~= nil and App.on_input ~= nil end
function sys.random(a, b) if b then return math.random(a, b) end return math.random(a) end
function sys.beep() JS_log("beep") end
function sys.lock() JS_toast("(screen lock)") end
function sys.tr(s) return s end
function sys.battery() local p = I(JS_batt()); return { mv = 3300 + p * 9, pct = p, charging = JS_charging() and true or false } end
-- simulated GPS (the emulator's GPS card); nil = no fix, as indoors on a real device
function sys.gps()
  local la, lo, sats = (JS_gps() or ""):match("^(-?%d+),(-?%d+),(%d+)$")
  if not la then return nil end
  la, lo = I(tonumber(la)), I(tonumber(lo))
  return { lat = la / 1e6, lon = lo / 1e6, lat_e6 = la, lon_e6 = lo, sats = I(tonumber(sats)), alt_m = 120, time = I(JS_epoch()) }
end
function sys.env() return nil end
function sys.keep_awake(on) JS_log("keep_awake(" .. tostring(on) .. ")") end

-- ---------- wada.timer ----------
local timer = {}
local next_handle = 0
local function new_timer(period, delay, fn)
  next_handle = next_handle + 1
  local count = 0
  for _ in pairs(timers) do count = count + 1 end
  if count >= 8 then error("too many timers (max 8 per app)", 3) end
  local h = { id = next_handle }
  timers[h] = { period = period, next = sys.millis() + delay, fn = fn }
  function h:stop() timers[h] = nil end
  return h
end
function timer.every(ms, fn)
  ms = math.max(33, ms)
  if fn then return new_timer(ms, ms, fn) end
  heartbeat = { period = ms, next = sys.millis() + ms }
end
function timer.after(ms, fn) return new_timer(nil, ms, fn) end
function timer.stop(h) if h then timers[h] = nil else heartbeat = nil end end

-- ---------- wada.store (per app, ~2 KB, lines < 192 bytes) ----------
local store = {}
function store.get(k, d)
  local v = JS_sget(APP_ID, tostring(k))
  if v == nil then return d end
  return tonumber(v) or v
end
function store.set(k, v)
  k = tostring(k)
  if v == nil then JS_sdel(APP_ID, k) return end
  v = tostring(v)
  if #k + #v + 2 >= 192 then JS_log("WARN store: '" .. k .. "' line is " .. (#k + #v + 2) .. " bytes, device would drop it") return end
  JS_sset(APP_ID, k, v)
end

-- ---------- wada.fs (private folder, 32 KB files, ~1 write/s) ----------
local fs = {}
local last_write = -1e9
local function write_ok()
  local now = sys.millis()
  if now - last_write < 1000 then return false end
  last_write = now
  return true
end
function fs.read(name, off, len)
  local s = JS_fget(APP_ID, name)
  if s == nil then return nil end
  off = off or 0
  return s:sub(off + 1, off + math.min(len or 32768, 32768)), #s
end
function fs.write(name, data)
  if not write_ok() then return false, "too fast" end
  if #data > 32768 then return false, "too big" end
  JS_fset(APP_ID, name, data); return true
end
function fs.append(name, data)
  if not write_ok() then return false, "too fast" end
  if #data > 32768 then return false, "too big" end      -- the cap is per write: an appended file may grow past it
  local s = (JS_fget(APP_ID, name) or "") .. data
  JS_fset(APP_ID, name, s); return true
end
function fs.list()
  local out = {}
  for n, size in tostring(JS_flist(APP_ID)):gmatch("([^/\n]+)/(%d+)") do out[#out + 1] = { name = n, size = I(tonumber(size)) } end
  return out
end
function fs.remove(name) JS_fset(APP_ID, name, nil) end
function fs.export(name) JS_log("export " .. name); return APP_ID .. "-" .. name end

-- ---------- wada.mesh ----------
local mesh = { NODE_CHAT = 1, NODE_REPEATER = 2, NODE_ROOM = 3, NODE_SENSOR = 4 }
function mesh.stats()
  local s = {}
  for _, k in ipairs({ "rssi", "noise", "rx_air_s", "tx_air_s", "rx_pkts", "rx_err", "tx_budget_ms",
                       "rx_events", "rx_dropped", "tx_pkts", "freq", "bw", "sf", "duty_pct" }) do
    s[k] = I(JS_stat(k))
  end
  return s
end
function mesh.self()
  local la, lo = JS_self():match("^(-?%d+),(-?%d+)$")
  la, lo = I(tonumber(la)), I(tonumber(lo))
  return { name = "Emulator", pubkey = "e0e0e0e0", lat = la / 1e6, lon = lo / 1e6, lat_e6 = la, lon_e6 = lo }
end
function mesh.contacts(off, limit)
  local out = {}
  local n = I(JS_contact_count())
  off = off or 0
  for i = off + 1, math.min(n, off + (limit or 100)) do
    local name, pk, ty, ago, la, lo = JS_contact(i - 1):match("^(.-)|(%x+)|(%d+)|(%d+)|(-?%d+)|(-?%d+)$")
    la, lo = I(tonumber(la)), I(tonumber(lo))
    out[#out + 1] = { name = name, pubkey = pk, type = I(tonumber(ty)), ago_s = I(tonumber(ago)), flags = 0, favorite = false,
                      lat = la / 1e6, lon = lo / 1e6, lat_e6 = la, lon_e6 = lo }
  end
  return out
end
function mesh.contact_count() return I(JS_contact_count()) end
function mesh.rx_log() local o = {}; for i, p in ipairs(ring) do o[i] = p end; return o end
function mesh.channels() local o = {}; for c in tostring(JS_channels()):gmatch("[^,]+") do o[#o + 1] = c end; return o end
function mesh.discovered() return {} end
function mesh.discover_clear() end
function mesh.repeats() return 0, {} end

local function permission(what) return JS_confirm(APP_ID, what) and true or false end   -- remembered per app, as on a device
local sim_events            -- what the app sent, for the test script
-- channel posts: 3 in a row, then 1 a minute (a bucket of 3 that refills one per 60 s);
-- the same text to the same channel within 10 minutes is refused
local ch_tokens, ch_refill, recent = 3, 0, {}
local function tx(kind, what, target, text)
  if not permission(what) then return false, "permission denied" end
  local now = sys.millis()
  local limits = JS_limits()
  if limits and now - last_send_ms < 5000 then return false, "too fast" end
  if text and #text > 180 then return false, "bad length" end
  if kind == "channel" then
    if ch_refill == 0 then ch_refill = now end
    while ch_tokens < 3 and now - ch_refill >= 60000 do ch_tokens = ch_tokens + 1; ch_refill = ch_refill + 60000 end
    if ch_tokens >= 3 then ch_refill = now end
    local key = target .. "|" .. text
    if limits and recent[key] and now - recent[key] < 600000 then return false, "duplicate" end
    if limits and ch_tokens <= 0 then return false, "rate limited", I((60000 - (now - ch_refill)) // 1000 + 1) end
    ch_tokens = math.max(0, ch_tokens - 1)
    recent[key] = now
    -- MeshCore caps the on-air line "Name: text" at 160 characters and cuts the rest silently
    local room = 160 - #mesh.self().name - 2
    if #text > room then JS_log("WARN cut on air: " .. #text .. " characters, only " .. room .. " fit after the node name"); text = text:sub(1, room) end
  end
  last_send_ms = now
  JS_tx(kind, tostring(target), tostring(text or ""))
  if sim_events then sim_events[#sim_events + 1] = { kind = kind, to = tostring(target), text = tostring(text or "") } end
  return true, "fp" .. now
end
function mesh.send(ch, text) return tx("channel", "Post to channels as me", ch, text) end
function mesh.send_dm(to, text) return tx("dm", "Send private messages as me", to, text) end
function mesh.discover() return tx("discover", "Send discovery probes", "*", nil) end
function mesh.ping(who) return tx("ping", "Send discovery probes", who, nil) end

-- ---------- wada.map (one view per app, OSM tiles, markers and lines) ----------
local map = {}
function map.view(x, y, w, h)
  if map_open then error("map view already open: one per app", 2) end
  map_open = true
  local id = I(JS_new("map", "", x, y, w, h))
  local v = {}
  function v:center(lat, lon, z) JS_w(id, "center", lat, lon, z) end
  function v:zoom(z) if z then JS_w(id, "center", nil, nil, z) else return I(JS_w(id, "getzoom")) end end
  function v:marker(lat, lon, c, s) return JS_w(id, "marker", lat, lon, c, s) == 1 end
  function v:line(a, b, c, d, col, wid) JS_w(id, "mline", a, b, c, d, col, wid) end
  function v:clear() JS_w(id, "mclear") end
  function v:to_screen(lat, lon)
    local x, y = JS_w(id, "proj", lat, lon):match("^(-?[%d.]+),(-?[%d.]+)$")
    return tonumber(x), tonumber(y)
  end
  function v:to_latlon(px, py)
    local la, lo = JS_w(id, "unproj", px, py):match("^(-?[%d.]+),(-?[%d.]+)$")
    return tonumber(la), tonumber(lo)
  end
  function v:tiles() return I(JS_w(id, "tiles")) end
  function v:redraw() end
  function v:close() JS_w(id, "remove"); map_open = false end
  return v
end

-- ---------- wada.widget / geo ----------
local widget = {}
local last_widget = -1e9
function widget.set(t)
  local now = sys.millis()
  if now - last_widget < 1000 then return false end
  last_widget = now
  local function cut(s, n) s = s and tostring(s) or ""; if #s > n then JS_log("WARN widget: '" .. s .. "' over " .. n .. " chars, truncated"); s = s:sub(1, n) end return s end
  local sp = ""
  if type(t.spark) == "table" then
    local v = {}
    for i = math.max(1, #t.spark - 23), #t.spark do v[#v + 1] = tostring(math.floor(t.spark[i])) end
    sp = table.concat(v, ",")
  end
  JS_widget(cut(t.title, 23), cut(t.value, 15), cut(t.line, 47), t.bar or -1, sp)
  return true
end
function widget.clear() JS_widget("", "", "", -1) end

local geo = {}
local R = 6371000
function geo.distance(a1, o1, a2, o2)
  local p1, p2 = math.rad(a1), math.rad(a2)
  local dp, dl = p2 - p1, math.rad(o2 - o1)
  local h = math.sin(dp / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
  return 2 * R * math.asin(math.sqrt(h))
end
function geo.bearing(a1, o1, a2, o2)
  local p1, p2, dl = math.rad(a1), math.rad(a2), math.rad(o2 - o1)
  local y = math.sin(dl) * math.cos(p2)
  local x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
  return (math.deg(math.atan(y, x)) + 360) % 360
end
function geo.cardinal(d) local n = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }; return n[math.floor((d % 360) / 45 + 0.5) % 8 + 1] end

wada = { ui = ui, sys = sys, timer = timer, store = store, fs = fs, mesh = mesh, widget = widget, geo = geo, map = map,
         input = {}, net = { http_get = function(u, cb) pending[#pending + 1] = function() guarded("net callback", cb, -1, nil) end end,
                             http_post = function(u, b, ct, cb) pending[#pending + 1] = function() guarded("net callback", cb or ct, -1, nil) end end } }

-- ---------- host entry points (called from JS) ----------
local function sandbox()
  return { wada = wada, math = math, string = string, table = table, utf8 = utf8,
    pairs = pairs, ipairs = ipairs, select = select, pcall = pcall, xpcall = xpcall, error = error, assert = assert,
    tostring = tostring, tonumber = tonumber, type = type, next = next, setmetatable = setmetatable,
    getmetatable = getmetatable, rawget = rawget, rawset = rawset, rawequal = rawequal, rawlen = rawlen,
    print = function(...) local t = {}; for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end; JS_log(table.concat(t, " ")) end }
end

local fs_export = fs.export
function __load(id, src)
  fs.export = not JS_oldfw() and fs_export or nil           -- beta_112 has no wada.fs.export
  APP_ID, App, crashed = id, nil, false
  cbs, list_cbs, timers, pending, heartbeat = {}, {}, {}, {}, nil
  input_cb = nil
  map_open = false                                           -- closing an app closes its map
  local chunk, err = load(src, "=" .. id .. ".lua", "t", sandbox())
  if not chunk then JS_error("load", err) return false end
  local result
  local ok = guarded("load", function() result = chunk() end)
  if not ok then return false end
  if type(result) ~= "table" then
    JS_error("load", "the file did not return a table: check it ends with 'return app'")
    return false
  end
  App = result
  return true
end

function __open(w, h) if App then guarded("on_open", App.on_open, I(w), I(h)) end end
function __close() if App and not crashed then guarded("on_close", App.on_close) end App = nil end

function __frame()
  if not App or crashed then return end
  local now = sys.millis()
  while #pending > 0 do table.remove(pending, 1)() end
  for h, t in pairs(timers) do
    if now >= t.next then
      if t.period then t.next = now + t.period else timers[h] = nil end
      if not guarded("timer", t.fn) then return end
    end
  end
  if heartbeat and now >= heartbeat.next then
    heartbeat.next = now + heartbeat.period
    guarded("on_tick", App.on_tick)
  end
end

function __packet(rssi, snr, hops, last_hop, pubkey, route, pathstr)
  local p = { ago_ms = 0, type = pubkey and 4 or 2, rssi = I(rssi), snr = I(snr), hops = I(hops),
              route = I(route), len = 40, last_hop = last_hop, pubkey = pubkey }
  if pathstr and #pathstr > 0 then                 -- floods carry the repeaters so far, first one first
    p.path = {}
    for h in pathstr:gmatch("%x+") do p.path[#p.path + 1] = h end
  end
  table.insert(ring, 1, p)
  if #ring > 16 then ring[17] = nil end
  if App and not crashed then guarded("on_packet", App.on_packet, p) end
end

-- hops < 0: a direct message, which arrives with no hops or path (as the firmware sends it)
-- The read permissions are never prompted on a device: they are switches in Settings > App permissions
function __message(kind, channel, sender, text, hops, pathstr)
  if not App or crashed or not App.on_message then return end
  if not JS_readperm(kind) then
    JS_log("WARN dropped: " .. (kind == "channel" and "Read channel messages" or "Read private messages") .. " is off for " .. APP_ID)
    return
  end
  local ev = { kind = kind, channel = channel or "", sender = sender, text = text }
  if hops == nil then ev.hops, ev.path = 1, { "c5" }
  elseif hops >= 0 then
    ev.hops, ev.path = I(hops), {}
    for h in tostring(pathstr or ""):gmatch("%x+") do ev.path[#ev.path + 1] = h end
  end
  guarded("on_message", App.on_message, ev)
end

function __input(kind, a, b)
  if not App or crashed then return end
  if kind == "tap" or kind == "long" then
    if App.on_tap and not JS_oldfw() then guarded("on_tap", App.on_tap, { type = kind, x = I(a), y = I(b) }) end
    return
  end
  local ev = { type = kind }
  if kind == "key" then ev.key = a elseif kind == "swipe" then ev.dir = a else ev.x, ev.y = I(a), I(b) end
  if App.on_input then guarded("on_input", App.on_input, ev) end
end

function __press(id) guarded("button", cbs[I(id)]) end
function __list(id, row) local t = list_cbs[I(id)]; if t then guarded("list", t[I(row)]) end end
function __crashed() return crashed end

-- ---------- test scripts: a second small Lua program that plays the rest of the mesh ----------
-- It runs beside the app with the sim.* calls below and no access to wada.*. What it sends is
-- queued and delivered after its own callback, so the app's budget and the script's never mix.
function __check(name, src)                                    -- compile only: the error text, or nil
  local ok, err = load(src, "=" .. name, "t", {})
  if not ok then return tostring(err) end
end

local sim_on, sim_timers, sim_btn, sim_send, sim_out, sim_id = false, {}, {}, {}, {}, 0
function __sim_stop()
  sim_on, sim_timers, sim_btn, sim_send, sim_out, sim_events = false, {}, {}, {}, {}, nil
  JS_simclear()
end
local function sim_guard(f, ...)
  local count = 0
  sethook(function()
    count = count + 1000
    if count > 2000000 then error("the test script took too long", 2) end
  end, "", 1000)
  local ok, err = pcall(f, ...)
  sethook()
  if not ok then __sim_stop(); JS_simerror(tostring(err)) end
  return ok
end

local sim = {}
local function pathstr(p)
  if type(p) == "table" then p = table.concat(p, ",") end
  return p and tostring(p) or nil
end
function sim.message(t)
  if type(t) ~= "table" or t.text == nil then error("sim.message needs { text = ..., channel = ..., from = ... }", 2) end
  sim_out[#sim_out + 1] = { "m", "channel", tostring(t.channel or "Public"), tostring(t.from or "Friend"), tostring(t.text), pathstr(t.path) or "c5" }
end
function sim.dm(t)
  if type(t) ~= "table" or t.text == nil then error("sim.dm needs { text = ..., from = ... }", 2) end
  sim_out[#sim_out + 1] = { "m", "dm", "", tostring(t.from or "Friend"), tostring(t.text), pathstr(t.path) or "" }
end
function sim.packet(t)
  t = t or {}
  sim_out[#sim_out + 1] = { "p", t.advert and "advert" or "pkt", t.rssi, t.snr, pathstr(t.path) }
end
local function sim_timer(sec, fn, period)
  if type(fn) ~= "function" then error("a function is needed", 3) end
  sim_id = sim_id + 1
  sim_timers[sim_id] = { next = sys.millis() + math.max(0.05, sec) * 1000, period = period, fn = fn }
  return sim_id
end
function sim.after(sec, fn) return sim_timer(sec, fn) end
function sim.every(sec, fn) return sim_timer(sec, fn, math.max(0.05, sec) * 1000) end
function sim.stop(id) if id then sim_timers[id] = nil end end
function sim.on_send(fn) sim_send[#sim_send + 1] = fn end
function sim.button(label, fn)
  sim_id = sim_id + 1; sim_btn[sim_id] = fn
  JS_simbutton("button", tostring(label), sim_id, false)
end
function sim.toggle(label, on)
  sim_id = sim_id + 1
  local id = sim_id
  JS_simbutton("toggle", tostring(label), id, on and true or false)
  return function() return JS_simtoggle(id) and true or false end
end
function sim.log(...)
  local t = {}
  for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
  JS_log("script: " .. table.concat(t, " "))
end
function sim.random(a, b) if b then return math.random(a, b) elseif a then return math.random(a) end return math.random() end
function sim.pick(t) return t[math.random(#t)] end
function sim.hex(n) local s = {}; for i = 1, n do s[i] = string.format("%x", math.random(0, 15)) end return table.concat(s) end
function sim.epoch() return I(JS_epoch()) end
function sim.date(days)
  local y, m, d = tostring(JS_date(days or 0)):match("(%d+) (%d+) (%d+)")
  return { year = I(tonumber(y)), month = I(tonumber(m)), day = I(tonumber(d)) }
end
function sim.gps(lat, lon)
  if lat then JS_gpsset(lat, lon) return end
  local a, b = tostring(JS_gpsget()):match("^(%S+) (%S+)$")
  return tonumber(a), tonumber(b)
end
function sim.go(lat, lon, mps, label) JS_go(lat, lon, mps or 1.5, tostring(label or "script journey")) end
function sim.locator(lat, lon) return JS_locator(lat, lon) end
function sim.channel(name) JS_addchannel(tostring(name)) end
function sim.node(t) JS_node(tostring(t.name or "Node"), tostring(t.hash or sim.hex(2)), t.type or 2, t.lat, t.lon) end
function sim.nodes()
  local o = {}
  for i = 1, I(JS_contact_count()) do
    local name, pk, ty, _, la, lo = JS_contact(i - 1):match("^(.-)|(%x+)|(%d+)|(%d+)|(-?%d+)|(-?%d+)$")
    o[i] = { name = name, hash = pk:sub(1, 2), type = I(tonumber(ty)), lat = tonumber(la) / 1e6, lon = tonumber(lo) / 1e6 }
  end
  return o
end
function sim.store(key) local v = JS_sget(APP_ID, tostring(key)); return tonumber(v) or v end
function sim.app() return App and APP_ID or nil end

local function sim_flush()
  local out = sim_out
  sim_out = {}
  for _, m in ipairs(out) do
    if m[1] == "m" then JS_simmsg(m[2], m[3], m[4], m[5], m[6]) else JS_simpkt(m[2], m[3], m[4], m[5]) end
  end
end

function __sim_load(src)
  __sim_stop()
  local env = sandbox()
  env.wada, env.sim, env.geo = nil, sim, geo
  env.print = sim.log
  local chunk, err = load(src, "=test script", "t", env)
  if not chunk then JS_simerror(tostring(err)) return false end
  sim_on, sim_events = true, {}
  return sim_guard(chunk)                    -- anything it sent goes out on the next step, once the app is open
end
function __sim_step()
  if not sim_on then return end
  local ev = sim_events
  sim_events = {}
  for _, e in ipairs(ev) do for _, fn in ipairs(sim_send) do if not sim_guard(fn, e) then return end end end
  local now, due = sys.millis(), {}
  for id, t in pairs(sim_timers) do if now >= t.next then due[#due + 1] = id end end
  table.sort(due)
  for _, id in ipairs(due) do
    local t = sim_timers[id]
    if t then
      if t.period then t.next = now + t.period else sim_timers[id] = nil end
      if not sim_guard(t.fn) then return end
    end
  end
  sim_flush()
end
function __sim_press(id)
  if sim_on and sim_btn[I(id)] and sim_guard(sim_btn[I(id)]) then sim_flush() end
end
