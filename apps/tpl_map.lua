-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: a map with places you can save, name and find again.
-- T-Deck: tap to look somewhere, + and - to zoom, the trackball moves the map.
-- ThinkNode M9: Up and Down zoom. OK swaps to moving the map with the arrows, and back. Right is the menu while zooming.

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

local FILE, MOST = "places.txt", 40
local FOOT = 26
local places = {}                                            -- { name, lat, lon }
local map, zoom, moving = nil, 13, false                     -- moving: the M9's arrows move the map
local me, look                                               -- where you are, and where you're looking (nil: at you)
local open_map, open_menu, open_places

local function save()
  save_soon(FILE, function()
    local out = {}
    for i, p in ipairs(places) do out[i] = string.format("%.5f %.5f %s", p.lat, p.lon, p.name) end
    return table.concat(out, "\n") .. "\n"
  end)
end
local function load_places()
  for line in (fs.read(FILE) or ""):gmatch("[^\n]+") do
    local lat, lon, name = line:match("^(%S+) (%S+) (.*)$")
    if tonumber(lat) and tonumber(lon) and #places < MOST then places[#places + 1] = { name = name, lat = tonumber(lat), lon = tonumber(lon) } end
  end
end

local function find_me()                                     -- GPS if there is a fix, or the position set on the device
  local fix = sys.gps()
  if fix then return { lat = fix.lat, lon = fix.lon } end
  local s = mesh.self()
  if s and s.lat and (s.lat ~= 0 or s.lon ~= 0) then return { lat = s.lat, lon = s.lon } end
end
local function centre() return look or me end
local function far(p)
  local c = centre()
  if not c then return "" end
  local m = wada.geo.distance(c.lat, c.lon, p.lat, p.lon)
  if m < 10 then return "here" end
  return (m < 1000 and floor(m) .. " m " or string.format("%.1f km ", m / 1000)) .. wada.geo.cardinal(wada.geo.bearing(c.lat, c.lon, p.lat, p.lon))
end

local function put_marks()                                   -- after every move: markers belong to one view of the map
  local c = centre()
  if not map or not c then return end
  map:center(c.lat, c.lon, zoom)
  map:clear()
  for _, p in ipairs(places) do map:marker(p.lat, p.lon, GOLD, 9) end
  if me then map:marker(me.lat, me.lon, CYAN, 11) end
  if look then map:marker(look.lat, look.lon, RED, 6) end
end
local function set_zoom(by) zoom = max(3, min(17, zoom + by)); save_value("zoom", tostring(zoom)); put_marks() end
local function look_at(lat, lon) look = { lat = lat, lon = lon }; put_marks() end
local function nudge(dx, dy)                                 -- a quarter of the map
  if not map or not centre() then return end
  local h = H - HEAD - FOOT
  look_at(map:to_latlon(W // 2 + dx * W // 4, h // 2 + dy * h // 4))
end
local function add_place()
  local c = centre()
  if not c then toast("No position yet"); return end
  if #places >= MOST then toast("Full: delete one first"); return end
  ask("Name this place", "", function(t)
    if t == "" then return end
    table.insert(places, 1, { name = t, lat = c.lat, lon = c.lon })
    save(); open_map(); toast("Saved " .. t)
  end, 24)
end

local function draw()
  if not map or not centre() then
    para(not map and "This firmware has no map for apps." or "Waiting for a position. Try outside, or set one on the device.", 12, 60, W - 24, 14, GOLD)
  end
  local y, near, d = H - FOOT, nil, nil
  cv:rect(0, y, W, FOOT, PANEL)
  local c = centre()
  for _, p in ipairs(c and places or {}) do
    local m = wada.geo.distance(c.lat, c.lon, p.lat, p.lon)
    if not d or m < d then near, d = p, m end
  end
  cv:text(8, y + 5, fit(near and near.name .. ": " .. far(near) or "No places yet: Menu > Save this place", TOUCH and W - 118 or W - 60, 12), near and GOLD or GREY, 12)
  if TOUCH then
    button("-", W - 104, y + 3, 30, 20, function() set_zoom(-1) end)
    button("+", W - 70, y + 3, 30, 20, function() set_zoom(1) end)
    button("Me", W - 36, y + 3, 32, 20, function() look = nil; put_marks() end)
  else cv:text(W - 46, y + 5, moving and "MOVE" or "ZOOM", moving and GOLD or CYAN, 12) end
end
local function arrow(dx, dy)
  return function()
    if TOUCH or moving then nudge(dx, dy)
    elseif dy ~= 0 then set_zoom(-dy)
    elseif dx > 0 then open_menu() end
  end
end

open_map = function()
  local n = 0
  local page_now = { title = "Places", menu = open_menu, menu_label = not TOUCH and "Menu >" or nil, draw = draw,
    leave = function() if map then map:close(); map = nil end end,       -- one map at a time, closed when you leave the page
    keys = { up = arrow(0, -1), down = arrow(0, 1), left = arrow(-1, 0), right = arrow(1, 0),
      ok = not TOUCH and function() moving = not moving end or nil,
      c = function() look = nil; put_marks() end },
    tap = function(x, y) if map and centre() and y > HEAD and y < H - FOOT then look_at(map:to_latlon(x, y - HEAD)) end end,
    tick = function()
      n = n + 1
      if n % 8 ~= 0 then return end                          -- every 2 seconds
      local p = find_me()
      if p and (not me or wada.geo.distance(me.lat, me.lon, p.lat, p.lon) > 5) then me = p; put_marks(); redraw() end
    end }
  me = find_me() or me
  show(page_now)
  if caps.map and wada.map then map = wada.map.view(0, HEAD, W, H - HEAD - FOOT) end
  put_marks(); redraw()
end

open_menu = function()
  show{ title = "Menu", rows = {
    { look and "Save the place you're looking at" or "Save this place", add_place },
    { "Places (" .. #places .. ") >", open_places },
    { "Show where I am", function() look = nil; open_map() end },
    { "Help", function() show{ title = "Help", rows = { { "< Back", open_menu } },
      text = TOUCH and "Tap the map to look somewhere, then Menu to save it. Blue is you, gold is saved." or "Up and Down zoom. OK swaps to moving the map with the arrows. Blue is you, gold is saved." } end },
    { "< Back to the map", open_map },
  } }
end
open_places = function()
  local rows = {}
  for i, p in ipairs(places) do
    rows[i] = { p.name .. "  " .. far(p), function()
      show{ title = p.name, text = string.format("%.5f, %.5f", p.lat, p.lon), rows = {
        { "Show it on the map", function() look = { lat = p.lat, lon = p.lon }; open_map() end },
        { "Rename", function() ask("Name", p.name, function(t) if t ~= "" then p.name = t; save(); open_places() end end, 24) end },
        { "Delete", function() confirm("Delete " .. p.name .. "?", "", "Yes, delete it", function() table.remove(places, i); save(); open_places() end, open_places) end },
        { "< Back", open_places },
      } }
    end }
  end
  rows[#rows + 1] = { "< Back", open_menu }
  show{ title = "Places", text = #places == 0 and "None saved yet" or nil, rows = rows }
end

function app.start()
  zoom = floor(tonumber(load_value("zoom", "13")) or 13)
  load_places()
  open_map()
end

return app
