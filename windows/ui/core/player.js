// Follows the music player: the song, its lyrics, its color and where it has got to.
import { song } from './timeline.js';
import { playbackClock } from './clock.js';
import { lyricsFor } from './lyrics.js';
import { PLAIN_HUE, coverHue } from './palette.js';

export const keyOf = track => (track ? `${track.title}\u0000${track.artist}` : '');
const seconds = () => performance.now() / 1000;

export function player(invoke, changed = () => {}) {
  const clock = playbackClock();
  const answers = new Map();
  const state = { track: null, lyrics: null, hue: PLAIN_HUE, cover: null, message: '', since: 0,
                  position: () => clock.position(seconds()), get playing() { return clock.playing; } };
  const say = message => { state.message = message; state.since = seconds(); changed(); };

  /** Windows can be a moment late with a new cover, so it is read twice. */
  function colorFrom(track, key) {
    for (const wait of [800, 4000]) {
      setTimeout(async () => {
        if (keyOf(state.track) !== key) return;
        try {
          const bytes = await invoke('cover', { title: track.title });
          if (!bytes.byteLength) return;
          const found = await coverHue(bytes);
          const picture = await createImageBitmap(new Blob([bytes]));
          if (keyOf(state.track) === key) { state.hue = found ?? PLAIN_HUE; state.cover = picture; changed(); }
        } catch { /* The plain color stays. */ }
      }, wait);
    }
  }

  async function follow(next) {
    const key = keyOf(next), fresh = key !== keyOf(state.track);
    const wasPlaying = clock.playing;
    state.track = next;
    if (!next) {
      state.lyrics = null;
      clock.report(0, seconds(), false, true);
      if (fresh) say('');
      return;
    }
    clock.report(next.position, seconds(), next.playing, fresh);
    if (!fresh) { if (wasPlaying !== next.playing) changed(); return; }
    state.lyrics = null;
    state.hue = PLAIN_HUE;
    state.cover = null;
    colorFrom(next, key);
    say('Looking for lyrics');
    try {
      const answer = answers.get(key) ?? await lyricsFor(next);
      answers.set(key, answer);
      // The song may have changed while waiting.
      if (keyOf(state.track) !== key) return;
      if (answer.lines) { state.lyrics = song(answer.lines); say(''); } else say(answer.message);
    } catch {
      if (keyOf(state.track) === key) say('Could not reach the lyrics service');
    }
  }

  async function poll() {
    try { await follow(await invoke('now_playing')); }
    catch (error) { say(`Could not read the music player: ${error}`); }
    setTimeout(poll, 700);
  }

  return { state, poll, follow, sinceMessage: () => seconds() - state.since };
}
