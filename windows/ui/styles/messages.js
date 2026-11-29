// Messages: the song as a conversation. A simpler version of ChatThreadView.swift: no map cards.
import { LEAD, visible } from '../core/timeline.js';
import { noise } from '../core/effects.js';
import { FONT, clamp, quart, hsl, withEffect } from './common.js';

export function messages(c, { track, time, width, height, hue, punch, effects, onDesktop, options }) {
  const clock = time + LEAD;
  const layout = onDesktop ? options?.layout ?? 'right' : 'center';
  // The size setting is in the Mac app's points, for a desktop overlay.
  const size = onDesktop ? options?.textSize ?? 24 : Math.max(15, Math.min(width, height) * 0.036);
  const column = Math.min(width * (layout === 'spread' ? 0.86 : 0.36), layout === 'spread' ? width : size * 17);
  const middle = layout === 'left' ? column / 2 + size * 3 : layout === 'right' ? width - column / 2 - size * 3 : width / 2;
  c.font = `600 ${size}px ${FONT}`;
  c.textBaseline = 'middle';
  c.textAlign = 'left';
  let bottom = height * (onDesktop ? 0.86 : 0.76);

  const list = visible(track, clock, layout === 'playful' ? 5 : 6);
  for (let n = list.length - 1; n >= 0; n -= 1) {
    const bubble = list[n];
    const sung = options?.wordByWord === false ? bubble.words : bubble.words.filter(word => word.start <= clock);
    if (!sung.length) continue;
    // Wrap the words sung so far.
    const wrap = Math.min(column * 0.82, size * 13);
    const rows = [[]];
    let used = 0;
    for (const word of sung) {
      const w = c.measureText(`${word.text} `).width;
      if (used + w > wrap && rows.at(-1).length) { rows.push([]); used = 0; }
      rows.at(-1).push({ word, x: used, w: c.measureText(word.text).width });
      used += w;
    }
    const w = Math.max(...rows.map(row => row.at(-1).x + row.at(-1).w)) + size * 1.5;
    const h = rows.length * size * 1.3 + size * 0.75;
    const arrive = quart((clock - bubble.start) / 0.36);
    // Older messages make room as a new one arrives.
    let top = bottom - h * (n === list.length - 1 ? arrive : 1);
    let x = bubble.reply ? middle - column / 2 : middle + column / 2 - w;
    if (layout === 'playful') {
      // Each message keeps its own spot, around the screen and clear of the middle.
      const side = bubble.id % 2;
      x = side ? width * (0.62 + 0.26 * noise(bubble.id * 7)) - w / 2 : width * (0.14 + 0.24 * noise(bubble.id * 11)) - w / 2;
      x = Math.max(size, Math.min(width - w - size, x));
      top = height * (0.12 + 0.7 * ((bubble.id * 0.37 + noise(bubble.id * 3) * 0.12) % 1));
    }
    c.save();
    c.globalAlpha *= clamp((clock - bubble.start) / 0.15)
      * (onDesktop ? Math.max(0.2, 1 - (list.length - 1 - n) * 0.16) : 1);
    const anchor = x + (bubble.reply ? 0 : w);
    c.translate(anchor, top + h);
    c.scale(0.92 + 0.08 * arrive, 0.92 + 0.08 * arrive);
    c.translate(-anchor, -(top + h));
    c.fillStyle = bubble.reply ? 'rgba(44, 44, 48, .94)' : hsl(hue, 70, 34, 0.96);
    c.beginPath();
    c.roundRect(x, top, w, h, Math.min(h / 2, size * 1.05));
    c.fill();
    rows.forEach((row, r) => {
      for (const item of row) {
        c.save();
        c.translate(x + size * 0.75 + item.x + item.w / 2, top + size * 0.375 + size * 1.3 * (r + 0.5));
        c.fillStyle = '#fff';
        const draw = () => c.fillText(item.word.text, -item.w / 2, 0);
        if (effects) withEffect(c, item.word, clock - item.word.start, size * 0.6, punch, draw);
        else draw();
        c.restore();
      }
    });
    c.restore();
    bottom = top - size * 0.45;
    if (bottom < 0 && layout !== 'playful') break;
  }
}
