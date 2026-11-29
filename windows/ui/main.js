import { parse } from './core/lrc.js';
import { song, presence } from './core/timeline.js';
import { playbackClock } from './core/clock.js';
import { lyricsFor } from './core/lyrics.js';
import { messages } from './styles/messages.js';
import { cut } from './styles/cut.js';
import { rings } from './styles/rings.js';
import { clamp, hueFor } from './styles/common.js';
import { DEMO_TRACK, DEMO_LRC } from './demo.js';

const STYLES = { messages, cut, rings };
const app = window.__TAURI__;
const options = new URLSearchParams(location.search);
const canvas = document.getElementById('stage');
const context = canvas.getContext('2d');
const status = document.getElementById('status');
const still = matchMedia('(prefers-reduced-motion: reduce)');
const seconds = () => performance.now() / 1000;

let style = STYLES[options.get('style') ?? localStorage.style] ? (options.get('style') ?? localStorage.style) : 'messages';
let track = null, lyrics = null, shownSince = 0;
const clock = playbackClock();
const answers = new Map();

function say(text) { status.textContent = text; }

async function follow(next) {
  const key = next && `${next.title}\u0000${next.artist}`;
  const changed = key !== (track && `${track.title}\u0000${track.artist}`);
  track = next;
  if (!next) { lyrics = null; say(''); return; }
  clock.report(next.position, seconds(), next.playing, changed);
  if (!changed) return;
  lyrics = null;
  shownSince = seconds();
  say('Looking for lyrics');
  try {
    const answer = answers.get(key) ?? await lyricsFor(next);
    answers.set(key, answer);
    // The song may have changed while waiting.
    if (`${track?.title}\u0000${track?.artist}` !== key) return;
    if (answer.lines) { lyrics = song(answer.lines); say(''); } else say(answer.message);
  } catch {
    if (`${track?.title}\u0000${track?.artist}` === key) say('Could not reach the lyrics service');
  }
}

function draw() {
  const ratio = window.devicePixelRatio || 1;
  const width = innerWidth, height = innerHeight;
  if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) {
    canvas.width = Math.round(width * ratio);
    canvas.height = Math.round(height * ratio);
  }
  context.setTransform(ratio, 0, 0, ratio, 0, 0);
  context.clearRect(0, 0, width, height);
  // A status message goes away after a few seconds, so nothing sits on the desktop.
  if (!lyrics && seconds() - shownSince > 6) say('');
  if (!lyrics || !track || !clock.playing && !options.has('at')) return;
  const time = options.has('at') ? Number(options.get('at')) : clock.position(seconds());
  const alpha = presence(lyrics, time + 0.08);
  if (alpha <= 0) return;
  context.save();
  context.globalAlpha = clamp(alpha);
  // With less motion asked for, every style becomes the calm message thread.
  const drawn = still.matches ? messages : STYLES[style];
  drawn(context, { track: lyrics, time, width, height, hue: hueFor(track.artist + track.title),
                   onDesktop: !options.has('full') });
  context.restore();
}

function frame() { draw(); requestAnimationFrame(frame); }

if (app) {
  await app.event.listen('style', event => { style = event.payload; localStorage.style = style; });
  const poll = async () => {
    try { await follow(await app.core.invoke('now_playing')); }
    catch (error) { say(`Could not read the music player: ${error}`); shownSince = seconds(); }
    setTimeout(poll, 700);
  };
  poll();
} else {
  // Preview in a browser: practice lines on a loop.
  document.body.classList.add('preview');
  track = DEMO_TRACK;
  lyrics = song(parse(DEMO_LRC, DEMO_TRACK.duration));
  const restart = () => clock.report(0, seconds(), true, true);
  restart();
  setInterval(restart, DEMO_TRACK.duration * 1000);
}
frame();
