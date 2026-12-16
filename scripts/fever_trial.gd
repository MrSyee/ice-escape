extends "res://scripts/penguin_rush.gd"

const Chain := preload("res://scripts/fever_chain.gd")
var chain: Chain
var labels: Dictionary[Vector2i, Dictionary] = {}
var sound_wait := 0.0
var stage_flash := 0.0


func _ready() -> void:
	$Footer/Retry.hide()
	$Header/Status.add_theme_font_size_override("font_size", 17)
	for index in Chain.PRESETS.size():
		var button: Button = $Footer/Levels.get_child(index)
		button.pressed.connect(_start_trial.bind(index))
	$Header/Top/Title.add_theme_font_size_override("font_size", 25)
	$Result/Summary.add_theme_font_size_override("font_size", 23)
	super()
	$Footer/Levels/Early.grab_focus()


func _restart() -> void:
	board.start_fever()
	chain = Chain.new(0)
	$Header/Top/Title.text = "피버 체험"
	$Header/Top/Time.text = ""
	$Header/Score.text = "강화 단계를 골라 보세요"
	$Header/Status.text = "초기 8초   ·   중반 12초   ·   풀강화 20초"
	_hint("골인하면 반대편에서 다시 튀어나와요.\n빙판을 쓸어 무리의 방향을 바꿔 보세요.", 0)


func _start_trial(index: int) -> void:
	_cancel_drag()
	chain = Chain.new(index)
	chain.escaped.connect(_on_goal)
	chain.collided.connect(_on_collision)
	particles.clear()
	labels.clear()
	$Result.hide()
	$Effects.stop()
	voices = null
	$Beat.stop()
	_sound(SLIDE, -4, 1.12)
	if voices:
		$Beat.pitch_scale = 1.0
		$Beat.play()
	started = true
	stage_flash = 0
	sound_wait = 0
	remaining = chain.rules.seconds
	for button: Button in $Footer/Levels.get_children():
		button.modulate = Color("ffd572") if button.get_index() == index else Color.WHITE
	_hint("빙판을 쓸어 방향을 바꿔 보세요.\n다른 단계를 누르면 새로 시작해요.", 0)
	_update_hud()


func _process(delta: float) -> void:
	clock += delta
	canvas.queue_redraw()
	if not started:
		return
	sound_wait -= delta
	stage_flash = maxf(0, stage_flash - delta)
	for edge in labels.keys():
		labels[edge].age += delta
		if labels[edge].age >= 0.48:
			labels.erase(edge)
	for effect in particles:
		effect.age += delta
	while not particles.is_empty() and particles.front().age >= 0.38:
		particles.pop_front()
	chain.advance(delta)
	remaining = chain.rules.seconds - chain.elapsed
	_update_hud()
	if remaining <= 0:
		_finish()


func _update_hud() -> void:
	$Header/Top/Title.text = Chain.STAGES[chain.stage]
	$Header/Top/Time.text = "%.1f초" % remaining
	$Header/Score.text = "%d점    ·    %d콤보" % [chain.score, chain.combo]
	$Header/Gauge.value = 100.0 * remaining / chain.rules.seconds
	$Header/Status.text = "%s   ·   점수 %d배   ·   활주 %d마리" % [
		chain.rules.title, Chain.MULTIPLIERS[chain.stage], chain.moving.size()]
	$Header/Top/Title.modulate = Color.WHITE.lerp(Color("ffdb58"), stage_flash)


func _finish() -> void:
	started = false
	_cancel_drag()
	$Beat.stop()
	_sound(CLEAR, -5, 1.1)
	particles.clear()
	labels.clear()
	stage_flash = 0
	$Result/Summary.text = "%s 체험 완료\n%d점   ·   %d콤보\n%s   ×%d" % [
		chain.rules.title, chain.score, chain.combo, Chain.STAGES[chain.stage], Chain.MULTIPLIERS[chain.stage]]
	$Result.show()
	_hint("아래에서 같은 단계에 다시 도전하거나\n다른 단계를 골라 비교해 보세요.", 0)


func _on_collision(cell: Vector2i) -> void:
	if particles.size() < 18:
		_burst(cell, false)
	if sound_wait <= 0:
		_sound(bump_sound, -12, 1.0 + chain.stage * 0.12)
		sound_wait = 0.065


func _on_goal(gate: Vector2i, points: int) -> void:
	if particles.size() < 24:
		_burst(gate, true)
	var edge := gate - gate.clamp(Vector2i.ZERO, Vector2i.ONE * (Board.SIZE - 1))
	if edge in labels and labels[edge].age < 0.25:
		labels[edge].points += points
	else:
		labels[edge] = { "points": points, "age": 0.0 }
	if chain.combo == Chain.THRESHOLDS[chain.stage]:
		stage_flash = 1.0
		_sound(CLEAR, -6, 1.0 + 0.1 * chain.stage)
		$Beat.pitch_scale = 1.0 + 0.05 * chain.stage
	if sound_wait <= 0.03:
		_sound(goal_sound, -9, NOTES[(chain.combo - 1) % NOTES.size()])
		sound_wait = 0.095


func _gesture(event: InputEvent) -> void:
	if not started:
		return
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
	elif not event is InputEventScreenTouch:
		return
	var finger: int = event.index if event is InputEventScreenTouch else -1
	if event.pressed and pointer == IDLE:
		pointer = finger
		origin = event.position
	elif not event.pressed and pointer == finger:
		var drag: Vector2 = event.position - origin
		_cancel_drag()
		if not event.canceled and drag.length() >= unit * 0.28:
			chain.turn = Vector2i(signf(drag.x), 0) if absf(drag.x) > absf(drag.y) else Vector2i(0, signf(drag.y))
			_sound(SLIDE, -7, 1.25)


func _draw_board() -> void:
	canvas.paint(board, unit, clock, NO_HIT, 0)
	for cell: Vector2i in chain.idle:
		_draw_penguin(_center(cell), chain.idle[cell], false, Vector2.ZERO, 0.82)
	var scale_factor := remap(mini(36, chain.moving.size()), 1, 36, 0.95, 0.63)
	for piece in chain.moving:
		var dir := Vector2(piece.direction)
		var p := _center(piece.cell) + dir * unit * chain.fraction()
		var tint: Color = Art.PENGUIN_COATS[piece.color]
		canvas.draw_line(p - dir * unit * 0.86, p, Color(tint, 0.54), unit * 0.25, true)
		canvas.draw_line(p - dir * unit * 0.69, p, Color(1, 1, 1, 0.78), unit * 0.09, true)
		_draw_penguin(p, piece.color, false, dir, scale_factor)
	for effect in particles:
		_draw_burst(effect)
	for edge: Vector2i in labels:
		var label := labels[edge]
		var pos := Vector2(3.5, 3.5) + Vector2(edge) * 3.0
		_draw_text("+%d" % label.points, pos, label.age / 0.48, 0.42)
	if stage_flash > 0:
		_draw_text(Chain.STAGES[chain.stage] + "!", Vector2(3.5, 3.5), 1.0 - stage_flash, 0.87)


func _draw_text(value: String, cell: Vector2, t: float, scale_factor: float) -> void:
	var font := get_theme_default_font()
	var font_size := roundi(unit * scale_factor * (1.0 + 0.18 * sin(minf(1, t * 4) * PI)))
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var p := (cell + Vector2.ONE) * unit
	p -= Vector2(width * 0.5, unit * (t * 0.83 - 0.25))
	var alpha := 1.0 - smoothstep(0.55, 1, t)
	canvas.draw_string_outline(font, p, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(Art.INK, alpha))
	canvas.draw_string(font, p, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(Color("ffed82"), alpha))
