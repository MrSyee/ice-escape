extends Control

signal arrived(location: int)

@export var home_mode := false

const Scenery := preload("res://scripts/village_scenery.gd")
const COATS := ["ff4859", "92d73f", "32a7ff", "ffd400", "1b1a1a"]
const FACES := [
	preload("res://assets/characters/penguin-red.png"),
	preload("res://assets/characters/penguin-green.png"),
	preload("res://assets/characters/penguin-blue.png"),
	preload("res://assets/characters/penguin-yellow.png"),
	preload("res://assets/characters/penguin-black.png")
]
const FONT := preload("res://assets/fonts/Jua-Regular.ttf")
const NAMES := ["눈꽃 마을", "노을 포구", "달빛 고개"]
const PLACES := [
	["빨간 우체국", "풍차 언덕", "숲속 시계탑"],
	["돛단배 창고", "새벽 어시장", "노을 등대"],
	["산길 찻집", "구름 종각", "별빛 천문대"]
]
const DOORS := [
	[Vector2(243, 1000), Vector2(1037, 622), Vector2(253, 307)],
	[Vector2(919, 966), Vector2(204, 547), Vector2(1005, 251)],
	[Vector2(275, 945), Vector2(1034, 614), Vector2(630, 224)]
]
const SPAWNS := [Vector2(352, 1045), Vector2(815, 960), Vector2(375, 984)]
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
const INK := Color("#285780")
const PAPER := Color("#fff4d9")
const GOLD := Color("#ffca60")
const STICK_RADIUS := 58.0
const IDLE := -2
var last_positions := SPAWNS.duplicate()
var scenery: Scenery
var profiles: Array[Texture2D] = []
var sprat := Scenery._load("sprat.svg")
var bobber := Scenery._load("bobber.svg")
var ball := Scenery._load("beach-ball.svg")
var facing_side := 0
var backs: Array[Texture2D] = []
var fronts: Array[Texture2D] = []
var soles: Texture2D
var activity_time := 0.0
var residents: Array[Dictionary] = []
var region := 0
var hero: Vector2 = SPAWNS[0]
var camera_center := hero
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
	scenery = Scenery.new()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for face: Texture2D in FACES:
		var front := face.get_image()
		front.generate_mipmaps()
		fronts.append(ImageTexture.create_from_image(front))
	var drawing := FileAccess.get_file_as_string(Scenery.DIR + "step.svg")
	var profile := FileAccess.get_file_as_string(Scenery.DIR + "profile-walk.svg")
	for i in COATS.size():
		var color: String = COATS[i]
		var steps := Image.new()
		steps.load_svg_from_string(profile.replace("ff4859", color).replace("#expression", "#face%d" % i))
		steps.generate_mipmaps()
		profiles.append(ImageTexture.create_from_image(steps))
		var image := Image.new()
		image.load_svg_from_string(drawing.replace("ff4859", color))
		image.generate_mipmaps()
		backs.append(ImageTexture.create_from_image(image))
	soles = Scenery._load("feet.svg")
	if not home_mode:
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
	scenery.build(region, DOORS[region], perimeter)
	activity_time = 0.0
	residents.clear()
	facing_back = false
	if home_mode:
		return
	var dock: Vector2 = Scenery.PIER[index]
	var seat: Vector2 = Scenery.BENCH[index]
	var lawn: Vector2 = Scenery.PLAY[index]
	_add_resident(dock + Vector2(0, -99), 1, "fish", dock)
	_add_resident(seat + Vector2(73, 18), 0, "rest", seat + Vector2(0, 3))
	for side in [-1, 1]:
		var end := lawn + Vector2(side * 54, 0)
		_add_resident(end + Vector2(0, 64), 2 if side == -1 else 0, "play", end)
	for i in [1, 2]:
		_add_resident(DOORS[region][i] + Vector2(0, 62), i)
	for i in 3:
		if visits.has_section_key(NAMES[region], PLACES[region][i]):
			_add_resident(DOORS[region][i], i)


func _add_resident(home: Vector2, color: int, action := "", station := Vector2.ZERO) -> void:
	var phase := float(residents.size())
	residents.append({"home": home, "pos": home, "goal": home, "wait": phase * 0.16,
		"phase": phase, "color": color, "back": false, "side": 0, "y": home.y, "action": action,
		"station": station, "active": false, "walking": false, "timer": 0.0})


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
		if not home_mode and event.position.y > size.y - 62:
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
	return not scenery.blocked(point)


func _clear_walk(start: Vector2, end: Vector2) -> bool:
	var steps := ceili(start.distance_to(end) / 6.0)
	for i in steps:
		if not walkable(start.lerp(end, (i + 1.0) / steps)):
			return false
	return true


static func _side(direction: Vector2, previous: int) -> int:
	# Keep the current pose within about six degrees of a diagonal.
	var threshold := 1.25 if previous == 0 else 0.8
	return int(signf(direction.x)) if absf(direction.x) > absf(direction.y) * threshold else 0


func _wander(delta: float) -> void:
	activity_time += delta
	for npc in residents:
		if not npc.action.is_empty():
			_activity(npc, delta)
			continue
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
		npc.walking = next != npc.goal
		npc.side = _side(npc.goal - npc.pos, npc.side)
		npc.back = next.y < npc.pos.y
		npc.phase += npc.pos.distance_to(next) * 0.21
		npc.pos = next
		npc.y = next.y
		if next == npc.goal:
			npc.wait = randf_range(0.6, 2.3)
			npc.back = false


func _activity(npc: Dictionary, delta: float) -> void:
	# Each activity includes an approach, a stay, and a stroll back.
	# Both players share the same clock so they throw and catch together.
	var cycle: float = {"fish": 15.0, "rest": 13.0, "play": 11.0}[npc.action]
	var elapsed := fmod(activity_time, cycle)
	npc.goal = npc.station if elapsed < cycle - 3.0 else npc.home
	var next: Vector2 = npc.pos.move_toward(npc.goal, delta * 62)
	npc.walking = next != npc.pos
	npc.phase += npc.pos.distance_to(next) * 0.22
	npc.side = _side(npc.goal - npc.pos, npc.side)
	npc.back = next.y < npc.pos.y
	npc.pos = next
	npc.y = next.y
	npc.active = npc.pos == npc.station and not npc.walking
	npc.timer = npc.timer + delta if npc.active else 0.0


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
		facing_side = _side(axis, facing_side)
		facing_back = axis.y < 0.0 if facing_side == 0 else axis.y < -0.2
	elif axis.is_zero_approx():
		facing_side = 0
	bob += delta
	_wander(delta)
	camera_center = camera_center.lerp(hero, 1.0 - exp(-delta * 8.5))
	queue_redraw()
	if home_mode:
		return
	for i in 3:
		if hero.distance_to(DOORS[region][i]) < 31:
			_release()
			arrived.emit(i)
			return


func _pill(center: Vector2, width: float, height: float, color: Color, title: String, font_size: int, tint: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(height / 2))
	if home_mode and color != INK:
		box.set_corner_radius_all(16)
		box.border_color = Color("#b5873b") if color == GOLD else Color("#b39771")
		box.set_border_width_all(1)
		box.border_width_bottom = 4
	var area := Rect2(center - Vector2(width, height) / 2, Vector2(width, height))
	draw_style_box(box, area)
	draw_string(FONT, Vector2(area.position.x, center.y + font_size * 0.36), title,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, tint)


func world_transform() -> Transform2D:
	var zoom := maxf(1.15, maxf(size.x, size.y) / Scenery.WORLD.x)
	var extent := size / zoom
	var origin := (camera_center - extent * 0.5).clamp(Vector2.ZERO, Scenery.WORLD - extent)
	return Transform2D(0, Vector2.ONE * zoom, 0, -origin * zoom)


func _draw() -> void:
	if scenery == null:
		return
	var transform := world_transform()
	var zoom := transform.x.x
	var origin := -transform.origin / zoom
	draw_set_transform_matrix(transform)
	scenery.draw_ground(self, bob)
	if not home_mode:
		for point: Vector2 in DOORS[region]:
			draw_arc(point, 19 + sin(bob * 3) * 2, 0, TAU, 36, PAPER, 3, true)
	var items := scenery.layers + residents
	items.append({"y": hero.y})
	items.sort_custom(func(a, b): return a.y < b.y)
	for item in items:
		if item.has("rect"):
			draw_set_transform(-origin * zoom, 0, Vector2.ONE * zoom)
			scenery.draw_object(self, item, bob, origin, zoom)
		elif item.has("pos"):
			var feet: Vector2 = (item.pos - origin) * zoom
			if item.get("chick", false):
				var sway := sin(float(item.phase)) if item.walking else 0.0
				draw_set_transform(feet - Vector2(0, absf(sway) * 3), sway * 0.13, Vector2.ONE * zoom)
				draw_texture_rect(preload("res://assets/ui/penguin-chick.svg"), Rect2(-15,-29,30,30), false)
				continue
			var seated: bool = item.active and item.action == "rest"
			if item.active and item.action == "play":
				var receive: float = cos(item.timer * PI) * (1 if item.color == 2 else -1)
				feet.y -= 10 * pow(maxf(0.0, receive), 10)
			_draw_actor(feet, item.color + 1, 0.73, item.phase, item.walking, item.back, seated, item.side)
			if item.active:
				draw_set_transform(feet, 0, Vector2.ONE * zoom)
				if item.action == "fish":
					_fishing(item.timer)
				elif seated:
					var rise := fmod(item.timer * 12, 23)
					draw_string(FONT, Vector2(14, -44-rise), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
				elif item.action == "play" and item.color == 2:
					_ball(item.timer)
		else:
			_draw_actor((hero - origin) * zoom, 0, 1.0, stride, moving, facing_back, false, facing_side)
	draw_set_transform(Vector2.ZERO)
	if home_mode:
		_draw_hud()
		return
	for i in 3:
		var door: Vector2 = (DOORS[region][i] - origin) * zoom
		var label: String = PLACES[region][i]
		if visits.has_section_key(NAMES[region], label):
			label = "✓ " + label
		var height: float = Scenery.HOUSE_HEIGHTS[region][i] + 28
		if i == 1 and region == 0:
			height += 18
		_pill(door - Vector2(0, minf(height, DOORS[region][i].y - 25) * zoom), 126, 34, INK, label, 18, PAPER)
	_draw_hud()


func _fishing(t: float) -> void:
	var pull := maxf(0, sin(fmod(t, 4.5) * 2.2 - 6.7)) if fmod(t, 4.5) > 3.0 else 0.0
	var tip := Vector2(55 - pull*4, -54 - pull*31)
	var float_pos := Vector2(55 - pull*4, 42 + sin(t*5)*3 - pull*69)
	draw_line(Vector2(13, -12), tip, Color("#58321c"), 4, true)
	draw_line(Vector2(13, -12), tip, Color("#ffbe54"), 2, true)
	draw_line(tip, float_pos, INK, 1, true)
	draw_texture_rect(bobber, Rect2(float_pos - Vector2(5,7), Vector2(10,14)), false)
	if pull > 0.08:
		var hook := float_pos + Vector2(0,12)
		draw_line(float_pos + Vector2(0,6), hook, INK, 1.2, true)
		var angle := PI/2 + 0.22*sin(t*18)
		var center := hook + Vector2.from_angle(angle)*11
		var axes := Transform2D(angle, center)
		var quad := PackedVector2Array()
		for corner in [Vector2(-13,-9), Vector2(13,-9), Vector2(13,9), Vector2(-13,9)]:
			quad.append(axes * corner)
		draw_polygon(quad, PackedColorArray([Color.WHITE]), PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]), sprat)
	else:
		draw_arc(float_pos, 7 + fmod(t*12, 9), 0, TAU, 24, Color("#ffffffab"), 1.4, true)


func _ball(t: float) -> void:
	var f := pingpong(t, 1.0)
	var p := Vector2(17 + 74*f, -22 - 165*f*(1-f))
	draw_texture_rect(ball, Rect2(p-Vector2(11,11), Vector2(22,22)), false)


func _draw_actor(feet: Vector2, color: int, factor: float, phase: float, walking: bool, back: bool, seated := false, side := 0) -> void:
	if not seated:
		draw_set_transform(feet, 0, Vector2(1, 0.32) * factor)
		draw_circle(Vector2.ZERO, 23, Color("#3277ad52"), true, -1, true)
	var sway := sin(phase) if walking else 0.0
	var step := -1.0 if sway < 0 else 1.0
	var rect := Rect2(-34, -64, 68, 68)
	if walking and side != 0:
		draw_set_transform(feet, 0, Vector2(side,1) * factor)
		var frame := 0 if step > 0 else 256
		draw_texture_rect_region(profiles[color], rect, Rect2(frame,0,256,256))
		return
	var angle := -sway * 0.065
	draw_set_transform(feet, angle, Vector2(step,1) * factor)
	if back:
		draw_texture_rect_region(backs[color], rect, Rect2(256 if walking else 0,0,256,256))
		return
	if walking:
		draw_texture_rect(soles, rect, false)
		draw_set_transform(feet, angle, Vector2.ONE * factor)
		# Retain the original face and belly above the new alternating feet.
		var body := PackedVector2Array([Vector2(0,0), Vector2(256,0), Vector2(256,195),
			Vector2(205,205), Vector2(196,216), Vector2(177,223), Vector2(75,223),
			Vector2(59,216), Vector2(48,206), Vector2(0,195)])
		var uv := body.duplicate()
		for i in body.size():
			uv[i] /= 256.0
			body[i] = rect.position + uv[i] * rect.size
		draw_polygon(body, PackedColorArray([Color.WHITE]), uv, fronts[color])
	else:
		var lift := 20.0 if seated else sin(bob*2+phase)*1.2
		draw_set_transform(feet - Vector2(0, lift), 0, Vector2.ONE * factor)
		draw_texture_rect(fronts[color], rect, false)


func _draw_hud() -> void:
	var count := visits.get_section_keys(NAMES[region]).size() if visits.has_section(NAMES[region]) else 0
	_pill(Vector2(92, 40), 156, 43, INK, "%s   %d / 3" % [NAMES[region], count], 19, PAPER)
	var corner := Vector2(size.x - 121, 17)
	draw_rect(Rect2(corner - Vector2(3, 3), Vector2(110, 110)), INK)
	var scale_map := 104.0 / Scenery.WORLD.x
	draw_set_transform(corner, 0, Vector2.ONE * scale_map)
	scenery.draw_ground(self, bob, true)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		var dest: Vector2 = corner + DOORS[region][i] * scale_map
		draw_circle(dest, 6, INK)
		draw_circle(dest, 4, Color("#7bdabc") if visits.has_section_key(NAMES[region], PLACES[region][i]) else Color("#ffcc45"))
	var pin := corner + hero * scale_map
	draw_circle(pin, 6, Color.WHITE)
	draw_circle(pin, 4.5, Color("#f33746"))
	_draw_pad()
	for i in 3:
		var width := size.x / 3
		_pill(Vector2(width * (i + 0.5), size.y - 35), width - 10, 46,
			INK if region == i else PAPER, NAMES[i], 19, PAPER if region == i else INK)


func _draw_pad() -> void:
	draw_circle(_pad(), STICK_RADIUS + 10, Color("#16314965"))
	draw_arc(_pad(), STICK_RADIUS + 10, 0, TAU, 64, Color("#ffffffb8"), 2, true)
	draw_circle(_pad() + stick * STICK_RADIUS, 29, Color("#fff9e8ed"))
	draw_circle(_pad() + stick * STICK_RADIUS, 22, Color("#b7d5da"))
