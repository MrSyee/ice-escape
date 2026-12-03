extends VBoxContainer

signal open_requested(key: int)
signal back_requested
const Catalog = preload("res://scripts/map_catalog.gd")
const PAGE_SIZE := 40

var favorites: Dictionary[int, bool] = {}
var matches := PackedInt32Array()
var page := 0

func _ready() -> void:
	Catalog.load_index()
	%Tier.add_item("모든 단계 · 연구판 포함", 0)
	for i in range(1, 6):
		%Tier.add_item(Catalog.Rank.NAMES[i], i)
	%Shape.add_item("모든 모양")
	for i in Catalog.Rank.CLASSIC + 1:
		%Shape.add_item(Catalog.shape_name(i))
	%Span.add_item("모든 크기")
	for span in range(4, 17):
		%Span.add_item("긴 변 %d칸" % span, span)
	%WallFilter.add_item("모든 벽 수")
	var counts := Catalog.COUNTS.duplicate()
	counts.append(5)
	for key in Catalog.Rank.pools[4]:
		var count := Catalog.wall_count(Catalog.parts(key).w)
		if not counts.has(count):
			counts.append(count)
	counts.sort()
	for count: int in counts:
		%WallFilter.add_item("벽 %d면" % count, count + 1)
	%Depth.add_item("모든 최단 수")
	var depths := {}
	for steps: int in Catalog.minima.values():
		if steps > 0:
			depths[steps] = true
	var ordered := depths.keys()
	ordered.sort()
	for steps: int in ordered:
		%Depth.add_item("최단 %d수" % steps, steps)
	_add_range(%Span, "긴 변 6~8칸", 6, 8)
	_add_range(%Span, "긴 변 8~10칸", 8, 10)
	_add_range(%WallFilter, "벽 0~2면", 0, 2)
	_add_range(%Depth, "최단 1~3수", 1, 3)
	_add_range(%Depth, "최단 4~6수", 4, 6)
	for filter in [%Tier, %Shape, %Span, %WallFilter, %Depth]:
		filter.item_selected.connect(func(_index: int): refresh())
	%OnlyPicks.toggled.connect(func(_on: bool): refresh())
	%Next.pressed.connect(_turn_page.bind(1))
	%Prev.pressed.connect(_turn_page.bind(-1))
	%Open.pressed.connect(open_selected)
	%Results.item_activated.connect(func(_index: int): open_selected())
	%BrowserBack.pressed.connect(func(): back_requested.emit())

func _add_range(filter: OptionButton, caption: String, low: int, high: int) -> void:
	filter.add_item(caption, 100 + filter.item_count)
	filter.set_item_metadata(filter.item_count - 1, Vector2i(low, high))


func _bounds(filter: OptionButton, offset := 0) -> Vector2i:
	if filter.selected == 0:
		return Vector2i(0, 1000)
	var bounds = filter.get_item_metadata(filter.selected)
	if bounds is Vector2i:
		return bounds
	var value := filter.get_selected_id() + offset
	return Vector2i(value, value)


func refresh() -> void:
	matches.clear()
	var tier: int = %Tier.get_selected_id()
	var shape: int = %Shape.selected - 1
	var span := _bounds(%Span)
	var walls := _bounds(%WallFilter, -1)
	var depth := _bounds(%Depth)
	for key: int in Catalog.minima:
		if tier > 0 and Catalog.Rank.grades.get(key, 0) != tier:
			continue
		var minimum := Catalog.minima[key]
		if minimum < maxi(1, depth.x) or minimum > depth.y:
			continue
		if %OnlyPicks.button_pressed and not favorites.has(key):
			continue
		var p := Catalog.parts(key)
		var count := Catalog.wall_count(p.w)
		if (shape < 0 or shape == p.x) and p.y >= span.x and p.y <= span.y and count >= walls.x and count <= walls.y:
			matches.append(key)
	page = 0
	show_page()

func _turn_page(direction: int) -> void:
	page += direction
	show_page()


func show_page() -> void:
	%Results.clear()
	var offset := page * PAGE_SIZE
	for i in range(offset, mini(offset + PAGE_SIZE, matches.size())):
		var key := matches[i]
		var mark := "★ " if favorites.has(key) else ""
		%Results.add_item("%s%s · %d수" % [mark, Catalog.title(key), Catalog.minima[key]])
	if not matches.is_empty():
		%Results.select(0)
	%Matches.text = "조건에 맞는 판 %d개" % matches.size()
	%Page.text = "%d / %d" % [page + 1, maxi(1, ceili(matches.size() / float(PAGE_SIZE)))]
	%Prev.disabled = page == 0
	%Next.disabled = offset + PAGE_SIZE >= matches.size()
	%Open.disabled = matches.is_empty()

func open_selected() -> void:
	var selection: PackedInt32Array = %Results.get_selected_items()
	if not selection.is_empty():
		open_requested.emit(matches[page * PAGE_SIZE + selection[0]])
