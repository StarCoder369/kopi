// Lotus river: each word surfaces on its own lotus leaf, a line at a time floats off downstream, and
// a small pale frog hops along after the words. Translated from LotusRiver.swift.
import { LEAD } from '../core/timeline.js';
import { noise } from '../core/effects.js';
import { clamp, FONT, FONTS } from './common.js';

const rgb = (r, g, b, a = 1) => `rgba(${r}, ${g}, ${b}, ${a})`;
const PAPER = [236, 235, 217], SHALLOWS = [176, 205, 192], WATER = [119, 164, 153], DEEP = [63, 110, 103];
const INK = [38, 68, 62], GOLD = [190, 158, 88], CREAM = [244, 237, 214], BLOSSOM = [222, 160, 82];
const paint = (color, a = 1) => rgb(...color, a);
const ABOARD = 5, ROOM = 0.8, LEAVING = 0.3, HOP_EVERY = 0.75;

function path(c, points, close) {
  c.beginPath();
  points.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  if (close) c.closePath();
}

/** A lotus leaf: a round blade with a wavy gilded edge and veins fanning from an off-centre hub. */
function leaf(c, x, y, rx, squash, turn, fill, veins, seed) {
  c.save();
  c.translate(x, y);
  c.rotate(turn);
  c.scale(1, squash);
  const rim = angle => {
    const wave = 1 + 0.045 * Math.sin(angle * 7 + seed) + 0.025 * Math.sin(angle * 13 + seed * 3);
    return [Math.cos(angle) * rx * wave, Math.sin(angle) * rx * wave];
  };
  const blade = Array.from({ length: 72 }, (_, i) => rim(i / 72 * Math.PI * 2));
  path(c, blade, true);
  c.fillStyle = fill;
  c.fill();
  c.shadowColor = 'transparent';
  c.save();
  c.clip();
  c.fillStyle = paint(SHALLOWS, 0.2);
  c.beginPath();
  c.ellipse(-rx * 0.35, -rx * 0.5, rx * 0.85, rx * 0.75, 0, 0, Math.PI * 2);
  c.fill();
  const hub = [rx * 0.28 * Math.cos(seed), rx * 0.2 * Math.sin(seed * 2)];
  c.beginPath();
  for (let vein = 0; vein < veins; vein += 1) {
    const angle = vein / veins * Math.PI * 2 + seed * 0.4;
    const [ex, ey] = rim(angle);
    const bx = (hub[0] + ex) / 2 - (ey - hub[1]) * 0.08, by = (hub[1] + ey) / 2 + (ex - hub[0]) * 0.08;
    c.moveTo(...hub);
    c.quadraticCurveTo(bx, by, ex, ey);
    c.moveTo(bx * 0.45 + ex * 0.55, by * 0.45 + ey * 0.55);
    c.lineTo(...rim(angle + 0.16));
  }
  c.strokeStyle = paint(GOLD, 0.75);
  c.lineWidth = Math.max(0.7, rx * 0.006);
  c.stroke();
  c.restore();
  c.fillStyle = paint(GOLD);
  c.beginPath();
  c.arc(hub[0], hub[1], rx * 0.035, 0, Math.PI * 2);
  c.fill();
  path(c, blade, true);
  c.strokeStyle = paint(GOLD);
  c.lineWidth = Math.max(1, rx * 0.01);
  c.stroke();
  c.restore();
}

function flower(c, x, y, radius, turn) {
  c.save();
  c.translate(x, y);
  c.scale(1, 0.7);
  c.rotate(turn);
  for (let i = 0; i < 7; i += 1) {
    c.save();
    c.rotate(i / 7 * Math.PI * 2);
    c.beginPath();
    c.moveTo(0, 0);
    c.quadraticCurveTo(radius * 0.7, -radius * 0.75, radius * 1.5, 0);
    c.quadraticCurveTo(radius * 0.7, radius * 0.75, 0, 0);
    c.fillStyle = i % 2 === 0 ? paint(CREAM) : paint(BLOSSOM, 0.85);
    c.fill();
    c.strokeStyle = paint(GOLD);
    c.lineWidth = 0.8;
    c.stroke();
    c.restore();
  }
  c.fillStyle = paint(BLOSSOM);
  c.beginPath();
  c.arc(0, 0, radius * 0.3, 0, Math.PI * 2);
  c.fill();
  c.restore();
}

function frog(c, x, y, s, stretch) {
  c.save();
  c.translate(x, y);
  c.rotate(-0.3 * stretch);
  const part = () => {
    c.fillStyle = paint(CREAM);
    c.fill();
    c.strokeStyle = paint(INK, 0.75);
    c.lineWidth = Math.max(1, s * 0.07);
    c.stroke();
  };
  c.beginPath();
  c.moveTo(-s * 0.5, s * 0.1);
  c.quadraticCurveTo(-s * 1.5, -s * 0.35, -s * (1.15 + 0.7 * stretch), s * (0.5 + 0.35 * stretch));
  c.quadraticCurveTo(-s * 0.8, s * 0.85, -s * 0.15, s * 0.62);
  c.closePath();
  part();
  c.beginPath();
  c.moveTo(-s * 1.05, s * 0.35);
  c.bezierCurveTo(-s * 0.95, -s * 0.3, -s * 0.15, -s * 0.55, s * 0.55, -s * 0.68);
  c.bezierCurveTo(s * 0.95, -s * 0.85, s * 1.25, -s * 0.55, s * 1.35, -s * 0.18);
  c.bezierCurveTo(s, s * 0.55, -s * 0.35, s * 0.75, -s * 1.05, s * 0.35);
  c.closePath();
  part();
  c.beginPath();
  c.moveTo(s * 0.45, s * 0.22);
  c.quadraticCurveTo(s * 0.65, s * 0.65, s * 1.2, s * 0.7);
  c.lineTo(s * 0.75, s * 0.72);
  c.quadraticCurveTo(s * 0.35, s * 0.65, s * 0.15, s * 0.35);
  c.closePath();
  part();
  c.beginPath();
  c.arc(s * 0.74, -s * 0.53, s * 0.22, 0, Math.PI * 2);
  part();
  c.fillStyle = paint(INK);
  c.beginPath();
  c.arc(s * 0.74, -s * 0.53, s * 0.12, 0, Math.PI * 2);
  c.fill();
  c.fillStyle = '#fff';
  c.fillRect(s * 0.72, -s * 0.64, s * 0.08, s * 0.08);
  c.restore();
}

export function river(c, frame) {
  const { width, height, onDesktop, time, track } = frame;
  if (!onDesktop) { painting(c, frame); return; }
  // Over the desktop the painting is a framed picture, leaving the rest of the screen in use.
  const w = Math.min(width * 0.62, height * 1.35), h = Math.min(height * 0.66, w * 0.64);
  c.save();
  c.translate((width - w) / 2, (height - h) / 2);
  c.beginPath();
  c.roundRect(0, 0, w, h, h * 0.045);
  c.shadowColor = 'rgba(0, 0, 0, .5)';
  c.shadowBlur = h * 0.08;
  c.shadowOffsetY = h * 0.03;
  c.fillStyle = paint(PAPER);
  c.fill();
  c.shadowColor = 'transparent';
  c.clip();
  painting(c, { ...frame, width: w, height: h });
  c.restore();
}

function painting(c, { track, time, width: w, height: h, punch, beat = 0, onDesktop }) {
  const clock = time + LEAD;
  const unit = Math.min(w, h * 1.6) / 100;
  const middle = x => h * (0.56 + 0.085 * Math.sin(x / w * 4.6 + 0.7) + 0.03 * Math.sin(x / w * 10.5));
  const halfAt = x => h * (0.27 + 0.045 * Math.sin(x / w * 3.1 + 2.2));

  // Paper and water.
  const ground = c.createLinearGradient(0, 0, w * 0.4, h);
  ground.addColorStop(0, paint(PAPER));
  ground.addColorStop(1, rgb(214, 220, 199));
  c.fillStyle = ground;
  c.fillRect(0, 0, w, h);
  c.fillStyle = paint(GOLD, 0.22);
  for (let i = 0; i < 420; i += 1) {
    const r = 0.6 + 1.4 * noise(i * 3);
    c.fillRect(w * noise(i * 5 + 1), h * noise(i * 7 + 2), r * (1 + 2 * noise(i)), r);
  }
  for (const [spread, color, ragged] of [[1.12, paint(SHALLOWS, 0.75), 0.034], [0.96, paint(WATER), 0.022],
                                         [0.55, paint(DEEP, 0.42), 0.05]]) {
    const top = [], bottom = [];
    for (let step = 0; step <= 90; step += 1) {
      const x = w * (step / 90 * 1.1 - 0.05);
      const wobble = h * ragged * 0.7 * Math.sin(step * 0.55 + spread * 9) * Math.sin(step * 0.21 + spread);
      top.push([x, middle(x) - halfAt(x) * spread + wobble]);
      bottom.push([x, middle(x) + halfAt(x) * spread - wobble * 0.7]);
    }
    path(c, [...top, ...bottom.reverse()], true);
    c.fillStyle = color;
    c.fill();
    if (spread > 1) {
      c.strokeStyle = paint(GOLD, 0.85);
      c.lineWidth = 1.4;
      for (const edge of [top, bottom]) { path(c, edge); c.stroke(); }
    }
  }
  // Fine lines of current.
  c.lineCap = 'round';
  for (let i = 0; i < 34; i += 1) {
    const lane = noise(i * 11 + 3) * 1.8 - 0.9, length = w * (0.08 + 0.2 * noise(i * 13));
    const speed = unit * (1.1 + 1.6 * noise(i * 17)) * (0.7 + 0.5 * punch), span = w * 1.4;
    let start = w * 1.2 - (time * speed + noise(i * 19) * span) % span;
    if (start < -w * 0.2) start += span;
    const points = Array.from({ length: 19 }, (_, step) => {
      const x = start + length * step / 18;
      return [x, middle(x) + halfAt(x) * lane + unit * 0.7 * Math.sin(x / unit * 0.22 + i)];
    });
    path(c, points);
    c.strokeStyle = i % 3 === 0 ? paint(GOLD, 0.6) : paint(PAPER, 0.4);
    c.lineWidth = i % 3 === 0 ? 1.1 : 1.6;
    c.stroke();
  }
  // Leaves and blossoms carried along.
  for (let i = 0; i < 9; i += 1) {
    const speed = unit * (1.5 + 1.3 * noise(i * 23 + 5)), span = w * 1.5;
    let x = w * 1.25 - (time * speed + noise(i * 29) * span) % span;
    if (x < -w * 0.25) x += span;
    const y = middle(x) + halfAt(x) * (i % 2 === 0 ? -1 : 1) * (0.55 + 0.35 * noise(i * 31));
    const turn = time * 0.36 * (noise(i) - 0.5) + i;
    if (i % 3 === 0) flower(c, x, y, unit * 1.5, turn);
    else leaf(c, x, y, unit * (2 + 2.4 * noise(i * 37)), 0.62, turn, paint(DEEP, 0.55), 9, i);
  }

  // The river is there from the first moment; words surface on it once sung.
  const words = () => {
    // The words: a line, split if it is too long for the river.
    const size = unit * 4.3;
    const font = FONT === FONTS.system[1] ? FONTS.serif[1] : FONT;
    c.letterSpacing = '0px';
    c.font = `600 ${size}px ${font}`;
    const padWidth = word => Math.max(unit * 12, c.measureText(word.text).width + unit * 5);
    const rafts = line => {
      let first = track.bubbles.slice(0, line).reduce((sum, b) => sum + b.words.length, 0);
      const result = [];
      let group = [], taken = 0;
      for (const word of track.bubbles[line].words) {
        const wide = padWidth(word) * 0.94;
        if (group.length && (group.length === ABOARD || taken + wide > w * ROOM)) {
          result.push({ words: group, first });
          first += group.length;
          group = [];
          taken = 0;
        }
        group.push(word);
        taken += wide;
      }
      if (group.length) result.push({ words: group, first });
      return result;
    };
    let line = track.bubbles.length - 1;
    while (line >= 0 && track.bubbles[line].words[0].start > clock) line -= 1;
    if (line < 0) return;
    const here = rafts(line);
    let place = here.length - 1;
    while (place >= 0 && here[place].words[0].start > clock) place -= 1;
    if (place < 0) return;
    const raft = here[place];
    const before = place > 0 ? here[place - 1] : line > 0 ? rafts(line - 1).at(-1) : null;

    const float = (group, strength, carried) => {
      c.font = `600 ${size}px ${font}`;
      const widths = group.words.map(padWidth);
      const total = widths.reduce((sum, v) => sum + v * 0.94, 0);
      const drift = Math.min(unit * 7, Math.max(0, clock - group.words[0].start) * unit * 0.6);
      let x = w * 0.5 - total / 2 - drift - carried;
      return group.words.map((word, offset) => {
        const index = group.first + offset, centre = x + widths[offset] * 0.47;
        x += widths[offset] * 0.94;
        const y = middle(centre) + Math.sin(time * 0.9 + index * 1.7) * unit * 0.6 + (offset % 2 === 0 ? -1 : 1) * unit * 3.2;
        const age = clock - word.start;
        if (age < 0 || strength <= 0) return { x: centre, y };
        const arrive = 1 - (1 - Math.min(1, age / 0.6)) ** 3;
        const current = offset + 1 === group.words.length || group.words[offset + 1].start > clock;
        c.save();
        c.globalAlpha *= Math.min(1, age / 0.3) * strength;
        const wide = widths[offset] / 2 * (0.9 + 0.1 * arrive) * (current ? 1.06 + 0.03 * beat : 0.94);
        for (let ring = 0; age < 1.6 && ring < 2; ring += 1) {
          const spread = age - ring * 0.3;
          if (spread <= 0) continue;
          const r = wide * (1 + spread * 0.5);
          c.strokeStyle = paint(PAPER, Math.max(0, 0.6 - spread * 0.4));
          c.lineWidth = 1.5;
          c.beginPath();
          c.ellipse(centre, y, r, r * 0.4, 0, 0, Math.PI * 2);
          c.stroke();
        }
        c.shadowColor = paint(INK, 0.45);
        c.shadowBlur = unit * 1.4;
        c.shadowOffsetY = unit;
        const slope = Math.atan2(middle(centre + 8) - middle(centre - 8), 16);
        leaf(c, centre, y, wide, Math.min(0.62, size * 1.15 / wide), slope * 0.6 + Math.sin(time * 0.4 + index) * 0.04,
             current ? paint(DEEP) : paint(DEEP, 0.82), 15, index);
        c.shadowColor = paint(INK, 0.9);
        c.shadowBlur = 4;
        c.shadowOffsetY = 1;
        if (!current) c.globalAlpha *= 0.85;
        c.font = `600 ${size}px ${font}`;
        c.textAlign = 'center';
        c.textBaseline = 'middle';
        c.fillStyle = paint(CREAM);
        c.fillText(word.text, centre, y + (1 - arrive) * unit * 1.2);
        c.restore();
        return { x: centre, y };
      });
    };
    const since = clock - raft.words[0].start;
    if (before && since < LEAVING) {
      const p = Math.max(0, since / LEAVING);
      float(before, (1 - p) ** 2, w * 0.1 * p);
    }
    const spots = float(raft, clamp(since / LEAVING), 0);

    // The frog passes over words that come faster than it can jump.
    const hops = [];
    raft.words.forEach((word, offset) => {
      if (word.start > clock || (hops.length && word.start - hops.at(-1).at < HOP_EVERY)) return;
      hops.push({ word: offset, at: word.start });
    });
    const hop = hops.at(-1);
    if (hop) {
      const perch = p => ({ x: p.x + unit * 2, y: p.y - unit * 5.4 });
      const to = perch(spots[hop.word]);
      const from = hops.length > 1 ? perch(spots[hops.at(-2).word]) : { x: to.x - unit * 9, y: to.y };
      const p = clamp((clock - hop.at) / 0.55), eased = p * p * (3 - 2 * p);
      frog(c, from.x + (to.x - from.x) * eased, from.y + (to.y - from.y) * eased - Math.sin(eased * Math.PI) * unit * 6,
           unit * 2.5, Math.sin(eased * Math.PI));
    }
  };
  words();

  // Great leaves leaning in from the corners.
  const sway = Math.sin(time * 0.35) * 0.035;
  leaf(c, w, 0, unit * 22, 0.82, 0.3 + sway, paint(WATER, 0.93), 26, 5);
  leaf(c, w * 0.9, -h * 0.06, unit * 13, 0.75, -0.5 - sway, paint(DEEP, 0.9), 20, 11);
  leaf(c, w * 0.02, h * 1.04, unit * 23, 0.74, -0.2 - sway, paint(SHALLOWS, 0.7), 28, 2);
  leaf(c, -w * 0.02, h * 0.99, unit * 12, 0.7, 0.5 + sway, paint(DEEP, 0.9), 18, 8);
  flower(c, w * 0.84, h * 0.15, unit * 2.6, sway * 4);

  // The seal: the name in katakana, written downward.
  // Lower in the app window, clear of the style's name.
  const box = { x: unit * 4, y: onDesktop ? unit * 5 : Math.max(unit * 5, 84), w: unit * 4.6, h: unit * 10.4 };
  c.strokeStyle = paint(GOLD);
  c.lineWidth = unit * 0.35;
  c.beginPath();
  c.roundRect(box.x, box.y, box.w, box.h, unit * 0.8);
  c.stroke();
  c.font = `600 ${unit * 2.9}px "Yu Mincho", "MS Mincho", "Hiragino Mincho ProN", serif`;
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  c.fillStyle = paint(GOLD);
  ['コ', 'ピ', 'ー'].forEach((char, i) => {
    c.save();
    c.translate(box.x + box.w / 2, box.y + box.h * (0.2 + 0.3 * i));
    if (char === 'ー') c.rotate(Math.PI / 2);
    c.fillText(char, 0, 0);
    c.restore();
  });
}
