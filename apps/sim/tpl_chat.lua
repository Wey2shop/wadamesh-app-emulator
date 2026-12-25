-- Test script for the chat template: a family on a private channel.
sim.channel("Family")
local people = { "Otter", "Wren", "Heron" }
local lines = { "Home in ten minutes", "Can someone bring milk?", "On the hill, the view is lovely up here today and the signal is good", "OK!" }
sim.button("Family message", function() sim.message{ channel = "Family", from = sim.pick(people), text = sim.pick(lines), path = "c5" } end)
sim.button("Message on Public", function() sim.message{ channel = "Public", from = "Kestrel", text = "the app should ignore this" } end)
local answer = sim.toggle("Wren answers", true)
sim.on_send(function(ev)
  if ev.kind == "channel" and answer() then sim.after(sim.random(2, 4), function() sim.message{ channel = ev.to, from = "Wren", text = "You said: " .. ev.text:sub(1, 60) } end) end
end)
