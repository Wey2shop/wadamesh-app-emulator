-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_pixels.lua: a small pixel painter. Shows a cursor for keys, touch, colours, and a drawing kept in a file.
-- Arrows move, Enter paints, C changes the colour, X clears. On the T-Deck, tap a square to paint it.

local app = {}
local ui, fs = wada.ui, wada.fs
local COLS, ROWS = 20, 12
local COLORS = { [0] = 0x16191F, 0xF2F4F7, 0xFF6B6B, 0xFFC94A, 0x4DD07A, 0x5AA9FF, 0xC58BFF }
local cv, W, H, S, left
local grid = {}                                -- one number for each square: 0 is empty
local cx, cy, color = COLS // 2, ROWS // 2, 2
local unsaved, last_ok = false, -1e9
local TOUCH = wada.sys.caps().touch ~= false

local function square(x, y)
  local px, py = left + (x - 1) * S, 4 + (y - 1) * S
  cv:rect(px, py, S - 1, S - 1, COLORS[grid[(y - 1) * COLS + x]])
  if x == cx and y == cy then cv:rect(px, py, S - 1, S - 1, 0xFFFFFF, false) end
end
local function bar()
  cv:rect(0, H - 26, W, 26, 0x060A18)
  for i = 1, #COLORS do
    cv:rect(6 + (i - 1) * 24, H - 21, 18, 16, COLORS[i], true, 4)
    if i == color then cv:rect(4 + (i - 1) * 24, H - 23, 22, 20, 0xFFFFFF, false, 5) end
  end
  cv:text(156, H - 21, "Enter: paint  C: colour", ui.colors.sub, 12)
end
local function draw()
  cv:fill(0x05080C)
  for y = 1, ROWS do for x = 1, COLS do square(x, y) end end
  bar()
end
local function paint()
  local i = (cy - 1) * COLS + cx
  grid[i] = grid[i] == color and 0 or color    -- the same colour again rubs it out
  square(cx, cy)
  unsaved = true
end
local function go(x, y)
  local ox, oy = cx, cy
  cx, cy = math.max(1, math.min(COLS, x)), math.max(1, math.min(ROWS, y))
  square(ox, oy); square(cx, cy)               -- only the two that changed: quicker than the whole page
end

function app.on_open(w, h)
  W, H = w, h
  S = math.min((w - 8) // COLS, (h - 32) // ROWS)
  left = (w - S * COLS) // 2
  local saved = fs.read("picture.txt") or ""
  for i = 1, COLS * ROWS do grid[i] = math.min(#COLORS, math.tointeger(tonumber(saved:sub(i, i))) or 0) end
  cv = ui.canvas(w, h)
  cv:pos(0, 0)
  draw()
  wada.timer.every(2000)
end
local function save() if unsaved and fs.write("picture.txt", table.concat(grid)) then unsaved = false end end
app.on_tick, app.on_close = save, save         -- not on every dot: files take one write a second

function app.on_input(ev)
  if ev.type == "swipe" then
    go(cx + (ev.dir == "right" and 1 or ev.dir == "left" and -1 or 0), cy + (ev.dir == "down" and 1 or ev.dir == "up" and -1 or 0))
  elseif ev.type == "key" and ev.key == "enter" then paint()
  elseif ev.type == "key" and ev.key:lower() == "c" then color = color % #COLORS + 1; bar()
  elseif ev.type == "key" and ev.key:lower() == "x" then
    for i = 1, #grid do grid[i] = 0 end
    unsaved = true; draw()
  end
end
function app.on_tap(ev)
  if ev.y > H - 28 then
    local i = (ev.x - 4) // 24 + 1
    if COLORS[i] and i > 0 then color = i; bar() end
    return
  end
  local x, y = (ev.x - left) // S + 1, (ev.y - 4) // S + 1
  if x >= 1 and x <= COLS and y >= 1 and y <= ROWS then go(x, y); paint() end
end

return app
