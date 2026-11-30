// The built-in maps: streets, parks and water around each place, drawn in kopi's own colors with a
// gentle tilt. The data is © OpenStreetMap contributors (see maps/LICENSE.txt).
import { MAP_FILES } from './place-list.js';

export const CREDIT = '© OpenStreetMap contributors';

const THEMES = {
  dark: { ground: '#16191f', park: '#172821', water: '#0d1a2b', coast: '#27466b', casing: '#101216',
          roads: ['#2a2f39', '#353b47', '#4a5160', '#4a5160', '#555d6e'], haze: '22, 25, 31' },
  light: { ground: '#eceae4', park: '#cfe5c4', water: '#a9cdea', coast: '#8cb8dd', casing: '#d8d5cc',
           roads: ['#f8f7f3', '#ffffff', '#ffffff', '#ffffff', '#fff3cf'], haze: '236, 234, 228' },
};
export const themeOf = name => THEMES[name] ?? THEMES.dark;

/** Road widths in metres, by class from small to large. */
const WIDTHS = [3.5, 8, 13, 16, 20];
const KEPT = 4;
const RETRY = 30_000;

const pairs = (flat, from = 0) => {
  const points = [];
  for (let i = from; i + 1 < flat.length; i += 2) points.push([flat[i], flat[i + 1]]);
  return points;
};
const shape = points => {
  const xs = points.map(p => p[0]), ys = points.map(p => p[1]);
  return { points, box: [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)] };
};

/** A stored map made ready to draw. */
export function ready(data) {
  const route = pairs(data.route);
  const lengths = route.slice(1).map((p, i) => Math.hypot(p[0] - route[i][0], p[1] - route[i][1]));
  return {
    name: data.name, route, lengths, total: Math.max(1, lengths.reduce((a, b) => a + b, 0)),
    roads: data.roads.map(road => ({ kind: road[0], ...shape(pairs(road, 1)) })),
    parks: data.parks.map(a => shape(pairs(a))), water: data.water.map(a => shape(pairs(a))),
    coast: data.coast.map(a => shape(pairs(a))),
  };
}

const held = new Map();
const download = async url => {
  const reply = await fetch(url);
  if (!reply.ok) throw new Error(`${reply.status}`);
  return reply.json();
};

/** The map for a place once it is read, or null until then. */
export function mapFor(name, read = download) {
  const entry = held.get(name);
  if (entry && !(entry.failed && Date.now() - entry.failed > RETRY)) return entry.map ?? null;
  const file = MAP_FILES[name];
  if (!file) return null;
  held.set(name, {});
  // Only a few stay in memory.
  while (held.size > KEPT) held.delete(held.keys().next().value);
  read(new URL(`../maps/${file}.json`, import.meta.url))
    .then(data => held.set(name, { map: ready(data) }))
    .catch(() => held.set(name, { failed: Date.now() }));
  return null;
}

/** The point a fraction of the way along the route. */
export function along(map, fraction) {
  let left = Math.min(1, Math.max(0, fraction)) * map.total;
  for (let i = 0; i < map.lengths.length; i += 1) {
    const length = map.lengths[i];
    if (left <= length && length > 0) {
      const a = map.route[i], b = map.route[i + 1], t = left / length;
      return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
    }
    left -= length;
  }
  return map.route.at(-1) ?? [0, 0];
}

/** The route up to a fraction of its length. */
export function walked(map, fraction) {
  const end = along(map, fraction), points = [];
  let left = Math.min(1, Math.max(0, fraction)) * map.total;
  for (let i = 0; i < map.route.length && left >= 0; i += 1) {
    points.push(map.route[i]);
    left -= map.lengths[i] ?? Infinity;
  }
  points.push(end);
  return points;
}

/** Looking north over `focus`, which lands `anchor` of the way down. `span` metres fit across. */
export function camera({ width, height, focus, span, anchor = 0.6 }) {
  const scale = width / span, k = span * 0.62;
  const lens = d => k / Math.max(k * 0.4, k + d * 0.55);
  const to = ([x, y]) => {
    const d = y - focus[1], f = lens(d);
    return [width / 2 + (x - focus[0]) * scale * f, height * anchor - d * scale * 0.7 * f];
  };
  return { to, scale, size: y => lens(y - focus[1]), focus, span };
}

export function line(c, view, points, color, width) {
  c.strokeStyle = color;
  c.lineWidth = width;
  c.lineJoin = c.lineCap = 'round';
  c.beginPath();
  points.forEach((p, i) => (i ? c.lineTo(...view.to(p)) : c.moveTo(...view.to(p))));
  c.stroke();
}

/** The ground of a map: everything but the route. Without a map, just the ground color. */
export function ground(c, view, map, { width, height, theme }) {
  c.fillStyle = theme.ground;
  c.fillRect(0, 0, width, height);
  if (!map) return;
  const [fx, fy] = view.focus, span = view.span;
  const seen = ({ box }) => box[2] > fx - span * 1.5 && box[0] < fx + span * 1.5
    && box[3] > fy - span * 0.9 && box[1] < fy + span * 2.2;
  const trace = ({ points }) => points.forEach((p, i) => (i ? c.lineTo(...view.to(p)) : c.moveTo(...view.to(p))));
  for (const [areas, color] of [[map.parks, theme.park], [map.water, theme.water]]) {
    c.fillStyle = color;
    for (const area of areas.filter(seen)) { c.beginPath(); trace(area); c.closePath(); c.fill(); }
  }
  for (const shore of map.coast.filter(seen)) line(c, view, shore.points, theme.coast, 3);
  // Roads of one kind at one distance are one stroke, which keeps drawing quick.
  const groups = new Map();
  for (const road of map.roads.filter(seen)) {
    const depth = Math.round(view.size((road.box[1] + road.box[3]) / 2) * 6) / 6;
    const key = `${road.kind} ${depth}`;
    if (!groups.has(key)) groups.set(key, { kind: road.kind, depth, roads: [] });
    groups.get(key).roads.push(road);
  }
  const order = [...groups.values()].sort((a, b) => a.kind - b.kind);
  c.lineJoin = c.lineCap = 'round';
  for (const casing of [true, false]) {
    for (const { kind, depth, roads } of order) {
      c.strokeStyle = casing ? theme.casing : theme.roads[kind];
      c.lineWidth = Math.max(0.6, WIDTHS[kind] * view.scale * depth) + (casing ? 2 : 0);
      c.beginPath();
      roads.forEach(trace);
      c.stroke();
    }
  }
}

const BLUE = '51, 143, 255';

/** The walked part of the route, the pin at its end, and the walker with a soft halo. */
export function trip(c, view, map, fraction, unit) {
  line(c, view, map.route, `rgba(${BLUE}, .35)`, unit * 0.9);
  const done = walked(map, fraction);
  line(c, view, done, '#08459e', unit * 1.5);
  line(c, view, done, `rgb(${BLUE})`, unit * 0.95);
  const dot = (x, y, r, color) => { c.fillStyle = color; c.beginPath(); c.arc(x, y, r, 0, Math.PI * 2); c.fill(); };
  const [px, py] = view.to(map.route.at(-1));
  c.fillStyle = '#fff';
  c.fillRect(px - unit * 0.15, py - unit * 2.4, unit * 0.3, unit * 2.4);
  dot(px, py - unit * 2.8, unit, '#ff3b30');
  dot(px, py - unit * 2.8, unit * 0.38, '#fff');
  const [x, y] = view.to(along(map, fraction));
  c.save();
  c.translate(x, y);
  c.scale(1, 0.72);
  const reach = unit * 5.6;
  const glow = c.createRadialGradient(0, 0, 0, 0, 0, reach);
  glow.addColorStop(0.18, `rgba(${BLUE}, .5)`);
  glow.addColorStop(0.72, `rgba(${BLUE}, .22)`);
  glow.addColorStop(1, `rgba(${BLUE}, 0)`);
  dot(0, 0, reach, glow);
  c.strokeStyle = `rgba(${BLUE}, .45)`;
  c.lineWidth = Math.max(1, unit * 0.14);
  c.beginPath();
  c.arc(0, 0, reach * 0.62, 0, Math.PI * 2);
  c.stroke();
  c.restore();
  c.save();
  c.shadowColor = 'rgba(0, 0, 0, .35)';
  c.shadowBlur = unit;
  dot(x, y, unit * 1.35, '#fff');
  c.restore();
  dot(x, y, unit * 0.95, `rgb(${BLUE})`);
}
