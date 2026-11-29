import { effectLength, motion, noise } from '../core/effects.js';

// Open typefaces that travel with kopi, close to the ones the Mac app uses. Their licences are in
// fonts/. The system fonts behind each cover other alphabets.
export const FONTS = {
  system: ['Sans', '"Kopi Sans", "Segoe UI", system-ui, sans-serif'],
  rounded: ['Rounded', '"Kopi Round", "Segoe UI", sans-serif'],
  serif: ['Serif', '"Kopi Serif", Georgia, serif'],
  futura: ['Geometric', '"Kopi Geometric", "Century Gothic", sans-serif'],
  didot: ['Display', '"Kopi Display", "Bodoni MT", Georgia, serif'],
  segoe: ['Segoe UI', '"Segoe UI", system-ui, sans-serif'],
  arial: ['Arial', 'Arial, Helvetica, sans-serif'],
};

/** Fetches the bundled typefaces: a canvas does not wait for them by itself. */
export function loadFonts() {
  const faces = ['Kopi Sans', 'Kopi Round', 'Kopi Serif', 'Kopi Geometric', 'Kopi Display'];
  return Promise.allSettled(faces.flatMap(face => [500, 600, 700, 800, 900]
    .map(weight => document.fonts.load(`${weight} 20px "${face}"`))));
}

/** The chosen typeface. Styles read it as they draw. */
export let FONT = FONTS.system[1];
export function useFont(id) { FONT = (FONTS[id] ?? FONTS.system)[1]; }

export const clamp = value => Math.max(0, Math.min(1, value));
/** Fast start, long settle. */
export const expo = t => (t >= 1 ? 1 : 1 - 2 ** (-9 * clamp(t)));
export const quart = t => 1 - (1 - clamp(t)) ** 4;

export const hsl = (h, s, l, a = 1) => `hsla(${Math.round(h)}, ${s}%, ${l}%, ${a})`;

/** Draws a word with its effect playing around it. `draw` paints the word centred on (0, 0).
 *  `carried` is set when something else, such as a bubble, already makes the effect's movement. */
export function withEffect(c, word, age, unit, punch, draw, carried = false) {
  const effect = word.effect;
  const length = effectLength(effect);
  if (!effect || age < 0 || age >= length) { draw(); return; }
  const p = age / length, strength = 0.35 + 0.65 * punch;
  const moved = carried ? { x: 0, y: 0, scale: 1 } : motion(effect, age);
  c.save();
  c.translate(moved.x * unit / 40, moved.y * unit / 40);
  c.scale(1 + (moved.scale - 1) * (0.3 + 0.7 * punch), 1 + (moved.scale - 1) * (0.3 + 0.7 * punch));
  if (effect === 'spin') c.rotate(Math.PI * 2 * p * p * (3 - 2 * p));
  if (effect === 'glow' || effect === 'burn') {
    c.shadowColor = effect === 'glow' ? `rgba(255, 236, 160, ${Math.sin(p * Math.PI)})`
      : `rgba(255, 140, 20, ${Math.sin(p * Math.PI)})`;
    c.shadowBlur = unit * 1.4 * strength;
  }
  if (effect === 'shatter') {
    // Cracks, flies apart under gravity, then snaps back together.
    const apart = p < 0.08 ? 0 : p < 0.55 ? 1 - (1 - (p - 0.08) / 0.47) ** 3 : p < 0.72 ? 1 : (1 - (p - 0.72) / 0.28) ** 3;
    const reach = unit * 8;
    for (let i = 0; i < 8; i += 1) {
      const side = (i % 4 + 0.5) / 4 - 0.5, top = i < 4, n = noise(i * 17 + 5);
      c.save();
      c.translate(side * unit * 7 * apart * strength,
                  ((top ? -1.6 : 1.2) + (n - 0.5) * 2) * unit * apart * strength + apart * apart * unit * 1.6 * strength);
      c.rotate((n - 0.5) * 0.9 * apart * strength);
      c.beginPath();
      c.rect(-reach + (i % 4) * reach / 2, top ? -reach : 0, reach / 2 + 0.5, reach);
      c.clip();
      draw();
      c.restore();
    }
  } else draw();
  if (effect === 'burn' || effect === 'rain' || effect === 'love') {
    c.shadowBlur = 0;
    for (let i = 0; i < 10 + 18 * punch; i += 1) {
      const a = noise(i * 13 + 1), b = noise(i * 29 + 2);
      const life = age - a * 0.7;
      if (life <= 0 || life >= 1) continue;
      c.save();
      c.globalAlpha *= Math.sin(life * Math.PI);
      const x = (b - 0.5) * unit * 5 + Math.sin(life * 7 + a * 6) * unit * 0.35;
      if (effect === 'burn') {
        c.fillStyle = life < 0.45 ? '#ffe14a' : '#ff8a1e';
        c.beginPath();
        const r = unit * (0.3 - 0.22 * life) * (0.6 + a);
        c.ellipse(x, -life * unit * 3, r, r * 1.5, 0, 0, Math.PI * 2);
        c.fill();
      } else if (effect === 'rain') {
        c.fillStyle = '#99d4ff';
        c.fillRect(x, unit * 0.4 + life * life * unit * 3.4, unit * 0.1, unit * 0.5);
      } else {
        const s = unit * (0.45 + a * 0.6) * (0.5 + 0.5 * Math.min(1, life * 4));
        c.fillStyle = '#ff4073';
        c.translate(x, -life * unit * 3.2);
        c.beginPath();
        c.moveTo(0, s * 0.4);
        c.bezierCurveTo(-s * 0.9, -s * 0.2, -s * 0.35, -s * 0.75, 0, -s * 0.25);
        c.bezierCurveTo(s * 0.35, -s * 0.75, s * 0.9, -s * 0.2, 0, s * 0.4);
        c.fill();
      }
      c.restore();
    }
  }
  c.restore();
}
