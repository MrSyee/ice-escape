"""Count connected ice silhouettes up to eight cells, modulo rotation and reflection."""
from collections import deque

DIRECTIONS = ((0, -1), (1, 0), (0, 1), (-1, 0))


def canonical(cells):
    images = []
    for swapped in (False, True):
        for sx, sy in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            coords = [(sx * y, sy * x) if swapped else (sx * x, sy * y) for x, y in cells]
            left, top = map(min, zip(*coords))
            images.append(tuple(sorted((x - left, y - top) for x, y in coords)))
    return min(images)


def grow(shapes):
    larger = set()
    for shape in shapes:
        cells = set(shape)
        for x, y in shape:
            for dx, dy in DIRECTIONS:
                adjacent = (x + dx, y + dy)
                if adjacent not in cells:
                    larger.add(canonical(cells | {adjacent}))
    return larger


def distances(shape):
    cells = set(shape)
    stops = {}
    for start in shape:
        stops[start] = []
        for dx, dy in DIRECTIONS:
            x, y = start
            while (x + dx, y + dy) in cells:
                x, y = x + dx, y + dy
            if (x, y) != start:
                stops[start].append((x, y))
    for start in shape:
        reached = {start: 0}
        queue = deque([start])
        while queue:
            current = queue.popleft()
            for dest in stops[current]:
                if dest not in reached:
                    reached[dest] = reached[current] + 1
                    queue.append(dest)
        yield from (d for d in reached.values() if d)


def main():
    shapes = {((0, 0),)}
    print("cells shapes ordered_pairs solvable two_plus three_plus shapes_with_ten_two_plus")
    for n in range(1, 9):
        solved = two = three = ten = 0
        for shape in shapes:
            routes = list(distances(shape))
            useful = sum(d >= 2 for d in routes)
            solved += len(routes)
            two += useful
            three += sum(d >= 3 for d in routes)
            ten += useful >= 10
        print(n, len(shapes), len(shapes) * n * (n - 1), solved, two, three, ten)
        if n < 8:
            shapes = grow(shapes)


if __name__ == "__main__":
    main()
