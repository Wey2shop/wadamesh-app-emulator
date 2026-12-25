-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 5: remembering things after the app closes. Small things go in wada.store, longer ones in a file.

local app = {}
local ui, store, fs = wada.ui, wada.store, wada.fs
local hello, diary, W

local function show_name() hello:set("Hello, " .. store.get("name", "stranger")) end
local function show_diary()
  local text = fs.read("diary.txt") or "Nothing written yet"
  diary:set(text:sub(-160))                    -- only the end of it, so it fits
end

local function change_name()
  ui.input("What's your name?", store.get("name", ""), function(text)
    if text and text ~= "" then                -- text is nil if they press Cancel
      store.set("name", text)                  -- a name for the value, then the value
      show_name()
    end
  end, 20)                                     -- 20 letters at most
end
local function write_line()
  ui.input("A line for the diary", "", function(text)
    if not text or text == "" then return end
    local ok, why = fs.append("diary.txt", text .. "\n")      -- adds to the end of the file
    if ok then show_diary() else wada.sys.toast("Not saved: " .. why) end      -- one write a second is allowed
  end, 60)
end

function app.on_open(w, h)
  W = w
  local times = store.get("times", 0) + 1      -- 0 if it was never saved
  store.set("times", times)
  hello = ui.label("", 12, 10, 16)
  show_name()
  ui.label("Opened " .. times .. (times == 1 and " time" or " times"), 12, 36, 12, ui.colors.sub)
  ui.button("My name", 12, 58, 100, 32, change_name)
  ui.button("Write a line", 124, 58, 120, 32, write_line)
  diary = ui.label("", 12, 102, 14)
  diary:width(W - 24, "left")                  -- long lines wrap at this width
  show_diary()
end

return app

-- TRY THIS
--   1. Close and open the app with the button at the top: it remembers.
--   2. Press Clear saved data and see what a new user sees.
--   3. Add a button that deletes the diary with fs.remove("diary.txt").
