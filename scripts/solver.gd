extends RefCounted

const Board = preload("res://scripts/board.gd")
const MAX_MOVES := 30
const UNREACHABLE := 1 << 28
const STEPS := [-16, 1, 16, -1]

var _board: Board
var _goal: int
var _piece: int
var _distances: Array[PackedInt32Array] = []
var _visits: Dictionary = {}
var _remaining_nodes: int
var _cancel: Semaphore
var _cutoff := false
var _route := PackedInt32Array()


# Each iteration exhausts every route that could improve the next move count.
func solve(board: Board, start: PackedInt32Array, goal: int, piece: int, node_budget := 2400,
		cancel: Semaphore = null) -> Dictionary:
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
	while depth < UNREACHABLE and (_cancel != null or depth <= MAX_MOVES):
		_cutoff = false
		_visits.clear()
		if _search(positions, depth):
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
		if board.mirrors.has(origin):
			continue
		for initial in 4:
			var cell := origin
			var dir := initial
			var visited_mirrors: Dictionary = {}
			while (board.walls[cell] & (1 << dir)) == 0:
				cell += int(STEPS[dir])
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


func _search(positions: PackedInt32Array, left: int) -> bool:
	if _board.wins(positions, _goal, _piece):
		return true
	if _remaining_nodes <= 0:
		return false
	if _cancel != null and _cancel.try_wait():
		_remaining_nodes = 0
		return false
	var state := 0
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
			var dest := _board.stop(positions, piece, dir)
			if dest < 0 or dest == origin:
				continue
			positions[piece] = dest
			_route.append(piece * 4 + dir)
			if _search(positions, left - 1):
				return true
			_route.resize(_route.size() - 1)
			positions[piece] = origin
			if _remaining_nodes <= 0:
				return false
	return false
