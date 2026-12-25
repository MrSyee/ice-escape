extends "res://scripts/village_walk.gd"

signal adventure
signal modes
signal changed

# Name, price, atlas cell, display size.
const ITEMS := [
	["눈사람", 10, 6, Vector2(59, 66)],
	["별등", 15, 8, Vector2(54, 68)],
	["단풍나무", 20, 2, Vector2(98, 110)],
	["벤치", 25, 3, Vector2(93, 60)],
	["전나무", 30, 0, Vector2(107, 130)],
]
var scores: Array = []
var port_scores: Array = []
var placed: Dictionary = {}
var new_friends := 0
var shopping := false
var choice := -1
var notice := ""
var countdown := 0.0


func fish() -> int:
	var balance := (scores.size() + port_scores.size()) * 10
	for i in placed:
		balance -= ITEMS[i][1]
	return balance


func refresh() -> void:
	_release()
	for layer in scenery.layers.duplicate():
		if layer.kind == "decoration":
			scenery.layers.erase(layer)
	for i in placed:
		scenery._add(scenery.props, ITEMS[i][2], placed[i], ITEMS[i][3], Vector2.ZERO, "decoration")
	for i in 3:
		if scores.size() >= [1, 5, 10][i] and new_friends == i:
			_add_resident(DOORS[0][i] + Vector2(0, 65), 3 if i == 0 else i)
			new_friends += 1
	show()


func message(value: String) -> void:
	notice = value
	countdown = bob + 2.3


func place(point: Vector2) -> void:
	if choice < 0 or (not placed.has(choice) and fish() < ITEMS[choice][1]):
		return
	if not walkable(point) or point.distance_to(hero) < 30 or Geometry2D.is_point_in_polygon(point, scenery.pond):
		message("비어 있는 눈밭을 눌러 주세요")
		return
	for layer in scenery.layers:
		if layer.kind != "decoration" and layer.rect.grow(-6).has_point(point):
			message("건물과 나무에서 조금 떨어뜨려 주세요")
			return
	for other in placed:
		if other != choice and point.distance_to(placed[other]) < 51:
			message("장식 사이에 간격을 두세요")
			return
	placed[choice] = point
	message(ITEMS[choice][0] + " 배치 완료!")
	choice = -1
	shopping = false
	refresh()
	changed.emit()


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)) and event.pressed:
		var p: Vector2 = event.position
		if p.y > size.y - 91:
			if shopping:
				var i := clampi(int(p.x / size.x * ITEMS.size()), 0, ITEMS.size()-1)
				if placed.has(i) or fish() >= ITEMS[i][1]:
					choice = i
					countdown = 0
				else:
					message("물고기 %d마리가 더 필요해요" % (ITEMS[i][1] - fish()))
			elif p.x < size.x * 0.27:
				shopping = true
				countdown = 0
			elif p.x > size.x * 0.73:
				_release()
				modes.emit()
			else:
				_release()
				adventure.emit()
			accept_event()
			return
		if shopping and p.y < 86 and p.x > size.x - 125:
			shopping = false
			choice = -1
			countdown = 0
			return
		if choice >= 0 and p.y > 92 and p.distance_to(_pad()) > 86:
			place(world_transform().affine_inverse() * p)
			accept_event()
			return
	super(event)


func _pad() -> Vector2:
	return Vector2(90, size.y - 178)


func _draw_hud() -> void:
	_draw_pad()
	var middle := size.x / 2
	_pill(Vector2(82,40), 138, 46, INK, "      물고기  %d" % fish(), 18, PAPER)
	draw_texture_rect_region(scenery.props, Rect2(23,30,33,20), Rect2(520,870,234,139))
	if shopping:
		_pill(Vector2(size.x-64,40), 96, 46, INK, "닫기", 19, PAPER)
		var width := size.x / ITEMS.size()
		for i in ITEMS.size():
			var x := (i + 0.5) * width
			var item: Array = ITEMS[i]
			var box := StyleBoxFlat.new()
			box.bg_color = Color("#ffe198") if choice == i else PAPER
			box.set_corner_radius_all(16)
			draw_style_box(box, Rect2(x-width/2+2,size.y-91,width-4,86))
			var src := Scenery.cell_rect(Scenery.WINTER_PROPS[item[2]])
			draw_texture_rect_region(scenery.winter, Rect2(x-21,size.y-89,42,42),src)
			var price := "옮기기" if placed.has(i) else "%d마리" % item[1]
			draw_multiline_string(FONT, Vector2(x-width/2,size.y-31), item[0]+"\n"+price, HORIZONTAL_ALIGNMENT_CENTER, width, 15, -1, INK)
		var tip: String = "장식을 골라 주세요" if choice < 0 else ITEMS[choice][0] + " 놓을 눈밭을 눌러 주세요"
		if countdown <= bob:
			_pill(Vector2(middle,100), 304, 38, INK, tip, 17, PAPER)
	else:
		var progress := "눈꽃 마을   %d / 10" % scores.size()
		if scores.size() == 10:
			progress = "노을 포구   %d / 10" % port_scores.size()
		_pill(Vector2(size.x-100,40), 175, 46, PAPER, progress, 18, INK)
		_pill(Vector2(size.x*0.135,size.y-48), size.x*0.24, 58, PAPER, "꾸미기", 20, INK)
		_pill(Vector2(size.x*0.865,size.y-48), size.x*0.24, 58, PAPER, "모드", 20, INK)
		_pill(Vector2(middle,size.y-45), size.x*0.43, 68, Color("#c8464e"), "", 22, PAPER)
		_pill(Vector2(middle,size.y-50), size.x*0.43, 68, Color("#ff615e"), "모험  ▸", 27, Color.WHITE)
	if countdown > bob:
		_pill(Vector2(middle,100), 340, 40, INK, notice, 17, PAPER)
