extends "res://scripts/penguin_rush.gd"

const Chain := preload("res://scripts/fever_chain.gd")
var chain: Chain
var labels: Dictionary[Vector2i, Dictionary] = {}
var sound_wait := 0.0
var stage_flash := 0.0
var zoom_age := 1.0
var rush_status: Label
var pressed_at := 0.0
var swiping := false
var wave_age := 1.0
var wave_center := Vector2i.ZERO
var wave_size := 0.0
var wave_perfect := false
var fish: Array[Dictionary] = []
var next_fish := 0.0
var collected_score := 0
var score_pulse := 0.0
const GOLD := Color("ffda4c")
const CONTROLS := "탭하면 충격파 · 쓸면 방향 전환\n꾹 누르다가 금빛 구간에서 놓으세요!"


func _ready() -> void:
	$Rewards.draw.connect(_draw_rewards)
	$Footer/Retry.hide()
	$Header/Status.add_theme_font_size_override("font_size", 17)
	for index in Chain.PRESETS.size():
		var button: Button = $Footer/Levels.get_child(index)
		button.pressed.connect(_start_trial.bind(index))
	$Header/Top/Title.add_theme_font_size_override("font_size", 25)
	$Result/Summary.add_theme_font_size_override("font_size", 23)
	super()
	if visible:
		$Footer/Levels/Early.grab_focus()


func _restart() -> void:
	board.start_fever()
	chain = Chain.new(0)
	$Header/Top/Title.text = "피버 체험"
	$Header/Top/Time.text = ""
	$Header/Score.text = "강화 단계를 골라 보세요"
	$Header/Status.text = "초기 8초   ·   중반 12초   ·   풀강화 20초"
	_hint(CONTROLS, 0)


func start_burst(index: int, seconds_left: float, points: int, expand := false) -> void:
	if expand and not aquarium:
		aquarium = Aquarium.new()
		aquarium.fever = true
		add_child(aquarium)
		move_child(aquarium, $Rewards.get_index())
		rush_status = $Header/Status
		rush_status.reparent($Footer, false)
		rush_status.show()
	$Footer/Levels.hide()
	$Header/Top/Back.text = "나가기"
	score = points
	show()
	_start_trial(mini(index, Chain.PRESETS.size() - 1), seconds_left)


func _start_trial(index: int, seconds_left := INF) -> void:
	_cancel_drag()
	chain = Chain.new(index, aquarium != null)
	if aquarium:
		chain.expanded.connect(_expand_field)
		aquarium.reset()
		_zoom_out()
		aquarium.advance_fever(0)
	$Blast.stop()
	wave_age = 1.0
	fish.clear()
	collected_score = 0
	score_pulse = 0
	next_fish = 0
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
	chain.time_limit = seconds_left
	chain.duration = minf(seconds_left, chain.duration)
	remaining = chain.duration
	for button: Button in $Footer/Levels.get_children():
		button.modulate = Color("ffd572") if button.get_index() == index else Color.WHITE
	_hint(CONTROLS, 0)
	_update_hud()


func _layout() -> void:
	super()
	if chain:
		unit = canvas.size.x / (chain.side_length + 1)
		canvas.pivot_offset = canvas.size * 0.5


func _zoom_out() -> void:
	unit = canvas.size.x / (chain.side_length + 1)
	canvas.pivot_offset = canvas.size * 0.5
	zoom_age = 0
	_update_zoom()


func _update_zoom() -> void:
	var ratio := 2.0 / (chain.side_length - 1)
	canvas.scale = Vector2.ONE * (1.0 + ratio * pow(1.0 - minf(1, zoom_age / 0.48), 3))


func _expand_field() -> void:
	_zoom_out()
	wave_center += Vector2i.ONE
	for effect in particles:
		effect.cell += Vector2i.ONE
	stage_flash = 1.0
	$Beat.pitch_scale = 1.0 + 0.05 * chain.stage
	_sound(crack_sound, -6, 0.94 + chain.tier * 0.1)
	_sound(Aquarium.BLAST, -4, 1.25 - chain.tier * 0.13)
	_sound(CLEAR, -5, 1.0 + chain.tier * 0.14)
	aquarium.buildup = 0


func _process(delta: float) -> void:
	advance_burst(delta)


func advance_burst(delta: float) -> void:
	clock += delta
	canvas.queue_redraw()
	$Rewards.queue_redraw()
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
	wave_age += delta
	_advance_rewards(delta)
	if pointer != IDLE and not swiping and not chain.charging:
		if chain.elapsed + delta - pressed_at >= Chain.HOLD_DELAY:
			chain.begin_pull(_target(), pressed_at)
			if voices:
				$Pull.play()
	chain.advance(delta)
	if aquarium:
		zoom_age += delta
		_update_zoom()
		aquarium.advance_fever(delta)
	remaining = chain.duration - chain.elapsed
	if chain.charging:
		var age := chain.elapsed - pressed_at
		if chain.perfect_window():
			_hint("지금 놓으세요!   ×5", 0)
		elif age > Chain.PERFECT_END:
			_hint("손을 떼면 폭발해요!", 0)
		else:
			_hint("블랙홀에 %d마리 모였어요.\n금빛 구간에서 놓으세요!" % chain.held.size(), 0)
	elif chain.elapsed < chain.ready_at and (pointer != IDLE or wave_age > 0.50):
		_hint("충전 중   %.1f초" % (chain.ready_at - chain.elapsed), 0)
	elif wave_age >= 0.88:
		_hint(CONTROLS, 0)
	_update_hud()
	if remaining <= 0:
		_finish()


func _update_hud() -> void:
	$Header/Top/Title.text = Chain.TANKS[chain.tier] if aquarium else Chain.STAGES[chain.stage]
	$Header/Top/Time.text = "%.1f초" % remaining
	$Header/Score.pivot_offset = $Header/Score.size * 0.5
	$Header/Score.scale = Vector2.ONE * (1.0 + score_pulse * 0.055)
	$Header/Top/Title.modulate = Color.WHITE.lerp(Color("ffdb58"), stage_flash)
	if aquarium:
		rush_status.text = "도전 %d초  ·  빙판 %d×%d" % [
			ceili(chain.time_limit - chain.elapsed), chain.side_length, chain.side_length]
		var multiplier: float = Chain.MULTIPLIERS[chain.stage] * (chain.boost if chain.elapsed < chain.boost_until else 1)
		$Header/Score.text = "%d점  ·  %d콤보  ·  ×%s" % [score + collected_score, chain.combo, str(multiplier).trim_suffix(".0")]
		$Header/Score.add_theme_font_size_override("font_size", clampi(int($ScoreCard.size.x / 16), 15, 24))
		return
	$Header/Score.text = "%d점    ·    %d콤보" % [score + collected_score, chain.combo]
	$Header/Gauge.value = 100.0 * remaining / chain.duration
	$Header/Status.text = "%s   ·   점수 %d배   ·   활주 %d마리" % [
		chain.rules.title, Chain.MULTIPLIERS[chain.stage], chain.moving.size()]
	if chain.elapsed < chain.boost_until:
		$Header/Status.text = "%s   ·   점수 %d배   ×   폭발 %s배" % [
			chain.rules.title, Chain.MULTIPLIERS[chain.stage], str(chain.boost)]
	if is_finite(chain.time_limit):
		var seconds := ceili(chain.time_limit - chain.elapsed)
		$Header/Status.text = "도전 %d:%02d   ·   %s   ·   점수 %s배" % [
			floori(seconds / 60.0), seconds % 60, chain.rules.title,
			String.num(Chain.MULTIPLIERS[chain.stage] * (chain.boost if chain.elapsed < chain.boost_until else 1.0), 1)]


func _finish() -> void:
	started = false
	_cancel_drag()
	$Beat.stop()
	$Blast.stop()
	fish.clear()
	collected_score = chain.score
	score_pulse = 0
	wave_age = 1.0
	_update_hud()
	_sound(CLEAR, -5, 1.1)
	particles.clear()
	labels.clear()
	stage_flash = 0
	if is_finite(chain.time_limit):
		hide()
		return
	$Result/Summary.text = "%s 체험 완료\n%d점   ·   %d콤보\n%s   ×%d\n퍼펙트 %d회" % [
		chain.rules.title, chain.score, chain.combo, Chain.STAGES[chain.stage], Chain.MULTIPLIERS[chain.stage], chain.perfects]
	$Result.show()
	_hint("아래에서 같은 단계에 다시 도전하거나\n다른 단계를 골라 비교해 보세요.", 0)


func _on_collision(cell: Vector2i) -> void:
	if particles.size() < 18:
		_burst(cell, false)
	if sound_wait <= 0:
		_sound(bump_sound, -12, 1.0 + chain.stage * 0.12)
		sound_wait = 0.065


func _on_goal(gate: Vector2i, points: int) -> void:
	var edge := gate - gate.clamp(Vector2i.ZERO, Vector2i.ONE * (chain.side_length - 1))
	var payout := aquarium != null and edge == Vector2i.ZERO
	if clock >= next_fish or fish.is_empty() or (payout and chain.combo % 4 == 0):
		fish.append({ "start": (Vector2(gate) + Vector2.ONE) / (chain.side_length + 1.0), "age": 0.0, "points": points })
		next_fish = clock + 0.085
	else:
		fish.back().points += points
	if particles.size() < 24:
		_burst(gate, true)
	if payout:
		return
	if edge in labels and labels[edge].age < 0.25:
		labels[edge].points += points
	else:
		labels[edge] = { "points": points, "age": 0.0 }
	if not aquarium and chain.combo == Chain.THRESHOLDS[chain.stage]:
		stage_flash = 1.0
		_sound(CLEAR, -6, 1.0 + 0.1 * chain.stage)
		$Beat.pitch_scale = 1.0 + 0.05 * chain.stage
	if sound_wait <= 0.03:
		_sound(goal_sound, -9, NOTES[(chain.combo - 1) % NOTES.size()])
		sound_wait = 0.095


func _target() -> Vector2i:
	var cell := Vector2i((origin / unit - Vector2.ONE * 0.5).floor())
	return cell.clamp(Vector2i.ZERO, Vector2i.ONE * (chain.side_length - 1))


func _cancel_drag() -> void:
	if chain and chain.charging:
		chain.cancel_pull()
	$Pull.stop()
	swiping = false
	super()


func _gesture(event: InputEvent) -> void:
	if not started:
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	var finger: int = event.index if touch else -1
	var motion_event := event is InputEventMouseMotion or event is InputEventScreenDrag
	if not motion_event and event.pressed and pointer == IDLE:
		pointer = finger
		origin = event.position
		pressed_at = maxf(chain.elapsed, chain.ready_at)
		return
	if pointer != finger:
		return
	var drag: Vector2 = event.position - origin
	if not chain.charging and drag.length() >= unit * 0.35:
		swiping = true
	if motion_event:
		return
	if not event.canceled:
		if swiping and drag.length() >= unit * 0.35:
			chain.turn = Vector2i(signf(drag.x), 0) if absf(drag.x) > absf(drag.y) else Vector2i(0, signf(drag.y))
			_sound(SLIDE, -7, 1.25)
		elif not swiping and chain.elapsed >= chain.ready_at:
			_release_power()
	_cancel_drag()


func _release_power() -> void:
	var tap := not chain.charging
	if tap:
		chain.focus = _target()
	wave_perfect = chain.perfect_window()
	wave_center = chain.focus
	wave_age = 0
	wave_size = chain.radius if tap else chain.radius + 1
	var old_duration := chain.duration
	var count := chain.release()
	if count == 0:
		_hint("펭귄이 모인 곳을 눌러 보세요.", 0)
		wave_perfect = false
		return
	if wave_perfect:
		wave_size *= 2
		if chain.tier != 3:
			stage_flash = 0
		var extra := "  +0.5초" if chain.duration > old_duration else ""
		_hint("PERFECT!   %d마리 폭발   ×5%s" % [count, extra], 0)
	else:
		_hint("충격파!   %d마리" % count if tap else "블랙홀 폭발!   %d마리" % count, 0)
	if voices:
		$Blast.pitch_scale = 1.35 if tap else (0.85 if wave_perfect else 1.0)
		$Blast.volume_db = -10 if tap else -5
		$Blast.play()


func _draw_board() -> void:
	canvas.paint(board, unit, clock, NO_HIT, 0, chain.side_length)
	var middle := Vector2.ONE * (chain.side_length - 1) * 0.5
	for cell: Vector2i in chain.idle:
		_draw_penguin(_center(cell), chain.idle[cell], false, Vector2.ZERO, 0.82)
	var scale_factor := remap(chain.moving.size(), 1, 54, 0.95, 0.49)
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
		var pos := middle + Vector2(edge) * (chain.side_length * 0.5 - 1)
		_draw_text("+%d" % label.points, pos, label.age / 0.48, 0.42)
	if chain.charging:
		_draw_pull()
	if wave_age < 0.45:
		_draw_wave()
	if stage_flash > 0 and chain.tier != 3 and not chain.charging and wave_age > 0.45:
		_draw_text(Chain.STAGES[chain.stage] + "!", middle, 1.0 - stage_flash, 0.87 * chain.side_length / 8.0)


func _draw_text(value: String, cell: Vector2, t: float, scale_factor: float) -> void:
	var font := get_theme_default_font()
	var font_size := roundi(unit * scale_factor * (1.0 + 0.18 * sin(minf(1, t * 4) * PI)))
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var p := (cell + Vector2.ONE) * unit
	p -= Vector2(width * 0.5, unit * (t * 0.83 - 0.25))
	var alpha := 1.0 - smoothstep(0.55, 1, t)
	canvas.draw_string_outline(font, p, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color(Art.INK, alpha))
	canvas.draw_string(font, p, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(Color("ffed82"), alpha))


func _draw_pull() -> void:
	var center := _center(chain.focus)
	var age := chain.elapsed - pressed_at
	var ratio := clampf(age, 0.0, 1.0)
	var size_now := unit * (0.68 + ratio * 0.62)
	var perfect := chain.perfect_window()
	var color := GOLD if perfect else Color("86f5ff")
	canvas.draw_circle(center, size_now, Color("291750de"))
	for i in 5:
		var angle := clock * 7 + i * TAU / 5
		var arc := PackedVector2Array()
		for j in 16:
			var r := j / 15.0
			arc.append(center + Vector2.from_angle(angle - r * 1.9) * r * size_now)
		canvas.draw_polyline(arc, Color(color, 0.52), unit * 0.064, true)
	for i in chain.held.size():
		var piece := chain.held[i]
		var t := smoothstep(0, 0.30, chain.elapsed - piece.caught)
		var orbit := Vector2.from_angle(clock * 6 + i * 2.4) * size_now * (0.28 + i % 4 * 0.13)
		var p := _center(piece.cell).lerp(center + orbit, t)
		_draw_penguin(p, piece.color, false, Vector2.ZERO, lerpf(0.8, 0.35, t))
	var start := -PI / 2
	canvas.draw_arc(center, size_now, 0, TAU, 64, Art.INK, unit * 0.22, true)
	canvas.draw_arc(center, size_now, start + Chain.PERFECT_START * TAU, start + Chain.PERFECT_END * TAU, 24, GOLD, unit * 0.16, true)
	canvas.draw_arc(center, size_now, start, start + ratio * TAU, 64, Color.WHITE, unit * 0.05, true)
	canvas.draw_circle(center + Vector2.from_angle(start + ratio * TAU) * size_now, unit * 0.115, Color.WHITE)
	_draw_text("놓기!" if perfect else str(chain.held.size()), chain.focus, 0.2, 0.52)


func _draw_wave() -> void:
	var t := wave_age / 0.45
	var center := _center(wave_center)
	var radius := unit * minf(wave_size, 4.5) * (1 - pow(1 - t, 3))
	var color := GOLD if wave_perfect else Color("a7fcff")
	canvas.draw_circle(center, radius, Color(color, 0.22 * (1 - t)))
	canvas.draw_arc(center, radius, 0, TAU, 64, Color(color, 1 - t), unit * 0.17 * (1 - t), true)
	for i in 20:
		var dir := Vector2.from_angle(i * TAU / 20)
		var p := center + dir * radius * (0.72 + 0.12 * (i % 3))
		canvas.draw_line(p, p + dir * unit * 0.32, Color(Color.WHITE, 1 - t), 3, true)
	if wave_perfect:
		_draw_text("PERFECT!", Vector2.ONE * (chain.side_length - 1) * 0.5, t, 0.89 * chain.side_length / 8.0)


func _advance_rewards(delta: float) -> void:
	score_pulse = maxf(0, score_pulse - delta * 8)
	for reward in fish:
		reward.age += delta
	while not fish.is_empty() and fish.front().age >= (Chain.FLIGHT if aquarium else 0.46):
		collected_score += fish.pop_front().points
		score_pulse = 1


func _draw_rewards() -> void:
	var overlay: Control = $Rewards
	var target: Vector2 = $Header/Score.get_global_rect().get_center() - overlay.global_position
	if aquarium:
		target = $ScoreCard.position + Vector2($ScoreCard.size.x * 0.5, 59)
	for reward in fish:
		var start: Vector2 = canvas.get_transform() * (reward.start * canvas.size)
		var t: float = reward.age / (Chain.FLIGHT if aquarium else 0.46)
		var control := start.lerp(target, 0.4) + Vector2(unit * 1.7 * signf(size.x * 0.5 - start.x), -unit)
		var p := start.lerp(control, t).lerp(control.lerp(target, t), t)
		var angle := (control.lerp(target, t) - start.lerp(control, t)).angle()
		var fish_scale := canvas.size.x / 432.0 * (1.0 - smoothstep(0.76, 1.0, t))
		overlay.draw_set_transform(p, angle, Vector2.ONE * fish_scale)
		overlay.draw_circle(Vector2.ZERO, 15, Color("fff09959"))
		var tail := PackedVector2Array([Vector2(-5, 0), Vector2(-15, -7), Vector2(-15, 7)])
		overlay.draw_colored_polygon(tail, Color("ff972d"))
		overlay.draw_set_transform(p, angle, Vector2(1.25, 0.84) * fish_scale)
		overlay.draw_circle(Vector2.ZERO, 9, Color("a65320"))
		overlay.draw_circle(Vector2.ZERO, 7.5, GOLD)
		overlay.draw_circle(Vector2(3, -2), 1.8, Art.INK)
		overlay.draw_line(Vector2(-4, -4), Vector2(0, -5), Color.WHITE, 1.5, true)
	overlay.draw_set_transform(Vector2.ZERO)
