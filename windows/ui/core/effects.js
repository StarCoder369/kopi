// Word effects, intensity and the other small rules. Translated from Effects.swift, Journey.swift and
// Intensity.swift.

const FORMS = {
  fall: 'fall falls falling fell fallen drop drops dropping dropped sink sinks sinking tumble tumbling crash crashing',
  rise: 'rise rises rising rose risen fly flies flying flew float floats floating soar soaring climb climbing higher lift lifted',
  shake: 'shake shakes shaking shook tremble trembling shiver quake rattle thunder bang boom',
  shatter: 'break breaks breaking broke broken shatter shatters shattered crack cracks cracked cracking apart pieces crumble',
  love: 'love loves loved loving heart hearts kiss kisses kissing darling',
  grow: 'grow grows growing grew big bigger huge giant louder loud scream shout explode',
  burn: 'burn burns burning burned fire flame flames blaze',
  rain: 'rain rains raining storm tears cry crying cried pour pouring',
  glow: 'glow glowing shine shines shining light lights star stars sun gold bright',
  spin: 'spin spins spinning spun twirl turning around dizzy',
};
const LOOKUP = new Map(Object.entries(FORMS).flatMap(([effect, words]) => words.split(' ').map(word => [word, effect])));
const DURATIONS = { fall: 1.2, rise: 1.2, shake: 1.2, grow: 1.2, shatter: 1.6, spin: 0.9, burn: 1.8, rain: 1.8, glow: 1.8, love: 1.8 };

export function effectFor(word) {
  let key = word.toLowerCase().replace(/^[^\p{L}]+|[^\p{L}]+$/gu, '');
  // Sung spellings such as "fallin'" mean "falling".
  if (key.endsWith('in') && !LOOKUP.has(key)) key += 'g';
  return LOOKUP.get(key) ?? null;
}

export const effectLength = effect => DURATIONS[effect] ?? 0;

/** How far a word is moved at a moment during fall, rise, shake or grow. */
export function motion(effect, elapsed) {
  const out = { x: 0, y: 0, scale: 1 };
  if (elapsed < 0 || elapsed >= 1.2) return out;
  const p = elapsed / 1.2;
  if (effect === 'fall') {
    if (p < 0.3) out.y = 70 * (p / 0.3) ** 2;
    else if (p < 0.7) { const q = (p - 0.3) / 0.4; out.y = 70 - 28 * Math.abs(Math.sin(q * Math.PI * 2)) * (1 - q); }
    else { const q = (p - 0.7) / 0.3; out.y = 70 * (1 - q * q * (3 - 2 * q)); }
  } else if (effect === 'rise') out.y = -50 * Math.sin(p * Math.PI);
  else if (effect === 'shake') out.x = 12 * Math.sin(p * Math.PI * 14) * (1 - p);
  else if (effect === 'grow') out.scale = 1 + 0.35 * Math.sin(p * Math.PI);
  return out;
}

const mix = (a, b, t) => a + (b - a) * Math.max(0, Math.min(1, t));

/** How a word looks `age` seconds after it is sung: it jumps up, overshoots and settles. */
export function pop(age, punch = 1) {
  const soft = Math.max(0, Math.min(1, age / 0.5));
  const eased = soft * soft * (3 - 2 * soft);
  let hard;
  if (age < 0) hard = { scale: 0.6, drop: 0.5, opacity: 0 };
  else if (age >= 0.36) hard = { scale: 1, drop: 0, opacity: 1 };
  else {
    const rise = 1 - (1 - Math.min(1, age / 0.13)) ** 3;
    const settle = Math.max(0, (age - 0.13) / 0.23);
    hard = {
      scale: age < 0.13 ? 0.6 + 0.62 * rise : 1.22 - 0.22 * settle * settle * (3 - 2 * settle),
      drop: 0.5 * (1 - rise), opacity: Math.min(1, age / 0.07),
    };
  }
  return { scale: mix(1, hard.scale, punch), drop: mix(0.16 * (1 - eased), hard.drop, punch),
           opacity: mix(eased, hard.opacity, punch) };
}

/** A glide with no overshoot at punch 0, a spring at punch 1. */
export function bounce(age, punch = 1) {
  const p = Math.max(0, Math.min(1, age / 0.7));
  const glide = 1 - (1 - p) ** 3;
  const spring = age <= 0 ? 0 : age >= 1 ? 1 : 1 - Math.exp(-9 * age) * Math.cos(13 * age);
  return glide + (spring - glide) * Math.max(0, Math.min(1, punch));
}

/** A repeatable pseudo-random number from 0 to 1. */
export function noise(n) {
  const x = Math.sin(n * 12.9898 + 4.1414) * 43758.5453;
  return x - Math.floor(x);
}

const ramp = (value, low, high) => Math.max(0, Math.min(1, (value - low) / (high - low)));

/** 0 calm to 1 intense, from how fast the words come and, when known, the tempo. As Intensity.swift,
 *  without the measured energy Windows has no source for. */
export function intensity(lines, tempo = null) {
  let words = 0, seconds = 0;
  for (let i = 0; i + 1 < lines.length; i += 1) {
    if (!lines[i].words.length) continue;
    words += lines[i].words.length;
    seconds += Math.min(6, Math.max(0, lines[i + 1].start - lines[i].start));
  }
  const pace = seconds > 5 ? ramp(words / seconds, 1.5, 3.5) : null;
  // Slow songs are often reported at double speed.
  const real = tempo > 140 && (seconds > 5 ? words / seconds : 0.5) < 0.5 ? tempo / 2 : tempo;
  const speed = real ? ramp(real, 80, 140) : null;
  if (pace === null) return speed ?? 0.35;
  return speed === null ? pace : (pace + speed) / 2;
}

export const intensityName = value => (value < 0.34 ? 'calm' : value < 0.67 ? 'medium' : 'intense');

const SKY = new Set('star stars sky moon night space galaxy satellite universe heaven dream dreams'.split(' '));

/** The style the Automatic choice picks for a song. */
export function automaticStyle(lines, punch) {
  const words = lines.flatMap(line => line.words);
  const sky = words.filter(w => SKY.has(w.text.toLowerCase().replace(/^[^\p{L}]+|[^\p{L}]+$/gu, ''))).length;
  if (sky >= 4 && sky / Math.max(1, words.length) > 0.015) return 'constellation';
  if (punch > 0.75) return lines.length % 2 === 0 ? 'flight' : 'lens';
  return 'messages';
}
