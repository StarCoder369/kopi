import test from 'node:test';
import assert from 'node:assert/strict';
import { parse } from '../ui/core/lrc.js';
import { song, presence, visible } from '../ui/core/timeline.js';
import { playbackClock } from '../ui/core/clock.js';
import { lyricsFor } from '../ui/core/lyrics.js';

const held = parse('[00:10.00]stay with me\n[00:15.00]next', 20)[0].words;

test('early words keep a normal pace and the last is held', () => {
  assert.ok(held[0].end - held[0].start < 0.4);
  assert.ok(held[2].end - held[2].start > 3);
});

test('a long gap is not one endless note', () => {
  const [word] = parse('[00:10.00]stay\n[00:40.00]next', 50)[0].words;
  assert.ok(word.end - word.start <= 4.31);
});

test('offsets, repeated tags and word tags', () => {
  const lines = parse('[offset:1000]\n[00:05.00][00:09.00]<00:05.10>paper kites', 20);
  assert.deepEqual(lines.map(l => l.start), [4, 8]);
  assert.equal(lines[0].text, 'paper kites');
});

const once = song(parse('[00:10.00]stay here\n[00:30.00]and go', 40));

test('styles leave through a long pause and return', () => {
  assert.equal(presence(once, 5), 0);
  assert.equal(presence(once, 11), 1);
  assert.equal(presence(once, 22), 0);
  assert.equal(presence(once, 30), 1);
  assert.equal(presence(once, 200), 0);
});

test('messages clear in a pause and old ones stay gone', () => {
  assert.equal(visible(once, 22).length, 0);
  assert.deepEqual(visible(once, 30.2).map(b => b.id), [1]);
});

test('phrases hold at most a few slow words', () => {
  const track = song(parse('[00:01.00]one two three four five six seven eight', 20));
  assert.equal(track.stops.of.length, 8);
  assert.ok(track.stops.members.every(m => m.length >= 1));
});

test('the clock smooths small drift and snaps on a seek', () => {
  const clock = playbackClock();
  clock.report(10, 0, true, true);
  clock.report(11.2, 1, true);
  assert.ok(Math.abs(clock.position(1) - 11.07) < 0.001);
  clock.report(60, 2, true);
  assert.equal(clock.position(2), 60);
  clock.report(61, 3, false);
  assert.equal(clock.position(9), 61);
});

test('search picks the version closest in length', async () => {
  const request = async url => url.includes('/get?')
    ? { status: 404 }
    : { status: 200, ok: true, json: async () => [
        { duration: 300, syncedLyrics: '[00:01.00]wrong one' },
        { duration: 101, syncedLyrics: '[00:01.00]right one' },
      ] };
  const answer = await lyricsFor({ title: 'a', artist: 'b', album: '', duration: 100 }, request);
  assert.equal(answer.lines[0].text, 'right one');
});
