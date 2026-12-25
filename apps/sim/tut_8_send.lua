-- Test script for tutorial 8: a private channel with a friend who answers.
sim.channel("Friends")
local answer = sim.toggle("Otter answers", true)
sim.on_send(function(ev)
  sim.log("your app sent to " .. ev.to .. ": " .. ev.text)
  if answer() then sim.after(2, function() sim.message{ channel = ev.to, from = "Otter", text = "Got it: " .. ev.text:sub(1, 40) } end) end
end)
