// The practice song: made-up lines on a loop, for trying the styles without music.
import { parse } from './lrc.js';
import { song } from './timeline.js';
import { DEMO_TRACK, DEMO_LRC } from '../demo.js';

export function practice(now = () => performance.now() / 1000) {
  const lyrics = song(parse(DEMO_LRC, DEMO_TRACK.duration));
  const started = now();
  return { track: DEMO_TRACK, lyrics, hue: 214, cover: null, message: '', playing: true, tempo: null,
           position: () => (now() - started) % DEMO_TRACK.duration };
}
