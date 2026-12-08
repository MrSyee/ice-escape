extends ColorRect

signal closed

const Opening := preload("res://scenes/opening.tscn")
const REPLAY_DELAY := 1.8

@onready var loop_button: CheckButton = $Content/Actions/Loop
var screens: Array[SubViewport] = []
var replay_timer := Timer.new()


func _ready() -> void:
	_add_comparison($Content/Portrait, Vector2i(480, 800), "세로")
	_add_comparison($Content/Landscape, Vector2i(960, 540), "가로")
	replay_timer.one_shot = true
	add_child(replay_timer)
	replay_timer.timeout.connect(_replay)
	$Content/Actions/Restart.pressed.connect(_replay)
	$Content/Actions/Back.pressed.connect(_close)
	loop_button.toggled.connect(_toggle_loop)
	_replay()


func _add_comparison(row: HBoxContainer, resolution: Vector2i, orientation: String) -> void:
	_add_preview(row, resolution, "처음 버전 · " + orientation)
	_add_preview(row, resolution, "최신 버전 · " + orientation)


func _add_preview(row: HBoxContainer, resolution: Vector2i, caption: String) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color(0.89, 0.95, 1.0))
	column.add_child(label)

	var screen := SubViewport.new()
	screen.size = resolution
	screen.gui_disable_input = true
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	column.add_child(screen)
	screens.append(screen)

	var display := TextureRect.new()
	display.texture = screen.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	display.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(display)


func _replay() -> void:
	replay_timer.stop()
	for index in screens.size():
		var screen := screens[index]
		for previous in screen.get_children():
			screen.remove_child(previous)
			previous.queue_free()
		var opening := Opening.instantiate()
		opening.original_motion = index % 2 == 0
		opening.theme = theme
		if index == screens.size() - 1:
			opening.title_revealed.connect(_schedule_replay)
		screen.add_child(opening)


func _schedule_replay() -> void:
	if loop_button.button_pressed:
		replay_timer.start(REPLAY_DELAY)


func _toggle_loop(enabled: bool) -> void:
	if not enabled:
		replay_timer.stop()
	elif screens.back().get_child(0).settled:
		_schedule_replay()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if self == get_tree().current_scene:
		get_tree().quit()
	else:
		closed.emit()
