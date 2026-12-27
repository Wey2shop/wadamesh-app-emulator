-- SPDX-License-Identifier: GPL-3.0-or-later
-- Noughts and crosses against the device. On Hard it never loses, so a draw is a good result.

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
-- ================================ END OF THE GAME KIT =================================
-- THE DEVICE'S PLAYER: looks a few moves ahead, a little on each tick so the app never works too long at once.
-- cell[i] is 0 empty, 1 you, 2 the device. lines are the rows that win, NEED long.
local cell, lines, through = {}, {}, {}
local mine, his, worth, full_line = {}, {}, 0, nil           -- for each line: how many are the device's, how many are yours
local VALUE = { [0] = 0, 1, 6, 30, 1000 }
local function make_lines(cols, rows, need)
  lines, through = {}, {}
  for i = 1, cols * rows do through[i] = {} end
  for r = 0, rows - 1 do
    for c = 0, cols - 1 do
      for _, d in ipairs{ { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } } do
        local ex, ey = c + d[1] * (need - 1), r + d[2] * (need - 1)
        if ex >= 0 and ex < cols and ey >= 0 and ey < rows then
          local l = {}
          for k = 0, need - 1 do l[k + 1] = (r + d[2] * k) * cols + c + d[1] * k + 1 end
          lines[#lines + 1] = l
          for _, i in ipairs(l) do local t = through[i]; t[#t + 1] = #lines end
        end
      end
    end
  end
end
local function clear_board()
  for i = 1, #through do cell[i] = 0 end
  for l = 1, #lines do mine[l], his[l] = 0, 0 end
  worth, full_line = 0, nil
end
local function put(i, who, n)                                -- n is 1 to place, -1 to take back; true if that wins
  cell[i] = n == 1 and who or 0
  local a, b, need, win = who == 2 and mine or his, who == 2 and his or mine, #lines[1], false
  local sign = who == 2 and 1 or -1
  for _, l in ipairs(through[i]) do
    local x, y = a[l], b[l]
    if y == 0 then worth = worth + sign * (VALUE[x + n] - VALUE[x])
    elseif x == 0 and n == 1 then worth = worth + sign * VALUE[y]      -- a line both have a piece in is worth nothing
    elseif x == 1 and n == -1 then worth = worth - sign * VALUE[y] end
    a[l] = x + n
    if x + n == need then win = true; if n == 1 then full_line = l end end
  end
  return win
end
local moves                                                  -- each game gives its own: the squares that can be played, best ones first
local function look(who, depth, lo, hi)                      -- how good the board is for who, about to play
  if depth == 0 then return who == 2 and worth or -worth end
  local best
  for _, i in ipairs(moves()) do
    local v = put(i, who, 1) and 10000 + depth or -look(3 - who, depth - 1, -hi, -lo)
    put(i, who, -1)
    if not best or v > best then best = v end
    if v > lo then lo = v end
    if lo >= hi then break end
  end
  return best or 0                                           -- nowhere left to play: a draw
end
local job
local function think(depth, careless)                        -- a long look starts with a short one, to try the best moves first
  job = { list = moves(), at = 1, depth = depth > 2 and 1 or depth, careless = careless, long = depth > 2 and depth }
end
local function think_more()                                  -- one reply to one move per call; gives the move when it's sure
  local j = job
  local i = j.list[j.at]
  if not i and j.long then
    table.sort(j.list, function(a, b) return j[a] > j[b] or (j[a] == j[b] and a < b) end)
    job = { list = j.list, at = 1, depth = j.long, stop = sys.millis() + 4000 }
    return
  end
  if not i or (j.stop and j.best and sys.millis() > j.stop) then      -- done, or it has thought for long enough
    local pool = {}
    for _, m in ipairs(j.list) do if j[m] == j.best then pool[#pool + 1] = m end end
    job = nil
    return pool[1]
  end
  if not j.replies then
    if j.careless and sys.random(1, 100) <= j.careless then job = nil; return j.list[sys.random(1, #j.list)] end
    j.careless = nil
    j.worst = put(i, 2, 1) and 20000 or nil
    j.replies, j.next = moves(), 1
    for n, m in ipairs(j.replies) do if m == j.killer then table.remove(j.replies, n); table.insert(j.replies, 1, m); break end end
    put(i, 2, -1)
  end
  local reply = j.replies[j.next]
  if j.worst ~= 20000 and reply then
    put(i, 2, 1)
    local lo, hi, v = (j.best or -99999) - 1, j.worst or 99999, nil      -- skip what can't matter
    if put(reply, 1, 1) then v = -10000 - j.depth
    elseif j.depth < 3 then v = look(2, j.depth, lo, hi)
    else                                                     -- looking further: one more move per call, so no call is long
      local d = j.deep or { list = moves(), at = 1 }
      j.deep = d
      local m = d.list[d.at]
      if m then
        local x = put(m, 2, 1) and 10000 + j.depth or -look(1, j.depth - 1, -hi, -max(lo, d.best or lo))
        put(m, 2, -1)
        d.best, d.at = max(d.best or x, x), d.at + 1
      end
      if d.at > #d.list or d.best >= hi then v, j.deep = d.best or 0, nil end
    end
    put(reply, 1, -1)
    put(i, 2, -1)
    if v then
      if not j.worst or v < j.worst then j.worst, j.killer = v, reply end      -- the best answer so far is tried first next time
      j.next = j.next + 1
    end
  end
  if j.worst == 20000 or j.next > #j.replies or (j.best and j.worst and j.worst < j.best) then      -- done with this move
    local v = j.worst or 0
    j[i] = v
    if not j.best or v > j.best then j.best = v end
    j.at, j.replies, j.worst = j.at + 1, nil, nil
  end
end-- YOUR GAME

app.tick_ms = 66
G.name, G.versus, G.levels = "Noughts and crosses", true, { "Easy", "Normal", "Hard" }
G.help = (TOUCH and "Tap a square to play there." or "Arrows move, OK plays there.") .. " Three in a line wins. You're the crosses, and you take turns to start. On Hard, the device never loses."
local turn, starter, b = 1, 2, nil

moves = function()                                           -- the middle, then the corners, then the sides
  local t = {}
  for _, i in ipairs{ 5, 1, 3, 7, 9, 2, 4, 6, 8 } do if cell[i] == 0 then t[#t + 1] = i end end
  return t
end
local function play_at(i)
  local win = put(i, turn, 1)
  local t = turn
  turn = 3 - turn
  if win then
    if t == 1 then finish("You win", "Three in a row.", "won") else finish("The device wins", "It got three in a row.", "lost") end
  elseif #moves() == 0 then finish("A draw", "Nobody got three in a row.", "drawn")
  elseif turn == 2 then think(({ 0, 0, 3 })[G.level], ({ 60, 15 })[G.level]) end
end
function G.setup()
  make_lines(3, 3, 3)
  local size = (H - HEAD - 16) // 3
  b = board(3, 3, size, (W - size * 3) // 2, HEAD + 8, function(c, r)
    local i = (r - 1) * 3 + c
    if turn == 1 and cell[i] == 0 then play_at(i) end
  end)
end
function G.new()
  clear_board()
  starter = 3 - starter
  turn, job = starter, nil
  if turn == 2 then play_at(({ 1, 3, 5, 7, 9 })[sys.random(1, 5)]) end      -- any of these is a safe start
end
function G.tick()
  for _ = 1, 2 do
    if not job then return end
    local i = think_more()
    if i then play_at(i); redraw(); return end
  end
end
function G.title() return turn == 1 and "Your turn" or "Thinking" end
function G.draw()
  local s = b.size
  for i = 1, 2 do
    cv:rect(b.x + i * s - 1, b.y, 3, s * 3, GREY)
    cv:rect(b.x, b.y + i * s - 1, s * 3, 3, GREY)
  end
  for i = 1, 9 do
    local x, y = b.xy((i - 1) % 3 + 1, (i - 1) // 3 + 1)
    if cell[i] == 1 then
      for d = -1, 1 do                                       -- three lines side by side make a thick one
        cv:line(x + 13 + d, y + 13, x + s - 13 + d, y + s - 13, CYAN)
        cv:line(x + s - 13 + d, y + 13, x + 13 + d, y + s - 13, CYAN)
      end
    elseif cell[i] == 2 then
      cv:circle(x + s // 2, y + s // 2, s // 2 - 11, GOLD)
      cv:circle(x + s // 2, y + s // 2, s // 2 - 15, BG)
    end
  end
  if full_line and not G.on then
    for _, i in ipairs(lines[full_line]) do
      local x, y = b.xy((i - 1) % 3 + 1, (i - 1) // 3 + 1)
      cv:rect(x + 5, y + 5, s - 10, s - 10, GREEN, false, 6)
    end
  end
  if G.on then b.cursor() end
end
function G.tap(x, y) if turn == 1 then b.tap(x, y) end end
G.keys = setmetatable({}, { __index = function(_, k) return b.keys[k] end })

return app