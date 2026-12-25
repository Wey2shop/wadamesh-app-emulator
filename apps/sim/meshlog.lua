-- Test script for Meshlog: made-up ham stations on #qrz. Callsigns starting with Q are never issued.
local CH = "#qrz"
sim.channel(CH)
local hams = {
  { "Q7OTR", "Otter", "IO83TT", "c5" }, { "Q4KES", "Kestrel", "IO94FL", "c5,12" }, { "Q2HRN", "Heron", "IO75UV", "" },
  { "Q9FEL", "Fellrunner", "JO02", "12,7e,c5" }, { "Q5AVN", "Avon", "IO93AE", "c5,12,7e" }, { "Q8LND", "Thames", "IO91WM", "12,a3,c5" },
  { "Q1TYN", "Tyne", "IO94EX", "c5" }, { "Q7GLA/M", "Clyde mobile", "IO75UU", "7e" },
}
local codes, you, turn = {}, nil, 0
local LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local function code() local s = ""; for _ = 1, 4 do local i = sim.random(1, 32); s = s .. LETTERS:sub(i, i) end return s end
local function next_ham() turn = turn % #hams + 1; return hams[turn] end
local function say(h, text) sim.message{ channel = CH, from = h[2], text = text, path = h[4] } end
local function call_you(h) codes[h[1]] = code(); say(h, you .. " DE " .. h[1] .. " " .. h[3] .. " " .. codes[h[1]] .. " NAME " .. h[2]) end

sim.button("Station calls CQ", function() local h = next_ham(); say(h, "CQ DE " .. h[1] .. " " .. h[3]) end)
sim.button("Station calls you", function()
  if you then call_you(next_ham()) else sim.log("send a CQ from Meshlog first, so the station knows your callsign") end
end)
local answers = sim.toggle("Stations answer", true)
local busy = sim.toggle("Busy channel", false)

sim.on_send(function(ev)
  if ev.to ~= CH or not answers() then return end
  local w = {}
  for x in ev.text:upper():gsub(" #%d+$", ""):gsub(" NAME .*$", ""):gmatch("%S+") do w[#w + 1] = x end
  if w[1] == "CQ" and w[2] == "DE" then
    you = w[3]
    for i = 1, busy() and 4 or 1 do local h = next_ham(); sim.after(i * 3 + sim.random(0, 2), function() call_you(h) end) end
    return
  end
  local h
  for _, x in ipairs(hams) do if x[1] == w[1] then h = x end end
  if not h or w[2] ~= "DE" then return end
  you = w[3]
  if #w == 5 then                                -- you called them: they send your code back with theirs
    codes[h[1]] = code()
    sim.after(sim.random(3, 6), function() say(h, you .. " DE " .. h[1] .. " " .. h[3] .. " R " .. w[5] .. " " .. codes[h[1]] .. " NAME " .. h[2]) end)
  elseif #w == 7 and w[6] == codes[h[1]] then    -- you confirmed their call: they finish it
    sim.after(sim.random(3, 6), function() say(h, you .. " DE " .. h[1] .. " R " .. w[7] .. " 73") end)
  elseif #w == 6 then
    sim.log(h[2] .. " logged you: code " .. (w[5] == codes[h[1]] and "right" or "WRONG"))
  end
end)

sim.every(12, function()                         -- other people working each other
  if not busy() then return end
  local a, b, ca, cb = next_ham(), next_ham(), code(), code()
  say(a, "CQ DE " .. a[1] .. " " .. a[3])
  sim.after(4, function() say(b, a[1] .. " DE " .. b[1] .. " " .. b[3] .. " " .. cb) end)
  sim.after(8, function() say(a, b[1] .. " DE " .. a[1] .. " " .. a[3] .. " R " .. cb .. " " .. ca) end)
  sim.after(11, function() say(b, a[1] .. " DE " .. b[1] .. " R " .. ca .. " 73") end)
end)
