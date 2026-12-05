extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,800)
	var game := load("res://main.tscn").instantiate() as Control
	root.add_child(game)
	game.show_world()
	await process_frame
	var world: WorldMap = game.world
	assert(world.bandit_parties.size() == 3 and world.live_parties.size() == 3)
	for p in world.live_parties:
		assert(world.can_move_to(p.position) and world.spawn_position.distance_to(p.position) <= 120)
		for city in world.cities: assert(not world.city_bounds(city).grow(40).has_point(p.position))
		assert(p.soldiers.size() >= 2 and p.soldiers.size() <= 20 and p.chief.hp == BattleUnit.HERO_HP)
		var kinds := {}
		for soldier in p.soldiers: kinds[soldier.kind] = true
		assert(kinds.size() == mini(3, p.soldiers.size()))
		for other in world.live_parties:
			if not is_same(p, other): assert(p.position.distance_to(other.position) >= 56)
	var party := world.live_parties[1]
	var untouched := [world.live_parties[0], world.live_parties[2]].duplicate(true)
	var spot: Vector2 = party.position
	var approach := spot
	for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var start: Vector2 = spot + direction * 29
		if world.navigation.segment_clear(spot,start) and world.bandit_at(start,world.CONTACT_DISTANCE).is_empty():
			approach = start
			break
	assert(approach != spot)
	world.restore_travel(approach, world.spawn_position, 1)
	world.zoom_level = 1
	world.clamp_camera()
	var screen := world.world_to_screen(spot)
	world.update_bandit_hover(screen, false)
	assert(world.bandit_popup.visible)
	world.update_bandit_hover(Vector2.ZERO, false)
	assert(not world.bandit_popup.visible)
	var army := world.campaign_roster
	army.hire("검병","보병",3)
	army.hire("도끼병","보병",1)
	army.hire("궁병","궁병",4)
	assert(army.apply("보병",{2:{"검병 · T1":2,"도끼병 · T1":1}}))
	assert(army.apply("궁병",{3:{"궁병 · T1":1},4:{"궁병 · T1":2}}))
	var old_members := army.soldiers.duplicate(true)
	var click := InputEventMouseButton.new()
	click.position = screen
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	world._unhandled_input(click)
	assert(world.moving and game.current_screen == "world")
	world.clock.set_speed(4)
	for tick in 600:
		world._physics_process(1.0/60)
		if world.encounter_dialog.visible: break
	assert(world.encounter_dialog.visible and world.clock.speed == 0)
	assert(absf(world.unit_position.distance_to(spot) - world.CONTACT_DISTANCE) < 0.01)
	var elapsed := world.clock.elapsed
	world._physics_process(3.0)
	assert(world.clock.elapsed == elapsed and not world.moving)
	world.encounter_dialog.get_node("%Flee").pressed.emit()
	assert(world.clock.speed == 4 and not world.encounter_dialog.visible)
	for tick in 119: world._physics_process(1.0/60)
	assert(not world.encounter_dialog.visible)
	world._physics_process(0.02)
	assert(world.encounter_dialog.visible)
	world.encounter_dialog.get_node("%Flee").pressed.emit()
	# Ordinary ground travel can cross the bandit, even with a destination beyond it.
	var direction := (world.unit_position - spot).normalized()
	world.restore_travel(approach, world.spawn_position, 1)
	world._physics_process(2.01)
	world.issue_move(spot - direction * 4)
	for tick in 600:
		world._physics_process(1.0/60)
		if world.encounter_dialog.visible: break
	assert(world.encounter_dialog.visible and game.current_screen == "world")
	world.encounter_dialog.get_node("%Fight").pressed.emit()
	await game.fade.finished
	await process_frame
	await process_frame
	var field: BattleMap = game.battle
	assert(field != null and field.friendlies.size() == 7 and field.enemies.size() == party.soldiers.size()+1)
	assert(field.ranged_keys.size() == 2 and field.roster.cards.size() == 4)
	assert(field.groups.chief.size() == 1 and field.groups.squad_2.size() == 3)
	for unit in field.friendlies + field.enemies:
		if unit == field.player_sprite: continue
		assert(CharacterArt.data().body_ids[unit.appearance.body] == unit.campaign_record.tunic)
		assert(unit.appearance.equipped_weapon == unit.campaign_record.weapon)
		if unit.allied: assert(unit.campaign_record.squad != 0)
	field.roster.select_card("squad_3")
	assert(field.selection.size() == 1)
	field.issue_attack(field.groups.enemy[0])
	field._physics_process(0.016)
	assert(field.combat.orders.has("squad_3") and not field.combat.orders.has("squad_4"))
	field.groups.squad_2[0].take_damage(100)
	field.groups.enemy[0].take_damage(100)
	var enemies_left := field.enemies.size()-1
	game.show_world()
	await process_frame
	world = game.world
	assert(world.bandit_at(spot).soldiers.size()+1 == enemies_left)
	assert(world.bandit_parties[0] == untouched[0] and world.bandit_parties[2] == untouched[1])
	assert(army.soldiers.size() == old_members.size()-1)
	for s in army.soldiers:
		var before: Dictionary = old_members[s.id-1]
		assert(before.weapon == s.weapon and before.tunic == s.tunic)
	game.enter_battle_from_world(world.bandit_at(spot))
	await process_frame
	field = game.battle
	assert(field.enemies.size() == enemies_left and field.friendlies.size() == 6)
	for u in field.enemies: u.take_damage(999)
	game.show_world()
	await process_frame
	assert(game.world.bandit_at(spot).is_empty() and game.world.live_parties.size() == 2)
	assert(game.world.live_parties == untouched)
	game.show_creation()
	await process_frame
	print("PASS: reachable bandit encounter, hover and arrival, real squad cards, reserves excluded, fixed equipment, casualties and defeated marker cleanup")
	quit()
