extends Control

signal arrived(location: int)

const Scenery := preload("res://scripts/village_scenery.gd")
const FRIEND_BACK := [
	preload("res://assets/characters/penguin-green-up.png"),
	preload("res://assets/characters/penguin-blue-up.png"),
	preload("res://assets/characters/penguin-yellow-up.png")
]
const HOMES := [
	[Vector2(389,1043), Vector2(228,1050), Vector2(304,791), Vector2(860,618), Vector2(387,298), Vector2(667,608)],
	[Vector2(787,942), Vector2(976,980), Vector2(687,866), Vector2(306,555), Vector2(1002,337), Vector2(614,519)],
	[Vector2(238,998), Vector2(375,958), Vector2(325,748), Vector2(949,648), Vector2(621,283), Vector2(666,671)]
]
const FONT := preload("res://assets/fonts/Jua-Regular.ttf")
const HERO := preload("res://assets/characters/penguin-red.png")
const BACK := preload("res://assets/characters/penguin-red-up.png")
const FRIENDS := [
	preload("res://assets/characters/penguin-green.png"),
	preload("res://assets/characters/penguin-blue.png"),
	preload("res://assets/characters/penguin-yellow.png")
]
const NAMES := ["눈꽃 마을", "노을 포구", "달빛 고개"]
const PLACES := [
	["빨간 우체국", "풍차 언덕", "숲속 시계탑"],
	["돛단배 창고", "새벽 어시장", "노을 등대"],
	["산길 찻집", "구름 종각", "별빛 천문대"]
]
const ART := ["snow", "port", "pass"]
const DOORS := [
	[Vector2(243, 1000), Vector2(1037, 622), Vector2(253, 307)],
	[Vector2(919, 966), Vector2(204, 547), Vector2(1005, 251)],
	[Vector2(275, 945), Vector2(1034, 614), Vector2(630, 224)]
]
const SPAWNS := [Vector2(307, 1067), Vector2(857, 993), Vector2(318, 1023)]
# Feet collide in illustration coordinates. The perimeter excludes water and dense forest.
const EDGES := [
	[
		88,260, 204,153, 379,181, 561,72, 900,87, 1070,221, 1158,264,
		1147,426, 1190,580, 1098,795, 991,924, 873,1015, 855,1120, 550,1170,
		107,1069, 108,841, 163,752, 129,634, 161,558, 104,498, 223,358,
		94,318
	],
	[
		89,246, 257,131, 502,156, 719,60, 1007,67, 1192,198, 1157,333,
		1084,469, 1098,589, 1172,693, 1082,836, 1094,953, 936,1012, 923,1092,
		883,1092, 885,1014, 790,1000, 671,1112, 496,1110, 202,967, 260,849,
		139,732, 195,617, 83,548, 164,413, 125,305
	],
	[
		77,626, 146,512, 130,433, 279,324, 298,194, 439,148, 545,132, 640,112,
		743,148, 969,131, 1116,294, 1077,448, 1150,563, 1090,721, 1104,823,
		917,1010, 841,1064, 603,1170, 325,1057, 85,916, 157,769, 63,678
	]
]
# Building footprints, benches, trees and boulders. Flowers and bare ground stay walkable.
const BLOCKS := [
	[
		Rect2(118, 924, 250, 60), Rect2(923, 552, 225, 57), Rect2(163, 240, 195, 52),
		Rect2(297, 327, 70, 37), Rect2(935, 636, 63, 38), Rect2(562, 1060, 77, 44),
		Rect2(699, 1050, 53, 55), Rect2(775, 166, 53, 66), Rect2(150, 973, 43, 54),
		Rect2(293, 977, 63, 33), Rect2(651, 1090, 43, 38)],
	[
		Rect2(843, 902, 194, 51), Rect2(105, 485, 183, 48), Rect2(966, 194, 121, 41),
		Rect2(268, 265, 193, 60), Rect2(781, 118, 183, 154), Rect2(858, 265, 111, 61),
		Rect2(835, 535, 159, 46), Rect2(389, 707, 133, 62), Rect2(538, 1015, 94, 44)],
	[
		Rect2(150, 874, 183, 49), Rect2(951, 544, 170, 45), Rect2(523, 171, 207, 37),
		Rect2(389, 877, 123, 53), Rect2(273, 520, 126, 25), Rect2(310, 360, 78, 43),
		Rect2(845, 347, 84, 87), Rect2(787, 572, 97, 51), Rect2(892, 516, 60, 52),
		Rect2(519, 415, 101, 34), Rect2(376, 622, 65, 33), Rect2(792, 960, 98, 49)]
]
const INK := Color("#19384a")
const PAPER := Color("#fff6df")
const STICK_RADIUS := 58.0
const IDLE := -2
var last_positions := SPAWNS.duplicate()
var scenery: Scenery
var residents: Array[Dictionary] = []
var region := 0
var hero: Vector2 = SPAWNS[0]
var camera_center := hero
var art: ImageTexture
var perimeter: PackedVector2Array
var stick_id := IDLE
var stick := Vector2.ZERO
var facing_back := false
var stride := 0.0
var bob := 0.0
var moving := false
var waiting_for_release := false
var visits := ConfigFile.new()
var save_path := "user://village-demo.cfg"


func _ready() -> void:
	visits.load(save_path)
	_switch(0)


func _switch(index: int) -> void:
	_release()
	last_positions[region] = hero
	region = index
	hero = last_positions[index]
	camera_center = hero
	perimeter.clear()
	var edge: Array = EDGES[index]
	for i in range(0, edge.size(), 2):
		perimeter.append(Vector2(edge[i], edge[i + 1]))
	var file := "res://idea-demo/village/%s-field.png" % ART[index]
	var image := Image.load_from_file(file)
	image.generate_mipmaps()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art = ImageTexture.create_from_image(image)
	scenery = Scenery.new(region, art.get_size())
	residents.clear()
	for i in HOMES[region].size():
		_add_resident(HOMES[region][i], i % 3)
	for i in 3:
		if visits.has_section_key(NAMES[region], PLACES[region][i]):
			_add_resident(DOORS[region][i], i)
	facing_back = false


func _add_resident(home: Vector2, color: int) -> void:
	var phase := float(residents.size())
	residents.append({"home": home, "pos": home, "goal": home, "wait": phase * 0.16,
		"phase": phase, "color": color, "back": false, "y": home.y})


func complete(index: int) -> void:
	if visits.has_section_key(NAMES[region], PLACES[region][index]):
		return
	_add_resident(DOORS[region][index], index)
	visits.set_value(NAMES[region], PLACES[region][index], true)
	visits.save(save_path)


func resume(index: int) -> void:
	hero = DOORS[region][index] + Vector2(0, 44)
	camera_center = hero
	facing_back = false
	waiting_for_release = true
	show()


func _release() -> void:
	stick_id = IDLE
	stick = Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release()


func _pad() -> Vector2:
	return Vector2(103, size.y - 160)


func _gui_input(event: InputEvent) -> void:
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	var id: int = event.index if touch else -1
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if not touch and event.button_index != MOUSE_BUTTON_LEFT:
			return
		if not event.pressed:
			if id == stick_id:
				_release()
			return
		if stick_id != IDLE:
			return
		if event.position.y > size.y - 62:
			_switch(clampi(int(event.position.x / size.x * 3), 0, 2))
			return
		if event.position.distance_to(_pad()) > 94:
			return
		stick_id = id
	elif not (event is InputEventMouseMotion or event is InputEventScreenDrag):
		return
	if id == stick_id:
		stick = ((event.position - _pad()) / STICK_RADIUS).limit_length()
		accept_event()


func walkable(point: Vector2) -> bool:
	if not Geometry2D.is_point_in_polygon(point, perimeter):
		return false
	for trunk: Vector2 in Scenery.GROVES[region]:
		if point.distance_squared_to(trunk) < 15 * 15:
			return false
	for obstacle: Rect2 in BLOCKS[region]:
		if obstacle.has_point(point):
			return false
	return true


func _clear_walk(start: Vector2, end: Vector2) -> bool:
	var steps := ceili(start.distance_to(end) / 6.0)
	for i in steps:
		if not walkable(start.lerp(end, (i + 1.0) / steps)):
			return false
	return true


func _wander(delta: float) -> void:
	for npc in residents:
		npc.wait -= delta
		if npc.wait > 0:
			continue
		if npc.pos == npc.goal:
			for attempt in 12:
				var point: Vector2 = npc.home + Vector2.from_angle(randf() * TAU) * randf_range(42, 157)
				if npc.pos.distance_to(point) > 36 and _clear_walk(npc.pos, point):
					npc.goal = point
					break
			if npc.pos == npc.goal:
				npc.wait = 0.6
				continue
		var next: Vector2 = npc.pos.move_toward(npc.goal, delta * (37 + npc.color * 7))
		if not walkable(next):
			npc.goal = npc.pos
			continue
		npc.back = next.y < npc.pos.y
		npc.phase += npc.pos.distance_to(next) * 0.21
		npc.pos = next
		npc.y = next.y
		if next == npc.goal:
			npc.wait = randf_range(0.6, 2.3)
			npc.back = false


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var axis := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if stick.length() > 0.1:
		axis = stick
	elif axis.is_zero_approx():
		axis = Vector2(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
			int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W))).limit_length()
	if waiting_for_release:
		waiting_for_release = not axis.is_zero_approx()
		axis = Vector2.ZERO
	var step := axis * minf(delta, 0.05) * 215.0
	var before := hero
	if walkable(hero + Vector2(step.x, 0)):
		hero.x += step.x
	if walkable(hero + Vector2(0, step.y)):
		hero.y += step.y
	moving = hero != before
	if moving:
		stride += hero.distance_to(before) * 0.08
		facing_back = axis.y < -0.2
	bob += delta
	_wander(delta)
	camera_center = camera_center.lerp(hero, 1.0 - exp(-delta * 8.5))
	queue_redraw()
	for i in 3:
		if hero.distance_to(DOORS[region][i]) < 31:
			_release()
			arrived.emit(i)
			return


func _pill(center: Vector2, width: float, height: float, color: Color, title: String, font_size: int, tint: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(height / 2))
	var area := Rect2(center - Vector2(width, height) / 2, Vector2(width, height))
	draw_style_box(box, area)
	draw_string(FONT, Vector2(area.position.x, center.y + font_size * 0.36), title,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, tint)


func _draw() -> void:
	if not art:
		return
	var zoom := maxf(1.34, maxf(size.x, size.y) / art.get_width())
	var extent := size / zoom
	var origin := (camera_center - extent * 0.5).clamp(Vector2.ZERO, art.get_size() - extent)
	draw_texture_rect_region(art, Rect2(Vector2.ZERO, size), Rect2(origin, extent))
	draw_set_transform(-origin * zoom, 0, Vector2.ONE * zoom)
	if region == 0:
		scenery.clear_sails(self, art)
	for trunk: Vector2 in Scenery.GROVES[region]:
		draw_set_transform((trunk - origin) * zoom, 0, Vector2(zoom, zoom * 0.32))
		draw_circle(Vector2.ZERO, 32, Color("#17334c30"))
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		var door: Vector2 = (DOORS[region][i] - origin) * zoom
		draw_arc(door, 22 + sin(bob * 3) * 2, 0, TAU, 36, PAPER, 3, true)
	# Draw both scenery and walkers from back to front, based on their feet.
	var items := scenery.layers + residents
	items.append({"y": hero.y})
	items.sort_custom(func(a, b): return a.y < b.y)
	for item in items:
		if item.has("points"):
			draw_set_transform(-origin * zoom, 0, Vector2.ONE * zoom)
			draw_polygon(item.points, PackedColorArray([Color.WHITE]), item.uv, art)
			if item.mill:
				scenery.draw_mill(self, art, bob * 0.71)
		elif item.has("pos"):
			var pose: Texture2D = FRIEND_BACK[item.color] if item.back else FRIENDS[item.color]
			_draw_actor((item.pos - origin) * zoom, pose, 0.72, item.phase, item.wait <= 0)
		else:
			_draw_actor((hero - origin) * zoom, BACK if facing_back else HERO, 1.0, stride, moving)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		var door: Vector2 = (DOORS[region][i] - origin) * zoom
		var label: String = PLACES[region][i]
		if visits.has_section_key(NAMES[region], label):
			label = "✓ " + label
		var height := 282 if region == 0 and i == 1 else 205
		height = mini(height, int(DOORS[region][i].y) - 30)
		_pill(door - Vector2(0, height * zoom), 126, 34, INK, label, 18, PAPER)
	_draw_hud()


func _draw_actor(feet: Vector2, sprite: Texture2D, factor: float, phase: float, walking: bool) -> void:
	draw_set_transform(feet, 0, Vector2(1, 0.32) * factor)
	draw_circle(Vector2.ZERO, 24, Color("#1a344653"))
	var sway := sin(phase) if walking else 0.0
	draw_set_transform(feet, sway * 0.12, Vector2.ONE * factor)
	var lift := absf(sway) * 5 if walking else sin(bob * 2 + phase) * 1.2
	draw_texture_rect(sprite, Rect2(-34, -64 - lift, 68, 68), false)


func _draw_hud() -> void:
	var count := visits.get_section_keys(NAMES[region]).size() if visits.has_section(NAMES[region]) else 0
	_pill(Vector2(92, 40), 156, 43, INK, "%s   %d / 3" % [NAMES[region], count], 19, PAPER)
	var corner := Vector2(size.x - 121, 17)
	draw_rect(Rect2(corner - Vector2(3, 3), Vector2(110, 110)), INK)
	draw_texture_rect(art, Rect2(corner, Vector2(104, 104)), false)
	var scale_map := 104.0 / art.get_width()
	for i in 3:
		var dest: Vector2 = corner + DOORS[region][i] * scale_map
		draw_circle(dest, 6, INK)
		draw_circle(dest, 4, Color("#7bdabc") if visits.has_section_key(NAMES[region], PLACES[region][i]) else Color("#ffcc45"))
	var pin := corner + hero * scale_map
	draw_circle(pin, 6, Color.WHITE)
	draw_circle(pin, 4.5, Color("#f33746"))
	draw_circle(_pad(), STICK_RADIUS + 10, Color("#16314965"))
	draw_arc(_pad(), STICK_RADIUS + 10, 0, TAU, 64, Color("#ffffffb8"), 2, true)
	draw_circle(_pad() + stick * STICK_RADIUS, 29, Color("#fff9e8ed"))
	draw_circle(_pad() + stick * STICK_RADIUS, 22, Color("#b7d5da"))
	for i in 3:
		var width := size.x / 3
		_pill(Vector2(width * (i + 0.5), size.y - 35), width - 10, 46,
			INK if region == i else PAPER, NAMES[i], 19, PAPER if region == i else INK)
