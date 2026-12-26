extends Control

signal enter_stage(index: int)
signal go_home
signal change_region

const World := preload("res://scripts/snow_village.gd")
const Walk := preload("res://scripts/village_walk.gd")
const Island := preload("res://scripts/village_scenery.gd")
const FONT := Walk.FONT
const INK := Color("#215379")
const Port := preload("res://scripts/sunset_port.gd")
const PORT_STOPS := [
	Vector2(120, 620), Vector2(263, 587), Vector2(380, 498), Vector2(251, 451),
	Vector2(114, 398), Vector2(53, 278), Vector2(196, 298), Vector2(285, 247),
	Vector2(182, 187), Vector2(375, 148)
]
const SWITCH := Rect2(142, 70, 196, 39)
var port := false
var can_switch := false
var chart := Island._load("harbor-chart.svg")
var boat := Island._load("harbor-boat.svg")
const STOPS := [
	Vector2(106, 587), Vector2(221, 551), Vector2(362, 564), Vector2(248, 442),
	Vector2(366, 383), Vector2(230, 345), Vector2(104, 307), Vector2(117, 222),
	Vector2(222, 209), Vector2(332, 199)
]
const HOME := Rect2(16, 22, 88, 46)
const START := Rect2(327, 701, 121, 61)

var island := Island._load("snow-island.svg")
var selected := 0
var scores: Array = []
var runs: Dictionary = {}
var clock := 0.0
var reveal := 1.0
var cursor := 0.0
var travel: Tween
var stops := STOPS
@onready var village = $"../Home"


func open(records: Array, unlocked: bool, harbor: bool, both: bool, progress := {}) -> void:
	runs = progress
	port = harbor
	can_switch = both
	stops = PORT_STOPS if port else STOPS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	scores = records
	selected = mini(scores.size(), stops.size() - 1)
	cursor = selected
	reveal = 1.0
	show()
	if unlocked and scores.size() < stops.size():
		cursor -= 1
		reveal = 0.0
		travel = create_tween()
		travel.tween_property(self, "reveal", 1.0, 0.42)
		travel.tween_property(self, "cursor", float(selected), 0.38)


func _process(delta: float) -> void:
	if visible:
		clock += delta
		queue_redraw()


func _fit() -> Transform2D:
	var factor := minf(size.x / 480, size.y / 800)
	return Transform2D(0, Vector2.ONE * factor, 0, (size - Vector2(480, 800) * factor) / 2)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) or not event.pressed:
		return
	accept_event()
	var p: Vector2 = _fit().affine_inverse() * event.position
	if HOME.has_point(p):
		if travel:
			travel.kill()
		go_home.emit()
		return
	if travel and travel.is_running():
		return
	if can_switch and SWITCH.has_point(p):
		change_region.emit()
		return
	if START.has_point(p):
		enter_stage.emit(selected)
		return
	for i in mini(scores.size() + 1, stops.size()):
		if p.distance_to(stops[i]) <= 33:
			if selected == i:
				enter_stage.emit(i)
			else:
				selected = i
				travel = create_tween()
				travel.tween_property(self, "cursor", float(i), 0.16 * absf(i - cursor))
			return


func _label(title: String, center: Vector2, width: float, font_size: int, ink := INK) -> void:
	draw_string(FONT, center + Vector2(-width / 2, font_size * 0.36), title, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, ink)


func _box(rect: Rect2, tint: Color, radius: int) -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = tint
	panel.set_corner_radius_all(radius)
	panel.shadow_color = Color("#23609338")
	panel.shadow_offset = Vector2(0, 4)
	panel.shadow_size = 2
	draw_style_box(panel, rect)


func _sprite(sheet: Texture2D, index: int, foot: Vector2, width: float, height: float) -> void:
	var src := Island.winter_rect(index) if sheet == village.scenery.winter else Island.cell_rect(index)
	var size_on_map := Island.fit_size(src.size, Vector2(width, height))
	_draw_sprite(sheet, index, Rect2(foot - size_on_map * Vector2(0.5,1), size_on_map), src)


func _draw_sprite(sheet: Texture2D, _index: int, dest: Rect2, src: Rect2) -> void:
	draw_texture_rect_region(sheet, dest, src)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#79bff4") if port else Color("#6fbff2"))
	draw_rect(Rect2(0, size.y / 2, size.x, size.y / 2), Color("#54b5e9") if port else Color("#46afe4"))
	var fit := _fit()
	draw_set_transform_matrix(fit)
	var backdrop := chart if port else island
	draw_texture_rect(backdrop, Rect2(-528,0,1536,800), false)
	# Mirror only the outer water on screens wider than the panorama.
	var extra := (size.x / fit.x.x - 1536) / 2
	if extra > 0:
		var strip := minf(extra, 360)
		draw_texture_rect_region(backdrop, Rect2(-528-extra,0,extra,800), Rect2(0,0,-strip*2,1600))
		draw_texture_rect_region(backdrop, Rect2(1008,0,extra,800), Rect2(3072-strip*2,0,-strip*2,1600))
	if port:
		_draw_port()
	else:
		_draw_snow(fit)
	for i in range(1, stops.size()):
		var a: Vector2 = stops[i-1]
		var b: Vector2 = stops[i]
		draw_dashed_line(a, b, Color("#5779ac") if port else Color("#91bcda"), 6, 7, true, true)
		if i <= scores.size():
			var end := a.lerp(b, reveal if i == scores.size() else 1.0)
			draw_line(a, end, Color.WHITE, 15, true)
			draw_line(a, end, Color("#ffb442"), 9, true)
	for i in stops.size():
		var p: Vector2 = stops[i]
		var locked := i > scores.size()
		var tint := Color("#b6d6e8") if locked else (Color("#34bca9") if i < scores.size() else Color("#ffab38"))
		if i == selected:
			draw_circle(p, 29 + 2 * sin(clock * 4), Color("#ffbc48"), false, 3, true)
		draw_circle(p + Vector2(0, 4), 23, tint.darkened(0.22), true, -1, true)
		draw_circle(p, 23, Color.WHITE, true, -1, true)
		draw_circle(p, 20, tint, true, -1, true)
		_label(str(i+1), p, 42, 22, INK if locked else Color.WHITE)
		if i < scores.size():
			_label("★".repeat(scores[i]), p + Vector2(0, 35), 70, 16, Color("#fff471") if port else Color("#ef8e23"))
	var bird: Vector2 = stops[int(cursor)].lerp(stops[mini(int(cursor)+1,9)], fmod(cursor,1))
	if port:
		bird.y += sin(clock * 3) * 2
		draw_texture_rect(village.fronts[0], Rect2(bird - Vector2(32,73), Vector2(40,40)), false)
		draw_texture_rect(boat, Rect2(bird - Vector2(35,67), Vector2(70,53)), false)
	else:
		draw_texture_rect(village.fronts[0], Rect2(bird - Vector2(25, 66 + sin(clock * 5) * 2), Vector2(50,50)), false)
	for i in (0 if port else 125):
		var flake := Vector2(fmod(97*i + sin(clock+i)*7 + 8,1536)-528, fmod(i*83 + clock*15,800))
		draw_circle(flake, 1.3 + i%2, Color("#ffffffaa"), true, -1, true)
	if can_switch:
		_box(SWITCH, INK, 19)
		_label("◂  눈꽃 마을" if port else "노을 포구  ▸", SWITCH.get_center(), 180, 18, Color.WHITE)
	_box(HOME, Color.WHITE, 23)
	_label("내 마을", HOME.get_center(), 82, 18)
	if port:
		_box(Rect2(142, 14, 196, 53), Color("#204966dc"), 24)
	_label(Port.NAME if port else World.NAME, Vector2(240, 44), 230, 32, Color.WHITE)
	_box(Rect2(375,22,89,46), INK, 23)
	_label("%d / 10" % scores.size(), Vector2(419,45), 80, 19, Color.WHITE)
	_box(Rect2(14,674,452,112), Walk.PAPER, 26)
	var stage: Array = (Port.STAGES if port else World.STAGES)[selected]
	_label(stage[0], Vector2(168,707), 298, 26)
	_label(stage[1], Vector2(168,741), 298, 17)
	var done: int = runs.get(selected, []).size()
	var count: int = stage[2].size()
	var status := "%d / %d판" % [done + 1, count] if done else "총 %d판" % count
	var reward := "첫 완료 물고기 +10" if selected >= scores.size() else "최고 기록   " + "★".repeat(scores[selected])
	_label(status + "   ·   " + reward, Vector2(168,767), 298, 16, Color("#167fa3"))
	_box(START, Walk.GOLD, 22)
	var action := "출발" if selected == scores.size() else "다시 도전"
	_label("이어하기" if done else action, START.get_center(), 120, 22, INK)


func _draw_port() -> void:
	var art: Island = village.scenery
	for pos in [Vector2(-198,462), Vector2(-164,449), Vector2(-125,468),
			Vector2(46,173), Vector2(218,391), Vector2(633,288), Vector2(708,281)]:
		_sprite(art.winter, 3, pos, 42, 54)
	for pos in [Vector2(43,625), Vector2(177,405), Vector2(85,179), Vector2(671,291)]:
		_sprite(art.buildings, 3, pos, 69, 69)
	for pos in [Vector2(438,496), Vector2(337,260)]:
		_sprite(art.buildings, 4, pos, 60, 60)
	_sprite(art.buildings, 5, Vector2(439,168), 79, 79)
	_sprite(art.buildings, 5, Vector2(-84,473), 90, 90)


func _draw_snow(fit: Transform2D) -> void:
	var art: Island = village.scenery
	for pos in [Vector2(-209,227), Vector2(-181,204), Vector2(-122,220), Vector2(-93,236),
			Vector2(-391,606), Vector2(-355,614), Vector2(575,505), Vector2(601,480),
			Vector2(675,485), Vector2(715,502), Vector2(848,283), Vector2(885,294)]:
		_sprite(art.winter, 3, pos, 53, 68)
	_sprite(art.winter, 7, Vector2(-155,247), 44, 48)
	_sprite(art.winter, 0, Vector2(643,516), 94, 93)
	for pos in [Vector2(53,532), Vector2(68,559), Vector2(178,490), Vector2(203,480),
			Vector2(406,588), Vector2(425,575), Vector2(319,462), Vector2(68,325),
			Vector2(82,341), Vector2(157,263), Vector2(72,224), Vector2(253,187),
			Vector2(397,221), Vector2(417,210)]:
		_sprite(art.winter, 3, pos, 42, 54)
	_sprite(art.winter, 0, Vector2(116, 553), 88, 85)
	_sprite(art.winter, 1, Vector2(380, 357), 70, 87)
	draw_set_transform_matrix(fit * Transform2D(clock * 0.65, Vector2(380, 309)))
	draw_texture_rect(art.rotor, Rect2(-45,-45,90,90), false)
	draw_set_transform_matrix(fit)
	_sprite(art.winter, 2, Vector2(366, 169), 48, 86)
	_sprite(art.winter, 7, Vector2(186, 301), 45, 50)
