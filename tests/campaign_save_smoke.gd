extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var menu = game.campaign_menu
	var directory := "user://test_slots_%d" % OS.get_process_id()
	assert(DirAccess.make_dir_absolute(directory) == OK)
	menu.store.directory = directory
	game.player_name = "여행자 테스트"
	game.player_age = 32
	game.show_world()
	var world: WorldMap = game.world
	world.crowns = 387
	world.hero_hp = 83
	world.clock.elapsed = 231.5
	world.clock.set_speed(2)
	game.ability_progress.add_experience("검", 26)
	world.campaign_roster.hire("검병", "보병", 3)
	world.campaign_roster.apply("보병", {2: {"검병 · T1": 2}})
	world.inventory.set_slot_item(0, world.inventory.goods_by_id.values()[0], 3)
	world.issue_city_entry(world.cities[0])
	assert(world.moving)
	var route := world.route_points.duplicate()
	var goal := world.destination
	menu.options()
	assert(paused)
	menu.slots(true)
	menu.choose(3)
	assert(menu.store.read_slot(3).world.crowns == 387)
	world.crowns = 188
	menu.choose(3)
	assert(menu.mode == "confirm")
	menu.back()
	assert(menu.store.read_slot(3).world.crowns == 387)
	menu.choose(3)
	menu.column.get_child(2).pressed.emit()
	assert(menu.store.read_slot(3).world.crowns == 188 and not menu.store.occupied(4))
	menu.back()
	menu.back()
	assert(not paused)
	var parties := world.bandit_parties.duplicate(true)
	var markets := world.economy.markets.duplicate(true)
	game.show_menu()
	menu.slots(false)
	menu.choose(3)
	await game.fade.finished
	world = game.world
	assert(world.hero_hp == 83 and world.crowns == 188 and world.clock.travel_speed == 2)
	assert(world.bandit_parties == parties and world.economy.markets == markets)
	assert(world.campaign_roster.soldiers.size() == 3 and world.campaign_roster.squads.has(2))
	assert(game.ability_progress.experience["검"] == 6 and game.player_age == 32)
	assert(world.inventory.snapshot(world.inventory.slot_grid)[0].count == 3)
	assert(world.route_points == route and world.destination == goal and world.moving and world.pending_city.id == world.cities[0].id)
	DirAccess.remove_absolute(menu.store.path(3))
	DirAccess.remove_absolute(directory)
	print("PASS: campaign file round trip, overwrite/cancel, slots, units, markets, bag, abilities, profile, clock and in-flight city travel")
	quit()
