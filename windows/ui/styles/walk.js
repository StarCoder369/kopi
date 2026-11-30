// Map walk: a location dot strolls north up real streets toward a pin. Each line moves the walk on by
// one unhurried stride, its words filling a card that waits where the stride will end. Translated from
// MapWalk.swift.
import { LEAD } from '../core/timeline.js';
import { OPENING } from '../core/place-list.js';
import { mapFor, camera, ground, trip, along, themeOf, CREDIT } from '../core/maps.js';
import { FONT, clamp } from './common.js';

/** Lines it takes to walk from one end to the other. */
const PER_TRIP = 12;
/** The longest a stride lasts, in seconds. */
const STRIDE = 2.4;

const inOut = t => { const p = clamp(t); return p * p * p * (p * (p * 6 - 15) + 10); };
const out = t => 1 - (1 - clamp(t)) ** 3;

const lineAt = (lines, time) => {
  for (let i = lines.length - 1; i >= 0; i -= 1) if (lines[i].words[0].start <= time + LEAD) return i;
  return -1;
};

/** How far along this walk the dot is, 0 to 1. Worked out from its start, so quick lines never make it leap. */
export function progress(lines, time, first) {
  const now = lineAt(lines, time);
  if (now < first) return 0;
  const began = i => lines[i].words[0].start;
  const until = now + 1 < lines.length ? began(now + 1) : began(now) + STRIDE;
  const length = Math.max(0.9, Math.min(STRIDE, until - began(now)));
  let from = 0;
  for (let i = first; i < now; i += 1) {
    const gap = began(i + 1) - began(i);
    from += (i - first + 1 - from) * inOut(gap / Math.max(0.9, Math.min(STRIDE, gap)));
  }
  return (from + (now - first + 1 - from) * inOut((time + LEAD - began(now)) / length)) / PER_TRIP;
}

/** A line's card, planted above `spot`, its words lighting up in place. */
function card(c, words, strength, [sx, sy], { width, unit, clock, dark }) {
  if (strength <= 0) return;
  const size = unit * 3.8, gap = unit * 1.1, room = Math.min(width * 0.62, unit * 52);
  c.font = `700 ${size}px ${FONT}`;
  const rows = [[]];
  let used = 0;
  for (const word of words) {
    const w = c.measureText(word.text).width;
    if (used + w > room && rows.at(-1).length) { rows.push([]); used = 0; }
    rows.at(-1).push({ word, w });
    used += w + gap;
  }
  const widths = rows.map(row => row.reduce((sum, item) => sum + item.w, 0) + gap * (row.length - 1));
  const tall = size * 1.25, wide = Math.max(...widths) + unit * 4, high = tall * rows.length + unit * 2.4;
  const middle = Math.min(width - wide / 2 - unit * 2, Math.max(wide / 2 + unit * 2, sx));
  const top = Math.max(unit * 3, sy - unit * 6 - high);
  c.save();
  c.globalAlpha *= strength;
  c.strokeStyle = dark ? 'rgba(255, 255, 255, .7)' : 'rgba(30, 34, 44, .6)';
  c.lineWidth = Math.max(1, unit * 0.18);
  c.beginPath();
  c.moveTo(sx, sy);
  c.lineTo(Math.min(middle + wide / 2 - unit * 2, Math.max(middle - wide / 2 + unit * 2, sx)), top + high);
  c.stroke();
  c.save();
  c.shadowColor = dark ? 'rgba(0, 0, 0, .45)' : 'rgba(0, 0, 0, .2)';
  c.shadowBlur = unit * 2;
  c.shadowOffsetY = unit * 0.5;
  c.fillStyle = dark ? 'rgba(26, 28, 36, .94)' : 'rgba(255, 255, 255, .96)';
  c.beginPath();
  c.roundRect(middle - wide / 2, top, wide, high, unit * 2);
  c.fill();
  c.restore();
  c.textAlign = 'left';
  c.textBaseline = 'middle';
  rows.forEach((row, n) => {
    let x = middle - widths[n] / 2;
    for (const { word, w } of row) {
      // Words still to come wait faintly in their places.
      const lit = out((clock - word.start) / 0.22);
      c.fillStyle = `rgba(${dark ? '255, 255, 255' : '20, 22, 28'}, ${0.26 + 0.74 * lit})`;
      c.fillText(word.text, x, top + unit * 1.2 + tall * (n + 0.5));
      x += w + gap;
    }
  });
  c.restore();
}

export function walk(c, { track, time, width, height, options }) {
  const lines = track.bubbles;
  const now = lineAt(lines, time);
  if (now < 0) return;
  const dark = options?.mapColors !== 'light', theme = themeOf(options?.mapColors);
  const place = lines.find(bubble => bubble.place)?.place ?? OPENING;
  const map = mapFor(place);
  const unit = Math.min(width, height * 1.6) / 100;
  const first = Math.floor(now / PER_TRIP) * PER_TRIP;
  // The camera trails the dot, averaged over a long window so that it never jerks.
  const focus = [0, 0];
  if (map) {
    const weights = Array.from({ length: 24 }, (_, i) => Math.sin(Math.PI * (i + 0.5) / 24) ** 2);
    const all = weights.reduce((a, b) => a + b, 0);
    weights.forEach((weight, i) => {
      const p = along(map, progress(lines, time - i * 0.11, first));
      focus[0] += p[0] * weight / all;
      focus[1] += p[1] * weight / all;
    });
  }
  const view = camera({ width, height, focus, span: 620, anchor: 0.66 });
  const clock = time + LEAD, since = clock - lines[now].words[0].start;
  c.save();
  // Each new walk fades in, so the move back to the start is never seen as a leap.
  c.globalAlpha *= out((clock - lines[first].words[0].start) / 0.9);
  ground(c, view, map, { width, height, theme });
  const haze = c.createLinearGradient(0, 0, 0, height);
  for (const [at, alpha] of [[0, 0.9], [0.36, 0], [0.82, 0], [1, 0.7]]) haze.addColorStop(at, `rgba(${theme.haze}, ${alpha})`);
  c.fillStyle = haze;
  c.fillRect(0, 0, width, height);
  const pose = { width, unit, clock, dark };
  if (map) {
    trip(c, view, map, progress(lines, time, first), unit);
    if (now > first && since < 0.5) {
      card(c, lines[now - 1].words, 1 - out(since / 0.4), view.to(along(map, (now - first) / PER_TRIP)), pose);
    }
    card(c, lines[now].words, out((since - 0.1) / 0.35), view.to(along(map, (now - first + 1) / PER_TRIP)), pose);
  } else {
    card(c, lines[now].words, out((since - 0.1) / 0.35), [width / 2, height * 0.66], pose);
  }
  c.textAlign = 'center';
  c.textBaseline = 'alphabetic';
  c.fillStyle = dark ? 'rgba(255, 255, 255, .82)' : 'rgba(20, 22, 28, .82)';
  c.font = `600 ${unit * 1.5}px ${FONT}`;
  c.fillText(map ? place : 'Loading the map', width / 2, height - unit * 4);
  c.textAlign = 'right';
  c.font = `500 ${Math.max(10, unit)}px ${FONT}`;
  c.fillText(CREDIT, width - unit, height - unit);
  c.restore();
}
