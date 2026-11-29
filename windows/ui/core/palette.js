// The standout color of an album cover. Translated from Palette.swift.

/** The color used when there is no cover, or it is black, white or gray. */
export const PLAIN_HUE = 214;

/** Takes RGBA bytes. Returns a hue from 0 to 360, or null for a picture without color. */
export function accentHue(pixels) {
  const weight = new Array(24).fill(0), hueSum = new Array(24).fill(0);
  const count = pixels.length / 4;
  for (let at = 0; at < pixels.length; at += 4) {
    const r = pixels[at] / 255, g = pixels[at + 1] / 255, b = pixels[at + 2] / 255;
    const high = Math.max(r, g, b), range = high - Math.min(r, g, b);
    if (high <= 0.15 || range / high <= 0.22) continue;
    let hue = high === r ? (g - b) / range : high === g ? 2 + (b - r) / range : 4 + (r - g) / range;
    hue = (hue / 6 + 1) % 1;
    const strength = range / high * high;
    const bucket = Math.min(23, Math.floor(hue * 24));
    weight[bucket] += strength;
    hueSum[bucket] += hue * strength;
  }
  const best = weight.indexOf(Math.max(...weight));
  return weight[best] > count * 0.008 ? hueSum[best] / weight[best] * 360 : null;
}

/** The hue of a cover picture's bytes, or null. */
export async function coverHue(bytes) {
  const picture = await createImageBitmap(new Blob([bytes]));
  const side = 24;
  const small = new OffscreenCanvas(side, side).getContext('2d', { willReadFrequently: true });
  // The edges and bottom are left out: Spotify's picture on Windows carries its own band there.
  small.drawImage(picture, picture.width * 0.1, picture.height * 0.05, picture.width * 0.8, picture.height * 0.75,
                  0, 0, side, side);
  picture.close();
  return accentHue(small.getImageData(0, 0, side, side).data);
}
