#!/usr/bin/env python3
"""Makes the Windows app's maps, once, from OpenStreetMap through the public Overpass service.

    scripts/maps.py            fetches every place in Places.swift that has no file yet
    scripts/maps.py --places   only rewrites windows/ui/core/place-list.js

Streets, parks and water around each place are kept as whole metres from its middle, with a walk along
real streets from south to north. No buildings. Data (c) OpenStreetMap contributors, ODbL.
"""
import heapq, json, math, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'windows/ui/maps')
HALF = 800          # metres kept on each side of the middle
HOSTS = ['https://overpass-api.de', 'https://overpass.kumi.systems', 'https://overpass.private.coffee']
# `--host <url>` asks another public Overpass server first; `--only` asks no other.
# `--reverse` starts from the end of the list, so two runs can work towards each other.
if '--host' in sys.argv:
    HOSTS.insert(0, sys.argv[sys.argv.index('--host') + 1])
    if '--only' in sys.argv:
        del HOSTS[1:]
CLASSES = {'motorway': 4, 'trunk': 4, 'primary': 3, 'secondary': 2, 'tertiary': 2, 'residential': 1,
           'unclassified': 1, 'living_street': 1, 'pedestrian': 1, 'service': 0}

def places():
    text = open(os.path.join(ROOT, 'Sources/LyricsCore/Places.swift')).read()
    found = {}
    for name, lat, flip, lon in re.findall(r'Place\("([^"]+)", (-?[\d.]+)( \* -1)?, (-?[\d.]+)\)', text):
        found.setdefault(name, (-float(lat) if flip else float(lat), float(lon)))
    return found

def slug(name):
    return re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')

def ask(query):
    for attempt in range(8):
        host = HOSTS[attempt % len(HOSTS)]
        # curl, because it uses the system's certificates, which some Python installs lack.
        try:
            reply = subprocess.run(['curl', '-sS', '--fail', '--max-time', '150', '-A', 'kopi-map-builder/1.0',
                                    '--data-urlencode', 'data=' + query, host + '/api/interpreter'],
                                   capture_output=True, check=True)
            answer = json.loads(reply.stdout)
            if answer.get('elements') and not answer.get('remark'):
                return answer['elements']
            print('  incomplete answer from', host, flush=True)
        except subprocess.CalledProcessError as error:
            print(' ', host, error.stderr.decode().strip(), flush=True)
        except ValueError as error:
            print(' ', host, error, flush=True)
        time.sleep(15 * (attempt + 1))
    return None

def thin(points, loose=1.5):
    """Drops points that barely change a line (Douglas and Peucker)."""
    if len(points) < 3:
        return points
    (ax, ay), (bx, by) = points[0], points[-1]
    length = math.hypot(bx - ax, by - ay)
    def off(p):
        if not length:
            return math.hypot(p[0] - ax, p[1] - ay)
        return abs((bx - ax) * (ay - p[1]) - (ax - p[0]) * (by - ay)) / length
    far = max(range(1, len(points) - 1), key=lambda i: off(points[i]))
    if off(points[far]) <= loose:
        return [points[0], points[-1]]
    return thin(points[:far + 1], loose)[:-1] + thin(points[far:], loose)

def clip(ring):
    """The part of an area inside the kept square."""
    for axis, sign in ((0, 1), (0, -1), (1, 1), (1, -1)):
        kept = []
        for i, here in enumerate(ring):
            before = ring[i - 1]
            inside, was = here[axis] * sign <= HALF, before[axis] * sign <= HALF
            if inside != was:
                t = (HALF * sign - before[axis]) / (here[axis] - before[axis])
                kept.append((before[0] + (here[0] - before[0]) * t, before[1] + (here[1] - before[1]) * t))
            if inside:
                kept.append(here)
        ring = kept
    return ring

def rings(parts):
    """Joins the pieces of a large area's edge end to end."""
    parts = [list(p) for p in parts if len(p) > 1]
    done = []
    while parts:
        ring = parts.pop()
        while ring[0] != ring[-1]:
            for i, other in enumerate(parts):
                if ring[-1] in (other[0], other[-1]):
                    ring += (other if other[0] == ring[-1] else other[::-1])[1:]
                    parts.pop(i)
                    break
            else:
                break
        done.append(ring)
    return done

def walk(graph):
    """The shortest way from the south of the square to the north, along connected streets."""
    seen, largest = set(), []
    for node in graph:
        if node in seen:
            continue
        group, stack = [], [node]
        seen.add(node)
        while stack:
            here = stack.pop()
            group.append(here)
            for there, _ in graph[here]:
                if there not in seen:
                    seen.add(there)
                    stack.append(there)
        if len(group) > len(largest):
            largest = group
    if not largest:
        return []
    near = lambda x, y: min(largest, key=lambda p: math.hypot(p[0] - x, p[1] - y))
    start, goal = near(-20, -320), near(40, 320)
    best, back, queue = {start: 0}, {}, [(0, start)]
    while queue:
        far, here = heapq.heappop(queue)
        if here == goal:
            break
        for there, step in graph[here]:
            if far + step < best.get(there, math.inf):
                best[there], back[there] = far + step, here
                heapq.heappush(queue, (far + step, there))
    path = [goal]
    while path[-1] in back:
        path.append(back[path[-1]])
    return path[::-1]

def make(name, lat, lon):
    metres = 111320
    east = math.cos(math.radians(lat)) * metres
    box = f'{lat - HALF / metres},{lon - HALF / east},{lat + HALF / metres},{lon + HALF / east}'
    elements = ask(f'[out:json][timeout:90];(way[highway]({box});way[leisure~"^(park|garden)$"]({box});'
                   f'way[natural~"^(water|coastline)$"]({box});relation[natural=water]({box});'
                   f'relation[leisure=park]({box}););out geom({box});')
    if elements is None:
        return None
    def flat(geometry):
        return [((p['lon'] - lon) * east, (p['lat'] - lat) * metres) for p in geometry or [] if p]
    def whole(points):
        return [round(v) for p in points for v in p]
    result = {'name': name, 'roads': [], 'parks': [], 'water': [], 'coast': [], 'route': []}
    graph = {}
    # Large areas need their full edge, not only the part inside the square.
    large = ask_relations(box) if any(e['type'] == 'relation' for e in elements) else []
    for element in elements + large:
        tags = element.get('tags', {})
        if element['type'] == 'relation':
            if element not in large:
                continue
            kind = 'water' if tags.get('natural') == 'water' else 'parks'
            outer = [[(p['lon'], p['lat']) for p in m['geometry']] for m in element.get('members', [])
                     if m.get('role') == 'outer' and m.get('geometry')]
            for ring in rings(outer):
                area = clip([((x - lon) * east, (y - lat) * metres) for x, y in ring])
                if len(area) > 2:
                    result[kind].append(whole(thin(area + area[:1])))
            continue
        points = flat(element.get('geometry'))
        if len(points) < 2:
            continue
        road = tags.get('highway')
        if road:
            if road in CLASSES:
                result['roads'].append([CLASSES[road]] + whole(thin(points)))
            if road not in ('motorway', 'trunk', 'proposed', 'construction') and tags.get('foot') != 'no':
                keys = [(round(x), round(y)) for x, y in points]
                for a, b in zip(keys, keys[1:]):
                    step = math.dist(a, b)
                    graph.setdefault(a, []).append((b, step))
                    graph.setdefault(b, []).append((a, step))
        elif tags.get('natural') == 'coastline':
            result['coast'].append(whole(thin(points)))
        else:
            area = clip(points)
            if len(area) > 2:
                result['water' if tags.get('natural') == 'water' else 'parks'].append(whole(thin(area + area[:1])))
    result['route'] = whole(thin(walk(graph), 1))
    return result

def ask_relations(box):
    return ask(f'[out:json][timeout:90];(relation[natural=water]({box});relation[leisure=park]({box}););out geom;') or []

def write_places(wanted):
    """The same place lists as the Mac app, for the Windows one."""
    text = open(os.path.join(ROOT, 'Sources/LyricsCore/Places.swift')).read()
    cities = text[text.index('static let cities'):text.index('private static let themes')]
    themes = text[text.index('private static let themes'):text.index('public static let opening')]
    data = {
        'CITIES': re.findall(r'Place\("([^"]+)"', cities),
        'THEMES': [[re.findall(r'"([^"]+)"', words), name]
                   for words, name in re.findall(r'\(\[([^\]]*)\],\s*Place\("([^"]+)"', themes)],
        'MAP_FILES': {name: slug(name) for name in wanted},
    }
    opening = re.search(r'opening: Place\? = Place\("([^"]+)"', text).group(1)
    with open(os.path.join(ROOT, 'windows/ui/core/place-list.js'), 'w') as file:
        file.write('// Written by scripts/maps.py from Places.swift. Do not edit.\n')
        for name, value in data.items():
            file.write(f'export const {name} = {json.dumps(value, separators=(",", ":"))};\n')
        file.write(f'export const OPENING = {json.dumps(opening)};\n')

def main():
    wanted = places()
    write_places(wanted)
    if '--places' in sys.argv:
        return
    os.makedirs(OUT, exist_ok=True)
    # The scenes come first: songs reach them far more often than any one city.
    ordered = sorted(wanted.items(), key=lambda item: ',' not in item[0])
    numbered = list(enumerate(ordered, 1))
    if '--reverse' in sys.argv:
        numbered.reverse()
    for number, (name, (lat, lon)) in numbered:
        path = os.path.join(OUT, slug(name) + '.json')
        if os.path.exists(path):
            continue
        made = make(name, lat, lon)
        if not made or len(made['route']) < 4:
            print(f'{number}/{len(wanted)} {name}: FAILED', flush=True)
            continue
        # Written whole, in case another run is saving the same place.
        part = f'{path}.{os.getpid()}.part'
        with open(part, 'w') as file:
            json.dump(made, file, separators=(',', ':'))
        os.replace(part, path)
        print(f'{number}/{len(wanted)} {name}: {os.path.getsize(path) // 1024} KB, {len(made["roads"])} roads', flush=True)
        time.sleep(10)
    print('done', flush=True)

if __name__ == '__main__':
    main()
