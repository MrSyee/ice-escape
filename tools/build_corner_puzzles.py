"""Bake reproducible original courses. Run from the project root with Python 3."""

import json
import math
import random
import re
from collections import deque
from pathlib import Path

ATLAS = Path("scripts/shape_atlas.gd")
OUTPUT = Path("assets/corner-puzzles.json")
# A padded stride keeps horizontal neighbours from wrapping at width 16.
STEP = (-18, 1, 18, -1)


def packed(cell):
    y, x = divmod(cell, 18)
    return (y - 1) * 16 + x - 1


def silhouette(rows, span):
    width = max(map(len, rows))
    scale = span / max(width, len(rows))
    w, h = (math.floor(n * scale + 0.5) for n in (width, len(rows)))
    cells = set()
    for y in range(h):
        source = rows[y * len(rows) // h].ljust(width)
        for x in range(w):
            if source[x * width // w] != " ":
                cells.add((y + 1) * 18 + x + 1)
    return cells, w, h


def rim_walls(cells, width, height):
    outside = {0}
    queue = deque([0])
    while queue:
        cell = queue.popleft()
        for step in STEP:
            n = cell + step
            if (
                0 <= n < 18 * (height + 2)
                and n % 18 <= width + 1
                and n not in outside
                and n not in cells
            ):
                outside.add(n)
                queue.append(n)
    edges = []
    for cell in sorted(cells):
        for d in (1, 2):
            other = cell + STEP[d]
            if other not in cells:
                continue
            for side in (STEP[(d + 1) % 4], STEP[(d - 1) % 4]):
                if {cell + side, other + side} <= outside and {
                    cell - side,
                    other - side,
                } <= cells:
                    edges.append((cell, d))
    return edges


def connected(cells, blocked):
    reached = {min(cells)}
    queue = list(reached)
    for cell in queue:
        for d, step in enumerate(STEP):
            n = cell + step
            if n in cells and n not in reached and (cell, d) not in blocked:
                reached.add(n)
                queue.append(n)
    return reached == cells


def vertices(walls):
    points = set()
    for cell, d in walls:
        y, x = divmod(cell, 18)
        ends = ((x, y), (x + 1, y), (x + 1, y + 1), (x, y + 1))
        points.update((ends[d], ends[(d + 1) % 4]))
    return points


def prepare(cells, walls):
    blocked = set(walls)
    blocked.update((c + STEP[d], (d + 2) % 4) for c, d in walls)
    if not connected(cells, blocked):
        return {}
    stops = {}
    for c in cells:
        ends = []
        for d, step in enumerate(STEP):
            n = c
            while n + step in cells and (n, d) not in blocked:
                n += step
            ends.append(n)
        stops[c] = ends
    return stops


def shortest_paths(stops, goal, rng, helper=None):
    # Reverse BFS finds shortest solo routes. A stationary helper can also be
    # placed as a brake, then the full two-piece BFS below checks the true minimum.
    incoming = {c: [] for c in stops}
    for c, ends in stops.items():
        if c == helper:
            continue
        for d, end in enumerate(ends):
            if helper is not None and helper != c and on_ray(c, end, helper, d):
                end = helper - STEP[d]
            if end != c:
                incoming[end].append((c, d))
    paths = {goal: ()}
    queue = [goal]
    for cell in queue:
        rng.shuffle(incoming[cell])
        for prev, d in incoming[cell]:
            if prev not in paths:
                paths[prev] = (d,) + paths[cell]
                queue.append(prev)
    return paths


def rim_routes(stops, paths, corner, rim):
    candidates = []
    for c, route in paths.items():
        if not 3 <= len(route) <= 8 or route[-1] not in corner:
            continue
        pos = c
        for d in route[:-1]:
            end = stops[pos][d]
            if (end, d) in rim:
                candidates.append((c, route))
                break
            pos = end
    return candidates


def on_ray(start, end, obstacle, d):
    if d in (0, 2) and obstacle % 18 != start % 18:
        return False
    return start < obstacle <= end or end <= obstacle < start


def pair_solution(stops, start, helper, goal, limit):
    queue = deque([((start, helper), ())])
    seen = {(start, helper)}
    while queue:
        pos, path = queue.popleft()
        if len(path) >= limit:
            continue
        for piece in range(2):
            for d, end in enumerate(stops[pos[piece]]):
                if on_ray(pos[piece], end, pos[1 - piece], d):
                    end = pos[1 - piece] - STEP[d]
                new = (end, pos[1]) if piece == 0 else (pos[0], end)
                if new in seen:
                    continue
                route = path + (piece * 4 + d,)
                if new[0] == goal:
                    return route
                seen.add(new)
                queue.append((new, route))
    return ()


def bake(rows, shape, span):
    base, w, h = silhouette(rows, span)
    rng = random.Random(1000 * shape + span)
    records = []
    # If the silhouette is too narrow, widen one existing junction locally.
    # The patch touches the silhouette and stays inside its original extent.
    patches = [set()]
    centers = [c for c in sorted(base) if 1 < c % 18 < w and 1 < c // 18 < h]
    rng.shuffle(centers)
    for c in centers:
        patch = {c + x + 18 * y for x in (-1, 0, 1) for y in (-1, 0, 1)} - base
        if patch and patch not in patches:
            patches.append(patch)
    for patch in patches:
        cells = base | patch
        edges = rim_walls(cells, w, h)
        goals = [c for c in sorted(cells) if all(c + s in cells for s in STEP)]
        layouts = [
            (g, d, e)
            for g in goals
            for d in range(4)
            for e in edges
            if g not in (e[0], e[0] + STEP[e[1]])
        ]
        rng.shuffle(layouts)
        for g, d, e in layouts:
            corner = (d, (d + 1) % 4)
            walls = [(g, side) for side in corner] + [e]
            if vertices(walls[:2]) & vertices([e]):
                continue
            # Larger boards offer another corner to read and use as a brake.
            if span >= 10:
                extras = [
                    p
                    for p in goals
                    if abs(p % 18 - g % 18) + abs(p // 18 - g // 18) >= 3
                    and p not in (e[0], e[0] + STEP[e[1]])
                ]
                if extras:
                    p = rng.choice(extras)
                    side = rng.randrange(4)
                    extra = [(p, side), (p, (side + 1) % 4)]
                    if not vertices(extra) & vertices(walls):
                        walls.extend(extra)
            stops = prepare(cells, walls)
            if not stops:
                continue
            rim = {e, (e[0] + STEP[e[1]], (e[1] + 2) % 4)}
            candidates = rim_routes(stops, shortest_paths(stops, g, rng), corner, rim)
            if not candidates:
                continue
            target_depth = (3, 4, 5, 4, 6)[len(records) % 5]
            rng.shuffle(candidates)
            start, route = min(
                candidates, key=lambda item: abs(len(item[1]) - target_depth)
            )
            positions = [start]
            # Require the helper to move on selected variants. Start with it
            # blocking the solo route, and keep only genuine cooperative solves.
            if len(records) % 3 == 2:
                helpers = [p for p in sorted(cells) if p not in (g, start)]
                rng.shuffle(helpers)
                for helper in helpers[:16]:
                    fixed = shortest_paths(stops, g, rng, helper).get(start)
                    path = pair_solution(
                        stops, start, helper, g, min(7, len(route) + 2)
                    )
                    if (
                        not path
                        or len(path) < 3
                        or not any(a >= 4 for a in path)
                        or path[-1] not in corner
                    ):
                        continue
                    pos = [start, helper]
                    used_rim = False
                    for a in path:
                        i, direction = divmod(a, 4)
                        end = stops[pos[i]][direction]
                        if on_ray(pos[i], end, pos[1 - i], direction):
                            end = pos[1 - i] - STEP[direction]
                        used_rim |= (end, direction) in rim
                        pos[i] = end
                    if used_rim and (fixed is None or len(fixed) > len(path)):
                        positions.append(helper)
                        route = path
                        break
            row = [
                sorted(map(packed, patch)),
                [packed(c) * 4 + side for c, side in walls],
                list(map(packed, positions)),
                list(route),
            ]
            if row not in records:
                records.append(row)
            if len(records) == 10:
                return records
    raise ValueError((shape, span, len(records)))


if __name__ == "__main__":
    shapes = [
        json.loads(r) for r in re.findall(r'"rows": (\[.*?\])', ATLAS.read_text())
    ]
    data = [
        [bake(rows, shape, span) for span in range(6, 17)]
        for shape, rows in enumerate(shapes)
    ]
    OUTPUT.write_text(json.dumps(data, separators=(",", ":")) + "\n")
