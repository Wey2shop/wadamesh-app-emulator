-- Test script for Shared Calendar: a family sending events on a private channel.
sim.channel("Family")
local events = { { "Dad", "Football training 10am, boots in the car" }, { "Gran", "Sunday lunch at mine, 1pm" }, { "Sam", "School play rehearsal till 5" },
  { "Dad", "Bins out tonight" }, { "Gran", "Dentist 3:15, can someone drive me?" }, { "Sam", "Sleepover at Alex's" } }

local function sig(body)
  local a, b = 7, 11
  for i = 1, #body do local ch = body:byte(i); a = (a * 131 + ch) % 65521; b = (b * 137 + ch + a) % 65519 end
  return string.format("%04x", (a ~ b) & 0xFFFF)
end
local last
local function make(rule)
  local e, d = sim.pick(events), sim.date(sim.random(1, 12))
  local body = string.format("[SC1] %04d%02d%02d%s %s %s", d.year, d.month, d.day, rule or "", sim.hex(6), e[2])
  return { channel = "Family", from = e[1], text = body .. " ~" .. sig(body) }
end
sim.button("Family sends an event", function() last = make(); sim.message(last) end)
sim.button("Sends a weekly event", function() last = make("+W8"); sim.message(last) end)
sim.button("Same one again", function() if last then sim.message(last) end end)          -- must not be asked twice
sim.button("Event on Public", function() local m = make(); m.channel = "Public"; sim.message(m) end)   -- must be ignored
