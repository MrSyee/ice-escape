extends Control

const Art := preload("res://scripts/board_view.gd")
const Board := preload("res://scripts/rush_board.gd")
const RAINBOW := [Color("ff627e"), Color("ff9d43"), Color("ffe55e"), Color("65dfa2"), Color("46baff"), Color("b090ff")]
const INK := Color("295674")
const WHITE := Color("efffff")

var unit: float


func paint(board: Board, tile_size: float, clock: float, hit: Vector2i, old_hits: int, cells := Board.SIZE) -> void:
	unit = tile_size
	var field := Rect2(Vector2.ONE * unit * 0.5, Vector2.ONE * unit * cells)
	var depth := unit * 0.14
	var base := field.grow(unit * 0.075)
	base.position.y += depth
	draw_rect(base.grow(2), INK)
	draw_rect(base, Color("529abf"))
	draw_rect(field.grow(unit * 0.085), Color("387996"))
	draw_rect(field.grow(unit * 0.052), WHITE)
	draw_texture_rect(Art.ICE_SURFACE, field, false)
	for x in cells:
		for y in cells:
			var face := Rect2(field.position + Vector2(x, y) * unit, Vector2.ONE * unit)
			var tint := Color("b7edff42")
			if board.fever:
				var hue := fposmod(0.055 * (x + y) - clock * 0.18, 1.0)
				tint = Color.from_hsv(hue, 0.48, 1.0, 0.41)
			draw_rect(face, tint)
			draw_texture_rect(Art.ICE_GROOVE, face, false)
	if board.fever:
		_fever_rim(field, clock, cells)
	else:
		for gate in board.gates:
			_gate(gate, clock)
	for cell: Vector2i in board.walls:
		if cell != hit:
			_wall(cell, board.walls[cell])
	if old_hits > 0:
		_wall(hit, old_hits)
	for cell: Vector2i in board.mirrors:
		draw_set_transform((Vector2(cell) + Vector2.ONE) * unit, board.mirrors[cell] * PI / 4)
		draw_texture_rect(Art.ICE_MIRROR, Rect2(-0.59 * unit, -0.15 * unit, 1.18 * unit, 0.3 * unit), false, Color("ad64ff"))
		draw_set_transform(Vector2.ZERO)


func _fever_rim(field: Rect2, clock: float, cells: int) -> void:
	for edge in 4:
		var angle := edge * PI * 0.5
		var start := field.get_center() + (field.position - field.get_center()).rotated(angle)
		draw_set_transform(start, angle)
		draw_rect(Rect2(-unit * 0.23, -unit * 0.25, (cells + 0.46) * unit, unit * 0.28), INK)
		for i in cells * 4:
			var hue := fposmod(i / (4.0 * cells) - clock * 0.35, 1.0)
			draw_rect(Rect2(i * unit / 4, -unit * 0.21, unit * 0.25 + 0.5, unit * 0.21), Color.from_hsv(hue, 0.67, 1))
		for i in (cells >> 1):
			var tip := Vector2(1 + 2 * i, -0.30) * unit
			var arrow := PackedVector2Array([tip + Vector2(-0.15, 0.16) * unit, tip, tip + Vector2(0.15, 0.16) * unit])
			draw_polyline(arrow, INK, unit * 0.13, true)
			draw_polyline(arrow, WHITE, unit * 0.065, true)
	draw_set_transform(Vector2.ZERO)


func _gate(gate: Vector2i, clock: float) -> void:
	var outward := Vector2(gate - gate.clamp(Vector2i.ZERO, Vector2i.ONE * (Board.SIZE - 1)))
	var edge := (Vector2(gate) + Vector2.ONE - outward * 0.5) * unit
	draw_set_transform(edge, outward.angle() + PI / 2)
	var pulse := 0.5 + 0.5 * sin(clock * 4.5 + gate.x + gate.y)
	var arch := PackedVector2Array()
	for i in 25:
		arch.append(Vector2.from_angle(PI + PI * i / 24) * unit * 0.47)
	draw_colored_polygon(arch, INK)
	draw_arc(Vector2.ZERO, unit * 0.47, PI, TAU, 32, INK, unit * 0.045, true)
	for band in RAINBOW.size():
		var a := PI + PI * band / RAINBOW.size()
		draw_arc(Vector2.ZERO, unit * 0.371, a, a + PI / RAINBOW.size() + 0.01, 8, RAINBOW[band], unit * 0.145, true)
	draw_arc(Vector2.ZERO, unit * 0.446, PI, TAU, 32, WHITE, unit * 0.029, true)
	draw_arc(Vector2.ZERO, unit * 0.296, PI, TAU, 32, Color("fff3cc"), unit * 0.028, true)
	for sign_x: int in [-1, 1]:
		var post := Vector2(0.38 * sign_x, 0) * unit
		draw_circle(post, unit * 0.088, INK)
		draw_circle(post, unit * 0.057, WHITE)
	var point := Vector2(0, -0.16 - 0.05 * pulse) * unit
	draw_line(point, point + Vector2.DOWN * unit * 0.24, WHITE, unit * 0.075, true)
	draw_polyline(PackedVector2Array([point + Vector2(-0.11, 0.11) * unit, point, point + Vector2(0.11, 0.11) * unit]), WHITE, unit * 0.073, true)
	var shine := Vector2(-0.26, -0.26) * unit
	draw_line(shine - Vector2.UP * 0.10 * unit * pulse, shine + Vector2.UP * 0.10 * unit * pulse, WHITE, 1.8, true)
	draw_line(shine - Vector2.LEFT * 0.07 * unit * pulse, shine + Vector2.LEFT * 0.07 * unit * pulse, WHITE, 1.8, true)
	draw_set_transform(Vector2.ZERO)


func _wall(cell: Vector2i, hits: int) -> void:
	draw_set_transform((Vector2(cell) + Vector2.ONE) * unit, 0, Vector2.ONE * unit)
	var face := PackedVector2Array([Vector2(-0.44, -0.28), Vector2(-0.29, -0.45),
		Vector2(0.28, -0.45), Vector2(0.44, -0.31), Vector2(0.44, 0.18),
		Vector2(0.27, 0.31), Vector2(-0.31, 0.31), Vector2(-0.44, 0.16)])
	var base := Transform2D(0, Vector2(0, 0.14)) * face
	var ice := Color("8cdbea") if hits > 0 else Color("519acd")
	draw_colored_polygon(base, ice.darkened(0.38))
	draw_polyline(base + PackedVector2Array([base[0]]), INK, 0.06, true)
	draw_colored_polygon(face, ice)
	draw_colored_polygon(PackedVector2Array([face[0], face[1], face[2], face[7]]), ice.lightened(0.26))
	draw_colored_polygon(PackedVector2Array([face[3], face[4], face[5], Vector2(0.19, 0.05)]), ice.darkened(0.14))
	draw_polyline(face + PackedVector2Array([face[0]]), INK, 0.04, true)
	draw_polyline(PackedVector2Array([Vector2(-0.39, 0.12), Vector2(-0.39, -0.26),
		Vector2(-0.26, -0.39), Vector2(0.25, -0.39), Vector2(0.38, -0.28)]), WHITE, 0.065, true)
	if hits > 0:
		var crack := PackedVector2Array([Vector2(0.12, -0.44), Vector2(-0.09, -0.09),
			Vector2(0.09, -0.06), Vector2(-0.10, 0.31)])
		draw_polyline(Transform2D(0, Vector2(0.045, 0)) * crack, WHITE, 0.065, true)
		draw_polyline(crack, INK, 0.06, true)
		if hits == 1:
			draw_polyline(PackedVector2Array([face[7], Vector2(-0.22, 0), crack[1]]), INK, 0.05, true)
			draw_line(crack[2], face[4], INK, 0.05, true)
	else:
		draw_line(Vector2(-0.22, -0.09), Vector2(-0.04, -0.26), WHITE, 0.047, true)
		draw_line(Vector2(-0.12, -0.01), Vector2(-0.01, -0.12), WHITE, 0.028, true)
	draw_set_transform(Vector2.ZERO)
