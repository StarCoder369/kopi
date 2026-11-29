// Estimates the song position between player reports without jumping on every small difference.

const SNAP = 0.75; // Windows reports positions less precisely than the Mac players do.

export function playbackClock() {
  let anchor = 0, at = 0, playing = false;
  const position = now => anchor + (playing ? now - at : 0);
  return {
    position,
    get playing() { return playing; },
    report(reported, now, isPlaying, reset = false) {
      const drift = reported - position(now);
      anchor = reset || isPlaying !== playing || !isPlaying || Math.abs(drift) > SNAP
        ? reported
        // Small differences are mostly measurement noise: move part of the way.
        : position(now) + drift * 0.35;
      at = now;
      playing = isPlaying;
    },
  };
}
