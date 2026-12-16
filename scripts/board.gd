extends RefCounted

const SIZE := 16
const PATHS_PER_PIECE := SIZE * SIZE * 4
const STEPS := [-16, 1, 16, -1]
const CENTER := [119, 120, 135, 136]

# Immutable after generation: target cell -> required piece (-1 for the common exit).
var targets: Dictionary[int, int] = {}
var walls := PackedInt32Array()
# color * 2 + orientation: 0 is /, 1 is backslash.
var mirrors: Dictionary[int, int] = {}
var hard := false


# Fixed boards occupy the top-left of the same 16-column coordinate space.
var extent := Vector2i(SIZE, SIZE)
var fixed_cells: Dictionary[int, bool] = {}


func _init(rows: Array = []) -> void:
	walls.resize(SIZE * SIZE)
	if not rows.is_empty():
		walls.fill(15)
		extent = Vector2i(0, rows.size())
		for y in rows.size():
			var row: String = rows[y]
			extent.x = maxi(extent.x, row.length())
			for x in row.length():
				if row[x] != " ":
					fixed_cells[y * SIZE + x] = true
		for cell: int in fixed_cells:
			for direction in 4:
				if direction == 1 and cell % SIZE == SIZE - 1 or direction == 3 and cell % SIZE == 0:
					continue
				if fixed_cells.has(cell + STEPS[direction]):
					walls[cell] &= ~(1 << direction)
		return
	for i in SIZE:
		walls[i] |= 1
		walls[i * SIZE + SIZE - 1] |= 2
		walls[(SIZE - 1) * SIZE + i] |= 4
		walls[i * SIZE] |= 8
	for cell: int in CENTER:
		for direction in 4:
			add_wall(cell, direction)


func add_wall(cell: int, direction: int) -> void:
	if walls[cell] & (1 << direction):
		return
	walls[cell] |= 1 << direction
	var neighbor: int = cell + STEPS[direction]
	walls[neighbor] |= 1 << ((direction + 2) % 4)


func wins(positions: PackedInt32Array, goal_cell: int, goal_piece: int) -> bool:
	if goal_piece < 0:
		return positions.has(goal_cell)
	return positions[goal_piece] == goal_cell


func trace(positions: PackedInt32Array, piece: int, direction: int) -> PackedInt32Array:
	var path := PackedInt32Array()
	if _slide(positions, piece, direction, path, true) < 0:
		path.clear()
	return path


func stop(positions: PackedInt32Array, piece: int, direction: int) -> int:
	return _slide(positions, piece, direction, PackedInt32Array(), false)


# The caller owns the cache for one immutable layout. On classic ice, adding
# other pieces can only shorten a valid path at its first occupied cell.
func cached_stop(positions: PackedInt32Array, piece: int, direction: int,
		paths: Array[PackedInt32Array]) -> int:
	var origin := positions[piece]
	if walls[origin] & (1 << direction):
		return -1
	var index := piece * PATHS_PER_PIECE + origin * 4 + direction
	var path := paths[index]
	if path.is_empty():
		var alone := PackedInt32Array()
		alone.resize(positions.size())
		alone.fill(-1)
		alone[piece] = origin
		path = trace(alone, piece, direction)
		if path.is_empty():
			path.append(-1)
		paths[index] = path
	# A blocker may turn a mirror loop or a mirror endpoint into a legal stop.
	if path[0] < 0:
		return stop(positions, piece, direction)
	var dest := origin
	for cell in path:
		if cell != origin and positions.has(cell):
			break
		dest = cell
	return -1 if dest == origin or mirrors.has(dest) else dest


func _slide(positions: PackedInt32Array, piece: int, direction: int,
		path: PackedInt32Array, record: bool) -> int:
	var start := positions[piece]
	var cell := start
	var turns := {}
	while not (walls[cell] & (1 << direction)):
		var neighbor: int = cell + STEPS[direction]
		if neighbor != start and positions.has(neighbor):
			break
		cell = neighbor
		if record:
			path.append(cell)
		var mirror: int = mirrors.get(cell, -1)
		if mirror < 0 or (mirror >> 1) == piece:
			continue
		var turn_key := cell * 4 + direction
		if turns.has(turn_key):
			return -1
		turns[turn_key] = true
		# Up/right/down/left map to right/up/left/down on a slash.
		direction ^= 1 if (mirror & 1) == 0 else 3
	if cell == start or mirrors.has(cell):
		return -1
	return cell
