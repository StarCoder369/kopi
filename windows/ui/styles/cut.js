// Cut sheet: every phrase is a flat-color sheet wiping over the last, and every word slams in on its
// own block. Translated from CutSheet.swift.
import { LEAD, lastStarted } from '../core/timeline.js';
import { FONT, expo, hsl } from './common.js';

const WIPE = 0.34, OPEN = 0.26;

function palette(hue) {
  const warm = hue < 72 || hue > 270;
  const ink = hsl(hue, 45, 7), hot = hsl(hue, 96, 58), paper = hsl(hue, 40, 95);
  const deep = hsl(warm ? 223 : 349, 66, 31);
  // Dark lettering on light blocks and light on dark.
  const text = fill => (fill === hot || fill === paper ? ink : paper);
  const schemes = [[ink, hot, paper], [hot, ink, paper], [paper, deep, hot], [deep, paper, ink]];
  return { text, scheme: stop => schemes[stop % 4] };
}

/** The part of a rectangle uncovered so far, growing from the left, top, right or bottom. */
function revealed(r, side, p) {
  const w = r.w * p, h = r.h * p;
  if (side === 0) return { x: r.x, y: r.y, w, h: r.h };
  if (side === 1) return { x: r.x, y: r.y, w: r.w, h };
  if (side === 2) return { x: r.x + r.w - w, y: r.y, w, h: r.h };
  return { x: r.x, y: r.y + r.h - h, w: r.w, h };
}

/** Where each word's block goes: stacked rows, one big word over a row, or rows beside an upright one. */
function layout(members, words, style, area) {
  const rows = (list, rect) => {
    // Short words come out large.
    const weights = list.map(i => 1 / Math.max(2.6, words[i].text.length) + 0.08);
    const total = weights.reduce((a, b) => a + b, 0);
    let y = rect.y;
    return list.map((index, n) => {
      const h = rect.h * weights[n] / total;
      const block = { index, rect: { x: rect.x, y, w: rect.w, h } };
      y += h;
      return block;
    });
  };
  if (members.length > 2 && style === 1) {
    const head = { x: area.x, y: area.y, w: area.w, h: area.h * 0.64 };
    const rest = members.slice(1);
    const weights = rest.map(i => Math.max(2, words[i].text.length) + 1);
    const total = weights.reduce((a, b) => a + b, 0);
    let x = area.x;
    return [{ index: members[0], rect: head }, ...rest.map((index, n) => {
      const w = area.w * weights[n] / total;
      const block = { index, rect: { x, y: head.y + head.h, w, h: area.h - head.h } };
      x += w;
      return block;
    })];
  }
  if (members.length > 2 && style === 0) {
    const spine = { x: area.x, y: area.y, w: area.w * 0.26, h: area.h };
    const side = { x: spine.x + spine.w, y: area.y, w: area.w - spine.w, h: area.h };
    return [{ index: members[0], rect: spine, upright: true }, ...rows(members.slice(1), side)];
  }
  return rows(members, area);
}

/** Draws a word centered on the origin, filling its room without being badly stretched. */
function set(c, text, color, width, height) {
  const base = 200;
  c.font = `900 ${base}px ${FONT}`;
  c.fillStyle = color;
  c.textAlign = 'center';
  c.textBaseline = 'alphabetic';
  const m = c.measureText(text);
  const ascent = m.actualBoundingBoxAscent, descent = m.actualBoundingBoxDescent;
  // At least a lowercase letter's height, so a word of small letters is not blown up.
  const tall = height / Math.max(base * 0.78, ascent + descent);
  const wide = width / Math.max(1, m.width);
  const scale = Math.min(tall, wide);
  c.scale(Math.min(wide, scale * 1.35), Math.min(tall, scale * 1.35));
  c.fillText(text, 0, (ascent - descent) / 2);
}

export function cut(c, { track, time, width, height, hue, onDesktop }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const { of, times, members } = track.stops;
  const current = of[now];
  let sheet = { x: 0, y: 0, w: width, h: height };
  if (onDesktop) {
    const w = Math.min(width * 0.66, height * 1.25), h = Math.min(height * 0.62, w * 0.68);
    sheet = { x: (width - w) / 2, y: (height - h) / 2, w, h };
    c.beginPath();
    c.roundRect(sheet.x, sheet.y, sheet.w, sheet.h, h * 0.03);
    c.clip();
  }
  const colors = palette(hue);
  const clip = r => { c.beginPath(); c.rect(r.x, r.y, r.w, r.h); c.clip(); };

  function page(stop) {
    const [ground, first, second] = colors.scheme(stop);
    c.fillStyle = ground;
    c.fillRect(sheet.x, sheet.y, sheet.w, sheet.h);
    const held = Math.max(0, clock - times[stop]);
    const cx = sheet.x + sheet.w / 2, cy = sheet.y + sheet.h / 2;
    c.save();
    c.translate(cx, cy);
    const tilted = stop % 3 === 2;
    if (tilted) c.rotate((stop % 2 === 0 ? -7 : 6) * Math.PI / 180);
    const zoom = 1 + Math.min(0.035, held * 0.012);
    c.scale(zoom, zoom);
    c.translate(-cx, -cy);
    const inset = Math.min(sheet.w, sheet.h) * (tilted ? 0.1 : 0.055);
    const area = { x: sheet.x + inset, y: sheet.y + inset, w: sheet.w - inset * 2, h: sheet.h - inset * 2 };
    layout(members[stop], track.words, stop % 3, area).forEach(({ index, rect, upright }, rank) => {
      const word = track.words[index];
      // The first word waits for the sheet to be mostly across.
      const age = clock - Math.max(word.start, times[stop] + 0.1);
      if (age < 0) return;
      const from = (rank + stop) % 2 === 0 ? 0 : 2;
      const fill = rank % 2 === 0 ? first : second;
      c.save();
      clip(revealed(rect, upright ? 1 : from, expo(age / OPEN)));
      c.fillStyle = fill;
      c.fillRect(rect.x, rect.y, rect.w, rect.h);
      // The lettering follows its block in, arriving a touch late.
      const late = 1 - expo((age - 0.04) / (OPEN + 0.08));
      const travel = (from === 0 ? -1 : 1) * late * rect.w * 0.45;
      c.translate(rect.x + rect.w / 2 + (upright ? 0 : travel),
                  rect.y + rect.h / 2 - (upright ? late * rect.h * 0.45 : 0));
      if (upright) c.rotate(-Math.PI / 2);
      set(c, word.text, colors.text(fill), (upright ? rect.h : rect.w) * 0.9, (upright ? rect.w : rect.h) * 0.86);
      c.restore();
    });
    c.restore();
  }

  const age = clock - times[current];
  const crossing = current > 0 && age < WIPE + 0.08;
  const side = current % 4;
  if (crossing) {
    // The sheet before shows until the new one has covered it; a bright strip goes first.
    page(current - 1);
    const strip = revealed(sheet, side, expo(age / WIPE));
    c.fillStyle = colors.scheme(current)[2];
    c.fillRect(strip.x, strip.y, strip.w, strip.h);
  }
  c.save();
  clip(revealed(sheet, side, current > 0 ? expo((age - 0.07) / WIPE) : expo(age / WIPE)));
  page(current);
  c.restore();
}
