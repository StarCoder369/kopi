import { messages } from './messages.js';
import { cut } from './cut.js';
import { rings } from './rings.js';
import { lens } from './lens.js';
import { wall } from './wall.js';
import { flight } from './flight.js';
import { orbit } from './orbit.js';
import { constellation } from './constellation.js';
import { river } from './river.js';
import { walk } from './walk.js';

/** Every style, in the order they are listed. `dark` styles may darken the desktop behind them. */
export const STYLES = [
  { id: 'messages', name: 'Messages', blurb: 'The song as a conversation.', colors: ['#030917', '#17479e'], draw: messages },
  { id: 'river', name: 'Lotus river', blurb: 'Words surface on lotus leaves along a painted river.', colors: ['#08170f', '#406e66'], draw: river },
  { id: 'constellation', name: 'Constellation', blurb: 'Every word becomes a star.', colors: ['#02030a', '#212173'], draw: constellation },
  { id: 'flight', name: 'Fly-through', blurb: 'The camera flies through solid lettering.', colors: ['#03030b', '#2b1f80'], draw: flight, dark: true },
  { id: 'orbit', name: 'Orbit', blurb: 'The word sits inside a turning globe.', colors: ['#02070a', '#0a4757'], draw: orbit, dark: true },
  { id: 'cut', name: 'Cut sheet', blurb: 'Blocks of color slam in, one for every word.', colors: ['#120508', '#d93329'], draw: cut },
  { id: 'rings', name: 'Ring around', blurb: 'Rings of lettering turn to bring each word to the top.', colors: ['#06030f', '#3b1f75'], draw: rings, dark: true },
  { id: 'lens', name: 'Lens stack', blurb: 'Three words bulging through a lens.', colors: ['#050203', '#471224'], draw: lens, dark: true },
  { id: 'wall', name: 'Word wall', blurb: 'Words land one by one on a drifting wall.', colors: ['#03080f', '#124066'], draw: wall, dark: true },
  { id: 'walk', name: 'Map walk', blurb: 'A walk north through real streets, one stride for every line.', colors: ['#050912', '#243d59'], draw: walk },
];

export const AUTOMATIC = { id: 'automatic', name: 'Automatic', blurb: "Chooses a style from each song's words and pace.",
                           colors: ['#020e0d', '#0d664d'] };

export const styleWith = id => STYLES.find(style => style.id === id) ?? STYLES[0];
