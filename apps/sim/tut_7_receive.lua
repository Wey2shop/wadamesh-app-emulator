-- Test script for tutorial 7: the other people on the mesh.
sim.button("Message", function() sim.message{ channel = "Public", from = sim.pick{ "Otter", "Kestrel" }, text = sim.pick{ "hello!", "anyone about?", "loud and clear" }, path = "c5,12" } end)
sim.button("Private message", function() sim.dm{ from = "Wren", text = "just for you" } end)
sim.button("Packet", function() sim.packet{ rssi = sim.random(-118, -60), snr = 4, path = "7e" } end)
local busy = sim.toggle("Someone talks now and then", true)
sim.every(10, function() if busy() then sim.message{ channel = "Public", from = "Heron", text = "message at " .. sim.epoch() % 1000 } end end)
