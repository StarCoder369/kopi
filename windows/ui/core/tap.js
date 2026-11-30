// The user taps as each word (or each line) is sung, and those moments replace the guessed times.
// A translation of TapSession.swift; keep them alike.
import { words as spread } from './lrc.js';

/** A tap lands a little after the sound it answers. */
export const REACTION = 0.08;
/** A word never stays lit longer than this after it starts. */
const LONGEST_WORD = 4;

/** Starts at the first thing still to be sung at `position`. `unit` is 'words' or 'lines'. */
export function tapSession(lines, unit, position) {
  const targets = lines.flatMap((line, l) => (!line.words.length ? []
    : unit === 'lines' ? [{ line: l, word: 0 }] : line.words.map((_, w) => ({ line: l, word: w }))));
  const found = targets.findIndex(target => lines[target.line].words[target.word].start >= position - 0.3);
  const first = found < 0 ? targets.length : found;
  const times = [];
  return {
    lines,
    unit,
    get next() { return targets[first + times.length] ?? null; },
    get done() { return times.length; },
    get remaining() { return targets.length - first - times.length; },
    tap(at) {
      // Taps always move forward.
      if (this.next) times.push(Math.max(at - REACTION, (times.at(-1) ?? -1) + 0.05));
    },
    undo() { times.pop(); },
    /** The lines with tapped times. Anything not tapped keeps its length, moved by the latest correction. */
    result() {
      const tapped = new Map();
      times.forEach((time, offset) => {
        const { line, word } = targets[first + offset];
        if (!tapped.has(line)) tapped.set(line, new Map());
        tapped.get(line).set(word, time);
      });
      const result = lines.map(line => ({ ...line, words: line.words.map(word => ({ ...word })) }));
      if (!times.length) return result;
      let shift = 0;
      for (let l = targets[first].line; l < result.length; l += 1) {
        result[l].words.forEach((word, w) => {
          const original = lines[l].words[w];
          const start = tapped.get(l)?.get(w) ?? original.start + shift;
          if (tapped.get(l)?.has(w)) shift = start - original.start;
          word.start = start;
          word.end = start + (original.end - original.start);
        });
        result[l].start = result[l].words[0]?.start ?? lines[l].start + shift;
      }
      // Keep time moving forward, and let each word last until the next begins.
      let latest = 0;
      for (const line of result) {
        for (const word of line.words) { word.start = Math.max(word.start, latest); latest = word.start + 0.01; }
        line.start = line.words[0]?.start ?? Math.max(line.start, latest);
      }
      const starts = result.flatMap(line => line.words.map(word => word.start));
      let index = 0;
      result.forEach((line, l) => {
        for (const word of line.words) {
          const following = starts[index + 1] ?? word.start + LONGEST_WORD;
          word.end = tapped.has(l) && unit === 'words' ? Math.min(following, word.start + LONGEST_WORD)
            : Math.max(word.start, Math.min(word.end, following));
          index += 1;
        }
        // With only the line tapped, spread its words again up to the next line.
        if (unit === 'lines' && tapped.has(l)) {
          const after = result.findIndex((other, i) => i > l && other.words.length);
          const until = after < 0 ? line.start + 6 : tapped.get(after)?.get(0) ?? result[after].start;
          line.words = spread(line.text, line.start, until);
        }
      });
      return result;
    },
  };
}
