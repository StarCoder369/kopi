// Word wall: words land one by one on a wall that drifts.
import { LEAD, lastStarted } from '../core/timeline.js';
import { noise, pop } from '../core/effects.js';
import { FONT, hsl, withEffect } from './common.js';

export function wall(c, { track, time, width, height, hue, punch, effects }) {
  const clock = time + LEAD;
  const now = lastStarted(track.words, clock);
  if (now < 0) return;
  const section = track.sky[now].section;
  const all = track.words.map((word, i) => ({ word, i })).filter(({ i }) => track.sky[i].section === section);
  const unit = Math.min(width, height * 1.6) * 0.062;
  const room = width * 0.62, gap = unit * 0.35;
  // Places are set for the whole section at once, so nothing moves as words arrive.
  const rows = [[]];
  let used = 0;
  all.forEach((item, n) => {
    item.size = unit * (noise(section * 7 + n) > 0.65 ? 1.7 : 1.05);
    c.font = `800 ${item.size}px ${FONT}`;
    item.width = c.measureText(item.word.text).width;
    if (used + item.width > room && rows.at(-1).length) { rows.push([]); used = 0; }
    item.x = used;
    rows.at(-1).push(item);
    used += item.width + gap;
  });
  const tall = rows.map(row => Math.max(...row.map(item => item.size)) * 1.2);
  const total = tall.reduce((a, b) => a + b, 0);
  const drift = Math.sin(time * (0.25 + 0.3 * punch));
  c.translate(width / 2, height / 2);
  c.transform(1 - Math.abs(drift) * 0.06 * (1 + punch), drift * 0.05 * (0.5 + punch), 0, 1, 0, 0);
  const zoom = 1.02 + 0.04 * Math.min(1, all.filter(item => item.i <= now).length / 12);
  c.scale(zoom, zoom);
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  let y = -total / 2;
  rows.forEach((row, r) => {
    for (const item of row) {
      if (item.i > now) continue;
      const age = clock - item.word.start, look = pop(age, punch);
      c.save();
      c.globalAlpha *= look.opacity;
      c.translate(-room / 2 + item.x + item.width / 2, y + tall[r] / 2);
      c.scale(look.scale, look.scale * (1 - look.drop * 0.5));
      c.font = `800 ${item.size}px ${FONT}`;
      c.fillStyle = item.i === now ? '#fff' : hsl(hue, 90, 76, 0.92);
      const paint = () => c.fillText(item.word.text, 0, 0);
      if (effects) withEffect(c, item.word, age, item.size * 0.5, punch, paint);
      else paint();
      c.restore();
    }
    y += tall[r];
  });
}
