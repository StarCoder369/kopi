// The first-run tour's five steps. Ported from the Mac's Welcome.swift, worded for Windows.
export const STEPS = [
  { style: 'flight', title: 'Welcome to kopi',
    text: 'Lyrics that move across your screen, in time with your music.' },
  { style: 'messages', title: 'Play a song', player: true,
    text: 'Start something in Spotify or Apple Music. kopi finds it by itself.' },
  { style: 'constellation', title: 'Switch windows to see it', picture: true,
    text: 'Your lyrics live on the desktop. While this window is in front they step aside, so you can change '
      + 'things. Click another app or press Alt+Tab and they appear.' },
  { style: 'wall', title: 'Control it from the tray',
    text: 'The kopi icon by the clock turns lyrics on and off and changes style without opening this window. '
      + 'If you do not see it, click the small arrow beside the clock.' },
  { style: 'lens', title: 'Make it yours',
    text: 'Pick a style from the row at the bottom. Look changes size, colors and type. Settings covers '
      + 'startup, shortcuts and updates.' },
];

/** What the second step says about the player. */
export const playerLine = state => (state?.track
  ? state.lyrics ? 'Playing: lyrics found' : 'Song found'
  : 'Waiting for a song');
