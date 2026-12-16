extends Control

signal closed

@export var goal_sound: AudioStream
@export var crack_sound: AudioStream
@export var bump_sound: AudioStream

const Board := preload("res://scripts/rush_board.gd")
const Art := preload("res://scripts/board_view.gd")
const SLIDE := preload("res://assets/audio/slide.wav")
const CLEAR := preload("res://assets/audio/clear.wav")
const SLIDE_SECONDS := 0.31
const DURATION := 60.0
const FEVER_TIME := 8.0
const TARGET := 12
const Ice := preload("res://scripts/rush_ice.gd")
const NOTES := [1.0, 1.12246, 1.25992, 1.49831, 1.68179, 2.0]
const NO_HIT := Vector2i(-2, -2)
const IDLE := -2

@onready var canvas: Ice = $Board
var board := Board.new()
var record_path := "user://penguin_rush.cfg"
var records := ConfigFile.new()
var score := 0
var total := 0
var best_combo := 0
var charge := 0
var remaining := DURATION
var fever_left := 0.0
const Aquarium := preload("res://scripts/rush_aquarium.gd")
var aquarium: Aquarium
var trial:
	set(value):
		trial = value
		aquarium = Aquarium.new()
		add_child(aquarium)
var activations := 0
var started := false
var pointer := IDLE
var origin: Vector2
var selected: Vector2i
var preview: Array[Dictionary] = []
var moves: Array[Dictionary] = []
var motion := 0.0
var clock := 0.0
var voices: AudioStreamPlaybackPolyphonic
var particles: Array[Dictionary] = []
var hit_cell := NO_HIT
var old_hits := 0
var landed := 0
var settling: Array[Vector2i] = []
var popup := ""
var popup_at := Vector2i.ZERO
var popup_age := 1.0
var arrivals: Array[Vector2i] = []
var arrival_age := 1.0
var message_time := 0.0
var unit := 0.0


func _ready() -> void:
	board.rng.randomize()
	$Beat.finished.connect(func() -> void:
		if board.fever and started:
			$Beat.play())
	records.load(record_path)
	canvas.draw.connect(_draw_board)
	canvas.gui_input.connect(_gesture)
	$Header/Top/Back.pressed.connect(closed.emit)
	$Footer/Retry.pressed.connect(_restart)
	resized.connect(_layout)
	_layout()
	_restart()


func _layout() -> void:
	var area := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if safe.has_area():
			area = area.intersection(get_viewport().get_stretch_transform().affine_inverse() * safe)
	area = area.grow(-12)
	var center := area.get_center()
	var wide := area.size.x > area.size.y * 1.15
	var side := minf(area.size.x, area.size.y - 256.0)
	var column := minf(area.size.x, 540)
	var hud_x := center.x - column * 0.5
	var board_center := center + Vector2(0, 14)
	if wide:
		side = minf(area.size.y, area.size.x - 320)
		column = minf(380, area.size.x - side - 12)
		hud_x = center.x - (column + side + 12) * 0.5
		board_center = Vector2(hud_x + column + 12 + side * 0.5, center.y)
	unit = side / 9.0
	canvas.size = Vector2.ONE * side
	canvas.position = board_center - canvas.size * 0.5
	$Header/Gauge.custom_minimum_size.x = column - 36
	$Header.size = Vector2(column, 0)
	$Footer.size = Vector2(column, 0)
	$Header.position = Vector2(hud_x, center.y - 145 if wide else canvas.position.y - 146)
	$ScoreCard.position = $Header.position + Vector2(0, 53)
	$ScoreCard.size = Vector2(column, 84)
	$Footer.position = Vector2(hud_x, center.y + 16 if wide else canvas.position.y + side + 4)
	$Result.size = Vector2(minf(side, 350), 195)
	$Result.position = board_center - $Result.size * 0.5
	_cancel_drag()


func _restart() -> void:
	$Beat.stop()
	$Effects.stop()
	voices = null
	particles.clear()
	popup_age = 1.0
	old_hits = 0
	hit_cell = NO_HIT
	remaining = DURATION
	fever_left = 0
	activations = 0
	if aquarium:
		aquarium.reset()
	score = 0
	charge = 0
	total = 0
	best_combo = 0
	started = false
	moves.clear()
	$Header/Top/Time.add_theme_color_override("font_color", Art.INK)
	$Result.hide()
	$Footer/Retry.text = "새 판"
	_new_map()
	_hint("펭귄을 무지개 출구로 밀어 보세요!\n처음 밀면 60초가 시작돼요.", 0)


func _new_map() -> void:
	_cancel_drag()
	board.generate(clampi(int((DURATION - remaining) / 15.0), 0, 3))
	settling.clear()
	arrivals.assign(board.penguins.keys())
	arrival_age = 0.0
	_update_hud()
	canvas.queue_redraw()


func _process(delta: float) -> void:
	clock += delta
	popup_age += delta
	arrival_age += delta
	for effect in particles:
		effect.age += delta
	while not particles.is_empty() and particles.front().age >= 0.38:
		particles.pop_front()
	if remaining <= 0:
		return
	canvas.queue_redraw()
	if not started:
		return
	if aquarium and not trial.started:
		var ready := aquarium.advance(delta)
		if charge >= TARGET and moves.is_empty():
			if ready:
				charge = 0
				$Footer.hide()
				$Header.hide()
				trial.start_burst(activations, remaining, score, true)
				activations += 1
			return
	remaining = maxf(0, remaining - delta)
	if trial and trial.started:
		trial.advance_burst(trial.remaining if remaining == 0 else delta)
		if not trial.started:
			$Footer.show()
			$Header.show()
			aquarium.reset()
			score += trial.chain.score
			total += trial.chain.combo
			best_combo = maxi(best_combo, trial.chain.combo)
			_new_map()
			_hint("%d콤보!  +%d점" % [trial.chain.combo, trial.chain.score], 1.2)
			if remaining == 0:
				_finish()
		return
	if message_time > 0:
		message_time -= delta
		if message_time <= 0:
			_hint(_tip(), 0)
	var entering_fever := charge >= TARGET
	if not moves.is_empty():
		_advance_slide(delta)
		if motion >= SLIDE_SECONDS or remaining == 0:
			settling.clear()
			for move in moves:
				if Board.FIELD.has_point(move.path.back()):
					settling.append(move.path.back())
			moves.clear()
			var occupied := board.penguins.keys()
			board.refill()
			arrivals.clear()
			for cell: Vector2i in board.penguins:
				if cell not in occupied:
					arrivals.append(cell)
			arrival_age = 0.0
			if entering_fever and remaining > 0:
				if aquarium:
					_hint("마지막 물고기가 들어가요!", 0)
					return
				for cell: Vector2i in board.walls:
					_burst(cell, false)
				board.start_fever()
				_sound(CLEAR, -7, 1.18)
				if voices:
					$Beat.play()
				fever_left = FEVER_TIME
				charge = 0
				_hint("피버! 세 줄을 한꺼번에 밀어요.\n모든 방향으로 탈출하면 점수 3배!", 1.5)
	if board.fever and not entering_fever:
		fever_left = maxf(0, fever_left - delta)
		if fever_left == 0 and remaining > 0:
			moves.clear()
			$Beat.stop()
			_new_map()
			_hint(_tip(), 0)
	_update_hud()
	if remaining == 0:
		_finish()


func _finish() -> void:
	$Beat.stop()
	_sound(CLEAR, -5, 0.87)
	started = false
	_cancel_drag()
	var best := maxi(score, records.get_value("rush", "best", 0))
	records.set_value("rush", "best", best)
	if records.save(record_path) != OK:
		push_warning("펭귄 러시 최고 기록을 저장하지 못했어요.")
	if aquarium:
		aquarium.hide()
	$Result/Summary.text = "시간 종료!\n%d점   ·   최고 %d점\n%d마리 탈출   ·   최대 %d콤보" % [score, best, total, best_combo]
	$Result.show()
	$Footer/Retry.text = "다시 도전"
	$Footer/Retry.grab_focus()
	_hint("새로운 빙판에서 다시 도전해 보세요.", 0)


func _update_hud() -> void:
	var time_text := "%d초" % ceili(remaining)
	if $Header/Top/Time.text != time_text:
		$Header/Top/Time.text = time_text
		if remaining <= 5:
			$Header/Top/Time.add_theme_color_override("font_color", Color("bc363c"))
	$Header/Score.text = "%d점    ·    %d마리 탈출" % [score, total]
	$Header/Top/Title.text = "피버 타임!" if board.fever else "펭귄 러시"
	$Header/Gauge.value = 100.0 * (fever_left / FEVER_TIME if board.fever else float(charge) / TARGET)
	$Header/Status.text = "남은 피버  %.1f초   ·   점수 3배" % fever_left if board.fever else \
		"%s    ·    피버  %d / %d" % [Board.TIERS[board.tier].name, charge, TARGET]


func _hint(message: String, duration: float) -> void:
	$Footer/Hint.text = message
	message_time = duration


func _tip() -> String:
	if aquarium and charge == TARGET - 1:
		return "한 마리만 더 보내면 피버!"
	if board.fever:
		return "양옆 줄도 함께 밀려요!"
	if board.tier > 0:
		return "보라색 반사판에서 방향이 꺾여요.\n금이 간 얼음은 두 번 밀면 깨져요."
	return "한 줄로 모아서 밀면 콤보!\n금이 간 얼음은 두 번 밀면 깨져요."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _cancel_drag() -> void:
	pointer = IDLE
	preview.clear()
	canvas.queue_redraw()


func _gesture(event: InputEvent) -> void:
	if remaining <= 0 or not moves.is_empty() or (aquarium and charge >= TARGET):
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion or
			event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	var finger: int = event.index if event is InputEventScreenTouch or event is InputEventScreenDrag else -1
	var point: Vector2 = event.position
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.pressed:
			if pointer == IDLE:
				selected = Vector2i((point / unit - Vector2.ONE * 0.5).floor())
				if selected in board.penguins:
					pointer = finger
					origin = point
					canvas.queue_redraw()
			return
		if event.canceled:
			if pointer == finger:
				_cancel_drag()
			return
	if pointer != finger:
		return
	var drag := point - origin
	preview.clear()
	if drag.length() >= unit * 0.28:
		var direction := Vector2i(signf(drag.x), 0) if absf(drag.x) > absf(drag.y) else Vector2i(0, signf(drag.y))
		preview = board.routes(selected, direction)
	canvas.queue_redraw()
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if not preview.is_empty():
			_play_move()
		_cancel_drag()


func _play_move() -> void:
	hit_cell = preview[0].hit
	old_hits = maxi(0, board.walls.get(hit_cell, 0))
	if old_hits == 0:
		hit_cell = NO_HIT
	landed = 0
	var result := board.slide(preview)
	moves = result.moves
	motion = 0
	started = true
	var count: int = result.count
	_sound(SLIDE, -4, 1.12 if board.fever else 0.92)
	if count:
		var points := 50 * count * (count + 1) * (3 if board.fever else 1)
		score += points
		total += count
		best_combo = maxi(best_combo, count)
		if not board.fever:
			charge = mini(TARGET, charge + count)
		popup_age = 1.0
		popup = "+%d" % points
		_hint("%d콤보!" % count if count > 1 else "탈출 성공!", 0.95)
	elif result.cracked:
		_hint("얼음이 깨졌어요!" if old_hits == 1 else "한 번 더 밀면 깨져요!", 0.65)
	else:
		_hint(_tip(), 0)
	_update_hud()


func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2.ONE) * unit


func _sound(stream: AudioStream, volume: float, pitch: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not voices:
		$Effects.play()
		voices = $Effects.get_stream_playback()
	voices.play_stream(stream, 0.0, volume, pitch)


func _burst(cell: Vector2i, rainbow: bool) -> void:
	particles.append({ "cell": cell, "rainbow": rainbow, "age": 0.0 })


func _advance_slide(delta: float) -> void:
	motion += delta
	var phase := minf(1.0, motion / SLIDE_SECONDS)
	var progress := 1.0 if phase == 1.0 else Art.slide_profile(phase, 0.21, 0.16).x
	var previous_landed := landed
	var bumped := false
	for move in moves:
		var path: Array[Vector2i] = move.path
		var last := path.size() - 1
		var previous: float = move.get("progress", 0.0)
		var current := clampf(progress * move.duration - move.delay, 0, last)
		move.progress = current
		if previous == 0 and current > 0 and move.delay > 0 and not board.fever:
			bumped = true
		if previous < last and current >= last and not Board.FIELD.has_point(path.back()):
			landed += 1
			if aquarium:
				aquarium.collect(path.back())
			_burst(path.back(), true)
			popup_at = path.back()
			popup_age = 0
		for step in range(floori(previous) + 1, floori(current) + 1):
			if path[step] in board.mirrors:
				_burst(path[step], false)
				_sound(bump_sound, -9, 1.65)
	if landed > previous_landed:
		_sound(goal_sound, -8, NOTES[mini(landed - 1, NOTES.size() - 1)])
	elif bumped:
		_sound(bump_sound, -9, 1.0)
	if old_hits > 0 and moves[0].progress >= moves[0].path.size() - 1:
		_burst(hit_cell, false)
		_sound(crack_sound, -3, 1.22 if old_hits == 2 else 0.88)
		hit_cell = NO_HIT
		old_hits = 0


func _draw_board() -> void:
	canvas.paint(board, unit, clock, hit_cell, old_hits)
	for line in preview:
		var points := PackedVector2Array()
		for cell: Vector2i in line.path:
			points.append(_center(cell))
		if points.size() > 1:
			canvas.draw_polyline(points, Color("00ba80") if line.escaped else Color("277cae"), unit * 0.13, true)
	var moving_to: Array[Vector2i] = []
	for move in moves:
		moving_to.append(move.path.back())
	for cell: Vector2i in board.penguins:
		if cell in moving_to:
			continue
		var scale_factor := 1.0
		if arrival_age < 0.16 and cell in settling:
			scale_factor = 1.0 - 0.12 * sin(PI * arrival_age / 0.16)
		elif arrival_age < 0.22 and cell in arrivals:
			var t := arrival_age / 0.22
			scale_factor = minf(1.0, 0.6 + t) + 0.13 * sin(t * PI)
		var active := pointer != IDLE and cell == selected
		if active:
			canvas.draw_circle(_center(cell), unit * 0.47, Color("fff7bfac"))
			canvas.draw_arc(_center(cell), unit * 0.46, 0, TAU, 32, Art.PENGUIN_COATS[board.penguins[cell]], 3, true)
		_draw_penguin(_center(cell), board.penguins[cell], active, Vector2.ZERO, scale_factor)
	for move in moves:
		_draw_slide(move)
	for effect in particles:
		_draw_burst(effect)
	if popup_age < 0.55:
		_draw_points()


func _draw_slide(move: Dictionary) -> void:
	var path: Array[Vector2i] = move.path
	var distance := path.size() - 1
	var progress: float = move.get("progress", 0.0)
	if progress >= distance:
		if Board.FIELD.has_point(path.back()):
			_draw_penguin(_center(path.back()), move.color, false, Vector2.ZERO, 1.0)
		return
	var index := floori(progress)
	var direction := Vector2(path[index + 1] - path[index])
	var center := _center(path[index]) + direction * unit * (progress - index)
	if progress == 0:
		_draw_penguin(center, move.color, false, Vector2.ZERO, 1.0)
		return
	var scale_factor := 1.0
	if not Board.FIELD.has_point(path.back()):
		scale_factor = smoothstep(0.05, 0.77, distance - progress)
	for side: int in [-1, 1]:
		var head := center + direction.orthogonal() * unit * 0.13 * side
		var runway := progress - index
		if index > 0 and path[index] - path[index - 1] == Vector2i(direction):
			runway += 1
		var tail := head - direction * minf(1.15, runway) * unit
		canvas.draw_line(tail, head, Color("ffffffbc"), unit * 0.055, true)
	if not Art.spray_frames.is_empty():
		var frame := Art.spray_frames[floori(fposmod(progress / 3, 1.0) * Art.spray_frames.size())]
		var spray_scale := unit / 35.0
		canvas.draw_set_transform(center - direction * unit * 0.35, direction.angle())
		canvas.draw_texture_rect_region(Art.ICE_SPRAY, Rect2(-Art.spray_pivot * spray_scale, frame.size * spray_scale), frame)
		canvas.draw_set_transform(Vector2.ZERO)
	_draw_penguin(center, move.color, false, direction, scale_factor)


func _draw_penguin(center: Vector2, color: int, active: bool, direction: Vector2, scale_factor: float) -> void:
	var sprite: Texture2D = Art.SELECTED_PENGUINS[color] if active else Art.PENGUINS[color]
	if direction.x != 0:
		sprite = Art.SIDE_PENGUINS[color]
	elif direction.y != 0:
		sprite = Art.SLIDING_PENGUINS[color]
	var extent := Vector2(0.87, 0.92) * unit * scale_factor
	var origin := center - extent * 0.5
	if direction.x < 0:
		extent.x *= -1
	if direction.y > 0:
		extent.y *= -1
	canvas.draw_circle(center + Vector2.DOWN * unit * 0.12, unit * 0.34 * scale_factor, Color("16395435"))
	canvas.draw_texture_rect(sprite, Rect2(origin, extent), false)


func _draw_burst(effect: Dictionary) -> void:
	var t: float = effect.age / 0.38
	var center := _center(effect.cell).clamp(Vector2.ONE * unit * 0.5, canvas.size - Vector2.ONE * unit * 0.5)
	for i in 10:
		var direction := Vector2.from_angle(i * TAU / 10 + 0.2)
		var offset := direction * (1.0 - pow(1.0 - t, 3)) * (0.5 + 0.19 * (i % 3))
		var color: Color = Ice.RAINBOW[i % 6] if effect.rainbow else Color("ecffff")
		var p := center + (offset + Vector2.DOWN * t * t * 0.38) * unit
		var radius := unit * 0.09 * (1.0 - t)
		canvas.draw_circle(p, radius + 0.6, Color(Art.INK, 0.45 * (1.0 - t)))
		canvas.draw_circle(p, radius, color)


func _draw_points() -> void:
	var t := popup_age / 0.55
	var font := get_theme_default_font()
	var font_size := roundi(unit * (0.52 + 0.12 * sin(minf(t * 4, 1) * PI)))
	var width := font.get_string_size(popup, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var p := _center(popup_at).clamp(Vector2.ONE * unit * 1.8, canvas.size - Vector2.ONE * unit * 1.8)
	p -= Vector2(width * 0.5, unit * (t - 0.4))
	var alpha := 1.0 - smoothstep(0.68, 1.0, t)
	canvas.draw_string_outline(font, p, popup, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(Art.INK, alpha))
	canvas.draw_string(font, p, popup, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(Color("ffed82"), alpha))
