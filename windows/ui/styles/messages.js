// Messages: the song as a conversation. A simpler version of ChatThreadView.swift.
import { LEAD, visible } from '../core/timeline.js';
import { FONT, clamp, quart, hsl } from './common.js';

export function messages(c, { track, time, width, height, hue, onDesktop }) {
  const clock = time + LEAD;
  const size = Math.max(16, Math.min(width, height) * (onDesktop ? 0.028 : 0.042));
  const column = Math.min(width * 0.34, size * 17);
  const middle = onDesktop ? width - column / 2 - size * 3 : width / 2;
  c.font = `600 ${size}px ${FONT}`;
  c.textBaseline = 'middle';
  c.textAlign = 'left';
  let bottom = height * (onDesktop ? 0.86 : 0.82);

  const list = visible(track, clock);
  for (let n = list.length - 1; n >= 0; n -= 1) {
    const bubble = list[n];
    const sung = bubble.words.filter(word => word.start <= clock);
    // Wrap the words sung so far.
    const rows = [[]];
    let used = 0;
    for (const word of sung) {
      const w = c.measureText(`${word.text} `).width;
      if (used + w > column * 0.82 && rows.at(-1).length) { rows.push([]); used = 0; }
      rows.at(-1).push(word.text);
      used += w;
    }
    const text = rows.map(row => row.join(' '));
    const w = Math.max(...text.map(row => c.measureText(row).width)) + size * 1.5;
    const h = text.length * size * 1.3 + size * 0.75;
    const arrive = quart((clock - bubble.start) / 0.36);
    // Older messages make room as a new one arrives.
    const top = bottom - h * (n === list.length - 1 ? arrive : 1);
    const x = bubble.reply ? middle - column / 2 : middle + column / 2 - w;
    c.save();
    c.globalAlpha *= clamp((clock - bubble.start) / 0.15) * (onDesktop ? Math.max(0.2, 1 - (list.length - 1 - n) * 0.16) : 1);
    c.translate(x + (bubble.reply ? 0 : w), top + h);
    c.scale(0.92 + 0.08 * arrive, 0.92 + 0.08 * arrive);
    c.translate(-(x + (bubble.reply ? 0 : w)), -(top + h));
    c.fillStyle = bubble.reply ? 'rgba(44,44,48,.94)' : hsl(hue, 70, 34, 0.96);
    c.beginPath();
    c.roundRect(x, top, w, h, Math.min(h / 2, size * 1.05));
    c.fill();
    c.fillStyle = '#fff';
    text.forEach((row, i) => c.fillText(row, x + size * 0.75, top + size * 0.375 + size * 1.3 * (i + 0.5)));
    c.restore();
    bottom = top - size * 0.45;
    if (bottom < 0) break;
  }
}
