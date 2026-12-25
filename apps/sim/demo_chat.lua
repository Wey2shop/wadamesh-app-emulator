-- Test script for the chat demo: people who chat, and one who answers you.
local people = { "Otter", "Kestrel", "Heron", "Wren" }
local words = { "morning all", "anyone near the harbour?", "loud and clear", "new antenna is up", "back in an hour" }

sim.button("Someone says hello", function()
  sim.message{ channel = "Public", from = sim.pick(people), text = "hello!", path = "c5,12" }
end)
sim.button("Private message", function() sim.dm{ from = "Wren", text = "are you there?" } end)

local busy = sim.toggle("Busy channel", true)
sim.every(8, function()
  if busy() then sim.message{ channel = "Public", from = sim.pick(people), text = sim.pick(words) } end
end)

local answer = sim.toggle("Kestrel answers me", true)
sim.on_send(function(ev)
  if ev.kind == "channel" and answer() then
    sim.after(sim.random(2, 4), function()
      sim.message{ channel = ev.to, from = "Kestrel", text = "you said: " .. ev.text:sub(1, 60) }
    end)
  end
end)
