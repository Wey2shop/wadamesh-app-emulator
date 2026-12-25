-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_radar.lua: the nodes around you on a radar. Shows GPS, contacts, distance and drawing.
-- Up and down (or a tap in the top or bottom half) change the range.

local app = {}
local ui, geo = wada.ui, wada.geo
local cv, W, H
local RANGES = { 1, 2, 5, 10, 20, 50, 100 }    -- km
local range = 5
local floor, sin, cos, rad = math.floor, math.sin, math.cos, math.rad

local function draw()
  cv:fill(0x05080C)
  local cx, cy, r = floor(W / 2), floor(H / 2), floor(math.min(W, H) / 2) - 8
  for i = 3, 1, -1 do                          -- rings: a circle, and a smaller dark one inside it
    cv:circle(cx, cy, floor(r * i / 3), 0x1F4A45)
    cv:circle(cx, cy, floor(r * i / 3) - 1, 0x05080C)
  end
  cv:text(cx - 4, 0, "N", ui.colors.sub, 12)
  local km = RANGES[range]
  cv:text(6, H - 18, km .. " km", ui.colors.accent, 12)
  local fix = wada.sys.gps()
  if not fix then cv:text(6, 4, "No GPS fix", ui.colors.bad, 12) return end
  local seen, near, near_d = 0, nil, nil
  for off = 0, wada.mesh.contact_count() - 1, 10 do      -- 10 at a time keeps memory low
    for _, c in ipairs(wada.mesh.contacts(off, 10)) do
      local d = geo.distance(fix.lat, fix.lon, c.lat, c.lon) / 1000
      if (c.lat ~= 0 or c.lon ~= 0) and d <= km then
        seen = seen + 1
        local a = rad(geo.bearing(fix.lat, fix.lon, c.lat, c.lon))
        local x, y = floor(cx + sin(a) * d / km * r), floor(cy - cos(a) * d / km * r)
        cv:circle(x, y, 4, c.type == wada.mesh.NODE_REPEATER and ui.colors.accent or ui.colors.warn)
        if seen <= 12 then cv:text(x + 7, y - 7, c.name:sub(1, 12), ui.colors.text, 12) end
        if not near_d or d < near_d then near, near_d = c, d end
      end
    end
  end
  cv:circle(cx, cy, 3, 0xFFFFFF)
  cv:text(6, 4, seen .. " in range", ui.colors.sub, 12)
  if near then
    local t = string.format("Nearest: %s, %.1f km", near.name:sub(1, 14), near_d)
    cv:text(W - ui.text_w(t, 12) - 6, H - 18, t, ui.colors.sub, 12)
  end
end

local function zoom(step)
  range = math.max(1, math.min(#RANGES, range + step))
  draw()
end

function app.on_open(w, h)
  W, H = w, h
  cv = ui.canvas(w, h)                         -- one canvas, reused for every frame
  cv:pos(0, 0)
  draw()
  wada.timer.every(1000)
end
function app.on_tick() draw() end
function app.on_input(ev)
  if ev.type == "swipe" and ev.dir == "up" then zoom(1) elseif ev.type == "swipe" and ev.dir == "down" then zoom(-1) end
end
function app.on_tap(ev) zoom(ev.y < H / 2 and 1 or -1) end

return app
