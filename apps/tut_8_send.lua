-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 8: sending. Only when the user asks for it, and always say what happened.
-- Everyone shares the radio, so WADAMESH allows 3 posts in a row and then about 1 a minute.

local app = {}
local ui, mesh = wada.ui, wada.mesh
local where, result
local channel

-- Apps should use a private channel of the user's own, not Public or a #hashtag one that everyone hears.
local function private_channels()
  local out = {}
  for _, name in ipairs(mesh.channels()) do
    if name ~= "Public" and name:sub(1, 1) ~= "#" then out[#out + 1] = name end
  end
  return out
end
local function next_channel()
  local names, at = private_channels(), 0
  for i, name in ipairs(names) do if name == channel then at = i end end
  channel = names[at % math.max(1, #names) + 1]
  where:set(channel and "Sending to: " .. channel or "No private channel on this device")
end

local function send()
  if not channel then return end
  ui.input("Message to " .. channel, "", function(text)
    if not text or text == "" then return end
    local ok, why, wait = mesh.send(channel, text)       -- did it work, why not, and how long to wait
    if ok then result:set("Sent: " .. text)
    elseif why == "permission requested" then result:set("Allow it, then send again")      -- a device asks the first time
    elseif wait then result:set("Too many: try again in " .. wait .. " seconds")
    else result:set("Not sent: " .. why) end
  end, 100)
end

function app.on_open(w, h)
  where = ui.label("", 12, 12, 14)
  next_channel()
  ui.button("Write", 12, 44, 90, 34, send)
  ui.button("Other channel", 112, 44, 130, 34, next_channel)
  result = ui.label("Nothing sent yet", 12, 96, 14, ui.colors.sub)
  result:width(w - 24, "left")
end

return app

-- TRY THIS
--   1. Send four in a row and see what comes back. The Messages tab has the limits.
--   2. Set "When an app sends" to refuse, and see that the app copes.
--   3. Open the template "Private channel chat" for a queue that waits its turn.
