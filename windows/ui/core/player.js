// Follows the music player: the song, its lyrics, its color and where it has got to.
import { song } from './timeline.js';
import { playbackClock } from './clock.js';
import { bestLyrics } from './sources.js';
import { PLAIN_HUE, coverHue } from './palette.js';

const UNREACHABLE = 'Could not reach the lyrics service';

export const keyOf = track => (track ? `${track.title}\u0000${track.artist}` : '');
const seconds = () => performance.now() / 1000;
/** Seconds before asking the lyrics service again after it could not be reached. */
const RETRY = 10;
/** Lengths further apart than this, in seconds, are different recordings (as in lyrics.js). */
const SAME_LENGTH = 3;
/** Songs whose lyrics are remembered. */
const KEPT = 100;
/** Failed readings in a row, about seven seconds, before the last song is let go. */
const FAILURES = 10;

export function player(invoke, changed = () => {}, { now = seconds,
  lookUp = (track, early) => bestLyrics(track, { invoke, early }) } = {}) {
  const clock = playbackClock();
  const answers = new Map();
  /** The newest lookup: the length it asked about, and when to try again if it failed. */
  let asked = { duration: 0, retryAt: Infinity }, ticket = 0;
  const state = { track: null, lyrics: null, hue: PLAIN_HUE, cover: null, message: '', since: 0,
                  position: () => clock.position(now()), get playing() { return clock.playing; } };
  const say = message => { state.message = message; state.since = now(); changed(); };

  /** A decoded picture is freed at once; left to itself it can stay in memory long after. */
  function keepCover(picture) {
    state.cover?.close?.();
    state.cover = picture;
  }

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
          if (keyOf(state.track) === key) {
            state.hue = found ?? PLAIN_HUE;
            keepCover(picture);
            changed();
          } else picture.close?.();
        } catch { /* The plain color stays. */ }
      }, wait);
    }
  }

  /** Looks up lyrics without holding up the player: pauses, skips and seeks are still followed. */
  async function find(track) {
    const key = keyOf(track), mine = ++ticket;
    asked = { duration: track.duration, retryAt: Infinity };
    try {
      const known = answers.get(key);
      const answer = known && Math.abs(known.duration - track.duration) <= SAME_LENGTH
        ? known.answer : await lookUp(track, first => {
          // Line timing to show while word timing is still being looked for.
          if (mine === ticket) { state.lyrics = song(first.lines); say(''); }
        });
      answers.set(key, { duration: track.duration, answer });
      // The oldest goes, so a program left running for days does not keep every song.
      if (answers.size > KEPT) answers.delete(answers.keys().next().value);
      // The song, or its reported length, may have changed while waiting.
      if (mine !== ticket) return;
      if (answer.lines) { state.lyrics = song(answer.lines); say(''); } else say(answer.message);
    } catch {
      if (mine !== ticket) return;
      asked.retryAt = now() + RETRY;
      // Said once, so a retry does not keep putting the message back on the desktop.
      if (state.message !== UNREACHABLE) say(UNREACHABLE);
    }
  }

  function follow(next) {
    const key = keyOf(next), fresh = key !== keyOf(state.track);
    const wasPlaying = clock.playing;
    state.track = next;
    if (!next) {
      ticket += 1;
      state.lyrics = null;
      clock.report(0, now(), false, true);
      if (fresh) say('');
      return;
    }
    clock.report(next.position, now(), next.playing, fresh);
    if (fresh) {
      state.lyrics = null;
      state.hue = PLAIN_HUE;
      keepCover(null);
      colorFrom(next, key);
      say('Looking for lyrics');
      find(next);
      return;
    }
    if (wasPlaying !== next.playing) changed();
    // Windows can report a new song with the last song's length for a moment.
    if (Math.abs(next.duration - asked.duration) > SAME_LENGTH) {
      state.lyrics = null;
      say('Looking for lyrics');
      find(next);
    } else if (next.playing && now() >= asked.retryAt) {
      find(next);
    }
  }

  let failures = 0;

  async function poll() {
    try { follow(await invoke('now_playing')); failures = 0; }
    catch (error) {
      failures += 1;
      // One bad reading is ridden out. After many, the old song's words would only be a guess.
      if (failures === FAILURES) follow(null);
      say(`Could not read the music player: ${error}`);
    }
    setTimeout(poll, 700);
  }

  return { state, poll, follow, sinceMessage: () => now() - state.since };
}
