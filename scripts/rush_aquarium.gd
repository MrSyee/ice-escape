extends Control

const FLIGHT := 0.44
const BREAK := 0.48
const REVEAL := 0.91
const GOLD := Color("ffda45")
const INK := Color("105576")
const BLAST := preload("res://sounds/fever-burst.wav")

var rush
var flights: Array[Dictionary] = []
var count := 0
var water := 0.0
var splash := 1.0
var buildup := -1.0
var time := 0.0


func _ready() -> void:
	rush = get_parent()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	rush.get_node("Header/Gauge").hide()
	rush.get_node("Header/Status").hide()
	rush._hint("펭귄을 무지개 출구로 밀어 보세요!\n물고기 12마리를 모으면 피버가 시작돼요.", 0)


func reset() -> void:
	flights.clear()
	count = 0
	water = 0
	splash = 1
	buildup = -1
	show()
	queue_redraw()


func collect(gate: Vector2i) -> void:
	if count + flights.size() >= rush.TARGET:
		return
	var delay := 0.0 if flights.is_empty() else minf(0.0, flights.back().age - 0.085)
	flights.append({ "gate": gate, "age": delay })


func advance(delta: float) -> bool:
	queue_redraw()
	if buildup >= 0:
		var previous := buildup
		buildup += delta
		if previous < BREAK and buildup >= BREAK:
			rush._sound(rush.crack_sound, -4, 0.9)
			rush._sound(BLAST, -3, 1.05)
		if buildup >= REVEAL:
			hide()
			return true
	if buildup < 0.33:
		time += delta
		splash += delta
	for flight in flights:
		flight.age += delta
	while not flights.is_empty() and flights.front().age >= FLIGHT:
		flights.pop_front()
		count += 1
		splash = 0
		rush._sound(rush.goal_sound, -7, 0.86 + count * 0.085)
		if count == rush.TARGET:
			rush._hint("피버 타임!", 0)
			buildup = 0
			rush._sound(preload("res://sounds/fever-pull.wav"), -9, 1.5)
	water = move_toward(water, float(count) / rush.TARGET, delta * 1.6)
	return false


func _fish(p: Vector2, angle: float, scale_factor: float) -> void:
	draw_set_transform(p, angle, Vector2.ONE * scale_factor)
	draw_colored_polygon(PackedVector2Array([Vector2(-5, 0), Vector2(-15, -7), Vector2(-15, 7)]), Color("f68424"))
	draw_set_transform(p, angle, Vector2(1.22, 0.87) * scale_factor)
	draw_circle(Vector2.ZERO, 9, Color("a9521e"), true, -1, true)
	draw_circle(Vector2.ZERO, 7.5, GOLD, true, -1, true)
	draw_circle(Vector2(3, -2), 1.9, INK)
	draw_line(Vector2(-4, -4), Vector2(0, -5), Color.WHITE, 1.8, true)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	var card: Control = rush.get_node("ScoreCard")
	var center := card.position + Vector2(card.size.x * 0.5, 59)
	var half_width := card.size.x * 0.5 - 14
	if buildup >= BREAK:
		_draw_flood(center, (buildup - BREAK) / (REVEAL - BREAK))
		return
	var tension := smoothstep(8, 12, count)
	var bounce := sin(minf(1, splash / 0.26) * PI)
	var squeeze := smoothstep(0.16, 0.33, buildup)
	center.x += sin(time * 46) * tension * 3
	var h := 18.0 + bounce * 3 + tension * (2 + sin(time * 12)) - squeeze * 5
	var w := half_width * (1.0 - bounce * 0.025 + squeeze * 0.035)
	var rim := INK.lerp(Color("fc8c17"), smoothstep(6, 10, count))
	var left := center - Vector2(w - h, 0)
	var right := center + Vector2(w - h, 0)
	if tension > 0:
		var glow := Color(GOLD, tension * (0.3 + 0.12 * sin(time * 12)))
		draw_line(left, right, glow, h * 2 + 10)
		for end in [left, right]:
			draw_circle(end, h + 5, glow)
	draw_line(left, right, rim, h * 2)
	for end in [left, right]:
		draw_circle(end, h, rim, true, -1, true)
	draw_line(left, right, Color("dcf8ff"), h * 2 - 5)
	for end in [left, right]:
		draw_circle(end, h - 2.5, Color("dcf8ff"), true, -1, true)
	var depth := (h * 2 - 13) * water + minf(water * 12, 1) * 5
	var bottom := center.y + h - 4
	var wave := PackedVector2Array()
	for i in 49:
		var x := lerpf(left.x, right.x, i / 48.0)
		var dy := sin(i * 0.32 + time * 5) * (0.6 + water + bounce * 2)
		wave.append(Vector2(x, bottom - depth + clampf(dy, -2, depth * 0.7)))
	if water > 0:
		var pool := wave.duplicate()
		for end in [right, left]:
			var side := 1 if end == right else -1
			var surface := wave[-1 if side == 1 else 0].y
			var start_angle := asin(clampf((surface - center.y) / (h - 4), -1, 1))
			for j in 17:
				var angle := lerpf(start_angle, PI / 2, (j if side == 1 else 16 - j) / 16.0)
				pool.append(end + Vector2(side * cos(angle), sin(angle)) * (h - 4))
		draw_colored_polygon(pool, Color("27bcec").lerp(Color("ffad23"), tension))
		draw_polyline(wave, Color.WHITE, 2, true)
		for i in count:
			var pos := Vector2(lerpf(left.x, right.x - 64, (i * 7 % 12 + 0.5) / 12.0), bottom)
			pos.x += sin(time * (1.5 + tension * 4) + i) * 6
			pos.y -= maxf(7, depth * (0.5 + 0.24 * sin(i * 2 + time * 3)))
			_fish(pos, sin(time * 4 + i) * 0.16, minf(0.76, (right.x - left.x - 64) / 270))
			var bubble := Vector2(pos.x + 5, bottom - fposmod(time * 16 + i * 4, maxf(1, depth)))
			draw_circle(bubble, 1.6, Color("ffffffad"))
	draw_arc(left, h - 6, PI, PI * 1.44, 12, Color.WHITE, 2.5, true)
	if count >= 10:
		for side in [-1, 1]:
			var start := center + Vector2(side * w * 0.62, -h)
			var crack := PackedVector2Array([start, start + Vector2(-7, 10), start + Vector2(2, 13), start + Vector2(-6, h * 1.6)])
			draw_polyline(crack, rim, 4, true)
			draw_polyline(crack, Color.WHITE, 2, true)
	var label := "%d/%d" % [count, rush.TARGET]
	var font := get_theme_default_font()
	var point := right + Vector2(-60, 7)
	draw_string_outline(font, point, label, HORIZONTAL_ALIGNMENT_CENTER, 64, 18, 5, INK)
	draw_string(font, point, label, HORIZONTAL_ALIGNMENT_CENTER, 64, 18, Color.WHITE)
	for flight in flights:
		if flight.age < 0:
			continue
		var t := clampf(flight.age / FLIGHT, 0, 1)
		if count == rush.TARGET - 1:
			t = 1.0 - pow(1.0 - t, 1.6)
		var start: Vector2 = rush.canvas.position + rush._center(flight.gate)
		var bend := start.lerp(center, 0.55) + Vector2(signf(center.x - start.x) * 60, -96)
		var a := start.lerp(bend, t)
		var b := bend.lerp(center, t)
		var p := a.lerp(b, t)
		draw_circle(p, 18, Color("ffed775c"))
		_fish(p, (b - a).angle(), 1.15)


func _draw_flood(origin: Vector2, t: float) -> void:
	var radius := maxf(origin.distance_to(Vector2(0, size.y)), origin.distance_to(size)) * (1 - pow(1 - t, 2))
	draw_circle(origin, radius, Color("ffcb38b8").lerp(Color("fff8cf"), smoothstep(0.55, 1, t)), true, -1, true)
	draw_arc(origin, radius, 0, TAU, 96, Color("fff8c0"), 12, true)
	draw_arc(origin, radius * 0.94, 0, TAU, 96, Color.WHITE, 3, true)
	for i in 32:
		var dir := Vector2.from_angle(i * TAU / 32)
		var p := origin + dir * radius * (0.42 + (i * 7 % 11) * 0.05)
		if i % 3 == 0:
			_fish(p, dir.angle(), 1.5)
		else:
			draw_line(p, p + dir * 22, Color.WHITE, 4, true)
	var font := get_theme_default_font()
	var font_size := int(minf(size.x, size.y) * 0.115)
	var point := Vector2(0, size.y * 0.5 + font_size * 0.35)
	var alpha := smoothstep(0.12, 0.26, t)
	draw_string_outline(font, point, "피버 타임!", HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 10, Color(INK, alpha))
	draw_string(font, point, "피버 타임!", HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color(Color.WHITE, alpha))
