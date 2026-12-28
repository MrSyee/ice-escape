extends Control

signal title_revealed
signal dismissed

const ART_CENTER := Vector2(1032, 1660)
# Pixel at the base of the arch in the 1535 × 1024 lake painting.
const TUNNEL_MOUTH := Vector2(912, 504)
const ARRIVAL_ORDER := ["Red", "Blue", "Green", "Yellow", "Black"]
# Bézier handles relative to the tunnel and the landing point, in illustration pixels.
const ARC_HANDLES := {
	"Green": [Vector2(-340, 390), Vector2(140, -100)],
	"Blue": [Vector2(-540, 530), Vector2(-440, -130)],
	"Yellow": [Vector2(-440, 175), Vector2(-260, -90)],
	"Black": [Vector2(-160, 455), Vector2(-205, 485)],
}
const ORIGINAL_ORDER := ["Red", "Green", "Blue", "Yellow", "Black"]
const ORIGINAL_SLIDE_TIME := 1.10
const LAUNCH_INTERVAL := 0.54
const SLIDE_TIME := 1.35

@export var original_motion := false

@onready var lake: Sprite2D = $Lake
@onready var reflections: Sprite2D = $Lake/Reflections
@onready var art: Node2D = $Illustration
@onready var heading: VBoxContainer = $Heading
var can_skip := false
var gather: Tween
var entrance_duration: float
var slide_time := 0.0
var settled := false
var burst := 0.0
var waiting := false
var in_menu := false
var menu_blend := 0.0
var wind_time := 0.0
var art_center := Vector2.ZERO
var menu_art_area := Rect2()
var title_scale := 1.0


func _ready() -> void:
	if DisplayServer.is_touchscreen_available():
		$Heading/Prompt.text = "화면을 터치하세요"
	heading.modulate.a = 0.0
	resized.connect(_layout)
	_layout()

	var slide_duration := ORIGINAL_SLIDE_TIME if original_motion else SLIDE_TIME
	entrance_duration = slide_duration + (ARRIVAL_ORDER.size() - 1) * LAUNCH_INTERVAL
	if in_menu:
		_set_menu_pose()
		return
	gather = create_tween()
	gather.tween_method(_slide, 0.0, entrance_duration, entrance_duration)
	gather.tween_callback(_reveal)


func _set_menu_pose() -> void:
	_slide(entrance_duration)
	settled = true
	menu_blend = 1.0
	_position_art()
	$MenuTint.modulate.a = 0.12
	heading.hide()


func _dismiss() -> void:
	in_menu = true
	heading.hide()
	dismissed.emit()


func _layout() -> void:
	var lake_size := lake.texture.get_size()
	var cover := maxf(size.x / lake_size.x, size.y / lake_size.y)
	lake.scale = Vector2.ONE * cover
	lake.position = (size - lake_size * cover) * 0.5
	reflections.hide()
	var horizon := (lake.transform * TUNNEL_MOUTH).y
	var fit := minf(size.x / 2000.0, (size.y - horizon) / 2000.0)
	title_scale = fit
	art_center = Vector2(size.x * 0.5, size.y * 0.96 - 1000.0 * fit)
	_position_art()
	if not settled:
		_slide(slide_time)
	heading.size = Vector2(size.x, heading.get_combined_minimum_size().y)
	heading.pivot_offset = heading.size * 0.5
	var art_top := art_center.y - 1000.0 * fit
	heading.position.y = maxf(6.0, (art_top - heading.size.y) * 0.52)


func _slide(elapsed: float) -> void:
	slide_time = elapsed
	var start := art.transform.affine_inverse() * (lake.transform * TUNNEL_MOUTH)
	var order := ORIGINAL_ORDER if original_motion else ARRIVAL_ORDER
	var duration := ORIGINAL_SLIDE_TIME if original_motion else SLIDE_TIME
	for index in order.size():
		var color: String = order[index]
		var bird: Sprite2D = art.get_node(color)
		var t := clampf((elapsed - index * LAUNCH_INTERVAL) / duration, 0.0, 1.0)
		bird.visible = t > 0.0
		var center := bird.get_rect().get_center()
		var travel := smoothstep(0.0, 1.0, t)
		bird.scale = Vector2.ONE * lerpf(0.045, 1.0, travel)
		if original_motion:
			var bounds := bird.get_rect()
			var feet := bounds.position + bounds.size * Vector2(0.5, 0.96)
			var original_glide := start.lerp(feet, travel)
			var turn := sin(PI * travel)
			original_glide.x -= (feet.x - start.x) * 0.22 * turn
			bird.rotation = signf(feet.x - start.x) * 0.10 * turn
			bird.position = original_glide - bird.transform.basis_xform(feet)
			continue
		var glide := start.lerp(center, travel)
		if ARC_HANDLES.has(color):
			var handles: Array = ARC_HANDLES[color]
			var first: Vector2 = start + handles[0]
			var last: Vector2 = center + handles[1]
			glide = start.bezier_interpolate(first, last, center, travel)
		bird.modulate.a = smoothstep(0.0, 0.12, t)
		bird.rotation = start.direction_to(center).x * 0.045 * sin(PI * travel)
		bird.position = glide - bird.transform.basis_xform(center)


func _reveal() -> void:
	settled = true
	heading.scale = Vector2.ONE * 0.68
	var pop := create_tween().set_parallel(true)
	pop.tween_property(heading, "scale", Vector2.ONE, 0.46) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(heading, "modulate:a", 1.0, 0.17)
	waiting = true
	title_revealed.emit()
	pop.tween_method(_set_burst, 0.0, 1.0, 0.64)


func _set_burst(progress: float) -> void:
	burst = progress
	queue_redraw()


func _draw() -> void:
	if burst <= 0.0 or burst >= 1.0:
		return
	var center := Vector2(size.x * 0.5, heading.position.y + $Heading/Title.size.y * 0.5)
	for direction: Vector2 in [Vector2(-1, -0.5), Vector2(-1, 0.35), Vector2(1, -0.45), Vector2(1, 0.4)]:
		var point := center + direction * Vector2(126 + 22 * burst, 48 + 20 * burst)
		var radius := sin(PI * burst) * (9.0 if direction.y < 0 else 6.0)
		var star := PackedVector2Array()
		for i in 8:
			var ray := Vector2.UP.rotated(i * PI / 4)
			star.append(point + ray * radius * (1.0 if i % 2 == 0 else 0.33))
		draw_colored_polygon(star, Color("#edb652"))


func _process(delta: float) -> void:
	if not settled or not is_visible_in_tree():
		return
	wind_time += delta
	_position_art()


func _position_art() -> void:
	art.rotation = sin(wind_time * 1.12) * 0.011
	art.skew = sin(wind_time * 0.83) * 0.009
	var drift := Vector2(sin(wind_time * 1.12) * 4.0, sin(wind_time * 1.55) * 2.5)
	var center := art_center
	art.scale = Vector2.ONE * title_scale
	if size.x > size.y * 1.2:
		drift.x += size.x * 0.22 * menu_blend
	elif menu_art_area.has_area():
		var fit := minf(menu_art_area.size.x, maxf(1.0, menu_art_area.size.y - 32.0)) / 2000.0
		art.scale = Vector2.ONE * lerpf(title_scale, fit, menu_blend)
		center = art_center.lerp(menu_art_area.get_center(), menu_blend)
		if menu_blend > 0.0:
			_position_menu_lake()
	art.position = center + drift - art.transform.basis_xform(ART_CENTER)


func _position_menu_lake() -> void:
	var pixels := lake.texture.get_size()
	var cover := maxf(size.x / pixels.x, size.y / pixels.y)
	var fit := maxf(size.x * 1.48, size.y * 0.90) / pixels.x
	var horizon := menu_art_area.position.y + menu_art_area.size.y * 0.15
	lake.scale = Vector2.ONE * lerpf(cover, fit, menu_blend)
	lake.position = Vector2(size.x * 0.5, lerpf(size.y * 0.5, horizon, menu_blend)) - pixels * lake.scale * 0.5
	# Extend only the foreground ice below the shore, keeping the mountains in proportion.
	var bottom := (size.y - lake.position.y) / lake.scale.y
	reflections.visible = bottom > pixels.y
	reflections.scale.y = maxf(1.0, (bottom - reflections.position.y) / reflections.region_rect.size.y)


func consume_input(event: InputEvent) -> bool:
	if in_menu:
		return false
	var button := event is InputEventKey or event is InputEventMouseButton \
		or event is InputEventScreenTouch or event is InputEventJoypadButton
	if not button or not event.is_pressed() or event.is_echo():
		return true
	if can_skip and not settled and (event is InputEventScreenTouch \
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		gather.kill()
		_set_menu_pose()
		# Consume the emulated mouse press before exposing the menu buttons.
		_dismiss.call_deferred()
	elif waiting:
		waiting = false
		var fade := create_tween().set_parallel(true)
		fade.tween_property(self, "menu_blend", 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		fade.tween_property($MenuTint, "modulate:a", 0.12, 0.32)
		fade.tween_property(heading, "modulate:a", 0.0, 0.20)
		fade.chain().tween_callback(_dismiss)
	return true
