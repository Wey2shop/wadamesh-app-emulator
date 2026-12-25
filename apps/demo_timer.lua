-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_timer.lua: a countdown with a ring that empties. Shows timers, drawing an arc, beeps and a saved choice.
-- Up and down change the minutes, Enter starts and stops. On the T-Deck, tap the ring, or left or right of it.

local app = {}
local ui, sys, store = wada.ui, wada.sys, wada.store
local cv, W, H
local minutes, left_s, ends                    -- ends: when it's done, in device milliseconds, or nil if stopped
local rung = false

local function draw()
  cv:fill(0x0D121B)
  local cx, cy, r = W // 2, H // 2 - 8, math.min(W, H) // 2 - 24
  local part = left_s / (minutes * 60)
  for i = 0, 59 do                             -- a ring of 60 dots, gone one by one
    local a = math.rad(i * 6)
    cv:circle(math.floor(cx + math.sin(a) * r), math.floor(cy - math.cos(a) * r), 4,
      i < part * 60 and (part < 0.2 and ui.colors.warn or ui.colors.accent) or 0x2A2F38)
  end
  local t = rung and "Done!" or string.format("%d:%02d", left_s // 60, left_s % 60)
  cv:text(cx - ui.text_w(t, 24) // 2, cy - 16, t, ui.colors.text, 24)
  local hint = ends and "Enter: stop" or "Up/Down: minutes   Enter: start"
  cv:text(cx - ui.text_w(hint, 12) // 2, H - 18, hint, ui.colors.sub, 12)
end
local function set_minutes(m)
  if ends then return end
  minutes = math.max(1, math.min(60, m))
  left_s, rung = minutes * 60, false
  draw()
end
local function start_stop()
  if ends then ends = nil                      -- stopped: what's left stays
  else
    if left_s <= 0 then left_s = minutes * 60 end
    ends, rung = sys.millis() + left_s * 1000, false
    store.set("minutes", minutes)
  end
  draw()
end

function app.on_open(w, h)
  W, H = w, h
  cv = ui.canvas(w, h)
  cv:pos(0, 0)
  set_minutes(math.floor(tonumber(store.get("minutes", 5)) or 5))
  wada.timer.every(250)
end
function app.on_tick()
  if not ends then return end
  local s = math.max(0, (ends - sys.millis() + 999) // 1000)      -- worked out from the clock, so it never drifts
  if s == left_s then return end
  left_s = s
  if s == 0 then ends, rung = nil, true; sys.beep(); sys.toast("Time's up") end
  draw()
end
function app.on_input(ev)
  if ev.type == "swipe" then
    if ev.dir == "up" or ev.dir == "right" then set_minutes(minutes + 1) else set_minutes(minutes - 1) end
  elseif ev.type == "key" and ev.key == "enter" then start_stop() end
end
function app.on_tap(ev)
  if ev.x < W // 4 then set_minutes(minutes - 1) elseif ev.x > W * 3 // 4 then set_minutes(minutes + 1) else start_stop() end
end

return app
