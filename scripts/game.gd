extends Control

const Generator = preload("res://scripts/generator.gd")
const ClassicMaps = preload("res://scripts/classic_maps.gd")
const Solver = preload("res://scripts/solver.gd")
const FeverTrial := preload("res://scenes/fever_trial.tscn")
const PenguinRush := preload("res://scenes/penguin_rush.tscn")
const OpeningDemo := preload("res://scenes/opening_demo.tscn")
const MovementDemo = preload("res://scenes/movement_demo.tscn")
const OriginalRounds = preload("res://scripts/original_rounds.gd")
const GOAL_MARKS := ["◆", "▲", "●", "■", "✚"]
const START_WHISTLE := preload("res://assets/audio/start-whistle.wav")
const SLIDE := preload("res://assets/audio/slide.wav")
const CLEAR := preload("res://assets/audio/clear.wav")
const MENU_CLICK := preload("res://sounds/menu-click.wav")
const MENU_ENTER := preload("res://sounds/menu-enter.wav")
const MENU_BACK := preload("res://sounds/menu-back.wav")
# Matches the piece order in BoardView.PENGUINS.
const PENGUIN_SELECT_SOUNDS := [
	preload("res://assets/audio/penguin-red-select.wav"),
	preload("res://assets/audio/penguin-green-select.wav"),
	preload("res://assets/audio/penguin-blue-select.wav"),
	preload("res://assets/audio/penguin-yellow-select.wav"),
	preload("res://assets/audio/penguin-black-select.wav"),
]
const SLIDE_SPEEDS := [0.3, 0.6, 1.0]
const NORMAL_SLIDE_SPEED_PRESET := 1
const HUD_TOP_SPACE := 18.0
const PIECE_SWIPE_DISTANCE := 16.0

@export_group("Round flag")
@export var flag_size := Vector2(128, 76)
@export var flag_right_inset := 10.0
@export var flag_card_overlap := 2.0
@export_range(0.6, 1.5, 0.01) var flag_pennant_scale := 1.0

@onready var view = %Board
@onready var restart: Button = %Restart
@onready var hint: Button = %Hint
@onready var undo: Button = %Undo
@onready var clear_result: Control = %ClearResult
@onready var clear_panel: PanelContainer = %ClearPanel
@onready var retry: Button = %Retry
@onready var next_round: Button = %NextRound
var clear_tween: Tween
var move_history: Array[PackedInt32Array] = []
var initial_solution := PackedInt32Array()
var remaining_solution := PackedInt32Array()
var hint_cancel: Semaphore
var hint_solver := Solver.new()
var rng := RandomNumberGenerator.new()
var worker := Thread.new()
var pending_goal: Semaphore
var refill_wakeup := Semaphore.new()
var stop_refill := Semaphore.new()
var refill_cancel := Semaphore.new()
var next_hard_board := Thread.new()
var hard_store := preload("res://scripts/hard_reserve.gd").new()
var generation_cancel := Semaphore.new()
var original_tier := 0
var round_number := 1
var board_number := 0
var moves := 0
var minimum := 0
var used_targets := PackedInt32Array()
var played_minima := PackedInt32Array()
var goal_preview := {}
var start_positions := PackedInt32Array()
var settings_path := "user://options.cfg"
var settings := ConfigFile.new()
var dev_build := OS.has_feature("dev") or (
	OS.has_feature("editor") and not OS.get_cmdline_user_args().has("--release-preview"))
var progress_path := "user://adventure-demo.cfg"
var overlay: Control
var options_opener: Control
var map_modes: Control
enum TutorialMode { INTRO, REPLAY, DEMO }
var tutorial_mode := TutorialMode.DEMO
var tutorial_seen := false
var tutorial: Control
var movement_demo: Control
var original := false
var course_index := 0
var course_span := 6
const RULE_CHOICES := [Generator.Rules.BASIC, Generator.Rules.MIRRORS, Generator.Rules.HARD, Generator.Rules.MIXED]
var classic_rules := Generator.Rules.MIXED
const MOBILE_SIDE := 12
var classic_sizes := ButtonGroup.new()
var classic_session: Dictionary = {}
var testing_map := false
var test_gimmick := 0
var test_center := Vector2i.ZERO
var seal_history: Array[bool] = []
var piece_bar: HBoxContainer
var swipe_demo: Tween
var demo_button: Button
var swipe_time := 0.0
var arrow_button: Button:
	set(button):
		if arrow_button == button:
			return
		if arrow_button != null:
			arrow_button.add_theme_constant_override("icon_max_width", 54)
		arrow_button = button
		if arrow_button != null:
			arrow_button.add_theme_constant_override("icon_max_width", 44)
var swipe_start := Vector2.INF
var use_lake_backdrop := true


func _ready() -> void:
	rng.randomize()
	_connect_button_sounds(self)
	$MoveClickSound.stream = MENU_CLICK
	if OS.has_feature("mobile"):
		_create_piece_bar()
	view.piece_pressed.connect(_select)
	view.route_pressed.connect(_move)
	view.penguin_landed.connect(_play_landing_sound)
	hint.pressed.connect(_hint_pressed)
	restart.pressed.connect(_restart_round)
	undo.pressed.connect(_undo_move)
	retry.pressed.connect(_retry_cleared_round)
	next_round.pressed.connect(_advance_round)
	clear_panel.resized.connect(func() -> void: clear_panel.pivot_offset = clear_panel.size * 0.5)
	%ClassicMode.pressed.connect(_open_classic)
	%AdventureMode.pressed.connect(_start_adventure)
	var progress := ConfigFile.new()
	if progress.load(progress_path) == OK:
		var village := preload("res://scripts/snow_village.gd").NAME
		# Players with progress from earlier releases can replay without interrupting their next stage.
		tutorial_seen = (progress.get_value("home", "tutorial_seen", false)
				or progress.get_value("home", "visited", false)
				or not progress.get_value(village, "story_runs", {}).is_empty()
				or not progress.get_value(village, "stars", []).is_empty())
	%ReplayTutorial.visible = tutorial_seen
	%ReplayTutorial.pressed.connect(_open_tutorial.bind(TutorialMode.REPLAY))
	%DevModes.visible = dev_build
	%DeveloperMode.visible = dev_build
	if dev_build:
		_setup_dev_modes()
	%VillageButton.pressed.connect(_open_adventure.bind(false))
	%AdventureButton.pressed.connect(_open_adventure.bind(true))
	%Continue.pressed.connect(_continue_game)
	%Start.pressed.connect(_start_game)
	%ModeBack.pressed.connect(_menu_back)
	%Menu.pressed.connect(func() -> void: _show_overlay(%ReturnDialog, %Stay))
	%Stay.pressed.connect(_close_overlay)
	%Leave.pressed.connect(_return_to_menu)
	%MainOptions.pressed.connect(_open_options.bind(%MainOptions))
	%PlayOptions.pressed.connect(_open_options.bind(%PlayOptions))
	%CloseOptions.pressed.connect(_close_overlay)
	%Guide.toggled.connect(_set_guide)
	%SlideSpeed.item_selected.connect(_set_slide_speed)
	%SfxVolume.value_changed.connect(_set_volume.bind("SFX", %SfxValue))
	%MusicVolume.value_changed.connect(_set_volume.bind("Music", %MusicValue))
	settings.load(settings_path)
	%Opening.can_skip = settings.get_value("opening", "seen", false)
	%ResetOpening.disabled = not %Opening.can_skip
	var tuning: Variant = settings.get_value("motion", "tuning", view.DEFAULT_MOTION_TUNING)
	if tuning is Vector4:
		view.motion_tuning = tuning
	var spray_scale: float = settings.get_value("motion", "ice_spray_scale", view.DEFAULT_ICE_SPRAY_SCALE)
	view.ice_spray_scale = clampf(spray_scale, 0.5, 2.0)
	var speed_preset := clampi(settings.get_value("motion", "speed_preset", NORMAL_SLIDE_SPEED_PRESET),
		0, SLIDE_SPEEDS.size() - 1)
	%SlideSpeed.select(speed_preset)
	view.slide_speed = SLIDE_SPEEDS[speed_preset]
	%Guide.set_pressed_no_signal(settings.get_value("play", "guide", true))
	_apply_guide(%Guide.button_pressed)
	for entry in [[%SfxVolume, "SFX", %SfxValue, 65], [%MusicVolume, "Music", %MusicValue, 35]]:
		var slider: HSlider = entry[0]
		slider.set_value_no_signal(settings.get_value("sound", entry[1], entry[3]))
		_apply_volume(slider.value, entry[1], entry[2])
	if DisplayServer.get_name() != "headless":
		%MainMenu.visibility_changed.connect(_sync_menu_music)
		_sync_menu_music()
	resized.connect(_layout_game)
	%MainMenu/Center.minimum_size_changed.connect(_layout_game)
	_layout_game()
	%Opening.title_revealed.connect(_on_title_revealed)
	%Opening.dismissed.connect(_open_main_menu)
	if not OS.has_feature("mobile"):
		_prepare_hard_reserve()


func _on_title_revealed() -> void:
	_play_sound(CLEAR)
	if not %Opening.can_skip:
		_set_opening_seen(true)


func _set_opening_seen(seen: bool) -> void:
	settings.set_value("opening", "seen", seen)
	if settings.save(settings_path) != OK:
		push_error("오프닝 감상 기록을 저장할 수 없어요.")
		return
	%Opening.can_skip = seen
	%ResetOpening.disabled = not seen


func _setup_dev_modes() -> void:
	for span: int in OriginalRounds.COMPARISON_SIZES:
		var button: Button = %ClassicRules/Basic.duplicate(0)
		button.button_group = classic_sizes
		button.text = "%d × %d" % [span, span]
		button.button_pressed = span == 12
		button.pressed.connect(_play_button_sound.bind(button))
		%ClassicSizes.add_child(button)
	%OriginalMode.pressed.connect(_show_original_menu)
	OriginalRounds.Rank.load_index()
	for tier in OriginalRounds.Rank.pools.size():
		var course := OriginalRounds.FIRST_TIER_COURSE + tier
		%Course.add_item("%s · %d판" % [OriginalRounds.Rank.NAMES[tier + 1],
				OriginalRounds.course_length(course, 0)], course)
	%Course.add_item("추천 코스 · 8판", 0)
	%Course.add_item("기본 코스 · 입문부터 12판", 1)
	for shape in OriginalRounds.Atlas.SHAPES.size():
		%Course.add_item(OriginalRounds.Atlas.SHAPES[shape].name + " · 모양별 코스", shape + 2)
	var wall_course := OriginalRounds.Atlas.SHAPES.size() + 2
	%Course.add_item("내부 벽 비교 · 벽 있음 · 10판", wall_course)
	%Course.add_item("내부 벽 비교 · 벽 없음 · 10판", wall_course + 1)
	for span: int in OriginalRounds.SPANS:
		%CourseSize.add_item("긴 변 %d칸" % span, span)
	%Course.item_selected.connect(_select_course)
	%PlayCourse.pressed.connect(_start_original)
	%BrowseMaps.pressed.connect(_open_map_modes.bind(false))
	%ChainPuzzle.pressed.connect(_open_map_modes.bind(true, true))
	%ChainRush.pressed.connect(_open_rush.bind(PenguinRush, %ChainRush))
	%FeverStart.pressed.connect(_open_map_modes.bind(true))
	%FeverMode.pressed.connect(_show_fever_menu)
	for level in 3:
		%TestLevel.add_item("%d단계" % (level + 1))
	for name in ["기본 빙판", "90° 반사판", "숨구멍 한 쌍", "숨구멍 두 쌍 + 물개"]:
		%TestGimmick.add_item(name)
	%TestCenter.add_item("무작위")
	for size_option: Vector2i in Generator.CENTERS:
		%TestCenter.add_item("%d × %d" % [size_option.x, size_option.y])
	%TestGimmick.item_selected.connect(_test_help)
	for span: int in OriginalRounds.COMPARISON_SIZES:
		%SizeComparison.get_node("Size%d" % span).pressed.connect(_start_original.bind(span))
	%MapTest.pressed.connect(_show_map_test)
	%TestPlay.pressed.connect(_start_map_test)
	%CancelMap.pressed.connect(_cancel_map_test)
	%DeveloperMode.pressed.connect(_show_developer_menu)
	%ResetAdventure.pressed.connect(_show_reset_prompt)
	%ConfirmReset.pressed.connect(_load_adventure.bind(true, true))
	%TutorialButton.pressed.connect(_open_tutorial)
	%MovementDemoButton.pressed.connect(_open_movement_demo)
	%OpeningDemoButton.pressed.connect(_open_opening_demo)
	%ResetOpening.pressed.connect(_set_opening_seen.bind(false))
	%RushButton.pressed.connect(_open_rush.bind(PenguinRush, %RushButton))
	%TrialButton.pressed.connect(_open_rush.bind(FeverTrial, %TrialButton))


func _sync_menu_music() -> void:
	if %MainMenu.is_visible_in_tree():
		$Music.play()
	else:
		$Music.stop()


func _open_main_menu() -> void:
	var menu: Control = %MainMenu/Center
	menu.modulate.a = 0.0
	menu.show()
	create_tween().tween_property(menu, "modulate:a", 1.0, 0.22)
	%AdventureMode.grab_focus()


func _create_piece_bar() -> void:
	piece_bar = HBoxContainer.new()
	view.piece_bar = piece_bar
	piece_bar.add_theme_constant_override("separation", 8)
	%Layout.add_child(piece_bar)
	for piece in view.PENGUINS.size():
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", 54)
		button.toggle_mode = true
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.add_theme_stylebox_override("pressed", hint.get_theme_stylebox("normal"))
		button.add_theme_stylebox_override("hover_pressed", hint.get_theme_stylebox("normal"))
		button.pressed.connect(_select.bind(piece))
		button.gui_input.connect(_piece_swipe.bind(piece))
		button.draw.connect(_draw_swipe_cue.bind(button))
		piece_bar.add_child(button)
	piece_bar.visibility_changed.connect(_bar_visibility_changed)
	view.selection_updated.connect(_sync_piece_bar)
	_sync_piece_bar()


func _bar_visibility_changed() -> void:
	if piece_bar.is_visible_in_tree():
		_show_swipe_demo.call_deferred()
	else:
		_stop_swipe_demo()
		arrow_button = null
		swipe_start = Vector2.INF


func _show_swipe_demo() -> void:
	if not piece_bar.is_visible_in_tree() or view.locked or overlay != null or view.board == null:
		return
	if settings.get_value("play", "swipe_demo_seen", false):
		return
	var buttons := piece_bar.get_children().filter(func(b): return b.visible)
	if buttons.is_empty():
		return
	settings.set_value("play", "swipe_demo_seen", true)
	settings.save(settings_path)
	demo_button = buttons[buttons.size() >> 1]
	swipe_demo = create_tween()
	for i in 2:
		swipe_demo.tween_method(_animate_swipe, 0.0, 1.65, 1.65)
	swipe_demo.tween_callback(_stop_swipe_demo)


func _animate_swipe(time: float) -> void:
	var button := demo_button
	swipe_time = time
	var down := time >= 0.35 and time < 1.18
	button.set_pressed_no_signal(down or view.selected == button.get_index())
	arrow_button = button if down else null
	button.queue_redraw()


func _stop_swipe_demo() -> void:
	if swipe_demo == null:
		return
	swipe_demo.kill()
	swipe_demo = null
	swipe_time = 0.0
	arrow_button = null
	demo_button.set_pressed_no_signal(view.selected == demo_button.get_index())
	demo_button.queue_redraw()
	demo_button = null


func _draw_swipe_cue(button: Button) -> void:
	var center := button.size * 0.5 - Vector2(0, 2)
	if button == arrow_button:
		_draw_swipe_arrows(button, center)
	if button != demo_button:
		return
	var lift := smoothstep(0.44, 1.15, swipe_time)
	var alpha := smoothstep(0.08, 0.32, swipe_time) * (1.0 - smoothstep(1.25, 1.57, swipe_time))
	var rect := Rect2(center + Vector2(-3, 8 - minf(60, button.size.y * 0.8) * lift), Vector2(35, 40))
	button.draw_texture_rect(preload("res://assets/ui/tutorial-hand.svg"), rect, false, Color(1, 1, 1, alpha))


func _draw_swipe_arrows(button: Button, center: Vector2) -> void:
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var depth := center.x if dir.x else center.y
		var tip := center + dir * (depth - 5.0)
		var wing := dir.orthogonal() * 4.3
		var base := tip - dir * 3.4
		button.draw_polyline(PackedVector2Array([base + wing, tip, base - wing]), Color("#1b5260"), 2.5, true)


func _piece_swipe(event: InputEvent, piece: int) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		if not view.locked and overlay == null:
			swipe_start = event.position
			arrow_button = piece_bar.get_child(piece)
		return
	arrow_button = null
	var delta: Vector2 = event.position - swipe_start
	swipe_start = Vector2.INF
	if event.canceled or not delta.is_finite() or view.selected != piece:
		return
	if maxf(absf(delta.x), absf(delta.y)) < PIECE_SWIPE_DISTANCE:
		return
	if absf(delta.x) > absf(delta.y):
		_move(1 if delta.x > 0 else 3)
	else:
		_move(2 if delta.y > 0 else 0)


func _sync_piece_bar() -> void:
	for piece in piece_bar.get_child_count():
		var button: Button = piece_bar.get_child(piece)
		button.visible = piece < view.positions.size() and view.positions[piece] >= 0
		button.disabled = view.locked
		button.set_pressed_no_signal(view.selected == piece)
		button.icon = view.SELECTED_PENGUINS[piece] if button.button_pressed else view.PENGUINS[piece]


func _layout_game() -> void:
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var display_safe := Rect2(DisplayServer.get_display_safe_area())
		if display_safe.has_area():
			safe = safe.intersection(get_viewport().get_stretch_transform().affine_inverse() * display_safe)
	var area := safe.grow(-16)
	var menu: CenterContainer = %MainMenu/Center
	var wide := size.x > size.y * 1.2
	menu.anchor_right = 0.5 if wide else 1.0
	menu.offset_bottom = area.end.y - size.y
	var menu_space := maxf(0, area.size.y - menu.get_combined_minimum_size().y)
	var above := 0.0 if wide else minf(area.size.y * 0.48, menu_space)
	menu.offset_top = area.position.y + above
	%Opening.menu_art_area = Rect2(area.position, Vector2(area.size.x, above))
	if is_instance_valid(tutorial):
		tutorial.fit_area(area)
	if is_instance_valid(movement_demo):
		movement_demo.fit_area(area)
	var header: Control = %Header
	var stats: Control = %Stats
	var actions: Control = %Actions
	var gap := 12.0
	var header_height := header.get_combined_minimum_size().y
	var stats_height := stats.get_combined_minimum_size().y
	var actions_height := actions.get_combined_minimum_size().y
	var controls_height := header_height + stats_height + actions_height + gap * 2 + HUD_TOP_SPACE
	var width := minf(area.size.x, 640.0)
	var side := maxf(0.0, minf(width, area.size.y - controls_height - gap))
	var bar_height := 0.0
	var extra_gap := 0.0
	if piece_bar != null:
		piece_bar.visible = safe.size.y > safe.size.x
		view.mobile_portrait = piece_bar.visible
		if piece_bar.visible:
			var available := area.size.y - controls_height - gap * 2
			bar_height = clampf(available - safe.size.x, 56.0, 76.0)
			side = minf(safe.size.x, available - bar_height)
			extra_gap = (available - side - bar_height) * 0.32
			controls_height += bar_height + gap + extra_gap * 2
	var x := area.get_center().x - width * 0.5
	var y := area.get_center().y - (controls_height + gap + side) * 0.5 + HUD_TOP_SPACE
	_place(header, Rect2(x, y, width, header_height))
	var card_top := y + header_height + gap
	_place(stats, Rect2(x, card_top, width, stats_height))
	var flag_position := Vector2(x + width - flag_size.x - flag_right_inset,
			card_top - flag_size.y + flag_card_overlap)
	_place(%Flag, Rect2(flag_position, flag_size))
	_layout_pennant()
	var board_top := card_top + stats_height + gap + extra_gap
	_place(view, Rect2(area.get_center().x - side * 0.5, board_top, side, side))
	$Layout/MobileLake.visible = use_lake_backdrop and view.mobile_portrait and view.size.x >= size.x - 1
	if $Layout/MobileLake.visible:
		_layout_mobile_lake()
	var actions_top := board_top + side + gap + extra_gap
	if bar_height > 0:
		_place(piece_bar, Rect2(x, actions_top, width, bar_height))
		actions_top += bar_height + gap
	_place(actions, Rect2(x, actions_top, width, actions_height))


func _layout_mobile_lake() -> void:
	var lake: TextureRect = $Layout/MobileLake
	var top: float = view.position.y + 4.0
	var bottom: float = view.position.y + view.size.y - 4.0
	# The horizon runs through the middle of the original illustration.
	lake.size = Vector2(size.x, (top - 18.0) * 2.0)
	# Keep snow at both lower corners. On taller phones, fill the gap with lake reflections.
	var art := lake.texture.get_size()
	var water: TextureRect = $Layout/MobileLake/Water
	_place(water, Rect2(0, bottom, size.x, size.y - bottom))
	var reflections := AtlasTexture.new()
	reflections.atlas = lake.texture
	reflections.region = Rect2(0, art.y * 0.60, art.x, art.y * 0.36)
	water.texture = reflections
	var shore: Polygon2D = $Layout/MobileLake/Shore
	var height := minf(water.size.y, size.x / art.aspect() * 0.28)
	shore.position.y = size.y - height
	shore.polygon = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, height), Vector2(0, height)])
	var start := art.y - height * art.x / size.x
	shore.uv = PackedVector2Array([Vector2(0, start), Vector2(art.x, start), art, Vector2(0, art.y)])


func _layout_pennant() -> void:
	var pennant: TextureRect = %Pennant
	var texture_size := pennant.texture.get_size()
	var fit := minf(flag_size.x / texture_size.x, flag_size.y / texture_size.y)
	var image_origin := (flag_size - texture_size * fit) * 0.5
	var knot := Vector2(44, 92)
	pennant.pivot_offset = image_origin + knot * fit
	pennant.scale = Vector2.ONE * flag_pennant_scale
	# Keep the number centered on the fabric while retaining its chosen font size.
	%RoundLayer.position = (Vector2(256, 152) - knot) * fit * (flag_pennant_scale - 1.0)


func _place(control: Control, bounds: Rect2) -> void:
	control.position = bounds.position.round()
	control.size = bounds.size.round()


func _open_classic() -> void:
	_show_classic_menu(true)
	%ClassicSizes.visible = dev_build and not OS.has_feature("mobile")


func _show_classic_menu(open: bool) -> void:
	%ClassicSizes.hide()
	%Title.text = "클래식 모드" if open else "빙판 탈출"
	%ChainPuzzle.hide()
	%ChainRush.hide()
	%FeverStart.hide()
	%BrowseMaps.hide()
	%FeverInfo.hide()
	%Course.hide()
	%CourseSize.hide()
	%PlayCourse.hide()
	%AdventureMode.visible = not open
	%ReplayTutorial.visible = tutorial_seen and not open
	%DevModes.visible = dev_build and not open
	%ClassicRules.visible = open
	%ClassicMode.visible = not open
	%MainOptions.visible = not open
	%DeveloperMode.visible = dev_build and not open
	%SizeComparison.hide()
	%MapTest.hide()
	%TestOptions.hide()
	%Lessons.hide()
	%OpeningLinks.hide()
	%DemoLinks.hide()
	%ResetPrompt.hide()
	%RushLinks.hide()
	%Continue.visible = open and board_number > 0
	%Start.visible = open
	%ModeBack.visible = open
	%Continue.disabled = board_number == 0
	if not open:
		%AdventureMode.grab_focus()
	elif %Continue.disabled:
		%ClassicRules/Mixed.button_group.get_pressed_button().grab_focus()
	else:
		%Continue.grab_focus()


func _show_fever_menu() -> void:
	_show_classic_menu(true)
	%Title.text = "피버 모드"
	%ClassicRules.hide()
	%Continue.hide()
	%Start.hide()
	%FeverInfo.show()
	%FeverStart.show()
	%ChainPuzzle.show()
	%ChainRush.show()
	%ChainPuzzle.grab_focus()


func _start_adventure() -> void:
	if not tutorial_seen:
		_open_tutorial(TutorialMode.INTRO)
		return
	var config := ConfigFile.new()
	if config.load(progress_path) != OK or not config.get_value("home", "visited", false):
		_open_adventure(false, true)
		return
	_show_adventure_menu()


func _show_adventure_menu() -> void:
	_show_classic_menu(true)
	%Title.text = "모험 모드"
	%ClassicRules.hide()
	%Continue.hide()
	%Start.hide()
	%ResetAdventure.hide()
	%DemoLinks.show()
	%AdventureButton.grab_focus()


func _show_developer_menu() -> void:
	if not dev_build:
		return
	%ResetAdventure.show()
	_show_classic_menu(true)
	%Title.text = "개발자 모드"
	%ClassicRules.hide()
	%Continue.hide()
	%Start.hide()
	%SizeComparison.show()
	%MapTest.show()
	%Lessons.show()
	%OpeningLinks.show()
	%DemoLinks.show()
	%RushLinks.show()
	%VillageButton.grab_focus()


func _show_reset_prompt() -> void:
	_show_classic_menu(true)
	%ClassicRules.hide()
	%Continue.hide()
	%Start.hide()
	%Title.text = "모험 초기화"
	%ResetInfo.show()
	%ResetError.hide()
	%ConfirmReset.show()
	%ResetPrompt.show()
	%ModeBack.grab_focus()


func _open_adventure(to_map: bool, first := false) -> void:
	_load_adventure(to_map, false, first)


func _load_adventure(to_map: bool, reset: bool, first := false) -> void:
	# Load on demand because the adventure scene inherits this scene.
	var demo = load("res://scenes/adventure_demo.tscn").instantiate()
	demo.progress_path = progress_path
	demo.settings_path = settings_path
	demo.dev_build = dev_build
	if reset and demo.reset_progress() != OK:
		demo.free()
		%ResetInfo.hide()
		%ResetError.show()
		%ConfirmReset.hide()
		%ModeBack.grab_focus()
		return
	demo.get_node("%Opening").in_menu = true
	if board_number > 0:
		_save_classic()
		demo.classic_session = classic_session
		demo.ready.connect(demo._restore_classic)
	demo.ready.connect(demo._open_adventure.bind(to_map, first))
	get_tree().change_scene_to_node(demo)


func _menu_back() -> void:
	if %TestOptions.visible or %ResetPrompt.visible:
		_show_developer_menu()
	else:
		_show_classic_menu(false)


func _show_map_test() -> void:
	_show_classic_menu(true)
	%Title.text = "맵 테스트"
	%ClassicRules.hide()
	%Continue.hide()
	%Start.hide()
	%TestOptions.show()
	_test_help(%TestGimmick.selected)
	%TestLevel.grab_focus()


func _test_help(index: int) -> void:
	%TestHelp.text = [
		"같은 빙판에서 출구만 바뀌어요.\n한 판은 5라운드예요.",
		"다른 색 반사판을 만나면\n진행 방향이 90° 꺾여요.",
		"같은 표식의 구멍으로 나와\n가던 방향으로 계속 미끄러져요.",
		"물개를 건드리면 한 번 통과할 수 있어요.\n라운드마다 물개가 자리를 옮겨요.",
	][index]


func _start_map_test() -> void:
	if worker.is_started():
		return
	_save_classic()
	testing_map = true
	test_gimmick = %TestGimmick.selected
	test_center = Vector2i.ZERO if %TestCenter.selected == 0 else Generator.CENTERS[%TestCenter.selected - 1]
	classic_rules = (%TestLevel.selected + 1) as Generator.Rules
	_start_game()


func _cancel_map_test() -> void:
	if %MapLoading.visible and not %CancelMap.disabled:
		%CancelMap.disabled = true
		generation_cancel.post()


func _attach_chain(host: Control) -> void:
	var trial = FeverTrial.instantiate()
	trial.hide()
	host.add_child(trial)
	trial.set_process(false)
	trial.set_process_unhandled_input(false)
	host.trial = trial


func _open_rush(scene: PackedScene, trigger: Button) -> void:
	%MainMenu.hide()
	var rush = scene.instantiate()
	if trigger == %ChainRush:
		rush.record_path = "user://chain-rush.cfg"
	add_child(rush)
	if trigger == %ChainRush:
		_attach_chain(rush)
		rush.trial.closed.connect(rush.closed.emit)
	_connect_button_sounds(rush)
	rush.closed.connect(func() -> void:
		rush.hide()
		rush.queue_free()
		%MainMenu.show()
		trigger.grab_focus())


func _open_opening_demo() -> void:
	%MainMenu.hide()
	var demo := OpeningDemo.instantiate()
	add_child(demo)
	demo.closed.connect(func() -> void:
		demo.hide()
		demo.queue_free()
		%MainMenu.show()
		%OpeningDemoButton.grab_focus())


func _open_tutorial(mode := TutorialMode.DEMO) -> void:
	if is_instance_valid(tutorial) or (mode == TutorialMode.DEMO and not dev_build):
		return
	if mode == TutorialMode.REPLAY and not tutorial_seen:
		return
	%MainMenu.hide()
	tutorial_mode = mode
	tutorial = load("res://scenes/tutorial.tscn").instantiate()
	tutorial.finish_label = ["모험 시작", "메인 메뉴로", "개발자 모드로"][mode]
	add_child(tutorial)
	_connect_button_sounds(tutorial)
	tutorial.closed.connect(_close_tutorial)
	tutorial.slide.connect(_play_slide_sound)
	tutorial.ice.penguin_landed.connect(_play_landing_sound)
	tutorial.success.connect(_play_sound.bind(CLEAR))
	_layout_game()


func _close_tutorial() -> void:
	tutorial.hide()
	tutorial.queue_free()
	tutorial = null
	if tutorial_mode == TutorialMode.INTRO:
		tutorial_seen = true
		var progress := ConfigFile.new()
		var error := progress.load(progress_path)
		if error == OK or error == ERR_FILE_NOT_FOUND:
			progress.set_value("home", "tutorial_seen", true)
			error = progress.save(progress_path)
		if error != OK:
			push_error("튜토리얼 기록을 저장할 수 없어요.")
		_open_adventure(false, true)
		return
	%MainMenu.show()
	if tutorial_mode == TutorialMode.REPLAY:
		%ReplayTutorial.grab_focus()
	else:
		%TutorialButton.grab_focus()


func _open_movement_demo() -> void:
	if is_instance_valid(movement_demo):
		return
	%MainMenu.hide()
	movement_demo = MovementDemo.instantiate()
	add_child(movement_demo)
	_connect_button_sounds(movement_demo)
	movement_demo.set_tuning(view.motion_tuning)
	movement_demo.set_ice_spray_scale(view.ice_spray_scale)
	movement_demo.set_preview_speed(view.slide_speed)
	movement_demo.closed.connect(_close_movement_demo)
	_layout_game()


func _close_movement_demo() -> void:
	var tuning: Vector4 = movement_demo.ice.motion_tuning
	var spray_scale: float = movement_demo.ice.ice_spray_scale
	if view.motion_tuning != tuning or not is_equal_approx(view.ice_spray_scale, spray_scale):
		view.motion_tuning = tuning
		view.ice_spray_scale = spray_scale
		settings.set_value("motion", "tuning", tuning)
		settings.set_value("motion", "ice_spray_scale", spray_scale)
		settings.save(settings_path)
	movement_demo.hide()
	movement_demo.queue_free()
	movement_demo = null
	%MainMenu.show()
	_show_developer_menu()


func _open_map_modes(fever: bool, with_chain := false) -> void:
	if is_instance_valid(map_modes):
		return
	map_modes = preload("res://scenes/map_modes.tscn").instantiate()
	add_child(map_modes)
	if with_chain:
		_attach_chain(map_modes)
		map_modes.trial.closed.connect(map_modes._leave)
	_connect_button_sounds(map_modes)
	map_modes.ice.show_guide = view.show_guide
	map_modes.ice.motion_tuning = view.motion_tuning
	map_modes.ice.ice_spray_scale = view.ice_spray_scale
	map_modes.ice.slide_speed = SLIDE_SPEEDS[NORMAL_SLIDE_SPEED_PRESET] if fever else view.slide_speed
	%MainMenu.hide()
	map_modes.closed.connect(func() -> void:
		map_modes.hide()
		map_modes.queue_free()
		map_modes = null
		%MainMenu.show()
		if fever:
			_show_fever_menu()
		else:
			_show_original_menu()
	)
	if fever:
		map_modes.start_fever()
	else:
		map_modes.show_browser()


func _show_original_menu() -> void:
	_show_classic_menu(true)
	%Title.text = "오리지널 모드"
	%Start.hide()
	%ClassicRules.hide()
	%Continue.hide()
	%BrowseMaps.show()
	%Course.show()
	%PlayCourse.show()
	_select_course(%Course.selected)
	%Course.grab_focus()


func _select_course(index: int) -> void:
	var course: int = %Course.get_item_id(index)
	%CourseSize.visible = course >= 2 and course < 2 + OriginalRounds.Atlas.SHAPES.size()

	if %CourseSize.visible:
		var first := -1
		for i in %CourseSize.item_count:
			var span: int = %CourseSize.get_item_id(i)
			var count := OriginalRounds.course_length(course, span)
			%CourseSize.set_item_disabled(i, count == 0)
			%CourseSize.set_item_text(i, "긴 변 %d칸 · %d판" % [span, count])
			if count > 0 and first < 0:
				first = i
		if %CourseSize.is_item_disabled(%CourseSize.selected):
			%CourseSize.select(first)


func _save_classic() -> void:
	if board_number > 0:
		classic_session = {
			"rules": classic_rules, "board": view.board, "positions": view.positions.duplicate(), "selected": view.selected,
			"goal": view.goal_cell, "piece": view.goal_piece, "round": round_number,
			"number": board_number, "targets": used_targets.duplicate(), "moves": moves,
			"minima": played_minima.duplicate(), "preview": goal_preview,
			"minimum": minimum, "start": start_positions, "initial": initial_solution,
			"remaining": remaining_solution, "history": move_history.duplicate(),
		}


func _start_original(compare_span := 0) -> void:
	if worker.is_started():
		return
	_save_classic()
	course_index = OriginalRounds.SIZE_COMPARISON if compare_span else %Course.get_selected_id()
	course_span = compare_span if compare_span else %CourseSize.get_selected_id()
	original = true
	view.show_goal_candidates = true
	board_number = 0
	view.selected = -1
	_show_game()
	_open_round(OriginalRounds.course_round(course_index, course_span, 0))


func _restore_classic() -> void:
	testing_map = false
	seal_history.clear()
	original = false
	view.show_goal_candidates = false
	view.stop_goal_beacon()
	board_number = 0
	next_round.text = "다음 ▸"
	if classic_session.is_empty():
		return
	var saved := classic_session
	classic_session = {}
	classic_rules = saved.rules
	view.board = saved.board
	view.positions = saved.positions
	view.goal_cell = saved.goal
	view.goal_piece = saved.piece
	view.selected = saved.selected
	board_number = saved.number
	round_number = saved.round
	used_targets = saved.targets
	played_minima = saved.minima
	goal_preview = saved.preview
	moves = saved.moves
	minimum = saved.minimum
	start_positions = saved.start
	initial_solution = saved.initial
	remaining_solution = saved.remaining
	move_history = saved.history
	undo.disabled = move_history.is_empty()
	hint.text = "힌트"
	_refresh_round_hud()
	view.start_goal_beacon()


func _show_game() -> void:
	%MainMenu.hide()
	%Layout.show()
	%Menu.grab_focus()


func _continue_game() -> void:
	if board_number > 0:
		_show_game()


func _start_game() -> void:
	if worker.is_started():
		return
	view.show_goal_candidates = false
	if not testing_map:
		classic_rules = RULE_CHOICES[%ClassicRules/Mixed.button_group.get_pressed_button().get_index()] as Generator.Rules
	view.stop_goal_beacon()
	view.board = null
	view.positions.clear()
	view.goal_cell = -1
	board_number = 0
	%Round.text = "1 / 5"
	%Moves.text = "0"
	%GoalMark.text = ""
	%Portrait.texture = null
	_prepare(true)
	_show_game()


func _show_overlay(panel: Control, focus: Control) -> void:
	if overlay != null or (%Layout.visible and (view.locked or clear_result.visible)):
		return
	overlay = panel
	panel.show()
	focus.grab_focus()


func _open_options(opener: Control) -> void:
	_show_overlay(%Options, %Guide)
	if overlay == %Options:
		options_opener = opener


func _close_overlay() -> void:
	var focus: Control = options_opener if overlay == %Options else %Menu
	if overlay != null:
		overlay.hide()
	overlay = null
	if focus != null:
		focus.grab_focus()


func _return_to_menu() -> void:
	_close_overlay()
	var comparing := original and course_index == OriginalRounds.SIZE_COMPARISON
	var was_test := testing_map
	if original or testing_map:
		_restore_classic()
	%Layout.hide()
	%MainMenu.show()
	if comparing:
		_show_developer_menu()
	elif was_test:
		_show_map_test()
	else:
		_show_classic_menu(false)


func _input(event: InputEvent) -> void:
	if swipe_demo != null and event.is_pressed():
		_stop_swipe_demo()
	if %Opening.is_visible_in_tree() and %Opening.consume_input(event):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(map_modes):
		return
	if event.is_action_pressed("ui_cancel"):
		if %MapLoading.visible:
			_cancel_map_test()
		elif is_instance_valid(tutorial):
			_close_tutorial()
		elif is_instance_valid(movement_demo):
			_close_movement_demo()
		elif overlay != null:
			_close_overlay()
		elif %MainMenu.visible and %ModeBack.visible:
			_menu_back()
		else:
			return
		_play_menu_back()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		var modal: Control = overlay if overlay != null else (clear_result if clear_result.visible else null)
		if modal == null:
			return
		var controls: Array[Node] = modal.find_children("*", "BaseButton", true, false)
		if modal == %Options:
			controls = [%Guide, %SlideSpeed, %SfxVolume, %MusicVolume, %CloseOptions]
		var current := controls.find(get_viewport().gui_get_focus_owner())
		var direction := -1 if event.is_action_pressed("ui_focus_prev") else 1
		(controls[posmod(current + direction, controls.size())] as Control).grab_focus()
		get_viewport().set_input_as_handled()


func _apply_guide(visible_paths: bool) -> void:
	view.show_guide = visible_paths
	%GuideStatus.text = "보이기" if visible_paths else "안 보이기"


func _set_guide(visible_paths: bool) -> void:
	_apply_guide(visible_paths)
	settings.set_value("play", "guide", visible_paths)
	settings.save(settings_path)


func _set_slide_speed(index: int) -> void:
	view.slide_speed = SLIDE_SPEEDS[index]
	settings.set_value("motion", "speed_preset", index)
	settings.save(settings_path)


func _apply_volume(value: float, bus: String, label: Label) -> void:
	var index := AudioServer.get_bus_index(bus)
	var gain := value / 100.0
	if bus == "Music":
		gain = pow(gain, 1.5)
	AudioServer.set_bus_mute(index, value == 0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(gain, 0.0001)))
	label.text = "%d%%" % value


func _set_volume(value: float, bus: String, label: Label) -> void:
	_apply_volume(value, bus, label)
	settings.set_value("sound", bus, value)
	settings.save(settings_path)
	if bus == "SFX":
		_play_slide_sound()


func _play_sound(sound: AudioStream) -> void:
	if DisplayServer.get_name() == "headless":
		return
	$Sound.stream = sound
	$Sound.play()


func _connect_button_sounds(screen: Node) -> void:
	for button: BaseButton in screen.find_children("*", "BaseButton", true, false):
		button.pressed.connect(_play_button_sound.bind(button))


func _play_button_sound(button: BaseButton) -> void:
	var returns_from_course := button == next_round and original \
		and round_number == OriginalRounds.course_length(course_index, course_span)
	if button.is_in_group(&"menu_back") or returns_from_course:
		_play_menu_back()
	elif button.is_in_group(&"menu_enter"):
		_play_menu_sound(MENU_ENTER)
	else:
		_play_menu_sound(MENU_CLICK)


func _play_menu_back() -> void:
	_play_menu_sound(MENU_BACK)


func _play_menu_sound(sound: AudioStream) -> void:
	if DisplayServer.get_name() != "headless":
		$MenuClickSound.stream = sound
		$MenuClickSound.play()


func _play_landing_sound() -> void:
	if DisplayServer.get_name() != "headless":
		$LandingSound.play()


func _play_slide_sound() -> void:
	_play_sound(SLIDE)


func _play_piece_selection_sound(piece: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	$PenguinSelectSound.stream = PENGUIN_SELECT_SOUNDS[piece]
	$PenguinSelectSound.play()


func _prepare(new_board: bool, prefetch := false) -> void:
	view.locked = true
	view.selected = -1
	restart.disabled = true
	undo.disabled = true
	hint.disabled = true
	if new_board and testing_map:
		%MapLoading.show()
		%CancelMap.disabled = false
		%Goal.text = "%d단계" % classic_rules
	if prefetch:
		pending_goal = Semaphore.new()
	var side := 16
	if OS.has_feature("mobile") and not testing_map:
		side = MOBILE_SIDE
	elif dev_build and not testing_map:
		var index := classic_sizes.get_pressed_button().get_index()
		side = view.board.extent.x if view.board != null else OriginalRounds.COMPARISON_SIZES[index]
	worker.start(_build.bind(new_board, view.board, view.positions.duplicate(), rng.randi(),
			PackedInt32Array() if new_board else used_targets.duplicate(), classic_rules, pending_goal,
			played_minima.duplicate(), goal_preview, test_gimmick if testing_map else -1, test_center, side), Thread.PRIORITY_LOW)
	set_process(not prefetch)


func _build(new_board: bool, board, positions: PackedInt32Array, seed_value: int,
		excluded: PackedInt32Array, rules: Generator.Rules, cancel: Semaphore = null,
		played := PackedInt32Array(), preview: Dictionary = {}, gimmick := -1, center := Vector2i.ZERO,
		side := 16) -> Dictionary:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = seed_value
	var generator := Generator.new()
	generator.center_size = Vector2i.ZERO
	var puzzle: Dictionary
	if rules == Generator.Rules.MIXED:
		if new_board:
			rules = local_rng.randi_range(Generator.Rules.BASIC, Generator.Rules.HARD) as Generator.Rules
		elif board.hard:
			rules = Generator.Rules.HARD
		else:
			rules = Generator.Rules.BASIC if board.mirrors.is_empty() else Generator.Rules.MIRRORS
	if side == MOBILE_SIDE and rules == Generator.Rules.HARD and not new_board and gimmick < 0:
		generator.next_hard_minimum = Generator.MOBILE_HARD_MINIMUM
	elif gimmick >= 0 or rules == Generator.Rules.MIRRORS or side < 16:
		var maps := ClassicMaps.new()
		maps.side = side
		var effect := Generator.Gimmick.MIRROR if rules == Generator.Rules.MIRRORS else Generator.Gimmick.NONE
		return maps.generate(local_rng, rules,
				gimmick if gimmick >= 0 else effect, center if gimmick >= 0 else Vector2i.ZERO,
				null if new_board else board, positions, excluded, played, cancel if cancel != null else generation_cancel)
	if new_board and rules == Generator.Rules.HARD:
		var result := hard_store.prepare(local_rng, generation_cancel)
		while not result.is_empty() and not hard_store.claim(result.board):
			result = hard_store.prepare(local_rng, generation_cancel)
		result.new = new_board
		return result
	if new_board:
		return generator.make_opening(local_rng, rules, excluded, Generator.EASY_MAX)
	var bands := Generator.remaining_bands(rules, played, generator.next_hard_minimum)
	puzzle = generator.select_goal(board, positions, local_rng, excluded, bands, cancel, preview)
	return {"board": board, "positions": positions, "puzzle": puzzle, "new": new_board}


func _prepare_hard_reserve() -> void:
	if not next_hard_board.is_started():
		next_hard_board.start(_refill_boards.bind(rng.randi()), Thread.PRIORITY_LOW)
	refill_wakeup.post()


func _refill_boards(seed_value: int) -> void:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = seed_value
	while true:
		refill_wakeup.wait()
		if stop_refill.try_wait():
			return
		hard_store.refill(local_rng, refill_cancel)


func _process(_delta: float) -> void:
	if worker.is_started() and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		set_process(false)
		if %MapLoading.visible:
			%MapLoading.hide()
			if %CancelMap.disabled:
				generation_cancel = Semaphore.new()
				view.locked = false
				restart.disabled = false
				hint.disabled = false
				_return_to_menu()
				return
		if hint_cancel != null:
			var cancelled := hint.disabled
			hint_cancel = null
			view.locked = false
			restart.disabled = false
			undo.disabled = move_history.is_empty()
			hint.disabled = false
			hint.text = "힌트"
			if cancelled:
				return
			if result.status == "solved":
				remaining_solution = result.solution
				_play_hint()
			elif result.status != "cancelled":
				hint.text = "경로 없음"
		else:
			_open_round(result)


func _open_round(result: Dictionary, adventure_part := false) -> void:
	original_tier = result.get("tier", 0)
	var puzzle: Dictionary = result.puzzle
	if puzzle.is_empty():
		# Keep the board and the just-played round available for another approach.
		view.locked = false
		restart.disabled = false
		hint.disabled = false
		_undo_move()
		view.start_goal_beacon()
		%NoNextGoal.popup_centered()
		return
	var changed_board: bool = view.board != result.board and not (testing_map and not result.new)
	if not changed_board and view.board != null and view.board != result.board:
		# Commit the prefetched seal only when the player advances, never on retry.
		view.board.seal = result.board.seal
		view.board.seal_open = false
		view.board.required_rounds = result.board.required_rounds
		result.board = view.board
	if changed_board or result.new:
		used_targets.clear()
		played_minima.clear()
	if result.new:
		board_number += 1
		round_number = 1
	else:
		round_number += 1
	view.board = result.board
	if not testing_map and not original and view.board.extent.x == 16 and (view.board.hard or classic_rules == Generator.Rules.MIXED):
		_prepare_hard_reserve()
	view.positions = result.positions
	used_targets.append(puzzle.goal_cell)
	played_minima.append(puzzle.minimum)
	goal_preview = puzzle.get("preview", {})
	view.goal_cell = puzzle.goal_cell
	view.goal_piece = puzzle.goal_piece
	minimum = puzzle.minimum
	initial_solution = puzzle.solution.duplicate()
	remaining_solution = initial_solution.duplicate()
	hint.text = "힌트"
	seal_history.clear()
	move_history.clear()
	undo.disabled = true
	start_positions = view.positions.duplicate()
	moves = 0
	_refresh_round_hud()
	view.queue_redraw()
	if changed_board or result.new or adventure_part:
		view.locked = true
		restart.disabled = true
		hint.disabled = true
		if changed_board or result.new:
			await view.drop_board()
		if adventure_part or (not original and not testing_map):
			await view.drop_penguins()
			await _show_start_cue()
	else:
		var ticket: Control = %Stats
		var transition := create_tween().set_parallel()
		transition.tween_property(ticket, "modulate:a", 1.0, 0.24).from(0.45)
	view.start_goal_beacon()
	view.locked = false
	if piece_bar != null:
		_show_swipe_demo()
	restart.disabled = false
	hint.disabled = false


func _show_start_cue() -> void:
	var cue: Label = %StartCue
	cue.pivot_offset = cue.size / 2
	cue.text = "Ready"
	cue.modulate.a = 1.0
	cue.add_theme_color_override("font_color", Color("#fff9e8"))
	cue.show()
	var ready_tween := create_tween()
	ready_tween.tween_property(cue, "scale", Vector2.ONE, 0.18).from(Vector2.ONE * 0.65) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ready_tween.tween_interval(0.54)
	ready_tween.tween_property(cue, "scale", Vector2.ONE * 0.85, 0.08)
	await ready_tween.finished
	cue.text = "Start!"
	_play_sound(START_WHISTLE)
	cue.add_theme_color_override("font_color", Color("#ffcf50"))
	var start_tween := create_tween()
	start_tween.tween_property(cue, "scale", Vector2.ONE * 1.12, 0.13) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	start_tween.tween_interval(0.45)
	start_tween.tween_property(cue, "modulate:a", 0.0, 0.17)
	await start_tween.finished
	cue.hide()


func _refresh_round_hud() -> void:
	%Round.text = "%d / %d" % [round_number, OriginalRounds.course_length(course_index, course_span) if original else 5]
	%Goal.text = "%d단계 목표" % original_tier if original and original_tier > 0 else "이번 출구"
	if original and course_index == OriginalRounds.SIZE_COMPARISON:
		%Goal.text = "%d × %d" % [view.board.extent.x, view.board.extent.y]
	elif not original:
		var tier := int(classic_rules) if testing_map else (1 if view.board.mirrors.is_empty() else 2)
		%Goal.text = "%d단계" % (3 if view.board.hard else tier)
		if view.board.extent.x < 16:
			%Goal.text += " · %d×%d" % [view.board.extent.x, view.board.extent.y]
	%Moves.text = str(moves)
	var target: int = view.goal_piece
	%GoalMark.text = GOAL_MARKS[target] if target >= 0 else "✳"
	%GoalMark.modulate = view.COLORS[target] if target >= 0 else Color("#655284")
	%Portrait.texture = view.PENGUINS[target] if target >= 0 else null


func _hint_pressed() -> void:
	if overlay != null:
		return
	if hint_cancel != null:
		hint_cancel.post()
		hint.disabled = true
		return
	if view.locked:
		return
	if not remaining_solution.is_empty():
		_play_hint()
		return
	view.locked = true
	restart.disabled = true
	undo.disabled = true
	hint.text = "취소"
	hint_cancel = Semaphore.new()
	worker.start(hint_solver.solve.bind(view.board, view.positions.duplicate(), view.goal_cell,
			view.goal_piece, 2400, hint_cancel))
	set_process(true)


func _play_hint() -> void:
	if remaining_solution.is_empty():
		return
	var action := remaining_solution[0]
	_select(action >> 2, false)
	_move(action % 4, true)


func _select(piece: int, play_selection_sound: bool = true) -> void:
	if not view.locked and overlay == null:
		var changed: bool = view.selected != piece
		view.selected = piece
		if changed:
			view.bounce_piece(piece)
		if changed and play_selection_sound:
			_play_piece_selection_sound(piece)


func _move(direction: int, from_hint := false) -> void:
	if view.locked or overlay != null or view.selected < 0:
		return
	var piece: int = view.selected
	var route: PackedInt32Array = view.board.trace(view.positions, piece, direction)
	if route.is_empty():
		return
	view.locked = true
	restart.disabled = true
	undo.disabled = true
	hint.disabled = true
	var action := piece * 4 + direction
	if not remaining_solution.is_empty() and remaining_solution[0] == action:
		remaining_solution = remaining_solution.slice(1)
	else:
		remaining_solution.clear()
	hint.text = "힌트"
	if not from_hint and DisplayServer.get_name() != "headless":
		$MoveClickSound.play()
	_play_slide_sound()
	await view.animate_move(piece, route)
	move_history.append(view.positions.duplicate())
	if view.board.seal >= 0:
		seal_history.append(view.board.seal_open)
		var step: int = view.board.tunnel_move(view.positions, piece, direction, view.board.seal_open)
		view.board.seal_open = bool(step & view.board.OPEN)
	view.positions[piece] = route[-1]
	moves += 1
	%Moves.text = str(moves)
	view.bounce_piece(piece)
	view.queue_redraw()
	if view.board.wins(view.positions, view.goal_cell, view.goal_piece):
		view.selected = -1
		_play_sound(CLEAR)
		if not original and round_number < 5:
			# Only consume the result when the player chooses to advance.
			_prepare(false, true)
		await view.celebrate(0.54, moves == minimum)
		_show_clear_result()
	else:
		view.locked = false
		restart.disabled = false
		hint.disabled = false
		undo.disabled = false


func _show_clear_result() -> void:
	var stars := 1
	if moves <= minimum:
		stars = 3
	elif moves <= minimum + 5:
		stars = 2
	%ClearCounts.text = "내 이동 %d회   최소 %d회" % [moves, minimum]
	var title: Label = clear_panel.get_node("Inset/Content/Title")
	title.text = "최단 클리어!" if stars == 3 else "탈출 성공!"
	if stars == 3:
		title.add_theme_color_override("font_color", Color("#a95605"))
	else:
		title.remove_theme_color_override("font_color")
	clear_result.self_modulate.a = 0.0
	clear_panel.modulate.a = 0.0
	next_round.text = "메뉴로" if original and round_number == OriginalRounds.course_length(course_index, course_span) else "다음 ▸"
	clear_result.show()
	next_round.grab_focus()
	clear_tween = create_tween().set_parallel()
	clear_tween.tween_property(clear_result, "self_modulate:a", 1.0, 0.22)
	clear_tween.tween_property(clear_panel, "modulate:a", 1.0, 0.18)
	clear_tween.tween_property(clear_panel, "scale", Vector2.ONE, 0.28) \
			.from(Vector2.ONE * 0.92).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var star_slots: Array[Node] = %Stars.get_children()
	for i in star_slots.size():
		var star := star_slots[i] as Label
		var earned := i < stars
		star.text = "★" if earned else "☆"
		star.modulate.a = 0.0 if earned else 0.48
		star.scale = Vector2.ONE
		if earned:
			star.pivot_offset = star.size * 0.5
			var delay := 0.14 + i * 0.12
			clear_tween.tween_property(star, "modulate:a", 1.0, 0.12).set_delay(delay)
			clear_tween.tween_property(star, "scale", Vector2.ONE, 0.30).set_delay(delay) \
					.from(Vector2.ONE * 1.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _hide_clear_result() -> void:
	clear_tween.kill()
	clear_result.hide()


func _retry_cleared_round() -> void:
	if pending_goal != null:
		pending_goal.post()
		worker.wait_to_finish()
		pending_goal = null
	_hide_clear_result()
	view.locked = false
	restart.disabled = false
	hint.disabled = false
	_restart_round()
	view.start_goal_beacon()


func _advance_round() -> void:
	_hide_clear_result()
	if original:
		if round_number == OriginalRounds.course_length(course_index, course_span):
			view.locked = false
			restart.disabled = false
			hint.disabled = false
			_return_to_menu()
		else:
			_open_round(OriginalRounds.course_round(course_index, course_span, round_number))
	elif pending_goal != null:
		pending_goal = null
		set_process(true)
	else:
		_prepare(round_number == 5)


func _undo_move() -> void:
	if view.locked or overlay != null or move_history.is_empty():
		return
	view.positions = move_history.pop_back()
	if not seal_history.is_empty():
		view.board.seal_open = seal_history.pop_back()
	view.selected = -1
	moves = move_history.size()
	%Moves.text = str(moves)
	remaining_solution = initial_solution.duplicate() if moves == 0 else PackedInt32Array()
	hint.text = "힌트"
	undo.disabled = move_history.is_empty()
	view.queue_redraw()


func _restart_round() -> void:
	if view.locked or overlay != null:
		return
	seal_history.clear()
	move_history.clear()
	undo.disabled = true
	view.board.seal_open = false
	view.positions = start_positions.duplicate()
	remaining_solution = initial_solution.duplicate()
	hint.text = "힌트"
	view.selected = -1
	moves = 0
	%Moves.text = "0"
	view.queue_redraw()


func _exit_tree() -> void:
	stop_refill.post()
	refill_cancel.post()
	refill_wakeup.post()
	generation_cancel.post()
	if pending_goal != null:
		pending_goal.post()
	$Music.stop()
	$Sound.stop()
	$LandingSound.stop()
	if hint_cancel != null:
		hint_cancel.post()
	if worker.is_started():
		worker.wait_to_finish()
	if next_hard_board.is_started():
		next_hard_board.wait_to_finish()
