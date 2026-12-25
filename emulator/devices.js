// SPDX-License-Identifier: GPL-3.0-or-later
// devices.js: where the screen, keys, trackball and d-pad are on each device's drawing, and what each key
// types. Positions are in the drawing's own units. Key maps follow the WADAMESH firmware (TDeckKeyboardState.h,
// M9Keyboard.h, THINKNODE_M9_SHORTCUTS.md). The drawings come from the Meshtastic web flasher: see devices/README.md.

// one row of equal keys: 'q#' is a key that types q, and # with the symbol key
const row = (x, y, w, h, list) => list.split(' ').map((k, i) => ({ x: x + i * w, y, w, h, ch: k[0], sym: k[1] }));
const act = (x, y, w, h, name, title, more) => ({ x, y, w, h, act: name, title, ...more });

const T = 53.02, TX = 52.4, TH = 52.6, R1 = 646.8, R2 = 713.1, R3 = 779.4, R4 = 847;
const M = 40.45, MX = 11, MH = 56;

export const DEVICES = {
  tdeck: {
    name: 'T-Deck', art: 'devices/tdeck.svg', w: 622.29, h: 968.69, screen: [59.4, 133.3, 500.5, 377.4], printSym: true,
    keys: [
      ...row(TX, R1, T, TH, 'q# w1 e2 r3 t( y) u_ i- o+ p@'),
      ...row(TX, R2, T, TH, 'a* s4 d5 f6 g/ h: j; k\' l"'), act(TX + 9 * T, R2, T, TH, 'Backspace', 'Backspace', { repeat: true }),
      act(TX, R3, T, TH, 'alt', 'Alt: symbols for the next key'), ...row(TX + T, R3, T, TH, 'z7 x8 c9 v? b! n, m.'),
      { x: TX + 8 * T, y: R3, w: T, h: TH, ch: '$', print: '$' }, act(TX + 9 * T, R3, T, TH, 'Enter', 'Enter'),
      act(112, R4, 49, 49, 'shift', 'Shift: a capital next', { print: '⇧' }),
      { x: 162, y: R4, w: 59, h: 51, sym: '0', print: '0', title: '0, with sym' },
      { x: 222, y: R4, w: 191, h: 52, ch: ' ', title: 'Space' },
      act(414, R4, 59, 51, 'sym', 'Sym: symbols for the next key', { print: 'sym' }),
      act(474, R4, 49, 49, 'shift', 'Shift: a capital next', { print: '⇧' }),
      act(302, 512, 32, 34, 'up', 'Trackball up', { arrow: '▲', repeat: true }), act(302, 610, 32, 24, 'down', 'Trackball down', { arrow: '▼', repeat: true }),
      act(246, 561, 40, 34, 'left', 'Trackball left', { arrow: '◀', repeat: true }), act(350, 561, 40, 34, 'right', 'Trackball right', { arrow: '▶', repeat: true }),
      act(290.3, 550, 56, 56, 'ball', 'Trackball: drag to roll it, click to press it', { cls: 'ball' }),
    ],
  },
  m9: {
    name: 'ThinkNode M9', art: 'devices/thinknode_m9.svg', w: 431.16, h: 802.3, screen: [54.5, 113.3, 317.7, 234.4],
    keys: [
      act(31, 428, 48, 50, 'msg', 'Chats'), act(86, 404, 46, 42, 'home', 'Home'), act(86, 457, 46, 44, 'mentions', 'Mentions'),
      act(293, 404, 46, 42, 'back', 'Back'), act(293, 457, 46, 44, 'advert', 'Advert. Hold: GPS on or off'), act(348, 428, 48, 50, 'map', 'Map'),
      act(176, 393, 74, 33, 'up', 'Up', { arrow: '▲', repeat: true }), act(176, 482, 74, 33, 'down', 'Down', { arrow: '▼', repeat: true }),
      act(149, 420, 33, 68, 'left', 'Left', { arrow: '◀', repeat: true }), act(244, 420, 33, 68, 'right', 'Right', { arrow: '▶', repeat: true }),
      act(183, 427, 60, 54, 'centre', 'Middle button: the hold action, not OK', { cls: 'centre' }),
      ...row(MX, 515, M, MH, 'q# w1 e2 r3 t( y) u- i_ o+ p@'),
      ...row(MX, 571, M, MH, 'a* s4 d5 f6 g/ h: j; k\' l"'), act(MX + 9 * M, 571, M, MH, 'Backspace', 'Delete', { repeat: true }),
      act(MX, 627, M, MH, 'alt', 'Alt: symbols for the next key'), ...row(MX + M, 627, M, MH, 'z7 x8 c9 v? b! n, m.'),
      { x: MX + 8 * M, y: 627, w: M, h: MH, ch: '$' }, act(MX + 9 * M, 627, M, MH, 'Enter', 'OK (Enter)'),
      act(MX + M, 683, M, MH, 'none', 'The firmware gives this key no job'), { x: MX + 2 * M, y: 683, w: M, h: MH, ch: '0' },
      act(MX + 3 * M, 683, M, MH, 'shift', 'Shift: a capital next'), { x: MX + 4 * M, y: 683, w: 2 * M, h: MH, ch: ' ', title: 'Space' },
      { x: MX + 6 * M, y: 683, w: M, h: MH, ch: '&' }, act(MX + 7 * M, 683, M, MH, 'sym', 'Sym: symbols for the next key'), act(MX + 8 * M, 683, M, MH, 'ctrl', 'Ctrl: Control Center'),
    ],
  },
};
