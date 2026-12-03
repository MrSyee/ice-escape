extends RefCounted

const Board = preload("res://scripts/board.gd")
const Atlas = preload("res://scripts/shape_atlas.gd")

# Keep a spanning tree open. Every remaining edge can be closed in any prefix.
static func wall_order(board: Board, seed_value: int) -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	var parent := {}
	for cell: int in board.fixed_cells:
		parent[cell] = cell
		for dir in [1, 2]:
			if not board.walls[cell] & (1 << dir):
				edges.append(Vector2i(cell, dir))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(edges.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var edge := edges[i]
		edges[i] = edges[j]
		edges[j] = edge
	var removable: Array[Vector2i] = []
	for edge in edges:
		var a := component(parent, edge.x)
		var b := component(parent, edge.x + Board.STEPS[edge.y])
		if a == b:
			removable.append(edge)
		else:
			parent[a] = b
	return removable


static func component(parent: Dictionary, cell: int) -> int:
	while parent[cell] != cell:
		cell = parent[cell]
	return cell


static func layout(shape: int, span: int, variant: int) -> Dictionary:
	var r := Atlas.build(shape, span, variant)
	r.edges = wall_order(r.board, 20261203 + shape * 10000 + span * 100 + variant)
	return r
