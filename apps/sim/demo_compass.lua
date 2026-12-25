-- Test script for the compass: walk, and the dial turns to face the way you're going.
sim.button("Walk north", function() local lat, lon = sim.gps(); sim.go(lat + 0.02, lon, 12) end)
sim.button("Walk east", function() local lat, lon = sim.gps(); sim.go(lat, lon + 0.03, 12) end)
