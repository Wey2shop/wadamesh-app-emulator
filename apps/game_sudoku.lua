-- SPDX-License-Identifier: GPL-3.0-or-later
-- Sudoku: three levels, a clock, and your game kept while the app is closed.
-- The puzzles are made on a computer, each with only one answer, then shuffled here so they keep looking new.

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
    middle(title .. (TOUCH and ". Tap to go on" or ". OK: go on"), H - 28, WHITE, 14)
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
      middle(G.name, 40, G.color or CYAN, 24)
      middle(best_text(), 76, WHITE, 14)
      if TOUCH then
        button(G.on and "Go on" or "Play", W // 2 - 60, 104, 120, 34, go)
        if G.levels and not G.on then button("Level: " .. level_name(), W // 2 - 60, 148, 120, 28, function() level(1) end) end
      else
        middle(G.on and "OK: go on" or "OK: play", 108, GREEN, 16)
        if G.levels and not G.on then middle("Up, Down: level " .. level_name(), 138, GREY, 14) end
      end
      if G.levels and G.on then middle("Level: " .. level_name(), 148, GREY, 14) end
    end }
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
  function b.letter(c, r, text, color, fs)
    cv:text(b.x + (c - 1) * size + (size - ui.text_w(text, fs)) // 2, b.y + (r - 1) * size + (size - ui.text_h(fs)) // 2, text, color, fs)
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

G.name, G.levels, G.high, G.show_score = "Sudoku", { "Easy", "Normal", "Hard" }, false, clock
G.help = "Fill the squares so each row, column and 3x3 box has 1 to 9 once. "
  .. (TOUCH and "Tap a square, then a number. Keys work too: " or "Arrows move. OK counts up, or press ")
  .. "W E R for 1 2 3, S D F for 4 5 6, Z X C for 7 8 9. Space clears. Red numbers clash."
local BANK = {
  {
    "405006009000840607000095080590010860042000075068500412004001728200480090870052040",
    "058001072000005638670000004237509806591780200000000005006804507400090300703052409",
    "908500040023091785507386000400005007065179004709004501002040000300600029090002403",
    "690500800000003106830060720070630201510290048283015960940000502100000000368050070",
    "600059430102300000403670000700006300940100867006807005000760193809435720060012000",
    "364010208000960034902840007703000006105706003028350010030005002280400360006230800",
    "000071629007300850100005730280010590705030040004002003309200417050900000472160085",
    "000700190620108300801000005105603970207490500004087601092000050000275809000036412",
  },
  {
    "032901750507000109600000008000028900000104000300000421010800500250000800709046302",
    "800065103270090000510400970005007016000004030002309080009508640408006000100900000",
    "900005031050810040012000958005003000000040070730580000003106020094208607060000005",
    "080790000050000708200085000000513000800904160701800905693400821000230540000000000",
    "026350040190000053005609200560097000410502000200000096807400000602000000000076304",
    "060004053050800000000735846000000000200000900806049507603002100009308020100967004",
    "000503006026709030000600700000254600302016800050000020000095100008100470410000392",
    "600730800200900500700015340090007100008500960007000200000006009046009713071800020",
  },
  {
    "000000070090060000700000309600009008049003002100470060260090840000300500083001000",
    "009460000200903006000000809002850010190020060370000000000000001860070002013000080",
    "002001050000050000600804100000008000071062584000030006000500020003040008840203000",
    "000601004103074900006000000780300692060000803000000701300900008825000000000200000",
    "030000618007000050902006700050810900290005000000000100580900003000004800709030000",
    "008000062069000013003000400000009000007600020300018005900420001005001000012500800",
    "002410900004000000100300047731060000000037504006080000500200400020000670000003090",
    "500060120000900500000010009700390600004000390000000000400000905060042010003059208",
  },
}
local PAD = { w = 1, e = 2, r = 3, s = 4, d = 5, f = 6, z = 7, x = 8, c = 9, [" "] = 0 }      -- where the digits are printed on both keyboards
local cell, given, bad, empty, clashes, b, big = {}, {}, {}, 0, 0, nil, 14

local function check()                                       -- mark every number that appears twice in a row, column or box
  bad, empty, clashes = {}, 0, 0
  local seen = {}
  for i = 0, 80 do
    local v = cell[i]
    if v == 0 then empty = empty + 1
    else
      local r, c = i // 9, i % 9
      for _, k in ipairs{ v + r * 10, 100 + v + c * 10, 200 + v + (r // 3 * 3 + c // 3) * 10 } do
        local o = seen[k]
        if o then bad[i], bad[o], clashes = true, true, clashes + 1 else seen[k] = i end
      end
    end
  end
end
local function put(n)
  local i = (b.cy - 1) * 9 + b.cx - 1
  if given[i] then return end
  cell[i] = n
  check()
  if empty == 0 and clashes == 0 then finish("Solved", level_name() .. " in " .. clock(G.secs) .. ".", G.secs) end
end
function G.setup()
  local size = (H - HEAD - 4) // 9
  big = size >= 20 and 16 or 14
  b = board(9, 9, size, 4, HEAD + 2, function(c, r)
    if TOUCH then return end                                 -- on the T-Deck a tap or click only picks the square
    local i = (r - 1) * 9 + c - 1
    if not given[i] then put((cell[i] + 1) % 10) end
  end)
end
local function order()                                       -- rows (or columns) mixed up inside their threes, and the threes too
  local t = {}
  for _, band in ipairs(shuffle{ 0, 1, 2 }) do
    for _, r in ipairs(shuffle{ 0, 1, 2 }) do t[#t + 1] = band * 3 + r end
  end
  return t
end
function G.new()
  local list = BANK[G.level]
  local p, rows, cols, digits, turn = list[sys.random(1, #list)], order(), order(), shuffle{ 1, 2, 3, 4, 5, 6, 7, 8, 9 }, sys.random(0, 1) == 1
  digits[0] = 0
  given = {}
  for r = 0, 8 do
    for c = 0, 8 do
      local a, d = rows[r + 1], cols[c + 1]
      if turn then a, d = d, a end
      local i = r * 9 + c
      cell[i] = digits[p:byte(a * 9 + d + 1) - 48]
      given[i] = cell[i] > 0 or nil
    end
  end
  check()
end
function G.pack()                                            -- a digit for yours, a letter for the puzzle's own
  local t = {}
  for i = 0, 80 do t[i + 1] = given[i] and string.char(96 + cell[i]) or tostring(cell[i]) end
  return table.concat(t) .. G.secs
end
function G.unpack(s)
  if not s:match("^[%da-i]+$") or #s < 82 then return end
  given = {}
  for i = 0, 80 do
    local n = s:byte(i + 1)
    given[i] = n > 96 or nil
    cell[i] = n > 96 and n - 96 or n - 48
  end
  G.secs = floor(tonumber(s:sub(82)) or 0)
  check()
  return true
end
function G.title() return "Sudoku   " .. clock(G.secs) end
function G.draw()
  local s = b.size
  local at = cell[(b.cy - 1) * 9 + b.cx - 1]
  cv:rect(b.x, b.y, s * 9, s * 9, BOX)
  for i = 0, 80 do
    local v = cell[i]
    if v > 0 then
      local c, r = i % 9 + 1, i // 9 + 1
      if v == at then local x, y = b.xy(c, r); cv:rect(x, y, s, s, MINE) end
      b.letter(c, r, tostring(v), bad[i] and RED or given[i] and WHITE or CYAN, big)
    end
  end
  for i = 0, 9 do
    local color = i % 3 == 0 and GREY or 0x333D4B
    cv:line(b.x + i * s, b.y, b.x + i * s, b.y + s * 9, color)
    cv:line(b.x, b.y + i * s, b.x + s * 9, b.y + i * s, color)
  end
  b.seen = true
  b.cursor()
  local x = b.x + s * 9 + 10
  local w = W - x - 6
  if TOUCH then
    local k = w // 3
    for n = 1, 9 do button(tostring(n), x + (n - 1) % 3 * k, HEAD + 6 + (n - 1) // 3 * 36, k - 4, 32, function() put(n) end) end
    button("Clear", x, HEAD + 114, k * 3 - 4, 28, function() put(0) end)
    cv:text(x, HEAD + 150, empty .. " to fill", GREY, 12)
  else
    middle(level_name(), HEAD + 6, GREY, 12, x, w)
    middle(tostring(empty), HEAD + 26, WHITE, 24, x, w)
    middle("to fill", HEAD + 56, GREY, 12, x, w)
    for i, t in ipairs{ "W E R = 1 2 3", "S D F = 4 5 6", "Z X C = 7 8 9", "Space = clear" } do middle(t, HEAD + 72 + i * 18, GREY, 12, x, w) end
  end
end
function G.tap(x, y) b.tap(x, y) end
G.keys = setmetatable({}, { __index = function(_, k) return b.keys[k] end })
function G.typed(k)
  k = k:lower()
  local n = PAD[k] or tonumber(k)
  if n then put(floor(n)) end
end

return app