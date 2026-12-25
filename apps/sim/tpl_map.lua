-- Test script for the map template: go for a walk.
sim.button("Walk north-east", function() local lat, lon = sim.gps(); sim.go(lat + 0.01, lon + 0.015, 20) end)
sim.button("Walk south", function() local lat, lon = sim.gps(); sim.go(lat - 0.01, lon, 20) end)
