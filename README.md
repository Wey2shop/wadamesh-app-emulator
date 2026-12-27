# WADAMESH app workshop (unofficial)

Write a [WADAMESH](https://github.com/ALLFATHER-BV/wadamesh) Lua app on the left and watch it run on a pretend device on the right, with a pretend mesh to test it against. No device or install needed.

**Open it: <https://wey2shop.github.io/wadamesh-app-emulator/>**

> **Unofficial.** This isn't part of the WADAMESH project and isn't endorsed by it. It's a hand-written mock of the app SDK (API v1), not the real firmware: always try your app on a device before you share it.

![The workshop: code on the left, the device and test tools on the right](docs/screenshot.png)

## Writing an app

1. New to this? Work through the eight short **tutorials** at the top of the list. Each ends with things to try.
2. To build something, press **New app** and start from a **template**: the menus, buttons and saving are already made.
3. Change the code. With **Live** ticked, the app restarts about a second after you stop typing, as long as the code has no mistakes in it. Otherwise press **Run** (Ctrl+Enter).
4. Mistakes show under the code with their line number. Click one to go there.
5. Press **Download** and copy the `.lua` file to your device's apps folder. **More** has the small `.json` manifest that goes with it.

**Your code stays in your browser.** Nothing you write or open is uploaded. It's kept between visits, but clearing your browser's data deletes it, so download anything you want to keep.

The **SDK help** tab lists the calls you can use, and the editor suggests them as you type `wada.` (or press Ctrl+Space). The full documentation is at [wadamesh.com/sdk.html](https://wadamesh.com/sdk.html).

## Testing it

These work with any app:

- **Device:** a T-Deck or a ThinkNode M9, with a button to swap between them, each on beta_112 or newer firmware. Your app runs on the screen of the device's picture and the keys work: letters, sym and shift, the T-Deck's touchscreen and trackball (drag it to roll, click to press), and the M9's d-pad and function keys. Your computer's keyboard works too. On the M9, both the ↵ key and the middle of the d-pad press OK.
- **Traffic:** packets and channel chat at any rate, bursts, long routes, and custom packets with your own signal and path.
- **Messages:** your own channel names, and any message from anyone by any route, once or repeating. Also the read and send permissions, and the radio's sending limits.
- **GPS:** walk, travel or jump anywhere, change the satellites, lose the fix, or make the position wander.
- **Nodes:** edit the contact list, or add 25 at a time to see how your app copes.
- **Time:** speed it up, set the clock, or leave the screen off for a day.
- **Device:** battery, the home screen widget, how hard the app is working, and what it has saved.

### Test scripts

The **Test script** tab holds a second small Lua program that plays the rest of the mesh. It can send messages, answer your app, move the GPS, and add its own buttons:

```lua
sim.button("Say hello", function()
  sim.message{ channel = "Public", from = "Otter", text = "hello", path = "c5,12" }
end)

sim.on_send(function(ev)            -- your app sent something
  sim.after(3, function()
    sim.message{ channel = ev.to, from = "Kestrel", text = "Got it: " .. ev.text }
  end)
end)
```

The scripts in `apps/sim/` are longer examples: rival players for Mesh Turf, a family for Shared Calendar, friends for Enigma and ham stations for Meshlog.

## What it checks

Each callback has the device's 100,000-instruction budget (500,000 to load and open). Canvas calls must get whole numbers, saved lines must be under 192 bytes, files are written once a second at most, and an app gets 8 timers. It warns for every megabyte of canvas an app holds, since the firmware frees canvases only when the app closes.

## Limits

- It's a mock. It doesn't enforce the device's memory limit for each app, and fonts, colours and timing differ.
- There's no audio, images, I2C, sensors, web requests or discovery results. Calls to those return nothing or "unsupported".
- Map tiles come from OpenStreetMap's public server, so please keep use light ([tile usage policy](https://operations.osmfoundation.org/policies/tiles/)). Map data © OpenStreetMap contributors.
- The page loads [wasmoon](https://github.com/ceifa/wasmoon) (Lua 5.4) and [CodeMirror](https://codemirror.net/5/) (the editor), both MIT licensed, from the jsDelivr CDN, so it needs internet.
- The demo mesh is in the Lake District, an arbitrary neutral spot.

## Running it on your own computer

You need Python 3 and a modern browser.

```sh
git clone https://github.com/Wey2shop/wadamesh-app-emulator.git
cd wadamesh-app-emulator
python -m http.server 8777 --bind 127.0.0.1
```

Then open <http://127.0.0.1:8777/>. Any other `.lua` file you put in `apps/` shows up in the list too. `127.0.0.1` means only your own computer can reach it.

## Tutorials

| Tutorial | What it shows |
|---|---|
| [`tut_1_hello`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_1_hello) | Text, a button, and something that changes |
| [`tut_2_keys`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_2_keys) | Keys, the trackball or d-pad, and touch |
| [`tut_3_draw`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_3_draw) | Drawing on a canvas: boxes, lines, circles, a graph |
| [`tut_4_time`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_4_time) | A clock, movement, and doing something later |
| [`tut_5_save`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_5_save) | Remembering things with `wada.store` and `wada.fs` |
| [`tut_6_pages`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_6_pages) | Pages and menus from one list |
| [`tut_7_receive`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_7_receive) | Hearing messages and packets |
| [`tut_8_send`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tut_8_send) | Sending on a private channel, and the radio's limits |

## Templates

Complete small apps to build on. Open one and press **New app** to make your own copy.

| Template | What it shows |
|---|---|
| [`tpl_app`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_app) | Home page, Menu, Settings, Help and an "are you sure?" page. Start here for most apps |
| [`tpl_records`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_records) | A list of things to add, open, change and delete, kept in a file |
| [`tpl_chat`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_chat) | A chat on a private channel: bubbles, typing, a sending queue and history |
| [`tpl_controls`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_controls) | Switch, slider, number, choice, text, progress and button on one page |
| [`tpl_tiles`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_tiles) | A home page of picture tiles with number badges |
| [`tpl_dashboard`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_dashboard) | Live numbers on tabs, bars, a graph and the home screen widget |
| [`tpl_map`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_map) | A map with places to save, name and find again |
| [`tpl_game`](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=tpl_game) | Title page, playing, pause, game over, levels and best score |

Each has the same **UI kit** at the top and a **YOUR APP** part below it. You only need to change the second part. The kit handles touch on the T-Deck and keys on the ThinkNode M9, both firmwares, one reused canvas and list, and saving no faster than the device allows. The notes at the top of the kit list what it can do:

```lua
open_menu = function()
  show{ title = "Menu", rows = {
    { "Settings >", open_settings },
    { "Delete all", function() confirm("Delete all?", "This can't be undone.", "Yes, delete", delete_all, open_menu) end },
    { "< Back", open_home },
  } }
end
```

## Games

| Game | About it |
|---|---|
| [Sudoku](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_sudoku) 🏆 | Four levels, small notes, hints, clashes in red, and your game kept while closed |
| [Word search](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_wordsearch) 🏆 | Twelve themes, six to unlock; words are hidden afresh each time |
| [Paddle ball, like Pong](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_pong) | Against the device, first to 7 |
| [Brick breaker, like Breakout](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_bricks) | Waves of bricks, some needing two hits |
| [Alien waves, like Space Invaders](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_aliens) | Many moving things at once |
| [Minesweeper](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_mines) 🏆 | The first square is always safe, and a shield saves you from one mine a game |
| [2048](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_2048) | Slide and join tiles; kept while closed |
| [Fifteen](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_fifteen) | Slide the tiles into order; kept while closed |
| [Four in a row](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_four) 🏆 | Four opponents, undos, and discs to unlock; the device thinks ahead a little on each tick |
| [Noughts and crosses](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_noughts) | On Hard the device never loses |
| [Pairs](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_pairs) | Matching cards with drawn pictures |
| [Word guess, like Hangman](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=game_words) | Uses the keyboard; easy to put your own words in |
| [Snake](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=demo_snake) | The shortest one to read |

The four marked 🏆 have **goals**: ranks from 1 to 20, twelve badges each, things to unlock (an Expert level, board colours, themes and discs), and the next goal always on show. They use a **goal kit**: fill in `G.badges`, `G.unlocks` and `G.par` for your own game.

Except Snake, each of the others has a **game kit** (title page, levels, pause, best scores) with the game itself below **YOUR GAME**, so you can swap in your own. They're original code; other games' names belong to their owners.

### 3D games

| Game | About it |
|---|---|
| [Dot Chase 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_dots) | Eat the dots, dodge the ghosts; you steer by the 2D map |
| [Maze 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_maze) | Find the keys, then the gate |
| [Crypt 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_crypt) | Explore, fight and find the stairs |
| [Road Race 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_race) | Overtake, dodge and boost |
| [Star Patrol 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_stars) | Shoot through waves, then a boss |
| [Block Drop 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_blocks) | Falling blocks: fill a row to clear it |
| [Lucky Reels 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_slots) | Three reels with nudges; pretend coins only |
| [Penny Pusher 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_penny) | Push coins and prizes off the shelf; pretend coins only |
| [Smack a Node 3D](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=g3d_smack) | Hit the nodes as they pop up, but leave the green ones |

Each has four levels, ranks, badges and unlocks. They were made for the T-Deck's speed (about 10 frames a second) and an app's 256 KB of memory, and tried on a real T-Deck.

## Demos and complete apps

| App | What it shows |
|---|---|
| `demo_chat` | Lists, typing, sending and receiving on a channel |
| `demo_radar` | GPS, contacts, distance and drawing on a canvas |
| `demo_traffic` | Received packets, a chart and the home screen widget |
| `demo_compass` | GPS, contacts and direction: an arrow to any node |
| `demo_pixels` | A cursor for keys and touch, and a drawing kept in a file |
| `demo_timer` | A countdown with a ring that empties, and beeps |
| `demo_quiz` | Questions with answers in a list, and a saved best run |
| `hello_caps` | The smallest example: board capabilities and live radio stats |
| `calendar` | Canvas drawing, lists, notes kept with `wada.fs`, the widget |
| `period` | A month page built on Calendar, with a widget countdown and a settings menu |
| `mhmap` | `wada.map` with a grid overlay, tap-to-look, and zoom and pan modes for the M9 |
| `meshturf` | Channel messaging on a private channel, signed messages, anti-cheat, sending zones and answering asks |
| `meshpet` | Reading received packets, an animated canvas, careful store writes |
| `sharecal` | Calendar plus single events sent over a private channel, landing in an Inbox to add or reject |
| `enigma` | A chat for a private channel, enciphered on an Enigma machine: each message as received, then deciphered. [Open it](https://wey2shop.github.io/wadamesh-app-emulator/emulator/?app=enigma). For fun: Enigma was broken long ago |
| `meshlog` | A ham radio log book: contacts confirmed both ways over a channel, one canvas for the whole app, a coloured grid map |

All of the complete apps except Enigma are submitted to the WADAMESH Store. The `.json` beside each `.lua` is its Store manifest.

## Provided as is

There's no ongoing maintenance planned for this emulator or the example apps. You're welcome to fork it, fix it, extend it, break it or translate it. Pull requests are welcome, but they may not get a quick answer.

## Licence

GPL-3.0-or-later, the same as WADAMESH. See [LICENSE](LICENSE).

The device drawings in `emulator/devices/` are by the Meshtastic project's contributors, from its [web flasher](https://github.com/meshtastic/web-flasher), under GPL-3.0. Product names and logos belong to their owners, who aren't involved in this project.
