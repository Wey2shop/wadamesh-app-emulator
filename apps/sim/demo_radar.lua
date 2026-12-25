-- Test script for the radar demo: walk about, and a hiker who joins the mesh.
sim.button("Travel to Town Hall", function()
  for _, n in ipairs(sim.nodes()) do if n.name == "Town Hall" then sim.go(n.lat, n.lon, 15, n.name) return end end
  sim.log("there is no Town Hall in the node list")
end)
sim.button("Travel a random way", function()
  local lat, lon = sim.gps()
  sim.go(lat + (sim.random() - 0.5) * 0.1, lon + (sim.random() - 0.5) * 0.16, 15, "a random place")
end)
sim.button("A hiker appears", function()
  local lat, lon = sim.gps()
  sim.node{ name = "Hiker " .. sim.hex(2), type = 1, lat = lat + (sim.random() - 0.5) * 0.08, lon = lon + (sim.random() - 0.5) * 0.12 }
end)
