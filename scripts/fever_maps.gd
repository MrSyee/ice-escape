extends RefCounted

const Catalog = preload("res://scripts/map_catalog.gd")
const Board = preload("res://scripts/board.gd")
const BURST_DIRECTIONS := [1, 3, 0, 2] # Right, left, up, down.
const LANES := 5
const LANE_LENGTH := 8

# Ranked map ID -> [three starting cells, shortest route].
const ADVANCED_LAYOUTS: Dictionary[int, Array] = {
	374277: [[50, 4, 6], [2, 10, 1, 5, 0, 3, 2]],
	1142277: [[122, 96, 121], [5, 6, 8, 3, 0, 1]],
	2893317: [[107, 10, 11], [3, 6, 11, 4, 0, 1]],
	4165125: [[172, 168, 152], [5, 10, 7, 3, 0]],
	4582917: [[245, 244, 225], [4, 3, 0, 6, 8, 1]],
	5830149: [[240, 241, 224], [4, 7, 8, 0, 1, 2, 3, 0]],
	6653445: [[21, 0, 1], [9, 5, 0, 3, 2, 1]],
	7040517: [[32, 96, 64], [4, 9, 2, 1, 0]],
	7851525: [[28, 2, 49], [0, 5, 6, 3, 9, 2]],
	8238597: [[118, 26, 128], [2, 3, 7, 8, 0, 1, 2]],
	8250885: [[112, 145, 134], [2, 5, 10, 1, 0, 3]],
	8711685: [[48, 96, 83], [4, 5, 2, 1, 9, 0]],
	8754693: [[117, 112, 96], [0, 3, 9, 4, 5, 2, 1, 0]],
	11200005: [[60, 171, 170], [3, 2, 4, 5, 8, 1, 0]],
	11611653: [[194, 192, 176], [5, 4, 3, 9, 0, 1]],
	11974149: [[8, 150, 134], [11, 4, 7, 3, 2, 3]],
}


static func normal_round(key: int) -> Dictionary:
	var round_data := Catalog.build(key)
	if ADVANCED_LAYOUTS.has(key):
		var layout := ADVANCED_LAYOUTS[key]
		round_data.positions = PackedInt32Array(layout[0])
		round_data.puzzle.solution = PackedInt32Array(layout[1])
		round_data.puzzle.minimum = layout[1].size()
	return round_data


@warning_ignore("integer_division")
static func burst_direction(clears: int) -> int:
	return BURST_DIRECTIONS[(clears / LANES) % BURST_DIRECTIONS.size()]


static func burst_board(direction: int) -> Dictionary:
	var horizontal := direction % 2 == 1
	var rows: Array = []
	rows.resize(LANES if horizontal else LANE_LENGTH)
	rows.fill(".".repeat(LANE_LENGTH if horizontal else LANES))
	var board := Board.new(rows)
	var positions := PackedInt32Array()
	var edges: Dictionary[int, int] = {}
	var distance := (LANE_LENGTH - 1) * int(Board.STEPS[direction])
	for piece in LANES:
		var lane := piece * (Board.SIZE if horizontal else 1)
		var start := lane - mini(distance, 0)
		var goal := start + distance
		positions.append(start)
		board.targets[goal] = piece
		edges[goal] = 1 << direction
	return {"board": board, "positions": positions, "edges": edges}
