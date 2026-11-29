// Lens stack: the sung word is boxed below, then swells to the middle and shrinks away at the top.
import { LEAD, lastStarted } from '../core/timeline.js';
import { FONT, clamp, hsl, withEffect } from './common.js';

export function lens(c, { track, time, width, height, hue, punch, effects }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const unit = Math.min(width, height * 1.6) * 0.095;
  const raw = clamp((clock - track.words[now].start) / (0.5 - 0.22 * punch));
  const change = 1 - (1 - raw) ** 3;
  // Values for whole places: entering, boxed below, middle, top, gone.
  const blend = (slot, values) => {
    const at = Math.max(0, Math.min(values.length - 1, slot + 1));
    const low = Math.floor(at), high = Math.min(values.length - 1, low + 1);
    return values[low] + (values[high] - values[low]) * (at - low);
  };
  c.translate(width / 2, height / 2);
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  for (let index = Math.max(0, now - 3); index <= now; index += 1) {
    const word = track.words[index];
    const slot = now - index - 1 + change;
    const size = unit * blend(slot, [0.4, 0.95, 1.55, 0.9, 0.5]);
    const y = unit * blend(slot, [2.5, 1.35, -0.05, -1.45, -2.4]);
    const bend = blend(slot, [-45, -24, 0, 24, 45]) * Math.PI / 180;
    const boxed = index === now ? 1 : Math.max(0, 1 - slot * 2);
    c.save();
    c.globalAlpha *= blend(slot, [0, 1, 1, 0.9, 0]);
    c.translate(0, y);
    // Rows lean away above and below, like the edge of a lens.
    c.scale(1 - Math.abs(Math.sin(bend)) * 0.08, Math.cos(bend));
    c.font = `600 ${size}px ${FONT}`;
    const paint = () => {
      if (boxed > 0) {
        const w = c.measureText(word.text).width + size * 0.2;
        c.fillStyle = hsl(hue, 85, 56, 0.75 * boxed);
        c.fillRect(-w / 2, -size * 0.66, w, size * 1.32);
      }
      c.fillStyle = boxed > 0.5 ? '#fff' : hsl(hue, 90, 76, 0.9);
      c.fillText(word.text, 0, 0);
    };
    if (effects) withEffect(c, word, clock - word.start, size * 0.5, punch, paint);
    else paint();
    c.restore();
  }
}
