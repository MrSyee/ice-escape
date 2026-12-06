extends ColorRect

signal closed

const Board = preload("res://scripts/board.gd")
const View = preload("res://scripts/board_view.gd")

@onready var ice: View = %DemoIce
@onready var sliders: Array[HSlider] = [%Acceleration, %Braking, %Blur, %IceSpray]
@onready var values: Array[Label] = [%AccelerationValue, %BrakingValue, %BlurValue, %IceSprayValue]


func _ready() -> void:
	ice.board = Board.new([".........", ".........", ".........", ".........",
		".........", ".........", "........."])
	ice.positions = PackedInt32Array([48])
	ice.locked = true
	for slider in sliders:
		slider.value_changed.connect(_update_tuning)
	%DemoBack.pressed.connect(func(): closed.emit())
	%PlayHorizontal.pressed.connect(_play.bind(true))
	%PlayVertical.pressed.connect(_play.bind(false))
	%ResetMotion.pressed.connect(set_tuning.bind(View.DEFAULT_MOTION_TUNING))
	%PlayHorizontal.grab_focus()


func fit_area(area: Rect2) -> void:
	var landscape := area.size.x > area.size.y
	%Body.vertical = not landscape
	var width := minf(1080.0 if landscape else 720.0, area.size.x)
	%DemoContent.position = Vector2(area.get_center().x - width * 0.5, area.position.y)
	%DemoContent.size = Vector2(width, area.size.y)


func set_tuning(tuning: Vector4) -> void:
	for i in sliders.size():
		sliders[i].set_value_no_signal(tuning[i] * 100.0)
	_update_tuning(0.0)


func _update_tuning(_value: float) -> void:
	var tuning := Vector4.ZERO
	for i in sliders.size():
		values[i].text = "%d%%" % int(sliders[i].value)
		tuning[i] = sliders[i].value / 100.0
	ice.motion_tuning = tuning


func _play(horizontal: bool) -> void:
	if ice.moving_piece >= 0:
		return
	var direction := 1 if horizontal else 0
	var start := 48 if horizontal else 100
	var finish := 56 if horizontal else 4
	if ice.positions[0] == finish:
		start = finish
		direction = (direction + 2) % 4
	ice.positions[0] = start
	var route: PackedInt32Array = ice.board.trace(ice.positions, 0, direction)
	await ice.animate_move(0, route)
	ice.positions[0] = route[-1]
	ice.queue_redraw()
