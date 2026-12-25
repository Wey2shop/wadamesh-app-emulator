-- SPDX-License-Identifier: GPL-3.0-or-later
-- demo_quiz.lua: learn the phonetic alphabet. Shows questions with answers in a list, random picks and a saved best run.
-- Change WORDS to make a quiz about anything.

local app = {}
local ui, sys, store = wada.ui, wada.sys, wada.store
local WORDS = { A = "Alfa", B = "Bravo", C = "Charlie", D = "Delta", E = "Echo", F = "Foxtrot", G = "Golf", H = "Hotel", I = "India",
  J = "Juliett", K = "Kilo", L = "Lima", M = "Mike", N = "November", O = "Oscar", P = "Papa", Q = "Quebec", R = "Romeo", S = "Sierra",
  T = "Tango", U = "Uniform", V = "Victor", W = "Whiskey", X = "X-ray", Y = "Yankee", Z = "Zulu" }
local keys = {}
for k in pairs(WORDS) do keys[#keys + 1] = k end
table.sort(keys)
local question, info, list
local run, best, last = 0, 0, nil
local next_question

local function answer(word, right)
  if word == right then
    run = run + 1
    if run > best then best = run; store.set("best", best) end
    sys.toast("Right!")
  else
    run = 0
    sys.toast("No, it was " .. right)
  end
  next_question()
end
next_question = function()
  local k
  repeat k = keys[sys.random(1, #keys)] until k ~= last
  last = k
  question:set(k)
  info:set("Right in a row: " .. run .. "\nBest: " .. best)
  local options, used = { WORDS[k] }, { [k] = true }
  while #options < 4 do                        -- three wrong ones, all different
    local o = keys[sys.random(1, #keys)]
    if not used[o] then used[o] = true; options[#options + 1] = WORDS[o] end
  end
  for i = #options, 2, -1 do                   -- shuffle them
    local j = sys.random(1, i)
    options[i], options[j] = options[j], options[i]
  end
  list:clear()
  for _, o in ipairs(options) do list:add(o, function() answer(o, WORDS[k]) end) end
end

function app.on_open(w, h)
  best = store.get("best", 0)
  question = ui.label("", 20, 14, 24, ui.colors.accent, true)
  info = ui.label("", 90, 12, 12, ui.colors.sub)
  info:width(w - 100, "left")
  list = ui.list(8, 58, w - 16, h - 62)
  next_question()
end

return app
