extends SceneTree

const Game := preload("res://scenes/game.tscn")
const SIZES := {
	"11": Vector2i(1668, 2420),
	"13": Vector2i(2064, 2752),
	"air-11": Vector2i(1640, 2360),
	"air-13": Vector2i(2048, 2732),
}

var failures := 0
var canvas := SubViewport.new()
var display := SubViewportContainer.new()
var game
var view


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not SIZES.has(args[0]):
		push_error("Pass -- followed by 11, 13, air-11, or air-13")
		quit(1)
		return
	var model := args[0]
	var requested: Vector2i = SIZES[model]
	# A real macOS window cannot exceed the monitor height. Render the tablet
	# at native resolution and shrink only its presentation on the host.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.add_child(display)
	display.stretch = false
	display.add_child(canvas)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	resize_tablet(requested)
	var reserve_dir := DirAccess.create_temp("ice-test")
	game = Game.instantiate()
	game.hard_store.directory = reserve_dir.get_current_dir()
	canvas.add_child(game)
	await preload("res://tests/opening.gd").enter_menu(game)
	game.get_node("%Start").pressed.emit()
	view = game.view
	var deadline := Time.get_ticks_msec() + 20000
	while game.board_number == 0 or view.locked:
		if Time.get_ticks_msec() > deadline:
			check(false, "timeout while generating board")
			quit(1)
			return
		await process_frame
	RenderingServer.force_draw()
	check_layout(requested)
	var start: PackedInt32Array = view.positions.duplicate()
	var portrait := requested
	requested = Vector2i(portrait.y, portrait.x)
	resize_tablet(requested)
	await process_frame
	RenderingServer.force_draw()
	check_layout(requested)
	check(view.positions == start and game.moves == 0, "rotation changed the round state")

	var action := unique_move()
	if action < 0:
		check(false, "no unique non-winning route for input check")
		quit(1)
		return
	var piece := action >> 2
	var dir := action % 4
	var route: PackedInt32Array = view.board.trace(view.positions, piece, dir)
	await tap_cell(view.positions[piece])
	check(view.selected == piece, "screen touch failed to select piece")
	if view.selected == piece:
		check(view._routes().get(dir) == route, "highlight preview differs from legal route")
	RenderingServer.force_draw()
	var img := canvas.get_texture().get_image()
	check(img.get_size() == requested, "render size %s differs from %s" % [img.get_size(), requested])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tmp"))
	check(img.save_png("res://tmp/ipad-%s-landscape.png" % model) == OK, "capture write failed")
	await tap_cell(route[-1])
	deadline = Time.get_ticks_msec() + 3000
	while view.locked and Time.get_ticks_msec() < deadline:
		await process_frame
	check(game.moves == 1 and view.positions[piece] == route[-1], "touch endpoint or move counter mismatch")
	resize_tablet(portrait)
	await process_frame
	await process_frame
	check_layout(portrait)
	check(game.moves == 1 and view.positions[piece] == route[-1], "return to portrait changed the move")
	var play_options: Button = game.get_node("%PlayOptions")
	play_options.pressed.emit()
	await process_frame
	check(game.get_node("%Options").visible, "game options did not open")
	await process_frame
	var guide: CheckButton = game.get_node("%Guide")
	var toggle_rect := guide.get_global_rect()
	game._apply_guide(false)
	await process_frame
	check(guide.get_global_rect().is_equal_approx(toggle_rect), "guide status moved the switch: %s → %s" % [toggle_rect, guide.get_global_rect()])
	game.get_node("%CloseOptions").pressed.emit()
	check(game.moves == 1 and view.positions[piece] == route[-1], "options changed the move")
	game.get_node("%Undo").pressed.emit()
	await tap_cell(view.positions[piece])
	await tap_cell(route[1])
	deadline = Time.get_ticks_msec() + 3000
	while view.locked and Time.get_ticks_msec() < deadline:
		await process_frame
	check(game.moves == 1 and view.positions[piece] == route[-1],
			"tapping past the arrow must follow the whole route with guide hidden")
	game._apply_guide(true)
	RenderingServer.force_draw()
	check(canvas.get_texture().get_image().save_png("res://tmp/ipad-%s.png" % model) == OK,
			"portrait capture write failed")
	print("iPad %s: portrait/landscape layout and touch, failures=%d" % [model, failures])
	game.queue_free()
	await create_timer(0.10).timeout
	quit(1 if failures else 0)


func resize_tablet(requested: Vector2i) -> void:
	root.size = Vector2i(Vector2(requested) * 0.25)
	display.scale = Vector2(root.size) / Vector2(requested)
	canvas.size = requested
	# Match the project's canvas_items / expand policy at this aspect ratio.
	var base := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))
	var zoom := minf(requested.x / base.x, requested.y / base.y)
	canvas.size_2d_override = Vector2i((Vector2(requested) / zoom).round())
	canvas.size_2d_override_stretch = true


func check_layout(requested: Vector2i) -> void:
	var scale_to_pixels := canvas.get_stretch_transform()
	var board_local: Rect2 = view._board_rect()
	var board_pixels: Rect2 = scale_to_pixels * view.get_global_transform_with_canvas() * board_local
	check(canvas.size == requested, "viewport size %s differs from %s" % [canvas.size, requested])
	check(absf(board_pixels.size.x - board_pixels.size.y) < 2.0, "board edges must be equal")
	check(Rect2(Vector2.ZERO, Vector2(requested)).encloses(board_pixels), "board out of bounds")
	var header: Rect2 = scale_to_pixels * game.get_node("%Header").get_global_rect()
	var stats: Rect2 = scale_to_pixels * game.get_node("%Stats").get_global_rect()
	var actions: Rect2 = scale_to_pixels * game.get_node("%Actions").get_global_rect()
	check(header.end.y < stats.position.y and stats.end.y < board_pixels.position.y
			and board_pixels.end.y < actions.position.y, "HUD must stay above and below the board")
	for region in [header, stats, actions]:
		check(absf(region.get_center().x - board_pixels.get_center().x) <= 3.0,
				"HUD and board must share a horizontal center")
	var flag_node: Control = game.get_node("%Flag")
	check(flag_node.get_index() < game.get_node("%Stats").get_index(),
			"the card must draw over the flag")
	var flag: Rect2 = scale_to_pixels * flag_node.get_global_rect()
	check(flag.end.x < stats.end.x and flag.position.y < stats.position.y
			and flag.end.y > stats.position.y, "round flag must sit inside the card's right edge")
	var round_label: Label = game.get_node("%Round")
	var round_font := round_label.get_theme_font("font")
	var round_size := round_label.get_theme_font_size("font_size")
	for round_index in range(1, 6):
		var number_width := round_font.get_string_size("%d / 5" % round_index,
				HORIZONTAL_ALIGNMENT_LEFT, -1, round_size).x
		check(number_width + 6.0 <= round_label.size.x, "round number needs room inside the flag")
	for item in game.find_children("*", "Control", true, false):
		var control := item as Control
		if control.is_visible_in_tree():
			var bounds: Rect2 = scale_to_pixels * control.get_global_rect()
			check(bounds.position.x >= -1 and bounds.position.y >= -1
					and bounds.end.x <= requested.x + 1 and bounds.end.y <= requested.y + 1,
					"clipped control %s" % control.name)


func tap_cell(cell: int) -> void:
	var rect: Rect2 = view._board_rect()
	var local: Vector2 = rect.position + view._cell_center(cell, rect.size.x / 16.0)
	var pixel: Vector2 = canvas.get_stretch_transform() * view.get_global_transform_with_canvas() * local
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.position = display.get_global_transform_with_canvas() * pixel
		touch.window_id = root.get_window_id()
		touch.pressed = pressed
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		await process_frame


func unique_move() -> int:
	var best := -1
	var longest := 1
	for piece in view.positions.size():
		var routes: Array[PackedInt32Array] = []
		for dir in 4:
			routes.append(view.board.trace(view.positions, piece, dir))
		for dir in 4:
			var path := routes[dir]
			if path.size() <= longest or path[-1] == view.goal_cell:
				continue
			var unique := true
			for other in 4:
				if other != dir and (routes[other].has(path[-1]) or routes[other].has(path[1])):
					unique = false
			if unique:
				longest = path.size()
				best = piece * 4 + dir
	return best
