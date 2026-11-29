// Ring around: flat rings of lettering around the sung word. The inner ring turns to bring each word
// to the top, and with every phrase the rings step outward. Translated from RingAround.swift.
import { LEAD, lastStarted } from '../core/timeline.js';
import { FONT, clamp, expo, quart, hsl } from './common.js';

const GAP = '  •  ';

export function rings(c, { track, time, width, height, hue, onDesktop }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const { of, times, members } = track.stops;
  const current = of[now];
  const step = quart((clock - times[current]) / 0.6);
  const inner = Math.min(width, height) * (onDesktop ? 0.24 : 0.28);
  const reach = Math.hypot(width, height) / 2;
  const accent = (a = 1) => hsl(hue, 90, 64, a);
  c.translate(width / 2, height / 2);

  const deepest = onDesktop ? 2 : 6;
  // Outermost first, so inner rings lie on top.
  for (let back = Math.min(deepest, current); back >= 0; back -= 1) {
    const stop = current - back;
    const level = back - 1 + step;
    let radius = inner * 1.16, thick = inner * 0.38;
    for (let whole = level; whole > 0; whole -= 1) {
      const part = Math.min(1, whole);
      radius += thick * (1 + 0.14 * part) * part;
      thick *= 1 + 0.12 * part;
    }
    if (level < 0) { radius *= 1 + 0.3 * level; thick *= 1 + 0.5 * level; }
    if (radius - thick >= reach || thick <= 4) continue;
    const strength = (onDesktop ? clamp(2.2 - level) : 1) * Math.min(1, level + 1.2);
    ring(stop, radius, thick, clamp(strength), Math.max(0.18, 1 - 0.2 * Math.max(0, level)));
  }

  // The sung word in the middle.
  const word = track.words[now];
  const age = Math.max(0, clock - word.start);
  c.save();
  c.font = `900 ${inner * 0.62}px ${FONT}`;
  const fit = Math.min(1, inner * 1.55 / c.measureText(word.text).width);
  const grow = (0.86 + 0.14 * quart(age / 0.24)) * fit;
  c.scale(grow, grow);
  c.globalAlpha *= Math.min(1, age / 0.1);
  c.fillStyle = '#fff';
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  c.fillText(word.text, 0, 0);
  c.restore();

  function ring(stop, radius, thick, strength, shade) {
    c.save();
    c.globalAlpha *= strength;
    c.lineWidth = thick * 0.94;
    // Bands alternate between dark and tinted.
    c.strokeStyle = stop % 2 === 0 ? 'rgba(0,0,0,.62)' : accent(0.1 + 0.2 * shade);
    c.beginPath();
    c.arc(0, 0, radius, 0, Math.PI * 2);
    c.stroke();

    c.font = `800 ${thick * 0.56}px ${FONT}`;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    // Lay the phrase out once, then repeat it as often as fits.
    const list = members[stop];
    const run = [], spans = new Map();
    let length = 0;
    const add = (text, member) => {
      for (const char of text) {
        const w = c.measureText(char).width;
        run.push({ char, at: length + w / 2, member });
        length += w;
      }
    };
    list.forEach((member, n) => {
      const begin = length;
      add(track.words[member].text.toUpperCase(), member);
      spans.set(member, [begin, length]);
      add(n === list.length - 1 ? GAP : ' ', null);
    });
    const around = 2 * Math.PI * radius;
    const copies = Math.max(1, Math.floor(around / length));
    const spread = around / (copies * length);
    // The angle that brings a word to the top.
    const top = member => {
      const [from, to] = spans.get(member);
      return -(from + to) / 2 / (length * copies) * 2 * Math.PI;
    };
    const direction = stop % 2 === 0 ? 1 : -1;
    let turn;
    if (stop === of[now]) {
      const from = now > list[0] ? top(now - 1) : top(now) + direction * 1.4;
      turn = from + (top(now) - from) * quart((clock - track.words[now].start) / 0.5);
    } else {
      const last = list.at(-1);
      turn = top(last) + direction * Math.max(0, clock - track.words[last].start) * 0.12;
    }
    if (spans.has(now)) {
      const [from, to] = spans.get(now);
      const pad = thick * 0.16 / radius;
      c.strokeStyle = accent();
      c.beginPath();
      c.arc(0, 0, radius, -Math.PI / 2 + turn + from * spread / radius - pad,
            -Math.PI / 2 + turn + to * spread / radius + pad);
      c.stroke();
    }
    c.fillStyle = '#fff';
    for (let copy = 0; copy < copies; copy += 1) {
      for (const item of run) {
        let alpha = shade;
        if (item.member === null) alpha = shade * 0.5;
        else if (stop === of[now]) {
          // Words still to come stay faint.
          alpha = item.member === now && copy === 0 ? 1 : item.member <= now ? 0.85 : 0.28;
        }
        c.save();
        c.rotate(turn + (copy * length + item.at) * spread / radius);
        c.translate(0, -radius);
        c.globalAlpha *= alpha;
        c.fillText(item.char, 0, 0);
        c.restore();
      }
    }
    c.restore();
  }
}
