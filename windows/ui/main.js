// The desktop overlay.
import { player, keyOf } from './core/player.js';
import { read, write, offsetFor } from './core/settings.js';
import { parse } from './core/lrc.js';
import { song } from './core/timeline.js';
import { prepare, drawStage } from './stage.js';
import { STYLES, AUTOMATIC } from './styles/index.js';
import { loadFonts } from './styles/common.js';
import { DEMO_TRACK, DEMO_LRC } from './demo.js';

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
  // The app window may have come to the front before this window was listening.
  app.core.invoke('app_in_front').then(front => { browsing = front === true; }).catch(() => {});
  // The tray menu and the keyboard shortcuts act through this window, which is always running.
  await app.event.listen('action', ({ payload }) => {
    const ids = [...STYLES, AUTOMATIC].map(style => style.id);
    if (payload === 'toggle') settings = write({ shown: !settings.shown });
    else if (payload === 'next') settings = write({ style: ids[(ids.indexOf(settings.style) + 1) % ids.length] });
    else if (payload === 'edge') settings = write({ edgeLight: !settings.edgeLight });
    else if (ids.includes(payload)) settings = write({ style: payload, shown: true });
    app.event.emit('settings');
  });
  app.core.invoke('set_display', { name: settings.display }).catch(() => {});
  app.core.invoke('set_shortcuts', { on: settings.shortcuts }).catch(() => {});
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
let drawn = false;

function frame() {
  const { state } = music;
  // A status message goes away after a few seconds, so nothing sits on the desktop.
  const message = settings.shown && !browsing && music.sinceMessage() < 6 ? state.message : '';
  if (status.textContent !== message) status.textContent = message;
  const quiet = !state.playing && settings.hideWhenQuiet;
  const showing = Boolean(settings.shown && !browsing && state.lyrics && state.track && !quiet);
  // One last frame after the lyrics go, to clear them.
  if (showing || drawn) {
    const { context, width, height } = prepare(canvas);
    if (showing) {
      drawStage(context, { lyrics: state.lyrics, time: state.position() + offsetFor(keyOf(state.track)),
                           width, height, hue: state.hue, settings, onDesktop: !query.has('full'),
                           card: { track: state.track, cover: state.cover } });
    }
  }
  drawn = showing;
  // Full speed only while the music plays; otherwise kopi leaves the computer alone.
  if (showing && state.playing) requestAnimationFrame(frame);
  else setTimeout(frame, REST);
}
frame();
