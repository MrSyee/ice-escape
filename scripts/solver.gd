extends RefCounted

const Board = preload("res://scripts/board.gd")
const MAX_MOVES := 30
const UNREACHABLE := 1 << 28
const STEPS := [-16, 1, 16, -1]

var _paths: Array[PackedInt32Array] = []
var _path_board: Board
var _distance := PackedInt32Array()
var _board: Board
var _goal: int
var _piece: int
var _distances: Array[PackedInt32Array] = []
var _visits: Dictionary = {}
var _remaining_nodes: int
var batch_cancel: Semaphore
var _cancel: Semaphore
var _cutoff := false
var forbid_gimmick := false
var _route := PackedInt32Array()


# Each iteration exhausts every route that could improve the next move count.
func solve(board: Board, start: PackedInt32Array, goal: int, piece: int, node_budget := 2400,
		cancel: Semaphore = null, max_moves := MAX_MOVES) -> Dictionary:
	_cancel = cancel
	_board = board
	_goal = goal
	_piece = piece
	_remaining_nodes = node_budget
	_distances.clear()
	_route.clear()
	for i in start.size():
		if i == piece or piece < 0:
			_distances.append(relaxed_distances(relaxed_predecessors(board, i), goal))
		else:
			_distances.append(PackedInt32Array())
	var positions := start.duplicate()
	var depth := _lower_bound(positions)
	# Generated problems have a 30-move cap. A player can take a detour that
	# leaves a longer shortest path, so interactive hints use cancellation.
	while depth < UNREACHABLE and (_cancel != null or depth <= mini(MAX_MOVES, max_moves)):
		_cutoff = false
		_visits.clear()
		if _search(positions, depth, board.seal_open):
			return {"status": "solved", "minimum": _route.size(), "solution": _route.duplicate()}
		if _remaining_nodes <= 0:
			return {"status": "cancelled" if _cancel != null else "budget"}
		if not _cutoff:
			break
		depth += 1
	return {"status": "no_solution_within_limit"}


func _lower_bound(positions: PackedInt32Array) -> int:
	if _piece >= 0:
		return _distances[_piece][positions[_piece]]
	var best := UNREACHABLE
	for i in positions.size():
		best = mini(best, _distances[i][positions[i]])
	return best


# Relax the rules by allowing a stop at any traversed non-mirror cell.
# This includes every real move, even those shortened by another piece.
static func relaxed_predecessors(board: Board, piece: int) -> Array[PackedInt32Array]:
	var before: Array[PackedInt32Array] = []
	before.resize(256)
	for origin in 256:
		if board.mirrors.has(origin) or board.holes.has(origin):
			continue
		for initial in 4:
			var cell := origin
			var dir := initial
			var visited_mirrors: Dictionary = {}
			while (board.walls[cell] & (1 << dir)) == 0:
				cell += int(STEPS[dir])
				var hole := board.holes.find(cell)
				if hole >= 0:
					var inlet := cell * 4 + dir
					if visited_mirrors.has(inlet):
						break
					visited_mirrors[inlet] = true
					cell = board.holes[hole ^ 1]
					continue
				if board.mirrors.has(cell):
					var key := cell * 4 + dir
					if visited_mirrors.has(key):
						break
					visited_mirrors[key] = true
					var mirror: int = board.mirrors[cell]
					if mirror >> 1 != piece:
						dir ^= 1 if (mirror & 1) == 0 else 3
				else:
					before[cell].append(origin)
	return before


static func relaxed_distances(before: Array[PackedInt32Array], goal: int) -> PackedInt32Array:
	var distance := PackedInt32Array()
	distance.resize(256)
	distance.fill(UNREACHABLE)
	distance[goal] = 0
	var queue := PackedInt32Array([goal])
	var cursor := 0
	while cursor < queue.size():
		var dest := queue[cursor]
		cursor += 1
		for origin in before[dest]:
			if distance[origin] > distance[dest] + 1:
				distance[origin] = distance[dest] + 1
				queue.append(origin)
	return distance


func _batch_cancelled() -> bool:
	if batch_cancel == null or not batch_cancel.try_wait():
		return false
	batch_cancel.post()
	_remaining_nodes = 0
	return true


func _search(positions: PackedInt32Array, left: int, opened: bool) -> bool:
	if _board.wins(positions, _goal, _piece):
		return true
	if _remaining_nodes <= 0:
		return false
	if _batch_cancelled():
		return false
	if _cancel != null and _cancel.try_wait():
		_remaining_nodes = 0
		return false
	var state := int(opened)
	for pos in positions:
		state = (state << 8) | pos
	if int(_visits.get(state, -1)) >= left:
		return false
	_visits[state] = left
	var bound := _lower_bound(positions)
	if bound == UNREACHABLE:
		return false
	if left == 0 or bound > left:
		_cutoff = true
		return false
	if _cancel == null:
		_remaining_nodes -= 1
	for offset in positions.size():
		var piece := (maxi(_piece, 0) + offset) % positions.size()
		# A helper move cannot reduce this lower bound for a colored target.
		if _piece >= 0 and piece != _piece and bound == left:
			_cutoff = true
			continue
		var origin := positions[piece]
		for dir in 4:
			var dest: int
			var next_open := opened
			if _board.holes.is_empty():
				dest = _board.stop(positions, piece, dir)
				if dest < 0:
					continue
				if forbid_gimmick and _board.reflects(positions, piece, dir):
					continue
			else:
				var move := _board.tunnel_move(positions, piece, dir, opened)
				if move < 0 or (forbid_gimmick and move & Board.USED):
					continue
				dest = move & 255
				next_open = bool(move & Board.OPEN)
			positions[piece] = dest
			_route.append(piece * 4 + dir)
			if _search(positions, left - 1, next_open):
				return true
			_route.resize(_route.size() - 1)
			positions[piece] = origin
			if _remaining_nodes <= 0:
				return false
	return false


# Search several colored exits on one fixed layout, reusing the slide cache.
# Each cell fits in eight bits, so a move updates just one byte of the state.
func solve_colored(board: Board, start: PackedInt32Array, goal: int, piece: int,
		distance: PackedInt32Array, budget: int, cancel: Semaphore,
		max_moves := MAX_MOVES) -> Dictionary:
	var slots := start.size() if board.holes.is_empty() else 2
	if _path_board != board or _paths.size() != slots * Board.PATHS_PER_PIECE:
		_path_board = board
		_paths.clear()
		_paths.resize(slots * Board.PATHS_PER_PIECE)
	_board = board
	_piece = piece
	_goal = goal
	_distance = distance
	batch_cancel = cancel
	_remaining_nodes = budget
	_route.clear()
	var state := 0
	for i in start.size():
		state |= start[i] << (i * 8)
	var positions := start.duplicate()
	if board.seal_open:
		state |= 1 << 40
	for depth in range(distance[start[piece]], max_moves + 1):
		_visits.clear()
		if _search_colored(positions, state, depth):
			return {"status": "solved", "minimum": depth, "solution": _route.duplicate(),
					"goal_cell": goal, "goal_piece": piece}
		if _remaining_nodes <= 0:
			break
	return {}


func _search_colored(positions: PackedInt32Array, state: int, left: int) -> bool:
	if positions[_piece] == _goal:
		return true
	if int(_visits.get(state, -1)) >= left:
		return false
	_visits[state] = left
	if _remaining_nodes <= 0 or _batch_cancelled():
		return false
	_remaining_nodes -= 1
	var count := positions.size()
	# When the lower bound is tight, every remaining move must be the target's.
	var movers := 1 if _distance[positions[_piece]] == left else count
	for offset in movers:
		var piece := (_piece + offset) % count
		var origin := positions[piece]
		for dir in 4:
			var dest: int
			var child := state
			if _board.holes.is_empty():
				dest = _board.cached_stop(positions, piece, dir, _paths)
				if dest < 0 or (forbid_gimmick and _board.reflects(positions, piece, dir)):
					continue
			else:
				var move := _tunnel_stop(positions, piece, dir, bool(state & (1 << 40)))
				if move < 0 or (forbid_gimmick and move & Board.USED):
					continue
				dest = move & 255
				child = (state & ~(1 << 40)) | ((move & Board.OPEN) << 32)
			if piece == _piece and _distance[dest] >= left:
				continue
			positions[piece] = dest
			_route.append(piece * 4 + dir)
			if _search_colored(positions, child ^ ((origin ^ dest) << (8 * piece)), left - 1):
				return true
			_route.resize(_route.size() - 1)
			positions[piece] = origin
			if _remaining_nodes <= 0:
				return false
	return false


# Cache the empty ray separately for each seal state. When a penguin blocks it,
# replay the move so a blocked exit never closes the seal prematurely.
func _tunnel_stop(positions: PackedInt32Array, piece: int, dir: int, opened: bool) -> int:
	var origin := positions[piece]
	var key := int(opened) * Board.PATHS_PER_PIECE + origin * 4 + dir
	var ray := _paths[key]
	if ray.is_empty():
		var alone := PackedInt32Array([origin])
		var result := _board.tunnel_move(alone, 0, dir, opened, ray, true)
		ray.append(result)
	for i in ray.size() - 1:
		if ray[i] != origin and positions.has(ray[i]):
			return _board.tunnel_move(positions, piece, dir, opened)
	return ray[-1]
