# WADAMESH app emulator (unofficial)

A browser emulator for [WADAMESH](https://github.com/ALLFATHER-BV/wadamesh) Lua apps. Write an app, press **Reload code**, and see it run on a mock 320×240 T-Deck screen, with no device to flash or copy files to.

> **Unofficial.** This isn't part of the WADAMESH project and isn't endorsed by it. It's a hand-written mock of the app SDK (API v1), built while making a handful of apps. It's not the real firmware: always try your app on a device before you share it.

![The emulator running Maidenhead Map](docs/screenshot.png)

## Quick start

You need Python 3 (for its built-in web server) and a modern browser.

```sh
git clone https://github.com/Wey2shop/wadamesh-app-emulator.git
cd wadamesh-app-emulator
python -m http.server 8777 --bind 127.0.0.1
```

Then open <http://127.0.0.1:8777/emulator/>. Pick an app from the list at the top, or go straight to one with `?app=<id>`, for example <http://127.0.0.1:8777/emulator/?app=mhmap>.

To try your own app, drop `<id>.lua` into `apps/`, reload the page, and pick it. After editing the file, press **Reload code**: the app restarts and its saved data is kept.

The server is bound to `127.0.0.1`, so only your own computer can reach it.

## What it emulates

- **Screen and input:** the 320×218 app body under a 22 px status bar, drawn at 2× size. Click to tap, hold ½ s to long-press, drag to swipe. Arrow keys work as the trackball, Enter as select, and letters go to the app as keys. Esc closes the app.
- **SDK calls:** `wada.ui` (label, button, panel, canvas, list, chart, input, text measuring), `wada.sys` (caps, board, clock and date, GPS, toast, random), `wada.timer`, `wada.store`, `wada.fs`, `wada.mesh` (stats, self, contacts, channels, packet log, send with permission prompts and rate limits), `wada.map` (OpenStreetMap tiles, markers, lines, to_screen and to_latlon), `wada.widget`, `wada.geo`.
- **Callbacks:** `on_open`, `on_tick`, timers, `on_input`, `on_tap`, `on_packet`, `on_message` and `on_close`. Each runs in a sandbox with the device's **100,000-instruction budget** (500,000 for loading and `on_open`); going over it closes the app with an error, as on a device.
- **Device-like limits:** canvas calls must get whole numbers, store lines must be under 192 bytes, files are capped at 32 KB with about one write per second, the widget's text lengths are limited, and the app gets 8 timers at most. The firmware frees a canvas's pixels only when the app closes, so the log warns for every megabyte of canvas an app holds.
- **Board modes** (checkboxes in the header):
  - **M9 (no touch):** a ThinkNode M9. On-screen M9 buttons appear under the screen: a d-pad with OK, plus Back and MAP. Arrows repeat while you hold them. Your keyboard works too: the arrow keys are the d-pad, Enter is OK and Esc is Back.
    - **With `on_input`,** keys reach the app as the M9 firmware sends them. Each arrow arrives as a `swipe` with its `dir`. OK arrives as a `down` and `up` pair at mid-screen, then as key `enter`.
    - **Without `on_input`,** lists and buttons get the firmware's focus cursor.
    - **Back and MAP** are firmware keys, so they close the app, as on a device; apps never receive them.
  - **beta_112 (no on_tap):** firmware before beta_113, where a touch reaches the app only as `on_input` down and up, and there is no `wada.fs.export`.
- **A fake mesh:** a demo network of 5 repeaters, a packet-rate slider, adverts, bursts, long routes, and quick channel messages and DMs.
- **Custom message:** a card for writing exactly what the app's `on_message` receives.
  - **Fields:** channel or DM, which channel (any name), the sender's name, the repeater path and the text. Press Enter in the text box to deliver it.
  - **Again** delivers the same line once more, to test duplicate and echo handling. Recent texts are offered in the text box.
  - **The 160-character cap:** a counter shows how much fits. MeshCore caps a channel post's "Sender: text" line at 160 characters and silently cuts the rest. The emulator does the same to the app's own `mesh.send` and, unless you untick it, to custom messages.
  - **Read permissions:** two switches stand for "Read channel messages" and "Read private messages". A device never asks for these; the user turns them on in Settings > App permissions. When one is off, the message is dropped and the log says so.
- **GPS:** a GPS fix that can be switched off, walking 100 m in each direction, and travel at believable speeds.
- **Time:** speed it up, skip ahead with the app asleep (packets still arrive, but no callbacks run), or force night.
- **A side panel** showing the home-screen widget, device stats, the busiest callback's instruction count, and a log of every send, permission prompt, toast and error.
- **Mesh Turf helpers:** the "GPS & game" card has fake rival players, map shares, "Get missed zones" asks (your app should answer with its zones by itself) and cheats, for testing the Mesh Turf game.
- **Shared Calendar helpers:** in the same card, family members send single events and repeating events on the private Family channel, repeat the last one, or post one on Public (which must be ignored).
- **Meshlog helpers:** in the same card, made-up ham stations on #qrz call CQ, call you, and answer your lines. **busy #qrz channel** adds ten stations working each other, with some lines lost. Their callsigns start with Q, which is never issued.

The demo mesh is placed in the Lake District, an arbitrary neutral spot.

## Limits

- It's a mock. It doesn't enforce the device's memory limit for each app. Fonts, colours, list styling and timing differ from a device, and the `sys.caps()` capabilities are fixed apart from the two board modes.
- There's no audio, images, I2C, sensors, HTTP or discovery results. Calls to those return nothing or "unsupported".
- `wada.store` and `wada.fs` data live in the browser's localStorage. **Reset app data** clears the current app's.
- Map tiles come live from OpenStreetMap's public tile server, so please keep use light (see its [tile usage policy](https://operations.osmfoundation.org/policies/tiles/)). Map data © OpenStreetMap contributors.
- The Lua engine is [wasmoon](https://github.com/ceifa/wasmoon) (Lua 5.4 in WebAssembly, MIT licence), loaded from the jsDelivr CDN, so the page needs internet the first time.

## Example apps in `apps/`

| App | What it shows |
|---|---|
| `hello_caps` | The smallest example: board capabilities and live radio stats |
| `calendar` | Canvas drawing, lists, notes kept with `wada.fs`, the widget |
| `period` | A month page built on Calendar, with a widget countdown and a settings menu |
| `mhmap` | `wada.map` with a grid overlay, tap-to-look, and zoom and pan modes for the M9 |
| `meshturf` | Channel messaging on a private channel, signed messages, anti-cheat, sending zones and answering asks |
| `meshpet` | Reading received packets, an animated canvas, careful store writes |
| `sharecal` | Calendar plus single events sent over a private channel, landing in an Inbox to add or reject |
| `meshlog` | A ham radio log book: contacts confirmed both ways over a channel, one canvas for the whole app, a coloured grid map |

All the apps except `hello_caps` are submitted to the WADAMESH Store. The `.json` beside each `.lua` is its Store manifest.

## Provided as is

There's no ongoing maintenance planned for this emulator or the example apps. You're welcome to fork it, fix it, extend it, break it or translate it. Pull requests are welcome, but they may not get a quick answer.

## Licence

GPL-3.0-or-later, the same as WADAMESH. See [LICENSE](LICENSE).
