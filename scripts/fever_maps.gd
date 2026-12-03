extends RefCounted

const Catalog = preload("res://scripts/map_catalog.gd")
const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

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
