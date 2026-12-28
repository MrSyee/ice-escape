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
var island := Rect2i(7, 7, 2, 2)
var holes := PackedInt32Array()
var seal := -1
var seal_open := false
var required_rounds := 0

# A transition carries the landing cell and the seal state without mutating the board.
const OPEN := 256
const USED := 512


# Fixed boards occupy the top-left of the same 16-column coordinate space.
var extent := Vector2i(SIZE, SIZE)
var fixed_cells: Dictionary[int, bool] = {}


func _init(rows: Array = [], center := Rect2i(7, 7, 2, 2), side := SIZE) -> void:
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
	extent = Vector2i(side, side)
	if side < SIZE:
		for cell in walls.size():
			if cell % SIZE >= side or cell >> 4 >= side:
				walls[cell] = 15
	for i in side:
		walls[i] |= 1
		walls[i * SIZE + side - 1] |= 2
		walls[(side - 1) * SIZE + i] |= 4
		walls[i * SIZE] |= 8
	island = center
	for y in range(center.position.y, center.end.y):
		for x in range(center.position.x, center.end.x):
			for direction in 4:
				add_wall(y * SIZE + x, direction)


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
	if not holes.is_empty():
		if tunnel_move(positions, piece, direction, seal_open, path, true) < 0:
			path.clear()
		return path
	if _slide(positions, piece, direction, path, true) < 0:
		path.clear()
	return path


func stop(positions: PackedInt32Array, piece: int, direction: int) -> int:
	if not holes.is_empty():
		var move := tunnel_move(positions, piece, direction, seal_open)
		return -1 if move < 0 else move & 255
	return _slide(positions, piece, direction, PackedInt32Array(), false)


func tunnel_move(positions: PackedInt32Array, piece: int, direction: int, opened: bool,
		path := PackedInt32Array(), record := false) -> int:
	var origin := positions[piece]
	var cell := origin
	var was_open := opened
	var used := 0
	var step: int = STEPS[direction]
	# Different rows and columns for all four mouths prevent repeated crossings.
	for hop in 64:
		if walls[cell] & (1 << direction):
			break
		var next := cell + step
		if next != origin and positions.has(next):
			break
		var index := holes.find(next)
		if index >= 0:
			var other := holes[index ^ 1]
			var guarded := next == seal or other == seal
			if guarded and not opened:
				if next == seal:
					opened = true
					if record and cell == origin:
						path.append(origin)
				break
			var landing := other + step
			if landing != origin and positions.has(landing):
				break
			if record:
				path.append(next)
				path.append(other)
			if guarded:
				opened = false
			if guarded or seal < 0:
				used = USED
			next = landing
		cell = next
		if record:
			path.append(cell)
		if hop == 63:
			return -1
	if cell == origin and opened == was_open:
		return -1
	return cell | (OPEN if opened else 0) | used


# The caller owns the cache for one immutable layout. On classic ice, adding
# other pieces can only shorten a valid path at its first occupied cell.
func cached_stop(positions: PackedInt32Array, piece: int, direction: int,
		paths: Array[PackedInt32Array]) -> int:
	if not holes.is_empty():
		return stop(positions, piece, direction)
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


func reflects(positions: PackedInt32Array, piece: int, direction: int) -> bool:
	for cell in trace(positions, piece, direction):
		if mirrors.has(cell) and mirrors[cell] >> 1 != piece:
			return true
	return false
