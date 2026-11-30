// Draws one frame of whichever style is chosen onto a canvas.
import { presence, singing, lastStarted, LEAD } from './core/timeline.js';
import { atmosphere } from './backdrop.js';
import { automaticStyle } from './core/effects.js';
import { styleWith } from './styles/index.js';
import { still } from './styles/still.js';
import { pulse } from './core/features.js';
import { clamp, useFont, hsl } from './styles/common.js';

const reduced = globalThis.matchMedia?.('(prefers-reduced-motion: reduce)');

/** Sizes a canvas for the screen's sharpness and returns its drawing context, cleared. */
export function prepare(canvas) {
  const ratio = window.devicePixelRatio || 1;
  const width = canvas.clientWidth, height = canvas.clientHeight;
  if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) {
    canvas.width = Math.round(width * ratio);
    canvas.height = Math.round(height * ratio);
  }
  const context = canvas.getContext('2d');
  context.setTransform(ratio, 0, 0, ratio, 0, 0);
  context.clearRect(0, 0, width, height);
  return { context, width, height };
}

export function chosenStyle(settings, lyrics) {
  const id = settings.style === 'automatic' ? automaticStyle(lyrics.bubbles, lyrics.punch) : settings.style;
  return styleWith(id);
}

/** Styles that are a whole picture, and so fill the app window behind its controls. */
const FILLS = new Set(['river', 'cut', 'walk']);

export function drawStage(context, { lyrics, time, width, height, hue, settings, onDesktop, clear = [0, 0], card,
                                     heard = null, tempo = null }) {
  const style = chosenStyle(settings, lyrics);
  const here = presence(lyrics, time + LEAD);
  // Messages clears itself in pauses, and has a song card and typing dots to show before a line.
  const alpha = style.id === 'messages' ? 1 : here;
  if (alpha <= 0) return;
  const color = settings.matchSong ? hue : settings.accentHue;
  const punch = reduced?.matches ? 0 : lyrics.punch;
  useFont(settings.font);
  context.save();
  context.globalAlpha = clamp(alpha);
  if (onDesktop && settings.darkStage && style.dark) {
    context.fillStyle = 'rgba(0, 0, 0, .84)';
    context.fillRect(0, 0, width, height);
  }
  context.save();
  // With less motion asked for, the moving styles become one still line.
  const draw = reduced?.matches && style.id !== 'messages' ? still : style.draw;
  // In the app window, words keep clear of the controls above and below.
  const [above, below] = FILLS.has(style.id) && !reduced?.matches ? [0, 0] : clear;
  context.translate(0, above);
  // A heard beat comes first, then the song's tempo; failing both, each word's arrival is the beat.
  const word = lyrics.words[lastStarted(lyrics.words, time + LEAD)];
  const arrival = word ? Math.exp(-7 * Math.max(0, time + LEAD - word.start)) : 0;
  const beat = reduced?.matches ? 0 : heard !== null || tempo ? (heard ?? pulse(time, tempo)) * singing(lyrics, time) : arrival;
  const tall = height - above - below;
  if (style.dark && !reduced?.matches) {
    atmosphere(context, { time, width, height: tall, hue: color, beat, punch });
    // The whole picture swells a touch with each word.
    context.translate(width / 2, tall / 2);
    context.scale(1 + 0.012 * beat * (0.4 + punch), 1 + 0.012 * beat * (0.4 + punch));
    context.translate(-width / 2, -tall / 2);
  }
  draw(context, { track: lyrics, time, width, height: tall, hue: color, punch, beat, onDesktop, card,
                  effects: settings.wordEffects && !reduced?.matches, options: { ...settings, beat } });
  context.restore();
  if (onDesktop && settings.edgeLight && here > 0) {
    // The edge light leaves through a pause even when the style stays.
    context.globalAlpha = clamp(here);
    edgeLight(context, { lyrics, time, width, height, hue: color, punch });
  }
  context.restore();
  return singing(lyrics, time);
}

/** A soft glow along the screen's edges that flares as each line begins. */
function edgeLight(c, { lyrics, time, width, height, hue, punch }) {
  const line = [...lyrics.bubbles].reverse().find(bubble => bubble.start <= time);
  const flare = !reduced?.matches && line ? Math.exp(-3 * Math.max(0, time - line.start)) : 0;
  const breath = reduced?.matches ? 0 : 0.06 * Math.sin(time * 0.9) * (1 - punch);
  const strength = Math.min(1, 0.42 + 0.08 * punch + breath + 0.4 * flare * punch * punch);
  const depth = Math.min(width, height) * 0.1;
  c.save();
  c.globalAlpha *= strength;
  for (const [x, y, toX, toY, rect, a] of [
    [0, 0, 0, depth, [0, 0, width, depth], 0.75], [0, height, 0, height - depth, [0, height - depth, width, depth], 0.75],
    [0, 0, depth, 0, [0, 0, depth, height], 1], [width, 0, width - depth, 0, [width - depth, 0, depth, height], 1]]) {
    const glow = c.createLinearGradient(x, y, toX, toY);
    glow.addColorStop(0, hsl(hue, 90, 62, a));
    glow.addColorStop(0.3, hsl(hue, 90, 62, a * 0.3));
    glow.addColorStop(1, hsl(hue, 90, 62, 0));
    c.fillStyle = glow;
    c.fillRect(...rect);
  }
  c.restore();
}
