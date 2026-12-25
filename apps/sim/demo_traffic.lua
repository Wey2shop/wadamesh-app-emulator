-- Test script for the traffic demo: bursts and a weak far-off station.
local bursts = sim.toggle("Burst every 20 s", true)
sim.every(20, function()
  if bursts() then for _ = 1, sim.random(5, 25) do sim.packet{} end end
end)
sim.button("Weak advert, 5 hops", function()
  sim.packet{ advert = true, rssi = -119, snr = -11.5, path = "a3,4f,7e,12,c5" }
end)
