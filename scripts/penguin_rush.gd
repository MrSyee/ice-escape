extends Control

signal closed
signal sound_requested(sound: AudioStream)

const Board := preload("res://scripts/rush_board.gd")
const Art := preload("res://scripts/board_view.gd")
const SLIDE := preload("res://assets/audio/slide.wav")
const CLEAR := preload("res://assets/audio/clear.wav")
const SLIDE_SECONDS := 0.31
const DURATION := 60.0
const FEVER_TIME := 8.0
const TARGET := 12
const RAINBOW := [Color("ff606e"), Color("ffab37"), Color("ffe648"), Color("56df93"), Color("49bfff"), Color("a682fa")]
const IDLE := -2

@onready var canvas: Control = $Board
var board := Board.new()
var record_path := "user://penguin_rush.cfg"
var records := ConfigFile.new()
var score := 0
var total := 0
var best_combo := 0
var charge := 0
var remaining := DURATION
var fever_left := 0.0
var started := false
var pointer := IDLE
var origin: Vector2
var selected: Vector2i
var preview: Array[Dictionary] = []
var moves: Array[Dictionary] = []
var motion := 0.0
var message_time := 0.0
var unit := 0.0


func _ready() -> void:
	board.rng.randomize()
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
	$Header.size = Vector2(column, 0)
	$Footer.size = Vector2(column, 0)
	$Header.position = Vector2(hud_x, center.y - 145 if wide else canvas.position.y - 143)
	$Footer.position = Vector2(hud_x, center.y + 16 if wide else canvas.position.y + side + 4)
	$Result.size = Vector2(minf(side, 350), 195)
	$Result.position = board_center - $Result.size * 0.5
	_cancel_drag()


func _restart() -> void:
	remaining = DURATION
	fever_left = 0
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
	_update_hud()
	canvas.queue_redraw()


func _process(delta: float) -> void:
	if not started:
		return
	remaining = maxf(0, remaining - delta)
	if message_time > 0:
		message_time -= delta
		if message_time <= 0:
			_hint(_tip(), 0)
	var entering_fever := charge >= TARGET
	if not moves.is_empty():
		motion += delta
		if motion >= SLIDE_SECONDS or remaining == 0:
			moves.clear()
			board.refill()
			if entering_fever and remaining > 0:
				board.start_fever()
				fever_left = FEVER_TIME
				charge = 0
				_hint("피버! 세 줄을 한꺼번에 밀어요.\n모든 방향으로 탈출하면 점수 3배!", 1.5)
		canvas.queue_redraw()
	if board.fever and not entering_fever:
		fever_left = maxf(0, fever_left - delta)
		if fever_left == 0 and remaining > 0:
			moves.clear()
			_new_map()
			_hint(_tip(), 0)
	_update_hud()
	if remaining == 0:
		_finish()


func _finish() -> void:
	started = false
	_cancel_drag()
	var best := maxi(score, records.get_value("rush", "best", 0))
	records.set_value("rush", "best", best)
	if records.save(record_path) != OK:
		push_warning("펭귄 러시 최고 기록을 저장하지 못했어요.")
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
	$Header/Gauge.value = 100.0 * (fever_left / FEVER_TIME if board.fever else float(charge) / TARGET)
	$Header/Status.text = "피버  %.1f초   ·   점수 3배" % fever_left if board.fever else \
		"%s    ·    피버  %d / %d" % [Board.TIERS[board.tier].name, charge, TARGET]


func _hint(message: String, duration: float) -> void:
	$Footer/Hint.text = message
	message_time = duration


func _tip() -> String:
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
	if remaining <= 0 or not moves.is_empty():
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
	var result := board.slide(preview)
	moves = result.moves
	motion = 0
	started = true
	var count: int = result.count
	sound_requested.emit(CLEAR if count else SLIDE)
	if count:
		var points := 50 * count * (count + 1) * (3 if board.fever else 1)
		score += points
		total += count
		best_combo = maxi(best_combo, count)
		if not board.fever:
			charge = mini(TARGET, charge + count)
		_hint("%d콤보!    +%d점" % [count, points], 0.95)
	elif result.cracked:
		_hint("얼음에 충돌했어요!", 0.65)
	else:
		_hint(_tip(), 0)
	_update_hud()


func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2.ONE) * unit


func _draw_board() -> void:
	var field := Rect2(Vector2.ONE * unit * 0.5, Vector2.ONE * unit * Board.SIZE)
	canvas.draw_rect(field.grow(6), Color("276484"))
	canvas.draw_texture_rect(Art.ICE_SURFACE, field, false)
	for x in Board.SIZE:
		for y in Board.SIZE:
			var box := Rect2(field.position + Vector2(x, y) * unit, Vector2.ONE * unit)
			var tint: Color = Color("acdeef") if not board.fever else RAINBOW[(x + y) % 6]
			canvas.draw_rect(box, Color(tint, 0.28))
			canvas.draw_rect(box, Color("69a7c080"), false, 1.5)
	for i in Board.SIZE:
		for gate: Vector2i in [Vector2i(i, -1), Vector2i(i, 8), Vector2i(-1, i), Vector2i(8, i)]:
			if board.fever or gate in board.gates:
				_draw_gate(gate)
	for cell: Vector2i in board.walls:
		_draw_wall(_center(cell), board.walls[cell])
	for cell: Vector2i in board.mirrors:
		canvas.draw_set_transform(_center(cell), board.mirrors[cell] * PI / 4.0)
		canvas.draw_texture_rect(Art.ICE_MIRROR, Rect2(-0.59 * unit, -0.15 * unit, 1.18 * unit, 0.3 * unit), false, Color("ad64ff"))
		canvas.draw_set_transform(Vector2.ZERO)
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
		if cell not in moving_to:
			_draw_penguin(_center(cell), board.penguins[cell], pointer != IDLE and cell == selected)
	for move in moves:
		var path: Array[Vector2i] = move.path
		var distance := path.size() - 1
		var travel: float = motion / SLIDE_SECONDS * move.duration
		var progress := clampf(travel - move.delay, 0, distance)
		var index := floori(progress)
		var here := _center(path[index])
		var next := _center(path[mini(index + 1, path.size() - 1)])
		var position_now := here.lerp(next, progress - index)
		if progress > 0:
			var tail := _center(path[maxi(0, index - 1)])
			canvas.draw_line(tail, position_now, Color("ffffffaa"), unit * 0.16, true)
		if Board.FIELD.has_point(path.back()) or progress < distance:
			_draw_penguin(position_now, move.color, false)


func _draw_gate(gate: Vector2i) -> void:
	var outward := Vector2(gate - gate.clamp(Vector2i.ZERO, Vector2i.ONE * (Board.SIZE - 1)))
	canvas.draw_set_transform(_center(gate) - outward * unit * 0.31, outward.angle() + PI / 2)
	canvas.draw_rect(Rect2(-0.5 * unit, -0.16 * unit, unit, unit * 0.39), Art.INK)
	for i in RAINBOW.size():
		canvas.draw_rect(Rect2((-0.45 + 0.15 * i) * unit, -0.12 * unit, unit * 0.155, unit * 0.31), RAINBOW[i])
	var arrow := PackedVector2Array([Vector2(-0.18, 0.12) * unit, Vector2(0, -0.05) * unit, Vector2(0.18, 0.12) * unit])
	canvas.draw_polyline(arrow, Color.WHITE, unit * 0.08, true)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_wall(center: Vector2, hits: int) -> void:
	var box := Rect2(center - Vector2.ONE * unit * 0.42, Vector2.ONE * unit * 0.84)
	canvas.draw_rect(box, Color("235173"))
	canvas.draw_rect(box.grow(-2), Color("418bb8") if hits < 0 else Color("89d9ec"))
	canvas.draw_texture_rect(Art.ICE_RIDGE, Rect2(box.position, Vector2(box.size.x, unit * 0.21)), false)
	if hits > 0:
		var crack := PackedVector2Array()
		for offset: Vector2 in [Vector2(0.1, -0.36), Vector2(-0.11, 0), Vector2(0.08, 0), Vector2(-0.13, 0.36)]:
			crack.append(center + offset * unit)
		canvas.draw_polyline(crack, Art.INK, 3, true)
		if hits == 1:
			canvas.draw_line(center, center + Vector2(0.38, 0.25) * unit, Art.INK, 3, true)


func _draw_penguin(center: Vector2, color: int, active: bool) -> void:
	var sprite: Texture2D = Art.SELECTED_PENGUINS[color] if active else Art.PENGUINS[color]
	var radius := unit * 0.48
	canvas.draw_circle(center + Vector2.DOWN * unit * 0.12, unit * 0.35, Color("16395435"))
	canvas.draw_texture_rect(sprite, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2), false)
