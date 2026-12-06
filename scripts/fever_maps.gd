extends RefCounted

const Catalog = preload("res://scripts/map_catalog.gd")
const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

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


# Exterior air is flood-filled from beyond the board, so enclosed holes stay dark.
static func outer_edges(board) -> Dictionary[int, int]:
	var outside := {Vector2i(-1, -1): true}
	var queue: Array[Vector2i] = [Vector2i(-1, -1)]
	var bounds := Rect2i(Vector2i(-1, -1), board.extent + Vector2i(2, 2))
	var edges: Dictionary[int, int] = {}
	var cursor := 0
	while cursor < queue.size():
		var p := queue[cursor]
		cursor += 1
		for dir in 4:
			var next := p + Vector2i(DIRS[dir])
			if not bounds.has_point(next) or outside.has(next):
				continue
			var cell := next.y * 16 + next.x
			if next.x >= 0 and next.y >= 0 and next.x < board.extent.x and next.y < board.extent.y and board.fixed_cells.has(cell):
				edges[cell] = edges.get(cell, 0) | (1 << ((dir + 2) % 4))
			else:
				outside[next] = true
				queue.append(next)
	return edges


static func burst_pool() -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for shape in [5, 6, 17, 28]:
		for variant in [0, 5, 8]:
			var key := Catalog.id(shape, 6 if variant == 0 else 8, variant)
			var r := Catalog.build(key)
			var edges := outer_edges(r.board)
			var best := 0
			var action := -1
			var start := -1
			for piece in r.positions.size():
				var positions: PackedInt32Array = r.positions.duplicate()
				for cell: int in r.board.fixed_cells:
					if r.positions.has(cell) and cell != r.positions[piece]:
						continue
					positions[piece] = cell
					for dir in 4:
						var route: PackedInt32Array = r.board.trace(positions, piece, dir)
						if route.size() > best and edges.get(route[-1], 0) & (1 << dir):
							best = route.size()
							action = piece * 4 + dir
							start = cell
			if action >= 0:
				r.positions[action >> 2] = start
				pool.append({"key":key, "round":r, "edges":edges, "action":action})
	return pool
