-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: a game with a title page, playing, pause, game over, levels and a saved best score.
-- Catch the falling packets. Left and right move, OK pauses. On the T-Deck, tap where you want to go.
-- Put your own game in new_game(), step() and draw_play(); the pages around it can stay.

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

app.tick_ms = 66                                             -- about 15 steps a second
local best, score, lives, level = 0, 0, 3, 1
local px, goal, drops, wait                                  -- where you are and are going, what's falling, steps to the next
local PW = 46                                                -- how wide you are
local open_title, open_play, open_over, open_menu

local function new_game()
  score, lives, level = 0, 3, 1
  px, goal, drops, wait = W // 2, W // 2, {}, 10
end
local function step()                                        -- one step of the game
  px = px + max(-14, min(14, goal - px))
  wait = wait - 1
  if wait <= 0 then
    drops[#drops + 1] = { x = sys.random(16, W - 16), y = HEAD, gold = sys.random(1, 6) == 1 }
    wait = max(8, 26 - level * 2)
  end
  for i = #drops, 1, -1 do
    local d = drops[i]
    d.y = d.y + 3 + level // 2
    if d.y >= H - 22 and d.y < H - 6 and math.abs(d.x - px) <= PW // 2 + 6 then
      score = score + (d.gold and 5 or 1)
      level = min(12, 1 + score // 10)
      table.remove(drops, i)
    elseif d.y > H then
      table.remove(drops, i)
      if not d.gold then lives = lives - 1 end               -- missing a gold one is free
    end
  end
  if lives <= 0 then open_over() end
end
local function draw_play()
  for _, d in ipairs(drops) do cv:circle(d.x, d.y, 6, d.gold and GOLD or CYAN) end
  cv:rect(px - PW // 2, H - 16, PW, 8, WHITE, true, 4)
  for i = 1, lives do cv:circle(W - 12 * i, HEAD + 12, 4, RED) end
  cv:text(8, HEAD + 4, "Level " .. level, GREY, 12)
end
local function middle(text, y, color, size) cv:text((W - ui.text_w(text, size)) // 2, y, text, color, size) end

open_play = function()
  local paused = false
  local function pause() paused = not paused end
  local p
  p = { title = "Score 0", back = open_title,
    draw = function()
      draw_play()
      if paused then
        cv:rect(W // 2 - 80, H // 2 - 26, 160, 56, PANEL, true, 8)
        middle("Paused", H // 2 - 20, WHITE, 16)
        middle(TOUCH and "Tap to go on" or "OK: go on   Del: stop", H // 2 + 4, GREY, 12)
      end
    end,
    keys = { ok = pause, p = pause,
      left = function() goal = max(PW // 2, goal - 28) end, right = function() goal = min(W - PW // 2, goal + 28) end },
    tap = function(x, y) if paused then pause() elseif y < HEAD then pause() else goal = max(PW // 2, min(W - PW // 2, x)) end end,
    tick = function()
      if paused then return end
      step()
      p.title = "Score " .. score
      redraw()
    end }
  show(p)
end
open_title = function()
  local function start() new_game(); open_play() end
  show{ title = "My game", menu = open_menu, keys = { ok = start },
    draw = function()
      middle("Catch the packets", 56, CYAN, 24)
      middle("Best: " .. best, 94, WHITE, 16)
      if TOUCH then button("Play", W // 2 - 50, 126, 100, 34, start) else middle("OK: play", 130, GREY, 14) end
    end }
end
open_over = function()
  local record = score > best
  if record then best = score; save_value("best", tostring(best)) end
  show{ title = "Game over", text = "You scored " .. score .. (record and ". A new best!" or ". Best: " .. best), rows = {
    { "Play again", function() new_game(); open_play() end },
    { "< Title page", open_title },
  } }
end
open_menu = function()
  show{ title = "Menu", rows = {
    { "How to play", function() show{ title = "How to play", rows = { { "< Back", open_menu } },
      text = (TOUCH and "Tap where you want to go, or roll the trackball." or "Left and right move, OK pauses.") .. " Miss three blue ones and it's over. Gold ones are worth 5." } end },
    { "Forget the best score", function()
      confirm("Forget it?", "Best so far: " .. best, "Yes, forget it", function() best = 0; save_value("best", "0"); open_title() end, open_menu)
    end },
    { "< Back", open_title },
  } }
end

function app.start()
  best = floor(tonumber(load_value("best", "0")) or 0)
  open_title()
end

return app
