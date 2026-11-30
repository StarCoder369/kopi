// The user's choices, shared by the overlay and the app window.

export const DEFAULTS = {
  style: 'automatic', shown: true, hideWhenQuiet: true, display: '', layout: 'playful', textSize: 24, font: 'system',
  matchSong: true, accentHue: 214, wordEffects: true, wordByWord: true, darkStage: true, edgeLight: true,
  shortcuts: true, checkUpdates: true, keys: {}, coverWallpaper: false, keepAwake: false,
  showMaps: true, mapColors: 'dark', toured: false,
  cameraMotion: true, sentColor: '', receivedColor: '', savePower: false, mode: 'desktop', onTop: false,
  listen: true, wordTiming: false, practice: false, pinned: '', autoCheck: true, autoInstall: false,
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

/** Things remembered about one song. Returns null when there is nothing, or it cannot be read. */
function perSong(name) {
  const key = `kopi.${name}`;
  const all = storage => { try { return JSON.parse(storage?.getItem(key) ?? '{}') ?? {}; } catch { return {}; } };
  return {
    get: (song, storage = globalThis.localStorage) => all(storage)[song] ?? null,
    /** `null` forgets. Throws when there is no room to keep it. */
    set(song, value, storage = globalThis.localStorage) {
      const next = all(storage);
      if (value === null) delete next[song];
      else next[song] = value;
      storage?.setItem(key, JSON.stringify(next));
    },
  };
}

/** Timing the user tapped in, and the movement chosen for a song (0 calm to 1 intense). */
export const tapped = perSong('tapped');
export const movement = perSong('movement');
