// kopi's own simple line icons.
const PATHS = {
  messages: '<path d="M4 6a3 3 0 0 1 3-3h7a3 3 0 0 1 3 3v3a3 3 0 0 1-3 3H8l-4 3v-3z"/><path d="M10 15.5a3 3 0 0 0 3 2.500h3l4 3v-3.300a3 3 0 0 0 1-2.200v-3a3 3 0 0 0-1.500-2.600"/>',
  river: '<path d="M3 9c3-3 5 3 9 0s6-1 9-1M3 15c3-3 5 3 9 0s6-1 9-1"/><circle cx="8" cy="19.500" r="1"/>',
  constellation: '<path d="M5 18l4-9 6 4 5-8"/><circle cx="5" cy="18" r="1.800"/><circle cx="9" cy="9" r="1.800"/><circle cx="15" cy="13" r="1.800"/><circle cx="20" cy="5" r="1.800"/>',
  flight: '<path d="M21 3L3 10.500l7 2.500 2.500 7z"/><path d="M10 13l11-10"/>',
  orbit: '<circle cx="12" cy="12" r="5"/><ellipse cx="12" cy="12" rx="10" ry="4" transform="rotate(-22 12 12)"/>',
  cut: '<path d="M4 4h6v16H4zM10 4h10v7H10zM10 11h7v9h-7z"/>',
  rings: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.200"/>',
  lens: '<path d="M8 6h8M5 12h14M8 18h8"/><path d="M3 4c-1.500 5-1.500 11 0 16M21 4c1.500 5 1.500 11 0 16"/>',
  wall: '<path d="M3 5h8v5H3zM13 5h8v5h-8zM3 14h5v5H3zM10 14h11v5H10z"/>',
  walk: '<path d="M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2zM9 4v14M15 6v14"/>',
  automatic: '<path d="M4 20L15 9M17 3v3M17 12v3M11 9h3M20 9h2M13.500 5.500l1 1M20.500 12.500l-1-1M20.500 5.500l-1 1"/>',
  previous: '<path fill="currentColor" d="M11 12l9-6v12zM3 12l9-6v12z"/>',
  next: '<path fill="currentColor" d="M13 12L4 6v12zM21 12l-9-6v12z"/>',
  play: '<path fill="currentColor" d="M7 4.500v15L20 12z"/>',
  pause: '<path fill="currentColor" d="M6.500 5h4v14h-4zM13.500 5h4v14h-4z"/>',
  power: '<path d="M12 3v9M7 6.500a8 8 0 1 0 10 0"/>',
  note: '<path d="M9 18V5l10-2v13"/><circle cx="6.500" cy="18" r="2.500"/><circle cx="16.500" cy="16" r="2.500"/>',
};

export function icon(name) {
  const box = document.createElement('span');
  box.className = 'icon';
  box.setAttribute('aria-hidden', 'true');
  box.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${PATHS[name] ?? PATHS.note}</svg>`;
  return box;
}
