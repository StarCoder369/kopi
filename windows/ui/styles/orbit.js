// Orbit: the sung word sits inside a turning globe while earlier words circle it.
import { LEAD, lastStarted } from '../core/timeline.js';
import { noise, pop } from '../core/effects.js';
import { FONT, hsl } from './common.js';

/** A word with solid sides. */
export function solidWord(c, text, size, face, side, x, y, depth, layers, squash = 1, opacity = 1) {
  if (opacity <= 0.02 || size < 1) return;
  c.save();
  c.globalAlpha *= opacity;
  c.translate(x, y);
  c.scale(squash, 1);
  c.font = `800 ${size}px ${FONT}`;
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  c.fillStyle = side;
  for (let step = layers; step >= 1; step -= 1) {
    c.save();
    c.globalAlpha *= 0.55;
    c.fillText(text, depth.x * step * 1.6, depth.y * step * 1.6);
    c.restore();
  }
  c.fillStyle = face;
  c.fillText(text, 0, 0);
  c.restore();
}

export function orbit(c, { track, time, width, height, hue, punch }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const word = track.words[now];
  const cx = width / 2, cy = height / 2;
  const radius = Math.min(height * 0.36, width * 0.28);
  const spin = time * (0.25 + 0.7 * punch), tilt = 0.38 + 0.12 * Math.sin(time * 0.4);
  // Places a point of the unit globe on screen, with 0 far and 1 near.
  const screen = (x, y, z) => {
    const rx = x * Math.cos(spin) - z * Math.sin(spin), rz = x * Math.sin(spin) + z * Math.cos(spin);
    const ry = y * Math.cos(tilt) - rz * Math.sin(tilt), depth = y * Math.sin(tilt) + rz * Math.cos(tilt);
    const perspective = 3.2 / (3.2 - depth);
    return { x: cx + rx * radius * perspective, y: cy + ry * radius * perspective, depth: (depth + 1) / 2 };
  };
  const far = new Path2D(), near = new Path2D();
  for (let i = 0; i < 170; i += 1) {
    const y = 1 - i / 169 * 2, ring = Math.sqrt(1 - y * y), a = i * 2.39996;
    const p = screen(Math.cos(a) * ring, y, Math.sin(a) * ring);
    const d = 1 + 2.4 * p.depth, path = p.depth < 0.5 ? far : near;
    path.moveTo(p.x + d, p.y);
    path.arc(p.x, p.y, d, 0, Math.PI * 2);
  }
  c.fillStyle = hsl(hue, 90, 64, 0.35);
  c.fill(far);
  const unit = Math.min(width, height * 1.6) * 0.1;
  const earlier = [];
  for (let i = Math.max(0, now - 6); i < now; i += 1) {
    const a = i * 1.05;
    earlier.push({ text: track.words[i].text, ...screen(Math.cos(a) * 1.5, Math.sin(i * 0.8) * 0.22, Math.sin(a) * 1.5) });
  }
  earlier.sort((a, b) => a.depth - b.depth);
  const draw = item => solidWord(c, item.text, unit * (0.22 + 0.34 * item.depth), hsl(hue, 90, 66), '#000',
                                 item.x, item.y, { x: 1.5, y: 2 }, 2, 1, 0.25 + 0.7 * item.depth);
  earlier.filter(w => w.depth < 0.5).forEach(draw);
  const age = clock - word.start, look = pop(age, punch);
  const turn = Math.max(0, 1 - age / 0.45);
  solidWord(c, word.text, unit * 1.35 * look.scale, '#fff', hsl(hue, 80, 50), cx, cy + look.drop * unit,
            { x: unit * 0.014 * Math.sin(time), y: unit * 0.022 }, 4, 1 - 0.75 * turn * punch, look.opacity);
  c.fillStyle = hsl(hue, 90, 64, 0.5);
  c.fill(near);
  earlier.filter(w => w.depth >= 0.5).forEach(draw);
}
