-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: a home page of big picture tiles, each opening its own page. Good when your app does several things.
-- The arrows move the highlight and OK opens it, or tap a tile. Add a tile by adding a line to TILES.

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

local open_tiles
local at = 1

-- a page you can copy for each tile
local function simple_page(title, text)
  return function() show{ title = title, text = text, rows = { { "Say hello", function() toast("Hello from " .. title) end }, { "< Back", open_tiles } } } end
end

-- small pictures, drawn around the middle point x, y
local function icon_mail(x, y, c) cv:rect(x - 14, y - 9, 28, 19, c, false, 3); cv:line(x - 13, y - 8, x, y + 3, c, 2); cv:line(x, y + 3, x + 12, y - 8, c, 2) end
local function icon_people(x, y, c) cv:circle(x, y - 5, 6, c); cv:rect(x - 11, y + 3, 22, 9, c, true, 5) end
local function icon_place(x, y, c) cv:circle(x, y - 4, 8, c); cv:line(x, y, x, y + 11, c, 4); cv:circle(x, y - 4, 3, BOX) end
local function icon_clock(x, y, c) cv:circle(x, y, 12, c); cv:circle(x, y, 10, BOX); cv:line(x, y, x, y - 7, c, 2); cv:line(x, y, x + 5, y + 2, c, 2) end
local function icon_bars(x, y, c) for i = 0, 3 do cv:rect(x - 14 + i * 8, y + 8 - i * 6, 5, 4 + i * 6, c, true, 1) end end
local function icon_dots(x, y, c) for i = -1, 1 do cv:circle(x + i * 10, y, 3, c) end end

-- name, colour, picture, what it opens, and (if you like) a function giving a number for the corner
local TILES = {
  { "Messages", CYAN,  icon_mail,   simple_page("Messages", "Your messages would go here."), function() return 3 end },
  { "People",   GREEN, icon_people, simple_page("People", "Known nodes: " .. mesh.contact_count()), mesh.contact_count },
  { "Places",   RED,   icon_place,  simple_page("Places", "A list of places, or the map template.") },
  { "Time",     GOLD,  icon_clock,  simple_page("Time", "A timer or a diary.") },
  { "Signal",   CYAN,  icon_bars,   simple_page("Signal", "Live numbers: see the dashboard template.") },
  { "More",     GREY,  icon_dots,   simple_page("More", "Settings and help go well here.") },
}
local COLS = 3

local function cell(i)                                       -- where tile i goes
  local rows = (#TILES + COLS - 1) // COLS
  local w, h = (W - 8) // COLS, (H - HEAD - 8) // rows
  return 4 + (i - 1) % COLS * w, HEAD + 4 + (i - 1) // COLS * h, w, h
end
local function draw()
  for i, t in ipairs(TILES) do
    local x, y, w, h = cell(i)
    cv:rect(x + 3, y + 3, w - 6, h - 6, BOX, true, 10)
    if i == at then cv:rect(x + 3, y + 3, w - 6, h - 6, WHITE, false, 10) end
    t[3](x + w // 2, y + h // 2 - 8, t[2])
    cv:text(x + (w - ui.text_w(t[1], 12)) // 2, y + h - 24, t[1], WHITE, 12)
    local n = t[5] and t[5]() or 0
    if n > 0 then
      local s = n > 99 and "99" or tostring(n)
      cv:circle(x + w - 17, y + 17, 9, RED)
      cv:text(x + w - 17 - ui.text_w(s, 12) // 2, y + 9, s, WHITE, 12)
    end
  end
end
local function move(by) if TILES[at + by] then at = at + by end end

open_tiles = function()
  show{ title = "My app", draw = draw,
    keys = { left = function() move(-1) end, right = function() move(1) end, up = function() move(-COLS) end, down = function() move(COLS) end,
      ok = function() TILES[at][4]() end },
    tap = function(px, py)
      for i, t in ipairs(TILES) do
        local x, y, w, h = cell(i)
        if px >= x and px < x + w and py >= y and py < y + h then at = i; t[4](); return end
      end
    end }
end

function app.start() open_tiles() end

return app
