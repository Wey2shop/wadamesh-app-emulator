-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: a list of things you can add, open, change and delete, kept in a file.
-- For a shopping list, a log book, a contact sheet, a to-do list. Change FIELDS below and the pages follow.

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

local TITLE, ONE = "To do", "job"                            -- the page title, and the word for one of them
local FIELDS = {                                             -- the first one names the item in the list
  { label = "What",  max = 40 },
  { label = "Notes", max = 100 },
  { label = "Done",  options = { "no", "yes" } },
}
local MARK = 3                                               -- the field that puts a tick in the list, or nil
local FILE, MOST = "items.txt", 60                           -- memory is small: keep a limit

local items = {}                                             -- each is a table of texts, one per field
local open_list, open_item, open_menu

local function save()
  save_soon(FILE, function()                                 -- a line for each item, tabs between the fields
    local out = {}
    for i, it in ipairs(items) do out[i] = table.concat(it, "\t") end
    return table.concat(out, "\n") .. "\n"
  end)
end
local function load_items()
  for line in (fs.read(FILE) or ""):gmatch("[^\n]+") do
    local it = {}
    for v in (line .. "\t"):gmatch("([^\t]*)\t") do it[#it + 1] = v end
    for i, f in ipairs(FIELDS) do it[i] = it[i] or (f.options and f.options[1]) or "" end
    if #items < MOST then items[#items + 1] = it end
  end
end

local function add_new()
  if #items >= MOST then toast("Full: delete one first"); return end
  ask(FIELDS[1].label, "", function(t)
    if t == "" then return end
    local it = { t }
    for i = 2, #FIELDS do it[i] = FIELDS[i].options and FIELDS[i].options[1] or "" end
    table.insert(items, 1, it)
    save(); open_item(it)
  end, FIELDS[1].max)
end

open_list = function()
  local rows = { { "+ New " .. ONE, add_new }, { "Menu >", open_menu } }
  for _, it in ipairs(items) do
    local tick = MARK and it[MARK] == FIELDS[MARK].options[2] and "[x] " or MARK and "[  ] " or ""
    rows[#rows + 1] = { tick .. it[1], function() open_item(it) end }
  end
  show{ title = TITLE, text = #items == 0 and "Nothing here yet." or #items .. " saved", rows = rows }
end

open_item = function(it, at)
  local rows = {}
  for i, f in ipairs(FIELDS) do
    local function set(v) it[i] = v; save(); open_item(it, i) end
    rows[i] = { f.label .. ": " .. (it[i] ~= "" and it[i] or "(empty)"), function()
      if not f.options then ask(f.label, it[i], function(t) if t ~= "" or i > 1 then set(t) end end, f.max)
      elseif #f.options == 2 then set(it[i] == f.options[1] and f.options[2] or f.options[1])
      else choose(f.label, f.options, it[i], set, function() open_item(it, i) end) end
    end }
  end
  rows[#rows + 1] = { "Delete", function()
    confirm("Delete this " .. ONE .. "?", it[1], "Yes, delete it", function()
      for i, x in ipairs(items) do if x == it then table.remove(items, i) break end end
      save(); open_list(); toast("Deleted")
    end, function() open_item(it) end)
  end }
  rows[#rows + 1] = { "< Back to the list", open_list }
  show{ title = it[1], text = "Pick a line to change it", rows = rows, select = at }
end

open_menu = function()
  show{ title = "Menu", rows = {
    { "Sort A to Z", function()
      table.sort(items, function(a, b) return a[1]:lower() < b[1]:lower() end)
      save(); open_list()
    end },
    { "Clear the done ones", function()
      local keep = {}
      for _, it in ipairs(items) do if not MARK or it[MARK] ~= FIELDS[MARK].options[2] then keep[#keep + 1] = it end end
      local gone = #items - #keep
      if gone == 0 then toast("None are done"); return end
      confirm("Clear " .. gone .. "?", "The ones marked done will be deleted.", "Yes, clear them", function()
        items = keep; save(); open_list()
      end, open_menu)
    end },
    { "Help", function()
      show{ title = "Help", text = "Pick a " .. ONE .. " to change it or delete it. Everything is kept on this device.", rows = { { "< Back", open_menu } } }
    end },
    { "< Back to the list", open_list },
  } }
end

function app.start() load_items(); open_list() end

return app
