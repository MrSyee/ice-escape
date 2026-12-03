extends "res://tests/shape_play.gd"

const Catalog = preload("res://scripts/map_catalog.gd")
const Trials = preload("res://scripts/wall_trials.gd")

func _initialize() -> void:
	var pairs := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	for shape in Atlas.SHAPES.size():
		for span: int in SPANS:
			for variant in 10:
				var r := Catalog.Layout.layout(shape, span, variant)
				if span == 8:
					var edges := Trials.candidates(r.board)
					if not edges.is_empty():
						var edge := edges[rng.randi_range(0, edges.size() - 1)]
						if r.edges.is_empty() or r.edges[0] != edge:
							var single := Atlas.build(shape, span, variant)
							single.board.add_wall(edge.x, edge.y)
							var code := Catalog.EXPLICIT_EDGE + edge.x * 4 + edge.y
							pairs.append(Catalog.id(shape, span, variant, code))
							pairs.append(breadth_first(single.board, single.positions, single.puzzle.goal_cell, 0).x)
				var added := 0
				for count: int in Catalog.COUNTS:
					if count > r.edges.size():
						break
					while added < count:
						var edge: Vector2i = r.edges[added]
						r.board.add_wall(edge.x, edge.y)
						added += 1
					pairs.append(Catalog.id(shape, span, variant, count))
					pairs.append(breadth_first(r.board, r.positions, r.puzzle.goal_cell, 0).x)
	for i in Catalog.Courses.ROUNDS.size():
		var r := Catalog.Courses.build(i)
		pairs.append(Catalog.id(Catalog.HANDMADE, maxi(r.board.extent.x, r.board.extent.y), i))
		pairs.append(r.puzzle.minimum)
	var file := FileAccess.open("res://assets/map-catalog.json", FileAccess.WRITE)
	file.store_line(JSON.stringify(pairs))
	file.close()
	print("Indexed ", pairs.size() >> 1, " maps")
	quit()
