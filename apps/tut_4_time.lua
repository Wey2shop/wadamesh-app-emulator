-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 4: time. A clock, something that moves, and something that happens once, later.

local app = {}
local ui, sys = wada.ui, wada.sys
local clock, ball, W
local x, dir = 20, 4
local waiting = false

local function show_time()
  local t = sys.datetime()                     -- nil until the device's clock is set
  clock:set(t and string.format("%02d:%02d:%02d", t.hour, t.min, t.sec) or "Clock not set")
end

local function remind()
  if waiting then return end                   -- one at a time: an app that starts 9 timers is stopped
  waiting = true
  wada.timer.after(3000, function()            -- once, 3000 thousandths of a second later
    waiting = false
    sys.toast("Three seconds are up")
  end)
  sys.toast("Started")
end

function app.on_open(w, h)
  W = w
  clock = ui.label("", 12, 12, 24)
  ball = ui.panel(x, 70, 20, 20, ui.colors.warn, 10)
  ui.button("Tell me in 3 seconds", 12, 110, 190, 36, remind)
  show_time()
  wada.timer.every(1000, show_time)            -- again and again: 8 timers at most
  wada.timer.every(50)                         -- with no function: runs app.on_tick
end

function app.on_tick()                         -- keep it short: a slow one is stopped by the device
  x = x + dir
  if x > W - 32 or x < 12 then dir = -dir end  -- turn round at the edges
  ball:pos(x, 70)
end

return app

-- TRY THIS
--   1. Make the ball faster.
--   2. Show the date too: t.day, t.month and t.year.
--   3. Count the seconds since the app opened, in a label of its own.
