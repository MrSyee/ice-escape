extends SceneTree

const Trials = preload("res://scripts/wall_trials.gd")
const Atlas = preload("res://scripts/shape_atlas.gd")

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	print("shape,variant,edges,cell,dir,before,status,after,old_wins,wall_stop")
	for shape in Atlas.SHAPES.size():
		for variant in 10:
			var data := Atlas.build(shape, 8, variant)
			var old: Dictionary = data.puzzle
			var edges := Trials.candidates(data.board)
			if edges.is_empty():
				print("%d,%d,0,-1,-1,%d,no_edge,-1,0,0" % [shape, variant, old.minimum])
				continue
			var edge := edges[rng.randi_range(0, edges.size() - 1)]
			Trials.place(data, edge)
			var result: Dictionary = data.puzzle
			var after := int(result.get("minimum", -1))
			var old_wins := replay(data, old.solution, edge)
			var wall_stop := 0
			if after >= 0:
				var played := replay(data, result.solution, edge)
				if played.x == 0:
					push_error("Invalid wall solution")
					quit(1)
					return
				wall_stop = played.y
			print("%d,%d,%d,%d,%d,%d,%s,%d,%d,%d" % [shape,variant,edges.size(),edge.x,edge.y,
					old.minimum,result.status,after,old_wins.x,wall_stop])
	for index in Trials.PICKS.size():
		var pick: Vector4i = Trials.PICKS[index]
		var plain := Trials.build(index, false)
		var wall := Trials.build(index, true)
		var edge := Vector2i(pick.z, pick.w)
		if not Trials.candidates(plain.board).has(edge) or wall.puzzle.status != "solved":
			push_error("Invalid comparison wall at round %d" % (index + 1))
			quit(1)
			return
		if replay(wall, plain.puzzle.solution, edge).x or replay(wall, wall.puzzle.solution, edge) != Vector2i(1, 1):
			push_error("Comparison wall did not change the route at round %d" % (index + 1))
			quit(1)
			return
	quit()


func replay(data: Dictionary, route: PackedInt32Array, edge: Vector2i) -> Vector2i:
	var positions: PackedInt32Array = data.positions.duplicate()
	var used := 0
	for action in route:
		var piece := action >> 2
		var dir := action % 4
		var path: PackedInt32Array = data.board.trace(positions, piece, dir)
		if path.is_empty():
			return Vector2i(0, used)
		positions[piece] = path[-1]
		if (dir == edge.y and path[-1] == edge.x) or (dir == (edge.y + 2) % 4 and path[-1] == edge.x + data.board.STEPS[edge.y]):
			used = 1
	return Vector2i(int(data.board.wins(positions, data.puzzle.goal_cell, data.puzzle.goal_piece)), used)
