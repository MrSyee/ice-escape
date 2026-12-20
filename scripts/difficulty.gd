extends RefCounted

const Board = preload("res://scripts/board.gd")
const NAMES := ["연구판", "1단계 · 입문", "2단계 · 초급", "3단계 · 중급", "4단계 · 상급", "5단계 · 클래식"]
const CLASSIC := 31
const HANDMADE := 30
const CORNER := 1536
static var grades: Dictionary[int, int] = {}
static var pools: Array[PackedInt32Array] = []
static var shape_maps: Dictionary[Vector2i, PackedInt32Array] = {}
static var openings: Dictionary[int, Array] = {}
static var classics: Array = []


static func load_index() -> void:
	if not pools.is_empty():
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/difficulty.json"))
	classics = data.classics
	for key: String in data.openings:
		openings[int(key)] = data.openings[key]
	for tier: Array in data.tiers:
		var keys := PackedInt32Array(tier)
		pools.append(keys)
		for key in keys:
			grades[key] = pools.size()
			var p := parts(key)
			if p.x < HANDMADE:
				var group := Vector2i(p.x, p.y)
				if not shape_maps.has(group):
					shape_maps[group] = PackedInt32Array()
				shape_maps[group].append(key)


static func id(shape: int, span: int, variant: int, code := 0) -> int:
	return ((shape * 17 + span) * 12 + variant) * 2048 + code


@warning_ignore("integer_division")
static func parts(key: int) -> Vector4i:
	var base := key / 2048
	return Vector4i(base / 12 / 17, base / 12 % 17, base % 12, key % 2048)


# Exhaust the target's reachable stops with every other penguin fixed in place.
static func can_solve_alone(board: Board, start: PackedInt32Array, goal: int, piece: int) -> bool:
	var positions := start.duplicate()
	var queue := PackedInt32Array([start[piece]])
	var seen := {start[piece]: true}
	var cursor := 0
	while cursor < queue.size():
		positions[piece] = queue[cursor]
		cursor += 1
		for dir in 4:
			var dest := board.stop(positions, piece, dir)
			if dest == goal:
				return true
			if dest >= 0 and not seen.has(dest):
				seen[dest] = true
				queue.append(dest)
	return false


static func classic_round(variant: int) -> Dictionary:
	return restore_round(classics[variant])


static func restore_round(record: Dictionary) -> Dictionary:
	var c: Array = record.get("center", [7, 7, 2, 2])
	var board := Board.new([], Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3])))
	board.walls = PackedInt32Array(record.walls)
	for cell: String in record.targets:
		board.targets[int(cell)] = int(record.targets[cell])
	for cell: String in record.mirrors:
		board.mirrors[int(cell)] = int(record.mirrors[cell])
	var solution := PackedInt32Array(record.solution)
	return {"board": board, "positions": PackedInt32Array(record.positions), "new": true,
		"puzzle": {"goal_cell": int(record.goal), "goal_piece": board.targets[int(record.goal)],
			"solution": solution, "minimum": solution.size(), "status": "solved"}}


static func distance(a: int, b: int) -> int:
	return absi(a % 16 - b % 16) + absi((a >> 4) - (b >> 4))
