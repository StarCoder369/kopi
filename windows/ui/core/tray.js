// What the tray menu shows: the song, and which entries are ticked.
export function trayState(settings, track) {
  const switches = { toggle: settings.shown, edge: settings.edgeLight, effects: settings.wordEffects,
                     maps: settings.showMaps, awake: settings.keepAwake, cover: settings.coverWallpaper };
  return { song: track ? `${track.title}, ${track.artist}` : '',
           on: [settings.style, ...Object.keys(switches).filter(name => switches[name])] };
}
