-- SPDX-License-Identifier: GPL-3.0-or-later
-- TEMPLATE: a chat page for one private channel: bubbles, typing at the bottom, a sending queue, and history.
-- It only ever uses a private channel, never Public, #hashtag or test ones: apps shouldn't add traffic there.
-- To send your own kind of message (a move, a reading, a date), change what send() and app.on_message do.
-- Permissions: "Read channel messages" is never asked for. The user turns it on in Settings > App permissions.
-- "Post to channels as me" is asked on the first send.

-- ======================================================================================
-- UI KIT: the same in every template. You can leave it alone and scroll down to YOUR APP.
--
--   show{ title = "Menu", text = "...", rows = { { "Settings >", open_settings }, ... } }     a list page
--   show{ title = "Home", draw = fn, menu = open_menu, back = fn, tick = fn, tap = fn(x, y),
--         keys = { ok = fn, up = fn, down = fn, left = fn, right = fn, m = fn }, typed = fn(letter) }    a drawn page
--   button("Save", x, y, w, h, fn)   inside draw: a button to tap      redraw()   draw the page again soon
--   ask(title, start_text, fn, max)  the typing window                 toast(text)   a short message
--   confirm(title, text, "Yes, delete", yes, no)                       choose(title, options, current, fn, back)
--   fit(text, w, size)  cut to a width                                 para(text, x, y, w, size, color, bottom)  wrapped
--   save_soon("file.txt", function() return text end)                  save_value(key, text), load_value(key, default)
--
-- It works by touch on the T-Deck and by keys on the ThinkNode M9, where Right opens the menu and Left goes back.
local app = {}
local ui, sys, store, mesh, fs = wada.ui, wada.sys, wada.store, wada.mesh, wada.fs
local floor, min, max = math.floor, math.min, math.max
local caps = sys.caps()
local TOUCH = caps.touch ~= false
local BG, PANEL, BOX, MINE, EDGE = 0x0D121B, 0x060A18, 0x1B2230, 0x17324A, 0x46515F
local WHITE, GREY, GOLD, CYAN, GREEN, RED = 0xFFFFFF, 0x8A919C, 0xFFC94A, 0x5FD7E8, 0x4DD07A, 0xFF6B6B
local W, H, HEAD = 320, 218, 26            -- the page, and the height of the title bar
local cv, list, page                       -- one canvas and one list, reused: a canvas's memory is only freed on closing
local btns, dirty, ok_next, ok_ms = {}, false, nil, -1e9
local to_save, save_ms = {}, -1e9
local finger = { on = TOUCH and not caps.tap, enter = -1e9 }     -- beta_112 has no app.on_tap: build taps from down and up

local function toast(text) sys.toast(text) end
local function redraw() dirty = true end
local function clean(s, n) return (tostring(s or ""):gsub("%c+", " "):gsub("^%s+", ""):gsub("%s+$", "")):sub(1, n or 200) end
local function fit(s, w, size)
  if ui.text_w(s, size) <= w then return s end
  local lo, hi = 0, #s
  while lo < hi do
    local mid = (lo + hi + 1) // 2
    if ui.text_w(s:sub(1, mid) .. "..", size) <= w then lo = mid else hi = mid - 1 end
  end
  return s:sub(1, lo) .. ".."
end
local function wrap(text, w, size)
  local out, line = {}, ""
  for word in text:gmatch("%S+") do
    word = fit(word, w, size)
    local try = line == "" and word or line .. " " .. word
    if line ~= "" and ui.text_w(try, size) > w then out[#out + 1] = line; line = word else line = try end
  end
  if line ~= "" then out[#out + 1] = line end
  return out
end
local function para(text, x, y, w, size, color, bottom)      -- returns the y below it
  local lh = ui.text_h(size)
  for _, l in ipairs(wrap(text, w, size)) do
    if y + lh > (bottom or H) then break end
    cv:text(x, y, l, color, size)
    y = y + lh
  end
  return y
end
local function button(text, x, y, w, h, fn)
  btns[#btns + 1] = { x = x, y = y, w = w, h = h, fn = fn }
  cv:rect(x, y, w, h, 0x2A323C, true, 6)
  cv:rect(x, y, w, h, EDGE, false, 6)
  cv:text(x + (w - ui.text_w(text, 14)) // 2, y + (h - ui.text_h(14)) // 2, text, WHITE, 14)
end

local function rows_top(n) return max(HEAD + 20, H - n * (ui.text_h(12) + 14) - 8) end
local function draw_page()
  dirty, btns = false, {}
  cv:fill(BG)
  if page.draw then page.draw() end
  if page.rows then
    local top = rows_top(#page.rows)
    cv:rect(0, top, W, H - top, 0x16191F)
    if page.text then para(page.text, 10, HEAD + 4, W - 20, 12, GREY, top) end
  end
  cv:rect(0, 0, W, HEAD, PANEL)                              -- last, over anything that sticks out
  local label = page.menu and (page.menu_label or (TOUCH and "Menu" or "Menu >"))
  local mw = label and ui.text_w(label, 14) + 14 or 0
  cv:text(8, 4, fit(page.title or "", W - mw - 20, 16), WHITE, 16)
  if label then button(label, W - mw - 4, 3, mw, 20, page.menu) end
end

local on_key
local function show(p)
  if page and page.leave then page.leave() end
  page, ok_next, ok_ms = p, nil, sys.millis()                -- the end of an OK press must not act on the new page
  if not cv then cv = ui.canvas(W, H); cv:pos(0, 0) end
  if list then list:clear(); list:pos(W + 20, 0) end
  draw_page()
  if p.rows then
    if not list then list = ui.list(8, HEAD + 24, W - 16, H - HEAD - 26) end
    list:pos(8, rows_top(#p.rows) + 4)
    for _, r in ipairs(p.rows) do list:add(r[1], function() if r[2] then r[2]() end end) end
    if p.select then list:select(p.select) end
  end
  if not TOUCH then app.on_input = not p.rows and on_key or nil end     -- the M9's cursor walks a list only without on_input
end

local function ask(title, start, fn, n)
  ui.input(title, tostring(start or ""), function(t) if t then fn(clean(t, n)) end redraw() end, n or 60)
end
local function confirm(title, text, yes_text, yes, no)
  show{ title = title, text = text, rows = { { "No", no }, { yes_text, yes } } }
end
local function choose(title, options, current, fn, back)
  local rows, at = {}, nil
  for i, o in ipairs(options) do
    if o == current then at = i end
    rows[i] = { (o == current and "* " or "") .. o, function() fn(o, i) end }
  end
  rows[#rows + 1] = { "< Back", back }
  show{ title = title, rows = rows, select = at }
end

local function load_value(key, default) return tostring(store.get(key, "")):match("^=(.*)$") or default end
local function save_value(key, text) store.set(key, "=" .. text) end      -- the = keeps "007" from coming back as the number 7
local function save_soon(name, fn) to_save[name] = fn end                 -- files take one write a second
local function save_files(now)
  if now - save_ms < 1200 then return end
  local name, fn = next(to_save)
  if not name then return end
  save_ms = now
  if fs.write(name, fn()) then to_save[name] = nil end
end

local function press(k)
  local p = page
  local f = p.keys and p.keys[k]
  if f then f()
  elseif #k == 1 and p.typed then p.typed(k)
  elseif k == "right" and p.menu and not TOUCH then p.menu()
  elseif (k == "backspace" or (k == "left" and not TOUCH)) and p.back then p.back()
  else return end
  redraw()
end
on_key = function(ev)
  local t, now = ev.type, sys.millis()
  if finger.on then
    if t == "down" then finger.at = { x = ev.x, y = ev.y, page = page }; return
    elseif t == "up" then
      local d = finger.at
      finger.at = nil
      if d and now - finger.enter > 300 and math.abs(ev.x - d.x) <= 12 and math.abs(ev.y - d.y) <= 12 then finger.tap = d end
      return
    elseif t == "swipe" then finger.at = nil
    elseif ev.key == "enter" then finger.enter, finger.tap = now, nil end
  end
  local k = t == "swipe" and ev.dir or t == "key" and ev.key or nil
  if k == "enter" or (t == "up" and not TOUCH) then          -- OK on the M9 comes as down, up and enter: count it once
    if now - ok_ms >= 400 then ok_ms, ok_next = now, page end
  elseif k then
    if #k == 1 then ok_ms = -1e9 end                         -- Enter counts straight after typing
    press(k)
  end
end
app.on_input = on_key
function app.on_tap(ev)
  if ev.type == "long" then if page.hold then page.hold(ev.x, ev.y); redraw() end return end
  for _, b in ipairs(btns) do
    if ev.x >= b.x - 3 and ev.x <= b.x + b.w + 3 and ev.y >= b.y - 3 and ev.y <= b.y + b.h + 3 then b.fn(); redraw(); return end
  end
  if page.tap then page.tap(ev.x, ev.y); redraw() end
end
function app.on_open(w, h)
  W, H = w, h
  app.start()
  wada.timer.every(app.tick_ms or 250)
end
function app.on_tick()
  local t, p = finger.tap, ok_next
  finger.tap, ok_next = nil, nil
  if t and t.page == page then app.on_tap({ type = "tap", x = t.x, y = t.y }) end
  if p and p == page then press("ok") end                    -- on the tick, so the rest of the press can't pick a row
  if page.tick then page.tick() end
  save_files(sys.millis())
  if dirty then draw_page() end
end
function app.on_close()
  if app.stop then app.stop() end
  if page and page.leave then page.leave() end
  for name, fn in pairs(to_save) do fs.write(name, fn()) end
end
-- ================================ END OF THE UI KIT ==================================

-- YOUR APP

local FILE, KEEP = "chat.txt", 30
local FOOT = 28
local chat = {}                                              -- { from, text, ts, me, wait, failed }, oldest first
local bottom, draft, channel = 0, "", nil
local queue, next_send = {}, 0
local open_chat, open_menu, open_channel

local function save()
  save_soon(FILE, function()
    local out = {}
    for i, m in ipairs(chat) do out[i] = (m.me and ((m.wait or m.failed) and "f" or "m") or "r") .. " " .. m.ts .. " " .. m.from .. "\t" .. m.text end
    return table.concat(out, "\n") .. "\n"
  end)
end
local function load_chat()
  for line in (fs.read(FILE) or ""):gmatch("[^\n]+") do
    local k, ts, from, text = line:match("^(%l) (%d+) ([^\t]*)\t(.*)$")
    if k and #chat < KEEP then
      chat[#chat + 1] = { from = from, text = text, ts = math.tointeger(tonumber(ts)) or 0, me = k ~= "r" or nil, failed = k == "f" or nil }
    end
  end
  bottom = #chat
end
local function add(m)
  local follow = bottom >= #chat                             -- stay put if you've scrolled up to read
  chat[#chat + 1] = m
  if #chat > KEEP then table.remove(chat, 1); bottom = max(1, bottom - 1) end
  if follow or m.me then bottom = #chat end
  save(); redraw()
end

-- ---------- private channels only ----------
local function is_private(c)
  local n = c:lower()
  return n ~= "public" and n:sub(1, 1) ~= "#" and not n:find("test", 1, true)
end
local function private_channels()
  local out = {}
  for _, c in ipairs(mesh.channels()) do if is_private(c) then out[#out + 1] = c end end
  return out
end

-- ---------- sending and receiving ----------
local function room() return max(20, 160 - #(mesh.self().name or "") - 2) end      -- MeshCore caps "Name: text" at 160
local function send()
  local text = clean(draft, room())
  if text == "" then return end
  if not channel then open_channel(); return end
  if #queue >= 3 then toast("Still sending: try again in a moment"); return end
  local m = { from = "Me", text = text, ts = sys.epoch(), me = true, wait = true }
  queue[#queue + 1] = m
  draft = ""
  add(m)
end
local function pump()                                        -- the radio takes 3 in a row, then about 1 a minute
  local m, now = queue[1], sys.millis()
  if not m or now < next_send then return end
  local ok, why, wait = mesh.send(channel, m.text)
  if ok then m.wait = nil; next_send = now + 5200
  elseif why == "too fast" or why == "rate limited" then next_send = now + (tonumber(wait) or 5) * 1000 + 200; return
  elseif why == "permission requested" then next_send = now + 3000; return            -- the user is being asked: try again
  else m.wait, m.failed = nil, true; toast("Not sent: " .. tostring(why)) end
  table.remove(queue, 1)
  save(); redraw()
end
function app.on_message(ev)
  if ev.kind ~= "channel" or ev.channel ~= channel or ev.sender == mesh.self().name then return end
  add({ from = clean(ev.sender, 20), text = clean(ev.text, 180), ts = sys.epoch() })
end

-- ---------- the chat page ----------
local function clock(ts) return string.format("%02d:%02d", ts % 86400 // 3600, ts % 3600 // 60) end
local function draw_chat()
  if #chat == 0 then
    para(channel and "Nothing yet. Just start typing. If you hear nothing, turn on Read channel messages in Settings > App permissions."
      or "Pick your group's private channel first: " .. (TOUCH and "Menu > Channel." or "press OK."), 12, 50, W - 24, 12, GREY)
  end
  local y = H - FOOT - 2
  for i = bottom, 1, -1 do
    local m = chat[i]
    local lines, x, w = wrap(m.text, W - 50, 14), m.me and 26 or 6, W - 32
    local h = 20 + #lines * 17
    y = y - h - 4
    if y + h < HEAD then break end
    cv:rect(x, y, w, h, m.me and MINE or BOX, true, 6)
    local s = m.failed and "not sent" or m.wait and "sending..." or clock(m.ts)
    cv:text(x + 8, y + 1, fit(m.from, w - 90, 12), m.me and CYAN or GREEN, 12)
    cv:text(x + w - ui.text_w(s, 12) - 7, y + 1, s, m.failed and RED or m.wait and GOLD or GREY, 12)
    for k, l in ipairs(lines) do cv:text(x + 8, y + 16 + (k - 1) * 17, l, WHITE, 14) end
  end
  cv:rect(0, H - FOOT, W, FOOT, PANEL)
  local w = TOUCH and W - 62 or W - 8
  cv:rect(4, H - FOOT + 3, w, 22, BOX, true, 6)
  if draft == "" then cv:text(12, H - FOOT + 6, TOUCH and "Type a message" or "Type a message   Right: menu", GREY, 12)
  else
    local s = draft
    while ui.text_w(s, 14) > w - 50 do s = s:sub(2) end      -- the end of a long one
    cv:text(12, H - FOOT + 5, s .. "_", WHITE, 14)
    local n = tostring(room() - #draft)
    cv:text(w - ui.text_w(n, 12), H - FOOT + 6, n, GREY, 12)
  end
  if TOUCH then button("Send", W - 54, H - FOOT + 3, 50, 22, send) end
end
open_chat = function()
  show{ title = channel or "My chat", menu = open_menu, draw = draw_chat,
    typed = function(ch) if #draft < room() then draft = draft .. ch; bottom = #chat end end,
    tap = function(_, y) if y > H - FOOT then ask("Message", draft, function(t) draft = t end, room()) end end,
    keys = {
      ok = function() if draft == "" and not channel then open_channel() else send() end end,
      backspace = function() draft = draft:sub(1, -2) end,
      up = function() bottom = max(min(1, #chat), bottom - 1) end,
      down = function() bottom = min(#chat, bottom + 1) end,
    } }
end

open_menu = function()
  show{ title = "Menu", rows = {
    { "Channel: " .. (channel or "(pick one)"), open_channel },
    { "Clear the chat", function()
      confirm("Clear the chat?", "On this device only.", "Yes, clear it", function()
        if #queue > 0 then toast("Still sending: try again in a moment"); return end
        chat, bottom = {}, 0
        save(); open_chat()
      end, open_menu)
    end },
    { "Help", function()
      show{ title = "Help", text = "Everyone picks the same private channel. The app hears it only while it's open. If nothing arrives, turn on Read channel messages in Settings > App permissions.",
        rows = { { "< Back", open_menu } } }
    end },
    { "< Back to the chat", open_chat },
  } }
end
open_channel = function()
  local cs = private_channels()
  if #cs == 0 then
    show{ title = "No private channel", text = "Make a private channel in WADAMESH, share it with your group, then pick it here.", rows = { { "< Back", open_chat } } }
    return
  end
  choose("Pick the channel", cs, channel, function(c)
    for _, m in ipairs(queue) do m.wait, m.failed = nil, true end      -- never send to the wrong group
    queue, channel = {}, c
    save_value("channel", c)
    open_chat()
  end, open_chat)
end

function app.start()
  local c = load_value("channel", "")
  for _, x in ipairs(private_channels()) do if x == c then channel = c end end      -- only if it's still there
  load_chat()
  open_chat()
  wada.timer.every(500, pump)
end

return app
