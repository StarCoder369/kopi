// What the moving styles show when the system asks for less motion: the line being sung, held still.
import { LEAD, visible } from '../core/timeline.js';
import { FONT } from './common.js';

export function still(c, { track, time, width, height, hue }) {
  const clock = time + LEAD;
  const bubble = visible(track, clock, 1).at(-1);
  if (!bubble) return;
  const size = Math.min(width, height * 1.6) * 0.04;
  c.font = `700 ${size}px ${FONT}`;
  c.textBaseline = 'middle';
  const space = c.measureText(' ').width, rows = [[]];
  let used = 0;
  for (const word of bubble.words) {
    const w = c.measureText(word.text).width;
    if (used + w > width * 0.66 && rows.at(-1).length) { rows.push([]); used = 0; }
    rows.at(-1).push({ word, w });
    used += w + space;
  }
  const widths = rows.map(row => row.reduce((sum, item) => sum + item.w, 0) + space * (row.length - 1));
  const w = Math.max(...widths) + size * 1.6, h = rows.length * size * 1.35 + size;
  c.fillStyle = 'rgba(0, 0, 0, .72)';
  c.strokeStyle = `hsla(${hue}, 90%, 66%, .7)`;
  c.lineWidth = 2;
  c.beginPath();
  c.roundRect((width - w) / 2, (height - h) / 2, w, h, size * 0.6);
  c.fill();
  c.stroke();
  rows.forEach((row, r) => {
    let x = (width - widths[r]) / 2;
    for (const item of row) {
      c.fillStyle = item.word.start <= clock ? '#fff' : 'rgba(255, 255, 255, .55)';
      c.fillText(item.word.text, x, (height - h) / 2 + size * 0.5 + size * 1.35 * (r + 0.5));
      x += item.w + space;
    }
  });
}
