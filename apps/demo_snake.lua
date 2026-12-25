-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_snake.lua: a tiny snake game. Shows a game loop, keys and swipes, and a saved best score.
-- Steer with the arrows, the trackball or a swipe. Enter or a tap starts again.

local app = {}
local ui = wada.ui
local CELL, TOP = 14, 22
local cv, W, H, cols, rows
local snake, dx, dy, turn, food, score, best, over

local function hits(x, y)
  for _, s in ipairs(snake) do if s[1] == x and s[2] == y then return true end end
  return false
end
local function place_food()
  for _ = 1, 200 do
    food = { wada.sys.random(1, cols), wada.sys.random(1, rows) }
    if not hits(food[1], food[2]) then return end
  end
end
local function cell(x, y, color) cv:rect((x - 1) * CELL + 1, TOP + (y - 1) * CELL + 1, CELL - 2, CELL - 2, color, true, 3) end
local function draw()
  cv:fill(0x0B0E12)
  cv:text(6, 3, "Score " .. score .. "   Best " .. best, ui.colors.sub, 12)
  cv:line(0, TOP - 1, W, TOP - 1, 0x2A2F38, 1)
  cell(food[1], food[2], ui.colors.bad)
  for i, s in ipairs(snake) do cell(s[1], s[2], i == 1 and 0xFFFFFF or ui.colors.accent) end
  if over then
    local t = "Game over. Enter or tap to play"
    cv:text((W - ui.text_w(t, 14)) // 2, H // 2, t, ui.colors.text, 14)
  end
end
local function start()
  local x, y = cols // 2, rows // 2
  snake, dx, dy, score, over = { { x, y }, { x - 1, y }, { x - 2, y } }, 1, 0, 0, false
  turn = nil
  place_food()
  draw()
end

function app.on_open(w, h)
  W, H = w, h
  cols, rows = w // CELL, (h - TOP) // CELL
  best = wada.store.get("best", 0)
  cv = ui.canvas(w, h)
  cv:pos(0, 0)
  start()
  wada.timer.every(150)
end
function app.on_tick()
  if over then return end
  if turn then dx, dy, turn = turn[1], turn[2], nil end
  local x, y = snake[1][1] + dx, snake[1][2] + dy
  if x < 1 or y < 1 or x > cols or y > rows or hits(x, y) then
    over = true
    if score > best then best = score; wada.store.set("best", best) end
  else
    table.insert(snake, 1, { x, y })
    if x == food[1] and y == food[2] then score = score + 1; place_food() else table.remove(snake) end
  end
  draw()
end
local DIRS = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }
function app.on_input(ev)
  local d = ev.type == "swipe" and DIRS[ev.dir]
  if d and not over and not (d[1] == -dx and d[2] == -dy) then turn = d end
  if over and ev.type == "key" and ev.key == "enter" then start() end
end
function app.on_tap() if over then start() end end

return app
