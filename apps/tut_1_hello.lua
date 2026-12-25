-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 1: your first app. Text on the screen, a button, and something that changes.
-- Lines that start with -- are notes for people: the device skips them.

local app = {}                                 -- your app is a table, handed back on the last line
local ui = wada.ui                             -- a shorter name for the screen calls
local taps = 0                                 -- a number to remember
local label                                    -- the text we'll change later

local function add_one()
  taps = taps + 1
  label:set("Pressed " .. taps .. " times")    -- .. joins texts together
  if taps == 5 then wada.sys.toast("Five already!") end
end

function app.on_open(w, h)                     -- runs once, when the app opens. w and h: the page's size
  ui.label("Hello, mesh!", 12, 12, 24)         -- text, how far across, how far down, size
  label = ui.label("Not pressed yet", 12, 56, 14, ui.colors.sub)
  ui.button("Press me", 12, 90, 120, 36, add_one)     -- add_one runs each time it's pressed
end

return app

-- TRY THIS (the app restarts by itself when you stop typing)
--   1. Change "Hello, mesh!" to your own words.
--   2. Make each press count 2 instead of 1.
--   3. Add a second button at 150, 90 that puts taps back to 0.
