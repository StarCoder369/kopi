// Timing shared by the styles. Translated from ChatTimeline.swift and Flight.swift.
import { LONGEST_HOLD } from './lrc.js';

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
  return { bubbles, words, stops: stops(words.map(word => word.start)) };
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
