// The user's choices, shared by the overlay and the app window.

export const DEFAULTS = {
  style: 'automatic', shown: true, hideWhenQuiet: true, display: '', layout: 'playful', textSize: 24, font: 'system',
  matchSong: true, accentHue: 214, wordEffects: true, wordByWord: true, darkStage: true, edgeLight: true,
  shortcuts: true, checkUpdates: true, keys: {}, coverWallpaper: false, keepAwake: false,
  showMaps: true, mapColors: 'dark', toured: false,
};

const KEY = 'kopi.settings';

/** Saved choices over the defaults. Anything of the wrong kind is ignored. */
export function read(storage = globalThis.localStorage) {
  let saved = {};
  try { saved = JSON.parse(storage?.getItem(KEY) ?? '{}') ?? {}; } catch { /* Start fresh. */ }
  return Object.fromEntries(Object.entries(DEFAULTS).map(([name, value]) =>
    [name, saved[name] !== null && typeof saved[name] === typeof value ? saved[name] : value]));
}

export function write(changes, storage = globalThis.localStorage) {
  const next = { ...read(storage), ...changes };
  storage?.setItem(KEY, JSON.stringify(next));
  return next;
}

const OFFSETS = 'kopi.offsets';

/** Seconds a song's words are moved earlier (positive) or later, remembered per song. */
export function offsetFor(key, storage = globalThis.localStorage) {
  try { return Number(JSON.parse(storage?.getItem(OFFSETS) ?? '{}')[key]) || 0; } catch { return 0; }
}

export function setOffset(key, seconds, storage = globalThis.localStorage) {
  let all = {};
  try { all = JSON.parse(storage?.getItem(OFFSETS) ?? '{}') ?? {}; } catch { /* Start fresh. */ }
  if (seconds) all[key] = seconds;
  else delete all[key];
  storage?.setItem(OFFSETS, JSON.stringify(all));
}
