-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 3: drawing. A canvas is a sheet you paint on: boxes, lines, circles and text.
-- Press Enter (or tap) for the next picture.

local app = {}
local ui = wada.ui
local cv, W, H
local n = 1
local INK = 0xF2F4F7                           -- a colour: 0x, then two characters each of red, green and blue

local function middle(text, y, color, size)    -- text in the middle: measure it first
  cv:text((W - ui.text_w(text, size)) // 2, y, text, color, size)
end

local PICTURES = {
  function()
    middle("Boxes", 8, INK, 16)
    cv:rect(20, 50, 80, 60, 0x3DD6C6)                 -- across, down, width, height, colour
    cv:rect(120, 50, 80, 60, 0xFFC94A, true, 14)      -- filled, with round corners
    cv:rect(220, 50, 80, 60, 0xFF6B6B, false, 14)     -- false: only the outline
  end,
  function()
    middle("Lines and circles", 8, INK, 16)
    for i = 0, 8 do cv:line(20, 50 + i * 12, 150, 146 - i * 12, 0x5AA9FF, 2) end
    for i = 5, 1, -1 do cv:circle(230, 100, i * 10, i % 2 == 0 and 0x16191F or 0x4DD07A) end   -- big ones first
  end,
  function()
    middle("A graph", 8, INK, 16)
    local old
    for x = 10, W - 10, 5 do
      local y = 100 + math.floor(40 * math.sin(x / 25))      -- whole numbers only: floor drops the fraction
      if old then cv:line(x - 5, old, x, y, 0xC58BFF, 3) end
      old = y
    end
  end,
}

local function draw()
  cv:fill(0x0D121B)                            -- paint over the last picture
  PICTURES[n]()
  middle(n .. " of " .. #PICTURES .. ".  Enter or tap: next", H - 22, 0x8A919C, 12)
end
local function next_one() n = n % #PICTURES + 1; draw() end

function app.on_open(w, h)
  W, H = w, h
  cv = ui.canvas(w, h)                         -- make ONE and reuse it: its memory is only freed when the app closes
  cv:pos(0, 0)
  draw()
end
function app.on_input(ev) if ev.type == "key" and ev.key == "enter" then next_one() end end
function app.on_tap() next_one() end

return app

-- TRY THIS
--   1. Change a colour. 0xFF0000 is red, 0x00FF00 is green.
--   2. Add a picture: copy one of the function() ... end, blocks and change it.
--   3. Draw a face with circles and a line.
