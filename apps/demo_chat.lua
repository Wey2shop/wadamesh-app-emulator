-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_chat.lua: a small channel chat. Shows lists, typing, sending and receiving.

local app = {}
local ui, mesh = wada.ui, wada.mesh
local channel, list, title
local MAX = 40                                 -- keep a limited number of lines: memory is small
local lines = {}

local function add(text, color)
  lines[#lines + 1] = { text, color }
  if #lines > MAX then table.remove(lines, 1) end
  list:clear()
  for i, l in ipairs(lines) do
    list:add(l[1])
    if l[2] then list:color(i, l[2]) end
  end
  list:select(#lines)
end

local function show_channel() title:set("Channel: " .. channel) end

local function next_channel()
  local names = mesh.channels()
  local at = 0
  for i, n in ipairs(names) do if n == channel then at = i end end
  channel = names[at % #names + 1] or "Public"
  wada.store.set("channel", channel)
  show_channel()
end

local function write()
  ui.input("Send to " .. channel, "", function(text)
    if not text or text == "" then return end
    local ok, why, wait = mesh.send(channel, text)
    if ok then add("me: " .. text, ui.colors.accent)
    else wada.sys.toast("Not sent: " .. tostring(why) .. (wait and " (" .. wait .. " s)" or "")) end
  end, 120)
end

function app.on_open(w, h)
  channel = wada.store.get("channel", "Public")
  title = ui.label("", 8, 8, 14)
  show_channel()
  list = ui.list(0, 32, w, h - 76)
  ui.button("Write", 8, h - 38, 90, 32, write)
  ui.button("Next channel", 106, h - 38, 120, 32, next_channel)
  add("Messages show here", ui.colors.sub)
end

function app.on_message(ev)
  if ev.kind == "dm" then add("(private) " .. ev.sender .. ": " .. ev.text, ui.colors.warn)
  elseif ev.channel == channel then add(ev.sender .. ": " .. ev.text) end
end

return app
