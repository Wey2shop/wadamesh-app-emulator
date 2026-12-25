// SPDX-License-Identifier: GPL-3.0-or-later
// Part of an unofficial WADAMESH app emulator; provided as is, with no ongoing maintenance.
// emu.js: the pretend device and the pretend mesh around it. Nothing here knows about any one app:
// app-specific traffic lives in test scripts (apps/sim/<id>.lua, or the Test script tab).
import { LuaFactory } from 'https://cdn.jsdelivr.net/npm/wasmoon@1.16.0/+esm';
import { DEVICES } from './devices.js';

const S = 2, W = 320, H = 240, BAR = 22, BODY_H = H - BAR;
const ROW = 29;                            // a wada.ui.list row on the device: 12 px text, 6 px padding, 2 px gap
// The firmware keeps every canvas's pixels until the app closes: ui.clear() removes the widget, not the
// memory. On the device it runs out; here it is counted and logged, a line for every further megabyte.
let cvHeld = 0, cvMade = 0;
const screen = document.getElementById('screen');
const ctx = screen.getContext('2d');
ctx.setTransform(S, 0, 0, S, 0, 0);
const $ = id => document.getElementById(id);
const FONT = 'system-ui, -apple-system, Segoe UI, sans-serif';
// the firmware has three app font sizes: up to 12 -> 12, up to 14 -> 14, under 20 -> 16 (luaHostFontForSize)
const fwSize = s => { s = s || 14; return s <= 12 ? 12 : s <= 14 ? 14 : s < 20 ? 16 : s; };
const font = (size, bold) => `${bold ? 600 : 400} ${fwSize(size)}px ${FONT}`;
const col = c => (c === undefined || c === null) ? '#fff' : '#' + ((c >>> 0) & 0xffffff).toString(16).padStart(6, '0');
export const hooks = { appError() {}, simError() {}, state() {} };   // set by ide.js

// ---------- console ----------
export function log(msg, cls) {
  const el = $('log'), d = document.createElement('div'), end = el.scrollHeight - el.scrollTop - el.clientHeight < 40;
  if (cls) d.className = cls;
  d.textContent = `${new Date(epoch() * 1000).toTimeString().slice(0, 8)}  ${msg}`;
  el.appendChild(d);
  while (el.childNodes.length > 400) el.removeChild(el.firstChild);
  if (end) el.scrollTop = el.scrollHeight;
}

// ---------- settings kept between visits ----------
const keep = (id, prop = 'value') => {
  const k = 'wada-emu:set:' + id, v = localStorage.getItem(k), el = $(id);
  if (v !== null) el[prop] = prop === 'checked' ? v === '1' : v;
  el.addEventListener('change', () => localStorage.setItem(k, prop === 'checked' ? (el.checked ? '1' : '0') : el.value));
};
for (const id of ['mode', 'perm', 'chans', 'rate', 'chatter', 'hopMax']) keep(id);
for (const id of ['limits', 'permCh', 'permDm']) keep(id, 'checked');

// ---------- emulated clock ----------
const SPEEDS = [1, 5, 30, 60, 300, 1800];
let simMs = 0, lastReal = performance.now(), speed = 1;
const baseEpoch = Math.floor(Date.now() / 1000);
let epochSkip = 0;
let travel = null;                     // a GPS journey in progress: { lat, lon, mps, label }
const epoch = () => baseEpoch + Math.floor(simMs / 1000) + epochSkip;

// ---------- the mesh ----------
const stats = { rssi: -112, noise: -118, rx_air_s: 0, tx_air_s: 0, rx_pkts: 0, rx_err: 0, tx_budget_ms: 0,
  rx_events: 0, rx_dropped: 0, tx_pkts: 0, freq: 869.618, bw: 62.5, sf: 8, duty_pct: 0 };
const HOME = { lat: 54.43, lon: -3.05 };   // the Lake District: an arbitrary, neutral spot
const near = (dlat, dlon) => ({ lat: HOME.lat + dlat, lon: HOME.lon + dlon });
const DEMO_NODES = () => [
  { name: 'Hilltop Rptr', hash: 'c5', type: 2, ...near(0.11, -0.16) }, { name: 'Harbour Rptr', hash: '12', type: 2, ...near(-0.12, -0.3) },
  { name: 'Town Hall', hash: '7e', type: 2, ...near(0.02, 0.12) }, { name: 'Ridge North', hash: 'a3', type: 2, ...near(0.19, 0.05) },
  { name: 'Beacon Hill', hash: '4f', type: 2, ...near(-0.07, 0.24) },
];
const NODE_KEY = 'wada-emu:nodes', TYPES = { 1: 'Person', 2: 'Repeater', 3: 'Room', 4: 'Sensor' };
let nodes;
try { nodes = JSON.parse(localStorage.getItem(NODE_KEY)); } catch {}
if (!Array.isArray(nodes)) nodes = DEMO_NODES();
const relays = () => nodes.filter(n => n.type === 2 || n.type === 3);
const cleanNode = n => ({ name: String(n.name || 'Node').replace(/[|\n]/g, ' ').slice(0, 31), hash: (String(n.hash).toLowerCase().replace(/[^0-9a-f]/g, '') + '00').slice(0, 2),
  type: TYPES[n.type | 0] ? n.type | 0 : 2, lat: Math.max(-85, Math.min(85, +n.lat || 0)), lon: Math.max(-180, Math.min(180, +n.lon || 0)) });
let maxOps = 0, lastOps = {};

// ---------- widgets ----------
let widgets = [], nextId = 1;
const byId = id => widgets.find(w => w.id === id);
function measure(t, size, bold) { ctx.font = font(size, bold); return ctx.measureText(t).width; }
function wrap(t, width, size) {
  ctx.font = font(size);
  const out = [];
  for (const para of String(t).split('\n')) {
    let line = '';
    for (const word of para.split(' ')) {
      const test = line ? line + ' ' + word : word;
      if (width && ctx.measureText(test).width > width && line) { out.push(line); line = word; } else line = test;
    }
    out.push(line);
  }
  return out;
}

function newWidget(kind, text, a, b, c, d, e, f) {
  const w = { id: nextId++, kind, text, x: a || 0, y: b || 0 };
  if (kind === 'label') Object.assign(w, { size: c || 14, color: d, bold: !!e });
  if (kind === 'button') Object.assign(w, { w: c, h: d });
  if (kind === 'panel') Object.assign(w, { w: c, h: d, fill: e, radius: f });
  if (kind === 'list') Object.assign(w, { w: c, h: d, rows: [], sel: 0, scroll: 0 });
  if (kind === 'chart') Object.assign(w, { x: 0, y: 0, w: W, h: 80, pts: [] });
  if (kind === 'canvas') {
    const cw = Math.min(c, 480), ch = Math.min(d, 480);
    const off = document.createElement('canvas');
    off.width = cw * S; off.height = ch * S;
    const octx = off.getContext('2d'); octx.setTransform(S, 0, 0, S, 0, 0);
    Object.assign(w, { w: cw, h: ch, off, octx });
    const was = cvHeld; cvHeld += cw * ch * 2; cvMade++;
    if (Math.floor(cvHeld / 1048576) > Math.floor(was / 1048576))
      log(`WARN canvas memory: ${(cvHeld / 1048576).toFixed(1)} MB held by ${cvMade} canvases until the app closes (reuse one; ui.clear() does not free them)`, 'warn');
    window.__canvas = { bytes: cvHeld, made: cvMade };
  }
  if (kind === 'map') Object.assign(w, { w: c, h: d, lat: 0, lon: 0, zoom: 10, markers: [], lines: [] });
  widgets.push(w);
  return w.id;
}

// ---------- slippy-map maths (Web Mercator, 256 px tiles) ----------
const lon2px = (lon, z) => (lon + 180) / 360 * 256 * 2 ** z;
const lat2px = (lat, z) => { const r = lat * Math.PI / 180; return (1 - Math.log(Math.tan(r) + 1 / Math.cos(r)) / Math.PI) / 2 * 256 * 2 ** z; };
const px2lon = (x, z) => x / (256 * 2 ** z) * 360 - 180;
const px2lat = (y, z) => { const n = Math.PI - 2 * Math.PI * y / (256 * 2 ** z); return 180 / Math.PI * Math.atan(Math.sinh(n)); };
function mapProj(w, lat, lon) { return { x: lon2px(lon, w.zoom) - lon2px(w.lon, w.zoom) + w.w / 2, y: lat2px(lat, w.zoom) - lat2px(w.lat, w.zoom) + w.h / 2 }; }
const tileCache = new Map();
function tile(z, x, y) {
  const k = `${z}/${x}/${y}`;
  if (!tileCache.has(k)) { const img = new Image(); img.crossOrigin = 'anonymous'; img.src = `https://tile.openstreetmap.org/${k}.png`; tileCache.set(k, img); }   // CORS: screens can be saved as images
  return tileCache.get(k);
}
function visibleTiles(w) {
  const cx = lon2px(w.lon, w.zoom), cy = lat2px(w.lat, w.zoom), n = 2 ** w.zoom, out = [];
  for (let tx = Math.floor((cx - w.w / 2) / 256); tx <= Math.floor((cx + w.w / 2) / 256); tx++)
    for (let ty = Math.floor((cy - w.h / 2) / 256); ty <= Math.floor((cy + w.h / 2) / 256); ty++)
      if (ty >= 0 && ty < n) out.push({ tx, ty, img: tile(w.zoom, ((tx % n) + n) % n, ty), sx: tx * 256 - cx + w.w / 2, sy: ty * 256 - cy + w.h / 2 });
  return out;
}

function widgetOp(id, op, a, b, c, d, e, f) {
  const w = byId(id); if (!w) return null;
  if (w.kind === 'map') switch (op) {
    case 'center': if (a !== undefined) { w.lat = a; w.lon = b; } if (c !== undefined) w.zoom = Math.max(1, Math.min(19, c | 0)); return null;
    case 'getzoom': return w.zoom;
    case 'marker': { const p = mapProj(w, a, b); if (p.x < 0 || p.y < 0 || p.x > w.w || p.y > w.h) return 0;
      w.markers.push({ lat: a, lon: b, color: c, size: d || 4 }); return 1; }
    case 'mline': w.lines.push({ a, b, c, d, color: e, width: f || 1 }); return null;
    case 'mclear': w.markers = []; w.lines = []; return null;
    case 'proj': { const p = mapProj(w, a, b); return `${p.x.toFixed(1)},${p.y.toFixed(1)}`; }
    case 'unproj': { const x = lon2px(w.lon, w.zoom) + a - w.w / 2, y = lat2px(w.lat, w.zoom) + b - w.h / 2;
      return `${px2lat(y, w.zoom).toFixed(6)},${px2lon(x, w.zoom).toFixed(6)}`; }
    case 'tiles': return visibleTiles(w).filter(t => t.img.complete && t.img.naturalWidth).length;
    case 'remove': widgets = widgets.filter(x => x !== w); return null;
  }
  switch (op) {
    case 'set': if (w.kind === 'list') { if (w.rows[a - 1]) w.rows[a - 1].text = b; } else w.text = a; break;
    case 'color': if (w.kind === 'list') { if (w.rows[a - 1]) w.rows[a - 1].color = b; } else if (w.kind === 'panel') w.fill = a; else w.color = a; break;
    case 'pos': w.x = a; w.y = b; break;
    case 'bg': w.bg = a; w.border = b; break;
    case 'width': w.width = a; w.align = b; break;
    case 'size': w.w = a; if (b !== undefined && b !== null) w.h = b; break;
    case 'press': w.pressable = true; break;
    case 'remove': widgets = widgets.filter(x => x !== w); break;
    case 'add': w.rows.push({ text: a }); return w.rows.length;
    case 'select': w.sel = a; break;
    case 'selected': return w.sel;
    case 'count': return w.rows.length;
    case 'clear': w.rows = []; w.sel = 0; w.scroll = 0; break;
    case 'push': w.pts.push(a); if (w.pts.length > 120) w.pts.shift(); break;
    case 'clearpts': w.pts = []; break;
    case 'range': w.min = a; w.max = b; break;
  }
  return null;
}

function rrect(g, x, y, w, h, r) { g.beginPath(); g.roundRect ? g.roundRect(x, y, w, h, r || 0) : g.rect(x, y, w, h); }

function canvasOp(id, op, a, b, c, d, e, f, g) {
  const args = [a, b, c, d, e, f, g];
  const textArg = op === 'text' ? 2 : -1;
  for (let i = 0; i < args.length; i++)
    if (i !== textArg && typeof args[i] === 'number' && !Number.isInteger(args[i]))
      return `canvas:${op} argument #${i + 1} is ${args[i]}: pass whole pixels (math.floor)`;
  const w = byId(id); if (!w) return;
  const o = w.octx;
  switch (op) {
    case 'fill': o.fillStyle = col(a); o.fillRect(0, 0, w.w, w.h); break;
    case 'rect':
      if (f === false) { o.strokeStyle = col(e); o.lineWidth = 1; rrect(o, a + .5, b + .5, c - 1, d - 1, g); o.stroke(); }
      else { o.fillStyle = col(e); rrect(o, a, b, c, d, g); o.fill(); }
      break;
    case 'line': o.strokeStyle = col(e); o.lineWidth = f || 1; o.lineCap = 'round'; o.beginPath(); o.moveTo(a, b); o.lineTo(c, d); o.stroke(); break;
    case 'circle': o.fillStyle = col(d); o.beginPath(); o.arc(a, b, Math.max(0, c), 0, Math.PI * 2); o.fill(); break;
    case 'text': o.fillStyle = col(d); o.font = font(e); o.textBaseline = 'top'; o.fillText(String(c), a, b); break;
    case 'pos': w.x = a; w.y = b; break;
  }
}

// ---------- composite ----------
let toasts = [], appOpen = false, crashed = false;
function drawScreen() {
  ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
  // status bar
  ctx.fillStyle = '#0c0e12'; ctx.fillRect(0, 0, W, BAR);
  ctx.fillStyle = '#8a919c'; ctx.font = font(12); ctx.textBaseline = 'middle';
  const d = new Date(epoch() * 1000);
  const hh = $('night').checked ? '02' : String(d.getHours()).padStart(2, '0');
  ctx.fillText(`${hh}:${String(d.getMinutes()).padStart(2, '0')}`, 8, BAR / 2);
  ctx.fillText(currentApp || '', 60, BAR / 2);
  ctx.fillText(`${$('batt').value}%`, W - 38, BAR / 2);

  ctx.save(); ctx.translate(0, BAR);
  ctx.beginPath(); ctx.rect(0, 0, W, BODY_H); ctx.clip();
  if (!appOpen) {
    ctx.fillStyle = '#8a919c'; ctx.font = font(14); ctx.textBaseline = 'middle'; ctx.textAlign = 'center';
    ctx.fillText(crashed ? 'App closed after an error (see the console)' : 'App closed. Press Run.', W / 2, BODY_H / 2);
    ctx.textAlign = 'left';
  }
  for (const w of widgets) drawWidget(w);
  if (window.noTouch && appOpen && !L('__has_input')()) {      // M9 mode: the firmware's focus cursor
    const t = focusTargets(), f = t[focusI % (t.length || 1)];
    if (f) { ctx.strokeStyle = '#42F5A7'; ctx.lineWidth = 2; rrect(ctx, f.x + 1, f.y + 1, f.ww - 2, f.hh - 2, 6); ctx.stroke(); }
  }
  ctx.restore();

  // toasts
  toasts = toasts.filter(t => performance.now() < t.until);
  toasts.slice(-2).forEach((t, i) => {
    ctx.font = font(12); const tw = Math.min(W - 20, ctx.measureText(t.msg).width + 20);
    const y = H - 30 - i * 26;
    ctx.fillStyle = '#2a2f38ee'; rrect(ctx, (W - tw) / 2, y, tw, 22, 11); ctx.fill();
    ctx.fillStyle = '#fff'; ctx.textBaseline = 'middle'; ctx.textAlign = 'center';
    ctx.fillText(t.msg, W / 2, y + 11, W - 30); ctx.textAlign = 'left';
  });
}

function drawWidget(w) {
  ctx.textBaseline = 'top';
  switch (w.kind) {
    case 'map': {
      ctx.save(); ctx.beginPath(); ctx.rect(w.x, w.y, w.w, w.h); ctx.clip();
      ctx.fillStyle = '#1a1d24'; ctx.fillRect(w.x, w.y, w.w, w.h);
      ctx.filter = 'invert(1) hue-rotate(180deg) brightness(0.85) contrast(0.9)';   // night mode, as the device follows it
      for (const t of visibleTiles(w)) if (t.img.complete && t.img.naturalWidth) ctx.drawImage(t.img, w.x + t.sx, w.y + t.sy, 256, 256);
      ctx.filter = 'none';
      for (const l of w.lines) {
        const p = mapProj(w, l.a, l.b), q = mapProj(w, l.c, l.d);
        ctx.strokeStyle = col(l.color); ctx.lineWidth = l.width; ctx.beginPath();
        ctx.moveTo(w.x + p.x, w.y + p.y); ctx.lineTo(w.x + q.x, w.y + q.y); ctx.stroke();
      }
      for (const m of w.markers) {
        const p = mapProj(w, m.lat, m.lon);
        // size = diameter in px, plain filled dot (the Meshling is built from these)
        ctx.fillStyle = col(m.color); ctx.beginPath(); ctx.arc(w.x + p.x, w.y + p.y, Math.max(0.75, m.size / 2), 0, Math.PI * 2); ctx.fill();
      }
      ctx.font = font(9); ctx.fillStyle = '#ffffffaa'; ctx.textBaseline = 'bottom';
      ctx.fillText('© OpenStreetMap contributors', w.x + w.w - 128, w.y + w.h - 2);
      ctx.restore(); break;
    }
    case 'canvas': ctx.drawImage(w.off, w.x, w.y, w.w, w.h); break;
    case 'panel': ctx.fillStyle = col(w.fill); rrect(ctx, w.x, w.y, w.w, w.h, w.radius); ctx.fill();
      ctx.strokeStyle = '#2a2f38'; ctx.stroke(); break;
    case 'label': {
      ctx.fillStyle = col(w.color ?? 0xf2f4f7); ctx.font = font(w.size, w.bold);
      const lines = w.width ? wrap(w.text, w.width, w.size) : [w.text];
      lines.forEach((ln, i) => {
        let x = w.x;
        if (w.width && w.align === 'center') x += (w.width - ctx.measureText(ln).width) / 2;
        if (w.width && w.align === 'right') x += w.width - ctx.measureText(ln).width;
        ctx.fillText(ln, x, w.y + i * (w.size + 4));
      });
      break;
    }
    case 'button':
      ctx.fillStyle = col(w.bg ?? 0x222833); rrect(ctx, w.x, w.y, w.w, w.h, 6); ctx.fill();
      ctx.strokeStyle = col(w.border ?? 0x3a414d); ctx.stroke();
      ctx.fillStyle = col(w.color ?? 0xf2f4f7); ctx.font = font(14); ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillText(w.text, w.x + w.w / 2, w.y + w.h / 2); ctx.textAlign = 'left'; break;
    case 'list': {
      ctx.save(); ctx.beginPath(); ctx.rect(w.x, w.y, w.w, w.h); ctx.clip();
      w.rows.forEach((r, i) => {
        const y = w.y + i * ROW - w.scroll;
        if (i + 1 === w.sel) { ctx.fillStyle = '#1f3b39'; ctx.fillRect(w.x, y, w.w, ROW); }
        ctx.fillStyle = col(r.color ?? 0xf2f4f7); ctx.font = font(14); ctx.textBaseline = 'middle';
        ctx.fillText(r.text, w.x + 8, y + 14, w.w - 16);
        ctx.fillStyle = '#1c2028'; ctx.fillRect(w.x, y + ROW - 1, w.w, 1);
      });
      ctx.restore(); break;
    }
    case 'chart': {
      if (w.pts.length < 2) break;
      const lo = w.min ?? Math.min(...w.pts), hi = w.max ?? Math.max(...w.pts), span = (hi - lo) || 1;
      ctx.strokeStyle = '#3dd6c6'; ctx.lineWidth = 2; ctx.beginPath();
      w.pts.forEach((v, i) => { const x = w.x + i * w.w / (w.pts.length - 1), y = w.y + w.h - (v - lo) / span * w.h; i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); });
      ctx.stroke(); break;
    }
  }
}
// ---------- Lua engine ----------
const factory = new LuaFactory('https://cdn.jsdelivr.net/npm/wasmoon@1.16.0/dist/glue.wasm');
const lua = await factory.createEngine();
// wasmoon chokes on a null return; hand Lua undefined (nil) instead
const G = { set: (k, fn) => lua.global.set(k, (...a) => { const r = fn(...a); return r === null ? undefined : r; }), get: k => lua.global.get(k) };
let currentApp = null;
const storeKey = (app, k) => `wada:${app}:${k}`;
const e6 = v => Math.round(v * 1e6);
const keepData = (k, v) => { try { localStorage.setItem(k, v); } catch { log('WARN this browser\'s storage is full: not saved', 'warn'); } };

G.set('JS_new', (kind, text, a, b, c, d, e, f) => newWidget(kind, text, a, b, c, d, e, f));
G.set('JS_w', (id, op, ...r) => widgetOp(id, op, ...r));
G.set('JS_cv', (id, op, a, b, c, d, e, f, g) => canvasOp(id, op, a, b, c, d, e, f, g));
G.set('JS_clear', () => { widgets = []; focusI = 0; });
G.set('JS_notouch', () => window.noTouch);
G.set('JS_oldfw', () => $('mode').value === 'tdeck112' || $('mode').value === 'm9112');
G.set('JS_textw', (t, size) => Math.round(measure(t, size)));
G.set('JS_textlines', (t, width, size) => wrap(t, width, size).length);
G.set('JS_toast', m => { toasts.push({ msg: m, until: performance.now() + 2200 }); log('toast: ' + m); });
G.set('JS_log', m => log(m, String(m).startsWith('WARN') ? 'warn' : ''));
G.set('JS_error', (where, msg) => {
  log(`ERROR in ${where}: ${msg}`, 'err'); crashed = true;
  toasts.push({ msg: 'App error: closed', until: performance.now() + 3000 }); closeApp(true); hooks.appError(String(msg));
});
G.set('JS_ops', (name, n) => { lastOps[name] = n; if (n > maxOps && name !== 'load' && name !== 'on_open') maxOps = n; });
G.set('JS_millis', () => Math.floor(simMs));
G.set('JS_epoch', () => epoch());
G.set('JS_dt', () => { const d = new Date(epoch() * 1000); const h = $('night').checked ? 2 : d.getHours();
  return `${d.getFullYear()} ${d.getMonth() + 1} ${d.getDate()} ${h} ${d.getMinutes()} ${d.getSeconds()} ${d.getDay()}`; });
G.set('JS_sget', (app, k) => localStorage.getItem(storeKey(app, k)));
G.set('JS_sset', (app, k, v) => keepData(storeKey(app, k), v));
G.set('JS_sdel', (app, k) => localStorage.removeItem(storeKey(app, k)));
G.set('JS_fget', (app, n) => localStorage.getItem(storeKey(app, 'file:' + n)));
G.set('JS_fset', (app, n, v) => v == null ? localStorage.removeItem(storeKey(app, 'file:' + n)) : keepData(storeKey(app, 'file:' + n), v));
G.set('JS_flist', app => Object.keys(localStorage).filter(k => k.startsWith(storeKey(app, 'file:')))
  .map(k => `${k.slice(storeKey(app, 'file:').length)}/${localStorage.getItem(k).length}`).join('\n'));
G.set('JS_stat', k => stats[k]);
G.set('JS_batt', () => +$('batt').value);
G.set('JS_charging', () => $('charging').checked);
G.set('JS_contact_count', () => nodes.length);
G.set('JS_contact', i => { const r = nodes[i]; return `${r.name}|${r.hash}c0ffee|${r.type}|60|${e6(r.lat)}|${e6(r.lon)}`; });
G.set('JS_self', () => `${e6(HOME.lat)},${e6(HOME.lon)}`);
G.set('JS_tx', (kind, target, text) => { stats.tx_pkts++; log(`TX ${kind} → ${target}${text ? ': ' + text : ''}`, 'tx'); });
G.set('JS_limits', () => $('limits').checked);

// permission to send: asked once per app and remembered, as on a device
const granted = {};
G.set('JS_confirm', (app, what) => {
  const mode = $('perm').value, k = app + '|' + what;
  if (mode !== 'ask') { if (mode === 'deny') log(`permission "${what}": denied`, 'warn'); return mode === 'allow'; }
  if (granted[k] === undefined) { granted[k] = confirm(`Permission request\n\n${app} wants to: ${what}\n\nAllow?`); log(`permission "${what}": ${granted[k] ? 'allowed' : 'denied'}`); }
  return granted[k];
});
$('perm').addEventListener('change', () => { for (const k in granted) delete granted[k]; });
G.set('JS_readperm', kind => kind === 'channel' ? $('permCh').checked : $('permDm').checked);

// wada.ui.input: a prompt over the screen
let asking = false;
G.set('JS_input', (title, initial, max) => {
  asking = true; $('askTitle').textContent = title; $('askText').maxLength = max; $('askText').value = initial.slice(0, max);
  $('ask').hidden = false; $('askText').focus();
});
function answer(text) {
  if (!asking) return;
  asking = false; $('ask').hidden = true; screen.focus();
  if (appOpen) L('__input_done')(text);
}
$('ask').onsubmit = e => { e.preventDefault(); answer($('askText').value); };
$('askNo').onclick = () => answer(null);
$('ask').addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); answer(null); } });

G.set('JS_widget', (title, value, line, bar, spark) => {
  const box = $('widget'); box.textContent = '';
  const add = (cls, t) => { const d = document.createElement('div'); d.className = cls; d.textContent = t; box.appendChild(d); return d; };
  if (!title && !value) { add('t', 'cleared'); return; }
  add('t', title || currentApp); add('v', value); add('l', line);
  const pts = (spark || '').split(',').filter(Boolean).map(Number);
  if (bar >= 0) { const i = document.createElement('div'); i.style.width = Math.round(Math.min(1, bar) * 100) + '%'; add('bar', '').appendChild(i); }
  else if (pts.length >= 2) {          // "a curve fitted to their own range"
    const lo = Math.min(...pts), span = (Math.max(...pts) - lo) || 1;
    const xy = pts.map((v, i) => `${(i / (pts.length - 1) * 300).toFixed(1)},${(26 - (v - lo) / span * 22).toFixed(1)}`).join(' ');
    add('', '').innerHTML = `<svg viewBox="0 0 300 30" width="100%" height="30" preserveAspectRatio="none"><polyline points="${xy}" fill="none" stroke="#3dd6c6" stroke-width="2" vector-effect="non-scaling-stroke"/></svg>`;
  }
});

// ---------- what test scripts can do (sim.*) ----------
G.set('JS_simclear', () => { $('simBtns').textContent = ''; });
G.set('JS_simerror', msg => { log(`ERROR in the test script: ${msg}`, 'err'); hooks.simError(String(msg)); });
G.set('JS_simbutton', (kind, label, id, on) => {
  if (kind === 'button') {
    const b = document.createElement('button'); b.textContent = label; b.onclick = () => { L('__sim_press')(id); screen.focus(); };
    $('simBtns').appendChild(b); return;
  }
  const l = document.createElement('label'), c = document.createElement('input');
  c.type = 'checkbox'; c.checked = on; c.id = 'simT' + id; l.append(c, ' ' + label); $('simBtns').appendChild(l);
});
G.set('JS_simtoggle', id => !!$('simT' + id)?.checked);
G.set('JS_simmsg', (kind, chan, from, text, path) => deliver({ kind, chan, from, text, path }));
G.set('JS_simpkt', (kind, rssi, snr, path) => packet(kind, { rssi, snr, path: path === undefined ? undefined : hashes(path) }));
G.set('JS_date', days => { const d = new Date(epoch() * 1000); d.setDate(d.getDate() + days); return `${d.getFullYear()} ${d.getMonth() + 1} ${d.getDate()}`; });
G.set('JS_gpsset', (lat, lon) => jump(lat, lon));
G.set('JS_gpsget', () => `${gps.lat} ${gps.lon}`);
G.set('JS_go', (lat, lon, mps, label) => goTo(lat, lon, mps, label));
G.set('JS_locator', (lat, lon) => locator(lat, lon));
G.set('JS_addchannel', name => { if (!chanList().includes(name)) { $('chans').value = [...chanList(), name].join(', '); chanOptions(); } });
G.set('JS_node', (name, hash, type, lat, lon) => { addNode({ name, hash, type, lat: lat ?? gps.lat, lon: lon ?? gps.lon }); });

await lua.doString(await (await fetch('wada_shim.lua', { cache: 'no-store' })).text());
// same quirk going into Lua: pass undefined (nil), never null; and never let a throw kill the loop
const L = name => (...a) => {
  try { return G.get(name)(...a.map(v => v === null ? undefined : v)); }
  catch (e) { log(`host error in ${name}: ${e.message}`, 'err'); console.error(e); }
};

// ---------- app and script lifecycle ----------
window.noTouch = false;
export const isOpen = () => appOpen;
export const focusIndex = () => focusI;                             // the M9 cursor's place, for tests
export const check = (name, src) => L('__check')(name, src);        // the compile error, or undefined
export function runApp(id, src) {
  if (appOpen) closeApp(false, true);
  currentApp = id; widgets = []; crashed = false; maxOps = 0; lastOps = {}; focusI = 0;
  const ok = L('__load')(id, src);
  appOpen = !!ok; hooks.state();
  if (!ok) return false;
  L('__open')(W, BODY_H);
  if (appOpen) log(`running ${id}.lua`);
  return appOpen;
}
export function closeApp(fromError, quiet) {
  if (appOpen && !fromError) L('__close')();
  appOpen = false; widgets = []; cvHeld = cvMade = 0; asking = false; $('ask').hidden = true; hooks.state();
  if (!fromError && !quiet) log(`closed ${currentApp}`);
}
export const runSim = src => L('__sim_load')(src);
export const stopSim = () => L('__sim_stop')();
export function resetData(id) {
  Object.keys(localStorage).filter(k => k.startsWith(`wada:${id}:`)).forEach(k => localStorage.removeItem(k));
  for (const k in granted) if (k.startsWith(id + '|')) delete granted[k];
}

// ---------- traffic ----------
const hex = n => Array.from({ length: n }, () => '0123456789abcdef'[Math.random() * 16 | 0]).join('');
const pick = a => a[Math.random() * a.length | 0];
const shuffled = a => a.map(v => [Math.random(), v]).sort((x, y) => x[0] - y[0]).map(x => x[1]);
const hashes = p => String(p || '').toLowerCase().split(/[^0-9a-f]+/).filter(Boolean);
const route = n => shuffled(relays()).slice(0, n).map(r => r.hash);
function packet(kind, o = {}) {
  stats.rx_pkts++; stats.rx_events++;
  if (Math.random() < 0.03) stats.rx_err++;
  // a flood's path: distinct repeaters, first one first; the last is the one our radio heard
  const path = o.path ?? route(Math.random() < 0.15 ? 0 : 1 + (Math.random() * +$('hopMax').value | 0));
  const rssi = Math.round(o.rssi ?? -80 - Math.random() * 40), snr = o.snr ?? Math.round((Math.random() * 20 - 12) * 4) / 4;
  stats.rssi = rssi; stats.rx_air_s += 0.3;
  if (o.asleep || !appOpen) return;
  L('__packet')(rssi, snr, path.length, path.length ? path[path.length - 1] : null, kind === 'advert' ? (o.key || hex(8)) : null, path.length ? 1 : 2, path.join(','));
}
document.querySelectorAll('[data-pk]').forEach(b => b.onclick = () => {
  const k = b.dataset.pk;
  if (k === 'burst') for (let i = 0; i < 20; i++) packet(Math.random() < .2 ? 'advert' : 'pkt');
  else if (k === 'route') { const path = route(5); log('flood via ' + path.join(' > ') + ' > me'); packet('pkt', { path, rssi: -108, snr: -4 }); }
  else packet(k);
  screen.focus();
});
$('pkSend').onclick = () => {
  const num = id => $(id).value === '' ? undefined : +$(id).value;
  packet($('pkKind').value, { rssi: num('pkRssi'), snr: num('pkSnr'), path: hashes($('pkPath').value) }); screen.focus();
};

// everyday chat on the channels you have, for a channel that isn't silent
const PEOPLE = ['Otter', 'Kestrel', 'Heron', 'Fellrunner', 'Wren', 'Badger', 'Sam', 'Moss'];
const CHAT = ['Morning all', 'Anyone about?', 'Good signal from the hilltop today', 'Testing, testing', 'Got you loud and clear', 'New antenna is up', 'Back in an hour',
  'Is the harbour repeater down?', 'Heading out for a walk with the radio', 'What does everyone use for a battery?', '👋 hello from the ferry', 'Six hops, not bad!'];
function chatter() { deliver({ kind: 'channel', chan: pick(chanList()) || 'Public', from: pick(PEOPLE), text: pick(CHAT), path: route(1 + (Math.random() * +$('hopMax').value | 0)).join(',') }); }
$('chatNow').onclick = () => { chatter(); screen.focus(); };

// ---------- nodes: the contact list and the repeaters packets travel through ----------
function saveNodes() { keepData(NODE_KEY, JSON.stringify(nodes)); }
function addNode(n) { nodes.push(cleanNode(n)); saveNodes(); showNodes(); }
function showNodes() {
  const t = $('nodes'); t.textContent = ''; $('nodeN').textContent = nodes.length;
  nodes.slice(0, 60).forEach((n, i) => {
    const tr = document.createElement('tr');
    const cell = (key, attrs = {}) => {
      const inp = Object.assign(document.createElement('input'), attrs, { value: n[key], title: key });
      inp.setAttribute('aria-label', `${key} of ${n.name}`);
      inp.onchange = () => { nodes[i] = cleanNode({ ...nodes[i], [key]: inp.value }); saveNodes(); showNodes(); };
      const td = document.createElement('td'); td.className = 'c-' + key; td.appendChild(inp); tr.appendChild(td);
    };
    cell('name', { maxLength: 31 }); cell('hash', { maxLength: 2 });
    const td = document.createElement('td'), sel = document.createElement('select');
    sel.setAttribute('aria-label', `type of ${n.name}`);
    for (const k in TYPES) sel.add(new Option(TYPES[k], k, false, +k === n.type));
    sel.onchange = () => { nodes[i].type = +sel.value; saveNodes(); }; td.appendChild(sel); tr.appendChild(td);
    cell('lat', { inputMode: 'decimal' }); cell('lon', { inputMode: 'decimal' });
    const x = document.createElement('td'), b = document.createElement('button'); b.textContent = '✕'; b.title = `Remove ${n.name}`; b.setAttribute('aria-label', b.title);
    b.onclick = () => { nodes.splice(i, 1); saveNodes(); showNodes(); }; x.appendChild(b); tr.appendChild(x); t.appendChild(tr);
  });
  $('nodeMore').textContent = nodes.length > 60 ? `and ${nodes.length - 60} more` : '';
}
const round5 = v => Math.round(v * 1e5) / 1e5;
const randomNode = i => { const s = () => Math.random() - .5; return cleanNode({ name: `Node ${i}`, hash: hex(2), type: Math.random() < .6 ? 2 : 1, lat: round5(gps.lat + s() * .4), lon: round5(gps.lon + s() * .6) }); };
$('nodeAdd').onclick = () => { addNode({ name: `Node ${nodes.length + 1}`, hash: hex(2), type: 2, lat: round5(gps.lat), lon: round5(gps.lon) }); };
$('nodeRnd').onclick = () => { for (let i = 0; i < 25; i++) nodes.push(randomNode(nodes.length + 1)); saveNodes(); showNodes(); };
$('nodeReset').onclick = () => { nodes = DEMO_NODES(); saveNodes(); showNodes(); };

// ---------- messages ----------
const chanList = () => $('chans').value.split(',').map(s => s.trim()).filter(Boolean);
G.set('JS_channels', () => chanList().join(','));
const CM_MAX = 160;                       // MeshCore's channel line, "Sender: text", is cut at 160 characters
function deliver(m) {
  const where = m.kind === 'channel' ? `on ${m.chan}` : 'by DM';
  if (!appOpen) { log(`${m.from} ${where}: not delivered, the app is closed (a device drops it too)`, 'warn'); return; }
  log(`${m.from} ${where}${m.path ? ' via ' + m.path : ''}: ${m.text}`);
  const p = hashes(m.path);
  L('__message')(m.kind, m.kind === 'channel' ? m.chan : '', m.from, m.text, m.kind === 'dm' && !p.length ? -1 : p.length, p.join(','));
}
const cmRoom = () => CM_MAX - $('cmFrom').value.length - 2;
function cmLen() {
  const n = $('cmText').value.length, ch = $('cmKind').value === 'channel';
  $('cmLen').textContent = ch ? `${n}/${cmRoom()}` : `${n}`;
  $('cmLen').classList.toggle('over', ch && n > cmRoom());
  $('cmChan').disabled = !ch;
}
function chanOptions() { $('cmChans').textContent = ''; for (const c of chanList()) $('cmChans').appendChild(new Option(c, c)); }
const cmHistKey = 'wada-emu:cm-history';
function cmHistory(add) {
  let h = []; try { h = JSON.parse(localStorage.getItem(cmHistKey)) || []; } catch {}
  if (add) { h = [add, ...h.filter(x => x !== add)].slice(0, 12); keepData(cmHistKey, JSON.stringify(h)); }
  $('cmHist').textContent = ''; for (const t of h) $('cmHist').appendChild(new Option(t, t));
}
function cmMake() {
  let text = $('cmText').value; const kind = $('cmKind').value;
  if (kind === 'channel' && $('cmCap').checked && text.length > cmRoom()) { log(`cut to ${cmRoom()} characters, as the radio would (${text.length} typed)`, 'warn'); text = text.slice(0, cmRoom()); }
  return { kind, chan: $('cmChan').value.trim() || 'Public', from: $('cmFrom').value.trim() || 'Friend', path: $('cmPath').value, text };
}
let cmLast = null, cmNext = 0;
$('cmSend').onclick = () => {
  if (!$('cmText').value) { $('cmText').focus(); return; }
  cmHistory($('cmText').value); cmLast = cmMake(); deliver(cmLast);
};
$('cmAgain').onclick = () => cmLast ? deliver(cmLast) : log('no custom message sent yet', 'warn');
$('cmText').addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); $('cmSend').click(); } });
for (const id of ['cmText', 'cmFrom', 'cmKind']) $(id).addEventListener('input', cmLen);
$('chans').addEventListener('change', chanOptions);
$('cmRep').onchange = () => { cmNext = simMs; };
cmHistory(); cmLen(); chanOptions();

// ---------- GPS ----------
const gps = { lat: HOME.lat, lon: HOME.lon };
const metres = (a, b) => Math.hypot((b.lat - a.lat) * 111320, (b.lon - a.lon) * 111320 * Math.cos(a.lat * Math.PI / 180));
function locator(lat, lon) {              // Maidenhead, 8 characters
  const X = Math.floor((lon + 180) * 120), Y = Math.floor((lat + 90) * 240);
  const A = c => String.fromCharCode(65 + c), a = c => String.fromCharCode(97 + c);
  return A(Math.floor(X / 2400)) + A(Math.floor(Y / 2400)) + Math.floor((X % 2400) / 240) + Math.floor((Y % 2400) / 240)
       + a(Math.floor((X % 240) / 10)) + a(Math.floor((Y % 240) / 10)) + (X % 10) + (Y % 10);
}
function showGps() {
  $('gpsV').textContent = $('gpsOn').checked ? `${gps.lat.toFixed(5)}, ${gps.lon.toFixed(5)}  ${locator(gps.lat, gps.lon)}${travel ? '  → ' + travel.label : ''}` : 'no fix';
}
G.set('JS_gps', () => {
  if (!$('gpsOn').checked) return '';
  const j = +$('gpsErr').value / 111320, s = () => (Math.random() - .5) * 2 * j;
  return `${e6(gps.lat + s())},${e6(gps.lon + s())},${$('gpsSats').value | 0}`;
});
function stepTravel(sec) {                // a journey in simulated time, so the app sees believable speeds between fixes
  const d = metres(gps, travel), step = travel.mps * sec;
  if (d <= step) { gps.lat = travel.lat; gps.lon = travel.lon; log(`arrived: ${travel.label}`); travel = null; }
  else { const f = step / d; gps.lat += (travel.lat - gps.lat) * f; gps.lon += (travel.lon - gps.lon) * f; }
  showGps();
}
function goTo(lat, lon, mps, label) { travel = { lat, lon, mps, label }; log(`travelling: ${label} (${Math.round(metres(gps, travel))} m)`); showGps(); }
function jump(lat, lon) { travel = null; gps.lat = lat; gps.lon = lon; showGps(); }
const mps = () => Math.max(.1, +$('gpsMps').value || 1.5);
document.querySelectorAll('[data-walk]').forEach(b => b.onclick = () => {
  const br = +b.dataset.walk * Math.PI / 180, d = Math.max(1, +$('gpsStep').value || 100);
  goTo(gps.lat + d * Math.cos(br) / 111320, gps.lon + d * Math.sin(br) / (111320 * Math.cos(gps.lat * Math.PI / 180)), mps(), `${d} m ${b.textContent}`);
  screen.focus();
});
function typedPlace() {
  const m = $('gpsTo').value.match(/(-?\d+(?:\.\d+)?)\s*[, ]\s*(-?\d+(?:\.\d+)?)/);
  if (!m || Math.abs(+m[1]) > 85 || Math.abs(+m[2]) > 180) { log('type a place as latitude, longitude: for example 54.60, -3.14', 'warn'); $('gpsTo').focus(); return null; }
  return { lat: +m[1], lon: +m[2] };
}
$('gpsGo').onclick = () => { const p = typedPlace(); if (p) goTo(p.lat, p.lon, mps(), 'to the place you typed'); };
$('gpsJump').onclick = () => { const p = typedPlace(); if (p) { jump(p.lat, p.lon); log('GPS jumped'); } };
$('gpsHome').onclick = () => { jump(HOME.lat, HOME.lon); };
$('gpsStop').onclick = () => { travel = null; showGps(); };
$('gpsOn').onchange = showGps;
showGps(); showNodes();

// ---------- time ----------
document.querySelectorAll('[data-skip]').forEach(b => b.onclick = () => {      // the screen is off: time and packets pass, no callbacks run
  const sec = +b.dataset.skip, n = Math.min(20000, Math.round(+$('rate').value * sec / 60));
  simMs += sec * 1000;
  for (let i = 0; i < n; i++) packet('pkt', { asleep: true });
  log(`slept ${sec >= 3600 ? sec / 3600 + ' h' : sec / 60 + ' min'}: ${n} packets heard, no callbacks`);
});
$('clock3').onclick = () => { epochSkip += 3 * 3600; };
$('clockSet').onchange = () => { const t = Date.parse($('clockSet').value); if (!isNaN(t)) { epochSkip += Math.floor(t / 1000) - epoch(); log('clock set'); } };

// ---------- input ----------
// M9 mode: what the d-pad can focus when the app has no on_input (buttons, pressable labels, list rows)
let focusI = 0;
function focusTargets() {
  const t = [];
  for (const w of widgets) {
    if (w.kind === 'button' || (w.kind === 'label' && w.pressable))
      t.push({ w, x: w.x, y: w.y, ww: w.w || measure(w.text, w.size), hh: w.h || w.size + 4 });
    else if (w.kind === 'list' && !w.rows.length) t.push({ w, row: 0, x: w.x, y: w.y, ww: w.w, hh: ROW });   // the device's cursor stops on an empty list too
    else if (w.kind === 'list') w.rows.forEach((r, i) => t.push({ w, row: i + 1, x: w.x, y: w.y + i * ROW - w.scroll, ww: w.w, hh: ROW }));
  }
  return t.sort((a, b) => (a.y - b.y) || (a.x - b.x));
}
function m9Key(e) {
  const arrows = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right' };
  if (L('__has_input')()) {                                   // the app takes the keys itself
    // as the M9 firmware does: arrows steer (a swipe), OK is a tap in the middle (down, up) and then key "enter"
    if (arrows[e.key]) L('__input')('swipe', arrows[e.key]);
    else if (e.key === 'Enter') { L('__input')('down', W / 2 | 0, BODY_H / 2 | 0); L('__input')('up', W / 2 | 0, BODY_H / 2 | 0); L('__input')('key', 'enter'); }
    else if (e.key.length === 1) L('__input')('key', e.key);
    return;
  }
  const t = focusTargets(); if (!t.length) return;
  focusI = focusI % t.length;
  if (arrows[e.key]) {
    focusI = (focusI + (e.key === 'ArrowUp' || e.key === 'ArrowLeft' ? -1 : 1) + t.length) % t.length;
    const f = t[focusI];
    if (f.row) { const l = f.w, top = (f.row - 1) * ROW;                    // keep the row in view
      if (top < l.scroll) l.scroll = top; else if (top + ROW > l.scroll + l.h) l.scroll = top + ROW - l.h; }
  } else if (e.key === 'Enter') {
    const f = t[focusI];
    if (f.row) L('__list')(f.w.id, f.row); else L('__press')(f.w.id);
  }
}
// ---------- the device's own keys, on its picture ----------
const ARROW = { up: 'ArrowUp', down: 'ArrowDown', left: 'ArrowLeft', right: 'ArrowRight' };
const note = msg => toasts.push({ msg, until: performance.now() + 2600 });
// shift, sym and alt: a tap arms the next key, a double tap locks, another tap lets go
const mods = { shift: 0, sym: 0, alt: 0 }; let modAt = 0, modLast = '';
function showMods() { for (const b of $('keypad').children) if (b.dataset.act in mods) { b.classList.toggle('once', mods[b.dataset.act] === 1); b.classList.toggle('locked', mods[b.dataset.act] === 2); } }
function tapMod(m) {
  const now = performance.now(), dbl = modLast === m && now - modAt < 450;
  mods[m] = mods[m] === 0 ? 1 : mods[m] === 1 && dbl ? 2 : 0; modAt = now; modLast = m; showMods();
}
function typed(k) {                                            // the character a key gives with the modifiers as they are
  const symbols = mods.sym || mods.alt, c = symbols ? k.sym || (k.ch === ' ' ? ' ' : '') : mods.shift ? k.ch?.toUpperCase() : k.ch;
  for (const m in mods) if (mods[m] === 1) mods[m] = 0;
  showMods(); return c;
}
function editField(key) {                                      // the typing window is open: keys go to its text
  const t = $('askText'), a = t.selectionStart, b = t.selectionEnd;
  if (key === 'Enter') answer(t.value);
  else if (key === 'Backspace') { if (a !== b) t.setRangeText('', a, b, 'end'); else if (a) t.setRangeText('', a - 1, a, 'end'); }
  else if (key === 'ArrowLeft' || key === 'ArrowRight') { const n = Math.max(0, Math.min(t.value.length, a + (key === 'ArrowLeft' ? -1 : 1))); t.setSelectionRange(n, n); }
  else if (key.length === 1 && t.value.length - (b - a) < t.maxLength) t.setRangeText(key, a, b, 'end');
}
function press(key) {                                          // one key press reaching the firmware
  if (asking) return editField(key);
  if (!appOpen) { if (key === ' ' && !window.noTouch) note('Space locks the screen when no app is open'); return; }
  sendKey(key);
}
// M9 keys the firmware keeps for itself: what each does while an app is open (THINKNODE_M9_SHORTCUTS.md)
const M9_OWN = { back: ['Back', ''], home: ['Home', ''], msg: ['Chats', ' and opens Chats'], mentions: ['Mentions', ' and opens Mentions'],
  advert: ['Advert', ' and opens Send Advert'], map: ['Map', ' and opens the Map'] };
function deviceKey(k) {
  const a = k.act;
  if (!a) { const c = typed(k); if (c) press(c); }
  else if (a in mods) tapMod(a);
  else if (a === 'ball') { if (appOpen && !asking) { L('__input')('down', W / 2 | 0, BODY_H / 2 | 0); L('__input')('up', W / 2 | 0, BODY_H / 2 | 0); } }   // luaAppPress: a tap mid-screen
  else if (M9_OWN[a]) {
    if (asking && a === 'back') return answer(null);
    if (appOpen) { log(`M9 ${M9_OWN[a][0]} key: the firmware closes the app${M9_OWN[a][1]}`); closeApp(); }
  }
  else if (a === 'centre') press('Enter');                      // here it does the same as the ↵ key
  else if (a === 'ctrl') note('Opens the Control Center on the device');
  else if (a === 'none') note('The firmware gives this key no job');
  else press(ARROW[a] || a);
}
const nowDevice = () => DEVICES[window.noTouch ? 'm9' : 'tdeck'];
function drawDevice() {
  const d = nowDevice(), pad = $('keypad'), pc = (v, of) => (v / of * 100).toFixed(3) + '%';
  const place = (el, x, y, w, h) => Object.assign(el.style, { left: pc(x, d.w), top: pc(y, d.h), width: pc(w, d.w), height: pc(h, d.h) });
  if (pad.dataset.dev === d.name) return;
  pad.dataset.dev = d.name; pad.textContent = ''; $('art').src = d.art;
  for (const m in mods) mods[m] = 0;
  $('unit').style.aspectRatio = `${d.w} / ${d.h}`; pad.style.setProperty('--u', `${100 / d.w}cqw`);
  place($('glass'), ...d.screen);
  for (const k of d.keys) {
    const b = document.createElement('button'); b.type = 'button'; b.tabIndex = -1; place(b, k.x, k.y, k.w, k.h); b.k = k;
    b.dataset.act = k.act || ''; b.title = k.title || (k.sym ? `${k.ch.toUpperCase()}, or ${k.sym} with sym` : k.ch); b.setAttribute('aria-label', b.title);
    if (k.cls) b.classList.add(k.cls);
    if (k.arrow) { b.classList.add('arrow'); b.textContent = k.arrow; }
    else if (k.print) b.append(Object.assign(document.createElement('b'), { textContent: k.print }));
    else if (d.printSym && k.sym) b.append(Object.assign(document.createElement('i'), { textContent: k.sym }));
    wireKey(b, k); pad.append(b);
  }
}
function wireKey(b, k) {
  let rep = 0, from = null, rolled = false;
  const stop = () => { clearTimeout(rep); clearInterval(rep); rep = 0; };
  b.addEventListener('pointerdown', e => {
    if (e.button) return;
    e.preventDefault(); if (!asking) screen.focus({ preventScroll: true });
    if (k.act === 'ball') { from = { x: e.clientX, y: e.clientY }; rolled = false; b.setPointerCapture(e.pointerId); return; }
    if (k.act === 'advert') { from = {}; rep = setTimeout(() => { from = null; $('gpsOn').checked = !$('gpsOn').checked; $('gpsOn').dispatchEvent(new Event('change')); note($('gpsOn').checked ? 'GPS on' : 'GPS off'); }, 700); return; }
    deviceKey(k);
    if (k.repeat) rep = setTimeout(() => { rep = setInterval(() => deviceKey(k), 120); }, 400);
  });
  b.addEventListener('pointermove', e => {                       // rolling the ball: a step for every 16 pixels
    if (k.act !== 'ball' || !from) return;
    const dx = e.clientX - from.x, dy = e.clientY - from.y;
    if (Math.max(Math.abs(dx), Math.abs(dy)) < 16) return;
    from = { x: e.clientX, y: e.clientY }; rolled = true; roll(b, Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'right' : 'left') : (dy > 0 ? 'down' : 'up'));
  });
  b.addEventListener('pointerup', () => { stop(); if (from && !rolled) deviceKey(k); from = null; });
  for (const ev of ['pointerleave', 'pointercancel']) b.addEventListener(ev, () => { stop(); if (k.act !== 'ball' || ev === 'pointercancel') from = null; });
  if (k.act === 'ball') { let acc = 0; b.addEventListener('wheel', e => { e.preventDefault(); acc += e.deltaY; if (Math.abs(acc) >= 40) { roll(b, acc > 0 ? 'down' : 'up'); acc = 0; } }, { passive: false }); }
}
function roll(b, dir) {
  b.style.setProperty('--bx', dir === 'left' ? '20%' : dir === 'right' ? '80%' : '50%'); b.style.setProperty('--by', dir === 'up' ? '20%' : dir === 'down' ? '80%' : '50%');
  clearTimeout(b.rollT); b.rollT = setTimeout(() => { b.style.removeProperty('--bx'); b.style.removeProperty('--by'); }, 160);
  press(ARROW[dir]);
}
function flash(key) {                                          // a key on the computer's keyboard lights the same one on the picture
  const c = key.length === 1 ? key.toLowerCase() : '';
  const b = [...$('keypad').children].find(b => c ? b.k.ch === c || b.k.sym === c : key === 'Escape' ? b.k.act === 'back' : b.k.act === key || (b.k.act && ARROW[b.k.act] === key));
  if (!b) return;
  b.classList.add('lit'); clearTimeout(b.litT); b.litT = setTimeout(() => b.classList.remove('lit'), 140);
}
function pagePos(e) { const r = screen.getBoundingClientRect(); return { x: (e.clientX - r.left) * W / r.width, y: (e.clientY - r.top) * H / r.height - BAR }; }
let down = null;
screen.addEventListener('pointerdown', e => {
  screen.focus(); if (!appOpen) return;
  if (window.noTouch) { note('The M9 has no touchscreen: use its keys'); return; }
  const p = pagePos(e);
  down = { ...p, t: performance.now(), long: false };
  down.timer = setTimeout(() => { if (down) { down.long = true; L('__input')('long', p.x | 0, p.y | 0); } }, 500);
  L('__input')('down', p.x | 0, p.y | 0);
});
screen.addEventListener('pointerup', e => {
  if (!down || !appOpen || window.noTouch) return;
  clearTimeout(down.timer);
  const p = pagePos(e), dx = p.x - down.x, dy = p.y - down.y, moved = Math.hypot(dx, dy);
  if (moved > 30) L('__input')('swipe', Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'right' : 'left') : (dy > 0 ? 'down' : 'up'));
  L('__input')('up', p.x | 0, p.y | 0);
  if (moved < 6 && !down.long) {
    // buttons and list rows take the tap themselves
    const hit = [...widgets].reverse().find(w => (w.kind === 'button' || w.kind === 'list' || (w.kind === 'label' && w.pressable)) &&
      p.x >= w.x && p.x <= w.x + (w.w || measure(w.text, w.size)) && p.y >= w.y && p.y <= w.y + (w.h || w.size + 4));
    if (hit?.kind === 'list') { const row = Math.floor((p.y - hit.y + hit.scroll) / ROW) + 1; if (row <= hit.rows.length) { hit.sel = row; L('__list')(hit.id, row); } }
    else if (hit) L('__press')(hit.id);
    else L('__input')('tap', p.x | 0, p.y | 0);
  }
  down = null;
});
screen.addEventListener('wheel', e => { const p = pagePos(e); const l = widgets.find(w => w.kind === 'list' && p.y >= w.y && p.y <= w.y + w.h);
  if (l) { l.scroll = Math.max(0, Math.min(l.rows.length * ROW - l.h, l.scroll + e.deltaY / 2)); e.preventDefault(); } }, { passive: false });
function sendKey(key) {                                        // a key for the open app, by its name in the browser
  const arrows = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right' };
  if (window.noTouch && (arrows[key] || key === 'Enter' || key.length === 1)) m9Key({ key });
  else if (arrows[key]) L('__input')('swipe', arrows[key]);
  else if (key === 'Enter') L('__input')('key', 'enter');
  else if (key === 'Backspace') L('__input')('key', 'backspace');
  else if (key.length === 1) L('__input')('key', key);
  else return false;
  return true;
}
screen.addEventListener('keydown', e => {
  if (e.ctrlKey || e.metaKey || e.altKey) return;
  flash(e.key);
  if (e.key === 'Escape') { closeApp(); e.preventDefault(); return; }
  if (appOpen && sendKey(e.key)) e.preventDefault();
});
$('askText').addEventListener('keydown', e => flash(e.key));
// ---------- controls ----------
const speedV = () => { speed = SPEEDS[+$('speed').value]; $('speedV').textContent = speed + '×'; };
const nums = () => { $('rateV').textContent = $('rate').value + '/min'; $('chatV').textContent = $('chatter').value + '/min'; $('hopV').textContent = $('hopMax').value; $('battV').textContent = $('batt').value + '%'; };
for (const id of ['rate', 'chatter', 'hopMax', 'batt']) $(id).addEventListener('input', nums);
$('speed').oninput = speedV; nums(); speedV();
export function applyMode() {
  window.noTouch = $('mode').value.startsWith('m9'); focusI = 0;
  document.body.classList.toggle('m9', window.noTouch); drawDevice();
  document.querySelectorAll('.swap [data-dev]').forEach(b => b.setAttribute('aria-pressed', b.dataset.dev === (window.noTouch ? 'm9' : 'tdeck')));
  $('fw').value = $('mode').value.endsWith('112') ? '112' : '';
  $('keysHelp').textContent = window.noTouch ? 'Press the keys, or use your own keyboard: arrows = d-pad, Enter = OK (the ↵ key or the middle of the d-pad), Esc = Back.'
    : 'Tap the screen, press the keys, drag the trackball. Or use your own keyboard: arrows = trackball, Esc = close.';
}
function setMode(dev, fw) { $('mode').value = dev + fw; $('mode').dispatchEvent(new Event('change')); }
document.querySelectorAll('.swap [data-dev]').forEach(b => { b.onclick = () => setMode(b.dataset.dev, $('fw').value); });
$('fw').onchange = () => setMode(window.noTouch ? 'm9' : 'tdeck', $('fw').value);
for (const d of Object.values(DEVICES)) new Image().src = d.art;     // both ready, so swapping doesn't blink
applyMode();

function showSaved() {
  const pre = `wada:${currentApp}:`, rows = Object.keys(localStorage).filter(k => k.startsWith(pre)).sort();
  $('saved').textContent = rows.length ? rows.map(k => {
    const v = localStorage.getItem(k), n = k.slice(pre.length);
    return n.startsWith('file:') ? `📄 ${n.slice(5)} (${v.length} characters)\n${v.slice(0, 400)}${v.length > 400 ? '…' : ''}` : `${n} = ${v}`;
  }).join('\n') : 'nothing saved yet';
}

// ---------- main loop ----------
let pktAcc = 0, chatAcc = 0, slow = 0;
function loop(now) {
  const dt = Math.min(250, now - lastReal); lastReal = now;
  const sp = travel ? Math.max(speed, 30) : speed;   // journeys run at 30x or more
  simMs += dt * sp;
  if (travel) stepTravel(dt * sp / 1000);
  const min = dt * speed / 60000;
  pktAcc += +$('rate').value * min * (0.4 + Math.random() * 1.2);
  for (let n = 0; pktAcc >= 1 && n < 30; n++) { pktAcc -= 1; packet(Math.random() < 0.15 ? 'advert' : 'pkt'); }
  chatAcc += +$('chatter').value * min * (0.4 + Math.random() * 1.2);
  for (let n = 0; chatAcc >= 1 && n < 5; n++) { chatAcc -= 1; if (appOpen) chatter(); }
  const rep = +$('cmRep').value;
  if (rep > 0 && simMs >= cmNext) { cmNext = simMs + rep * 1000; if (appOpen && $('cmText').value) deliver(cmMake()); }
  L('__sim_step')();
  if (appOpen && !asking) L('__frame')();
  drawScreen();
  if (now > slow) {
    slow = now + 400;
    const row = [['Packets heard', stats.rx_pkts], ['Receive errors', stats.rx_err], ['Packets sent', stats.tx_pkts], ['Nodes', nodes.length], ['Device time', new Date(epoch() * 1000).toLocaleString()],
      ['Last on_tick', (lastOps.on_tick ?? '–') + ' steps'], ['Busiest callback', `${maxOps} of 100,000 steps`], ['Canvas memory', `${Math.round(cvHeld / 1024)} KB in ${cvMade}`]];
    $('stats').textContent = '';
    for (const r of row) for (const t of r) $('stats').appendChild(Object.assign(document.createElement('span'), { textContent: t }));
    $('budget').style.width = Math.min(100, maxOps / 1000) + '%';
    if ($('saved').offsetParent) showSaved();
  }
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);
