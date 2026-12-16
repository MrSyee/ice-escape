extends ColorRect

signal closed
const Catalog = preload("res://scripts/map_catalog.gd")
const FeverMaps = preload("res://scripts/fever_maps.gd")
const Generator = preload("res://scripts/generator.gd")
var picks_file := "user://fever-picks.cfg"
const GAME_MS := 120000
const BURST_MS := 6000
const CLEARS_PER_TIER := 2
const THRESHOLD := 7
enum Mode { LIST, PRACTICE, NORMAL, BURST, FINISHED, INTRO, OUTRO }

var mode := Mode.LIST
var key := -1
var moves := 0
var current: Dictionary
var busy := false
var cleared := false
var favorites: Dictionary[int, bool] = {}
var same_setup := PackedInt32Array()
var deadline := 0
var burst_end := 0
var trial
var burst_started := 0
var pause_started := 0
var pause_length := 0
var burst_clears := 0
var charge := 0
var activations := 0
var normal_score := 0
var bonus_score := 0
var previous_normal := -1
@onready var ice = %Ice


func load_favorites() -> void:
	favorites.clear()
	var cfg := ConfigFile.new()
	if cfg.load(picks_file) == OK:
		for saved in cfg.get_value("fever", "maps", PackedInt32Array()):
			if Catalog.minima.get(saved, -1) > 0:
				favorites[saved] = true


func _ready() -> void:
	if OS.has_feature("mobile"):
		resized.connect(_fit_safe_area)
		_fit_safe_area()
	load_favorites()
	%Browser.favorites = favorites
	%Browser.open_requested.connect(open_map)
	%Browser.back_requested.connect(func(): closed.emit())
	%Leave.pressed.connect(_leave)
	%ExitRace.confirmed.connect(func():
		get_parent()._play_menu_back()
		closed.emit()
	)
	%ExitRace.canceled.connect(func(): get_parent()._play_menu_back())
	%Beat.finished.connect(func():
		if mode == Mode.BURST:
			%Beat.play()
	)
	%Reset.pressed.connect(_restart)
	%Pick.pressed.connect(_toggle_pick)
	%Replay.pressed.connect(start_fever)
	%Compare.item_selected.connect(func(index: int): _practice(same_setup[index]))
	ice.piece_pressed.connect(_select)
	ice.route_pressed.connect(_move)
	ice.gui_input.connect(_on_ice_input)
	set_process(false)


func _fit_safe_area() -> void:
	var display := Rect2(DisplayServer.get_display_safe_area())
	if not display.has_area():
		return
	var safe := Rect2(Vector2.ZERO, size).intersection(get_viewport().get_stretch_transform().affine_inverse() * display)
	for panel: Control in [%Browser, %Play]:
		panel.offset_left = safe.position.x + 0.04 * (safe.size.x - size.x)
		panel.offset_top = safe.position.y + 0.04 * (safe.size.y - size.y)
		panel.offset_right = safe.end.x - size.x - 0.04 * (safe.size.x - size.x)
		panel.offset_bottom = safe.end.y - size.y - 0.04 * (safe.size.y - size.y)


func show_browser() -> void:
	mode = Mode.LIST
	%Play.hide()
	%Browser.show()
	%Browser.refresh()
	%Tier.grab_focus()


func open_map(map_id: int) -> void:
	same_setup.clear()
	%Compare.clear()
	for candidate: int in Catalog.minima:
		var same_lab_start := (candidate >> 11 == map_id >> 11
				and candidate % 2048 < Catalog.CORNER and map_id % 2048 < Catalog.CORNER)
		if candidate == map_id or same_lab_start:
			same_setup.append(candidate)
	same_setup.sort()
	for other in same_setup:
		var p := Catalog.parts(other)
		var condition := "별도 비교벽" if p.w >= Catalog.EXPLICIT_EDGE else "벽 %d면" % p.w
		if p.w >= Catalog.CORNER:
			condition = "ㄱ자 골 · 벽 %d면" % Catalog.wall_count(p.w)
		var minimum := Catalog.minima[other]
		%Compare.add_item("%s · %s" % [condition, "도달 불가" if minimum < 0 else "최단 %d수" % minimum])
	%Compare.select(same_setup.find(map_id))
	_practice(map_id)


func _practice(map_id: int) -> void:
	mode = Mode.PRACTICE
	_show_play()
	_load_board(map_id, Catalog.build(map_id))
	%Status.text = "도달 불가 · 다른 벽 배치와 비교해 보세요" if Catalog.minima[key] < 0 else "최단 %d수" % Catalog.minima[key]
	_update_pick()


func _toggle_pick() -> void:
	if mode != Mode.PRACTICE or Catalog.minima[key] < 1:
		return
	var had := favorites.has(key)
	if not had and not _can_pick():
		return
	if had:
		favorites.erase(key)
	else:
		favorites[key] = true
	var cfg := ConfigFile.new()
	cfg.set_value("fever", "maps", PackedInt32Array(favorites.keys()))
	if cfg.save(picks_file) != OK:
		if had:
			favorites[key] = true
		else:
			favorites.erase(key)
		%Status.text = "후보를 저장할 수 없어요."
	_update_pick()


func _can_pick() -> bool:
	var tier: int = Catalog.Rank.grades.get(key, 0)
	return tier >= 1 and tier <= 4


func _update_pick() -> void:
	%Pick.text = "후보에서 빼기" if favorites.has(key) else "피버 후보에 추가"
	%Pick.disabled = Catalog.minima[key] < 1 or (not favorites.has(key) and not _can_pick())
	if %Pick.disabled and Catalog.minima[key] > 0:
		%Pick.text = "연습 전용" if Catalog.Rank.grades.has(key) else "연구판 · 연습 전용"


func _show_play() -> void:
	%Browser.hide()
	%Play.show()
	%Play.alignment = BoxContainer.ALIGNMENT_BEGIN
	%End.hide()
	%Gauge.visible = mode != Mode.PRACTICE
	%Ice.show()
	%Controls.visible = mode != Mode.BURST
	%Compare.visible = mode == Mode.PRACTICE
	%Pick.visible = mode == Mode.PRACTICE
	%Clock.visible = mode != Mode.PRACTICE
	%Leave.text = "목록" if mode == Mode.PRACTICE else "나가기"


func _load_board(map_id: int, data: Dictionary) -> void:
	key = map_id
	current = data
	moves = 0
	cleared = false
	ice.stop_goal_beacon()
	ice.board = data.board
	ice.positions = data.positions.duplicate()
	ice.selected = 0 if mode == Mode.NORMAL else -1
	ice.show_goal_candidates = mode == Mode.PRACTICE
	ice.goal_cell = data.puzzle.goal_cell
	ice.goal_piece = data.puzzle.goal_piece
	ice.rainbow_edges.clear()
	ice.locked = false
	ice.start_goal_beacon()
	ice.queue_redraw()
	%MapName.text = Catalog.Rank.NAMES[5] if key == -1 else Catalog.title(key)
	if mode == Mode.PRACTICE:
		%Score.text = "이동 0회"


func _restart() -> void:
	if busy:
		return
	if mode == Mode.PRACTICE:
		_practice(key)
	elif mode == Mode.NORMAL:
		_load_board(key, current)


func _select(piece: int) -> void:
	if not busy and not cleared and mode in [Mode.PRACTICE, Mode.NORMAL]:
		ice.selected = piece
		ice.bounce_piece(piece)
		get_parent()._play_piece_selection_sound(piece)


func _move(dir: int) -> void:
	if busy or cleared or ice.selected < 0 or mode not in [Mode.PRACTICE, Mode.NORMAL]:
		return
	var piece: int = ice.selected
	var route: PackedInt32Array = ice.board.trace(ice.positions, piece, dir)
	if route.is_empty():
		return
	busy = true
	%Compare.disabled = true
	ice.locked = true
	get_parent()._play_slide_sound()
	await ice.animate_move(piece, route)
	busy = false
	%Compare.disabled = false
	if mode == Mode.NORMAL:
		update_clock(Time.get_ticks_msec())
	if mode not in [Mode.PRACTICE, Mode.NORMAL]:
		return
	ice.positions[piece] = route[-1]
	moves += 1
	cleared = ice.board.wins(ice.positions, ice.goal_cell, ice.goal_piece)
	ice.locked = cleared
	ice.queue_redraw()
	if mode == Mode.PRACTICE:
		%Score.text = "이동 %d회" % moves
	if not cleared:
		return
	_sound(preload("res://assets/audio/clear.wav"))
	if mode == Mode.PRACTICE:
		%Status.text = "클리어!  내 이동 %d회 · 최단 %d수" % [moves, Catalog.minima[key]]
		return
	normal_score += 1
	if activations < 3:
		charge += clampi(3 - (moves - int(current.puzzle.minimum)), 1, 3)
	if charge >= THRESHOLD:
		_start_burst()
	else:
		_next_normal()


func start_fever() -> void:
	if busy:
		return
	charge = 0
	activations = 0
	normal_score = 0
	bonus_score = 0
	previous_normal = -1
	deadline = Time.get_ticks_msec() + GAME_MS
	_next_normal()
	set_process(true)
	update_clock(Time.get_ticks_msec())


func _next_normal() -> void:
	mode = Mode.NORMAL
	color = Color("#d4eded")
	%Beat.stop()
	_show_play()
	var stage := mini(4, floori(float(normal_score) / CLEARS_PER_TIER))
	if stage == 4:
		var local_rng := RandomNumberGenerator.new()
		local_rng.seed = get_parent().rng.randi()
		var started := Time.get_ticks_msec()
		var opening := Generator.new().make_opening(local_rng, Generator.Rules.BASIC)
		deadline += Time.get_ticks_msec() - started
		_load_board(-1, opening)
		_update_hud(Time.get_ticks_msec())
		return
	var next := Catalog.id(Catalog.HANDMADE, 4, 0)
	if normal_score > 0:
		var pool := Catalog.Rank.pools[stage]
		if not favorites.is_empty() and normal_score % 2 == 1:
			var eligible := PackedInt32Array()
			for saved: int in favorites:
				if Catalog.Rank.grades.get(saved, 0) == stage + 1:
					eligible.append(saved)
			if not eligible.is_empty():
				pool = eligible
		var index := randi_range(0, pool.size() - 1)
		if pool[index] == previous_normal and pool.size() > 1:
			index = (index + 1) % pool.size()
		next = pool[index]
	previous_normal = next
	_load_board(next, FeverMaps.normal_round(next))
	_update_hud(Time.get_ticks_msec())


func _start_burst() -> void:
	burst_clears = 0
	%FeverSky.show()
	charge = 0
	activations += 1
	_pause_transition(Mode.INTRO, Time.get_ticks_msec())


func _enter_burst(now: int) -> void:
	mode = Mode.BURST
	if trial:
		burst_started = now
		%Play.hide()
		trial.start_burst(activations - 1, (deadline - now) / 1000.0, _points())
		return
	burst_end = now + BURST_MS
	if DisplayServer.get_name() != "headless":
		%Beat.play()
	%Beat.volume_db = -3.0
	_show_play()
	%MapName.text = ""
	_load_burst()


func _load_burst() -> void:
	var layout := FeverMaps.burst_board(FeverMaps.burst_direction(bonus_score))
	ice.board = layout.board
	ice.positions = layout.positions
	ice.rainbow_edges = layout.edges
	ice.selected = -1
	for piece in bonus_score % FeverMaps.LANES:
		ice.positions[piece] = -1
	_aim_burst()


func _aim_burst() -> void:
	ice.goal_piece = bonus_score % FeverMaps.LANES
	ice.goal_cell = ice.board.stop(ice.positions, ice.goal_piece, FeverMaps.burst_direction(bonus_score))
	ice.start_goal_beacon()


func _on_ice_input(event: InputEvent) -> void:
	if mode != Mode.BURST or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not ice._board_rect().has_point(click.position):
		return
	ice.accept_event()
	if not busy and Time.get_ticks_msec() < mini(deadline, burst_end):
		_advance_burst()


func _advance_burst() -> void:
	busy = true
	var piece: int = ice.goal_piece
	var route: PackedInt32Array = ice.board.trace(ice.positions, piece, FeverMaps.burst_direction(bonus_score))
	get_parent()._play_slide_sound()
	await ice.animate_move(piece, route)
	if mode == Mode.BURST and Time.get_ticks_msec() < mini(deadline, burst_end):
		ice.positions[piece] = route[-1]
		bonus_score += 1
		burst_clears += 1
		%MapName.text = "%d연속!" % burst_clears
		_sound(preload("res://assets/audio/clear.wav"))
		await ice.celebrate(0.22)
		if mode == Mode.BURST and Time.get_ticks_msec() < mini(deadline, burst_end):
			ice.positions[piece] = -1
			if bonus_score % FeverMaps.LANES == 0:
				_load_burst()
			else:
				_aim_burst()
	busy = false
	update_clock(Time.get_ticks_msec())


func _pause_transition(next_mode: Mode, now: int) -> void:
	mode = next_mode
	pause_started = now
	pause_length = 850 if mode == Mode.INTRO else 650
	ice.locked = true
	%Clock.text = _clock_text(now)
	%Curtain.show()
	%Callout.text = "피버 타임!" if mode == Mode.INTRO else "피버 종료\n%d연속 탈출!" % burst_clears
	if trial and mode == Mode.OUTRO:
		%Callout.text = "%d콤보!\n+%d점" % [burst_clears, trial.chain.score]
		pause_length = 1050
	%Callout.add_theme_font_size_override("font_size", clampi(roundi(size.x * (0.09 if trial else 0.12)), 30, 76))
	%Callout.pivot_offset = size * 0.5
	%Callout.scale = Vector2.ONE * 0.75
	var tween := create_tween()
	tween.tween_property(%Callout, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if mode == Mode.OUTRO:
		tween.parallel().tween_property(%Beat, "volume_db", -35.0, 0.32)


func _clock_text(now: int) -> String:
	var seconds := ceili(maxi(0, deadline - now) / 1000.0)
	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _process(_delta: float) -> void:
	update_clock(Time.get_ticks_msec())


func update_clock(now: int) -> void:
	if mode in [Mode.INTRO, Mode.OUTRO]:
		if now - pause_started < pause_length:
			return
		deadline += now - pause_started
		%Curtain.hide()
		if mode == Mode.INTRO:
			_enter_burst(now)
			if not trial:
				_update_hud(now)
			return
		%FeverSky.hide()
		if now < deadline:
			_next_normal()
			return
		mode = Mode.NORMAL
	if mode == Mode.BURST and trial:
		trial.advance_burst(maxf(0, (now - burst_started) / 1000.0 - trial.chain.elapsed))
		if not trial.started:
			burst_clears = trial.chain.combo
			bonus_score += trial.chain.score
			%Play.show()
			%Score.text = "총 %d점" % _points()
			%Status.text = "피버 %d / 3" % activations
			%Gauge.value = 0
			_pause_transition(Mode.OUTRO, now)
		return
	if mode == Mode.BURST and now >= mini(deadline, burst_end):
		_pause_transition(Mode.OUTRO, mini(deadline, burst_end))
		return
	if mode not in [Mode.NORMAL, Mode.BURST]:
		return
	if now >= deadline:
		mode = Mode.FINISHED
		color = Color("#d4eded")
		%ExitRace.hide()
		%Beat.stop()
		set_process(false)
		ice.locked = true
		ice.stop_goal_beacon()
		%Ice.hide()
		%Controls.hide()
		%Clock.text = "0:00"
		%Score.text = "총 %d점" % _points()
		%MapName.text = ""
		%Status.text = ""
		%Gauge.hide()
		%Play.alignment = BoxContainer.ALIGNMENT_CENTER
		%End.show()
		if trial:
			%EndScore.text = "퍼즐 %d판 · 피버 %d회\n피버로 얻은 점수 %d점" % [normal_score, activations, bonus_score]
		else:
			%EndScore.text = "일반 %d + 피버 %d = 총 %d점" % [normal_score, bonus_score, normal_score + bonus_score]
		%Replay.grab_focus()
		return
	_update_hud(now)


func _points() -> int:
	return normal_score * (100 if trial else 1) + bonus_score


func _update_hud(now: int) -> void:
	%Clock.text = _clock_text(now)
	%Score.text = "총 %d점" % _points()
	if mode == Mode.BURST:
		%Gauge.max_value = BURST_MS
		%Gauge.value = maxi(0,burst_end - now)
		%Status.text = "피버 타임  %.1f초" % maxf(0, (burst_end - now) / 1000.0)
	else:
		%Gauge.max_value = THRESHOLD
		%Gauge.value = charge
		%Gauge.visible = activations < 3
		if activations < 3:
			%Status.text = "이동 %d회   ·   게이지 %d / %d   ·   피버 %d / 3" % [moves, charge, THRESHOLD, activations]
		else:
			%Status.text = "이동 %d회   ·   피버 3회 완료" % moves


func _sound(stream: AudioStream) -> void:
	get_parent()._play_sound(stream)


func _leave() -> void:
	if mode == Mode.PRACTICE:
		if not busy:
			var previous_page: int = %Browser.page
			show_browser()
			%Browser.page = mini(previous_page, maxi(0, ceili(%Browser.matches.size() / float(%Browser.PAGE_SIZE)) - 1))
			%Browser.show_page()
	elif mode in [Mode.NORMAL, Mode.BURST, Mode.INTRO, Mode.OUTRO]:
		%ExitRace.popup_centered()
	else:
		closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if mode != Mode.PRACTICE or not busy:
			get_parent()._play_menu_back()
		if mode == Mode.LIST:
			closed.emit()
		else:
			_leave()
