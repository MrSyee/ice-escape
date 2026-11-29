extends SceneTree

const GameScene := preload("res://scenes/game.tscn")
const PANEL_SIZE := Vector2i(330, 418)

var game: Control
var round_label: Label
var panel := Window.new()
var fields: Array[SpinBox] = []
var defaults := PackedInt32Array()
var label_bounds: Rect2
var default_right_inset: float


func _initialize() -> void:
	_open.call_deferred()


func _open() -> void:
	root.title = "빙판 탈출 · 깃발 미리보기"
	game = GameScene.instantiate()
	root.add_child(game)
	round_label = game.get_node("%Round")
	label_bounds = Rect2(
			round_label.offset_left, round_label.offset_top,
			round_label.offset_right - round_label.offset_left,
			round_label.offset_bottom - round_label.offset_top)
	default_right_inset = game.flag_right_inset
	defaults = PackedInt32Array([game.flag_size.x, game.flag_size.y,
			0, game.flag_card_overlap, 0, 0,
			round_label.get_theme_font_size("font_size"), roundi(game.flag_pennant_scale * 100.0)])
	game.get_node("%Start").pressed.emit()
	game.get_node("Music").stop()

	panel.title = "빙판 탈출 · 깃발 조정"
	panel.visible = false
	panel.force_native = true
	panel.min_size = PANEL_SIZE
	panel.size = PANEL_SIZE
	panel.close_requested.connect(quit)
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.theme = game.theme
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", 10)
	table.add_theme_constant_override("v_separation", 5)
	content.add_child(table)
	_field(table, "깃발 전체 너비", 110, 260)
	_field(table, "깃발 전체 높이", 44, 130)
	_field(table, "깃발 좌우 이동", -90, 48)
	_field(table, "카드에 꽂히는 깊이", -24, 50)
	_field(table, "숫자 좌우 이동", -35, 35)
	_field(table, "숫자 상하 이동", -26, 26)
	_field(table, "숫자 글꼴 크기", 12, 40)
	_field(table, "깃발 천 크기 (%)", 60, 150)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(actions)
	var reset := Button.new()
	reset.text = "기본값"
	reset.pressed.connect(_reset)
	actions.add_child(reset)
	var copy := Button.new()
	copy.text = "값 복사"
	copy.pressed.connect(_copy_values)
	actions.add_child(copy)

	panel.popup(Rect2i(_panel_position(), PANEL_SIZE))


func _field(table: GridContainer, caption: String, low: int, high: int) -> void:
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_child(label)
	var field := SpinBox.new()
	field.accessibility_name = caption
	field.min_value = low
	field.max_value = high
	field.value = defaults[fields.size()]
	field.update_on_text_changed = true
	field.custom_minimum_size.x = 94
	table.add_child(field)
	fields.append(field)
	field.value_changed.connect(_apply.unbind(1))


func _apply() -> void:
	game.flag_size = Vector2(fields[0].value, fields[1].value)
	game.flag_right_inset = default_right_inset - fields[2].value
	game.flag_card_overlap = fields[3].value
	var x := fields[4].value
	var y := fields[5].value
	round_label.offset_left = label_bounds.position.x + x
	round_label.offset_right = label_bounds.end.x + x
	round_label.offset_top = label_bounds.position.y + y
	round_label.offset_bottom = label_bounds.end.y + y
	round_label.add_theme_font_size_override("font_size", int(fields[6].value))
	game.flag_pennant_scale = fields[7].value / 100.0
	game._layout_game()


func _reset() -> void:
	for index in fields.size():
		fields[index].set_value_no_signal(defaults[index])
	_apply()


func _copy_values() -> void:
	DisplayServer.clipboard_set((
			"flag_size = Vector2(%d, %d)\nflag_right_inset = %d\nflag_card_overlap = %d\nflag_pennant_scale = %.2f\n\n"
			+ "Round\noffset_left = %d\noffset_right = %d\noffset_top = %d\noffset_bottom = %d\n"
			+ "theme_override_font_sizes/font_size = %d"
	) % [game.flag_size.x, game.flag_size.y, game.flag_right_inset, game.flag_card_overlap, game.flag_pennant_scale,
			round_label.offset_left, round_label.offset_right, round_label.offset_top,
			round_label.offset_bottom, round_label.get_theme_font_size("font_size")])


func _panel_position() -> Vector2i:
	var screen := DisplayServer.screen_get_usable_rect(root.current_screen)
	var right := root.position.x + root.size.x + 16
	var left := root.position.x - PANEL_SIZE.x - 16
	var x := right if right + PANEL_SIZE.x <= screen.end.x else left
	var y := clampi(root.position.y + 30, screen.position.y, screen.end.y - PANEL_SIZE.y)
	return Vector2i(clampi(x, screen.position.x, screen.end.x - PANEL_SIZE.x), y)
