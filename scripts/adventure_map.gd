extends Control

signal enter_stage(index: int)
signal go_home

const World := preload("res://scripts/snow_village.gd")
const Walk := preload("res://scripts/village_walk.gd")
const Island := preload("res://scripts/village_scenery.gd")
const FONT := Walk.FONT
const INK := Color("#215379")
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
var clock := 0.0
var reveal := 1.0
var cursor := 0.0
var travel: Tween
@onready var village = $"../Home"


func open(records: Array, unlocked: bool) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	scores = records
	selected = mini(scores.size(), STOPS.size() - 1)
	cursor = selected
	reveal = 1.0
	show()
	if unlocked and scores.size() < STOPS.size():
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
	if START.has_point(p):
		enter_stage.emit(selected)
		return
	for i in mini(scores.size() + 1, STOPS.size()):
		if p.distance_to(STOPS[i]) <= 33:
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
	draw_texture_rect_region(sheet, Rect2(foot - Vector2(width / 2, height), Vector2(width, height)),
		Rect2(Vector2(index % 3, index / 3) * 418, Vector2(418, 418)))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#75d5f6"))
	var fit := _fit()
	draw_set_transform_matrix(fit)
	draw_texture_rect(island, Rect2(0, 0, 480, 800), false)
	var art: Island = village.scenery
	for pos in [Vector2(53,532), Vector2(68,559), Vector2(178,490), Vector2(203,480),
			Vector2(406,588), Vector2(425,575), Vector2(319,462), Vector2(68,325),
			Vector2(82,341), Vector2(157,263), Vector2(72,224), Vector2(253,187),
			Vector2(386,212), Vector2(406,204)]:
		_sprite(art.props, 0, pos, 42, 54)
	_sprite(art.buildings, 0, Vector2(116, 553), 88, 85)
	_sprite(art.buildings, 1, Vector2(380, 357), 70, 87)
	draw_set_transform_matrix(fit * Transform2D(clock * 0.65, Vector2(380, 309)))
	draw_texture_rect(art.rotor, Rect2(-45,-45,90,90), false)
	draw_set_transform_matrix(fit)
	_sprite(art.buildings, 2, Vector2(330, 174), 64, 94)
	_sprite(art.props, 6, Vector2(186, 301), 45, 50)
	for i in range(1, STOPS.size()):
		var a: Vector2 = STOPS[i-1]
		var b: Vector2 = STOPS[i]
		draw_dashed_line(a, b, Color("#91bcda"), 6, 7, true, true)
		if i <= scores.size():
			var end := a.lerp(b, reveal if i == scores.size() else 1.0)
			draw_line(a, end, Color.WHITE, 15, true)
			draw_line(a, end, Color("#ffb442"), 9, true)
	for i in STOPS.size():
		var p: Vector2 = STOPS[i]
		var locked := i > scores.size()
		var tint := Color("#b6d6e8") if locked else (Color("#34bca9") if i < scores.size() else Color("#ffab38"))
		if i == selected:
			draw_circle(p, 29 + 2 * sin(clock * 4), Color("#ffbc48"), false, 3, true)
		draw_circle(p + Vector2(0, 4), 23, tint.darkened(0.22), true, -1, true)
		draw_circle(p, 23, Color.WHITE, true, -1, true)
		draw_circle(p, 20, tint, true, -1, true)
		_label(str(i+1), p, 42, 22, INK if locked else Color.WHITE)
		if i < scores.size():
			_label("★".repeat(scores[i]), p + Vector2(0, 35), 70, 16, Color("#ef8e23"))
	var bird: Vector2 = STOPS[int(cursor)].lerp(STOPS[mini(int(cursor)+1,9)], fmod(cursor,1))
	draw_texture_rect(village.fronts[0], Rect2(bird - Vector2(25, 66 + sin(clock * 5) * 2), Vector2(50,50)), false)
	for i in 39:
		var flake := Vector2(fmod(97*i + sin(clock+i)*7 + 8,480), fmod(i*83 + clock*15,800))
		draw_circle(flake, 1.3 + i%2, Color("#ffffffaa"), true, -1, true)
	_box(HOME, Color.WHITE, 23)
	_label("내 마을", HOME.get_center(), 82, 18)
	_label(World.NAME, Vector2(240, 44), 230, 32, Color.WHITE)
	_box(Rect2(375,22,89,46), INK, 23)
	_label("%d / 10" % scores.size(), Vector2(419,45), 80, 19, Color.WHITE)
	_box(Rect2(14,674,452,112), Color("#fcfeff"), 26)
	var stage: Array = World.STAGES[selected]
	_label(stage[0], Vector2(168,707), 298, 26)
	_label(stage[1], Vector2(168,741), 298, 17)
	var reward := "첫 성공   물고기 +10" if selected >= scores.size() else "최고 기록   " + "★".repeat(scores[selected])
	_label(reward, Vector2(168,767), 298, 16, Color("#167fa3"))
	_box(START, Color("#ff675e"), 22)
	_label("출발" if selected == scores.size() else "다시 도전", START.get_center(), 120, 22, Color.WHITE)
