extends SceneTree

# Use the real draw methods and layout data, without loading or saving a player's village.
const OUT := "res://tmp/art-review/"
const WINTER := ["우체국", "풍차", "시계탑", "전나무", "단풍나무", "별등", "벤치", "눈사람", "우편함"]
const SIZES := [Vector2i(480,800), Vector2i(480,1040), Vector2i(800,480), Vector2i(1068,800)]
const GAP := 6.0
var issues := PackedStringArray()
var checks := PackedStringArray()
var gallery := ""
var viewport := SubViewport.new()
var home := ReviewHome.new()
var map := ReviewMap.new()


class ReviewMap extends "res://scripts/adventure_map.gd":
	var warnings := {}

	func _draw_sprite(sheet: Texture2D, index: int, dest: Rect2, src: Rect2) -> void:
		super(sheet, index, dest, src)
		var scale_xy := dest.size / src.size
		if maxf(scale_xy.x,scale_xy.y) / minf(scale_xy.x,scale_xy.y) > 1.05:
			warnings["지도 · %s · %s → %s" % [WINTER[index],src.size,dest.size]] = true


	func _label(title: String, center: Vector2, width: float, font_size: int, ink := INK) -> void:
		super(title, center, width, font_size, ink)
		if FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			warnings["지도 · 글자 넘침 · " + title] = true


class ReviewHome extends "res://scripts/adventure_home.gd":
	var labels := {}
	var pose_sheet := false

	func _draw() -> void:
		if not pose_sheet:
			super()
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color("#e4f6ff"))
		for i in COATS.size():
			var feet := Vector2(48 + 96*i, 90)
			_draw_actor(feet, i, 1.2, 0, false, false)
			for j in 4:
				_draw_actor(feet + Vector2(0,98*(j+1)), i, 1.2, PI*(0.5+j), true, false, false, -1 if j < 2 else 1)
			for j in 3:
				_draw_actor(feet + Vector2(0,98*(j+5)), i, 1.2, PI*(0.5+j), j < 2, true)


	func _draw_hud() -> void:
		labels.clear()
		super()

	func _pill(center: Vector2, width: float, height: float, color: Color, title: String, font_size: int, tint: Color) -> void:
		super(center, width, height, color, title, font_size, tint)
		if title.is_empty():
			return
		var extent := Vector2(width, height)
		var rect := Rect2(center - extent / 2, extent)
		var text_size := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		labels[title] = {"rect": rect, "size": text_size}


func _initialize() -> void:
	run.call_deferred()



func check_layers() -> void:
	var seen := {}
	for item in home.scenery.layers:
		var src: Rect2 = item.src
		var dest: Rect2 = item.rect
		var atlas: Texture2D = item.texture
		var key := str([atlas.get_instance_id(), src, dest.size])
		if seen.has(key):
			continue
		seen[key] = true
		var name := str(item.kind)
		if atlas == home.scenery.winter:
			var cell := int(src.position.y / 418) * 3 + int(src.position.x / 418)
			if cell < WINTER.size():
				name = ("꾸미기 " if item.kind == "decoration" else "마을 ") + WINTER[cell]
		if not Rect2(Vector2.ZERO, atlas.get_size()).encloses(src) or not src.has_area() or not dest.has_area():
			issues.append("%s · 원본 영역 오류 %s" % [name,src])
			continue
		var scale := dest.size / src.size
		var ratio := maxf(scale.x,scale.y) / minf(scale.x,scale.y)
		if ratio > 1.05:
			issues.append("%s · %s → %s · %s %.2f배" % [name, src.size, dest.size, "세로" if scale.y > scale.x else "가로", ratio])


func check_hud() -> void:
	var screen := Rect2(Vector2.ZERO, viewport.size)
	var previous := {"재화":home.BALANCE}
	var parts := [home.ICON,home.FISH_NAME,home.COUNT]
	var title_text := ["", "물고기", str(home.fish())]
	for i in parts.size():
		var area: Rect2 = parts[i]
		var extent: Vector2 = home.FONT.get_string_size(title_text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		if not screen.encloses(home.BALANCE) or not home.BALANCE.encloses(area) or extent.x > area.size.x or extent.y > area.size.y:
			issues.append("재화 %d · 아이콘 또는 글자가 영역을 벗어남" % home.fish())
		if i and area.position.x - parts[i-1].end.x < GAP:
			issues.append("재화 %d · %s 앞 간격 부족" % [home.fish(),title_text[i]])
	for title: String in home.labels:
		var info: Dictionary = home.labels[title]
		var rect: Rect2 = info.rect
		if not screen.encloses(rect) or info.size.x > rect.size.x - 2*GAP or info.size.y > rect.size.y:
			issues.append("%s · %s 영역 또는 글자 넘침" % [viewport.size,title])
		for other in previous:
			if rect.intersects(previous[other]):
				issues.append("%s · %s / %s 겹침" % [viewport.size,title,other])
		previous[title] = rect


func capture(id: String, title: String) -> void:
	home.queue_redraw()
	map.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image.save_png(OUT + id + ".png") != OK:
		issues.append(id + " 캡처 저장 실패")
		return
	if home.visible:
		check_hud()
	gallery += "<figure><figcaption>%s · %s</figcaption><a href='%s.png'><img src='%s.png'></a></figure>" % [title,viewport.size,id,id]


func run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("화면을 캡처하려면 --headless 없이 실행해 주세요.")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	viewport.size = SIZES[0]
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	home.name = "Home"
	home.home_mode = true
	viewport.add_child(home)
	home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	home.set_process(false)
	home.scores = [3,3,3,3,3,3,3,3,3,3]
	home.friends = 4
	home.refresh()
	map.hide()
	viewport.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.set_process(false)
	home.hide()
	map.open([],false,false,false)
	await capture("first","모험 시작")
	map.open([],false,true,true)
	await capture("unlocked","노을 포구 첫 방문")
	map.hide()
	home.show()
	home.pose_sheet = true
	await capture("profiles","정면 · 왼쪽 두 걸음 · 오른쪽 두 걸음 · 뒤에서 본 걷기 두 장과 정지")
	home.pose_sheet = false
	for i in home.ITEMS.size():
		var item: Array = home.ITEMS[i]
		home.scenery._add(home.scenery.props,item[2],Vector2(335+i*80,612),item[3],Vector2.ZERO,"decoration")
	check_layers()
	home.camera_center = Vector2(500,570)
	await capture("decor","장식 다섯 종")
	home.scenery.layers = home.scenery.layers.filter(func(item): return item.kind != "decoration")
	home.camera_center = home.DOORS[0][2] - Vector2(0,100)
	await capture("clock","시계판과 지붕")
	var fisher: Dictionary = home.residents[0]
	fisher.pos = fisher.station
	fisher.y = fisher.pos.y
	fisher.active = true
	fisher.timer = 3.75
	home.camera_center = fisher.station
	await capture("catch","낚아 올린 순간")
	home.camera_center = home.scenery.PLAY[0]
	for player in home.residents.slice(2,4):
		player.pos = player.station
		player.y = player.pos.y
		player.active = true
		player.timer = 0.5
	await capture("ball","공놀이와 벤치")
	home.camera_center = home.DOORS[0][1] - Vector2(0,60)
	home.bob = 1.1
	await capture("mill","풍차 날개와 회전축")
	home.camera_center = fisher.station
	for value in [0,1,10]:
		home.scores = [3,3,3,3,3,3,3,3,3,3].slice(0,value)
		await capture("balance%d" % value,"물고기 %d" % home.fish())
	home.port_scores = home.scores.duplicate()
	home.camera_center = home.hero
	home.shopping = true
	home.placed[0] = Vector2(300,600)
	home.scores.clear()
	home.port_scores.clear()
	home.scores.append(3)
	home.message("물고기 15마리가 더 필요해요")
	await capture("move","옮기기와 잔액 안내")
	home.placed.clear()
	home.scores = [3,3,3,3,3,3,3,3,3,3]
	home.port_scores = home.scores.duplicate()
	home.countdown = 0
	home.shopping = false
	for dims in SIZES:
		viewport.size = dims
		var key := "%dx%d" % [dims.x,dims.y]
		await capture("home"+key,"마을과 재화")
		home.shopping = true
		home.choice = 2
		await capture("shop"+key,"꾸미기와 안내문")
		home.shopping = false
		home.hide()
		for port in [false,true]:
			map.open(home.scores,false,port,true)
			await capture(("sea" if port else "snow")+key,"노을 포구" if port else "눈꽃 마을")
		map.hide()
		home.show()
	for warning in map.warnings:
		issues.append(warning)
	var walk := FileAccess.get_file_as_string("res://scripts/village_walk.gd")
	for method in ["_fishing", "_ball"]:
		var body := walk.get_slice("func "+method+"(",1).get_slice("\nfunc ",0)
		if "draw_circle(" in body or "draw_colored_polygon(" in body:
			checks.append(method+" · 직접 그린 도형이 완성 소품을 대신하는지 확인하세요.")
	write_report()
	quit(0 if issues.is_empty() else 1)


func write_report() -> void:
	var file := FileAccess.open(OUT+"index.html",FileAccess.WRITE)
	file.store_string("""<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>빙판 탈출 · 아트 검수</title><style>
body{margin:3vw;color:#213e51;background:#f6fbfe;font:16px/1.6 system-ui}section{display:flex;flex-wrap:wrap;gap:14px}
figure{margin:0;width:min(100%,370px)}figcaption{font-weight:bold}img{max-width:100%;vertical-align:middle}
header img{height:106px;object-fit:contain}pre{white-space:pre-wrap;background:white;padding:16px;color:#9c3625}
</style><h1>빙판 탈출 · 마을과 모험 지도</h1><header>""")
	for ref in ["backgrounds/play-ice-lake","backgrounds/opening-red","characters/penguin-blue","characters/penguin-red-side","ui/hint","ui/gear"]:
		file.store_string("<img src='../../assets/%s.png' alt='%s'>" % [ref,ref])
	file.store_string("</header><section>")
	for path in OS.get_cmdline_user_args():
		if not path.begins_with("res://") or path.get_extension().to_lower() not in ["png","svg","webp","jpg"] or not FileAccess.file_exists(path):
			issues.append("비교 파일을 열 수 없어요 · " + path)
			continue
		var url := ("../../"+path.trim_prefix("res://")).xml_escape(true)
		file.store_string("<figure><figcaption>%s</figcaption><a href='%s'><img src='%s'></a><br><img width=50 src='%s'> <img width=100 src='%s'></figure>" % [path.get_file().xml_escape(),url,url,url,url])
	file.store_string("</section><h2>배치 확인이 필요한 항목 %d개</h2><pre>%s</pre>" % [issues.size(),"\n".join(issues).xml_escape()])
	file.store_string("<h2>원화와 직접 비교할 항목</h2><p>%s</p>" % "<br>".join(checks))
	file.store_string("<p>시계판의 원형, 낚인 물고기의 실루엣, 재화 아이콘 가장자리, 글자 잘림과 소품 질감을 확인하세요. 그림을 누르면 실제 크기로 열려요.</p><section>"+gallery+"</section></html>")
	file.close()
	print(ProjectSettings.globalize_path(OUT+"index.html"))
	print("배치 경고 %d개 · 도형 검토 후보 %d개" % [issues.size(),checks.size()])
	print("\n".join(issues))
	print("\n".join(checks))
