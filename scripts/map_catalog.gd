extends RefCounted

const Atlas = preload("res://scripts/shape_atlas.gd")
const Courses = preload("res://scripts/original_rounds.gd")
const Layout = preload("res://scripts/density_layout.gd")
const HANDMADE := 30
const CORNER := 1536
const Corners = preload("res://scripts/corner_puzzles.gd")
const EXPLICIT_EDGE := 32
const COUNTS := [0, 1, 2, 3, 4, 6, 8, 12, 16, 24]
static var minima: Dictionary[int, int] = {}


static func load_index() -> void:
	if not minima.is_empty():
		return
	Corners.load_patterns()
	for shape in Corners.shapes.size():
		for size_index in Corners.shapes[shape].size():
			var layouts: Array = Corners.shapes[shape][size_index]
			for variant in layouts.size():
				var entry: Array = layouts[variant]
				minima[id(shape, size_index + 6, variant, CORNER + entry[1].size())] = entry[3].size()
	var pairs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map-catalog.json"))
	for i in range(0, pairs.size(), 2):
		minima[int(pairs[i])] = int(pairs[i + 1])


static func id(shape: int, span: int, variant: int, wall_code: int = 0) -> int:
	return ((shape * 17 + span) * 12 + variant) * 2048 + wall_code


@warning_ignore("integer_division")
static func parts(key: int) -> Vector4i:
	var base := key / 2048
	return Vector4i(base / 12 / 17, base / 12 % 17, base % 12, key % 2048)


static func wall_count(code: int) -> int:
	if code >= CORNER:
		return code - CORNER
	return 1 if code >= EXPLICIT_EDGE else code


static func shape_name(shape: int) -> String:
	return "기본판" if shape == HANDMADE else str(Atlas.SHAPES[shape].name)


static func title(key: int) -> String:
	var p := parts(key)
	var special := " · 비교벽" if p.w >= EXPLICIT_EDGE else ""
	if p.w >= CORNER:
		special = " · ㄱ자 골"
	return "%s %d칸 · 배치 %d · 벽 %d%s" % [shape_name(p.x), p.y, p.z + 1, wall_count(p.w), special]


static func build(key: int) -> Dictionary:
	var p := parts(key)
	if p.w >= CORNER:
		return Corners.build(p.x, p.y, p.z)
	if p.x == HANDMADE:
		return Courses.build(p.z)
	var r := Atlas.build(p.x, p.y, p.z)
	if p.w >= EXPLICIT_EDGE:
		var edge := p.w - EXPLICIT_EDGE
		r.board.add_wall(edge >> 2, edge % 4)
	elif p.w > 0:
		var edges := Layout.wall_order(r.board, 20261203 + p.x * 10000 + p.y * 100 + p.z)
		for edge: Vector2i in edges.slice(0, p.w):
			r.board.add_wall(edge.x, edge.y)
	# Routes from the empty board do not apply after adding a wall.
	if p.w != 0:
		r.puzzle.erase("solution")
		r.puzzle.minimum = minima[key]
	return r
