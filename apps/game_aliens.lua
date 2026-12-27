-- SPDX-License-Identifier: GPL-3.0-or-later
-- Alien waves: rows of aliens march down and you fire by yourself. Shows many moving things and hits between them.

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

-- GAME KIT: the title page, levels, pause page, ending and best scores, the same in every game.
-- A game fills in G: name, help, new(), draw(), title(), and any of keys, tap(x, y), hold(x, y), typed(letter), tick(),
-- levels = { ... }, pack() and unpack(text) to be kept while closed. It calls finish(title, text, result) at the end.
local G = { level = 1, secs = 0, on = false, high = true }
local open_title, open_pause, play, kept
local function middle(text, y, color, size, x, w) cv:text((x or 0) + ((w or W) - ui.text_w(text, size)) // 2, y, text, color, size) end
local function clock(s) return string.format("%d:%02d", s // 60, s % 60) end
local function shuffle(t) for i = #t, 2, -1 do local j = sys.random(1, i); t[i], t[j] = t[j], t[i] end return t end
local function level_name() return G.levels and G.levels[G.level] or "" end
local function best_key() return (G.versus and "vs" or "best") .. G.level end
local function versus()                                      -- games won, lost and drawn against the device
  local a, b, c = load_value(best_key(), "0,0,0"):match("(%d+),(%d+),(%d+)")
  return { won = floor(tonumber(a) or 0), lost = floor(tonumber(b) or 0), drawn = floor(tonumber(c) or 0) }
end
local function best_text()
  if G.versus then local v = versus(); return "Won " .. v.won .. ", lost " .. v.lost .. (v.drawn > 0 and ", drawn " .. v.drawn or "") end
  local b = tonumber(load_value(best_key(), ""))
  return b and "Best: " .. (G.show_score or tostring)(floor(b)) or "No best score yet"
end
local function keep()                                        -- remember an unfinished game, or that there isn't one
  if not G.pack then return end
  local text = G.on and G.level .. G.pack() or ""
  if text ~= kept then kept = text; save_value("game", text) end
end
local function start() G.on, G.secs = true, 0; G.new(); play() end
play = function()
  local last, saved = sys.millis(), sys.millis()
  local me
  me = { title = G.title(), draw = G.draw, keys = G.keys, tap = function(x, y) if y >= HEAD and G.tap then G.tap(x, y) end end,
    hold = G.hold, typed = G.typed, menu = open_pause, back = open_pause, menu_label = TOUCH and "Menu" or "Del: menu", leave = keep,
    tick = function()
      local now = sys.millis()
      while now - last >= 1000 do last = last + 1000; G.secs = G.secs + 1 end
      if G.tick then G.tick(now) end
      if page ~= me then return end
      if now - saved > 60000 then saved = now; keep() end    -- in case the battery runs out
      local t = G.title()
      if t ~= me.title then me.title = t; redraw() end
    end }
  show(me)
end
-- result: the score, or "won", "lost" or "drawn" in a game against the device; nil when there's nothing to record
local function finish(title, text, result)
  G.on = false
  if G.versus and result then
    local v = versus()
    v[result] = v[result] + 1
    save_value(best_key(), v.won .. "," .. v.lost .. "," .. v.drawn)
    text = text .. " " .. best_text() .. "."
  elseif result then
    local b = tonumber(load_value(best_key(), ""))
    if result > 0 and (not b or (G.high and result > b) or (not G.high and result < b)) then
      save_value(best_key(), tostring(result))
      text = text .. " A new best!"
    else text = text .. " " .. best_text() .. "." end
  end
  local function more()
    show{ title = title, text = text, rows = { { "Play again", start }, { "< Title page", open_title } } }
  end
  show{ title = title, tap = more, back = more, keys = { ok = more }, draw = function()      -- the last look at the board
    G.draw()
    cv:rect(20, H - 32, W - 40, 26, PANEL, true, 6)
    cv:rect(20, H - 32, W - 40, 26, GOLD, false, 6)
    local t = title .. (TOUCH and ". Tap to go on" or ". OK: go on")
    middle(ui.text_w(t, 14) <= W - 48 and t or title, H - 28, WHITE, 14)
  end }
end
local function open_help(back) show{ title = "How to play", text = G.help, rows = { { "< Back", back } } } end
open_pause = function()
  show{ title = "Paused", rows = { { "Go on", play }, { "How to play", function() open_help(open_pause) end },
    { "Start again", start }, { "< Title page", open_title } } }
end
local function open_menu()
  show{ title = "Menu", rows = {
    { "New game", start },
    { "How to play", function() open_help(open_title) end },
    { "Forget the scores", function()
      confirm("Forget them?", "This clears the scores for every level.", "Yes, forget them", function()
        for i = 1, G.levels and #G.levels or 1 do G.level = i; store.set(best_key(), nil) end
        G.level = floor(tonumber(load_value("level", "1")) or 1)
        open_title()
      end, open_title)
    end },
    { "< Back", open_title },
  } }
end
open_title = function()
  local function level(d)
    if not G.levels or G.on then return end                  -- a game waiting to go on keeps its level
    G.level = (G.level - 1 + d) % #G.levels + 1
    save_value("level", tostring(G.level))
  end
  local go = G.on and play or start
  show{ title = G.name, menu = open_menu, keys = { ok = go, up = function() level(-1) end, down = function() level(1) end },
    draw = function()
      local function at(y) return H < 170 and HEAD + (y - HEAD) * 3 // 4 or y end      -- closer together on a very short page
      middle(G.name, at(40), G.color or CYAN, 24)
      middle(best_text(), at(76), WHITE, 14)
      if TOUCH then
        button(G.on and "Go on" or "Play", W // 2 - 60, 104, 120, 34, go)
        if G.levels and not G.on then button("Level: " .. level_name(), W // 2 - 60, 148, 120, 28, function() level(1) end) end
      else
        middle(G.on and "OK: go on" or "OK: play", at(108), GREEN, 16)
        if G.levels and not G.on then middle("Up, Down: level " .. level_name(), at(138), GREY, 14) end
      end
      if G.levels and G.on then middle("Level: " .. level_name(), H < 170 and at(138) or 148, GREY, 14) end
    end }
end

-- The biggest square size for a board: `side` pixels kept free beside it, or `low` below it on an upright page (then true).
local function best_size(cols, rows, side, low)
  local a = min((H - HEAD - 4) // rows, (W - 4 - side) // cols)
  local b = min((H - HEAD - 4 - low) // rows, (W - 2) // cols)
  if b > a then return b, true end
  return a, false
end
-- A board of squares with a cursor: arrows move it, OK or a tap calls press(column, row).
local function board(cols, rows, size, x, y, pick)
  local b = { cols = cols, rows = rows, size = size, x = x, y = y, cx = (cols + 1) // 2, cy = (rows + 1) // 2, seen = not TOUCH }
  local function go(dx, dy) return function()
    b.seen = true
    b.cx, b.cy = (b.cx - 1 + dx) % cols + 1, (b.cy - 1 + dy) % rows + 1
  end end
  b.keys = { left = go(-1, 0), right = go(1, 0), up = go(0, -1), down = go(0, 1), ok = function() b.seen = true; pick(b.cx, b.cy) end }
  function b.at(px, py)
    local c, r = (px - b.x) // size + 1, (py - b.y) // size + 1
    if c >= 1 and c <= cols and r >= 1 and r <= rows then return c, r end
  end
  function b.tap(px, py)
    local c, r = b.at(px, py)
    if c then b.cx, b.cy = c, r; pick(c, r) end
  end
  function b.xy(c, r) return b.x + (c - 1) * size, b.y + (r - 1) * size end
  local wide = {}                                            -- how far in each letter sits, measured once
  function b.letter(c, r, text, color, fs)
    local t = wide[fs]
    if not t then t = { down = (size - ui.text_h(fs)) // 2 }; wide[fs] = t end
    local x = t[text]
    if not x then x = (size - ui.text_w(text, fs)) // 2; t[text] = x end
    cv:text(b.x + (c - 1) * size + x, b.y + (r - 1) * size + t.down, text, color, fs)
  end
  function b.cursor(color)
    if not b.seen then return end
    local px, py = b.xy(b.cx, b.cy)
    cv:rect(px, py, size, size, color or GOLD, false)
    cv:rect(px + 1, py + 1, size - 2, size - 2, color or GOLD, false)
  end
  return b
end
function app.start()
  local n = G.levels and #G.levels or 1
  G.level = max(1, min(n, floor(tonumber(load_value("level", tostring(G.first or 1))) or 1)))
  if G.setup then G.setup() end                              -- the page size is known from here on
  kept = load_value("game", "")
  local l = tonumber(kept:sub(1, 1))
  if G.unpack and l and l >= 1 and l <= n and G.unpack(kept:sub(2)) then G.level, G.on = floor(l), true end
  open_title()
end
-- ================================ END OF THE GAME KIT =================================-- YOUR GAME

app.tick_ms = 50
G.name, G.color, G.levels = "Alien waves", GREEN, { "Easy", "Normal", "Hard" }
G.help = (TOUCH and "Tap where you want to go, or roll the trackball." or "Left and right move you.")
  .. " You fire by yourself. Dodge the red bombs, and clear the aliens before they land. You have 3 lives."
local COLS, SX, SY, AW, AH = 7, 32, 20, 20, 12
local px, goal, ax, ay, dir, aliens, count, shots, bombs, fire, safe, lives, score, wave, beat

local function build()
  aliens, count, shots, bombs = {}, 0, {}, {}
  for r = 1, 3 do for c = 1, COLS do aliens[#aliens + 1] = { x = (c - 1) * SX, y = (r - 1) * SY, r = r }; count = count + 1 end end
  ax, ay, dir, beat = 10, HEAD + 8 + min(24, (wave - 1) * 6), 1, 0
end
function G.new()
  px, goal, lives, score, wave, fire, safe = W // 2, W // 2, 3, 0, 1, 0, 0
  build()
end
local function lose_life()
  lives, safe, bombs = lives - 1, 30, {}
  if lives <= 0 then finish("Game over", "You scored " .. score .. " and reached wave " .. wave .. ".", score) end
end
function G.tick()
  redraw()
  px = px + max(-10, min(10, goal - px))
  safe, fire, beat = max(0, safe - 1), fire + 1, beat + 1
  if fire >= 9 then fire = 0; shots[#shots + 1] = { x = px, y = H - 24 } end
  for i = #shots, 1, -1 do
    local s = shots[i]
    s.y = s.y - 10
    local gone = s.y < HEAD
    for j = #aliens, 1, -1 do
      local a = aliens[j]
      local dx, dy = s.x - ax - a.x, s.y - ay - a.y
      if not gone and dx >= -1 and dx <= AW + 1 and dy >= -2 and dy <= AH + 6 then
        table.remove(aliens, j)
        score, gone = score + 4 - a.r, true
      end
    end
    if gone then table.remove(shots, i) end
  end
  if #aliens == 0 then
    wave, score = wave + 1, score + 10
    build()
    toast("Wave " .. wave)
    return
  end
  local l, r, low = W, 0, 0
  for _, a in ipairs(aliens) do l, r, low = min(l, a.x), max(r, a.x + AW), max(low, a.y + AH) end
  local step = 1 + (count - #aliens) // 7 + (G.level > 1 and 1 or 0)       -- the fewer are left, the faster they go
  ax = ax + dir * step
  if (dir > 0 and ax + r >= W - 4) or (dir < 0 and ax + l <= 4) then dir, ay = -dir, ay + 5 + G.level end
  if ay + low >= H - 22 then finish("They landed", "You scored " .. score .. " and reached wave " .. wave .. ".", score); return end
  if #bombs < 2 + G.level and sys.random(1, max(6, 46 - G.level * 8 - wave * 2)) == 1 then
    local a = aliens[sys.random(1, #aliens)]
    bombs[#bombs + 1] = { x = ax + a.x + AW // 2, y = ay + a.y + AH }
  end
  for i = #bombs, 1, -1 do
    local b = bombs[i]
    b.y = b.y + 3 + G.level
    if b.y > H then table.remove(bombs, i)
    elseif safe == 0 and b.y >= H - 20 and math.abs(b.x - px) <= 13 then lose_life(); return end
  end
end
function G.title() return "Score " .. score .. "   Lives " .. lives end
local COLORS = { RED, GOLD, GREEN }
function G.draw()
  for _, a in ipairs(aliens) do
    local x, y, c = ax + a.x, ay + a.y, COLORS[a.r]
    local leg = (beat // 8) % 2 * 3                          -- their legs move as they march
    cv:rect(x + 3, y, 14, 9, c, true, 3)
    cv:rect(x + 6, y + 3, 2, 3, BG)
    cv:rect(x + 12, y + 3, 2, 3, BG)
    cv:rect(x + 1 + leg, y + 8, 3, 4, c)
    cv:rect(x + 16 - leg, y + 8, 3, 4, c)
  end
  for _, s in ipairs(shots) do cv:rect(s.x - 1, s.y, 2, 8, WHITE) end
  for _, b in ipairs(bombs) do cv:circle(b.x, b.y, 3, RED) end
  if safe % 6 < 4 then                                       -- blinks just after being hit
    cv:rect(px - 12, H - 12, 24, 7, CYAN, true, 2)
    cv:rect(px - 2, H - 18, 4, 8, CYAN)
  end
end
local function to(x) goal = max(14, min(W - 14, x)) end
G.keys = { left = function() to(goal - 26) end, right = function() to(goal + 26) end, p = function() open_pause() end }
function G.tap(x) to(x) end

return app