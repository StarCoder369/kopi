// What kopi can tell about the two players it follows, from the Windows media controls.
export const PLAYERS = ['Spotify', 'Apple Music'];

/** 'following' the song on screen, 'open' to Windows' media controls, or 'missing' from them. */
export function stateOf(player, seen, track) {
  if (track?.player === player) return 'following';
  return seen?.some(one => one.player === player) ? 'open' : 'missing';
}

export const SAYS = { following: 'following its song', open: 'seen, not followed', missing: 'not seen' };

/** One line saying what is wrong, or what to try. */
export function advice(seen, problem) {
  if (problem) return `Windows could not be asked: ${problem}`;
  if (!seen) return 'Asking Windows';
  const mine = seen.filter(one => one.player);
  if (!mine.length) {
    return seen.length
      ? 'Windows reports other programs, but neither player. Music in a web browser is not followed.'
      : 'Windows reports no media at all. Open the Spotify or Apple Music app and press play.';
  }
  const broken = mine.find(one => one.problem);
  if (broken) return `${broken.player} could not be read: ${broken.problem}`;
  if (!mine.some(one => one.titled)) return `${mine[0].player} is open but names no song yet. Press play.`;
  return 'The player is being read.';
}

/** The text to copy into a report: program names and states, never song names. */
export function report(version, seen, problem) {
  const lines = (seen ?? []).map(one => `${one.app || '(no name)'} | ${one.player ?? 'ignored'} | `
    + `${one.playing ? 'playing' : 'not playing'} | ${one.titled ? 'has a song' : 'no song'}`
    + (one.problem ? ` | ${one.problem}` : ''));
  return [`kopi for Windows ${version}`, advice(seen, problem), ...lines].join('\n');
}

/** The picture in a reply to `player_icon`: raw pixels or a picture file. Null when there is none. */
export async function playerPicture(reply) {
  if (!reply?.byteLength) return null;
  const bytes = new Uint8Array(reply);
  if (String.fromCharCode(...bytes.slice(0, 4)) !== 'RGBA') return createImageBitmap(new Blob([bytes]));
  const sizes = new DataView(bytes.buffer, bytes.byteOffset + 4, 8);
  const width = sizes.getUint32(0, true), height = sizes.getUint32(4, true);
  if (bytes.length !== 12 + width * height * 4) return null;
  return createImageBitmap(new ImageData(new Uint8ClampedArray(bytes.slice(12)), width, height));
}
