extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,800)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.show_battle(preload("res://tests/reference_battle.gd").new())
	await process_frame
	var map: BattleMap = game.battle
	map.set_physics_process(false)
	map.set_battle_paused(true)
	map.selection.assign(map.hero_group + map.infantry + map.archers)
	map.refresh_selection()
	var start := Vector2(450, 290)
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	map._unhandled_input(press)
	var old_target := map.hero_group[0].target
	for rank in range(10,0,-1):
		var motion := InputEventMouseMotion.new()
		motion.position = start + Vector2.DOWN * ((10-rank) * 18 + 8)
		map._input(motion)
		var by_x := {}
		for unit in map.infantry:
			var spot: Vector2 = map.preview_targets[unit]
			by_x[roundi(spot.x)] = true
			assert(map.preview_targets[map.hero_group[0]].x > spot.x)
		assert(by_x.size() == rank and map.preview_targets.size() == 41)
		assert(map.hero_group[0].target == old_target)
	var preview := map.preview_targets.duplicate()
	press.position = start + Vector2.DOWN * 170
	press.pressed = false
	map._input(press)
	assert(map.preview_targets.is_empty())
	for unit in preview: assert(unit.target == preview[unit])
	map.set_battle_paused(false)
	for i in 1800:
		map._physics_process(1.0/60.0)
		if map.destination_slots().is_empty(): break
	for unit in preview: assert(unit.position.distance_to(preview[unit]) < 0.01)
	print("PASS: right drag previews every rank 1–10, keeps the hero ahead of two squads, queues while paused and arrives at previewed positions")
	quit()
