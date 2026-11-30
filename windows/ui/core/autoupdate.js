// The daily look for a newer version, and installing it once the music has stopped for a while.
import { findUpdate } from './updates.js';

const DAY = 24 * 60 * 60 * 1000;
/** Music must have been stopped this long before kopi closes to update. */
export const QUIET = 10 * 60 * 1000;

/** What to do now: 'check', 'install' or nothing. */
export function due({ autoCheck, autoInstall }, { checked, found, quietSince }, now) {
  if (!autoCheck) return null;
  if (found && autoInstall) return quietSince !== null && now - quietSince >= QUIET ? 'install' : null;
  return now - checked >= DAY ? 'check' : null;
}

/** `busy` is true while kopi must not close; `found` says a newer version waits to be installed by hand. */
export function updates(app, { settings, busy, found }) {
  const state = { checked: 0, found: null, quietSince: null };
  let working = false;
  setInterval(async () => {
    const now = Date.now();
    state.quietSince = busy() ? null : state.quietSince ?? now;
    if (working) return;
    const next = due(settings(), state, now);
    if (!next) return;
    working = true;
    try {
      if (next === 'check') {
        state.checked = now;
        state.found = await findUpdate(await app.core.invoke('version'));
        if (state.found && !settings().autoInstall) found(state.found);
      } else await app.core.invoke('install_update', { version: state.found, quietly: true });
    } catch (error) {
      console.error(error);
      // Looked for again tomorrow, so a failing download is not repeated every minute.
      state.found = null;
    }
    working = false;
  }, 60_000);
}
