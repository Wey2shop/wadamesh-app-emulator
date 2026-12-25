-- SPDX-License-Identifier: GPL-3.0-or-later
-- TUTORIAL 6: pages and menus. One list, filled again for each page.
-- The templates do this with a ready-made kit. This is the idea behind it.

local app = {}
local ui = wada.ui
local title, list
local home, animals, about                     -- named first, so each page can open the others

-- rows: { "what it says", what_it_does }
local function page(name, rows)
  title:set(name)
  list:clear()                                 -- reuse the list: don't make a new one for every page
  for _, r in ipairs(rows) do list:add(r[1], r[2]) end
end

home = function()
  page("Home", { { "Animals >", animals }, { "About >", about } })
end
animals = function()
  local rows = {}
  for _, name in ipairs({ "Otter", "Kestrel", "Heron", "Wren" }) do
    rows[#rows + 1] = { name, function() wada.sys.toast("You picked " .. name) end }
  end
  rows[#rows + 1] = { "< Back", home }         -- always give people a way back
  page("Animals", rows)
end
about = function()
  page("About", { { "Made with the app workshop" }, { "< Back", home } })
end

function app.on_open(w, h)
  title = ui.label("", 10, 6, 16)
  list = ui.list(8, 34, w - 16, h - 38)
  home()
end

return app

-- With no app.on_input in the app, the M9's arrows and OK walk the list for you.
-- TRY THIS
--   1. Add your own animal.
--   2. Make each animal open its own page, with a Back row.
--   3. Open the template "Menu, settings and help" to see this grown up.
