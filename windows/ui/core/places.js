// Which lines arrive with a map, and the trip a map card makes. Translated from Places.swift,
// ChatTimeline.swift and Journey.swift.
import { CITIES, THEMES } from './place-list.js';

const FILLER = new Set(('oh ooh oooh ah aah yeah yea yah la na da doo mm mmm hmm uh huh hey ha whoa woah eh ay ya').split(' '));
/** Cards chosen by theme are at least this many seconds apart. */
const SPACING = 25;

const wordsIn = text => text.toLowerCase().split(/[^\p{L}]+/u).filter(Boolean);

/** The first listed city named as whole words, or null. */
export function named(text) {
  const spaced = ` ${wordsIn(text).join(' ')} `;
  return CITIES.find(city => spaced.includes(` ${city.toLowerCase()} `)) ?? null;
}

/** The place a line is about, or null when it says too little to hang a map on. */
export function about(text) {
  const all = wordsIn(text);
  if (all.filter(word => !FILLER.has(word)).length < 3) return null;
  return THEMES.find(([words]) => all.some(word => words.includes(word)))?.[1] ?? null;
}

/** Gives some messages a place. A newly named city always gets one. */
export function placeMessages(bubbles) {
  const shown = new Set();
  let last = -SPACING;
  for (const bubble of bubbles) {
    const city = named(bubble.text);
    let place = city && !shown.has(city) ? city : null;
    if (!place && bubble.start - last >= SPACING) {
      const themed = about(bubble.text);
      if (themed && !shown.has(themed)) place = themed;
    }
    if (place) { bubble.place = place; shown.add(place); last = bubble.start; }
  }
}

/** The trip on a card: the location dot hops along the route on the sung words. */
export function journey(track, bubble) {
  const start = bubble.start;
  const next = track.bubbles[bubble.id + 1]?.start ?? start + 5;
  const duration = Math.min(8, Math.max(3, next - start + 0.8)), end = start + duration;
  let steps = [];
  for (const word of track.bubbles.slice(bubble.id, bubble.id + 3).flatMap(b => b.words)) {
    if (word.start < end && word.start - (steps.at(-1) ?? -1) >= 0.3) steps.push(word.start);
  }
  if (steps.length < 3) steps = [0, 1, 2, 3].map(i => start + duration * i / 4);
  return { start, duration, steps };
}

/** 0 at the card's line, 1 on arrival, resting between hops. */
export function travelled({ steps }, time, hop) {
  const moved = steps.reduce((sum, step) => sum + 1 - (1 - Math.min(1, Math.max(0, (time - step) / hop))) ** 3, 0);
  return steps.length ? moved / steps.length : 0;
}
