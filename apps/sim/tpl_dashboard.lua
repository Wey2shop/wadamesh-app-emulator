-- Test script for the dashboard template: quiet and busy spells on the radio.
local busy = sim.toggle("Busy radio", true)
sim.every(1.5, function() if busy() and sim.random(1, 3) > 1 then sim.packet{ rssi = sim.random(-118, -60), snr = sim.random(-8, 10), path = sim.pick{ "7e", "c5,12", "7e,4f,c5" } } end end)
sim.button("A burst of 10", function() for _ = 1, 10 do sim.packet{} end end)
