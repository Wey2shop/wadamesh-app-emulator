-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 2: keys and touch. Move the square, and see what the device tells your app.
-- Try the keys on the picture, the trackball, the d-pad, and tapping the T-Deck's screen.

local app = {}
local ui = wada.ui
local box, said
local x, y, W, H = 140, 90, 0, 0
local SIZE, STEP = 30, 15
local MOVE = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }

local function move(dx, dy)
  x = math.max(0, math.min(W - SIZE, x + dx * STEP))        -- keep it on the page
  y = math.max(40, math.min(H - SIZE, y + dy * STEP))
  box:pos(x, y)
end

function app.on_open(w, h)
  W, H = w, h
  said = ui.label("Press something", 10, 10, 14)
  box = ui.panel(x, y, SIZE, SIZE, ui.colors.accent, 6)
end

-- Every key and touch comes here. The arrows, the trackball and a swipe all say "swipe" with a direction.
function app.on_input(ev)
  if ev.type == "swipe" then
    local m = MOVE[ev.dir]
    if m then move(m[1], m[2]) end
    said:set("swipe: " .. ev.dir)
  elseif ev.type == "key" then
    said:set("key: " .. ev.key)                -- a letter, or "enter", or "backspace"
  end
end

-- A finished tap. The ThinkNode M9 has no touch screen, so always give people a key as well.
function app.on_tap(ev)
  said:set("tap at " .. ev.x .. ", " .. ev.y)
  x, y = ev.x - SIZE // 2, ev.y - SIZE // 2    -- // divides and drops the fraction
  move(0, 0)
end

return app

-- TRY THIS
--   1. Make "enter" put the square back in the middle.
--   2. Make the W, A, S and D keys move it too.
--   3. Swap to the ThinkNode M9 above the picture and check it still works.
