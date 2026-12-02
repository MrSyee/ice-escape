extends SceneTree

const Atlas = preload("res://scripts/shape_atlas.gd")
const Board = preload("res://scripts/board.gd")
const SPANS := [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
const VARIANTS := 10
const GREEDY_LIMIT := 12
const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var failures := 0
var label := ""
var output: FileAccess


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = FileAccess.open(args[0], FileAccess.WRITE)
		if output == null:
			push_error("Cannot open trial report: " + args[0])
			quit(1)
			return
		output.store_csv_line(PackedStringArray(["shape_id", "shape", "span", "variant", "cells",
				"pieces", "minimum", "travel_cells", "helper_moves", "bumper_stops",
				"action_sequence", "bfs_states", "greedy_moves", "build_us", "verified"]), "\t")
	var shapes_seen := {}
	var played := 0
	check(Atlas.SHAPES.size() == 30, "expected thirty shape families")
	for shape in Atlas.SHAPES.size():
		for span: int in SPANS:
			var variants_seen := {}
			for variant in VARIANTS:
				label = "%s/%d/%d" % [Atlas.SHAPES[shape].name, span, variant]
				var begin := Time.get_ticks_usec()
				var round: Dictionary = Atlas.build(shape, span, variant)
				var elapsed := Time.get_ticks_usec() - begin
				if not check(round.has("puzzle") and round.has("board") and round.has("positions"), "invalid round"):
					continue
				var board: Board = round.board
				var start: PackedInt32Array = round.positions
				var puzzle: Dictionary = round.puzzle
				if not check(puzzle.has("minimum") and puzzle.has("solution"), "unverified puzzle"):
					continue
				var before := failures
				var goal: int = puzzle.goal_cell
				var target: int = puzzle.goal_piece
				var identity := str([start, goal, target])
				check(not variants_seen.has(identity), "duplicate setup within shape and span")
				variants_seen[identity] = true
				check(board.mirrors.is_empty(), "unexpected mirror")
				check(board.extent.x <= span and board.extent.y <= span, "exceeds sampled size")
				if variant == 0:
					check(connected(board), "disconnected mask")
					var mask: Array = board.fixed_cells.keys()
					mask.sort()
					var mask_key := str([span, mask])
					check(not shapes_seen.has(mask_key), "two families share a mask at this size")
					shapes_seen[mask_key] = true
				check(board.fixed_cells.has(goal) and not start.has(goal), "invalid exit")
				if not check(target >= 0 and target < start.size(), "invalid target piece"):
					continue
				for piece in start.size():
					check(board.fixed_cells.has(start[piece]) and start.find(start[piece]) == piece, "invalid start")
				var replay := trace_route(board, start, puzzle)
				var bfs := breadth_first(board, start, goal, target)
				check(bfs.x == puzzle.minimum and replay.actions.size() == puzzle.minimum, "shortest length mismatch")
				var greedy := greedy_play(board, start, goal, target)
				played += 1
				if output:
					output.store_csv_line(PackedStringArray([str(shape + 1), Atlas.SHAPES[shape].name,
							str(span), str(variant + 1), str(board.fixed_cells.size()), str(start.size()),
							str(puzzle.minimum), str(replay.distance), str(replay.helpers), str(replay.bumpers),
							" ".join(replay.actions), str(bfs.y), str(greedy), str(elapsed),
							"1" if failures == before else "0"]), "\t")
	if output:
		output.close()
	check(played == 30 * SPANS.size() * VARIANTS, "missing trial")
	print("Shape trials: %d played, %d failures" % [played, failures])
	quit(1 if failures else 0)


func check(ok: bool, reason: String) -> bool:
	if not ok:
		failures += 1
		push_error("%s: %s" % [label, reason])
	return ok


func connected(board: Board) -> bool:
	if board.fixed_cells.is_empty():
		return false
	var frontier := PackedInt32Array([board.fixed_cells.keys()[0]])
	var seen := {frontier[0]: true}
	var cursor := 0
	while cursor < frontier.size():
		var origin := Vector2i(frontier[cursor] % Board.SIZE, frontier[cursor] >> 4)
		cursor += 1
		for direction: Vector2i in DIRECTIONS:
			var coord := origin + direction
			if coord.x < 0 or coord.y < 0 or coord.x >= Board.SIZE or coord.y >= Board.SIZE:
				continue
			var cell := coord.y * Board.SIZE + coord.x
			if board.fixed_cells.has(cell) and not seen.has(cell):
				frontier.append(cell)
				seen[cell] = true
	return seen.size() == board.fixed_cells.size()


func trace_route(board: Board, start: PackedInt32Array, puzzle: Dictionary) -> Dictionary:
	var positions := start.duplicate()
	var actions := PackedStringArray()
	var distance := 0
	var helpers := 0
	var bumpers := 0
	for action: int in puzzle.solution:
		var piece := action >> 2
		var dir := action % 4
		if not check(piece >= 0 and piece < positions.size(), "invalid action"):
			break
		var trace := board.trace(positions, piece, dir)
		if not check(not trace.is_empty(), "recorded move cannot be played"):
			break
		for cell in trace:
			check(board.fixed_cells.has(cell), "slide crossed missing ice")
		var dest := trace[-1]
		if (board.walls[dest] & (1 << dir)) == 0 and positions.has(dest + Board.STEPS[dir]):
			bumpers += 1
		if piece != puzzle.goal_piece:
			helpers += 1
		positions[piece] = dest
		distance += trace.size()
		actions.append("%d%s" % [piece, "URDL"[dir]])
	check(board.wins(positions, puzzle.goal_cell, puzzle.goal_piece), "recorded route missed exit")
	return {"distance": distance, "helpers": helpers, "bumpers": bumpers, "actions": actions}


func state_key(positions: PackedInt32Array) -> int:
	var key := 0
	for cell in positions:
		key = (key << 8) | cell
	return key


# Exhaust layers in increasing move count without consulting the solver's answer.
func breadth_first(board: Board, start: PackedInt32Array, goal: int, target: int) -> Vector2i:
	var layer: Array[PackedInt32Array] = [start]
	var seen := {state_key(start): true}
	var depth := 0
	var expanded := 0
	while not layer.is_empty():
		var next: Array[PackedInt32Array] = []
		for positions in layer:
			expanded += 1
			for piece in positions.size():
				for dir in 4:
					var dest := board.stop(positions, piece, dir)
					if dest < 0:
						continue
					if piece == target and dest == goal:
						return Vector2i(depth + 1, expanded)
					var child := positions.duplicate()
					child[piece] = dest
					var key := state_key(child)
					if not seen.has(key):
						next.append(child)
						seen[key] = true
		layer = next
		depth += 1
	return Vector2i(-1, expanded)


# Choose the unseen position that puts the target nearest the exit.
# In ties, try the target first and directions in U/R/D/L order.
func greedy_play(board: Board, start: PackedInt32Array, goal: int, target: int) -> int:
	var positions := start.duplicate()
	var seen := {state_key(start): true}
	var exit_coord := Vector2i(goal % Board.SIZE, goal >> 4)
	for move_index in GREEDY_LIMIT:
		var best_distance := 2 * Board.SIZE
		var best := PackedInt32Array()
		for offset in positions.size():
			var piece := (target + offset) % positions.size()
			for dir in 4:
				var dest := board.stop(positions, piece, dir)
				if dest < 0:
					continue
				var child := positions.duplicate()
				child[piece] = dest
				if seen.has(state_key(child)):
					continue
				var delta := (Vector2i(child[target] % Board.SIZE, child[target] >> 4) - exit_coord).abs()
				if delta.x + delta.y < best_distance:
					best_distance = delta.x + delta.y
					best = child
		if best.is_empty():
			break
		positions = best
		if board.wins(positions, goal, target):
			return move_index + 1
		seen[state_key(positions)] = true
	return -1
