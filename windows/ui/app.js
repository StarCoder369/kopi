// The app window: a full-size preview of the chosen style, the style dock, the player and settings.
import { player, keyOf } from './core/player.js';
import { read, write, offsetFor, setOffset } from './core/settings.js';
import { parse } from './core/lrc.js';
import { song } from './core/timeline.js';
import { newestAfter } from './core/updates.js';
import { STYLES, AUTOMATIC } from './styles/index.js';
import { FONTS, loadFonts } from './styles/common.js';
import { backdrop } from './backdrop.js';
import { icon } from './icons.js';
import { prepare, drawStage, chosenStyle } from './stage.js';
import { DEMO_TRACK, DEMO_LRC } from './demo.js';
import { ACTIONS, keysOf, fromEvent, assign, describe } from './core/keys.js';
import { STEPS, playerLine } from './core/tour.js';
import { PLAYERS, SAYS, stateOf, advice, report } from './core/players.js';

const app = window.__TAURI__;
const $ = id => document.getElementById(id);
const invoke = (name, args) => (app ? app.core.invoke(name, args) : Promise.resolve(null));
let settings = read();
const demo = song(parse(DEMO_LRC, DEMO_TRACK.duration));
const music = app ? player(invoke, showSong) : null;
const started = performance.now();
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const all = [...STYLES, AUTOMATIC];

function save(changes) {
  settings = write(changes);
  app?.event.emit('settings');
  showChoice();
}

// MARK: - Stage

/** Milliseconds between preview pictures: 30 a second in front, 5 behind another window. */
const pause = () => (document.hasFocus() ? 1000 / 30 : 200);

/** Draws the next picture on the first screen refresh after the pause has nearly passed. */
function paced(since) {
  requestAnimationFrame(now => (now - since < pause() - 4 ? paced(since) : frame(now)));
}

function frame(now = performance.now()) {
  // A picture that fails to draw must not stop the ones after it.
  try { draw(); } catch (error) { console.error(error); }
  paced(now);
}

function draw() {
  const { context, width, height } = prepare($('stage'));
  const touring = step === null ? null : STEPS[step];
  // The tour performs the practice song, in the style that goes with each step.
  const live = !touring && music?.state.lyrics ? music.state : null;
  const lyrics = live?.lyrics ?? demo;
  const elapsed = (performance.now() - started) / 1000;
  const time = live ? live.position() + offsetFor(keyOf(live.track)) : elapsed % DEMO_TRACK.duration;
  const shown = touring ? { ...settings, style: touring.style } : settings;
  const style = chosenStyle(shown, lyrics);
  backdrop(context, { width, height, colors: style.colors, cover: touring ? null : music?.state.cover,
                      time: reduced.matches ? 0 : elapsed });
  // The words keep above the tour's own, or between the controls.
  const clear = touring ? [0, Math.min($('tour').offsetHeight, height * 0.6)] : full ? [0, 0] : [64, 150];
  drawStage(context, { lyrics, time, width, height, hue: live?.hue ?? 214, settings: shown, onDesktop: false,
                       clear, card: live ? { track: live.track, cover: live.cover } : null });
}

// MARK: - Full screen

let full = false, rest = 0;

/** Fills the screen with the style and nothing else. */
function setFull(on) {
  full = on;
  document.body.classList.toggle('full', on);
  if (on) showPanel(null);
  stir();
  invoke('full_screen', { on }).catch(() => {});
}

/** The pointer and the way out show while the mouse moves, then rest. */
function stir() {
  document.body.classList.remove('resting');
  clearTimeout(rest);
  if (full) rest = setTimeout(() => document.body.classList.add('resting'), 2500);
}

$('full').addEventListener('click', () => setFull(true));
$('leave').addEventListener('click', () => setFull(false));
addEventListener('mousemove', stir);

// MARK: - Tour

/** The tour's step, or null when it is not showing. */
let step = null;

function showStep(next) {
  step = next;
  $('tour').hidden = step === null;
  document.body.classList.toggle('touring', step !== null);
  if (step === null) return;
  const { title, text, picture, player: listening } = STEPS[step];
  $('tour-title').textContent = title;
  $('tour-text').textContent = text;
  $('tour-picture').hidden = !picture;
  $('tour-state').hidden = !listening;
  $('tour-state').textContent = playerLine(music?.state);
  $('tour-dots').replaceChildren(...STEPS.map((_, i) => el('i', '', i === step ? 'on' : '')));
  $('tour-dots').setAttribute('aria-label', `Step ${step + 1} of ${STEPS.length}`);
  const last = step === STEPS.length - 1;
  $('tour-back').hidden = step === 0;
  $('tour-next').textContent = last ? 'Start using kopi' : 'Continue';
  // Kept in place on the last step, so nothing above it moves.
  $('tour-skip').style.visibility = last ? 'hidden' : 'visible';
  // Starts the words' entrance again.
  const words = $('tour-words');
  words.style.animation = 'none';
  void words.offsetWidth;
  words.style.animation = '';
  $('tour-next').focus({ preventScroll: true });
}

function startTour() {
  showPanel(null);
  if (full) setFull(false);
  showStep(0);
}

function endTour() {
  showStep(null);
  save({ toured: true });
}

$('tour-next').addEventListener('click', () => (step === STEPS.length - 1 ? endTour() : showStep(step + 1)));
$('tour-back').addEventListener('click', () => showStep(step - 1));
$('tour-skip').addEventListener('click', endTour);

// MARK: - Dock and player

for (const style of all) {
  const button = document.createElement('button');
  button.type = 'button';
  button.dataset.style = style.id;
  button.title = style.name;
  button.setAttribute('aria-label', style.name);
  button.append(icon(style.id));
  button.addEventListener('click', () => save({ style: style.id }));
  $('dock').append(button);
}
for (const name of ['previous', 'next']) document.querySelector(`[data-control=${name}]`).append(icon(name));
$('shown').append(icon('power'));

function showChoice() {
  const style = all.find(item => item.id === settings.style) ?? AUTOMATIC;
  $('style-name').textContent = style.name;
  $('style-blurb').textContent = style.blurb;
  for (const button of $('dock').children) button.setAttribute('aria-pressed', button.dataset.style === style.id);
  $('shown').setAttribute('aria-pressed', settings.shown);
  showAside();
}

function showAside() {
  $('aside').hidden = !(settings.shown && music?.state.playing && music.state.lyrics);
}

let shownCover;

function showSong() {
  const state = music?.state;
  const track = state?.track;
  $('song-title').textContent = track ? track.title : 'Nothing playing';
  $('song-detail').textContent = !track ? state?.message || 'Play a song in Spotify or Apple Music'
    : state.message || `${track.artist}, ${track.player}`;
  for (const button of document.querySelectorAll('[data-control]')) button.disabled = !track;
  const playing = Boolean(track && state.playing);
  $('play').replaceChildren(icon(playing ? 'pause' : 'play'));
  $('play').setAttribute('aria-label', playing ? 'Pause' : 'Play');
  if (shownCover !== (state?.cover ?? null)) {
    shownCover = state?.cover ?? null;
    if (shownCover) {
      const picture = document.createElement('canvas');
      picture.width = picture.height = 88;
      picture.getContext('2d').drawImage(shownCover, 0, 0, 88, 88);
      $('cover').replaceChildren(picture);
    } else $('cover').replaceChildren(icon('note'));
  }
  showAside();
  showPlayers();
  $('tour-state').textContent = playerLine(state);
  if (open === 'song') showPanel('song');
}

$('show-me').addEventListener('click', () => invoke('step_aside'));
$('shown').addEventListener('click', () => save({ shown: !settings.shown }));
const control = action => invoke('control', { action }).catch(() => {});
for (const button of document.querySelectorAll('[data-control]')) {
  button.addEventListener('click', () => control(button.dataset.control));
}

// MARK: - Players

/** What Windows last listed in its media controls, or why it could not be asked. */
let seen = null, seenProblem = '';

for (const player of PLAYERS) {
  const button = document.createElement('button');
  button.type = 'button';
  button.className = 'player';
  button.dataset.player = player;
  button.append(Object.assign(document.createElement('i'), { ariaHidden: 'true' }), player);
  button.addEventListener('click', () => showPanel(open === 'players' ? null : 'players'));
  $('players').append(button);
}

function showPlayers() {
  for (const button of $('players').children) {
    const { player } = button.dataset;
    const state = stateOf(player, seen, music?.state.track);
    button.dataset.state = state;
    button.title = `${player}: ${SAYS[state]}. Click for details.`;
    button.setAttribute('aria-label', `${player}, ${SAYS[state]}`);
  }
}

/** Looks again every few seconds; the open Players panel follows. */
async function look() {
  try {
    const next = await invoke('media_seen');
    const changed = JSON.stringify(next) !== JSON.stringify(seen) || seenProblem;
    seen = next;
    seenProblem = '';
    if (changed) refreshPlayers();
  } catch (error) {
    if (seenProblem !== String(error)) { seenProblem = String(error); refreshPlayers(); }
  }
  if (app) setTimeout(look, 3000);
}

function refreshPlayers() {
  showPlayers();
  if (open === 'players') showPanel('players');
}

function playersPanel() {
  const rows = PLAYERS.map(player => row(player, el('span', SAYS[stateOf(player, seen, music?.state.track)], 'note')));
  const listed = (seen ?? []).map(one => el('span',
    `${one.app || '(no name)'}: ${one.player ?? 'ignored'}${one.problem ? `, ${one.problem}` : ''}`, 'note listed'));
  const copy = action('Copy details', async () => {
    try {
      await navigator.clipboard.writeText(report((await invoke('version')) ?? 'preview', seen, seenProblem));
      copy.textContent = 'Copied';
    } catch { copy.textContent = 'Could not copy'; }
  }, true);
  return [...rows, el('span', advice(seen, seenProblem)), el('h2', 'Windows media controls list'),
          ...(listed.length ? listed : [el('span', 'Nothing', 'note')]), copy,
          el('span', 'The copied text names programs, never songs.', 'note')];
}

// MARK: - Panels

const el = (tag, text, className) => {
  const node = document.createElement(tag);
  if (text) node.textContent = text;
  if (className) node.className = className;
  return node;
};

function row(label, ...controls) {
  const node = el('div', '', 'row');
  node.append(el('span', label), ...controls);
  return node;
}

function toggle(label, value, change) {
  const button = el('button', '', 'switch');
  button.type = 'button';
  button.setAttribute('role', 'switch');
  button.setAttribute('aria-checked', value);
  button.setAttribute('aria-label', label);
  button.addEventListener('click', () => {
    const next = button.getAttribute('aria-checked') !== 'true';
    button.setAttribute('aria-checked', next);
    change(next);
  });
  return row(label, button);
}

function choices(label, options, value, change) {
  const node = el('div', '', 'stack');
  const list = el('div', '', 'choices');
  list.setAttribute('role', 'group');
  list.setAttribute('aria-label', label);
  for (const [id, name] of options) {
    const button = el('button', name);
    button.type = 'button';
    button.setAttribute('aria-pressed', id === value);
    button.addEventListener('click', () => {
      for (const other of list.children) other.setAttribute('aria-pressed', other === button);
      change(id);
    });
    list.append(button);
  }
  node.append(el('span', label), list);
  return node;
}

function slider(label, [min, max, step], value, describe, change) {
  const node = el('div', '', 'stack');
  const shown = el('span', describe(value), 'note');
  const input = el('input');
  Object.assign(input, { type: 'range', min, max, step, value });
  input.setAttribute('aria-label', label);
  input.addEventListener('input', () => { shown.textContent = describe(Number(input.value)); change(Number(input.value)); });
  node.append(row(label, shown), input);
  return node;
}

function action(label, run, strong) {
  const button = el('button', label, strong ? 'strong' : '');
  button.type = 'button';
  button.addEventListener('click', run);
  return button;
}

const set = name => value => save({ [name]: value });

function lookPanel() {
  const color = el('div', '', 'stack');
  const drawColor = () => color.replaceChildren(...(settings.matchSong ? [] : [slider('Accent color', [0, 359, 1],
    settings.accentHue, v => `${v}°`, set('accentHue'))]));
  drawColor();
  return [
    choices('Message layout', [['playful', 'Playful'], ['right', 'Right'], ['left', 'Left'], ['center', 'Center'], ['spread', 'Spread']],
            settings.layout, set('layout')),
    slider('Message size', [14, 48, 1], settings.textSize, v => `${v} px`, set('textSize')),
    choices('Typeface', Object.entries(FONTS).map(([id, [name]]) => [id, name]), settings.font, set('font')),
    toggle('Give each song its cover color', settings.matchSong, value => { save({ matchSong: value }); drawColor(); }),
    color,
    choices('Map colors', [['dark', 'Dark'], ['light', 'Light']], settings.mapColors, set('mapColors')),
    toggle('Map cards in Messages', settings.showMaps, set('showMaps')),
    toggle('Words appear as they are sung', settings.wordByWord, set('wordByWord')),
    toggle('Word effects', settings.wordEffects, set('wordEffects')),
    toggle('Darken the screen behind type styles', settings.darkStage, set('darkStage')),
    toggle('Album cover behind your windows while music plays', settings.coverWallpaper, set('coverWallpaper')),
    toggle('Edge light', settings.edgeLight, set('edgeLight')),
  ];
}

// MARK: - Shortcut keys

/** The action whose keys are being recorded, and how to stop. */
let recording = null;

function register(problem, on = settings.shortcuts) {
  return invoke('set_shortcuts', { on, keys: Object.entries(keysOf(settings.keys)) })
    .then(() => { problem.textContent = ''; })
    .catch(error => { problem.textContent = String(error); });
}

function stopRecording() {
  if (!recording) return;
  const { problem, node } = recording;
  recording = null;
  register(problem);
  drawKeys(node, problem);
}

function drawKeys(node, problem) {
  const keys = keysOf(settings.keys);
  node.replaceChildren(el('span', 'Click a shortcut, then press the new keys. Escape cancels; Delete clears.', 'note'),
    ...ACTIONS.map(([id, name]) => {
      const waiting = recording?.id === id;
      const button = action(waiting ? 'Press keys' : describe(keys[id]), () => {
        recording = { id, node, problem };
        // Otherwise pressing a shortcut in use would run it instead of being recorded.
        register(problem, false);
        drawKeys(node, problem);
      });
      button.className = waiting ? 'key strong' : 'key';
      button.setAttribute('aria-label', `${name}: ${describe(keys[id])}`);
      return row(name, button);
    }),
    action('Restore the usual keys', () => { recording = null; save({ keys: {} }); register(problem); drawKeys(node, problem); }),
    el('span', 'On many European keyboards Ctrl Alt types extra characters; choose other keys there.', 'note'),
    problem);
}

addEventListener('keydown', event => {
  if (!recording) return;
  event.preventDefault();
  event.stopImmediatePropagation();
  const { id } = recording;
  const bare = !(event.ctrlKey || event.altKey || event.metaKey || event.shiftKey);
  if (event.key === 'Escape') return stopRecording();
  const combo = bare && (event.key === 'Delete' || event.key === 'Backspace') ? '' : fromEvent(event);
  if (combo === null) return;
  save({ keys: assign(settings.keys, id, combo) });
  stopRecording();
}, true);
// Clicking away ends the recording, so the shortcuts come back.
addEventListener('blur', () => stopRecording());

function settingsPanel() {
  const displays = el('div', '', 'stack');
  invoke('monitors').then(names => {
    if (!names || names.length < 2) return;
    displays.append(choices('Display', [['', 'Main'], ...names.map((name, i) => [name, `Display ${i + 1}`])],
      settings.display, value => { save({ display: value }); invoke('set_display', { name: value }).catch(() => {}); }));
  }).catch(() => {});
  const startup = el('div', '', 'stack');
  const failed = el('span', '', 'note');
  invoke('autostart').then(on => {
    if (on === null) return;
    startup.append(toggle('Start kopi when you sign in', on,
      value => invoke('set_autostart', { on: value }).then(() => { failed.textContent = ''; })
        .catch(error => { failed.textContent = String(error); })), failed);
  }).catch(() => {});
  const problem = el('span', '', 'note');
  const keys = el('div', '', 'stack');
  drawKeys(keys, problem);
  const status = el('span', '', 'note');
  const get = action('Get the new version', () => invoke('open_downloads'), true);
  get.hidden = true;
  const check = action('Check for updates', async () => {
    status.textContent = 'Checking';
    get.hidden = true;
    try {
      const installed = (await invoke('version')) ?? '0.0.0';
      const reply = await fetch('https://api.github.com/repos/amnotpopichu/kopi/releases?per_page=30',
        { signal: AbortSignal.timeout(10_000) });
      if (!reply.ok) throw new Error();
      const found = newestAfter(installed, await reply.json());
      status.textContent = found ? `Version ${found} is available. You have ${installed}.` : `${installed} is the newest.`;
      get.hidden = !found;
    } catch { status.textContent = 'Could not reach GitHub. Try again later.'; }
  });
  const updates = el('div', '', 'stack');
  updates.append(check, status, get);
  return [
    action('Show the tour again', startTour),
    toggle('Show lyrics on the desktop', settings.shown, set('shown')),
    toggle('Hide lyrics when music is paused', settings.hideWhenQuiet, set('hideWhenQuiet')),
    toggle('Keep screen on while music plays', settings.keepAwake, set('keepAwake')),
    displays,
    startup,
    toggle('Keyboard shortcuts', settings.shortcuts, value => {
      save({ shortcuts: value });
      register(problem);
    }),
    keys,
    el('h2', 'Updates'),
    updates,
    el('span', "To find lyrics, the song's title and artist go to NetEase, and with its album and length to LRCLIB. "
      + 'A NetEase song number goes to the AMLL database on GitHub.', 'note'),
  ];
}

function songPanel() {
  const track = music?.state.track;
  if (!track) return [el('span', 'Play a song to adjust its timing.', 'note')];
  const key = keyOf(track);
  const describe = v => (v === 0 ? 'As supplied' : `${Math.abs(v).toFixed(1)} s ${v > 0 ? 'earlier' : 'later'}`);
  const timing = slider('Word timing', [-5, 5, 0.1], offsetFor(key), describe, value => {
    setOffset(key, value);
    app?.event.emit('settings');
  });
  return [el('strong', track.title), el('span', track.artist, 'note'), timing,
          action('Reset timing', () => {
            setOffset(key, 0);
            app?.event.emit('settings');
            // Forgetting which song is shown makes the panel draw again, with the slider back at zero.
            shownSong = '';
            showPanel('song');
          }),
          el('span', 'Move words earlier if they trail the singing.', 'note')];
}

const PANELS = { look: ['Look', lookPanel], settings: ['Settings', settingsPanel], song: ['This song', songPanel],
                 players: ['Players', playersPanel] };
let open = null, shownSong = '';

function showPanel(id) {
  if (id !== 'settings') stopRecording();
  // The song panel is redrawn only for a new song, so a slider is not pulled from under the pointer.
  const key = keyOf(music?.state.track);
  const same = id === open && id === 'song' && key === shownSong;
  open = id;
  shownSong = key;
  $('panel').hidden = !id;
  for (const button of document.querySelectorAll('[data-panel]')) button.setAttribute('aria-expanded', button.dataset.panel === id);
  if (!id || same) return;
  $('panel-title').textContent = PANELS[id][0];
  $('panel-body').replaceChildren(...PANELS[id][1]());
}

for (const button of document.querySelectorAll('[data-panel]')) {
  button.addEventListener('click', () => showPanel(open === button.dataset.panel ? null : button.dataset.panel));
}
$('close').addEventListener('click', () => showPanel(null));

// A button clicked with the mouse lets go of the keyboard, so Space and the arrows keep working.
// One reached with the keyboard keeps it.
addEventListener('click', event => {
  if (event.detail > 0 && step === null) event.target.closest('button')?.blur();
});

addEventListener('keydown', event => {
  // During the tour only its own keys work: Enter continues and Escape skips.
  if (step !== null) {
    if (event.key === 'Escape') endTour();
    else if (event.key === 'Enter' && !event.target.closest('button')) $('tour-next').click();
    return;
  }
  if (event.key === 'F11') { event.preventDefault(); setFull(!full); }
  else if (event.key === 'Escape') { if (full) setFull(false); else showPanel(null); }
  else if (event.target.closest('button, input')) return;
  else if (event.key === ' ') { event.preventDefault(); control('toggle'); }
  else if (event.key === 'ArrowRight' || event.key === 'ArrowLeft') {
    const at = Math.max(0, all.findIndex(style => style.id === settings.style));
    save({ style: all[(at + (event.key === 'ArrowRight' ? 1 : all.length - 1)) % all.length].id });
  }
});

// The tray and the shortcuts change settings from outside this window.
app?.event.listen('settings', () => {
  const before = JSON.stringify(settings);
  settings = read();
  if (JSON.stringify(settings) === before) return;
  showChoice();
  if (open && open !== 'song') showPanel(open);
});

shownCover = undefined;
loadFonts();
showChoice();
showSong();
music?.poll();
showPlayers();
look();
if (!settings.toured) startTour();
frame();
