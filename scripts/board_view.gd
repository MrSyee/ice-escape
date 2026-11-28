@tool
extends Control

signal piece_pressed(piece: int)
signal route_pressed(dir: int)

const COLORS := [Color("#d84b50"), Color("#13916a"), Color("#357ec8"), Color("#d79922"), Color("#344653")]
const INK := Color("#244756")
const PAPER := Color("#f4ffff")
const ICE_TINTS := [Color.WHITE, Color("#f7fcff"), Color("#f2fafb"), Color("#f6fffd")]
const PREVIEW_POS := [37, 91, 171, 210, 54]
const PREVIEW_MIRRORS := {49: 0, 83: 3, 186: 4, 141: 7}
const DIRS := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]

var board: RefCounted
var positions := PackedInt32Array()
var goal_cell := -1
var goal_piece := -1
var selected := -1:
	set(value):
		selected = value
		choices.clear()
		queue_redraw()
var locked := false:
	set(value):
		locked = value
		choices.clear()
		queue_redraw()

var ice_tile: ImageTexture
var drop_progress := 1.0
var clear_progress := -1.0
var beacon_progress := 1.0
var beacon_tween: Tween
var moving_piece := -1
var motion_path := PackedInt32Array()
var motion_progress := 0.0
var choices := PackedInt32Array()


func _ready() -> void:
	ice_tile = _make_ice_tile()
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


# A shared tile texture keeps the bevels and glass gradients in one draw per cell.
func _make_ice_tile() -> ImageTexture:
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var uv := Vector2(x, y) / 63.0
			var light := (uv.x + uv.y) * 0.5
			var face := Color("#e4f8fb").lerp(Color("#b9dce3"), light)
			var frost := 1.0 - smoothstep(0.08, 0.36, absf(uv.y + 0.48 * uv.x - 0.32))
			face = face.lerp(Color.WHITE, frost * 0.21)
			if y >= 59 or x >= 61:
				face = Color("#94bec9").lerp(Color("#7faebb"), light)
			elif x <= 2 or y <= 2:
				face = Color("#f5ffff")
			elif x >= 57 or y >= 55:
				face = face.lerp(Color("#9ac5ce"), 0.44)
			image.set_pixel(x, y, face)
	return ImageTexture.create_from_image(image)


func _board_rect() -> Rect2:
	var side := maxf(0.0, minf(size.x, size.y) - 8.0)
	return Rect2((size - Vector2.ONE * side) / 2.0, Vector2.ONE * side)


func _grid(cell: int) -> Vector2:
	return Vector2(cell % 16, cell >> 4)


func _cell_center(cell: int, side: float) -> Vector2:
	var grid := _grid(cell)
	if drop_progress >= 1.0:
		return (grid + Vector2.ONE * 0.5) * side
	var delay := (grid.x + grid.y) / 30.0 * 0.40
	var t := clampf((drop_progress - delay) / 0.60, 0.0, 1.0)
	var offset := -side * 3.5 * pow(1.0 - t, 2.0)
	return (grid + Vector2(0.5, 0.5)) * side + Vector2(0, offset)


func _draw() -> void:
	var rect := _board_rect()
	var s := rect.size.x / 16.0
	if s < 1:
		return
	draw_set_transform(rect.position)
	draw_rect(Rect2(Vector2(-3, 0), rect.size + Vector2(6, 6)), Color("#143b49"))
	draw_rect(Rect2(Vector2(-2, -2), rect.size + Vector2(4, 4)), Color("#54838d"))
	draw_rect(Rect2(Vector2.ZERO, rect.size), Color("#749ca8"))
	if board == null and not Engine.is_editor_hint():
		return
	var preview := board == null
	var mirrors: Dictionary = PREVIEW_MIRRORS if preview else board.mirrors
	for cell in 256:
		var p := _cell_center(cell, s)
		var tile := Rect2(p - Vector2.ONE * s * 0.5, Vector2.ONE * s).grow(-0.38)
		if cell in [119, 120, 135, 136]:
			draw_rect(tile, INK)
			continue
		if ice_tile:
			draw_texture_rect(ice_tile, tile, false, ICE_TINTS[(cell + (cell >> 4)) % 4])
		if (cell * 17) % 37 == 4:
			var fracture := PackedVector2Array([
				p + Vector2(-0.44, 0.07) * s, p + Vector2(-0.27, 0.16) * s,
				p + Vector2(-0.20, 0.08) * s, p + Vector2(-0.09, 0.14) * s,
			])
			draw_polyline(fracture, Color("#87afbb80"), maxf(0.8, s*0.025), true)
	if drop_progress >= 1.0:
		draw_rect(Rect2(Vector2.ONE * 7.0 * s, Vector2.ONE * 2.0 * s), INK)
		_draw_ice_crystal(Vector2.ONE * s * 8, s)
	if not preview:
		for cell: int in board.targets:
			if cell == goal_cell:
				continue
			var piece: int = board.targets[cell]
			var center := _cell_center(cell, s)
			if piece >= 0:
				_mark(center, s * 0.16, piece, Color(COLORS[piece], 0.45))
			else:
				draw_arc(center, s * 0.15, 0, TAU, 16, Color(INK, 0.48), s * 0.065, true)
	var routes := _routes()
	for dir in routes:
		_draw_route(routes[dir], s)
	for cell in 256:
		var p := _cell_center(cell, s)
		if cell in mirrors:
			var code: int = mirrors[cell]
			var delta := Vector2(0.32, -0.32 if code % 2 == 0 else 0.32) * s
			var cast := Vector2(0.05, 0.07) * s
			draw_line(p - delta + cast, p + delta + cast, Color("#314f6373"), s * 0.19, true)
			draw_line(p - delta, p + delta, INK, s * 0.18, true)
			draw_line(p - delta, p + delta, COLORS[code >> 1].lightened(0.22), s * 0.11, true)
			draw_line(p - delta * 0.91 - cast * 0.32, p + delta * 0.87 - cast * 0.32,
				Color("#efffffe6"), s * 0.037, true)
		if cell in [119, 120, 135, 136]:
			continue
		var bits: int = 0 if preview else board.walls[cell]
		if preview and cell % 31 == 7:
			bits = 3
		for dir in 4:
			if not (bits & (1 << dir)):
				continue
			# Shared edges are painted only once when both tiles have landed.
			if not preview and drop_progress >= 1.0:
				if dir == 0 and cell >= 16 and cell - 16 not in [119, 120, 135, 136] and (board.walls[cell - 16] & 4):
					continue
				if dir == 3 and cell % 16 > 0 and cell - 1 not in [119, 120, 135, 136] and (board.walls[cell - 1] & 2):
					continue
			var normal: Vector2 = DIRS[dir]
			var edge := p + normal * s * 0.5
			var tangent := normal.orthogonal() * s * 0.5
			var shift := Vector2(0.025, 0.035) * s
			draw_line(edge - tangent + shift, edge + tangent + shift, Color("#28526495"), maxf(2, s * 0.15))
			draw_line(edge - tangent, edge + tangent, INK, maxf(2, s * 0.12))
			draw_line(edge - tangent - shift, edge + tangent - shift, Color("#7697a4"), maxf(0.85, s * 0.034))
	var exit_cell := 38 if preview else goal_cell
	var exit_piece := 1 if preview else goal_piece
	if exit_cell >= 0:
		var exit_center := _cell_center(exit_cell, s)
		_draw_goal(exit_center, s, exit_piece)
		_draw_beacon(exit_center, s)
	var pieces := PackedInt32Array(PREVIEW_POS) if preview else positions
	for piece in pieces.size():
		var p := _cell_center(pieces[piece], s)
		if piece == moving_piece:
			var idx := mini(floori(motion_progress), motion_path.size() - 1)
			var next := mini(idx + 1, motion_path.size() - 1)
			p = _cell_center(motion_path[idx], s).lerp(_cell_center(motion_path[next], s), motion_progress - idx)
		if exit_piece < 0 or piece == exit_piece:
			_draw_beacon(p, s)
		_draw_piece(p, s, piece)
	if clear_progress >= 0.0 and goal_cell >= 0:
		_draw_burst(_cell_center(goal_cell, s), s)
	if not choices.is_empty():
		_draw_choices(rect.size)


func _draw_ice_crystal(p: Vector2, s: float) -> void:
	var etching := Color("#729eab")
	for arm in 6:
		var outward := Vector2.UP.rotated(arm * TAU / 6)
		var tip := p + outward * s * 0.64
		var fork := p + outward * s * 0.32
		draw_line(p, tip, etching, s * 0.065, true)
		for sign_value in [-1.0, 1.0]:
			var branch := fork + outward.rotated(sign_value * PI / 3) * s * 0.23
			draw_line(fork, branch, etching, s * 0.055, true)


func _routes() -> Dictionary:
	var paths := {}
	if board == null or locked or selected < 0 or selected >= positions.size():
		return paths
	for dir in 4:
		var path: PackedInt32Array = board.trace(positions, selected, dir)
		if not path.is_empty():
			paths[dir] = path
	return paths


func _draw_route(path: PackedInt32Array, s: float) -> void:
	var tint: Color = COLORS[selected]
	var prev := _cell_center(positions[selected], s)
	for cell in path:
		var p := _cell_center(cell, s)
		draw_rect(Rect2(p - Vector2.ONE * s * 0.5, Vector2.ONE * s).grow(-0.7), Color(tint, 0.26))
		draw_line(prev, p, Color(tint, 0.60), maxf(1.2, s * 0.07), true)
		prev = p
	draw_circle(prev, s * 0.22, tint, true, -1.0, true)
	draw_circle(prev, s * 0.10, PAPER, true, -1.0, true)


func _mark(p: Vector2, r: float, piece: int, color: Color) -> void:
	match piece:
		0:
			draw_colored_polygon(PackedVector2Array([p + Vector2.UP*r, p + Vector2.RIGHT*r, p + Vector2.DOWN*r, p + Vector2.LEFT*r]), color)
		1:
			draw_colored_polygon(PackedVector2Array([p + Vector2.UP*r, p + Vector2(0.94, 0.72)*r, p + Vector2(-0.94, 0.72)*r]), color)
		2:
			draw_circle(p, r*0.80, color, true, -1.0, true)
		3:
			draw_rect(Rect2(p - Vector2.ONE*r*0.75, Vector2.ONE*r*1.5), color)
		4:
			draw_line(p - Vector2.RIGHT*r, p + Vector2.RIGHT*r, color, r*0.62, true)
			draw_line(p - Vector2.DOWN*r, p + Vector2.DOWN*r, color, r*0.62, true)


func _draw_piece(p: Vector2, s: float, piece: int) -> void:
	var coat: Color = COLORS[piece]
	var shadow := coat.darkened(0.36)
	var orange := Color("#ffab40")
	var origin := _board_rect().position
	draw_set_transform(origin + p)
	draw_circle(Vector2(0.08, 0.15) * s, s * 0.31, Color("#31536238"), true, -1.0, true)
	if selected == piece and not locked:
		draw_arc(Vector2.ZERO, s * 0.47, 0, TAU, 32, coat, s * 0.055, true)
	for sign_x: float in [-1.0, 1.0]:
		var wing := PackedVector2Array([
			Vector2(sign_x * 0.20, -0.12) * s, Vector2(sign_x * 0.35, 0.01) * s,
			Vector2(sign_x * 0.42, 0.23) * s, Vector2(sign_x * 0.33, 0.19) * s,
			Vector2(sign_x * 0.19, 0.10) * s,
		])
		draw_colored_polygon(wing, shadow)
		var foot := Vector2(sign_x * 0.15, 0.31) * s
		draw_line(foot, foot + Vector2(sign_x * 0.07, 0.04) * s, orange, s * 0.095, true)
	draw_circle(Vector2(0, 0.07) * s, s * 0.30, shadow, true, -1.0, true)
	draw_circle(Vector2(-0.02, 0.045) * s, s * 0.28, coat, true, -1.0, true)
	draw_circle(Vector2(0.008, -0.13) * s, s * 0.25, shadow, true, -1.0, true)
	draw_circle(Vector2(-0.012, -0.15) * s, s * 0.24, coat, true, -1.0, true)
	draw_arc(Vector2(-0.012, -0.15) * s, s * 0.208, PI * 1.16, PI * 1.65, 10,
		coat.lightened(0.52), maxf(0.85, s * 0.04), true)
	draw_circle(Vector2(0, 0.12) * s, s * 0.205, PAPER, true, -1.0, true)
	for sign_x: float in [-1.0, 1.0]:
		draw_circle(Vector2(sign_x * 0.078, -0.11) * s, s * 0.122, PAPER, true, -1.0, true)
		draw_circle(Vector2(sign_x * 0.092, -0.15) * s, s * 0.035, INK, true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-0.076, -0.10) * s, Vector2(0.076, -0.10) * s, Vector2(0, -0.015) * s,
	]), orange)
	_mark(Vector2(0, 0.15) * s, s * 0.13, piece, shadow)
	draw_set_transform(origin)



func _draw_goal(p: Vector2, s: float, piece: int) -> void:
	var tint: Color = Color("#526284") if piece < 0 else COLORS[piece]
	var lip := Rect2(p - Vector2.ONE * s * 0.44, Vector2.ONE * s * 0.88)
	draw_rect(Rect2(lip.position + Vector2(0.03, 0.07) * s, lip.size), Color("#30526083"))
	draw_rect(lip, tint.darkened(0.08))
	draw_rect(lip.grow(-s * 0.10), tint.darkened(0.34))
	draw_line(lip.position, lip.position + Vector2.RIGHT * lip.size.x, tint.lightened(0.66), s * 0.055)
	draw_rect(Rect2(p - Vector2.ONE * s * 0.37, Vector2.ONE * s * 0.74), PAPER, false, s * 0.055)
	if piece < 0:
		for i in 4:
			draw_arc(p, s*0.19, PI/2*i, PI/2*(i+1), 8, COLORS[i].lightened(0.32), s*0.1, true)
	else:
		_mark(p, s*0.21, piece, PAPER)


# The same clock and tint pair the active exit with its eligible penguin(s).
func start_goal_beacon() -> void:
	stop_goal_beacon()
	beacon_tween = create_tween().set_loops()
	beacon_tween.tween_method(_set_beacon_progress, 0.0, 1.0, 1.3)
	beacon_tween.tween_interval(2.5)


func stop_goal_beacon() -> void:
	if beacon_tween:
		beacon_tween.kill()
		beacon_tween = null
	_set_beacon_progress(1.0)


func _set_beacon_progress(value: float) -> void:
	beacon_progress = value
	queue_redraw()


func _draw_beacon(p: Vector2, s: float) -> void:
	if beacon_progress >= 1.0:
		return
	var t := beacon_progress
	var strength := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.62, 1.0, t))
	var tint: Color = Color("#9567cb") if goal_piece < 0 else COLORS[goal_piece]
	var light := tint.lightened(0.60)
	var lift := (0.50 + 0.85 * t) * s
	var foot := p + Vector2.DOWN * 0.26 * s
	var crown := foot + Vector2.UP * lift
	draw_polygon(PackedVector2Array([
		foot + Vector2.LEFT * 0.42 * s, foot + Vector2.RIGHT * 0.42 * s,
		crown + Vector2.RIGHT * 0.24 * s, crown + Vector2.LEFT * 0.24 * s,
	]), PackedColorArray([
		Color(tint, 0.65 * strength), Color(tint, 0.65 * strength),
		Color(light, 0.0), Color(light, 0.0),
	]))
	var radius := (0.43 + 0.18 * t) * s
	draw_arc(p, radius, 0, TAU, 32, Color(tint, strength * 0.84), s * 0.065, true)
	draw_arc(p, radius - s * 0.038, 0, TAU, 32, Color(PAPER, strength * 0.95), s * 0.028, true)
	for i in 3:
		var fleck := crown + Vector2((i - 1) * 0.23, abs(i - 1) * 0.14) * s
		var r := s * (0.09 if i == 1 else 0.067)
		_mark(fleck, r * 1.45, 0, Color(tint, 0.88 * strength))
		_mark(fleck, r, 0, Color(PAPER, strength))


func _draw_burst(p: Vector2, s: float) -> void:
	var t := clear_progress
	var color := Color(PAPER, 1.0 - t)
	draw_arc(p, s * (0.45 + 1.65*t), 0, TAU, 48, color, maxf(1.0, s * (1.0-t)*0.15), true)
	for i in 12:
		var unit := Vector2.RIGHT.rotated(TAU*i/12.0)
		var dot := p + unit * s * (0.6 + t*(1.5 + 0.2*(i%3)))
		_mark(dot, s*(0.19 - t*0.14), 0, color)


func _choice_rect(index: int, extent: Vector2) -> Rect2:
	var width := minf(54.0, extent.x / 5.0)
	return Rect2(extent * 0.5 + Vector2((index - choices.size()*0.5)*width, -width*0.5), Vector2.ONE*width)


func _draw_choices(extent: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, extent), Color(INK, 0.28))
	for index in choices.size():
		var rect := _choice_rect(index, extent)
		var dir: int = choices[index]
		draw_rect(rect.grow(-1), INK)
		var unit: Vector2 = DIRS[dir]
		var stem := rect.get_center() - unit * rect.size.x * 0.17
		var tip := rect.get_center() + unit * rect.size.x * 0.18
		draw_line(stem, tip, PAPER, 2.5, true)
		draw_circle(tip, 4.5, COLORS[selected].lightened(0.2), true, -1, true)


func _gui_input(event: InputEvent) -> void:
	if locked or board == null or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var rect := _board_rect()
	var local := click.position - rect.position
	if not choices.is_empty():
		for i in choices.size():
			if _choice_rect(i, rect.size).has_point(local):
				var dir := choices[i]
				choices.clear()
				route_pressed.emit(dir)
				break
		choices.clear()
		queue_redraw()
		accept_event()
		return
	if not rect.has_point(click.position):
		return
	var tile := Vector2i((local / (rect.size.x / 16)).floor())
	var cell := tile.y * 16 + tile.x
	var piece := positions.find(cell)
	if piece >= 0:
		piece_pressed.emit(piece)
	else:
		var paths := _routes()
		for dir in paths:
			if paths[dir].has(cell):
				choices.append(dir)
		if choices.size() == 1:
			var dir := choices[0]
			choices.clear()
			route_pressed.emit(dir)
		queue_redraw()
	accept_event()


func drop_board() -> void:
	drop_progress = 0
	queue_redraw()
	var tween := create_tween()
	tween.tween_method(_set_drop_progress, 0.0, 1.0, 0.58)
	await tween.finished


func animate_move(piece: int, route: PackedInt32Array) -> void:
	if route.is_empty():
		return
	moving_piece = piece
	motion_path = PackedInt32Array([positions[piece]])
	motion_path.append_array(route)
	motion_progress = 0
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_motion_progress, 0.0, float(route.size()), clampf(route.size()*0.032, 0.14, 0.48))
	await tween.finished
	moving_piece = -1
	queue_redraw()


func celebrate() -> void:
	stop_goal_beacon()
	clear_progress = 0.0
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_clear_progress, 0.0, 1.0, 0.54)
	await tween.finished
	clear_progress = -1.0
	queue_redraw()


func _set_drop_progress(value: float) -> void:
	drop_progress = value
	queue_redraw()


func _set_motion_progress(value: float) -> void:
	motion_progress = value
	queue_redraw()


func _set_clear_progress(value: float) -> void:
	clear_progress = value
	queue_redraw()
