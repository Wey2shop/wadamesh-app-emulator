-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: live numbers on pages you flick between with tabs: tiles, bars, a graph, and a home screen widget.
-- Left and right change the tab (or tap one). Add a page by adding a line to TABS.

-- ======================================================================================
-- UI KIT: the same in every template. You can leave it alone and scroll down to YOUR APP.
--
--   show{ title = "Menu", text = "...", rows = { { "Settings >", open_settings }, ... } }     a list page
--   show{ title = "Home", draw = fn, menu = open_menu, back = fn, tick = fn, tap = fn(x, y),
--         keys = { ok = fn, up = fn, down = fn, left = fn, right = fn, m = fn }, typed = fn(letter) }    a drawn page
--   button("Save", x, y, w, h, fn)   inside draw: a button to tap      redraw()   draw the page again soon
--   ask(title, start_text, fn, max)  the typing window                 toast(text)   a short message
--   confirm(title, text, "Yes, delete", yes, no)                       choose(title, options, current, fn, back)
--   fit(text, w, size)  cut to a width                                 para(text, x, y, w, size, color, bottom)  wrapped
--   save_soon("file.txt", function() return text end)                  save_value(key, text), load_value(key, default)
--
-- It works by touch on the T-Deck and by keys on the ThinkNode M9, where Right opens the menu and Left goes back.
local app = {}
local ui, sys, store, mesh, fs = wada.ui, wada.sys, wada.store, wada.mesh, wada.fs
local floor, min, max = math.floor, math.min, math.max
local caps = sys.caps()
local TOUCH = caps.touch ~= false
local BG, PANEL, BOX, MINE, EDGE = 0x0D121B, 0x060A18, 0x1B2230, 0x17324A, 0x46515F
local WHITE, GREY, GOLD, CYAN, GREEN, RED = 0xFFFFFF, 0x8A919C, 0xFFC94A, 0x5FD7E8, 0x4DD07A, 0xFF6B6B
local W, H, HEAD = 320, 218, 26            -- the page, and the height of the title bar
local cv, list, page                       -- one canvas and one list, reused: a canvas's memory is only freed on closing
local btns, dirty, ok_next, ok_ms = {}, false, nil, -1e9
local to_save, save_ms = {}, -1e9
local finger = { on = TOUCH and not caps.tap, enter = -1e9 }     -- beta_112 has no app.on_tap: build taps from down and up

local function toast(text) sys.toast(text) end
local function redraw() dirty = true end
local function clean(s, n) return (tostring(s or ""):gsub("%c+", " "):gsub("^%s+", ""):gsub("%s+$", "")):sub(1, n or 200) end
local function fit(s, w, size)
  if ui.text_w(s, size) <= w then return s end
  local lo, hi = 0, #s
  while lo < hi do
    local mid = (lo + hi + 1) // 2
    if ui.text_w(s:sub(1, mid) .. "..", size) <= w then lo = mid else hi = mid - 1 end
  end
  return s:sub(1, lo) .. ".."
end
local function wrap(text, w, size)
  local out, line = {}, ""
  for word in text:gmatch("%S+") do
    word = fit(word, w, size)
    local try = line == "" and word or line .. " " .. word
    if line ~= "" and ui.text_w(try, size) > w then out[#out + 1] = line; line = word else line = try end
  end
  if line ~= "" then out[#out + 1] = line end
  return out
end
local function para(text, x, y, w, size, color, bottom)      -- returns the y below it
  local lh = ui.text_h(size)
  for _, l in ipairs(wrap(text, w, size)) do
    if y + lh > (bottom or H) then break end
    cv:text(x, y, l, color, size)
    y = y + lh
  end
  return y
end
local function button(text, x, y, w, h, fn)
  btns[#btns + 1] = { x = x, y = y, w = w, h = h, fn = fn }
  cv:rect(x, y, w, h, 0x2A323C, true, 6)
  cv:rect(x, y, w, h, EDGE, false, 6)
  cv:text(x + (w - ui.text_w(text, 14)) // 2, y + (h - ui.text_h(14)) // 2, text, WHITE, 14)
end

local function rows_top(n) return max(HEAD + 20, H - n * (ui.text_h(12) + 14) - 8) end
local function draw_page()
  dirty, btns = false, {}
  cv:fill(BG)
  if page.draw then page.draw() end
  if page.rows then
    local top = rows_top(#page.rows)
    cv:rect(0, top, W, H - top, 0x16191F)
    if page.text then para(page.text, 10, HEAD + 4, W - 20, 12, GREY, top) end
  end
  cv:rect(0, 0, W, HEAD, PANEL)                              -- last, over anything that sticks out
  local label = page.menu and (page.menu_label or (TOUCH and "Menu" or "Menu >"))
  local mw = label and ui.text_w(label, 14) + 14 or 0
  cv:text(8, 4, fit(page.title or "", W - mw - 20, 16), WHITE, 16)
  if label then button(label, W - mw - 4, 3, mw, 20, page.menu) end
end

local on_key
local function show(p)
  if page and page.leave then page.leave() end
  page, ok_next, ok_ms = p, nil, sys.millis()                -- the end of an OK press must not act on the new page
  if not cv then cv = ui.canvas(W, H); cv:pos(0, 0) end
  if list then list:clear(); list:pos(W + 20, 0) end
  draw_page()
  if p.rows then
    if not list then list = ui.list(8, HEAD + 24, W - 16, H - HEAD - 26) end
    list:pos(8, rows_top(#p.rows) + 4)
    for _, r in ipairs(p.rows) do list:add(r[1], function() if r[2] then r[2]() end end) end
    if p.select then list:select(p.select) end
  end
  if not TOUCH then app.on_input = not p.rows and on_key or nil end     -- the M9's cursor walks a list only without on_input
end

local function ask(title, start, fn, n)
  ui.input(title, tostring(start or ""), function(t) if t then fn(clean(t, n)) end redraw() end, n or 60)
end
local function confirm(title, text, yes_text, yes, no)
  show{ title = title, text = text, rows = { { "No", no }, { yes_text, yes } } }
end
local function choose(title, options, current, fn, back)
  local rows, at = {}, nil
  for i, o in ipairs(options) do
    if o == current then at = i end
    rows[i] = { (o == current and "* " or "") .. o, function() fn(o, i) end }
  end
  rows[#rows + 1] = { "< Back", back }
  show{ title = title, rows = rows, select = at }
end

local function load_value(key, default) return tostring(store.get(key, "")):match("^=(.*)$") or default end
local function save_value(key, text) store.set(key, "=" .. text) end      -- the = keeps "007" from coming back as the number 7
local function save_soon(name, fn) to_save[name] = fn end                 -- files take one write a second
local function save_files(now)
  if now - save_ms < 1200 then return end
  local name, fn = next(to_save)
  if not name then return end
  save_ms = now
  if fs.write(name, fn()) then to_save[name] = nil end
end

local function press(k)
  local p = page
  local f = p.keys and p.keys[k]
  if f then f()
  elseif #k == 1 and p.typed then p.typed(k)
  elseif k == "right" and p.menu and not TOUCH then p.menu()
  elseif (k == "backspace" or (k == "left" and not TOUCH)) and p.back then p.back()
  else return end
  redraw()
end
on_key = function(ev)
  local t, now = ev.type, sys.millis()
  if finger.on then
    if t == "down" then finger.at = { x = ev.x, y = ev.y, page = page }; return
    elseif t == "up" then
      local d = finger.at
      finger.at = nil
      if d and now - finger.enter > 300 and math.abs(ev.x - d.x) <= 12 and math.abs(ev.y - d.y) <= 12 then finger.tap = d end
      return
    elseif t == "swipe" then finger.at = nil
    elseif ev.key == "enter" then finger.enter, finger.tap = now, nil end
  end
  local k = t == "swipe" and ev.dir or t == "key" and ev.key or nil
  if k == "enter" or (t == "up" and not TOUCH) then          -- OK on the M9 comes as down, up and enter: count it once
    if now - ok_ms >= 400 then ok_ms, ok_next = now, page end
  elseif k then
    if #k == 1 then ok_ms = -1e9 end                         -- Enter counts straight after typing
    press(k)
  end
end
app.on_input = on_key
function app.on_tap(ev)
  if ev.type == "long" then if page.hold then page.hold(ev.x, ev.y); redraw() end return end
  for _, b in ipairs(btns) do
    if ev.x >= b.x - 3 and ev.x <= b.x + b.w + 3 and ev.y >= b.y - 3 and ev.y <= b.y + b.h + 3 then b.fn(); redraw(); return end
  end
  if page.tap then page.tap(ev.x, ev.y); redraw() end
end
function app.on_open(w, h)
  W, H = w, h
  app.start()
  wada.timer.every(app.tick_ms or 250)
end
function app.on_tick()
  local t, p = finger.tap, ok_next
  finger.tap, ok_next = nil, nil
  if t and t.page == page then app.on_tap({ type = "tap", x = t.x, y = t.y }) end
  if p and p == page then press("ok") end                    -- on the tick, so the rest of the press can't pick a row
  if page.tick then page.tick() end
  save_files(sys.millis())
  if dirty then draw_page() end
end
function app.on_close()
  if app.stop then app.stop() end
  if page and page.leave then page.leave() end
  for name, fn in pairs(to_save) do fs.write(name, fn()) end
end
-- ================================ END OF THE UI KIT ==================================

-- YOUR APP

local TOP = HEAD + 26                                        -- below the tabs
local tab, per_10s, heard, last_mark = 1, {}, 0, 0
local recent = {}                                            -- the last few packets, newest first
local open_dash, open_menu
local widget_said

-- ---------- pieces to draw with ----------
local function tile(x, y, w, label, value, color)
  cv:rect(x, y, w, 46, BOX, true, 6)
  cv:text(x + 8, y + 4, label, GREY, 12)
  cv:text(x + 8, y + 20, fit(tostring(value), w - 14, 16), color or WHITE, 16)
end
local function bar(x, y, w, part, color)                     -- part: 0 empty, 1 full
  cv:rect(x, y, w, 10, 0x2A323C, true, 5)
  cv:rect(x, y, max(10, floor(w * min(1, max(0, part)))), 10, color, true, 5)
end
local function graph(x, y, w, h, values, color)
  cv:rect(x, y, w, h, BOX, true, 6)
  local top = 1
  for _, v in ipairs(values) do top = max(top, v) end
  for i = 2, #values do
    local x1, x2 = x + 6 + (i - 2) * (w - 12) // 23, x + 6 + (i - 1) * (w - 12) // 23
    cv:line(x1, y + h - 6 - values[i - 1] * (h - 12) // top, x2, y + h - 6 - values[i] * (h - 12) // top, color, 2)
  end
  cv:text(x + 8, y + 3, "most " .. top, GREY, 12)
end

-- ---------- the pages ----------
local TABS = {
  { "Radio", function()
    local s, w = mesh.stats(), (W - 24) // 2
    tile(8, TOP, w, "Signal", s.rssi and s.rssi .. " dBm" or "-", CYAN)
    tile(16 + w, TOP, w, "Noise", s.noise and s.noise .. " dBm" or "-")
    tile(8, TOP + 52, w, "Heard", s.rx_pkts or "-", GREEN)
    tile(16 + w, TOP + 52, w, "Errors", s.rx_err or "-", (s.rx_err or 0) > 0 and GOLD or WHITE)
  end },
  { "Packets", function()
    graph(8, TOP, W - 16, 64, per_10s, CYAN)
    cv:text(8, TOP + 68, "Every 10 seconds. The last ones:", GREY, 12)
    for i = 1, min(#recent, (H - TOP - 86) // 16) do
      cv:text(8, TOP + 68 + i * 16, fit(recent[i], W - 16, 12), WHITE, 12)
    end
  end },
  { "Device", function()
    local b, fix, t = sys.battery(), sys.gps(), sys.datetime()
    cv:text(8, TOP, "Battery " .. (b.pct or 0) .. "%" .. (b.charging and ", charging" or ""), WHITE, 14)
    bar(8, TOP + 20, W - 16, (b.pct or 0) / 100, (b.pct or 0) > 20 and GREEN or RED)
    cv:text(8, TOP + 42, fix and "GPS: " .. (fix.sats or 0) .. " satellites" or "GPS: no fix", fix and WHITE or GOLD, 14)
    cv:text(8, TOP + 64, t and string.format("%02d:%02d:%02d", t.hour, t.min, t.sec) or "Clock not set", WHITE, 24)
  end },
}

local function draw()
  local w = W // #TABS
  for i, t in ipairs(TABS) do
    local x = (i - 1) * w
    cv:rect(x, HEAD, w, 20, i == tab and MINE or PANEL)
    if i == tab then cv:rect(x, HEAD + 18, w, 2, CYAN) end
    cv:text(x + (w - ui.text_w(t[1], 12)) // 2, HEAD + 2, t[1], i == tab and WHITE or GREY, 12)
  end
  TABS[tab][2]()
end
local function turn(by) tab = (tab - 1 + by) % #TABS + 1 end

open_dash = function()
  local n = 0
  show{ title = "Dashboard", menu = open_menu, menu_label = not TOUCH and "OK: menu" or nil, draw = draw,
    keys = { left = function() turn(-1) end, right = function() turn(1) end, ok = not TOUCH and open_menu or nil },
    tap = function(x, y) if y < TOP then tab = min(#TABS, x // (W // #TABS) + 1) end end,
    tick = function() n = n + 1; if n % 4 == 0 then redraw() end end }        -- once a second
end
open_menu = function()
  show{ title = "Menu", rows = {
    { "Clear the graph", function() per_10s, recent = {}, {}; open_dash() end },
    { "Help", function() show{ title = "Help", text = "Left and right change the page, or tap a tab. Add the widget from your home screen's settings.", rows = { { "< Back", open_menu } } } end },
    { "< Back", open_dash },
  } }
end

function app.on_packet(p)
  heard = heard + 1
  table.insert(recent, 1, string.format("%d dBm   SNR %s   %d hops", floor(p.rssi or 0), tostring(p.snr or "?"), p.hops or 0))
  recent[9] = nil
end
local function every_10s()
  per_10s[#per_10s + 1] = heard
  if #per_10s > 24 then table.remove(per_10s, 1) end
  if caps.widget and widget_said ~= heard then                -- only when it changes: the widget is a file
    if wada.widget.set{ title = "Packets", value = tostring(heard), line = "in the last 10 seconds", spark = per_10s } ~= false then widget_said = heard end
  end
  heard = 0
end

function app.start()
  open_dash()
  wada.timer.every(10000, every_10s)
end

return app
