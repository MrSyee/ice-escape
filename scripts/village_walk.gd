extends Control

signal arrived(location: int)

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
		77,626, 146,512, 130,433, 279,324, 298,194, 439,148, 572,224,
		743,185, 969,131, 1116,294, 1077,448, 1150,563, 1090,721, 1104,823,
		917,1010, 841,1064, 603,1170, 325,1057, 85,916, 157,769, 63,678
	]
]
# Building footprints, benches, trees and boulders. Flowers and bare ground stay walkable.
const BLOCKS := [
	[
		Rect2(118, 845, 250, 139), Rect2(923, 452, 225, 157), Rect2(163, 161, 195, 131),
		Rect2(297, 327, 70, 37), Rect2(935, 636, 63, 38), Rect2(562, 1060, 77, 44),
		Rect2(699, 1050, 53, 55), Rect2(775, 166, 53, 66), Rect2(150, 973, 43, 54),
		Rect2(293, 977, 63, 33), Rect2(651, 1090, 43, 38)],
	[
		Rect2(843, 821, 194, 132), Rect2(105, 385, 183, 148), Rect2(966, 87, 121, 148),
		Rect2(268, 210, 193, 115), Rect2(781, 118, 183, 154), Rect2(858, 265, 111, 61),
		Rect2(835, 497, 159, 84), Rect2(389, 707, 133, 62), Rect2(538, 1015, 94, 44)],
	[
		Rect2(150, 782, 183, 141), Rect2(951, 438, 170, 151), Rect2(523, 67, 207, 141),
		Rect2(389, 833, 123, 97), Rect2(273, 475, 126, 70), Rect2(310, 332, 78, 71),
		Rect2(845, 347, 84, 87), Rect2(787, 572, 97, 51), Rect2(892, 516, 60, 52),
		Rect2(519, 415, 101, 34), Rect2(376, 622, 65, 33), Rect2(792, 960, 98, 49)]
]
const INK := Color("#19384a")
const PAPER := Color("#fff6df")
const STICK_RADIUS := 58.0
const IDLE := -2
var last_positions := SPAWNS.duplicate()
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
	facing_back = false


func complete(index: int) -> void:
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
	for obstacle: Rect2 in BLOCKS[region]:
		if obstacle.has_point(point):
			return false
	return true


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
	for i in 3:
		var door: Vector2 = (DOORS[region][i] - origin) * zoom
		var label: String = PLACES[region][i]
		if visits.has_section_key(NAMES[region], label):
			label = "✓ " + label
			draw_texture_rect(FRIENDS[i], Rect2(door + Vector2(48, -24), Vector2(41, 41)), false)
		draw_arc(door, 22 + sin(bob * 3) * 2, 0, TAU, 36, PAPER, 3, true)
		_pill(door - Vector2(0, 164), 126, 34, INK, label, 18, PAPER)
	var feet := (hero - origin) * zoom
	draw_set_transform(feet, 0, Vector2(1, 0.32))
	draw_circle(Vector2.ZERO, 24, Color("#1a344653"))
	var sway := sin(stride) if moving else 0.0
	draw_set_transform(feet, sway * 0.12)
	var lift := absf(sway) * 5 if moving else sin(bob * 2) * 1.2
	draw_texture_rect(BACK if facing_back else HERO, Rect2(-34, -64 - lift, 68, 68), false)
	draw_set_transform(Vector2.ZERO)
	_draw_hud()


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
