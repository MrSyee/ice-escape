extends Control

signal title_revealed
signal dismissed

const ART_CENTER := Vector2(1032, 1660)
const ENTRANCES := {
	"Red": Vector2(0, 480),
	"Green": Vector2(-440, 80),
	"Blue": Vector2(440, 80),
	"Yellow": Vector2(-240, -300),
	"Black": Vector2(260, -380),
}

@onready var art: Node2D = $Illustration
@onready var heading: VBoxContainer = $Heading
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

	var gather := create_tween().set_parallel(true)
	var delay := 0.0
	for color: String in ENTRANCES:
		var bird: Sprite2D = art.get_node(color)
		bird.position = ENTRANCES[color]
		bird.modulate.a = 0.0
		gather.tween_property(bird, "position", Vector2.ZERO, 0.46).set_delay(delay) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		gather.tween_property(bird, "modulate:a", 1.0, 0.27).set_delay(delay)
		delay += 0.32
	gather.chain().tween_callback(_reveal)


func _layout() -> void:
	var fit := minf(size.x / 2000.0, size.y * 0.73 / 2000.0)
	art.scale = Vector2.ONE * fit
	art_center = Vector2(size.x * 0.5, size.y * 0.94 - 1000.0 * fit)
	_position_art()
	heading.size = Vector2(size.x, heading.get_combined_minimum_size().y)
	heading.pivot_offset = heading.size * 0.5
	var art_top := art_center.y - 1000.0 * fit
	heading.position.y = maxf(6.0, (art_top - heading.size.y) * 0.52)


func _reveal() -> void:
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
	if not is_visible_in_tree():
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
