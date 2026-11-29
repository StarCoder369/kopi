export const FONT = '"Segoe UI Variable Display", "Segoe UI", system-ui, sans-serif';

export const clamp = value => Math.max(0, Math.min(1, value));
/** Fast start, long settle. */
export const expo = t => (t >= 1 ? 1 : 1 - 2 ** (-9 * clamp(t)));
export const quart = t => 1 - (1 - clamp(t)) ** 4;

export const hsl = (h, s, l, a = 1) => `hsla(${Math.round(h)}, ${s}%, ${l}%, ${a})`;

/** A steady hue per song. */
export function hueFor(text) {
  let seed = 0;
  for (const char of text) seed = (seed * 31 + char.codePointAt(0)) & 0xffffff;
  return seed % 360;
}
