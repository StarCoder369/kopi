#!/usr/bin/env python3
"""Measures a build's processor and memory use while it plays the practice song.

    scripts/measure.py <Kopi.app> [case name filter ...]

It shows lyrics on the screen while it runs. Settings are passed as launch arguments, which
override the saved ones for that run only. Leave the Mac alone and the screen awake.
"""
import os, re, subprocess, sys, time

app = os.path.abspath(sys.argv[1])
binary = app + '/Contents/MacOS/Kopi'

def pid(pattern, exact=False):
    found = subprocess.run(['pgrep', '-x' if exact else '-f', pattern], capture_output=True, text=True).stdout.split()
    return found[0] if found else None

def seconds(process):
    text = subprocess.run(['ps', '-o', 'time=', '-p', process], capture_output=True, text=True).stdout.strip()
    total = 0.0
    for part in text.split(':'):
        total = total * 60 + float(part)
    return total

def memory(process):
    text = subprocess.run(['footprint', process], capture_output=True, text=True).stdout
    found = re.search(r'Footprint: (\d+ \w+)', text)
    return found.group(1) if found else '?'

def run(label, args, wait=8, sample=15):
    subprocess.run(['pkill', '-f', binary]); time.sleep(1.5)
    subprocess.run(['open', '-n', '-g', app, '--args', *args]); time.sleep(wait)
    kopi, server = pid(binary), pid('WindowServer', exact=True)
    if not kopi:
        print(f'{label:28s} did not start'); return
    a, w = seconds(kopi), seconds(server)
    time.sleep(sample)
    print(f'{label:28s} app {100 * (seconds(kopi) - a) / sample:5.1f}%   '
          f'windowserver {100 * (seconds(server) - w) / sample:5.1f}%   memory {memory(kopi)}', flush=True)

overlay = ['--demo', '--no-window', '-mode', 'Over the desktop', '-edgeLight', 'NO', '-listen', 'NO',
           '-coverWallpaper', 'NO', '-welcomed', 'YES', '-autoCheck', 'NO', *os.environ.get('KOPI_ARGS', '').split()]
cases = {
    'Messages, left column': overlay + ['-theme', 'Messages', '-layout', 'Left column'],
    'Messages, playful': overlay + ['-theme', 'Messages', '-layout', 'Full screen, playful'],
    **{name: overlay + ['-theme', name] for name in
       ['Fly-through', 'Constellation', 'Word wall', 'Lens stack', 'Orbit', 'Map walk',
        'Lotus river', 'Cut sheet', 'Ring around']},
    'Messages and edge light': overlay + ['-theme', 'Messages', '-layout', 'Left column', '-edgeLight', 'YES'],
    'kopi window open': ['--demo', '-theme', 'Messages', '-welcomed', 'YES', '-autoCheck', 'NO', '-listen', 'NO'],
    'idle, no demo': ['--no-window', '-edgeLight', 'NO', '-autoCheck', 'NO'],
}
for name, args in cases.items():
    if len(sys.argv) < 3 or any(part in name for part in sys.argv[2:]):
        run(name, args)
subprocess.run(['pkill', '-f', binary])
