// SPDX-License-Identifier: GPL-3.0-or-later
// The calls this emulator mocks, for the help tab and the editor's suggestions. The real documentation is wadamesh.com/sdk.html
export const SDK = [
  { title: 'Your app (the file returns a table with these)', items: [
    ['function app.on_open(w, h)', 'Once, when the app opens. w and h are the size of the app area.'],
    ['function app.on_tick()', 'Again and again, once you call wada.timer.every(ms).'],
    ['function app.on_message(ev)', 'A message arrived: ev.kind ("channel" or "dm"), ev.channel, ev.sender, ev.text, ev.hops, ev.path.'],
    ['function app.on_packet(p)', 'Any packet was heard: p.rssi, p.snr, p.hops, p.path, p.last_hop, and p.pubkey on an advert.'],
    ['function app.on_input(ev)', 'Keys and touch: ev.type is "key" (ev.key), "swipe" (ev.dir), "down" or "up" (ev.x, ev.y).'],
    ['function app.on_tap(ev)', 'A finished tap: ev.type is "tap" or "long", with ev.x and ev.y. Needs beta_113 or newer.'],
    ['function app.on_close()', 'Once, when the app closes. A good time to save.'] ] },
  { title: 'Screen: wada.ui', items: [
    ['wada.ui.label(text, x, y, size, color, bold) -> label', 'Text. Then label:set(text), :color(c), :pos(x, y), :width(px, align), :on_press(fn).'],
    ['wada.ui.button(text, x, y, w, h, fn) -> button', 'A button that calls fn when pressed.'],
    ['wada.ui.list(x, y, w, h) -> list', 'A scrolling list. Then list:add(text, fn), :set(i, text), :color(i, c), :clear(), :count(), :select(i).'],
    ['wada.ui.canvas(w, h) -> canvas', 'Draw on it: :fill(c), :rect(x, y, w, h, c, filled, radius), :line(x1, y1, x2, y2, c, width), :circle(x, y, r, c), :text(x, y, text, c, size), :pos(x, y). Whole numbers only. Make one and reuse it.'],
    ['wada.ui.panel(x, y, w, h, color, radius) -> panel', 'A filled box behind other things.'],
    ['wada.ui.chart(points) -> chart', 'A line chart. Then chart:push(v), :fill(table), :range(lo, hi), :pos(x, y).'],
    ['wada.ui.input(title, initial, fn, max_len)', 'Ask the user to type something. fn gets the text, or nil if they cancel.'],
    ['wada.ui.clear()', 'Remove everything from the screen. The memory of canvases is only freed when the app closes.'],
    ['wada.ui.text_w(text, size) -> pixels', 'How wide some text is.'], ['wada.ui.text_h(size) -> pixels', 'How tall a line of text is.'],
    ['wada.ui.text_lines(text, width, size) -> n', 'How many lines text takes at a width.'],
    ['wada.ui.colors', 'Theme colours: text, sub, accent, good, bad, warn, bg, panel, border. Or use a number such as 0x3DD6C6.'] ] },
  { title: 'Mesh: wada.mesh', items: [
    ['wada.mesh.send(channel, text) -> ok, reason, wait_s', 'Post to a channel. Only on a user action. 3 in a row, then 1 a minute.'],
    ['wada.mesh.send_dm(name, text) -> ok, reason', 'Send a private message.'],
    ['wada.mesh.channels() -> names', 'The names of this device\'s channels.'],
    ['wada.mesh.contacts(offset, limit) -> list', 'Known nodes: name, pubkey, type, ago_s, lat, lon. Read about 10 at a time to save memory.'],
    ['wada.mesh.contact_count() -> n', 'How many contacts there are.'],
    ['wada.mesh.self() -> me', 'This node: name, lat, lon, lat_e6, lon_e6.'],
    ['wada.mesh.stats() -> s', 'Radio numbers: rssi, noise, rx_pkts, rx_err, tx_pkts, freq, sf, bw.'],
    ['wada.mesh.rx_log() -> packets', 'The last 16 packets heard, newest first.'] ] },
  { title: 'Device: wada.sys', items: [
    ['wada.sys.gps() -> fix', 'nil with no fix, or lat, lon, lat_e6, lon_e6, sats, alt_m.'], ['wada.sys.datetime() -> t', 'year, month, day, hour, min, sec, wday. nil if the clock isn\'t set.'],
    ['wada.sys.epoch() -> seconds', 'Seconds since 1970.'], ['wada.sys.millis() -> ms', 'Milliseconds since start, for timing.'],
    ['wada.sys.toast(text)', 'A short message at the bottom of the screen.'], ['wada.sys.battery() -> b', 'pct, mv and charging.'],
    ['wada.sys.board() -> b', 'w, h, touch, keyboard, trackball, gps.'], ['wada.sys.caps() -> c', 'What this device can do: touch, keyboard, map, tap, export and more.'],
    ['wada.sys.random(lo, hi) -> n', 'A random whole number.'], ['wada.sys.keep_awake(on)', 'Stop the screen going off.'], ['wada.sys.beep()', 'Beep.'] ] },
  { title: 'Timers: wada.timer', items: [
    ['wada.timer.every(ms)', 'Call app.on_tick every ms (33 at the least).'], ['wada.timer.every(ms, fn) -> t', 'Call fn every ms. t:stop() ends it. 8 timers at most.'],
    ['wada.timer.after(ms, fn) -> t', 'Call fn once, later.'], ['wada.timer.stop()', 'Stop on_tick.'] ] },
  { title: 'Saving: wada.store and wada.fs', items: [
    ['wada.store.get(key, default) -> value', 'Read a small saved value.'], ['wada.store.set(key, value)', 'Save a small text or number (2 KB in all). nil deletes it.'],
    ['wada.fs.write(name, text) -> ok, reason', 'Write a file in the app\'s own folder: 32 KB at most, one write a second.'], ['wada.fs.append(name, text) -> ok, reason', 'Add to the end of a file.'],
    ['wada.fs.read(name, offset, length) -> text, size', 'Read a file: 32 KB at a time at most.'], ['wada.fs.list() -> files', 'name and size of each file.'],
    ['wada.fs.remove(name)', 'Delete a file.'], ['wada.fs.export(name)', 'Copy a file to where the user can fetch it. Needs beta_113 or newer.'] ] },
  { title: 'Maps and distance: wada.map and wada.geo', items: [
    ['wada.map.view(x, y, w, h) -> view', 'One map per app. Then view:center(lat, lon, zoom), :zoom(z), :marker(lat, lon, color, size), :line(lat1, lon1, lat2, lon2, color, width), :clear(), :to_screen(lat, lon), :to_latlon(x, y), :close().'],
    ['wada.geo.distance(lat1, lon1, lat2, lon2) -> metres', 'How far apart two places are.'], ['wada.geo.bearing(lat1, lon1, lat2, lon2) -> degrees', 'The direction from one place to another.'],
    ['wada.geo.cardinal(degrees) -> text', 'N, NE, E and so on.'] ] },
  { title: 'Home screen widget: wada.widget', items: [
    ['wada.widget.set{ title = "", value = "", line = "", bar = 0.5 }', 'Show or update the widget, once a second at most. spark = { numbers } draws a small curve instead of the bar.'], ['wada.widget.clear()', 'Remove it.'] ] },
  { title: 'Test script: sim (only in the Test script tab)', sim: true, items: [
    ['sim.message{ channel = "Public", from = "Otter", text = "hello", path = "c5,12" }', 'A channel message arrives at the app.'], ['sim.dm{ from = "Otter", text = "hello" }', 'A private message arrives.'],
    ['sim.packet{ rssi = -100, snr = 2, path = "c5", advert = true }', 'A packet is heard. Leave anything out and it is made up.'],
    ['sim.on_send(function(ev) end)', 'Runs when the app sends something: ev.kind, ev.to, ev.text.'], ['sim.after(seconds, function() end)', 'Later, once. Follows the emulator\'s clock, so it speeds up with it.'], ['sim.every(seconds, function() end) -> id', 'Again and again, until sim.stop(id).'],
    ['sim.button("Label", function() end)', 'Adds a button above the test tools.'], ['sim.toggle("Label", true) -> function', 'Adds a tick box. Call what it returns to see if it is ticked.'],
    ['sim.gps() -> lat, lon', 'Where the device is. sim.gps(lat, lon) jumps it there.'], ['sim.go(lat, lon, metres_per_second, label)', 'The device travels there.'],
    ['sim.node{ name = "Hill", hash = "a1", type = 2, lat = 54.5, lon = -3 }', 'Add a node: 1 person, 2 repeater, 3 room, 4 sensor.'], ['sim.nodes() -> list', 'All nodes: name, hash, type, lat, lon.'], ['sim.channel("Family")', 'Add a channel if the device hasn\'t got it.'],
    ['sim.store(key) -> value', 'Look at something the app saved with wada.store.'], ['sim.locator(lat, lon) -> text', 'The 8-character Maidenhead locator of a place.'],
    ['sim.epoch() -> seconds', 'The emulator\'s clock.'], ['sim.date(days) -> d', 'year, month and day, that many days from today.'],
    ['sim.random(lo, hi) -> n', 'A random number.'], ['sim.pick(list) -> item', 'One of a list, at random.'], ['sim.hex(n) -> text', 'n random hex characters.'], ['sim.log(text)', 'Write to the console.'] ] },
];
