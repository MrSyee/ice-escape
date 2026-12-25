extends RefCounted

const DIR := "res://idea-demo/village/"
const WORLD := Vector2(1254, 1254)
const GROVES := [
	[Vector2(166, 809), Vector2(558, 806), Vector2(772, 824), Vector2(646, 512), Vector2(380, 449), Vector2(855, 368), Vector2(270, 589)],
	[Vector2(1073, 767), Vector2(582, 693), Vector2(448, 507), Vector2(772, 321), Vector2(305, 819), Vector2(421, 285)],
	[Vector2(140, 751), Vector2(567, 743), Vector2(787, 831), Vector2(445, 394), Vector2(752, 365), Vector2(949, 710)]
]
# Landmark, bench, pier and play area all have their own ground anchors.
const BENCH := [Vector2(222, 747), Vector2(944, 741), Vector2(243, 724)]
const PIER := [Vector2(485, 987), Vector2(682, 899), Vector2(476, 935)]
const PLAY := [Vector2(362, 714), Vector2(766, 712), Vector2(370, 705)]
const HOUSE_WIDTHS := [[218, 158, 110], [191, 178, 136], [195, 179, 172]]
const HOUSE_HEIGHTS := [[216, 212, 230], [185, 159, 213], [182, 182, 179]]
const TRAILS := [
	[Vector2(244, 1004), Vector2(390, 1015), Vector2(411, 860), Vector2(352, 664), Vector2(277, 471), Vector2(253, 311)],
	[Vector2(919, 978), Vector2(850, 850), Vector2(744, 755), Vector2(604, 589), Vector2(446, 523), Vector2(204, 559)],
	[Vector2(275, 955), Vector2(411, 960), Vector2(397, 794), Vector2(481, 612), Vector2(511, 390), Vector2(630, 229)]
]
const SIDE_TRAILS := [
	[Vector2(352, 664), Vector2(657, 715), Vector2(847, 596), Vector2(1037, 635)],
	[Vector2(604, 589), Vector2(713, 448), Vector2(894, 405), Vector2(1005, 256)],
	[Vector2(481, 612), Vector2(676, 523), Vector2(818, 634), Vector2(1034, 623)]
]

var region: int
var wharf := _load("wharf.png")
var winter := _load("post-town.svg")
var inlet := _load("inlet.svg")
var surfaces := _load("surfaces.png")
const WINTER_PROPS := {0: 3, 2: 4, 3: 6, 5: 8, 6: 7, 8: 5}
var nature := _load("polar-nature.svg")
var terrain := _load("polar-terrain.svg")
var buildings := _load("polar-buildings.svg")
var props := _load("polar-props.svg")
var rotor := _load("sails.svg")
var layers: Array[Dictionary] = []
var solids: Array[Rect2] = []
var pond := PackedVector2Array()
var paths: Array[PackedVector2Array] = []
var shore: PackedVector2Array
var detail := PackedVector2Array()
var garden: Array[Dictionary] = []


static func _load(file: String) -> Texture2D:
	var image := Image.load_from_file(DIR + file)
	if file == "wharf.png":
		# Keep soft sprite edges without the translucent matte in the atlas gutters.
		image.convert(Image.FORMAT_RGBA8)
		var rgba := image.get_data()
		var cutoff := 100
		for i in range(3, rgba.size(), 4):
			rgba[i] = clampi((rgba[i] - cutoff) * 255 / (250 - cutoff), 0, 255)
		image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, rgba)
		image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func cell_rect(cell: int) -> Rect2:
	return Rect2(Vector2(cell % 3, cell / 3) * 418, Vector2(418, 418))


# The clock, windmill and bench have their own aspect ratios inside square atlas cells.
static func winter_rect(cell: int) -> Rect2:
	var rect := cell_rect(cell)
	var margin: Vector2 = {1: Vector2(60,0), 2: Vector2(105,0), 3: Vector2(36,0),
		5: Vector2(50,0), 6: Vector2(0,70), 8: Vector2(50,0)}.get(cell, Vector2.ZERO)
	return rect.grow_individual(-margin.x, -margin.y, -margin.x, -margin.y)


static func fit_size(source: Vector2, bounds: Vector2) -> Vector2:
	var scale := bounds / source
	return source * minf(scale.x, scale.y)


func _add(sheet: Texture2D, cell: int, foot: Vector2, size: Vector2, base: Vector2, kind := "") -> void:
	if region == 0 and sheet == buildings:
		sheet = winter
	elif region == 0 and sheet == props and WINTER_PROPS.has(cell):
		sheet = winter
		cell = WINTER_PROPS[cell]
	var src := cell_rect(cell)
	if sheet == props and cell == 3:
		src = Rect2(10, 488, 397, 298)
	if sheet == winter:
		src = winter_rect(cell)
	size = fit_size(src.size, size)
	var rect := Rect2(foot - Vector2(size.x / 2, size.y), size)
	layers.append({"y": foot.y, "rect": rect, "texture": sheet, "src": src, "kind": kind})
	if base != Vector2.ZERO:
		solids.append(Rect2(foot - Vector2(base.x / 2, base.y - 3), base))


func _plant(cell: int, point: Vector2, width: float) -> void:
	if region == 0:
		cell = 4 if cell == 8 else cell + 1
	garden.append({"src": cell_rect(cell),
		"rect": Rect2(point - Vector2(width / 2, width * 0.81), Vector2.ONE * width)})


func build(index: int, doors: Array, boundary: PackedVector2Array) -> void:
	region = index
	shore = boundary
	layers.clear()
	solids.clear()
	paths.clear()
	pond.clear()
	detail.clear()
	garden.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 186 + index
	for i in 3:
		var dims := Vector2(HOUSE_WIDTHS[index][i], HOUSE_HEIGHTS[index][i])
		_add(buildings, index*3+i, doors[i] - Vector2(0, 12), dims,
			Vector2(dims.x * 0.82, 45), "mill" if index == 0 and i == 1 else "house")
	for tree: Vector2 in GROVES[index]:
		_add(props, index, tree, Vector2(130, 161) if index == 0 else Vector2(143, 145), Vector2(27, 19))
		_plant(index * 3, tree + Vector2(24, 8), 50)
		_plant(index * 3 + 1, tree + Vector2(-16, 8), 42)
	for i in shore.size():
		var a := shore[i]
		var b := shore[(i+1) % shore.size()]
		var n := ceili(a.distance_to(b)/52.0)
		for j in n:
			var p := a.lerp(b, float(j)/n)
			if index == 1 and p.x > 800 and p.y > 930:
				continue
			if index != 1 and j == 0 and i%2 == 0 and p.y < 990:
				var root := p.move_toward(WORLD * 0.5, -26)
				_add(props, index, root, Vector2(112, 138), Vector2.ZERO)
			if (i + j) % 3 != 1:
				_plant(index * 3, p, rng.randf_range(40, 82))
			if (i + j) % 4 == 0:
				_plant(index * 3 + rng.randi_range(1, 2), p.move_toward(WORLD * 0.5, 13), rng.randf_range(26, 48))
	_add(props, 3, BENCH[index], Vector2(97, 65), Vector2(89, 18), "bench")
	_add(props, [5, 7, 8][index], doors[0] + [Vector2(-66,39), Vector2(83,6), Vector2(-86,24)][region], Vector2(59, 66), Vector2(27, 17))
	_add(props, [6, 7, 8][index], doors[1] + Vector2(-91, 14), Vector2(73, 75), Vector2(38, 16))
	_add(props, [6, 7, 8][index], doors[2] + Vector2(77, 20), Vector2(58, 64), Vector2(32, 16))
	for i in 56:
		var a := TAU * i / 56
		pond.append(PIER[index] + Vector2(16, 30) + Vector2.from_angle(a) * Vector2(100, 79) * (1.0 + sin(5*a)*0.045))
	for i in range(0,pond.size(),5):
		if i < 34 or i > 47:
			_plant(index * 3,pond[i],rng.randf_range(28, 47))
			if i%3 == 0:
				_plant(8,pond[i]+Vector2(5, 7),rng.randf_range(29, 50))
	for points in [TRAILS[index], SIDE_TRAILS[index]]:
		var curve := Curve2D.new()
		for i in points.size():
			var tangent: Vector2 = (points[mini(i+1, points.size()-1)] - points[maxi(0, i-1)]) / 6.0
			curve.add_point(points[i], -tangent, tangent)
		paths.append(curve.get_baked_points())
	for i in 315:
		var point := Vector2(rng.randf_range(0, WORLD.x), rng.randf_range(0, WORLD.y))
		if Geometry2D.is_point_in_polygon(point, shore):
			detail.append(point)
			if i%4 == 0 and point.distance_to(PIER[index]) > 139 and not blocked(point):
				var on_path := false
				for route in paths:
					for sample in route:
						if point.distance_squared_to(sample) < 1400:
							on_path = true
							break
				if not on_path:
					_plant(index*3+rng.randi_range(1,2),point,rng.randf_range(15,34))


func blocked(point: Vector2) -> bool:
	for base in solids:
		if base.has_point(point):
			return true
	var pier: Vector2 = PIER[region]
	return Geometry2D.is_point_in_polygon(point, pond) and not Rect2(pier - Vector2(30, 90), Vector2(60, 105)).has_point(point)


func _surface(c: CanvasItem, outline: PackedVector2Array, tile: int, tint: Color) -> void:
	var uv := PackedVector2Array()
	for p in outline:
		uv.append(Vector2(tile % 2, tile / 2) * 0.5 + Vector2(0.004, 0.004) + p / WORLD * 0.492)
	c.draw_polygon(outline, PackedColorArray([tint]), uv, terrain)


func draw_ground(c: CanvasItem, clock: float, small := false) -> void:
	c.draw_texture_rect_region(terrain, Rect2(Vector2.ZERO, WORLD), Rect2(630,630,620,620), Color("#ffffff"))
	var edge := shore.duplicate()
	edge.append(shore[0])
	c.draw_polyline(edge, Color("#edfff8"), 13, true)
	c.draw_polyline(edge, Color("#89cdee"), 6, true)
	_surface(c, shore, region, Color.WHITE)
	for route in paths:
		var tint: Color = [Color("#b5e3fa"), Color("#fff6ce"), Color("#fefbff")][region]
		for width in [53, 46, 39, 32]:
			c.draw_polyline(route, Color(tint, 0.24), width, true)
			c.draw_circle(route[0], width*0.5, Color(tint, 0.18))
			c.draw_circle(route[-1], width*0.5, Color(tint, 0.18))
	if not small:
		for i in detail.size():
			var p := detail[i]
			if i % 5 == 0:
				var ray := Vector2.UP * (3 + sin(clock * 2 + i))
				c.draw_line(p - ray, p + ray, Color.WHITE, 1.6, true)
				c.draw_line(p - ray.orthogonal(), p + ray.orthogonal(), Color.WHITE, 1.6, true)
			else:
				c.draw_circle(p, 1 + i % 3, Color("#ffffff99"), true, -1, true)
	var rim := pond.duplicate()
	rim.append(pond[0])
	c.draw_polyline(rim, Color("#85ceee"), 11, true)
	c.draw_polyline(rim, Color("#e4ffff"), 7, true)
	_surface(c, pond, 3, Color("#98dbff"))
	if small:
		return
	for plant in garden:
		c.draw_texture_rect_region(inlet if region == 0 else nature, plant.rect, plant.src)
	var pier: Vector2 = PIER[region]
	for i in 8:
		var wave := pier + Vector2(-45 + i*18, 39 + sin(i*3.7)*26)
		c.draw_line(wave, wave + Vector2(9 + sin(clock*2+i)*4, 0), Color("#ffffffaa"), 1.5, true)
	if region == 1:
		c.draw_texture_rect_region(props, Rect2(855, 1002, 105, 132), Rect2(440,422,362,410))
	var dock := Rect2(pier-Vector2(43, 77), Vector2(86, 103))
	if region == 0:
		c.draw_texture_rect_region(inlet, dock, Rect2(34,0,350,418))
	else:
		c.draw_texture_rect_region(props, dock, Rect2(440,422,362,410))
	for item in layers:
		var foot := Vector2(item.rect.get_center().x, item.y)
		var radii := Vector2(item.rect.size.x * 0.41, 10)
		var shadow := PackedVector2Array()
		for i in 32:
			shadow.append(foot + Vector2(0, -6) + Vector2.from_angle(TAU * i / 32) * radii)
		c.draw_colored_polygon(shadow, Color("#498ece40"))


func draw_object(c: CanvasItem, item: Dictionary, clock: float, origin: Vector2, zoom: float) -> void:
	c.draw_texture_rect_region(item.texture, item.rect, item.src)
	if item.kind == "mill":
		var hub: Vector2 = item.rect.position + item.rect.size * Vector2(0.5, 0.45)
		c.draw_set_transform((hub-origin)*zoom, clock*0.71, Vector2.ONE*zoom)
		c.draw_texture_rect(rotor, Rect2(-112,-112,224,224), false)
