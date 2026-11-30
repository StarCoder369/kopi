// The desktop overlay.
import { player, keyOf } from './core/player.js';
import { read, write, offsetFor } from './core/settings.js';
import { parse } from './core/lrc.js';
import { song } from './core/timeline.js';
import { prepare, drawStage } from './stage.js';
import { STYLES, AUTOMATIC } from './styles/index.js';
import { loadFonts } from './styles/common.js';
import { DEMO_TRACK, DEMO_LRC } from './demo.js';
import { keysOf } from './core/keys.js';

const app = window.__TAURI__;
const query = new URLSearchParams(location.search);
const canvas = document.getElementById('stage');
const status = document.getElementById('status');
let settings = read();
let music;
/** True while the app window is in front. */
let browsing = false;

if (app) {
  music = player((name, args) => app.core.invoke(name, args));
  await app.event.listen('settings', () => { settings = read(); });
  await app.event.listen('browsing', ({ payload }) => { browsing = payload === true; });
  // The tray menu and the keyboard shortcuts act through this window, which is always running.
  await app.event.listen('action', ({ payload }) => {
    const ids = [...STYLES, AUTOMATIC].map(style => style.id);
    if (payload === 'toggle') settings = write({ shown: !settings.shown });
    else if (payload === 'next') settings = write({ style: ids[(ids.indexOf(settings.style) + 1) % ids.length] });
    else if (payload === 'edge') settings = write({ edgeLight: !settings.edgeLight });
    else if (payload === 'effects') settings = write({ wordEffects: !settings.wordEffects });
    else if (ids.includes(payload)) settings = write({ style: payload, shown: true });
    app.event.emit('settings');
  });
  app.core.invoke('set_display', { name: settings.display }).catch(() => {});
  const register = () => app.core.invoke('set_shortcuts', {
    on: settings.shortcuts, keys: Object.entries(keysOf(settings.keys)) }).catch(() => {});
  await app.event.listen('shortcuts', () => { settings = read(); register(); });
  register();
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
/** Milliseconds the last picture takes to fade away. */
const LEAVING = 800;
let drawn = false, leftAt = 0;

/** Draws the next picture on the first screen refresh after BEAT has nearly passed. */
function paced(since) {
  requestAnimationFrame(now => (now - since < BEAT - 4 ? paced(since) : frame(now)));
}

function frame(now = performance.now()) {
  // A picture that fails to draw must not stop the ones after it.
  try { draw(); } catch (error) { console.error(error); canvas.style.opacity = 0; }
  // Full speed only while the music plays; otherwise kopi leaves the computer alone.
  if (showing && music.state.playing) paced(now);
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

function draw() {
  const { state } = music;
  showWallpaper(state);
  stayAwake(state);
  // A status message goes away after a few seconds, so nothing sits on the desktop.
  const message = settings.shown && !browsing && music.sinceMessage() < 6 ? state.message : '';
  if (status.textContent !== message) status.textContent = message;
  const quiet = !state.playing && settings.hideWhenQuiet;
  showing = Boolean(settings.shown && !browsing && state.lyrics && state.track && !quiet);
  // The lyrics come back quickly and leave gently: the last picture stays while it fades.
  canvas.style.transition = showing ? 'opacity .25s ease-out' : browsing ? 'none' : `opacity ${LEAVING}ms ease-out`;
  canvas.style.opacity = showing ? 1 : 0;
  if (showing) {
    const { context, width, height } = prepare(canvas);
    drawStage(context, { lyrics: state.lyrics, time: state.position() + offsetFor(keyOf(state.track)),
                         width, height, hue: state.hue,
                         // A dark layer would hide the cover behind.
                         settings: wallpaper ? { ...settings, darkStage: false } : settings, onDesktop: !query.has('full'),
                         card: { track: state.track, cover: state.cover } });
    drawn = true;
    leftAt = 0;
  } else if (drawn) {
    leftAt ||= performance.now();
    if (browsing || performance.now() - leftAt > LEAVING) {
      // No size, so a full screen of picture is not held while nothing shows; prepare restores it.
      canvas.width = canvas.height = 0;
      drawn = false;
    }
  }
}
frame();
