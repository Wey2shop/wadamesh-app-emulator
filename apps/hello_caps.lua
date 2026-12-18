-- SPDX-License-Identifier: GPL-3.0-or-later
-- hello_caps.lua: first WADAMESH app.
-- Shows what this board supports (wada.sys.caps) plus live radio stats.
-- Read-only: needs no permissions and transmits nothing.
-- Install: copy to /meshcomod/apps/hello_caps.lua on the SD card (or drop it in via USB Files).

local app = {}
local ui = wada.ui
local stats_lbl

local function stats_text()
  local s = wada.mesh.stats()
  return string.format("rx %d  tx %d  err %d  duty %s%%",
    s.rx_pkts or 0, s.tx_pkts or 0, s.rx_err or 0, tostring(s.duty_pct or "?"))
end

function app.on_open(w, h)
  local b = wada.sys.board()
  local me = wada.mesh.self()
  ui.label((me.name or "?") .. "  " .. b.w .. "x" .. b.h, 6, 4, 16, ui.colors.text, true)
  stats_lbl = ui.label(stats_text(), 6, 26, 12, ui.colors.sub)

  local caps = wada.sys.caps()
  local keys = {}
  for k in pairs(caps) do keys[#keys + 1] = k end
  table.sort(keys)

  local top = 46
  local list = ui.list(0, top, w, h - top)
  for _, k in ipairs(keys) do
    local i = list:add(k .. ": " .. tostring(caps[k]))
    if caps[k] == false then list:color(i, ui.colors.bad) end
  end

  wada.timer.every(2000)
end

function app.on_tick()
  stats_lbl:set(stats_text())
end

return app
