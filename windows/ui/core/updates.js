// Finds a newer Windows release. Windows releases are tagged windows-v1.2.3.

const parts = version => version.split('.').map(Number);

export function newer(a, b) {
  const x = parts(a), y = parts(b);
  for (let i = 0; i < 3; i += 1) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0);
  return false;
}

/** The newest published version above `installed`, or null. */
export function newestAfter(installed, releases) {
  const best = releases.filter(release => !release.draft)
    .map(release => /^windows-v(\d+\.\d+\.\d+)$/.exec(release.tag_name)?.[1])
    .filter(Boolean)
    .reduce((found, version) => (newer(version, found) ? version : found), installed);
  return best === installed ? null : best;
}
