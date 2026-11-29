// Timing shared by the styles. Translated from ChatTimeline.swift and Flight.swift.
import { LONGEST_HOLD } from './lrc.js';
import { effectFor, intensity, noise } from './effects.js';

/** Words appear this long before they are sung. */
export const LEAD = 0.08;

const SETTLE = 0.4, TAIL = 1.2, LINGERING = 5, LONG_GAP = 8, FADE_AFTER = 4, FADING = 0.8;
const HOLD = 1.2, BREATH = 0.7, MOST = 4, LONGEST_RUN = 2;

const clamp = value => Math.max(0, Math.min(1, value));

/** Index of the last item whose start is at or before `time`, or -1. */
export function lastStarted(items, time) {
  let low = 0, high = items.length;
  while (low < high) {
    const middle = (low + high) >> 1;
    if (items[middle].start <= time) low = middle + 1;
    else high = middle;
  }
  return low - 1;
}

/** Everything the styles need, made once per song. */
export function song(lines) {
  const bubbles = [];
  let reply = false, broke = false, run = 0;
  for (const line of lines) {
    // An empty line is an instrumental break: the other side speaks next.
    if (!line.words.length) { broke = bubbles.length > 0; continue; }
    const asked = bubbles.at(-1)?.text.endsWith('?');
    if (broke || asked || run === LONGEST_RUN) { reply = !reply; broke = false; run = 0; }
    run += 1;
    bubbles.push({ id: bubbles.length, start: line.start, text: line.text, words: line.words, reply });
  }
  const words = bubbles.flatMap(bubble => bubble.words);
  for (const word of words) word.effect = effectFor(word.text);
  return { bubbles, words, stops: stops(words.map(word => word.start)), sky: skies(lines), punch: intensity(lines) };
}

/** Which phrase each word belongs to, and when each phrase begins. */
export function stops(starts) {
  const of = [], times = [], members = [];
  let inPhrase = 0, previous = 0;
  starts.forEach((start, index) => {
    const first = times.at(-1);
    if (first !== undefined && (start - first < HOLD || (inPhrase + 1 < MOST && start - previous < BREATH))) {
      inPhrase += 1;
    } else {
      times.push(start);
      members.push([]);
      inPhrase = 0;
    }
    of.push(times.length - 1);
    members.at(-1).push(index);
    previous = start;
  });
  return { of, times, members };
}

/** When a line stops being sung, with a held last word counted up to a limit. */
const end = (bubble, limit) => {
  const last = bubble.words.at(-1);
  return last ? Math.min(last.end, last.start + limit) : bubble.start;
};

/** How much of a style shows: 0 through a long blank pause, before the first line and after the last. */
export function presence(track, time) {
  const count = lastStarted(track.bubbles, time) + 1;
  const next = track.bubbles[count]?.start ?? Infinity;
  const arriving = clamp(1 - (next - time) / SETTLE);
  if (!count) return arriving;
  const sung = end(track.bubbles[count - 1], LONGEST_HOLD);
  if (next - sung < LONG_GAP) return 1;
  return Math.max(arriving, clamp(1 - (time - sung - FADE_AFTER) / FADING));
}

/** The newest messages already being sung, oldest first. */
export function visible(track, time, limit = 6) {
  const count = lastStarted(track.bubbles, time) + 1;
  if (!count) return [];
  const sung = end(track.bubbles[count - 1], TAIL);
  const next = track.bubbles[count]?.start ?? Infinity;
  if (time - sung > LINGERING && next - sung >= LONG_GAP) return [];
  let first = count - 1;
  while (first > 0 && count - first < limit
         && track.bubbles[first].start - end(track.bubbles[first - 1], TAIL) < LONG_GAP) first -= 1;
  return track.bubbles.slice(first, count);
}

const STARS = 12;

/** Gives every word a star: a section of the sky and a place in it. */
export function skies(lines) {
  const result = [];
  let section = 0, count = 0, broke = false, order = [];
  for (const line of lines) {
    if (!line.words.length) { broke = count > 0; continue; }
    // A new sky after a break, or when the next line would not fit.
    if (broke || (count > 0 && count + line.words.length > STARS)) { section += 1; count = 0; broke = false; }
    for (let i = 0; i < line.words.length; i += 1) {
      if (count === STARS) { section += 1; count = 0; }
      if (!count) {
        order = Array.from({ length: STARS }, (_, n) => n)
          .sort((a, b) => noise(section * 101 + a) - noise(section * 101 + b));
      }
      // A jittered 4 by 3 grid keeps words apart.
      const cell = order[count];
      result.push({ section,
        x: (cell % 4 + 0.5 + (noise(section * 31 + cell) - 0.5) * 0.45) / 4,
        y: (Math.floor(cell / 4) + 0.5 + (noise(section * 57 + cell + 7) - 0.5) * 0.45) / 3 });
      count += 1;
    }
  }
  return result;
}

/** 1 while a line is being sung, fading to 0 just after. */
export function singing(track, time) {
  const bubble = track.bubbles[lastStarted(track.bubbles, time)];
  return bubble ? clamp(1 - (time - end(bubble, TAIL)) / SETTLE) : 0;
}
