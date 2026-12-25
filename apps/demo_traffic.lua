-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_traffic.lua: how busy the mesh is. Shows packets, a chart and the home screen widget.

local app = {}
local ui = wada.ui
local head, last, chart, W
local count, adverts, hist = 0, 0, {}

function app.on_open(w, h)
  W = w
  head = ui.label("Listening...", 10, 8, 16)
  last = ui.label("No packets yet", 10, 34, 12, ui.colors.sub)
  last:width(w - 20)
  chart = ui.chart()
  chart:pos(0, 70)
  ui.label("Packets in each 5 seconds", 10, h - 24, 12, ui.colors.sub)
  wada.timer.every(5000)
end

function app.on_packet(p)
  count = count + 1
  if p.pubkey then adverts = adverts + 1 end
  last:set(string.format("%s, %d dBm, SNR %.1f, %s", p.pubkey and "Advert" or "Packet", p.rssi, p.snr,
    p.hops == 0 and "heard direct" or p.hops .. (p.hops == 1 and " hop, by " or " hops, last ") .. tostring(p.last_hop)))
end

function app.on_tick()
  hist[#hist + 1] = count
  if #hist > 24 then table.remove(hist, 1) end
  chart:push(count)
  head:set(count .. " packets, " .. adverts .. " adverts")
  wada.widget.set{ title = "Mesh traffic", value = count * 12 .. "/min", line = adverts .. " adverts just now", spark = hist }
  count, adverts = 0, 0
end

return app
