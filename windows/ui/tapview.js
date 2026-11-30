// Tap along with the song to time its words. From TapView.swift.
import { tapSession } from './core/tap.js';
import { tapped } from './core/settings.js';
import { keyOf } from './core/player.js';

const $ = id => document.getElementById(id);
const make = (tag, text, className) => Object.assign(document.createElement(tag),
  { textContent: text ?? '', className: className ?? '' });

/** `music` is the player being followed; `control` presses its buttons; `saved` runs after saving. */
export function tapView({ music, control, saved }) {
  let session = null, key = '', unit = 'words', timer = 0;

  const open = () => !$('tapping').hidden;

  function begin(position = music.state.position()) {
    key = keyOf(music.state.track);
    session = music.state.lines ? tapSession(music.state.lines, unit, position) : null;
    draw();
  }

  function draw() {
    const { track, playing } = music.state;
    $('tap-song').textContent = track ? `${track.title}, ${track.artist}` : 'Nothing playing';
    $('tap-how').textContent = unit === 'words' ? 'Press Space as each highlighted word is sung.'
      : 'Press Space as each highlighted line begins.';
    $('tap-paused').hidden = playing;
    for (const button of $('tap-units').children) button.setAttribute('aria-pressed', button.dataset.unit === unit);
    $('tap-save').disabled = !session?.done;
    $('tap-count').textContent = session ? `${session.done} tapped, ${session.remaining} left` : '';
    if (!session) return $('tap-lines').replaceChildren(make('span', 'Waiting for lyrics', 'note'));
    const target = session.next;
    // The line being tapped, with the one before and the two after.
    const sung = session.lines.map((line, i) => (line.words.length ? i : -1)).filter(i => i >= 0);
    const at = target ? sung.indexOf(target.line) : sung.length;
    const rows = sung.slice(Math.max(0, at - 1), at + 3).map(index => {
      const line = session.lines[index];
      if (index !== target?.line) return make('p', line.text, 'other');
      const row = make('p', '', 'current');
      line.words.forEach((word, i) => {
        if (i && word.spaceBefore !== false) row.append(' ');
        const current = unit === 'lines' || i === target.word;
        row.append(make('span', word.text, current ? 'now' : i < target.word ? 'done' : ''));
      });
      return row;
    });
    if (!target) rows.unshift(make('p', 'All done. Save to keep your timing.', 'current'));
    $('tap-lines').replaceChildren(...rows);
  }

  /** A new song ends this one's session without saving; late lyrics start one if nothing is tapped. */
  function watch() {
    if (keyOf(music.state.track) !== key) return close();
    if (!session && music.state.lines) begin();
    else if (!$('tap-paused').hidden !== !music.state.playing) draw();
  }

  function close() {
    clearInterval(timer);
    $('tapping').hidden = true;
    document.body.classList.remove('timing');
  }

  function start() {
    $('tapping').hidden = false;
    document.body.classList.add('timing');
    begin();
    clearInterval(timer);
    timer = setInterval(watch, 300);
    $('tap-now').focus({ preventScroll: true });
  }

  function tap() {
    if (!music.state.playing || !session) return;
    session.tap(music.state.position());
    draw();
  }
  const undo = () => { session?.undo(); draw(); };

  for (const button of $('tap-units').children) {
    button.addEventListener('click', () => { unit = button.dataset.unit; begin(); });
  }
  // Pressed, not clicked, so the moment is not delayed until the button comes up.
  $('tap-now').addEventListener('pointerdown', tap);
  $('tap-undo').addEventListener('click', undo);
  $('tap-restart').addEventListener('click', () => { control('restart'); begin(0); });
  $('tap-cancel').addEventListener('click', close);
  $('tap-save').addEventListener('click', () => {
    if (session?.done) {
      try { tapped.set(key, session.result()); } catch {
        $('tap-count').textContent = 'Could not save: no room left. Remove timing from another song.';
        return;
      }
      saved();
    }
    close();
  });

  /** The keys while tapping. True when the view is open and has taken the key. */
  function key_(event) {
    if (!open()) return false;
    if (event.code === 'Space') { event.preventDefault(); if (!event.repeat) tap(); }
    else if (event.key === 'Backspace') { event.preventDefault(); undo(); }
    else if (event.key === 'Escape') close();
    return true;
  }

  return { start, close, open, key: key_ };
}
