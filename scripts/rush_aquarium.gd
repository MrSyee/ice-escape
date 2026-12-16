extends Control

const FLIGHT := 0.44
const BREAK := 0.48
const REVEAL := 0.91
const GOLD := Color("ffda45")
const INK := Color("105576")
const BLAST := preload("res://sounds/fever-burst.wav")

const RIMS := [Color("d98611"), Color("ac54eb"), Color("2585cf"), Color("f36420")]
var fever := false
var capacity := 0
var rush
var flights: Array[Dictionary] = []
var count := 0
var water := 0.0
var splash := 1.0
var buildup := -1.0
var time := 0.0


func _ready() -> void:
	rush = get_parent()
	capacity = rush.TARGET
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	rush.get_node("Header/Gauge").hide()
	rush.get_node("Header/Status").hide()
	if fever:
		return
	rush._hint("펭귄을 무지개 출구로 밀어 보세요!\n물고기 12마리를 모으면 피버가 시작돼요.", 0)


func reset() -> void:
	flights.clear()
	count = 0
	water = 0
	splash = 1
	buildup = -1
	rush.canvas.modulate.a = 1.0
	show()
	queue_redraw()


func advance_fever(delta: float) -> void:
	var chain = rush.chain
	time += delta
	splash += delta
	if buildup >= 0:
		buildup += delta
		if buildup >= 0.58:
			buildup = -1
	if chain.full_tick >= 0:
		water = 1.0
	var last := int(chain.goals[chain.tier])
	var jackpot: bool = chain.tier == 3
	capacity = 1 if jackpot else chain.goals[chain.tier + 1] - last
	var arrived := 1 if jackpot else clampi(chain.banked - last, 0, capacity)
	if arrived < count:
		water = 0
	if arrived > count:
		splash = 0
	count = arrived
	water = move_toward(water, float(count) / capacity, delta * 3)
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
		rush.canvas.modulate.a = 1.0 - smoothstep(BREAK + 0.06, REVEAL - 0.06, buildup)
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
	if not fever and buildup >= BREAK:
		var t := (buildup - BREAK) / (REVEAL - BREAK)
		_shatter(t, 8)
		_draw_flood(center, t)
		return
	var tier: int = rush.chain.tier if fever else 0
	var fill := float(count) / capacity
	var tension := smoothstep(0.66, 1.0, fill)
	var bounce := sin(minf(1, splash / 0.26) * PI)
	var squeeze := 0.0 if fever else smoothstep(0.16, 0.33, buildup)
	center.x += sin(time * 46) * tension * 3
	var h := 18.0 + bounce * 3 + tension * (2 + sin(time * 12)) - squeeze * 5
	var w := half_width * (1.0 - bounce * 0.025 + squeeze * 0.035)
	var rim: Color = RIMS[tier] if fever else INK.lerp(Color("fc8c17"), smoothstep(6, 10, count))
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
		if fever:
			var colors := PackedColorArray()
			for p in pool:
				var u := (p.x - left.x) / (right.x - left.x)
				var tint: Color = RIMS[tier].lightened(0.28)
				if tier == 1 or tier == 3:
					tint = Color.from_hsv(fposmod(u - time * 0.35, 1), 0.65, 1)
				elif tier == 2:
					tint = Color("50cfff").lerp(Color.WHITE, absf(sin(u * 21 + time * 4)) * 0.85)
				colors.append(tint)
			draw_polygon(pool, colors)
		else:
			draw_colored_polygon(pool, Color("27bcec").lerp(Color("ffad23"), tension))
		draw_polyline(wave, Color.WHITE, 2, true)
		var visible_fish := ceili(fill * 12)
		for i in visible_fish:
			var pos := Vector2(lerpf(left.x, right.x - 64, (i * 7 % 12 + 0.5) / 12.0), bottom)
			pos.x += sin(time * (1.5 + tension * 4) + i) * 6
			pos.y -= maxf(7, depth * (0.5 + 0.24 * sin(i * 2 + time * 3)))
			_fish(pos, sin(time * 4 + i) * 0.16, minf(0.76, (right.x - left.x - 64) / 270))
			var bubble := Vector2(pos.x + 5, bottom - fposmod(time * 16 + i * 4, maxf(1, depth)))
			draw_circle(bubble, 1.6, Color("ffffffad"))
	draw_arc(left, h - 6, PI, PI * 1.44, 12, Color.WHITE, 2.5, true)
	if fill >= 0.83 and tier != 3:
		for side in [-1, 1]:
			var start := center + Vector2(side * w * 0.62, -h)
			var crack := PackedVector2Array([start, start + Vector2(-7, 10), start + Vector2(2, 13), start + Vector2(-6, h * 1.6)])
			draw_polyline(crack, rim, 4, true)
			draw_polyline(crack, Color.WHITE, 2, true)
	var label := "잭팟!" if tier == 3 else "%d/%d" % [count, capacity]
	var font := get_theme_default_font()
	var point := right + Vector2(-60, 7)
	draw_string_outline(font, point, label, HORIZONTAL_ALIGNMENT_CENTER, 64, 18, 5, INK)
	draw_string(font, point, label, HORIZONTAL_ALIGNMENT_CENTER, 64, 18, Color.WHITE)
	if fever and buildup >= 0:
		var t := buildup / 0.58
		_shatter(t, rush.chain.side_length - 2)
		for i in 18:
			var dir := Vector2.from_angle(TAU * i / 18)
			var p := center + dir * (1 - pow(1 - t, 3)) * w * 0.85
			_fish(p + Vector2.DOWN * t * t * h * 4, dir.angle(), 1.1 * (1 - t))
	if fever and tier == 3 and rush.stage_flash > 0:
		var text_size := int(minf(70, rush.canvas.size.x * 0.125))
		var at: Vector2 = rush.canvas.position + Vector2(0, rush.canvas.size.y * 0.5 + text_size * (rush.stage_flash - 0.65))
		var alpha := smoothstep(0, 0.3, rush.stage_flash)
		draw_string_outline(font, at, "잭팟!  ×50", HORIZONTAL_ALIGNMENT_CENTER, rush.canvas.size.x, text_size, 10, Color(INK, alpha))
		draw_string(font, at, "잭팟!  ×50", HORIZONTAL_ALIGNMENT_CENTER, rush.canvas.size.x, text_size, Color(GOLD, alpha))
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
	draw_circle(origin, radius, Color("ffcb3855").lerp(Color("fff8cf"), smoothstep(0.8, 1, t)), true, -1, true)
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


func _shatter(t: float, cells: int) -> void:
	var board: Control = rush.canvas
	var center := board.position + board.size * 0.5
	var tile := board.size.x / (cells + 1)
	var half := cells * 0.5
	var alpha := 1.0 - smoothstep(0.48, 1.0, t)
	for i in 10:
		var dir := Vector2.from_angle(i * TAU / 10 + 0.15)
		var reach := half * tile / maxf(absf(dir.x), absf(dir.y))
		var base := center + dir * reach * (0.44 if fever else 0.0)
		var points := PackedVector2Array([base])
		for j in range(1, 7):
			var offset := dir.orthogonal() * sin(i * 17 + j * 5) * tile * 0.32
			points.append(base + ((center + dir * reach - base) * j / 6.0 + offset) * smoothstep(0, 0.24, t))
		draw_polyline(points, Color(INK, alpha * 0.8), 4, true)
		draw_polyline(points, Color(Color.WHITE, alpha), 2, true)
	var progress := smoothstep(0.14, 1, t)
	if progress <= 0:
		return
	for i in cells * 4:
		var edge := Vector2(i % cells - half + 0.5, -half + 0.5).rotated(floori(float(i) / cells) * PI / 2)
		var spin := sin(i * 13.7)
		var p := center + edge * tile * (1 + progress * (0.38 + spin * 0.19)) + edge.orthogonal().normalized() * spin * progress * tile
		p.y += tile * progress * (progress * 4 - 2)
		draw_set_transform(p, spin * progress * 4, Vector2.ONE * tile * (1 - progress * 0.56) * (0.8 + spin * 0.2))
		var shape := PackedVector2Array([Vector2(-0.5, -0.48), Vector2(0.48, -0.45), Vector2(0.37, 0.19), Vector2(-0.24, 0.48)])
		draw_colored_polygon(shape, Color("91d8fa", alpha))
		draw_colored_polygon(PackedVector2Array([shape[0], shape[1], shape[3]]), Color("e5fcff", alpha))
		draw_polyline(shape + PackedVector2Array([shape[0]]), Color(INK, alpha), 0.035, true)
	draw_set_transform(Vector2.ZERO)
