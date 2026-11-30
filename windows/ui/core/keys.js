// Keyboard shortcuts the user can change. A shortcut is written as the system wants it, such as
// "ctrl+alt+KeyL". An empty one is switched off.

/** [action, what it does, keys until changed] */
export const ACTIONS = [
  ['toggle', 'Show or hide lyrics', 'ctrl+alt+KeyL'],
  ['next', 'Next style', 'ctrl+alt+KeyN'],
  ['edge', 'Edge light', 'ctrl+alt+KeyE'],
  ['effects', 'Word effects', ''],
  ['maps', 'Map cards', ''],
  ['open', 'Open kopi', ''],
];

const USABLE = /^(Key[A-Z]|Digit\d|Numpad\d|F([1-9]|1\d|2[0-4])|Arrow(Up|Down|Left|Right)|Space|Enter|Tab|Home|End|PageUp|PageDown|Insert|Delete|Backspace|Comma|Period|Slash|Semicolon|Quote|BracketLeft|BracketRight|Backslash|Minus|Equal|Backquote)$/;

/** Every action's keys: the saved ones over the defaults. */
export function keysOf(saved = {}) {
  return Object.fromEntries(ACTIONS.map(([action, , usual]) =>
    [action, typeof saved?.[action] === 'string' ? saved[action] : usual]));
}

/** The shortcut a key press makes, or null if it cannot be one: letters need Ctrl, Alt or the Windows key. */
export function fromEvent(event) {
  if (!USABLE.test(event.code)) return null;
  if (!(event.ctrlKey || event.altKey || event.metaKey || /^F\d/.test(event.code))) return null;
  const held = [event.ctrlKey && 'ctrl', event.altKey && 'alt', event.shiftKey && 'shift', event.metaKey && 'super'];
  return [...held.filter(Boolean), event.code].join('+');
}

/** Gives `combo` to one action, taking it from any other that had it. */
export function assign(saved, action, combo) {
  const keys = keysOf(saved);
  if (combo) for (const other of Object.keys(keys)) if (keys[other] === combo) keys[other] = '';
  keys[action] = combo;
  return keys;
}

const NAMES = { ctrl: 'Ctrl', alt: 'Alt', shift: 'Shift', super: 'Win' };

/** "ctrl+alt+KeyL" as "Ctrl Alt L". */
export const describe = combo => (combo
  ? combo.split('+').map(part => NAMES[part] ?? part.replace(/^(Key|Digit)/, '').replace(/^Arrow/, '')).join(' ')
  : 'None');
