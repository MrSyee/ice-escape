extends TextureRect

signal closed
signal slide
signal success

const Board = preload("res://scripts/board.gd")
const View = preload("res://scripts/board_view.gd")
const Solver = preload("res://scripts/solver.gd")
const CRATE = preload("res://assets/ui/fish-crate.svg")
const START := 4 * Board.SIZE + 1
const FISH := Board.SIZE + 2
const FRIEND_DIRS := [1, 2, 1, 0]
const FRIEND_PROMPTS := ["초록 펭귄을 오른쪽 벽까지!", "아래로 쭉 내려가자!", "친구 옆에 멈춰 줘!", "이제 위로 올라가자!"]
const EXIT := 3 * Board.SIZE + 3
enum Lesson { SLIDE, FOOD, FRIEND, TUNNEL, DONE }
const TITLES := ["빙판 위에서 이동하기", "상자 위에 멈추기", "친구와 물고기 찾기", "눈 터널로 탈출하기", "첫 탈출 성공!"]
const RULES := [
	"펭귄을 누르고 가고 싶은 길을 누르세요.\n벽에 닿을 때까지 미끄러져요.",
	"상자 위에 멈추면\n물고기를 챙길 수 있어요.",
	"친구 옆에서 방향을 바꿔\nㄱ자 벽 안의 상자를 챙겨 보세요.",
	"빨간 펭귄을 눈 터널로 보내세요.\n두 펭귄을 자유롭게 움직여 보세요.",
	"이제 모험을 떠날 준비가 됐어요!",
]
const BUTTONS := ["해 볼게요!", "알겠어요!", "같이 해 볼게요!", "출발!", "개발자 모드로"]

@onready var ice: View = $Ice
@onready var sample: View = %Sample
var lesson := Lesson.SLIDE
var history: Array[PackedInt32Array] = []
var last_selected := -2
var idle := 0.0
var elapsed := 0.0
var area: Rect2


func _ready() -> void:
	ice.board = Board.new(["......", "......", "......", "......", "......", "......"])
	ice.board.add_wall(5 * Board.SIZE + 3, 1)
	ice.board.add_wall(FISH, 0)
	ice.board.add_wall(FISH, 1)
	ice.board.add_wall(EXIT, 0)
	ice.board.add_wall(EXIT, 1)
	ice.slide_speed = 0.44
	ice.goal_piece = 0
	ice.locked = true
	ice.piece_pressed.connect(_select)
	$Ice/Spotlight.draw.connect(_spotlight)
	ice.route_pressed.connect(_move)
	sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sample.goal_piece = 0
	sample.set_process_input(false)
	$Actions.hide()
	$Speech.hide()
	$Actions/Undo.pressed.connect(_undo)
	$Actions/Hint.pressed.connect(_hint)
	$Skip.pressed.connect(closed.emit)
	%Confirm.pressed.connect(_confirm)
	for state in ["normal", "hover"]:
		%Confirm.add_theme_stylebox_override(state, get_parent().get_node("%AdventureMode").get_theme_stylebox(state))
	_land()


func fit_area(bounds: Rect2) -> void:
	area = bounds
	$Skip.size = Vector2(112, 44)
	$Skip.position = Vector2(area.end.x - 112, area.position.y)
	var space := area.grow_side(SIDE_TOP, -52)
	var wide := space.size.x > space.size.y + 340
	var side := minf(space.size.y, space.size.x - 340) if wide else minf(space.size.x, space.size.y - 158)
	var center := space.get_center()
	if wide:
		ice.position = Vector2(center.x - (side + 340) / 2, center.y - side / 2)
		center.x += side / 2 + 10
	else:
		ice.position = center - Vector2(side / 2, side / 2 - 14)
	ice.size = Vector2.ONE * side
	$Speech.size = Vector2(320, 86)
	$Speech.position = Vector2(center.x - 160, center.y - 78 if wide else ice.position.y - 102)
	$Actions.size = Vector2(312, 50)
	$Actions.position = Vector2(center.x - 156, center.y + 26 if wide else ice.position.y + side + 12)
	var card := $Dim/Card as PanelContainer
	card.size = Vector2(364, card.get_combined_minimum_size().y)
	card.position = (space.get_center() - card.size / 2).round()


func _land() -> void:
	var red := TextureRect.new()
	red.texture = View.PENGUINS[0]
	red.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ice.add_child(red)
	var fall := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_method(func(t: float):
		var rect := ice._board_rect()
		var side := rect.size.x / 6
		red.size = Vector2.ONE * side
		red.position = rect.position + Vector2(side, 4 * side) - Vector2.DOWN * size.y * (1.0 - t)
	, 0.0, 1.0, 0.6)
	await fall.finished
	red.queue_free()
	ice.positions = PackedInt32Array([START])
	ice.bounce_piece(0)
	ice.dust_left = Vector2(1, 5)
	ice.dust_right = Vector2(2, 5)
	create_tween().tween_method(ice._set_dust_time, 0.0, View.LANDING_DUST_SECONDS, View.LANDING_DUST_SECONDS)
	await get_tree().create_timer(0.85).timeout
	_explain()


func _explain() -> void:
	ice.locked = true
	$Hand.hide()
	$Speech.hide()
	$Actions.hide()
	$Dim.show()
	%Step.text = "빙판 첫걸음   %d / %d" % [lesson + 1, Lesson.DONE] if lesson != Lesson.DONE else "빙판 첫걸음"
	%Heading.text = TITLES[lesson]
	%Explanation.text = RULES[lesson]
	%Confirm.text = BUTTONS[lesson]
	%Confirm.grab_focus()
	$Skip.visible = lesson != Lesson.DONE
	%Example.visible = lesson != Lesson.DONE
	%Caption.visible = %Example.visible
	elapsed = 0
	if %Example.visible:
		var half := 104 if lesson == Lesson.FRIEND else 152
		sample.offset_left = -half
		sample.offset_top = -half
		sample.offset_right = half
		sample.offset_bottom = half
		if lesson == Lesson.FRIEND:
			sample.board = Board.new([".....", ".....", "....."])
			sample.board.add_wall(FISH, 0)
			sample.board.add_wall(FISH, 1)
			sample.board.add_wall(2 * Board.SIZE + 3, 1)
		else:
			sample.board = Board.new([".....", "....."])
			sample.board.add_wall(0, 2)
		sample.goal_cell = [-1, 4, FISH, 4][lesson]
		sample.goal_icon = View.EXIT_GATE if lesson == Lesson.TUNNEL else CRATE
		%Caption.add_theme_color_override("font_color", Color("#147366"))
		_preview()
	fit_area(area)


func _preview() -> void:
	var t := fmod(elapsed, 2.7)
	var friend := lesson == Lesson.FRIEND
	var step := int(elapsed / 2.7) % FRIEND_DIRS.size()
	var piece := 1 if friend and step == 0 else 0
	sample.positions = PackedInt32Array([0])
	if friend:
		sample.positions = PackedInt32Array([[0, 33], [0, 35], [32, 35], [34, 35]][step])
	var direction: int = FRIEND_DIRS[step] if friend else 1
	var path: PackedInt32Array = sample.board.trace(sample.positions, piece, direction)
	sample.selected = -1
	sample.moving_piece = -1
	$Hand.hide()
	if t < 1.15:
		if t > 0.55:
			sample.selected = piece
		_point(sample, sample.positions[piece] if t < 0.55 else path[-1])
	elif t < 1.8:
		sample.prepare_slide(piece, path)
		sample.set_slide_frame((t - 1.15) / 0.65, 0.3, 0.32, 0.22)
	else:
		sample.positions[piece] = path[-1]
		if lesson == Lesson.TUNNEL:
			sample.clear_progress = minf(1, (t - 1.8) / 0.6)
	%Caption.text = ["길을 누르면 벽까지 쭉!", "상자 위에 멈춰요",
		FRIEND_PROMPTS[step], "터널 안으로 쏙!"][lesson]


func _confirm() -> void:
	if lesson == Lesson.DONE:
		closed.emit()
		return
	$Dim.hide()
	$Hand.hide()
	$Speech.show()
	$Actions.visible = lesson != Lesson.SLIDE
	ice.selected = -1
	history.clear()
	_resume()


func _resume() -> void:
	ice.locked = false
	idle = 0
	$Actions/Hint.modulate = Color.WHITE
	$Actions/Undo.disabled = history.is_empty()
	$Actions/Hint.disabled = false
	%Message.text = ["나를 눌러 줘!", "물고기 상자 위에\n나를 멈춰 줘!", "", "나를 눈 터널로 보내 줘!"][lesson]
	if lesson == Lesson.FRIEND and history.is_empty():
		ice.stop_goal_beacon()
	elif lesson != Lesson.SLIDE:
		ice.start_goal_beacon()


func _spotlight() -> void:
	var rect := ice._board_rect()
	var tile := rect.size.x / 6
	var focus := Rect2(rect.position + Vector2(tile, tile * 4), Vector2(tile * (1 if ice.selected < 0 else 5), tile))
	for part in [Rect2(rect.position, Vector2(rect.size.x, tile * 4)),
			Rect2(rect.position.x, focus.end.y, rect.size.x, tile),
			Rect2(rect.position.x, focus.position.y, tile, tile),
			Rect2(focus.end.x, focus.position.y, rect.end.x - focus.end.x, tile)]:
		$Ice/Spotlight.draw_rect(part, Color("#102f4e99"))


func _point(view: View, cell: int) -> void:
	var rect := view._board_rect()
	var center := rect.position + view._cell_center(cell, rect.size.x / view.board.extent.x)
	var bottom: bool = cell / Board.SIZE == view.board.extent.y - 1
	$Hand.flip_v = bottom
	var dy := 4 + 6 * sin(elapsed * 10)
	$Hand.global_position = view.global_position + center + Vector2(-13, -$Hand.size.y - dy if bottom else dy)
	$Hand.show()


func _process(delta: float) -> void:
	elapsed += delta
	if $Dim.visible:
		if lesson != Lesson.DONE:
			_preview()
		return
	if ice.locked:
		return
	idle += delta
	if lesson == Lesson.SLIDE:
		if last_selected != ice.selected:
			last_selected = ice.selected
			$Ice/Spotlight.show()
			$Ice/Spotlight.queue_redraw()
			%Message.text = "나를 눌러 줘!" if ice.selected < 0 else "오른쪽 길을 눌러 줘!"
		_point(ice, START if ice.selected < 0 else START + 2)
	elif lesson == Lesson.FRIEND and idle < 10:
		var step := history.size()
		var piece := 1 if step == 0 else 0
		if ice.selected != piece:
			%Message.text = "초록 펭귄을 눌러 줘!" if step == 0 else "이제 나를 눌러 줘!"
			_point(ice, ice.positions[piece])
		else:
			%Message.text = FRIEND_PROMPTS[step]
			_point(ice, ice.board.trace(ice.positions, piece, FRIEND_DIRS[step])[-1])
	elif idle >= 10:
		$Hand.hide()
		%Message.text = "막히면 힌트를 눌러 봐!\n한 수를 대신 움직여 줄게."
		$Actions/Hint.modulate = Color.WHITE.lerp(Color("#ffcd64"), 0.5 + 0.5 * sin(elapsed * 5))


func _select(piece: int) -> void:
	ice.selected = piece
	ice.bounce_piece(piece)
	_resume()


func _undo() -> void:
	if ice.locked or history.is_empty():
		return
	ice.positions = history.pop_back()
	ice.selected = -1
	_resume()


func _hint() -> void:
	if ice.locked:
		return
	if lesson == Lesson.FRIEND:
		_select(1 if history.is_empty() else 0)
		_move(FRIEND_DIRS[history.size()])
		return
	var result := Solver.new().solve(ice.board, ice.positions, ice.goal_cell, 0)
	if result.status == "solved":
		_select(result.solution[0] >> 2)
		_move(result.solution[0] % 4)


func _move(direction: int) -> void:
	if ice.locked or (lesson == Lesson.SLIDE and direction != 1):
		return
	var piece := ice.selected
	if piece < 0:
		return
	if lesson == Lesson.FRIEND:
		if piece != (1 if history.is_empty() else 0) or direction != FRIEND_DIRS[history.size()]:
			return
	var path: PackedInt32Array = ice.board.trace(ice.positions, piece, direction)
	if path.is_empty():
		return
	ice.locked = true
	$Hand.hide()
	$Actions/Undo.disabled = true
	$Actions/Hint.disabled = true
	$Actions/Hint.modulate = Color.WHITE
	$Ice/Spotlight.hide()
	history.append(ice.positions.duplicate())
	slide.emit()
	await ice.animate_move(piece, path)
	ice.positions[piece] = path[-1]
	ice.selected = -1 if lesson == Lesson.FRIEND and piece == 1 else piece
	ice.bounce_piece(piece)
	if lesson != Lesson.SLIDE and ice.positions[0] != ice.goal_cell:
		_resume()
		if history.size() >= 4:
			%Message.text = "한 수 전으로 가려면\n되돌리기를 눌러 봐!"
		return
	success.emit()
	%Message.text = ["잘했어!", "상자를 챙겼어!", "친구 덕분에 챙겼어!", "탈출 성공!"][lesson]
	$Actions.hide()
	if lesson != Lesson.SLIDE:
		await ice.celebrate(0.65)
	else:
		await get_tree().create_timer(0.65).timeout
	lesson += 1
	if lesson == Lesson.FOOD:
		ice.goal_cell = 0
		ice.goal_icon = CRATE
	elif lesson == Lesson.FRIEND:
		ice.positions.append(5 * Board.SIZE + 1)
		ice.goal_cell = FISH
		ice.goal_icon = CRATE
	elif lesson == Lesson.TUNNEL:
		ice.goal_cell = EXIT
		ice.goal_icon = View.EXIT_GATE
	ice.queue_redraw()
	_explain()
