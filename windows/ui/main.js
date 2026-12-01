// The desktop overlay.
import { player, keyOf } from './core/player.js';
import { read, write, offsetFor } from './core/settings.js';
import { parse } from './core/lrc.js';
import { song } from './core/timeline.js';
import { prepare, drawStage } from './stage.js';
import { STYLES, AUTOMATIC } from './styles/index.js';
import { loadFonts } from './styles/common.js';
import { DEMO_TRACK, DEMO_LRC } from './demo.js';
import { practice } from './core/practice.js';
import { beats } from './core/beats.js';
import { backdrop } from './backdrop.js';
import { chosenStyle } from './stage.js';
import { updates } from './core/autoupdate.js';
import { trayState } from './core/tray.js';
import { keysOf } from './core/keys.js';

const app = window.__TAURI__;
const query = new URLSearchParams(location.search);
const canvas = document.getElementById('stage');
const status = document.getElementById('status');
let settings = read();
let music;
/** True while the app window is in front. */
let browsing = false;
/** True while it is in front on the display that shows the lyrics. */
let covering = false;

/** True in the lyrics window, which shows the same lyrics in a window of its own. */
const windowed = document.body.dataset.window !== undefined;
const beat = beats();
let practising = null;

if (app) {
  music = player((name, args) => app.core.invoke(name, args));
  await app.event.listen('settings', () => { settings = read(); });
  await app.event.listen('lyrics', ({ payload }) => { settings = read(); music.again(payload ?? {}); });
  await app.event.listen('movement', () => music.weigh());
  await app.event.listen('beat', () => beat.land());
  await app.event.listen('browsing', ({ payload }) => { browsing = payload === true; });
  await app.event.listen('covering', ({ payload }) => { covering = payload === true; });
  if (!windowed) {
  // The tray menu and the keyboard shortcuts act through this window, which is always running.
  await app.event.listen('action', ({ payload }) => {
    // Windows ticks or unticks an entry when clicked, so the ticks are said again.
    clicks += 1;
    const ids = [...STYLES, AUTOMATIC].map(style => style.id);
    if (payload === 'toggle') settings = write({ shown: !settings.shown });
    else if (payload === 'next') settings = write({ style: ids[(ids.indexOf(settings.style) + 1) % ids.length] });
    else if (payload === 'edge') settings = write({ edgeLight: !settings.edgeLight });
    else if (payload === 'effects') settings = write({ wordEffects: !settings.wordEffects });
    else if (payload === 'maps') settings = write({ showMaps: !settings.showMaps });
    else if (payload === 'awake') settings = write({ keepAwake: !settings.keepAwake });
    else if (payload === 'cover') settings = write({ coverWallpaper: !settings.coverWallpaper });
    // The lyrics window was closed with its own button.
    else if (payload === 'window-closed') { settings = write({ shown: false }); lyricsWindow = ''; }
    else if (['play', 'back', 'skip'].includes(payload)) {
      const control = { play: 'toggle', back: 'previous', skip: 'next' }[payload];
      return app.core.invoke('control', { action: control }).catch(() => {});
    } else if (ids.includes(payload)) settings = write({ style: payload, shown: true });
    app.event.emit('settings');
  });
  app.core.invoke('set_display', { name: settings.display }).catch(() => {});
  const register = () => app.core.invoke('set_shortcuts', {
    on: settings.shortcuts, keys: Object.entries(keysOf(settings.keys)) }).catch(() => {});
  await app.event.listen('shortcuts', () => { settings = read(); register(); });
  register();
  updates(app, {
    settings: () => settings,
    // Never closes kopi under someone's hands.
    busy: () => music.state.playing || browsing,
    found: version => music.notice(`kopi ${version} is available. Update it in Settings.`),
  });
  }
  music.poll();
} else {
  // Preview in a browser: practice lines on a loop.
  document.body.classList.add('preview');
  if (query.get('style')) settings.style = query.get('style');
  if (query.has('full')) settings.edgeLight = false;
  const lyrics = song(parse(DEMO_LRC, DEMO_TRACK.duration));
  const started = performance.now();
  music = {
    state: { track: DEMO_TRACK, lyrics, hue: Number(query.get('hue') ?? 214), message: '', playing: true,
             position: () => query.has('at') ? Number(query.get('at'))
               : ((performance.now() - started) / 1000) % DEMO_TRACK.duration },
    sinceMessage: () => 0,
  };
}

loadFonts();

/** Milliseconds between looks when nothing on screen is moving. */
const REST = 200;
/** Milliseconds between pictures while music plays: 30 a second, as on the Mac. */
const BEAT = 1000 / 30;
/** The same while saving power: 20 a second. */
const SAVING = 1000 / 20;
/** Milliseconds the last picture takes to fade away. */
const LEAVING = 800;
let drawn = false, leftAt = 0;

/** Draws the next picture on the first screen refresh after BEAT has nearly passed. */
function paced(since) {
  const pause = settings.savePower ? SAVING : BEAT;
  requestAnimationFrame(now => (now - since < pause - 4 ? paced(since) : frame(now)));
}

function frame(now = performance.now()) {
  // A picture that fails to draw must not stop the ones after it.
  try { draw(); } catch (error) { console.error(error); canvas.style.opacity = 0; }
  // Full speed only while the music plays; otherwise kopi leaves the computer alone.
  if (showing && current().playing) paced(now);
  else setTimeout(frame, REST);
}

let showing = false;
/** Whether the cover window is open. */
let wallpaper = false;

/** Whether the screen is being kept on. */
let awake = false;

function stayAwake(state) {
  const wanted = Boolean(settings.keepAwake && state.playing);
  if (wanted === awake || !app) return;
  awake = wanted;
  app.core.invoke('keep_awake', { on: wanted }).catch(error => { console.error(error); awake = !wanted; });
}

/** The cover sits behind everything while it is wanted and music plays. */
function showWallpaper(state) {
  const wanted = Boolean(settings.coverWallpaper && state.playing && state.cover);
  if (wanted === wallpaper || !app) return;
  wallpaper = wanted;
  // Asked again at the next picture if it fails.
  app.core.invoke('set_wallpaper', { on: wanted }).catch(error => { console.error(error); wallpaper = !wanted; });
}

/** What is being shown: the song playing, or the practice song when that is chosen. */
function current() {
  if (!app || !settings.practice) { practising = null; return music.state; }
  practising ??= practice();
  return practising;
}

/** The lyrics window as last asked for, so it is only asked when something changes. */
let lyricsWindow = '';

function keepWindow() {
  if (!app || windowed) return;
  const wanted = `${settings.mode === 'window' && settings.shown} ${settings.onTop}`;
  if (wanted === lyricsWindow) return;
  const was = lyricsWindow;
  lyricsWindow = wanted;
  const on = settings.mode === 'window' && settings.shown;
  app.core.invoke('set_lyrics_window', { on, onTop: settings.onTop })
    .catch(error => { console.error(error); lyricsWindow = was; });
}

/** Whether kopi should be listening for beats just now. */
let listening = false;

function listen(state) {
  if (!app || windowed) return;
  const wanted = Boolean(settings.listen && settings.shown && state.playing && !practising);
  if (wanted === listening) return;
  listening = wanted;
  app.core.invoke('listen', { on: wanted }).catch(error => console.error(error));
}

/** The tray as last described, and a number that changes with each click on it, which unticks entries. */
let tray = '', clicks = 0;

function keepTray(state) {
  const next = trayState(settings, state.track);
  const wanted = `${clicks} ${JSON.stringify(next)}`;
  if (wanted === tray) return;
  tray = wanted;
  app.core.invoke('tray_state', next).catch(error => console.error(error));
}

function draw() {
  const state = current();
  if (app && !windowed) keepTray(state);
  if (!windowed) { showWallpaper(state); stayAwake(state); keepWindow(); listen(state); }
  // The window shows the lyrics itself, so the desktop stays clear.
  const elsewhere = !windowed && app && settings.mode === 'window';
  // A status message goes away after a few seconds, so nothing sits on the desktop.
  const aside = windowed ? false : covering;
  let message = settings.shown && !aside && !elsewhere && music.sinceMessage() < 6 ? state.message : '';
  // The lyrics window is never just black: with nothing to show it says why.
  if (windowed && !state.lyrics) message = state.message || 'Play a song in Spotify or Apple Music';
  if (status.textContent !== message) status.textContent = message;
  const quiet = !windowed && !state.playing && settings.hideWhenQuiet;
  showing = Boolean(settings.shown && !aside && !elsewhere && state.lyrics && state.track && !quiet);
  // The lyrics come back quickly and leave gently: the last picture stays while it fades.
  canvas.style.transition = showing ? 'opacity .25s ease-out' : aside ? 'none' : `opacity ${LEAVING}ms ease-out`;
  canvas.style.opacity = showing ? 1 : 0;
  if (showing) {
    const { context, width, height } = prepare(canvas);
    const onDesktop = !windowed && !query.has('full');
    if (windowed) {
      backdrop(context, { width, height, colors: chosenStyle(settings, state.lyrics).colors, cover: state.cover,
                          time: performance.now() / 1000 });
    }
    drawStage(context, { lyrics: state.lyrics, time: state.position() + offsetFor(keyOf(state.track)),
                         width, height, hue: state.hue,
                         // A dark layer would hide the cover behind.
                         settings: wallpaper ? { ...settings, darkStage: false } : settings, onDesktop,
                         card: { track: state.track, cover: state.cover },
                         heard: settings.listen ? beat.heard() : null, tempo: state.tempo ?? null });
    drawn = true;
    leftAt = 0;
  } else if (drawn) {
    leftAt ||= performance.now();
    if (aside || performance.now() - leftAt > LEAVING) {
      // No size, so a full screen of picture is not held while nothing shows; prepare restores it.
      canvas.width = canvas.height = 0;
      drawn = false;
    }
  }
}
frame();
