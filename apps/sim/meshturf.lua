-- Test script for Mesh Turf: rival players on the group's private channel.
local GAME = "TurfCrew"
sim.channel(GAME)
local players = { { "Kestrel", "RED", "c0a1" }, { "Otter", "BLUE", "a3f2" }, { "Fellrunner", "RED", "7e19" }, { "Heron", "BLUE", "b85e" } }

local function base36(n)
  local s = ""
  repeat local d = n % 36; s = string.char(d < 10 and 48 + d or 87 + d) .. s; n = n // 36 until n == 0
  return s
end
local function now() return base36((sim.epoch() - 1704067200) // 60) end   -- minutes since 2024
local function sig(body)                                                    -- the game's check code
  local a, b = 7, 11
  for i = 1, #body + 10 do
    local ch = ("MeshTurf/1" .. body):byte(i)
    a = (a * 131 + ch) % 65521; b = (b * 137 + ch + a) % 65519
  end
  return string.format("%04x", (a ~ b) & 0xFFFF)
end
local function zone()                                                       -- a zone close to you
  local lat, lon = sim.gps()
  return sim.locator(lat + (sim.random() - 0.5) * 6 / 240, lon + (sim.random() - 0.5) * 6 / 120)
end
local function say(who, text) sim.message{ channel = GAME, from = who, text = text } end
local function share()
  local p = {}
  for i = 1, 4 do p[i] = zone() .. (sim.random() < 0.5 and " R1 " or " B1 ") .. now() end
  local body = "[MT1] map " .. table.concat(p, " ")
  say(sim.pick(players)[1], body .. " ~" .. sig(body))
end

sim.button("Rival captures", function()
  local p = sim.pick(players)
  local body = string.format("[MT1] %s %s %s to %s1 (%s %s", p[2], sim.random() < 0.4 and "flipped" or "pushed", zone(), p[2]:sub(1, 1), p[3], now())
  say(p[1], body .. " " .. sig(body) .. ")")
end)
sim.button("Rival shares map", share)
sim.button("Rival asks for zones", function()
  local body = "[MT1] ask " .. sim.hex(4)
  say(sim.pick(players)[1], body .. " ~" .. sig(body))
end)
sim.button("Cheat: typed by hand", function()
  say("Sneaky", string.format("[MT1] BLUE flipped %s to B5 (%s %s %s)", sim.locator(sim.gps()), sim.hex(4), now(), sim.hex(4)))
end)
local function pin()
  local la, lo = tostring(sim.store("pin") or ""):match("(-?%d+),(-?%d+)")
  if not la then sim.log("the app has no pin yet: pick a team and a channel first") return end
  return tonumber(la) / 1e6, tonumber(lo) / 1e6
end
sim.button("Travel to my pin", function() local a, o = pin(); if a then sim.go(a, o, 15, "the pin") end end)
sim.button("Cheat: jump to my pin", function() local a, o = pin(); if a then sim.gps(a, o) end end)

sim.on_send(function(ev)                        -- someone answers "Get missed zones"
  if ev.to == GAME and ev.text:find("^%[MT1%] ask ") then sim.after(sim.random(3, 6), share) end
end)
