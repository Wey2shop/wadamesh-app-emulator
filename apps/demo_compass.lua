-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_compass.lua: points the way to a node and says how far. Shows GPS, contacts, direction and drawing.
-- Up and down (or a tap) pick another node. The device has no compass: walk, and it knows which way you're going.

local app = {}
local ui, geo = wada.ui, wada.geo
local cv, W, H
local pick, target = 0, nil
local last, heading                            -- where you were, and the way you're walking
local floor, sin, cos, rad = math.floor, math.sin, math.cos, math.rad

local function choose(by)                      -- the next node that has a position
  local n = wada.mesh.contact_count()
  for _ = 1, n do
    pick = (pick + by) % n
    local c = wada.mesh.contacts(pick, 1)[1]   -- one at a time keeps memory low
    if c and (c.lat ~= 0 or c.lon ~= 0) then target = c return end
  end
end
local function draw()
  cv:fill(0x05080C)
  local cx, cy, r = floor(W * 0.32), H // 2, floor(H * 0.42)
  cv:circle(cx, cy, r, 0x1F4A45)
  cv:circle(cx, cy, r - 2, 0x0B1218)
  local up = heading or 0                      -- the way you're walking is at the top, or north until you move
  local function at(deg, len) local a = rad(deg - up); return floor(cx + sin(a) * len), floor(cy - cos(a) * len) end
  for i, name in ipairs({ "N", "E", "S", "W" }) do
    local x, y = at((i - 1) * 90, r - 12)
    cv:text(x - 4, y - 8, name, i == 1 and ui.colors.bad or ui.colors.sub, 12)
  end
  local fix, x0 = wada.sys.gps(), floor(W * 0.64)
  if not target then cv:text(x0, 20, "No nodes with", ui.colors.warn, 12); cv:text(x0, 36, "a position yet", ui.colors.warn, 12) return end
  cv:text(x0, 20, target.name:sub(1, 14), ui.colors.text, 14)
  if not fix then cv:text(x0, 44, "No GPS fix", ui.colors.bad, 14) return end
  local d, b = geo.distance(fix.lat, fix.lon, target.lat, target.lon), geo.bearing(fix.lat, fix.lon, target.lat, target.lon)
  local tx, ty = at(b, r - 26)
  local lx, ly = at(b - 150, 22)
  local rx, ry = at(b + 150, 22)
  cv:line(lx, ly, tx, ty, ui.colors.accent, 4)
  cv:line(rx, ry, tx, ty, ui.colors.accent, 4)
  cv:line(lx, ly, cx, cy, ui.colors.accent, 4)
  cv:line(rx, ry, cx, cy, ui.colors.accent, 4)
  cv:text(x0, 44, d < 1000 and floor(d) .. " m" or string.format("%.1f km", d / 1000), ui.colors.accent, 24)
  cv:text(x0, 80, floor(b) .. " degrees " .. geo.cardinal(b), ui.colors.text, 12)
  cv:text(x0, H - 40, heading and "Top: your way" or "Top: north", ui.colors.sub, 12)
  cv:text(x0, H - 24, "Up/Down: next", ui.colors.sub, 12)
end

function app.on_open(w, h)
  W, H = w, h
  cv = ui.canvas(w, h)
  cv:pos(0, 0)
  pick = -1
  choose(1)
  draw()
  wada.timer.every(1000)
end
function app.on_tick()
  local fix = wada.sys.gps()
  if fix then
    last = last or fix
    if geo.distance(last.lat, last.lon, fix.lat, fix.lon) > 8 then       -- small jumps are only GPS wobble
      heading = geo.bearing(last.lat, last.lon, fix.lat, fix.lon)
      last = fix
    end
  end
  draw()
end
function app.on_input(ev)
  if ev.type == "swipe" and (ev.dir == "up" or ev.dir == "down") then choose(ev.dir == "down" and 1 or -1); draw() end
end
function app.on_tap() choose(1); draw() end

return app
