-- Test script for Enigma: friends on a private channel, their machines set as the app comes (setup LXO).
sim.channel("Lodge")
local lines = {                           -- start position, enciphered message key, enciphered text
  { "Joan", "KQP KWE FGBDRZUWMKYIUQLKMFBNPMVK" },   -- KETTLE IS ON, COME OVER
  { "Alan", "WZA KER ILIWTBSDOWPGNMWZQKHJZ" },   -- MEET AT THE HUT AT 7
  { "Gordon", "BLT MBU JTCVQRFFJGGPNCQTGBSWXNLKJVT" },   -- WHO HAS THE SPARE BATTERY?
  { "Joan", "TYU FYO UCSVDBTXSSODQUCWQKLPJSLDZ" },   -- RAIN LATER, BRING A COAT
  { "Alan", "JHG ZCP YRECRLBOMLPJPLXKJ" },   -- ALL QUIET HERE!
}
local function sig(body)
  local a, b = 7, 11
  for i = 1, #body do local ch = body:byte(i); a = (a * 131 + ch) % 65521; b = (b * 137 + ch + a) % 65519 end
  return string.format("%04x", (a ~ b) & 0xFFFF)
end
local last
local function make(setup)
  local l = sim.pick(lines)
  local body = "[EN1] " .. sim.hex(6) .. " " .. setup .. " " .. l[2]
  return { channel = "Lodge", from = l[1], text = body .. " ~" .. sig(body) }
end
sim.button("A friend writes", function() last = make("LXO"); sim.message(last) end)
sim.button("From another setup", function() sim.message(make("QRS")) end)                      -- must stay enciphered
sim.button("Same one again", function() if last then sim.message(last) end end)              -- must not show twice
sim.button("On Public", function() local m = make("LXO"); m.channel = "Public"; sim.message(m) end)   -- must be ignored
