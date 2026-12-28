@tool
extends Control

signal piece_pressed(piece: int)
signal selection_updated
signal route_pressed(dir: int)
signal penguin_landed

const COLORS := [Color("#d84b50"), Color("#13916a"), Color("#357ec8"), Color("#d79922"), Color("#344653")]
const YELLOW_EXIT := Color("#f4bc45")
const YELLOW_EXIT_FACE := Color("#fbd66b")
const HOLES := [preload("res://assets/backgrounds/hole-shell.svg"), preload("res://assets/backgrounds/hole-star.svg")]
const SEAL := preload("res://assets/characters/diving-seal.svg")
const ICE_RIDGE := preload("res://assets/backgrounds/ice-ridge.svg")
const ICE_MIRROR := preload("res://assets/backgrounds/ice-mirror.svg")
# Dominant coat colors in the front-facing penguin sprites.
const PENGUIN_COATS := [Color("#ff4859"), Color("#92d73f"), Color("#32a7ff"), Color("#ffd400"), Color("#1b1a1a")]
const CHICK := preload("res://assets/ui/penguin-chick.svg")
const EXIT_GATE := preload("res://assets/ui/snow-exit.svg")
const GOAL_SUITS := preload("res://assets/backgrounds/goal-suits.svg")
const INK := Color("#244756")
const PAPER := Color("#f4ffff")
const FROST_TEXTURE_SIZE := 192
const ICE_GROOVE := preload("res://assets/backgrounds/ice-tile-groove.svg")
const ICE_SURFACE := preload("res://assets/backgrounds/ice-surface.png")
const PREVIEW_POS := [37, 91, 171, 210, 54]
const PREVIEW_MIRRORS := {66: 0, 188: 5}
const DIRS := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
const PENGUINS := [
	preload("res://assets/characters/penguin-red.png"),
	preload("res://assets/characters/penguin-green.png"),
	preload("res://assets/characters/penguin-blue.png"),
	preload("res://assets/characters/penguin-yellow.png"),
	preload("res://assets/characters/penguin-black.png"),
]

const SELECTED_PENGUINS := [
	preload("res://assets/characters/penguin-red-selected.png"),
	preload("res://assets/characters/penguin-green-selected.png"),
	preload("res://assets/characters/penguin-blue-selected.png"),
	preload("res://assets/characters/penguin-yellow-selected.png"),
	preload("res://assets/characters/penguin-black-selected.png"),
]

const SLIDING_PENGUINS := [
	preload("res://assets/characters/penguin-red-up.png"),
	preload("res://assets/characters/penguin-green-up.png"),
	preload("res://assets/characters/penguin-blue-up.png"),
	preload("res://assets/characters/penguin-yellow-up.png"),
	preload("res://assets/characters/penguin-black-up.png"),
]

const SIDE_PENGUINS := [
	preload("res://assets/characters/penguin-red-side.png"),
	preload("res://assets/characters/penguin-green-side.png"),
	preload("res://assets/characters/penguin-blue-side.png"),
	preload("res://assets/characters/penguin-yellow-side.png"),
	preload("res://assets/characters/penguin-black-side.png"),
]

const LANDING_DUST_SECONDS := 0.5
const LANDING_DUST := preload("res://assets/vfx/ice-landing.png")
const LANDING_INTERVAL := 0.10
const SETTLE_SECONDS := 0.20
const DROP_SECONDS := 0.58
const CONTACT := 0.52
const DIAGONAL_DELAY := 0.40
const ICE_SPRAY := preload("res://assets/vfx/ice-slide.png")
const ICE_SPRAY_ATLAS := "res://assets/vfx/ice-slide.json"
const DEFAULT_MOTION_TUNING := Vector4(0.30, 0.32, 0.65, 0.70)
const DEFAULT_ICE_SPRAY_SCALE := 1.7

static var spray_frames: Array[Rect2] = []
static var spray_pivot := Vector2.ZERO

# Acceleration fraction, braking fraction, blur strength, ice spray strength.
var motion_tuning := DEFAULT_MOTION_TUNING:
	set(value):
		motion_tuning = value.clamp(Vector4(0.05, 0.05, 0.0, 0.0), Vector4(0.45, 0.45, 1.0, 1.0))

var ice_spray_scale := DEFAULT_ICE_SPRAY_SCALE
var slide_speed := 1.0
var board: RefCounted:
	set(value):
		if board == value:
			return
		if dust_tween:
			dust_tween.kill()
		dust_time = -1.0
		board = value
		ice_frost = null
		if board != null and not Engine.is_editor_hint():
			set_ice_frost(hash(board.get_instance_id()))
		queue_redraw()
var positions := PackedInt32Array()
var rainbow_edges: Dictionary[int, int] = {}
var carriers: Array[int] = []
var goal_icon: Texture2D:
	set(value):
		goal_icon = value
		clear_progress = -1.0
var perfect := false
var idle_time := 0.0
var glance := 0.0
var goal_cell := -1
var goal_piece := -1
var mobile_portrait := false
var piece_bar: Control
var selected := -1:
	set(value):
		selected = value
		selection_updated.emit()
		idle_time = 0.0
		glance = 0.0
		choices.clear()
		queue_redraw()
var locked := false:
	set(value):
		locked = value
		selection_updated.emit()
		idle_time = 0.0
		glance = 0.0
		choices.clear()
		queue_redraw()

var ice_tint := Color("#dcf3ff", 0.25)
var ice_frost: ImageTexture
var landing_time := -1.0
var fall_seconds := 0.4
var drop_progress := 1.0
var drop_diagonals := 30.0
var dust_time := -1.0
var dust_tween: Tween
var dust_left := Vector2.ZERO
var dust_right := Vector2.ZERO
var clear_progress := -1.0
var beacon_progress := 1.0
var beacon_tween: Tween
var moving_piece := -1
var motion_path := PackedInt32Array()
var motion_progress := 0.0
var motion_speed := 0.0
var motion_reference_speed := 0.0
var motion_duration := 0.0
var show_motion_blur := true
var show_ice_spray := true
var choices := PackedInt32Array()
var show_goal_candidates := true
var show_guide := true:
	set(value):
		show_guide = value
		choices.clear()
		queue_redraw()
var bounce_tween: Tween
var bouncing_piece := -1
var bounce_scale := 1.0


static func _load_frames(path: String, frames: Array[Rect2]) -> Vector2:
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for entry: Dictionary in atlas.frames:
		var region: Dictionary = entry.frame
		frames.append(Rect2(region.x, region.y, region.w, region.h))
	var pivot: Array = atlas.meta.pixelfx.pivot
	return Vector2(pivot[0], pivot[1])


func _ready() -> void:
	if spray_frames.is_empty():
		spray_pivot = _load_frames(ICE_SPRAY_ATLAS, spray_frames)
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


func set_ice_frost(art_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = art_seed
	var left := Vector2(rng.randf_range(245, 310), rng.randf_range(270, 485))
	var right := Vector2(rng.randf_range(470, 525), rng.randf_range(280, 475))
	var small_y := rng.randf_range(184, 218) if rng.randf() < 0.5 else rng.randf_range(540, 581)
	var small := Vector2(rng.randf_range(340, 445), small_y)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi_range(0, 2147483647)
	noise.frequency = 0.018
	var frost := Color("#ecfaff")
	var image := Image.create_empty(FROST_TEXTURE_SIZE, FROST_TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in FROST_TEXTURE_SIZE:
		for x in FROST_TEXTURE_SIZE:
			var point := Vector2(x, y) * (768.0 / FROST_TEXTURE_SIZE)
			var left_fade := ((point - left) / (Vector2(166, 166) * 1.3)).length()
			var right_fade := ((point - right) / (Vector2(155, 175) * 1.3)).length()
			var small_fade := ((point - small) / (Vector2(166, 166) * 0.7)).length()
			var fade := 1.0 - smoothstep(0.15, 1.0, minf(left_fade, minf(right_fade, small_fade)))
			var grain := smoothstep(-0.28, 0.36, noise.get_noise_2d(point.x, point.y))
			frost.a = fade * grain * 0.54
			image.set_pixel(x, y, frost)
	ice_frost = ImageTexture.create_from_image(image)
	queue_redraw()


func _board_rect() -> Rect2:
	var side := maxf(0.0, minf(size.x, size.y) - 8.0)
	var extent := Vector2(16, 16) if board == null else Vector2(board.extent)
	var pixels := extent * (side / maxf(extent.x, extent.y))
	return Rect2((size - pixels) / 2.0, pixels)


func _grid(cell: int) -> Vector2:
	return Vector2(cell % 16, cell >> 4)


func _cell_center(cell: int, side: float) -> Vector2:
	var grid := _grid(cell)
	if drop_progress >= 1.0:
		return (grid + Vector2.ONE * 0.5) * side
	var delay := (grid.x + grid.y) / drop_diagonals * DIAGONAL_DELAY
	var t := clampf((drop_progress - delay) / CONTACT, 0.0, 1.0)
	var offset := -side * 3.5 * (1.0 - t * t)
	if t >= 1.0:
		var settle := clampf((drop_progress - delay - CONTACT) / (1.0 - CONTACT - DIAGONAL_DELAY), 0.0, 1.0)
		offset = side * 0.065 * sin(PI * settle) * (1.0 - settle)
	return (grid + Vector2(0.5, 0.5)) * side + Vector2(0, offset)


func _draw() -> void:
	var rect := _board_rect()
	var s := rect.size.x / (16.0 if board == null else float(board.extent.x))
	var fixed: bool = board != null and not board.fixed_cells.is_empty()
	if board != null and not fixed and drop_progress >= 1.0 and has_theme_stylebox_override("shadow"):
		draw_style_box(get_theme_stylebox("shadow"), rect)
	if s < 1:
		return
	draw_set_transform(rect.position)
	if board == null and not Engine.is_editor_hint():
		return
	var extent := Vector2i(16, 16) if board == null else Vector2i(board.extent)
	var source_side := ICE_SURFACE.get_size().x / maxi(extent.x, extent.y)
	var frost_cell_size := Vector2.ONE * FROST_TEXTURE_SIZE / Vector2(extent)
	var preview := board == null
	var island: Rect2i = Rect2i(7, 7, 2, 2) if preview else board.island
	var mirrors: Dictionary = PREVIEW_MIRRORS if preview else board.mirrors
	for cell in 256:
		if cell % 16 >= extent.x or cell >> 4 >= extent.y or (fixed and not board.fixed_cells.has(cell)):
			continue
		var p := _cell_center(cell, s)
		var face := Rect2(p - Vector2.ONE * s * 0.5, Vector2.ONE * s)
		if not fixed and island.has_point(Vector2i(cell % 16, cell >> 4)):
			draw_rect(face.grow(-0.38), INK)
			continue
		var source := Rect2(_grid(cell) * source_side, Vector2.ONE * source_side)
		draw_texture_rect_region(ICE_SURFACE, face, source)
		if ice_frost:
			var frost_region := Rect2(_grid(cell) * frost_cell_size, frost_cell_size)
			draw_texture_rect_region(ice_frost, face, frost_region)
		draw_rect(face, ice_tint)
		draw_texture_rect(ICE_GROOVE, face, false)
		if mobile_portrait:
			var seam := Color("#286d9290")
			draw_line(face.position, Vector2(face.end.x, face.position.y), seam, 1.0, true)
			draw_line(face.position, Vector2(face.position.x, face.end.y), seam, 1.0, true)
	if not fixed and drop_progress >= 1.0:
		var water := Rect2(Vector2(island.position) * s, Vector2(island.size) * s)
		draw_rect(water, INK)
		_draw_ice_crystal(water.get_center(), s * minf(island.size.x, island.size.y) / 2.0)
	if not preview:
		_draw_holes(s)
	if show_goal_candidates and not preview and rainbow_edges.is_empty():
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
	if show_guide:
		for dir in routes:
			_draw_route(routes[dir], s)
	for cell in 256:
		if cell % 16 >= extent.x or cell >> 4 >= extent.y or (fixed and not board.fixed_cells.has(cell)):
			continue
		var p := _cell_center(cell, s)
		if cell in mirrors:
			var code: int = mirrors[cell]
			var delta := Vector2(0.32, -0.32 if code % 2 == 0 else 0.32) * s
			_draw_ridge(rect.position, p, delta.angle(), Vector2(delta.length() * 2.0, s * 0.21),
				PENGUIN_COATS[code >> 1], ICE_MIRROR)
		if not fixed and island.has_point(Vector2i(cell % 16, cell >> 4)):
			continue
		var bits: int = 0 if preview else board.walls[cell]
		if preview and cell % 31 == 7:
			bits = 3
		for dir in 4:
			var neighbor := Vector2i(_grid(cell)) + Vector2i(DIRS[dir])
			var rim := not Rect2i(Vector2i.ZERO, extent).has_point(neighbor)
			if fixed and not rim:
				rim = not board.fixed_cells.has(neighbor.y * 16 + neighbor.x)
			if not rim and not (bits & (1 << dir)):
				continue
			# Shared edges are painted only once when both tiles have landed.
			if not preview and not fixed and drop_progress >= 1.0:
				if dir == 0 and cell >= 16 and not island.has_point(neighbor) and (board.walls[cell - 16] & 4):
					continue
				if dir == 3 and cell % 16 > 0 and not island.has_point(neighbor) and (board.walls[cell - 1] & 2):
					continue
			var normal: Vector2 = DIRS[dir]
			var edge := p + normal * s * 0.5
			var tangent := normal.orthogonal() * s * 0.5
			var width := maxf(2, s * 0.12)
			if rim:
				_draw_ice_rim(edge, tangent, normal, dir, s, cell)
			else:
				var angle := PI * 0.5 if dir % 2 == 1 else 0.0
				_draw_ridge(rect.position, edge, angle, Vector2(s * 1.045, s * 0.225), Color.WHITE)
			if (rainbow_edges.get(cell, 0) & (1 << dir)) != 0:
				var hue := fmod(cell * 0.09 + dir * 0.15, 1.0)
				draw_line(edge - tangent, edge + tangent, Color.from_hsv(hue, 0.85, 1.0), width, true)
	var exit_cell := 38 if preview else goal_cell
	var exit_piece := 1 if preview else goal_piece
	if exit_cell >= 0:
		var exit_center := _cell_center(exit_cell, s)
		if goal_icon == EXIT_GATE:
			draw_texture_rect(EXIT_GATE, Rect2(exit_center - Vector2.ONE * s * 0.5, Vector2.ONE * s), false)
			_draw_exit_arrow(exit_center, s, exit_piece)
		elif goal_icon != CHICK or clear_progress < 0:
			_draw_goal(exit_center, s, exit_piece)
		_draw_beacon(exit_center, s)
		if clear_progress >= 0.0 and clear_progress < 1.0 and rainbow_edges.is_empty():
			_draw_arrival(exit_center, s)
	if not rainbow_edges.is_empty():
		for cell: int in board.targets:
			if cell != goal_cell:
				_draw_goal(_cell_center(cell, s), s, board.targets[cell])
	if not show_guide:
		for dir: int in routes:
			_draw_direction(_cell_center(_first_step(dir, routes[dir]), s), dir, s)
	var pieces := PackedInt32Array(PREVIEW_POS) if preview else positions
	for piece in pieces.size():
		if pieces[piece] < 0 or drop_progress < 1.0:
			continue
		var p := _cell_center(pieces[piece], s)
		var impact := landing_time - piece * LANDING_INTERVAL - fall_seconds
		if landing_time >= 0.0:
			var fall := clampf(1.0 + impact / fall_seconds, 0.0, 1.0)
			if fall <= 0.0:
				continue
			p.y *= fall * fall
		var travel := Vector2.ZERO
		if piece == moving_piece:
			var idx := mini(floori(motion_progress), motion_path.size() - 1)
			var next := mini(idx + 1, motion_path.size() - 1)
			p = _motion_position(motion_progress, s)
			if idx != next and _underwater(idx):
				for offset in 3:
					draw_circle(p + Vector2(offset - 1, -offset) * s * 0.09, s * 0.055, PAPER)
				continue
			if idx != next:
				travel = (_grid(motion_path[next]) - _grid(motion_path[idx])).normalized()
				if not rainbow_edges.is_empty():
					for band in 6:
						var stripe := travel.orthogonal() * s * (band - 2.5) * 0.072
						draw_line(p + stripe - travel * s * minf(1.7, motion_progress), p + stripe,
								Color.from_hsv(band / 7.0, 0.74, 1.0, 0.85), s * 0.083, true)
			if idx > 0 and idx < next and not _underwater(idx - 1) and motion_path[idx] - motion_path[idx - 1] != motion_path[next] - motion_path[idx]:
				_mark(_cell_center(motion_path[idx], s), s * 0.21, 0, Color("#ffe08c"))
		if exit_piece < 0 or piece == exit_piece:
			_draw_beacon(p, s)
		var piece_size := s
		var finishing := clear_progress >= 0 and pieces[piece] == goal_cell
		if finishing and not rainbow_edges.is_empty():
			piece_size *= lerpf(1.0, 0.06, clear_progress)
		if finishing and goal_icon == EXIT_GATE:
			piece_size *= 1.0 - smoothstep(0.42, 1.0, clear_progress)
		if piece_size < 0.1:
			continue
		_draw_piece(rect.position, p, piece_size, piece, travel, impact)
		if impact >= 0.0:
			var feet := p + Vector2.DOWN * s * 0.46
			_draw_dust(impact * LANDING_DUST_SECONDS / SETTLE_SECONDS, feet - Vector2.RIGHT * s * 0.42,
					feet + Vector2.RIGHT * s * 0.42, Vector2(s * 1.25, s * 0.62))
		var pickup := finishing and goal_icon == CHICK
		if pickup or carriers.has(piece):
			var offset := Vector2(0.30, -0.40) if travel.is_zero_approx() else Vector2(-travel.x * 0.14, -0.28)
			if finishing:
				if pickup:
					offset *= smoothstep(0.0, 0.55, clear_progress)
				offset.y -= 0.42 * sin(PI * clear_progress)
			var center := p + offset * piece_size
			var chick_size := Vector2.ONE * piece_size * 0.56
			draw_texture_rect(CHICK, Rect2(center - chick_size * 0.5, chick_size), false)
	if clear_progress >= 0.0 and goal_cell >= 0 and not rainbow_edges.is_empty():
		_draw_rainbow_burst(_cell_center(goal_cell, s), s)
	if dust_time >= 0.0 and dust_time < LANDING_DUST_SECONDS:
		var wing_size := Vector2(minf(rect.size.x * 0.48, s * 5.5), minf(s * 1.68, rect.size.y * 0.192))
		_draw_dust(dust_time, dust_left * s, dust_right * s, wing_size)
	if not choices.is_empty():
		_draw_choices(rect.size)


func _draw_dust(time: float, left: Vector2, right: Vector2, wing_size: Vector2) -> void:
	if time >= LANDING_DUST_SECONDS:
		return
	var frame := int(time * 12.0)
	var half_frame := Rect2(Vector2(frame % 2, frame / 2) * Vector2(384, 96), Vector2(192, 96))
	var lift := Vector2(0, wing_size.y * 76.0 / 96.0)
	draw_texture_rect_region(LANDING_DUST, Rect2(left - Vector2(wing_size.x * 0.12, 0) - lift, wing_size), half_frame)
	half_frame.position.x += 192
	draw_texture_rect_region(LANDING_DUST, Rect2(right - lift - Vector2(wing_size.x * 0.88, 0), wing_size), half_frame)


func _draw_ridge(origin: Vector2, center: Vector2, angle: float, extent: Vector2, tint: Color, texture: Texture2D = ICE_RIDGE) -> void:
	if texture == ICE_RIDGE:
		var shadow_offset := Vector2(0.045, 0.060) * extent.x
		draw_set_transform(origin + center + shadow_offset, angle)
		draw_texture_rect(texture, Rect2(-extent * 0.5, extent), false, Color("#204e695e"))
	draw_set_transform(origin + center, angle)
	draw_texture_rect(texture, Rect2(-extent * 0.5, extent), false, tint)
	draw_set_transform(origin)


func _draw_ice_rim(edge: Vector2, tangent: Vector2, normal: Vector2, dir: int, side: float, cell: int) -> void:
	# Keep the visible cross section inside the playable silhouette, including concave edges.
	var depth := maxf(1.6, side * (0.095 if dir == 2 else 0.04))
	var start := edge - tangent
	var end := edge + tangent
	var inset := normal * depth
	var face := PackedVector2Array([start, end, end - inset, start - inset])
	draw_colored_polygon(face, Color("#6cb9d5") if dir == 2 else Color("#8accdf"))
	if dir == 2:
		var split := start.lerp(end, 0.3 + (cell % 5) * 0.08)
		draw_colored_polygon(PackedVector2Array([start - inset, split, end - inset]), Color("#a1dfed"))
	draw_line(start, end, Color("#4289a8"), maxf(1.2, side * 0.019), true)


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


func _draw_holes(s: float) -> void:
	for i in board.holes.size():
		var cell: int = board.holes[i]
		var p := _cell_center(cell, s)
		draw_texture_rect(HOLES[i >> 1], Rect2(p - Vector2.ONE * s * 0.5, Vector2.ONE * s), false)
		if not board.seal_open and cell == board.seal:
			draw_texture_rect(SEAL, Rect2(p - Vector2(0.48, 0.64) * s, Vector2.ONE * 0.96 * s), false)
		elif not board.seal_open and board.holes[i ^ 1] == board.seal:
			draw_texture_rect(SEAL, Rect2(p - Vector2.ONE * s * 0.32, Vector2.ONE * 0.64 * s),
					false, Color(0.12, 0.19, 0.32, 0.9))
			draw_line(p + Vector2(-0.18, 0.0) * s, p + Vector2(0.18, 0.0) * s, PAPER, s * 0.075, true)
		else:
			draw_arc(p + Vector2(-0.11, -0.04) * s, s * 0.085, 0, TAU, 12, PAPER, s * 0.032, true)
			draw_circle(p + Vector2(0.11, -0.11) * s, s * 0.045, PAPER)


func _first_step(dir: int, path: PackedInt32Array) -> int:
	if path[0] == positions[selected]:
		return path[0] + int(board.STEPS[dir])
	return path[0]


func _underwater(index: int) -> bool:
	return board.holes.has(motion_path[index]) and board.holes.has(motion_path[index + 1])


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
	if path[0] == positions[selected]:
		prev = _cell_center(board.seal, s)
		draw_arc(prev, 0.46 * s, 0, TAU, 32, tint, 0.08 * s, true)
		return
	var last := positions[selected]
	for cell in path:
		var p := _cell_center(cell, s)
		if board.holes.has(last) and board.holes.has(cell):
			var count := ceili(p.distance_to(prev) / (s * 0.38))
			for dot in range(1, count):
				draw_circle(prev.lerp(p, float(dot) / count), s * 0.057, Color(tint, 0.8))
			prev = p
			last = cell
			continue
		last = cell
		draw_rect(Rect2(p - Vector2.ONE * s * 0.5, Vector2.ONE * s).grow(-0.7), Color(tint, 0.26))
		draw_line(prev, p, Color(tint, 0.60), maxf(1.2, s * 0.07), true)
		prev = p
	draw_circle(prev, s * 0.22, tint, true, -1.0, true)
	draw_circle(prev, s * 0.10, PAPER, true, -1.0, true)


func _draw_direction(point: Vector2, dir: int, side: float) -> void:
	draw_circle(point, side * 0.35, PAPER, true, -1.0, true)
	var arrowhead := PackedVector2Array([
		Vector2(0, -0.27), Vector2(0.22, -0.01), Vector2(0.09, -0.01),
		Vector2(0.09, 0.22), Vector2(-0.09, 0.22), Vector2(-0.09, -0.01), Vector2(-0.22, -0.01),
	])
	for i in arrowhead.size():
		arrowhead[i] = point + arrowhead[i].rotated(dir * PI / 2.0) * side
	draw_colored_polygon(arrowhead, COLORS[selected].darkened(0.12))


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


func _process(delta: float) -> void:
	if locked or not beacon_tween or not is_visible_in_tree():
		return
	idle_time += delta
	if idle_time < 6.0:
		return
	var t := minf((idle_time - 6.0) / 1.4, 1.0)
	glance = sin(t * TAU) * 0.19
	if t >= 1.0:
		glance = 0.0
		idle_time = 0.0
	queue_redraw()


func _draw_piece(board_origin: Vector2, p: Vector2, s: float, piece: int, travel: Vector2, impact: float) -> void:
	var coat: Color = COLORS[piece]
	draw_set_transform(board_origin + p + Vector2(0.055, 0.38) * s, 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, s * 0.38, Color("#24495e42"), true, -1.0, true)
	draw_circle(Vector2.LEFT * s * 0.025, s * 0.28, Color("#24495e40"), true, -1.0, true)
	draw_set_transform(board_origin)
	var is_selected := selected == piece and not locked
	if is_selected:
		draw_arc(p, s * 0.47, 0, TAU, 32, coat, s * 0.055, true)
	var height := bounce_scale if piece == bouncing_piece else 1.0
	if impact >= 0.0 and impact < SETTLE_SECONDS:
		var t := impact / SETTLE_SECONDS
		height = 1.0 - 0.20 * cos(t * TAU) * (1.0 - t)
	var extent := Vector2(s * 0.89, s * 0.94 * height)
	if mobile_portrait and board != null and (board.fixed_cells.is_empty() or board.extent == Vector2i(16, 16)):
		extent *= 1.12
	var sprite: Texture2D = PENGUINS[piece]
	if travel.x != 0.0:
		sprite = SIDE_PENGUINS[piece]
	elif travel.y != 0.0:
		sprite = SLIDING_PENGUINS[piece]
	elif is_selected:
		sprite = SELECTED_PENGUINS[piece]
	var origin := p - extent * 0.5 + Vector2(0, s * (1.0 - height) * 0.22)
	if mobile_portrait:
		origin.y -= s * (0.11 if is_selected else 0.055)
	if travel.x < 0.0:
		extent.x = -extent.x
	if travel.y > 0.0:
		extent.y = -extent.y
	if show_motion_blur and travel != Vector2.ZERO and motion_tuning.z > 0.0 and motion_speed > 0.0:
		var trail := minf(motion_progress, motion_speed * 0.033 * motion_tuning.z)
		var strength := minf(motion_speed / 35.0, 1.0) * motion_tuning.z
		for sample in range(24, 0, -1):
			var ratio := sample / 24.0
			var offset := _motion_position(motion_progress - trail * ratio, s) - p
			if offset.length() > s * 1.8:
				continue
			var alpha := 0.23 * strength * pow(1.0 - ratio, 1.4)
			draw_texture_rect(sprite, Rect2(origin + offset, extent), false, Color(1, 1, 1, alpha))
	if show_ice_spray and travel != Vector2.ZERO and motion_tuning.w > 0.0 and motion_speed > 0.0:
		_draw_ice_spray(board_origin, p, s, travel)
	if mobile_portrait:
		var shadow := origin + Vector2(0.045, 0.12 if is_selected else 0.085) * s
		draw_texture_rect(sprite, Rect2(shadow, extent), false, Color("#193853a6"))
	if clear_progress >= 0 and rainbow_edges.is_empty() and positions[piece] == goal_cell:
		sprite = SELECTED_PENGUINS[piece]
		origin.y -= s * 0.42 * sin(PI * clear_progress)
	elif glance != 0.0 and piece == (selected if selected >= 0 else maxi(goal_piece, 0)):
		var pivot := p + Vector2.DOWN * s * 0.38
		draw_set_transform(board_origin + pivot, glance)
		draw_texture_rect(sprite, Rect2(origin - pivot, extent), false)
		draw_set_transform(board_origin)
		return
	draw_texture_rect(sprite, Rect2(origin, extent), false)


func _draw_ice_spray(board_origin: Vector2, p: Vector2, side: float, travel: Vector2) -> void:
	var phase := fposmod(motion_progress / 3.0, 1.0)
	var frame := spray_frames[floori(phase * spray_frames.size())]
	var strength := motion_tuning.w * minf(motion_reference_speed / 30.0, 1.0)
	var scale_factor := ice_spray_scale * side / 55.0 * lerpf(0.60, 1.10, strength)
	draw_set_transform(board_origin + p - travel * side * 0.42, travel.angle())
	draw_texture_rect_region(ICE_SPRAY, Rect2(-spray_pivot * scale_factor, frame.size * scale_factor),
		frame, Color(1, 1, 1, strength))
	draw_set_transform(board_origin)


func _motion_position(progress: float, side: float) -> Vector2:
	var index := mini(floori(progress), motion_path.size() - 1)
	var next := mini(index + 1, motion_path.size() - 1)
	return _cell_center(motion_path[index], side).lerp(_cell_center(motion_path[next], side), progress - index)


func bounce_piece(piece: int) -> void:
	if bounce_tween and bounce_tween.is_valid():
		bounce_tween.kill()
	bouncing_piece = piece
	bounce_tween = create_tween()
	bounce_tween.tween_method(_set_bounce_scale, 0.80, 1.05, 0.085).set_ease(Tween.EASE_OUT)
	bounce_tween.tween_method(_set_bounce_scale, 1.05, 1.0, 0.075)


func _set_bounce_scale(value: float) -> void:
	bounce_scale = value
	queue_redraw()


func _draw_goal(p: Vector2, s: float, piece: int) -> void:
	var tint: Color = Color("#526284") if piece < 0 else COLORS[piece]
	if piece == 3:
		tint = YELLOW_EXIT
	var lip := Rect2(p - Vector2.ONE * s * 0.44, Vector2.ONE * s * 0.88)
	draw_rect(Rect2(lip.position + Vector2(0.03, 0.07) * s, lip.size), Color("#30526083"))
	draw_rect(lip, tint.darkened(0.08))
	draw_rect(lip.grow(-s * 0.10), YELLOW_EXIT_FACE if piece == 3 else tint.darkened(0.34))
	draw_line(lip.position, lip.position + Vector2.RIGHT * lip.size.x, tint.lightened(0.66), s * 0.055)
	draw_rect(Rect2(p - Vector2.ONE * s * 0.37, Vector2.ONE * s * 0.74), PAPER, false, s * 0.055)
	if goal_icon:
		draw_texture_rect(goal_icon, lip.grow(-s * 0.074), false)
	elif not rainbow_edges.is_empty():
		for band in 7:
			draw_arc(p, s * 0.28, TAU * band / 7.0, TAU * (band + 1) / 7.0,
					8, Color.from_hsv(band / 7.0, 0.8, 1.0), s * 0.13, true)
	elif piece < 0:
		for i in 4:
			draw_arc(p, s*0.19, PI/2*i, PI/2*(i+1), 8, COLORS[i].lightened(0.32), s*0.1, true)
	elif piece < 4:
		var frame_size := Vector2.ONE * GOAL_SUITS.get_height()
		var size := Vector2.ONE * s * 0.48
		draw_texture_rect_region(GOAL_SUITS, Rect2(p - size * 0.5, size),
				Rect2(Vector2.RIGHT * frame_size.x * piece, frame_size), PAPER)
	else:
		_mark(p, s*0.21, piece, PAPER)


# The same clock and tint pair the active exit with its eligible penguin(s).
func start_goal_beacon() -> void:
	clear_progress = -1.0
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


func _draw_exit_arrow(center: Vector2, side: float, piece: int) -> void:
	# Keep the arrow aligned with the tunnel's 96 × 96 viewBox.
	var arrow := PackedVector2Array([
		Vector2(48, 25), Vector2(70, 48), Vector2(57, 48), Vector2(57, 65),
		Vector2(39, 65), Vector2(39, 48), Vector2(26, 48),
	])
	for i in arrow.size():
		arrow[i] = center + (arrow[i] - Vector2(48, 48)) * side / 96.0
	draw_colored_polygon(arrow, PENGUIN_COATS[piece] if piece >= 0 else PAPER)
	arrow.append(arrow[0])
	draw_polyline(arrow, PAPER, side * 0.045, true)


func _sparkle(p: Vector2, radius: float, tint: Color, alpha: float) -> void:
	if radius < 0.6:
		return
	var points := PackedVector2Array()
	for i in 4:
		var axis := Vector2.UP.rotated(i * PI / 2.0)
		points.append(p + axis * radius)
		points.append(p + (axis - axis.orthogonal()) * radius * 0.29)
	draw_colored_polygon(points, Color(tint, alpha))
	points.append(points[0])
	draw_polyline(points, Color(tint.darkened(0.27), alpha), maxf(1.0, radius * 0.16), true)
	draw_circle(p, radius * 0.28, Color(PAPER, alpha), true, -1.0, true)


func _draw_beacon(p: Vector2, s: float) -> void:
	var t := beacon_progress
	if t >= 1.0:
		return
	var alpha := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.76, 1.0, t))
	var tint: Color = Color("#9567cb") if goal_piece < 0 else COLORS[goal_piece]
	var pulse := 0.5 - 0.5 * cos(TAU * 2.0 * t)
	var r := s * (0.54 + 0.09 * pulse)
	draw_circle(p, r, Color(PAPER, alpha), false, s * 0.15, true)
	draw_circle(p, r, Color(tint, alpha), false, s * 0.085, true)
	for i in 2:
		var glint := p + Vector2(0.8, -0.6) * r * (1 if i == 0 else -1)
		var size := lerpf(0.10, 0.22, pulse if i == 0 else 1.0 - pulse)
		_sparkle(glint, s * size * alpha, tint.lightened(0.35), alpha)


func _draw_arrival(center: Vector2, side: float) -> void:
	# Convert the penguin's eased jump back to elapsed time.
	var t := 1.0 - sqrt(1.0 - clear_progress)
	var tint := Color("#ffc52b") if perfect else Color("#38caff")
	var wave := minf(1.0, t / 0.58)
	if wave < 1.0:
		var radius := side * (0.42 + 0.82 * (1.0 - pow(1.0 - wave, 2)))
		draw_circle(center, radius, Color(tint, 1.0 - wave), false, side * 0.16, true)
		draw_circle(center, radius, Color(PAPER, 1.0 - wave), false, side * 0.065, true)
	var count := 12 if perfect else 8
	for i in count:
		var big := i % 2 == 0
		var u := clampf((t - (0.0 if big else 0.1)) / 0.9, 0.0, 1.0)
		var reach := 1.0 - pow(1.0 - u, 3)
		var ray := Vector2.UP.rotated(TAU * i / count + 0.24 * reach)
		var distance := (1.7 if perfect else 1.4) if big else 1.08
		var p := center + ray * side * lerpf(0.36, distance, reach)
		p.y += side * u * (u - 0.85)
		var size := side * (0.28 if big else 0.15) * sin(PI * pow(u, 0.7))
		_sparkle(p, size, tint if big else tint.lightened(0.55), 1.0 - smoothstep(0.6, 1.0, u))


func _draw_rainbow_burst(p: Vector2, s: float) -> void:
	var t := clear_progress
	var color := Color(PAPER, 1.0 - t)
	draw_arc(p, s * (0.45 + 1.65*t), 0, TAU, 48, color, maxf(1.0, s * (1.0-t)*0.15), true)
	for i in 12:
		var unit := Vector2.RIGHT.rotated(TAU*i/12.0)
		var dot := p + unit * s * (0.6 + t*(1.5 + 0.2*(i%3)))
		var tint := Color.from_hsv(i / 12.0, 0.8, 1.0, 1.0 - t)
		_mark(dot, s*(0.19 - t*0.14), 0, tint)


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


func _input(event: InputEvent) -> void:
	if locked or selected < 0 or not is_visible_in_tree() or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		if piece_bar != null and piece_bar.is_visible_in_tree() and piece_bar.get_global_rect().has_point(click.position):
			return
		var local := get_global_transform_with_canvas().affine_inverse() * click.position
		if not _board_rect().has_point(local):
			selected = -1


func _gui_input(event: InputEvent) -> void:
	if locked or board == null or not event is InputEventMouseButton:
		return
	var click := event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var rect := _board_rect()
	if not rect.has_point(click.position):
		return
	var local := click.position - rect.position
	var tile := Vector2i((local / (rect.size.x / board.extent.x)).floor())
	var cell := tile.y * 16 + tile.x
	if not choices.is_empty():
		for i in choices.size():
			if _choice_rect(i, rect.size).has_point(local):
				var dir := choices[i]
				choices.clear()
				route_pressed.emit(dir)
				queue_redraw()
				accept_event()
				return
	var piece := positions.find(cell)
	if (piece >= 0 and piece == selected) or (not board.fixed_cells.is_empty() and not board.fixed_cells.has(cell)):
		selected = -1
	elif not choices.is_empty():
		choices.clear()
		queue_redraw()
	elif piece >= 0:
		piece_pressed.emit(piece)
	else:
		var paths := _routes()
		for dir in paths:
			var path: PackedInt32Array = paths[dir]
			var hits_seal: bool = cell == board.seal and not board.seal_open and path[-1] + int(board.STEPS[dir]) == cell
			if path.has(cell) or hits_seal:
				choices.append(dir)
		if choices.size() == 1:
			var dir := choices[0]
			choices.clear()
			route_pressed.emit(dir)
		queue_redraw()
	accept_event()


func drop_penguins(duration := 0.4) -> void:
	fall_seconds = duration
	landing_time = 0.0
	queue_redraw()
	var total := duration + (positions.size() - 1) * LANDING_INTERVAL + SETTLE_SECONDS
	var tween := create_tween()
	tween.tween_method(func(time: float):
		landing_time = time
		queue_redraw()
	, 0.0, total, total)
	for piece in positions.size():
		if positions[piece] >= 0:
			tween.parallel().tween_callback(penguin_landed.emit).set_delay(duration + piece * LANDING_INTERVAL)
	await tween.finished
	landing_time = -1.0
	queue_redraw()


func drop_board() -> void:
	var extent := Vector2(board.extent) if board != null else Vector2(16, 16)
	drop_diagonals = maxf(1.0, extent.x + extent.y - 2.0)
	dust_left = Vector2(0, extent.y)
	dust_right = extent
	if board != null and not board.fixed_cells.is_empty():
		dust_left = Vector2(extent.x, 0)
		dust_right = Vector2.ZERO
		for cell: int in board.fixed_cells:
			var edge := _grid(cell) + Vector2.DOWN
			if edge.x < dust_left.x or (edge.x == dust_left.x and edge.y > dust_left.y):
				dust_left = edge
			edge.x += 1.0
			if edge.x > dust_right.x or (edge.x == dust_right.x and edge.y > dust_right.y):
				dust_right = edge
	if dust_tween:
		dust_tween.kill()
	dust_time = -1.0
	var contact_delay := (dust_left.x + dust_left.y - 1.0) / drop_diagonals * DIAGONAL_DELAY
	dust_tween = create_tween()
	dust_tween.tween_interval((CONTACT + contact_delay) * DROP_SECONDS)
	dust_tween.tween_method(_set_dust_time, 0.0, LANDING_DUST_SECONDS, LANDING_DUST_SECONDS)
	drop_progress = 0
	queue_redraw()
	var tween := create_tween()
	tween.tween_method(_set_drop_progress, 0.0, 1.0, DROP_SECONDS)
	await tween.finished


func prepare_slide(piece: int, route: PackedInt32Array) -> void:
	moving_piece = piece
	motion_path = PackedInt32Array([positions[piece]])
	motion_path.append_array(route)
	motion_progress = 0.0
	motion_speed = 0.0
	motion_reference_speed = 0.0
	motion_duration = clampf(route.size() * 0.032, 0.14, 0.48)


func animate_move(piece: int, route: PackedInt32Array) -> void:
	if route.is_empty():
		return
	prepare_slide(piece, route)
	var tween := create_tween().set_speed_scale(slide_speed)
	tween.tween_method(set_slide_frame.bind(motion_tuning.x, motion_tuning.y, slide_speed),
		0.0, 1.0, motion_duration)
	await tween.finished
	moving_piece = -1
	motion_speed = 0.0
	motion_reference_speed = 0.0
	queue_redraw()


func celebrate(duration := 0.54, shortest := false) -> void:
	perfect = shortest
	stop_goal_beacon()
	clear_progress = 0.0
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_clear_progress, 0.0, 1.0, duration)
	await tween.finished
	# Keep the chick on its carrier and the gate empty behind the result panel.
	if goal_icon != CHICK and goal_icon != EXIT_GATE:
		clear_progress = -1.0
	queue_redraw()


func _set_dust_time(value: float) -> void:
	dust_time = value
	queue_redraw()


func _set_drop_progress(value: float) -> void:
	drop_progress = value
	queue_redraw()


# Integrate the velocity ramps so the slide covers exactly one route.
static func slide_profile(time: float, acceleration: float, braking: float) -> Vector2:
	var area := 1.0 - (acceleration + braking) * 0.5
	if time < acceleration:
		var speed := time / acceleration
		return Vector2(time * speed * 0.5 / area, speed / area)
	var remaining := 1.0 - time
	if remaining < braking:
		var speed := remaining / braking
		return Vector2(1.0 - remaining * speed * 0.5 / area, speed / area)
	return Vector2((time - acceleration * 0.5) / area, 1.0 / area)


func set_slide_frame(time: float, acceleration: float, braking: float, speed_scale: float) -> void:
	var profile := slide_profile(time, acceleration, braking)
	var steps := motion_path.size() - 1
	motion_progress = profile.x * steps
	motion_reference_speed = profile.y * steps / motion_duration
	motion_speed = motion_reference_speed * speed_scale
	queue_redraw()


func _set_clear_progress(value: float) -> void:
	clear_progress = value
	queue_redraw()
