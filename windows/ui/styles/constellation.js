// Constellation: each sung word becomes a star; lines join them, and the sky stays until the next section.
import { LEAD, lastStarted } from '../core/timeline.js';
import { noise, pop, bounce } from '../core/effects.js';
import { FONT, clamp, hsl } from './common.js';

function sparkle(c, x, y, r) {
  c.beginPath();
  c.moveTo(x, y - r);
  for (const [ex, ey] of [[x + r, y], [x, y + r], [x - r, y], [x, y - r]]) c.quadraticCurveTo(x, y, ex, ey);
  c.fill();
}

export function constellation(c, { track, time, width, height, hue, punch }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const section = track.sky[now].section;
  const sky = [];
  for (let i = now; i >= 0 && track.sky[i].section === section; i -= 1) sky.unshift(i);
  const unit = Math.min(width, height * 1.6) / 1000;

  // A dark patch so thin lines read over any desktop, faded out before it reaches an edge.
  c.save();
  c.translate(width / 2, height / 2);
  c.scale(width / 2, height / 2);
  const patch = c.createRadialGradient(0, 0, 0, 0, 0, 1);
  patch.addColorStop(0, 'rgba(5, 8, 30, .82)');
  patch.addColorStop(0.5, 'rgba(5, 8, 30, .55)');
  patch.addColorStop(1, 'rgba(5, 8, 30, 0)');
  c.fillStyle = patch;
  c.fillRect(-1, -1, 2, 2);
  c.restore();

  for (let i = 0; i < 70; i += 1) {
    const twinkle = 0.15 + 0.35 * Math.abs(Math.sin(time * (0.6 + noise(i + 9)) + i));
    c.fillStyle = `rgba(255, 255, 255, ${twinkle})`;
    c.fillRect(width * (0.1 + 0.8 * noise(i)), height * (0.1 + 0.8 * noise(i + 500)), 2.5 * unit, 2.5 * unit);
  }
  // The sky drifts closer as it fills.
  const zoom = 1 + Math.min(0.12, (time - track.words[sky[0]].start) * 0.012);
  const point = i => ({
    x: (track.sky[i].x - 0.5) * width * 0.66 * zoom + width / 2 + Math.sin(time * 0.4) * 8 * unit,
    y: (track.sky[i].y - 0.5) * height * 0.56 * zoom + height / 2 + Math.cos(time * 0.33) * 6 * unit,
  });
  c.strokeStyle = hsl(hue, 90, 66, 0.65);
  c.lineWidth = 1.6 * unit;
  for (let n = 1; n < sky.length; n += 1) {
    const grown = clamp((clock - track.words[sky[n]].start) / 0.25);
    const a = point(sky[n - 1]), b = point(sky[n]);
    c.beginPath();
    c.moveTo(a.x, a.y);
    c.lineTo(a.x + (b.x - a.x) * grown, a.y + (b.y - a.y) * grown);
    c.stroke();
  }
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  for (const i of sky) {
    const p = point(i), word = track.words[i], age = clock - word.start, current = i === now;
    const r = (current ? 15 : 7) * unit * (current ? 0.4 + 0.6 * bounce(age, punch) : 1);
    c.fillStyle = '#fff';
    sparkle(c, p.x, p.y, r * 1.6);
    if (current) {
      const glow = c.createRadialGradient(p.x, p.y, 0, p.x, p.y, r * 3.4);
      glow.addColorStop(0, hsl(hue, 90, 66, 0.6));
      glow.addColorStop(1, hsl(hue, 90, 66, 0));
      c.fillStyle = glow;
      c.fillRect(p.x - r * 4, p.y - r * 4, r * 8, r * 8);
      const settled = Math.min(1, age / 0.5);
      c.strokeStyle = hsl(hue, 90, 66, 1 - 0.55 * settled);
      c.lineWidth = 2.5 * unit;
      c.beginPath();
      c.arc(p.x, p.y, (22 + 26 * settled) * unit, 0, Math.PI * 2);
      c.stroke();
      const look = pop(age, punch);
      c.save();
      c.globalAlpha *= look.opacity;
      c.font = `700 ${76 * unit * look.scale}px ${FONT}`;
      c.shadowColor = '#000';
      c.shadowBlur = 8 * unit;
      c.fillStyle = '#fff';
      c.fillText(word.text, p.x, p.y + (66 + look.drop * 40) * unit);
      c.restore();
    } else {
      c.font = `500 ${24 * unit}px ${FONT}`;
      c.fillStyle = 'rgba(255, 255, 255, .75)';
      c.fillText(word.text, p.x, p.y + 28 * unit);
    }
  }
}
