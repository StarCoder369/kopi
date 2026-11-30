// The album cover behind every window: its colors drift across the screen with the cover resting in
// the middle. The overlay opens this window while music plays and closes it afterwards.
import { backdrop } from './backdrop.js';
import { prepare } from './stage.js';

const app = window.__TAURI__;
/** Milliseconds between pictures. The colors turn slowly, so a few a second are enough. */
const BEAT = 100;
const started = performance.now();
let cover = null, title = '';

async function follow() {
  try {
    const track = await app.core.invoke('now_playing');
    // Windows can be a moment late with a new cover, so it is read until one arrives.
    if (track && (track.title !== title || !cover)) {
      if (track.title !== title) { cover?.close(); cover = null; }
      title = track.title;
      const bytes = await app.core.invoke('cover', { title });
      if (bytes.byteLength) {
        const picture = await createImageBitmap(new Blob([bytes]));
        cover?.close();
        cover = picture;
      }
    }
  } catch { /* The last picture stays. */ }
  setTimeout(follow, 2000);
}

export function draw(c, { width, height, picture, time }) {
  backdrop(c, { width, height, colors: ['#050506', '#14141c'], cover: picture, time });
  if (!picture) return;
  const side = Math.min(width, height) * 0.46;
  const x = (width - side) / 2, y = (height - side) / 2;
  c.save();
  c.shadowColor = 'rgba(0, 0, 0, .55)';
  c.shadowBlur = side * 0.18;
  c.shadowOffsetY = side * 0.06;
  c.beginPath();
  c.roundRect(x, y, side, side, side * 0.045);
  c.fill();
  c.clip();
  c.shadowColor = 'transparent';
  c.drawImage(picture, x, y, side, side);
  // Dimmed a little, so lyrics over it stay readable.
  c.fillStyle = 'rgba(0, 0, 0, .14)';
  c.fillRect(x, y, side, side);
  c.restore();
}

function frame() {
  const { context, width, height } = prepare(document.getElementById('stage'));
  draw(context, { width, height, picture: cover, time: (performance.now() - started) / 1000 });
  setTimeout(frame, BEAT);
}

if (app) follow();
frame();
