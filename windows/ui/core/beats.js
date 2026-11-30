// Beats heard by kopi in what the computer is playing: 1 as one lands, fading to 0.
export function beats(now = () => performance.now() / 1000) {
  let last = -Infinity, count = 0;
  return {
    land() { last = now(); count += 1; },
    forget() { last = -Infinity; },
    /** Null when nothing has been heard lately. */
    heard() {
      const age = now() - last;
      return age < 2.5 ? Math.exp(-7 * Math.max(0, age)) : null;
    },
    get count() { return count; },
  };
}
