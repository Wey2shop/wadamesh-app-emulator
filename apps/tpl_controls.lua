-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: the controls people expect on one page: switch, slider, number, choice, text, progress and button.
-- Up and down move the highlight, left and right change a value, OK presses. Or just tap them.
-- Change CONTROLS and read a value anywhere with value("volume"). They're saved for you.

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

local open_page
local CONTROLS = {
  { kind = "switch",   key = "alerts", label = "Alerts", v = "on" },
  { kind = "slider",   key = "volume", label = "Volume", v = 60, lo = 0, hi = 100, step = 5 },
  { kind = "number",   key = "guests", label = "Guests", v = 2, lo = 0, hi = 20 },
  { kind = "choice",   key = "colour", label = "Colour", v = "Blue", options = { "Blue", "Green", "Gold", "Red" } },
  { kind = "text",     key = "team",   label = "Team",   v = "Otters", max = 16 },
  { kind = "progress", label = "Battery", get = function() return (sys.battery().pct or 0) / 100 end },
  { kind = "button",   label = "Show my choices", fn = function() open_page() end },
}
local COLOURS = { Blue = CYAN, Green = GREEN, Gold = GOLD, Red = RED }
local ROW = 32
local at, first = 1, 1                                       -- the highlighted one, and the first on the page
local unsaved = {}                                           -- saved a moment later: a slider changes many times

local function value(key) for _, c in ipairs(CONTROLS) do if c.key == key then return c.v end end end
local function set(c, v)
  if c.lo then v = max(c.lo, min(c.hi, v)) end
  c.v = v
  unsaved[c.key] = tostring(v)
end
local function save_all()
  for k, v in pairs(unsaved) do save_value(k, v) end
  unsaved = {}
end
local function change(c, by)                                 -- left and right
  if c.kind == "switch" then set(c, c.v == "on" and "off" or "on")
  elseif c.lo then set(c, c.v + by * (c.step or 1))
  elseif c.kind == "choice" then
    local i = 1
    for k, o in ipairs(c.options) do if o == c.v then i = k end end
    set(c, c.options[(i - 1 + by) % #c.options + 1])
  end
end
local open_controls
local function press_it(c)                                   -- OK or a tap
  if c.kind == "button" then c.fn()
  elseif c.kind == "text" then ask(c.label, c.v, function(t) set(c, t) end, c.max)
  elseif c.kind == "choice" then choose(c.label, c.options, c.v, function(v) set(c, v); open_controls() end, function() open_controls() end)
  elseif not c.lo and c.kind ~= "progress" then change(c, 1) end
end

local function shown() return (H - HEAD - 6) // ROW end
local function draw()
  local accent = COLOURS[value("colour")] or CYAN
  for n = first, min(#CONTROLS, first + shown() - 1) do
    local c, y, mid = CONTROLS[n], HEAD + 4 + (n - first) * ROW, W // 2 - 20
    cv:rect(6, y, W - 12, ROW - 4, BOX, true, 6)
    if n == at then cv:rect(6, y, W - 12, ROW - 4, accent, false, 6) end
    if c.kind == "button" then cv:text((W - ui.text_w(c.label, 14)) // 2, y + 5, c.label, accent, 14)
    else cv:text(16, y + 5, c.label, WHITE, 14) end
    if c.kind == "switch" then
      local on = c.v == "on"
      cv:rect(W - 60, y + 5, 40, 18, on and accent or 0x3A414D, true, 9)
      cv:circle(on and W - 30 or W - 50, y + 14, 7, WHITE)
    elseif c.kind == "slider" or c.kind == "progress" then
      local w, part = W - 60 - mid, c.get and c.get() or (c.v - c.lo) / (c.hi - c.lo)
      cv:rect(mid, y + 11, w, 6, 0x3A414D, true, 3)
      cv:rect(mid, y + 11, max(6, floor(w * part)), 6, accent, true, 3)
      if c.v then cv:circle(mid + floor(w * part), y + 14, 7, WHITE) end
      cv:text(W - 48, y + 7, tostring(c.v or floor(part * 100) .. "%"), GREY, 12)
    elseif c.kind == "number" then
      local s = tostring(c.v)
      cv:text(W - 100, y + 4, "-", accent, 16)
      cv:text(W - 62 - ui.text_w(s, 14) // 2, y + 5, s, WHITE, 14)
      cv:text(W - 34, y + 4, "+", accent, 16)
    elseif c.v then
      local s = fit(tostring(c.v), W - mid - 40, 14)
      cv:text(W - 20 - ui.text_w(s, 14), y + 5, s, accent, 14)
    end
  end
  if #CONTROLS > shown() then                                -- a scroll mark: there's more than fits
    local h = shown() * ROW - 4
    cv:rect(W - 4, HEAD + 4 + h * (first - 1) // #CONTROLS, 3, h * shown() // #CONTROLS, EDGE, true, 1)
  end
end
local function move(by)
  at = max(1, min(#CONTROLS, at + by))
  if at < first then first = at elseif at >= first + shown() then first = at - shown() + 1 end
end

open_controls = function()
  local n = 0
  show{ title = "Controls", draw = draw,
    keys = { up = function() move(-1) end, down = function() move(1) end, ok = function() press_it(CONTROLS[at]) end,
      left = function() change(CONTROLS[at], -1) end, right = function() change(CONTROLS[at], 1) end },
    tap = function(x, y)
      local i = first + (y - HEAD - 4) // ROW
      local c = CONTROLS[i]
      if not c or i < first or i >= first + shown() then return end
      at = i
      local mid = W // 2 - 20
      if c.kind == "slider" and x >= mid - 8 then
        local steps = floor((x - mid) / (W - 60 - mid) * (c.hi - c.lo) / c.step + 0.5)
        set(c, c.lo + steps * c.step)
      elseif c.kind == "number" then change(c, x > W - 62 and 1 or -1)
      else press_it(c) end
    end,
    tick = function() n = n + 1; if n % 8 == 0 and next(unsaved) then save_all() end end }
end
open_page = function()                                       -- what your app does with the values goes here
  local t = {}
  for _, c in ipairs(CONTROLS) do if c.key then t[#t + 1] = c.label .. ": " .. c.v .. "." end end
  show{ title = "Your choices", text = table.concat(t, " "), rows = { { "< Back", open_controls } } }
end

function app.start()
  for _, c in ipairs(CONTROLS) do
    if c.key then
      local v = load_value(c.key, tostring(c.v))
      if c.lo then c.v = max(c.lo, min(c.hi, floor(tonumber(v) or c.v))) else c.v = v end
    end
  end
  open_controls()
end
app.stop = save_all

return app
