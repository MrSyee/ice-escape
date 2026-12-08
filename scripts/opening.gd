extends Control

signal title_revealed
signal dismissed

const ART_CENTER := Vector2(1032, 1660)
# Pixel at the base of the arch in the 1536 × 1024 lake painting.
const TUNNEL_MOUTH := Vector2(864, 485)
const ARRIVAL_ORDER := ["Red", "Green", "Blue", "Yellow", "Black"]
# Bézier handles relative to the tunnel and the landing point, in illustration pixels.
const ARC_HANDLES := {
	"Green": [Vector2(40, 520), Vector2(590, 35)],
	"Blue": [Vector2(-540, 530), Vector2(-440, -130)],
	"Yellow": [Vector2(-440, 175), Vector2(-260, -90)],
	"Black": [Vector2(-190, 485), Vector2(-270, 640)],
}
const LAUNCH_INTERVAL := 0.54
const SLIDE_TIME := 1.10

@onready var lake: Sprite2D = $Lake
@onready var art: Node2D = $Illustration
@onready var heading: VBoxContainer = $Heading
var slide_time := 0.0
var settled := false
var burst := 0.0
var waiting := false
var in_menu := false
var menu_blend := 0.0
var wind_time := 0.0
var art_center := Vector2.ZERO


func _ready() -> void:
	if DisplayServer.is_touchscreen_available():
		$Heading/Prompt.text = "화면을 터치하세요"
	heading.modulate.a = 0.0
	resized.connect(_layout)
	_layout()

	var duration := SLIDE_TIME + (ARRIVAL_ORDER.size() - 1) * LAUNCH_INTERVAL
	var gather := create_tween()
	gather.tween_method(_slide, 0.0, duration, duration)
	gather.tween_callback(_reveal)


func _layout() -> void:
	var lake_size := lake.texture.get_size()
	var cover := maxf(size.x / lake_size.x, size.y / lake_size.y)
	lake.scale = Vector2.ONE * cover
	lake.position = (size - lake_size * cover) * 0.5
	var horizon := (lake.transform * TUNNEL_MOUTH).y
	var fit := minf(size.x / 2000.0, (size.y - horizon) / 2000.0)
	art.scale = Vector2.ONE * fit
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
	for index in ARRIVAL_ORDER.size():
		var color: String = ARRIVAL_ORDER[index]
		var bird: Sprite2D = art.get_node(color)
		var t := clampf((elapsed - index * LAUNCH_INTERVAL) / SLIDE_TIME, 0.0, 1.0)
		bird.visible = t > 0.0
		var center := bird.get_rect().get_center()
		var finish := center
		var arrival_scale := 1.0
		if color == "Black":
			finish += Vector2(-45, -225)
			arrival_scale = 0.68
		var travel := smoothstep(0.0, 1.0, t)
		var glide := start.lerp(finish, travel)
		var tangent := finish - start
		if ARC_HANDLES.has(color):
			var handles: Array = ARC_HANDLES[color]
			var first: Vector2 = start + handles[0]
			var last: Vector2 = finish + handles[1]
			glide = start.bezier_interpolate(first, last, finish, travel)
			tangent = start.bezier_derivative(first, last, finish, travel)
		bird.scale = Vector2.ONE * arrival_scale * lerpf(0.045, 1.0, travel)
		bird.rotation = tangent.normalized().x * 0.18 * sin(PI * travel)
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
	if size.x > size.y * 1.2:
		drift.x += size.x * 0.22 * menu_blend
	art.position = art_center + drift - art.transform.basis_xform(ART_CENTER)


func consume_input(event: InputEvent) -> bool:
	if in_menu:
		return false
	var button := event is InputEventKey or event is InputEventMouseButton \
		or event is InputEventScreenTouch or event is InputEventJoypadButton
	if waiting and button and event.is_pressed() and not event.is_echo():
		waiting = false
		var fade := create_tween().set_parallel(true)
		fade.tween_property(self, "menu_blend", 1.0, 0.32)
		fade.tween_property($MenuTint, "modulate:a", 0.42, 0.32)
		fade.tween_property(heading, "modulate:a", 0.0, 0.20)
		fade.chain().tween_callback(func() -> void:
			in_menu = true
			heading.hide()
			dismissed.emit())
	return true
