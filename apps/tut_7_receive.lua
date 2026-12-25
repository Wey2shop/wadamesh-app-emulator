-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 7: listening. Messages people send, and every packet the radio hears.
-- The Test script tab plays the other people. Press its buttons under the device.

local app = {}
local ui = wada.ui
local list, count_label
local packets = 0
local KEEP = 20                                -- memory is small: never keep everything
local lines = {}

local function add(text)
  table.insert(lines, 1, text)                 -- newest first
  lines[KEEP + 1] = nil
  list:clear()
  for _, l in ipairs(lines) do list:add(l) end
end

function app.on_open(w, h)
  count_label = ui.label("Packets heard: 0", 10, 6, 14)
  list = ui.list(8, 30, w - 16, h - 34)
  list:add("Waiting for a message")
end

-- Runs for each message, while the app is open. On a device the user must first turn on
-- "Read channel messages" for your app in Settings > App permissions. It never asks by itself.
function app.on_message(ev)
  if ev.kind == "dm" then
    add("(private) " .. ev.sender .. ": " .. ev.text)
  else
    add(ev.sender .. " on " .. ev.channel .. ": " .. ev.text)
  end
end

-- Runs for every packet, even ones you can't read. rssi is how strong it was: -60 is loud, -120 is faint.
function app.on_packet(p)
  packets = packets + 1
  count_label:set("Packets heard: " .. packets .. "   last " .. p.rssi .. " dBm")
end

return app

-- TRY THIS
--   1. Show only messages that have your name in them: ev.text:find("name", 1, true)
--   2. Show how many hops a message took: ev.hops
--   3. Beep when a private message comes: wada.sys.beep()
