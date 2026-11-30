// Fly-through: the camera flies through thick lettering while shapes tumble past. Translated from
// Flight.swift and FlightView.swift; turned words are drawn narrowed rather than in true 3D.
import { LEAD, lastStarted } from '../core/timeline.js';
import { noise } from '../core/effects.js';
import { clamp, hsl, withEffect, FONT } from './common.js';
import { solidWord } from './orbit.js';

const ROUND = ['right', 'drop', 'deeper', 'drop', 'left', 'deeper'];
const STRIDE = { right: [14, 0, 1.5], left: [-14, 0, 1.5], drop: [0, 13, 0], deeper: [1.5, 0, 13] };
const DISTANCE = 8, SHORTEST = 0.34;
const move = index => ROUND[Math.max(0, index - 1) % ROUND.length];
const mix = (a, b, t) => a + (b - a) * t;
const mixPoint = (a, b, t) => [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)];

export function station(index) {
  const count = Math.max(0, index), whole = Math.floor(count / ROUND.length);
  const point = [0, 0, 0];
  ROUND.forEach((step, position) => {
    const times = whole + (position < count % ROUND.length ? 1 : 0);
    for (let k = 0; k < 3; k += 1) point[k] += STRIDE[step][k] * times;
  });
  const turned = count > 0 && move(count) === 'deeper';
  return { point, yaw: (turned ? 0.24 : 0.07) * Math.sin(count * 1.7), pitch: 0.06 * Math.sin(count * 0.91 + 2) };
}

/** The camera sets off this long before a phrase is sung. */
export const AHEAD = 0.3;

/** How long a move takes: unhurried on calm songs, quicker on intense ones. */
export const travelTime = energy => 1.35 - 0.35 * energy;

/** A long, soft start and a long, soft landing. */
export function ease(t) {
  const p = clamp(t);
  return p * p * p * p * (35 + p * (-84 + p * (70 - 20 * p)));
}

export function arrivals(starts, lag) {
  let last = -Infinity;
  return starts.map(start => (last = Math.max(start + lag, last + SHORTEST)));
}

function pose(index, time, energy) {
  const at = station(index), amount = 0.3 + 0.7 * energy;
  return { target: at.point, yaw: at.yaw + 0.26 * amount * Math.sin(time * 0.5),
           pitch: at.pitch + 0.14 * amount * Math.sin(time * 0.37 + 1.3),
           roll: 0.07 * amount * Math.sin(time * 0.31 + 0.4), range: DISTANCE + 0.8 * amount * Math.sin(time * 0.43 + 2) };
}

/** One continuous path: it waits near a word, sets off just in time and keeps drifting. */
export function camera(time, list, travel, energy) {
  const departure = i => Math.max(i > 0 ? list[i - 1] : -Infinity, list[i] - travel);
  let low = 0, high = list.length;
  while (low < high) {
    const middle = (low + high) >> 1;
    if (departure(middle) <= time) low = middle + 1;
    else high = middle;
  }
  const index = Math.max(0, low - 1);
  const begin = departure(index), length = Math.max(0.001, list[index] - begin);
  const eased = ease((time - begin) / length);
  const push = i => Math.min(1.1, Math.max(0, time - list[i]) * 0.4) * (0.4 + 0.6 * energy);
  const to = pose(index, time, energy);
  to.range -= push(index);
  const from = pose(Math.max(0, index - 1), time, energy);
  from.range += index === 0 ? 9 : -push(index - 1);
  const arc = Math.sin(eased * Math.PI) ** 2;
  const side = Math.max(-1, Math.min(1, (to.target[0] - from.target[0]) / 12));
  const down = Math.max(-1, Math.min(1, (to.target[1] - from.target[1]) / 12));
  return { target: mixPoint(from.target, to.target, eased),
           yaw: mix(from.yaw, to.yaw, eased) + arc * side * (0.18 + 0.14 * energy),
           pitch: mix(from.pitch, to.pitch, eased) + arc * down * (0.12 + 0.1 * energy),
           roll: mix(from.roll, to.roll, eased) - arc * side * (0.03 + 0.07 * energy),
           range: mix(from.range, to.range, eased) + arc * (2.5 + 2 * energy) };
}

/** Screen position in half view heights from the centre, and size. Null behind the camera. */
export function project(point, cam) {
  const { target, yaw, pitch, roll, range } = cam;
  const dx = point[0] - (target[0] - Math.sin(yaw) * Math.cos(pitch) * range);
  const dy = point[1] - (target[1] - Math.sin(pitch) * range);
  const dz = point[2] - (target[2] - Math.cos(yaw) * Math.cos(pitch) * range);
  const x = dx * Math.cos(yaw) - dz * Math.sin(yaw);
  const ahead = dx * Math.sin(yaw) + dz * Math.cos(yaw);
  const y = dy * Math.cos(pitch) - ahead * Math.sin(pitch);
  const z = dy * Math.sin(pitch) + ahead * Math.cos(pitch);
  if (z <= 0.6) return null;
  const scale = DISTANCE / z, fx = x * scale / 5, fy = y * scale / 5;
  return { x: fx * Math.cos(roll) - fy * Math.sin(roll), y: fx * Math.sin(roll) + fy * Math.cos(roll), scale, depth: z };
}

const EDGES = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]];

export function flight(c, { track, time, width, height, hue, punch, effects }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const { of, times, members } = track.stops;
  const travel = travelTime(punch);
  const list = arrivals(times, travel - AHEAD);
  const cam = camera(clock, list, travel, punch);
  const half = Math.min(height / 2, width / 3), cx = width / 2, cy = height / 2;
  const current = of[now];
  const screen = p => {
    const at = project(p, cam);
    return at && { x: cx + at.x * half, y: cy + at.y * half, scale: at.scale, depth: at.depth };
  };

  // Specks on a loose lattice all around, near ones sliding past faster than far ones.
  const cell = 6, base = cam.target.map(v => Math.round(v / cell));
  for (let ix = base[0] - 5; ix <= base[0] + 5; ix += 1) {
    for (let iy = base[1] - 4; iy <= base[1] + 4; iy += 1) {
      for (let iz = base[2]; iz <= base[2] + 5; iz += 1) {
        const seed = ix * 73 + iy * 179 + iz * 283;
        const p = [ix * cell + 4 * (noise(seed) - 0.5), iy * cell + 4 * (noise(seed + 1) - 0.5),
                   iz * cell + 4 * (noise(seed + 2) - 0.5)];
        const edge = clamp((28 - Math.abs(p[0] - cam.target[0])) / 8) * clamp((22 - Math.abs(p[1] - cam.target[1])) / 7)
          * clamp((30 - (p[2] - cam.target[2])) / 10) * clamp((p[2] - cam.target[2] + 1) / 4);
        const at = edge > 0.05 && screen(p);
        if (!at) continue;
        const r = Math.min(4, 1.7 * at.scale);
        c.fillStyle = `rgba(255, 255, 255, ${0.14 + 0.39 * edge})`;
        c.fillRect(at.x - r, at.y - r, r * 2, r * 2);
      }
    }
  }
  // Tumbling cubes scattered around the route.
  for (let slot = current - 2; slot < current + 5; slot += 1) {
    for (let copy = 0; copy < 2; copy += 1) {
      const key = slot * 2 + copy;
      const a = noise(key * 7 + 1), b = noise(key * 13 + 2), d = noise(key * 29 + 3);
      const path = station(Math.max(0, slot)).point;
      const angle = a * 6.28, away = 7 + b * 9;
      const middle = [path[0] + Math.cos(angle) * away, path[1] + Math.sin(angle) * away * 0.7, path[2] + (d - 0.5) * 9];
      const r = 0.45 + d * 1.1, spin = time * (0.4 + a) * (0.4 + punch) + b * 6;
      const corners = Array.from({ length: 8 }, (_, i) => {
        const x = i & 1 ? r : -r, y = i & 2 ? r : -r, z = i & 4 ? r : -r;
        const rx = x * Math.cos(spin) - z * Math.sin(spin), rz = x * Math.sin(spin) + z * Math.cos(spin);
        const ry = y * Math.cos(spin * 0.7) - rz * Math.sin(spin * 0.7);
        const rz2 = y * Math.sin(spin * 0.7) + rz * Math.cos(spin * 0.7);
        return screen([middle[0] + rx, middle[1] + ry, middle[2] + rz2]);
      });
      c.lineWidth = 1.6;
      for (const [i, j] of EDGES) {
        const from = corners[i], to = corners[j];
        if (!from || !to) continue;
        const near = clamp(1.3 - Math.min(from.depth, to.depth) / 40);
        c.strokeStyle = key % 3 === 0 ? `rgba(255, 255, 255, ${near * 0.8})` : hsl(hue, 90, 66, near * 0.8);
        c.beginPath();
        c.moveTo(from.x, from.y);
        c.lineTo(to.x, to.y);
        c.stroke();
      }
    }
  }

  const weight = i => Math.max(0.45, Math.min(1.45, 4.8 / Math.max(3.3, track.words[i].text.length)));
  const first = Math.max(0, of.findIndex(stop => stop >= current - 2));
  for (let index = first; index <= now; index += 1) {
    const stop = of[index], group = members[stop], word = track.words[index];
    const left = stop + 1 < times.length ? clock - times[stop + 1] : -1;
    const flown = clamp((clock - times[stop]) / Math.max(0.05, list[stop] - times[stop]));
    const at = station(stop);
    const total = group.reduce((sum, i) => sum + weight(i) * 2.5, 0), fit = Math.min(1, 5.6 / Math.max(0.1, total));
    const above = group.filter(i => i < index).reduce((sum, i) => sum + weight(i) * 2.5, 0);
    const rank = index - group[0];
    const age = clock - word.start, p = clamp(age / (0.68 - 0.2 * punch));
    const rest = -(1.8 * (p - 1) ** 3 + 0.8 * (p - 1) ** 2);
    const entry = (index + stop) % 4, carrier = rank === 0 && stop > 0;
    const slide = carrier ? 0 : entry === 0 ? -3.5 * rest : entry === 2 ? 3.5 * rest : 0;
    const rise = !carrier && entry === 1 ? 2 * rest : 0;
    const grow = !carrier && entry === 3 ? 1 + 0.8 * rest : 1;
    const stagger = group.length > 1 ? (rank % 2 === 0 ? -0.35 : 0.35) : 0;
    const across = (stagger + slide) * fit;
    let spot = [at.point[0] + Math.cos(at.yaw) * across,
                at.point[1] + (above + weight(index) * 1.25 - total / 2 + rise) * fit,
                at.point[2] - Math.sin(at.yaw) * across];
    // The first word of a phrase travels ahead of the camera to its new place.
    if (carrier && flown < 1) {
      const how = move(stop), from = station(stop - 1).point, ahead = Math.min(1, flown * 1.12);
      let progress = ease(ahead);
      if (how === 'drop') {
        const fall = Math.min(1, ahead / 0.78);
        progress = ahead < 0.78 ? fall * fall * (2 - fall * fall) : 1 - 0.035 * Math.sin((ahead - 0.78) / 0.22 * Math.PI);
      }
      const start = [from[0] + (how === 'right' ? 4.5 : how === 'left' ? -4.5 : 0),
                     from[1] + (how === 'drop' ? 4.4 : how === 'deeper' ? 3.6 : 0),
                     from[2] - (how === 'deeper' ? 2 : 0)];
      spot = mixPoint(start, spot, progress);
    }
    const shown = screen(spot);
    if (!shown) continue;
    const size = half * 0.5 * Math.min(3.2, shown.scale) * weight(index) * fit;
    const gone = Math.max(0, left);
    const fade = Math.max(0, 1 - gone / 1.5) * (gone > 0 ? Math.max(0, 1 - Math.max(0, shown.scale - 1.1) * 0.9) : 1);
    const alpha = Math.min(1, p * 2.5) * (1 - 0.6 * Math.min(1, gone / 0.25)) * fade;
    const turn = Math.max(-1.3, Math.min(1.3, at.yaw - cam.yaw));
    c.save();
    c.translate(shown.x, shown.y);
    c.rotate(cam.roll);
    c.scale(grow * Math.cos(turn * 0.7), grow);
    const paint = () => {
      // Every other phrase has a slab of color behind its longest word.
      const longest = group.reduce((a, b) => (track.words[b].text.length > track.words[a].text.length ? b : a));
      if (index === longest && stop % 2 !== 0) {
        c.font = `800 ${size}px ${FONT}`;
        const wide = c.measureText(word.text).width + size * 0.3;
        c.fillStyle = hsl(hue, 90, 60, 0.55 * alpha);
        c.fillRect(-wide / 2, -size * 0.6, wide * (1 - (1 - clamp((age - 0.08) / 0.35)) ** 3), size * 1.2);
      }
      solidWord(c, word.text, size, '#fff', hsl(hue, 75, 45), 0, 0,
                { x: Math.sin(turn) * size * 0.02, y: size * 0.012 }, 4, 1, alpha);
    };
    if (effects && index === now) withEffect(c, word, age, size * 0.4, punch, paint);
    else paint();
    c.restore();
  }
}
