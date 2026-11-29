// Messages: the song as a conversation, with tailed bubbles, typing dots and a card for the song
// before it starts. Translated from ChatThreadView.swift; the Mac's map cards are not here.
import { LEAD, visible, lastStarted, clearing } from '../core/timeline.js';
import { noise, bounce, motion } from '../core/effects.js';
import { FONT, clamp, quart, withEffect } from './common.js';

const TYPING = 1.4;
/** Where scattered messages land, as fractions of the screen, clear of its middle. */
const SPOTS = [[0.24, 0.28], [0.74, 0.42], [0.28, 0.66], [0.72, 0.22], [0.22, 0.46], [0.7, 0.68]];

/** A rounded bubble with a curled tail at its lower outer corner. */
function shape(c, x, y, w, h, unit, sent, tail) {
  const r = Math.min(unit * 1.1, h / 2), k = unit / 17;
  c.save();
  c.translate(x, y);
  if (!sent) { c.translate(w, 0); c.scale(-1, 1); }
  c.beginPath();
  if (!tail) c.roundRect(0, 0, w, h, r);
  else {
    c.moveTo(r, 0);
    c.arcTo(w, 0, w, h, r);
    c.lineTo(w, h - 11 * k);
    c.bezierCurveTo(w, h - 5 * k, w + 2.5 * k, h - 1.5 * k, w + 6 * k, h);
    c.bezierCurveTo(w + 0.5 * k, h + k, w - 5 * k, h - 0.5 * k, w - 9 * k, h - 3.5 * k);
    c.bezierCurveTo(w - 12 * k, h - k, w - 15 * k, h, w - Math.max(r, 15 * k), h);
    c.arcTo(0, h, 0, 0, r);
    c.arcTo(0, 0, w, 0, r);
    c.closePath();
  }
  c.restore();
}

function fill(c, y, h, sent) {
  const paint = c.createLinearGradient(0, y, 0, y + h);
  paint.addColorStop(0, sent ? '#2a96ff' : '#303036');
  paint.addColorStop(1, sent ? '#0a74f5' : '#232327');
  return paint;
}

/** The words sung so far, wrapped into rows. */
function lay(c, words, wrap) {
  const space = c.measureText(' ').width;
  const rows = [[]];
  let used = 0;
  for (const word of words) {
    const w = c.measureText(word.text).width;
    if (used + w > wrap && rows.at(-1).length) { rows.push([]); used = 0; }
    rows.at(-1).push({ word, x: used, w });
    used += w + space;
  }
  return rows;
}

export function messages(c, { track, time, width, height, punch, effects, onDesktop, options, card }) {
  const clock = time + LEAD;
  const layout = options?.layout ?? (onDesktop ? 'right' : 'playful');
  const playful = layout === 'playful';
  // The size setting is in the Mac app's points, for a desktop overlay.
  const size = onDesktop ? options?.textSize ?? 24 : Math.max(18, Math.min(width, height) * 0.042);
  const column = Math.min(width * (layout === 'spread' ? 0.86 : 0.5), layout === 'spread' ? width : size * 18);
  const middle = !onDesktop || layout === 'center' || layout === 'spread' ? width / 2
    : layout === 'left' ? column / 2 + size * 3 : width - column / 2 - size * 3;
  c.textBaseline = 'middle';
  c.textAlign = 'left';

  const first = track.bubbles[0]?.start ?? 0;
  if (card?.track && clock < first - TYPING) {
    // The card fades out as the typing dots take over.
    c.save();
    c.globalAlpha *= clamp((first - TYPING - clock) / 0.5);
    songCard(c, card, width, height, size, time);
    c.restore();
  }
  const list = visible(track, clock, playful ? 4 : 6);
  const upcoming = track.bubbles[lastStarted(track.bubbles, clock) + 1];
  const typing = upcoming && upcoming.start - clock <= TYPING ? upcoming : null;
  let bottom = height * (onDesktop ? 0.86 : 0.82);

  const place = (bubble, w, h) => {
    const [sx, sy] = SPOTS[bubble.id % SPOTS.length];
    return { x: Math.max(size, Math.min(width - w - size, width * sx - w / 2)),
             y: Math.max(size, Math.min(height - h - size, height * sy - h / 2)) };
  };

  if (typing) {
    const w = size * 3.4, h = size * 1.9;
    const at = playful ? place(typing, w, h)
      : { x: typing.reply ? middle - column / 2 : middle + column / 2 - w, y: bottom - h };
    c.save();
    c.shadowColor = 'rgba(0, 0, 0, .35)';
    c.shadowBlur = size * 0.7;
    c.shadowOffsetY = size * 0.3;
    c.fillStyle = fill(c, at.y, h, !typing.reply);
    shape(c, at.x, at.y, w, h, size, !typing.reply, true);
    c.fill();
    c.shadowColor = 'transparent';
    for (let i = 0; i < 3; i += 1) {
      c.fillStyle = `rgba(255, 255, 255, ${0.35 + 0.65 * Math.max(0, Math.sin((time * 1.5 - i * 0.2) * Math.PI * 2))})`;
      c.beginPath();
      c.arc(at.x + w / 2 + (i - 1) * size * 0.65, at.y + h / 2, size * 0.22, 0, Math.PI * 2);
      c.fill();
    }
    c.restore();
    if (!playful) bottom -= h + size * 0.5;
  }

  const order = playful ? [...list.keys()] : [...list.keys()].reverse();
  for (const n of order) {
    const bubble = list[n], age = list.length - 1 - n, sent = !bubble.reply;
    const sung = options?.wordByWord === false ? bubble.words : bubble.words.filter(word => word.start <= clock);
    if (!sung.length) continue;
    // Scattered, the newest line is largest; older ones shrink and fade.
    const text = size * (playful ? (age === 0 ? 1.2 + 0.2 * punch : Math.max(0.78, 1.05 - 0.14 * age)) : 1);
    c.font = `600 ${text}px ${FONT}`;
    const rows = lay(c, sung, Math.min(column * 0.82, text * 12));
    const w = Math.max(...rows.map(row => row.at(-1).x + row.at(-1).w)) + text * 1.6;
    const h = rows.length * text * 1.3 + text * 0.8;
    const since = clock - bubble.start;
    const arrived = bounce(since + 0.02, punch);
    let x, y;
    if (playful) {
      ({ x, y } = place(bubble, w, h));
      y += Math.sin(time * (0.5 + 0.7 * punch) + noise(bubble.id) * 6.28) * text * 0.3 + (1 - arrived) * text * 2;
      x += (1 - arrived) * (x + w / 2 < width / 2 ? -1 : 1) * width * 0.1 * punch;
    } else {
      x = sent ? middle + column / 2 - w : middle - column / 2;
      y = bottom - h * (age === 0 ? quart(since / 0.36) : 1) + (1 - arrived) * text;
      bottom -= h + size * 0.45;
    }
    // A word with a moving effect carries its bubble with it.
    const moving = effects ? [...sung].reverse().find(word => word.effect) : null;
    const move = moving ? motion(moving.effect, clock - moving.start) : { x: 0, y: 0, scale: 1 };
    c.save();
    c.globalAlpha *= clearing(track, clock) * clamp((since + 0.05) / 0.25) * Math.max(0.28, 1 - age * (playful ? 0.24 : onDesktop ? 0.15 : 0.08));
    const anchorX = playful ? x + w / 2 : sent ? x + w : x, anchorY = playful ? y + h / 2 : y + h;
    c.translate(anchorX + move.x * text / 40, anchorY + move.y * text / 40);
    if (playful) c.rotate(((noise(bubble.id * 7 + 3) - 0.5) * (4 + 8 * punch) + (1 - arrived) * (sent ? 18 : -18) * punch) * Math.PI / 180);
    const grow = move.scale * (0.82 + 0.18 * arrived);
    c.scale(grow, grow);
    c.translate(-anchorX, -anchorY);
    c.shadowColor = 'rgba(0, 0, 0, .38)';
    c.shadowBlur = text * 0.8;
    c.shadowOffsetY = text * 0.35;
    const tail = playful || age === 0 || list[n + 1]?.reply !== bubble.reply;
    c.fillStyle = fill(c, y, h, sent);
    shape(c, x, y, w, h, text, sent, tail);
    c.fill();
    c.shadowColor = 'transparent';
    // A ring leaves a new bubble on lively songs.
    if (punch > 0.55 && since >= 0 && since < 0.4) {
      const spread = text * (0.1 + since * 1.6);
      c.strokeStyle = `rgba(255, 255, 255, ${0.55 * (1 - since / 0.4)})`;
      c.lineWidth = text * 0.08;
      c.beginPath();
      c.roundRect(x - spread, y - spread, w + spread * 2, h + spread * 2, text * 1.4);
      c.stroke();
    }
    c.font = `600 ${text}px ${FONT}`;
    rows.forEach((row, r) => {
      for (const item of row) {
        const heard = clock - item.word.start;
        c.save();
        // Each word lifts into place as it is sung.
        c.translate(x + text * 0.8 + item.x + item.w / 2,
                    y + text * 0.4 + text * 1.3 * (r + 0.5) + (1 - quart(heard / 0.25)) * text * 0.35);
        c.globalAlpha *= options?.wordByWord === false ? 1 : clamp(heard / 0.12);
        c.fillStyle = '#fff';
        const draw = () => c.fillText(item.word.text, -item.w / 2, 0);
        if (effects) withEffect(c, item.word, heard, text * 0.6, punch, draw, true);
        else draw();
        c.restore();
      }
    });
    c.restore();
    if (!playful && bottom < 0) break;
  }
}

/** Before the first line: the song itself, cover and all. */
function songCard(c, { track, cover }, width, height, size, time) {
  const side = size * 8;
  c.save();
  c.translate(width / 2, height / 2);
  c.rotate(Math.sin(time * 0.8) * 0.02);
  c.textAlign = 'center';
  if (cover) {
    c.save();
    c.shadowColor = 'rgba(0, 0, 0, .5)';
    c.shadowBlur = size * 1.6;
    c.shadowOffsetY = size * 0.8;
    c.beginPath();
    c.roundRect(-side / 2, -side * 0.72, side, side, size * 0.8);
    c.fill();
    c.clip();
    c.drawImage(cover, -side / 2, -side * 0.72, side, side);
    c.restore();
  }
  c.font = `700 ${size}px ${FONT}`;
  const wide = Math.max(c.measureText(track.title).width, size * 6) + size * 2.4;
  c.fillStyle = 'rgba(0, 0, 0, .62)';
  c.beginPath();
  c.roundRect(-wide / 2, side * 0.38, wide, size * 3, size * 1.5);
  c.fill();
  c.fillStyle = '#fff';
  c.fillText(track.title, 0, side * 0.38 + size * 1.05);
  c.font = `500 ${size * 0.72}px ${FONT}`;
  c.fillStyle = 'rgba(255, 255, 255, .7)';
  c.fillText(track.artist, 0, side * 0.38 + size * 2.15);
  c.restore();
}
