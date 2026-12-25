extends SceneTree

const Demo := preload("res://scenes/village_demo.tscn")
var game
var walk


func _initialize() -> void:
	run.call_deferred()


# Explore the actual walking surface, without a trail or waypoint graph.
func reachable_doors() -> int:
	var todo := [walk.hero]
	var visited := {walk.hero: true}
	var reached := 0
	while not todo.is_empty():
		var point: Vector2 = todo.pop_back()
		for i in 3:
			if point.distance_to(walk.DOORS[walk.region][i]) < 31:
				reached |= 1 << i
		for direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var neighbor: Vector2 = point + direction * 10
			if not visited.has(neighbor) and walk.walkable(neighbor):
				todo.append(neighbor)
				visited[neighbor] = true
	return reached


func touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func run() -> void:
	game = Demo.instantiate()
	walk = game.get_node("Walk")
	walk.save_path = "user://village-test-%s.cfg" % OS.get_process_id()
	root.add_child(game)
	await process_frame
	var origin: Vector2 = walk.hero
	touch(walk._pad(), true)
	var drag := InputEventScreenDrag.new()
	drag.position = walk._pad() + Vector2(44, -44)
	root.push_input(drag, true)
	for frame in 12:
		walk._process(0.016)
	touch(drag.position, false)
	assert(walk.hero.x > origin.x and walk.hero.y < origin.y)
	assert(walk.stick.is_zero_approx() and walk.camera_center.x > origin.x)
	await check_mouse_and_leave()
	for region in 3:
		walk._switch(region)
		assert(reachable_doors() == 7)
		check_village_life()
		for i in 3:
			var door: Vector2 = walk.DOORS[region][i]
			await process_frame
			walk.hero = door + Vector2(0, 35)
			touch(walk._pad() + Vector2.UP * 55, true)
			walk._process(0.05)
			touch(walk._pad(), false)
			assert(not walk.visible and game.view.is_visible_in_tree())
			await play_round()
			assert(walk.visible and walk.walkable(walk.hero))
			assert(walk.hero.distance_to(door) > 31)
			assert(walk.visits.has_section_key(walk.NAMES[region], walk.PLACES[region][i]))
			assert(walk.residents.size() == 7 + i)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(walk.save_path))
	print("Village: joystick, camera, fishing, bench, ball, 9 doors and classic rounds OK")
	quit()


func check_village_life() -> void:
	assert(walk.residents.size() == 6)
	for i in 3:
		var behind: Vector2 = walk.DOORS[walk.region][i] - Vector2(0, 90)
		assert(walk.walkable(behind), str(behind))
		var house: Dictionary = walk.scenery.layers[i]
		assert(house.texture == (walk.scenery.winter if walk.region == 0 else walk.scenery.buildings) and house.rect.has_point(behind))
		assert(not walk.walkable(house.rect.end - Vector2(house.rect.size.x/2, 5)))
	for tree in walk.Scenery.GROVES[walk.region]:
		assert(not walk.walkable(tree))
		assert(walk.walkable(tree - Vector2(0, 24)), str(tree))
	assert(walk.walkable(walk.hero))
	var pier: Vector2 = walk.Scenery.PIER[walk.region]
	assert(walk.walkable(pier) and not walk.walkable(pier + Vector2(50, 20)))
	var activities := {}
	var returned := {}
	for frame in 340:
		walk._wander(0.05)
		for npc in walk.residents:
			assert(walk.walkable(npc.pos), str([walk.region, npc.action, npc.pos]))
			if npc.active:
				assert(npc.pos == npc.station and not npc.walking)
				activities[npc.action] = true
			elif npc.pos == npc.home and activities.has(npc.action):
				returned[npc.action] = true
		assert(walk.residents[2].active == walk.residents[3].active)
	assert(returned.has_all(["fish", "rest", "play"]))
	for npc in walk.residents:
		assert(npc.phase > 6.0)


func play_round() -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while not game.clear_result.visible:
		assert(Time.get_ticks_msec() < deadline)
		if not game.view.locked:
			assert(not game.remaining_solution.is_empty())
			game.hint.pressed.emit()
		await process_frame
	assert(game.moves == game.minimum)
	game.next_round.pressed.emit()


func check_mouse_and_leave() -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = walk._pad()
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = walk._pad() + Vector2.RIGHT * 55
	root.push_input(motion, true)
	var before: Vector2 = walk.hero
	walk._process(0.05)
	press.pressed = false
	root.push_input(press, true)
	assert(walk.hero.x > before.x and walk.stick.is_zero_approx())
	walk.hero = walk.DOORS[0][0]
	walk._process(0.016)
	while game.view.locked:
		await process_frame
	game.get_node("%Menu").pressed.emit()
	assert(game.get_node("%ReturnDialog").visible)
	game.get_node("%Leave").pressed.emit()
	assert(walk.visible and not game.get_node("%Layout").visible)
	assert(not walk.visits.has_section(walk.NAMES[0]))
