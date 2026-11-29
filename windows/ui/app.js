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
  const live = music?.state.lyrics ? music.state : null;
  const lyrics = live?.lyrics ?? demo;
  const elapsed = (performance.now() - started) / 1000;
  const time = live ? live.position() + offsetFor(keyOf(live.track)) : elapsed % DEMO_TRACK.duration;
  const style = chosenStyle(settings, lyrics);
  backdrop(context, { width, height, colors: style.colors, cover: music?.state.cover,
                      time: reduced.matches ? 0 : elapsed });
  drawStage(context, { lyrics, time, width, height, hue: live?.hue ?? 214, settings, onDesktop: false,
                       clear: [64, 150], card: live ? { track: live.track, cover: live.cover } : null });
}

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
  if (open === 'song') showPanel('song');
}

$('show-me').addEventListener('click', () => invoke('step_aside'));
$('shown').addEventListener('click', () => save({ shown: !settings.shown }));
const control = action => invoke('control', { action }).catch(() => {});
for (const button of document.querySelectorAll('[data-control]')) {
  button.addEventListener('click', () => control(button.dataset.control));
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
    toggle('Words appear as they are sung', settings.wordByWord, set('wordByWord')),
    toggle('Word effects', settings.wordEffects, set('wordEffects')),
    toggle('Darken the screen behind type styles', settings.darkStage, set('darkStage')),
    toggle('Edge light', settings.edgeLight, set('edgeLight')),
  ];
}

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
  keys.append(row('Show or hide lyrics', el('kbd', 'Ctrl Alt L')), row('Next style', el('kbd', 'Ctrl Alt N')),
              row('Edge light', el('kbd', 'Ctrl Alt E')), problem);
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
    toggle('Show lyrics on the desktop', settings.shown, set('shown')),
    toggle('Hide lyrics when music is paused', settings.hideWhenQuiet, set('hideWhenQuiet')),
    displays,
    startup,
    toggle('Keyboard shortcuts', settings.shortcuts, value => {
      save({ shortcuts: value });
      invoke('set_shortcuts', { on: value }).then(() => { problem.textContent = ''; })
        .catch(error => { problem.textContent = String(error); });
    }),
    keys,
    el('h2', 'Updates'),
    updates,
    el('span', "To find lyrics, the song's title, artist, album and length are sent to LRCLIB.", 'note'),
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
          action('Reset timing', () => { setOffset(key, 0); app?.event.emit('settings'); showPanel('song'); }),
          el('span', 'Move words earlier if they trail the singing.', 'note')];
}

const PANELS = { look: ['Look', lookPanel], settings: ['Settings', settingsPanel], song: ['This song', songPanel] };
let open = null, shownSong = '';

function showPanel(id) {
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
addEventListener('click', event => { if (event.detail > 0) event.target.closest('button')?.blur(); });

addEventListener('keydown', event => {
  if (event.key === 'Escape') showPanel(null);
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
frame();
