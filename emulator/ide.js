// SPDX-License-Identifier: GPL-3.0-or-later
// Part of an unofficial WADAMESH app emulator; provided as is, with no ongoing maintenance.
// ide.js: the code side. Edits live in this browser (localStorage) until you download them.
import * as emu from './emu.js';
import { SDK } from './sdk.js';

const $ = id => document.getElementById(id), CM = window.CodeMirror;
const get = k => localStorage.getItem('wada-ide:' + k), drop = k => localStorage.removeItem('wada-ide:' + k);
const put = (k, v) => { try { localStorage.setItem('wada-ide:' + k, v); return true; } catch { emu.log('This browser\'s storage is full: your code was NOT saved. Download it now.', 'err'); return false; } };
const text = async url => { const r = await fetch(url, { cache: 'no-cache' }); if (!r.ok) throw new Error(`${url}: ${r.status}`); return (await r.text()).replace(/\r\n/g, '\n'); };

// ---------- which apps there are ----------
const demos = JSON.parse(await text('../apps/index.json'));          // [{ id, name, group }]
if (['localhost', '127.0.0.1'].includes(location.hostname)) {        // on your own computer: any other .lua in apps/ too
  try { for (const m of (await text('../apps/')).matchAll(/href="([\w-]+)\.lua"/g)) if (!demos.some(d => d.id === m[1])) demos.push({ id: m[1], name: m[1], group: 'In your apps folder' }); } catch {}
}
let mine = []; try { mine = JSON.parse(get('mine')) || []; } catch {}
const isMine = id => mine.includes(id);

const SIM_DEFAULT = `-- A test script plays the rest of the mesh, so you can test your app against it.
-- It is Lua too, but it uses sim.* instead of wada.* (see SDK help). It isn't part of your app.

sim.button("Say hello", function()
  sim.message{ channel = "Public", from = "Otter", text = "hello from the hilltop", path = "c5,12" }
end)

-- Answer whatever the app sends
local answer = sim.toggle("Answer my messages", true)
sim.on_send(function(ev)                       -- ev.kind, ev.to, ev.text
  if ev.kind == "channel" and answer() then
    sim.after(sim.random(2, 5), function()
      sim.message{ channel = ev.to, from = "Kestrel", text = "Got it: " .. ev.text:sub(1, 40) }
    end)
  end
end)

-- More ideas: remove the -- to try one
-- sim.every(20, function() sim.packet{ rssi = -100, snr = 2, path = "7e" } end)
-- sim.dm{ from = "Heron", text = "psst" }
-- sim.go(54.45, -3.02, 5)                     -- move the GPS at 5 metres a second
`;
const BLANK = `-- SPDX-License-Identifier: GPL-3.0-or-later
-- NAME.lua: what your app does, in one line.

local app = {}
local ui = wada.ui
local label
local taps = 0

function app.on_open(w, h)                    -- once, when the app opens
  label = ui.label("Hello, mesh!", 12, 12, 16)
  ui.button("Press me", 12, 50, 120, 36, function()
    taps = taps + 1
    label:set("Pressed " .. taps .. " times")
  end)
end

function app.on_message(ev)                   -- a message arrived
  wada.sys.toast(ev.sender .. ": " .. ev.text)
end

return app
`;

// ---------- the editor ----------
const cm = CM($('editor'), { mode: 'lua', lineNumbers: true, tabSize: 2, indentUnit: 2, matchBrackets: true, autoCloseBrackets: true, inputStyle: 'contenteditable', spellcheck: false,
  extraKeys: { 'Ctrl-Enter': () => run(), 'Cmd-Enter': () => run(), 'Ctrl-S': () => run(), 'Cmd-S': () => run(), 'Ctrl-/': 'toggleComment', 'Cmd-/': 'toggleComment', 'Ctrl-Space': c => hint(c),
    Tab: c => c.somethingSelected() ? c.indentSelection('add') : c.replaceSelection('  '), 'Shift-Tab': c => c.indentSelection('subtract') } });
cm.getInputField().setAttribute('aria-label', 'Code editor');
function hint(c) {
  c.showHint({ completeSingle: false, hint: () => {
    const cur = c.getCursor(), line = c.getLine(cur.line).slice(0, cur.ch), word = line.match(/[\w.:]*$/)[0];
    const short = word.replace(/^(ui|sys|mesh|store|fs|timer|map|widget|geo)\./, 'wada.$1.');       // apps often write: local ui = wada.ui
    const list = SDK.flatMap(g => g.items).filter(([sig]) => sig.startsWith(short)).slice(0, 40).map(([sig, d]) => {
      const name = sig.match(/^[\w.:]+/)[0];
      return { text: word === short ? name : name.replace(/^wada\./, ''), render(el) { el.textContent = sig; el.appendChild(Object.assign(document.createElement('small'), { textContent: d.slice(0, 60) })); } };
    });
    return { list, from: CM.Pos(cur.line, cur.ch - word.length), to: cur };
  } });
}
cm.on('inputRead', (c, ch) => { if (/[.:]$/.test(ch.text[0])) hint(c); });

let id = null, tab = 'app', files = {}, bad = null, timer = 0;
const doc = () => files[id]?.[tab === 'sim' ? 'sim' : 'app'];
const chunkName = which => which === 'sim' ? 'test script' : id + '.lua';

async function load(app) {
  if (files[app]) return files[app];
  const d = demos.find(x => x.id === app), own = isMine(app);
  const orig = own ? null : await text(`../apps/${app}.lua`);
  let simOrig = SIM_DEFAULT;
  if (d?.sim) simOrig = await text(`../apps/sim/${app}.lua`);
  const mk = (kind, original) => ({ kind, original, doc: CM.Doc(get(`${kind}:${app}`) ?? original ?? '', 'lua') });
  return files[app] = { app: mk('app', orig), sim: mk('sim', simOrig) };
}
function fillApps() {
  const sel = $('appSel'); sel.textContent = '';
  const groups = {};
  const add = (g, i, name) => { if (!groups[g]) { groups[g] = document.createElement('optgroup'); groups[g].label = g; sel.appendChild(groups[g]); } groups[g].appendChild(new Option(name + (!isMine(i) && get('app:' + i) !== null ? ' (changed)' : ''), i)); };
  for (const m of mine) add('My apps', m, m);
  for (const d of demos) add(d.group, d.id, d.name);
  sel.value = id;
}
let picks = 0;                                     // a newer choice wins if an older one is still downloading
async function pick(app, opts = {}) {
  const turn = ++picks;
  if (!isMine(app) && !demos.some(d => d.id === app)) app = demos[0].id;
  save(); emu.closeApp(false, true); emu.stopSim();
  try { await load(app); } catch (e) { emu.log(`could not open ${app}: ${e.message}`, 'err'); fillApps(); return; }
  if (turn !== picks) return;
  id = app; put('last', app); fillApps(); show(tab === 'help' ? 'app' : tab);
  $('del').disabled = !isMine(app); $('revert').disabled = isMine(app);
  const f = files[app].app;                          // a template opens at the part to change, below its UI kit
  if (!f.seen) { f.seen = true; const at = f.doc.getValue().split('\n').indexOf('-- YOUR APP'); if (at > 0) { f.doc.setCursor(at, 0); if (tab === 'app') cm.scrollTo(0, cm.heightAtLine(at, 'local') - 8); } }
  const url = new URL(location.href); url.searchParams.set('app', app); history.replaceState(null, '', url);
  if (opts.start !== false) run();
}
function show(t) {
  tab = t;
  document.querySelectorAll('[data-doc]').forEach(b => { b.setAttribute('aria-selected', b.dataset.doc === t); if (b.dataset.doc === 'app') b.textContent = id + '.lua'; });
  $('help').hidden = t !== 'help'; $('editor').hidden = t === 'help';
  if (t !== 'help') { cm.swapDoc(doc().doc); cm.refresh(); }
  problem(bad);
}

// ---------- saving, checking and running ----------
let dirty = false;
function save() {
  clearTimeout(timer);
  if (!dirty || !files[id]) return;
  let ok = true;
  for (const f of Object.values(files[id])) {
    const v = f.doc.getValue(), key = `${f.kind}:${id}`;
    if (v === f.original) drop(key); else if (v !== get(key)) ok = put(key, v) && ok;
  }
  dirty = !ok; $('saveState').textContent = ok ? 'Saved in this browser' : 'Not saved';
}
function problem(p) {
  bad = p;
  for (const f of Object.values(files[id] || {})) if (f.mark) { f.doc.removeLineClass(f.mark, 'background', 'badline'); f.mark = null; }
  document.querySelectorAll('[data-doc]').forEach(b => b.classList.toggle('err', !!p && b.dataset.doc === p.where));
  $('problem').hidden = !p;
  if (!p) return;
  $('problem').textContent = `${p.where === 'sim' ? 'Test script' : id + '.lua'}${p.line ? ', line ' + p.line : ''}: ${p.msg}`;
  const f = files[id][p.where];
  if (p.line && p.line <= f.doc.lineCount()) f.mark = f.doc.addLineClass(p.line - 1, 'background', 'badline');
}
function explain(where, msg) {
  const name = chunkName(where).replace(/[.]/g, '\\.'), m = msg.match(new RegExp(name + ':(\\d+): ([^\\n]*)'));
  problem(m ? { where, line: +m[1], msg: m[2] } : { where, line: 0, msg: msg.split('\n')[0] });
}
emu.hooks.appError = msg => explain('app', msg);
emu.hooks.simError = msg => explain('sim', msg);
emu.hooks.state = () => { $('toggleOpen').textContent = emu.isOpen() ? 'Close app' : 'Open app'; };
$('problem').onclick = () => { const p = bad; if (!p) return; show(p.where); if (p.line) { cm.setCursor(p.line - 1, 0); cm.scrollIntoView(null, 120); } cm.focus(); };

function good(which) {                            // compile only; shows the mistake if there is one
  const e = emu.check(chunkName(which), files[id][which].doc.getValue());
  if (e) { explain(which, e); return false; }
  return true;
}
// If code freezes the page, don't run it again by itself on the next visit
let guardT = 0;
function risky(fn) { put('running', id); fn(); clearTimeout(guardT); guardT = setTimeout(() => drop('running'), 2500); }
addEventListener('pagehide', () => { save(); drop('running'); });
function run(only) {
  if (!files[id]) return;
  dirty = true; save(); problem(null);
  if (!good('app') || !good('sim')) { if (!only) emu.log(`not run: ${$('problem').textContent}`, 'err'); return; }
  risky(() => {
    if (only !== 'sim') emu.closeApp(false, true);
    emu.runSim(files[id].sim.doc.getValue());          // first, so channels and nodes it adds are there when the app opens
    if (only !== 'sim') emu.runApp(id, files[id].app.doc.getValue());
  });
}
cm.on('change', (c, ch) => {
  if (ch.origin === 'setValue') return;
  dirty = true; $('saveState').textContent = 'Editing…'; clearTimeout(timer);
  const which = tab === 'sim' ? 'sim' : 'app';
  timer = setTimeout(() => { save(); if ($('auto').checked) run(which === 'sim' ? 'sim' : 'live'); else { problem(null); good(which); } }, 900);
});
$('run').onclick = () => { run(); $('screen').focus(); };
$('auto').checked = get('auto') !== '0'; $('auto').onchange = () => put('auto', $('auto').checked ? '1' : '0');
$('toggleOpen').onclick = () => emu.isOpen() ? emu.closeApp() : run();
$('mode').onchange = () => { emu.applyMode(); run(); $('screen').focus(); };
$('resetData').onclick = () => { if (!confirm(`Clear everything "${id}" has saved on this pretend device? Your code is kept.`)) return; emu.closeApp(false, true); emu.resetData(id); emu.log(`cleared the saved data of ${id}`); run(); };
$('logClear').onclick = () => { $('log').textContent = ''; };
$('appSel').onchange = e => pick(e.target.value);
document.querySelectorAll('[data-doc]').forEach(b => b.onclick = () => { show(b.dataset.doc); if (tab !== 'help') cm.focus(); });
$('simEdit').onclick = () => { show('sim'); view('code'); cm.focus(); };

// ---------- new, open, download, delete ----------
const cleanId = s => s.toLowerCase().replace(/[^a-z0-9_]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 20);
const taken = i => isMine(i) || demos.some(d => d.id === i);
function addMine(i, src, sim) { mine.push(i); put('mine', JSON.stringify(mine)); put('app:' + i, src); if (sim) put('sim:' + i, sim); delete files[i]; return pick(i); }
$('newApp').onclick = () => {
  const s = $('newFrom'); s.textContent = ''; s.add(new Option('A simple starter', ''));
  const groups = {}, add = (g, i, name) => { if (!groups[g]) { groups[g] = document.createElement('optgroup'); groups[g].label = g; s.appendChild(groups[g]); } groups[g].appendChild(new Option(name, i)); };
  const isTemplate = d => d.id.startsWith('tpl_');
  for (const d of demos.filter(isTemplate)) add(d.group, d.id, d.name);
  for (const m of mine) add('A copy of one of my apps', m, m);
  for (const d of demos) if (!isTemplate(d)) add('A copy of: ' + d.group, d.id, d.name);
  s.value = demos.some(d => d.id === id && isTemplate(d)) ? id : '';       // looking at a template: start from that one
  $('newId').value = ''; $('newErr').textContent = ''; $('newDlg').showModal(); $('newId').focus();
};
$('newOk').onclick = async e => {
  e.preventDefault();
  const i = $('newId').value.trim(), from = $('newFrom').value;
  if (!/^[a-z0-9_]+$/.test(i)) { $('newErr').textContent = 'Use small letters, numbers and _ only.'; return; }
  if (taken(i)) { $('newErr').textContent = 'There is already an app with that name.'; return; }
  let src = BLANK.replace('NAME', i), sim = null;
  if (from) { const f = await load(from); src = f.app.doc.getValue(); sim = f.sim.doc.getValue(); }
  $('newDlg').close(); await addMine(i, src, sim); cm.focus();
};
$('openFile').onclick = () => $('file').click();
$('file').onchange = async () => {
  const f = $('file').files[0]; $('file').value = ''; if (!f) return;
  if (f.size > 1e6) { emu.log(`${f.name} is too big to be an app`, 'err'); return; }
  const src = (await f.text()).replace(/\r\n/g, '\n'), base = cleanId(f.name.replace(/\.lua$/i, '')) || 'app';
  let i = base; for (let n = 2; taken(i); n++) i = base.slice(0, 17) + '_' + n;
  await addMine(i, src); emu.log(`opened ${f.name} as ${i}. It stays in this browser: nothing was uploaded`);
};
function download(name, data) {
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([data], { type: 'text/plain' })); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}
$('save').onclick = () => { if (tab === 'sim') download(`${id}.test.lua`, files[id].sim.doc.getValue()); else download(`${id}.lua`, files[id].app.doc.getValue()); };
$('saveJson').onclick = async () => {
  let j = JSON.stringify({ id, name: id, ver: '0.1', desc: 'What the app does, in one sentence.', icon: 'star' });
  if (!isMine(id)) try { j = await text(`../apps/${id}.json`); } catch {}
  download(`${id}.json`, j);
};
$('revert').onclick = () => {
  if (!confirm(`Put ${id}.lua and its test script back to the originals? Your changes to them will be lost.`)) return;
  for (const f of Object.values(files[id])) f.doc.setValue(f.original); dirty = true; save(); fillApps(); run();
};
$('del').onclick = () => {
  if (!confirm(`Delete your app "${id}", its test script and its saved data from this browser? This can't be undone.`)) return;
  const old = id; emu.closeApp(false, true); mine = mine.filter(m => m !== old); put('mine', JSON.stringify(mine)); dirty = false;
  drop('app:' + old); drop('sim:' + old); emu.resetData(old); delete files[old]; pick(demos[0].id);
};
document.querySelectorAll('.menu button').forEach(b => b.addEventListener('click', () => { b.closest('details').open = false; }));
document.addEventListener('click', e => { const m = document.querySelector('.menu'); if (!m.contains(e.target)) m.open = false; });

// ---------- SDK help ----------
function help() {
  const q = $('helpFind').value.trim().toLowerCase(), box = $('helpList'); box.textContent = '';
  for (const g of SDK) {
    const hits = g.items.filter(([s, d]) => !q || (s + ' ' + d + ' ' + g.title).toLowerCase().includes(q));
    if (!hits.length) continue;
    box.appendChild(Object.assign(document.createElement('h3'), { textContent: g.title }));
    for (const [s, d] of hits) {
      const b = document.createElement('button'); b.title = 'Put this in your code';
      b.append(Object.assign(document.createElement('code'), { textContent: s }), Object.assign(document.createElement('span'), { textContent: d }));
      b.onclick = () => { show(g.sim ? 'sim' : 'app'); cm.replaceSelection(s.replace(/ ->.*$/, '')); cm.focus(); }; box.appendChild(b);
    }
  }
  if (!box.firstChild) box.textContent = 'Nothing matches that.';
}
$('helpFind').oninput = help; help();

// ---------- layout ----------
document.querySelectorAll('[data-tool]').forEach(b => b.onclick = () => {
  document.querySelectorAll('[data-tool]').forEach(x => x.setAttribute('aria-selected', x === b));
  document.querySelectorAll('[data-panel]').forEach(p => { p.hidden = p.dataset.panel !== b.dataset.tool; });
});
function view(v) { document.body.classList.toggle('v-device', v === 'device'); document.querySelectorAll('[data-view]').forEach(b => b.setAttribute('aria-pressed', b.dataset.view === v)); if (v === 'code') cm.refresh(); }
document.querySelectorAll('[data-view]').forEach(b => b.onclick = () => view(b.dataset.view));
const setLeft = p => { p = Math.max(25, Math.min(75, p)); document.documentElement.style.setProperty('--left', p + '%'); put('left', p); cm.refresh(); };
let left = parseFloat(get('left')) || 52; setLeft(left);
$('split').onpointerdown = e => { $('split').setPointerCapture(e.pointerId); $('split').onpointermove = m => setLeft(left = m.clientX / innerWidth * 100); };
$('split').onpointerup = () => { $('split').onpointermove = null; };
$('split').onkeydown = e => { const d = { ArrowLeft: -3, ArrowRight: 3 }[e.key]; if (d) setLeft(left = Math.max(25, Math.min(75, left + d))); };

// ---------- start ----------
const stuck = get('running'); drop('running');
await pick(new URLSearchParams(location.search).get('app') || get('last') || demos[0].id, { start: !stuck });
if (stuck) emu.log(`"${stuck}" was running when this page last stopped, so nothing was started. Check the code, then press Run.`, 'warn');
document.body.dataset.ready = '1';
