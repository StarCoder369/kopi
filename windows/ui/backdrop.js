// Light and depth behind the styles. Translated from the Mac app's Backdrop.swift.
import { noise } from './core/effects.js';
import { hsl } from './styles/common.js';

let grainTile = null;

/** Fine noise that keeps smooth color from looking flat or banded. */
function grain(c) {
  if (!grainTile) {
    grainTile = new OffscreenCanvas(256, 256);
    const g = grainTile.getContext('2d');
    const data = g.createImageData(256, 256);
    let state = 0x2545f491;
    for (let at = 0; at < data.data.length; at += 4) {
      state ^= state << 13; state ^= state >>> 17; state ^= state << 5;
      const level = 64 + (state >>> 0) % 128;
      data.data.set([level, level, level, 255], at);
    }
    g.putImageData(data, 0, 0);
  }
  return c.createPattern(grainTile, 'repeat');
}

const made = new Map();
let washes = new WeakMap();

/** Paints the lit scene once per size and style, since blurring is slow. */
function scene(width, height, [base, middle, key = middle]) {
  const w = Math.max(2, Math.round(width / 2)), h = Math.max(2, Math.round(height / 2));
  const name = `${w}x${h} ${base} ${middle} ${key}`;
  if (made.has(name)) return made.get(name);
  const canvas = new OffscreenCanvas(w, h);
  const c = canvas.getContext('2d');
  c.fillStyle = base;
  c.fillRect(0, 0, w, h);
  const light = (x, y, rx, ry, color, alpha, angle, blur, mode = 'lighter') => {
    c.save();
    c.filter = `blur(${blur * w}px)`;
    c.globalAlpha = alpha;
    c.globalCompositeOperation = mode;
    c.translate(x * w, y * h);
    c.rotate(angle * Math.PI / 180);
    c.fillStyle = color;
    c.beginPath();
    c.ellipse(0, 0, rx * w, ry * h, 0, 0, Math.PI * 2);
    c.fill();
    c.restore();
  };
  light(0.18, 0.05, 0.42, 0.34, middle, 0.45, 0, 0.09);            // Far: a wide, faint wash.
  light(0.72, 0.36, 0.52, 0.14, middle, 0.85, -14, 0.06);          // Middle: a slanted beam.
  light(0.88, 0.30, 0.22, 0.10, key, 0.55, -18, 0.045);            // Near: the key light.
  light(0.96, 0.26, 0.08, 0.04, '#fff', 0.28, -18, 0.025);
  light(0.30, 0.90, 0.60, 0.35, '#000', 0.75, 0, 0.08, 'source-over'); // Shadow, lower left.
  const edge = c.createRadialGradient(w / 2, h * 0.4, Math.min(w, h) * 0.35, w / 2, h * 0.4, Math.max(w, h) * 0.75);
  edge.addColorStop(0, 'rgba(0, 0, 0, 0)');
  edge.addColorStop(1, 'rgba(0, 0, 0, .55)');
  c.fillStyle = edge;
  c.fillRect(0, 0, w, h);
  c.globalCompositeOperation = 'overlay';
  c.globalAlpha = 0.22;
  c.fillStyle = grain(c);
  c.fillRect(0, 0, w, h);
  if (made.size > 14) made.clear();
  made.set(name, canvas);
  return canvas;
}

/** The app window's background: the style's light, washed with the album cover's colors. */
export function backdrop(c, { width, height, colors, cover, time }) {
  c.drawImage(scene(width, height, colors), 0, 0, width, height);
  if (!cover) return;
  let small = washes.get(cover);
  if (!small) {
    // A cover a few points wide, stretched, blurs itself for free.
    small = new OffscreenCanvas(6, 6);
    small.getContext('2d').drawImage(cover, 0, 0, 6, 6);
    washes.set(cover, small);
  }
  const reach = Math.max(width, height) * 1.5;
  c.save();
  c.globalAlpha = 0.34;
  c.imageSmoothingQuality = 'high';
  c.translate(width / 2, height / 2);
  c.rotate(time * 0.04);
  c.drawImage(small, -reach / 2, -reach / 2, reach, reach);
  c.restore();
  const shade = c.createLinearGradient(0, 0, 0, height);
  shade.addColorStop(0, 'rgba(0, 0, 0, .1)');
  shade.addColorStop(1, 'rgba(0, 0, 0, .55)');
  c.fillStyle = shade;
  c.fillRect(0, 0, width, height);
}

/** Drifting motes and a glow behind the type styles, so words sit in some depth. */
export function atmosphere(c, { time, width, height, hue, beat, punch }) {
  const reach = Math.min(width, height) * (0.55 + 0.05 * beat);
  const glow = c.createRadialGradient(width / 2, height / 2, 0, width / 2, height / 2, reach);
  glow.addColorStop(0, hsl(hue, 90, 58, 0.2 + 0.14 * beat * punch));
  glow.addColorStop(1, hsl(hue, 90, 58, 0));
  c.fillStyle = glow;
  c.fillRect(0, 0, width, height);
  for (let i = 0; i < 90; i += 1) {
    // Nearer motes are larger, brighter and quicker.
    const near = noise(i * 7 + 1);
    const x = (noise(i * 11 + 2) * width + time * (4 + 22 * near)) % width;
    const y = (noise(i * 13 + 3) * height - time * (2 + 10 * near) % height + height) % height;
    c.fillStyle = hsl(hue, 70, 82, 0.08 + 0.34 * near * (0.6 + 0.4 * Math.sin(time * (0.5 + near) + i)));
    c.beginPath();
    c.arc(x, y, 0.6 + 2.2 * near * near, 0, Math.PI * 2);
    c.fill();
  }
}
