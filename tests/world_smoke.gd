extends SceneTree
const Art = preload("res://scripts/character_art.gd")
func _initialize() -> void:
	call_deferred("run")
func click(map: WorldMap, point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	map._unhandled_input(event)
func advance(map: WorldMap, seconds: float) -> void:
	for i in range(int(seconds*60)): map._physics_process(1.0/60.0)
func inside(map: WorldMap) -> void:
	var a := map.screen_to_world(Vector2.ZERO)
	var b := map.screen_to_world(map.viewport_size)
	assert(a.x >= -0.01 and a.y >= -0.01)
	assert(b.x <= map.map_size.x+0.01 and b.y <= map.map_size.y+0.01)
func run() -> void:
	root.size = Vector2i(1280,800)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.show_creation()
	assert(game.appearance.hair == 0 and game.appearance.body == 3)
	game.change_part("hair",1)
	assert(Art.equipped_weapon(game.appearance).family == "one_sword")
	for missing_name in ["", "   ", "　"]:
		game.name_input.text = missing_name
		game.name_input.text_changed.emit(missing_name)
		game.create_button.pressed.emit()
		assert(game.current_screen == "creation" and game.create_button.disabled and game.create_button.custom_minimum_size.x == 300)
	game.name_input.text = "  제국의 여행자  "
	game.name_input.text_changed.emit(game.name_input.text)
	assert(not game.name_error.visible)
	game.create_button.pressed.emit()
	await game.fade.finished
	await process_frame
	await process_frame
	var map: WorldMap = game.world
	map.set_physics_process(false)
	map.escape_remaining = INF # Exercise these travel routes independently of random encounters.
	assert(game.current_screen == "world" and not is_instance_valid(game.battle))
	assert(map.map_size == Vector2(2560,1280) and map.cities.size() == 4)
	assert(map.TERRAIN.get_size() == Vector2(1024,512))
	assert(map.terrain.get_child_count() == 2)
	for tile in map.terrain.get_children():
		assert(tile.texture.get_width() <= 2048 and tile.texture.get_height() <= 2048)
	assert(map.world_to_screen(map.unit_position).is_equal_approx(Vector2(640,400)))
	assert(map.character_frames == game.character_frames and map.character_name == "제국의 여행자")
	assert(map.selected and not map.moving and map.player_sprite.global_scale.is_equal_approx(Vector2.ONE))
	assert(map.player_sprite.get_global_transform_with_canvas().get_scale().is_equal_approx(Vector2(3,3)))
	assert(map.zoom_level == 3)
	# One world-only token: fixed original layers, clipped selected character, native pixels.
	var marker: WorldPartyMarker = map.party_marker
	assert(marker.get_child_count() == 3)
	assert(marker.get_child(0).name == "wObj2" and marker.get_child(2).name == "wObj1")
	assert(marker.get_child(0).texture.get_size() == Vector2(32,32))
	assert(map.player_sprite.get_parent() == marker.portrait_mask)
	assert(marker.portrait_mask.clip_children == CanvasItem.CLIP_CHILDREN_ONLY)
	assert(map.player_sprite.sprite_frames != game.character_frames)
	assert(map.player_sprite.sprite_frames.get_animation_names() == PackedStringArray(["idle"]))
	assert(map.player_sprite.sprite_frames.get_frame_count("idle") == 1)
	var unarmed := map.player_sprite.sprite_frames.get_frame_texture("idle",0).get_image().get_data()
	var expected := Image.create(Art.FRAME_SIZE.x, Art.FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	expected.fill(Color.TRANSPARENT)
	var appearance: Dictionary = game.appearance
	var human := Art.human_data()
	Art.paste(expected, Art.data().bodies[appearance.body], 0, Art.BODY_ORIGIN)
	Art.paste(expected, human.heads[appearance.gender], appearance.skin, Art.BODY_ORIGIN)
	Art.paste(expected, human.eye, appearance.eye, Art.BODY_ORIGIN)
	Art.paste(expected, human.hair[appearance.gender][appearance.hair_color], appearance.hair - 1, Art.BODY_ORIGIN)
	assert(unarmed == expected.get_data())
	assert(unarmed != Art.compose(appearance, "idle", 0, false).get_data())
	assert(unarmed != game.character_frames.get_frame_texture("idle",0).get_image().get_data())
	assert(map.character_appearance == game.appearance and game.appearance.weapon == 2 and game.appearance.hair == 1)
	# Every equipment type, including thrust weapons, produces the same unarmed portrait.
	for weapon_id in Art.data().weapon_items:
		var config: Dictionary = game.appearance.duplicate(true)
		config.equipped_weapon = weapon_id
		var saved: Dictionary = config.duplicate(true)
		assert(Art.compose_body_and_head(config).get_data() == unarmed)
		assert(config == saved, "World rendering must not unequip the saved weapon")
	assert(game.character_frames.get_frame_count("idle") == 4 and game.character_frames.get_frame_count("walk") == 4)
	# Original border/fill transforms and colours; full white-background alpha is the mask.
	for layer in [marker.get_child(0),marker.get_child(2)]:
		assert(layer.self_modulate == Color.WHITE and layer.modulate == Color.WHITE)
		assert(layer.scale == Vector2.ONE and layer.position == Vector2.ZERO and layer.rotation == 0)
	assert(marker.get_child(0).texture == WorldPartyMarker.BACKGROUND)
	assert(marker.get_child(2).texture == WorldPartyMarker.FRAME)
	var mask := marker.portrait_mask.texture.get_image()
	var white_area := WorldPartyMarker.BACKGROUND.get_image()
	assert(mask.get_pixel(16,16).a == 1)
	for y in range(32):
		for x in range(32):
			assert(is_equal_approx(mask.get_pixel(x,y).a,white_area.get_pixel(x,y).a), "Mask must cover exactly the original white area, with its edge alpha")
	for flipped in [false,true]:
		map.player_sprite.flip_h = flipped
		map.update_sprite()
		assert(marker.to_global(WorldPartyMarker.CENTER).is_equal_approx(map.unit_position.round()))
		assert(not marker.get_child(0).flip_h and not marker.get_child(2).flip_h)
		assert(not map.player_sprite.flip_h and not map.player_sprite.is_playing() and map.player_sprite.frame == 0)
		assert(marker.global_scale.is_equal_approx(Vector2(0.75, 0.75)))
		assert(map.player_sprite.to_global(expected.get_used_rect().get_center()).is_equal_approx(map.unit_position.round() + Vector2(0, 2)))
	map.player_sprite.flip_h = false
	map.update_sprite()
	assert(map.crowns == 300 and map.hp_label.text == "100")
	assert(map.status_panel.get_global_rect() == Rect2(18,18,400,52))
	assert(map.menu_bar.get_global_rect().end.x == 1262 and map.menu_bar.position.y == 18)
	assert(map.status_panel.is_ancestor_of(map.hp_label) and map.status_panel.is_ancestor_of(map.balance_label))
	assert(map.hp_label.global_position.x < map.balance_label.global_position.x and map.balance_label.text == "300")
	var clock = map.clock
	var notice: Label = game.battle_hud.find_child("PauseNotice", true, false)
	assert(notice.mouse_filter == Control.MOUSE_FILTER_IGNORE and notice.get_parent().layer > map.city_overlay.layer)
	assert(notice.get_global_rect().get_center().distance_to(Vector2(640,352)) < 1)
	assert(clock.date_label.text == "436년 3월 1일" and clock.time_label.text == "12 AM")
	assert(clock.date_label.get_global_rect().get_center().x == 640 and clock.gauge.size.y >= 22)
	assert(game.world_overview.position.y == map.menu_bar.get_global_rect().end.y + 8)
	assert(game.world_overview.get_global_rect().end.x == map.menu_bar.get_global_rect().end.x)
	assert(is_equal_approx(game.world_overview.self_modulate.a, 0.7))
	assert(not clock.get_global_rect().intersects(game.world_overview.get_global_rect()))
	for action in clock.speed_buttons:
		assert(action.size == Vector2(40,40) and not map.can_interact_at(action.get_global_rect().get_center()))
	var route_start := map.unit_position
	map.issue_move(route_start + Vector2(150,0))
	for index in [0,1,2,3]:
		clock.speed_buttons[index].pressed.emit()
		var rate: int = [0,1,2,4][index]
		var previous := map.unit_position
		var elapsed: float = clock.elapsed
		map._physics_process(0.1)
		assert(notice.visible == (rate == 0))
		assert(clock.speed == rate and clock.speed_buttons[index].button_pressed)
		assert(is_equal_approx(clock.elapsed - elapsed, rate * 0.1))
		assert(is_equal_approx(map.unit_position.distance_to(previous), rate * 0.1 * map.MOVE_SPEED))
	clock.elapsed = 0.0
	clock.advance(clock.SECONDS_PER_DAY / 2)
	assert(clock.time_label.text == "12 PM" and is_equal_approx(clock.gauge.ratio, 0.5))
	clock.advance(clock.SECONDS_PER_DAY / 2)
	assert(clock.time_label.text == "12 AM" and clock.date_label.text == "436년 3월 2일" and clock.gauge.value == 0)
	clock.advance(clock.SECONDS_PER_DAY * 30)
	assert(clock.date_label.text == "436년 4월 1일")
	clock.set_speed(1)
	map.restore_travel(map.spawn_position, map.spawn_position, 3)
	for city in map.cities:
		assert(city["size"] == [96.0,96.0])
		assert(Rect2(Vector2.ZERO,map.map_size).encloses(Rect2(Vector2(city.position[0]-48,city.position[1]-48),Vector2(96,96))))
	for i in range(map.cities.size()):
		var city: Dictionary = map.cities[i]
		assert(city.name == ["가","나","다","라"][i] and city.lord == ["러셀","에이넬","니콜라스","윌러"][i])
		assert(Vector2(city.position[0],city.position[1]) == Vector2(city.tile_position[0]*32+48,city.tile_position[1]*32+48))
		assert(not map.has_node("CityLabel_"+city.name))
	# Hover follows camera/zoom and leaves the newly cleared bottom area playable.
	map.set_process(false)
	for zoom in [1.0,2.0,3.0]:
		map.zoom_level = zoom
		for city: Dictionary in map.cities:
			map.camera.position = Vector2(city.position[0],city.position[1])
			map.clamp_camera()
			var city_point := map.world_to_screen(Vector2(city.position[0],city.position[1]))
			map.update_city_hover(city_point)
			assert(map.city_popup.visible and map.city_title.text == city.name and map.city_lord.text.begins_with("영주 : "+city.lord))
			assert(Rect2(Vector2.ZERO,map.viewport_size).encloses(map.city_popup.get_global_rect()))
			assert(map.city_popup.mouse_filter == Control.MOUSE_FILTER_IGNORE)
			map.update_city_hover(city_point,true)
			assert(not map.city_popup.visible)
	map.zoom_level = 3
	map.camera.position = Vector2(1328,592)-Vector2(620,300)/3
	map.clamp_camera()
	var edge_hover := map.world_to_screen(Vector2(1328,592))
	map.update_city_hover(edge_hover)
	assert(map.city_popup.visible and not map.city_popup.get_global_rect().has_point(edge_hover))
	assert(Rect2(Vector2.ZERO,map.viewport_size).encloses(map.city_popup.get_global_rect()))
	map.update_city_hover(Vector2(640,42))
	assert(not map.city_popup.visible, "HUD must not trigger city hover")
	assert(map.can_interact_at(Vector2(200,790)), "The bottom edge must accept map orders")
	map.restore_travel(map.spawn_position,map.spawn_position,3)
	# Cursor and orders share the exact same blocked/reachable predicate.
	var river := Vector2(1264,624)
	var bridge := Vector2(1296,688)
	assert(map.cursor_blocked_at(map.world_to_screen(river)))
	assert(not map.cursor_blocked_at(map.world_to_screen(bridge)))
	for water_point in [Vector2(1296,677),Vector2(1296,699)]:
		assert(map.cursor_blocked_at(map.world_to_screen(water_point)))
	assert(not map.cursor_blocked_at(Vector2(640,42)))
	var old_destination := map.destination
	map.issue_move(river)
	assert(not map.moving and map.destination==old_destination)
	map.issue_move(Vector2(1040,624))
	assert(map.moving)
	old_destination = map.destination
	var old_route := map.route_points.duplicate()
	map.issue_move(river)
	assert(map.destination==old_destination and map.route_points==old_route)
	var crossed_bridge := false
	for _i in range(1200):
		var previous := map.unit_position
		map._physics_process(1.0/60.0)
		assert(map.navigation.open_cell(map.navigation.cell_at(map.unit_position)))
		assert(map.navigation.segment_clear(previous,map.unit_position))
		if Vector2i((map.unit_position/32).floor())==Vector2i(40,21): crossed_bridge = true
	assert(crossed_bridge and not map.moving and map.unit_position==Vector2(1040,624))
	# A new command mid-route replaces the old waypoints without jumping into an obstacle.
	map.issue_move(map.spawn_position)
	advance(map,1)
	map.issue_move(Vector2(1040,624))
	advance(map,10)
	assert(not map.moving and map.unit_position==Vector2(1040,624))
	map.restore_travel(map.spawn_position,map.spawn_position,1)
	assert(not map.moving and map.route_points.is_empty())
	for zoom in [1.0,2.0,3.0]:
		map.zoom_level = zoom
		map.camera.position = river
		map.clamp_camera()
		assert(map.cursor_blocked_at(map.world_to_screen(river)))
		assert(not map.cursor_blocked_at(map.world_to_screen(bridge)))
	map.restore_travel(map.spawn_position,map.spawn_position,1)
	# No prerequisite click: first right click immediately walks, left click never deselects.
	click(map,Vector2(800,400),MOUSE_BUTTON_RIGHT)
	assert(map.moving and map.player_sprite.animation == "idle" and map.player_sprite.frame == 0 and not map.player_sprite.is_playing())
	advance(map,1)
	assert(map.unit_position.is_equal_approx(map.spawn_position+Vector2(76,0)))
	click(map,Vector2(120,200),MOUSE_BUTTON_LEFT)
	assert(map.selected and not map.dragging)
	advance(map,2)
	assert(not map.moving and map.player_sprite.animation == "idle")
	# Both travel directions, elapsed time and arrival keep the identical still texture.
	var still_texture := map.player_sprite.sprite_frames.get_frame_texture("idle",0)
	for offset in [Vector2(-80,0),Vector2(80,0)]:
		map.issue_move(map.unit_position+offset)
		advance(map,0.5)
		assert(map.moving and not map.player_sprite.flip_h)
		assert(map.player_sprite.frame == 0 and not map.player_sprite.is_playing())
		advance(map,2)
		assert(not map.moving and not map.player_sprite.flip_h)
		assert(map.player_sprite.animation == "idle" and map.player_sprite.frame == 0 and not map.player_sprite.is_playing())
		assert(map.player_sprite.sprite_frames.get_frame_texture("idle",0) == still_texture)
	var point := map.unit_position
	click(map,Vector2(640,42),MOUSE_BUTTON_RIGHT)
	assert(not map.moving)
	# Cursor zoom and camera panning preserve the chosen character / move target transform.
	var anchor := Vector2(730,450)
	var before := map.screen_to_world(anchor)
	click(map,anchor,MOUSE_BUTTON_WHEEL_UP)
	assert(map.zoom_level == 1.25 and map.screen_to_world(anchor).is_equal_approx(before))
	map.pan_camera(Vector2.RIGHT,0.5)
	assert(map.unit_position == point)
	var target := map.screen_to_world(Vector2(700,500))
	click(map,Vector2(700,500),MOUSE_BUTTON_RIGHT)
	assert(map.destination.is_equal_approx(target))
	advance(map,6)
	assert(map.unit_position.is_equal_approx(target) and not map.moving)
	var texture: Texture2D = map.terrain.get_child(0).texture
	for zoom in [1.0,1.5,3.0]:
		map.zoom_level = zoom
		for direction in [Vector2(-1,-1),Vector2(1,1),Vector2(-1,1),Vector2(1,-1)]:
			map.pan_camera(direction,100)
			inside(map)
	assert(map.terrain.get_child(0).texture == texture)
	root.size = Vector2i(960,720)
	await process_frame
	await process_frame
	inside(map)
	assert(map.terrain.get_child(0).texture == texture and map.map_size == Vector2(2560,1280))
	assert(not clock.get_global_rect().intersects(map.status_panel.get_global_rect()))
	assert(not clock.get_global_rect().intersects(game.world_overview.get_global_rect()))
	root.size = Vector2i(640,480)
	await process_frame
	await process_frame
	for control in map.hud_controls:
		assert(Rect2(Vector2.ZERO, map.viewport_size).encloses(control.get_global_rect()))
		assert(not map.can_interact_at(control.get_global_rect().get_center()))
		for other in map.hud_controls:
			if control != other: assert(not control.get_global_rect().intersects(other.get_global_rect()))
	map.zoom_level = 1.0
	root.size = Vector2i(6400,4320)
	await process_frame
	await process_frame
	inside(map)
	assert(is_equal_approx(map.zoom_level,3.375), "Oversized viewport exposed terrain boundary")
	root.size = Vector2i(960,720)
	await process_frame
	await process_frame
	inside(map)
	# New camera controls: arrow and WASD keys are both 2x the battlefield speed.
	map.zoom_level = 1
	map.camera.position = map.map_size*0.5
	map.clamp_camera()
	for code in [KEY_RIGHT,KEY_D]:
		map.camera.position = map.map_size*0.5
		map.clamp_camera()
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = true
		map._unhandled_input(event)
		var initial := map.camera.position
		advance(map,0.5)
		event.pressed = false
		map._unhandled_input(event)
		assert(is_equal_approx(map.camera.position.x-initial.x,420))
	# Grab offset prevents a snap. Zoomed dragging maps mini pixels to world distance.
	var mini = game.world_overview
	assert(mini.map_bounds().grow(mini.FRAME) == Rect2(Vector2.ZERO,mini.size))
	assert(is_equal_approx(mini.map_bounds().size.x/mini.map_bounds().size.y,2.0), "Minimap must retain the new 2:1 map ratio")
	for zoom in [1.0,3.0]:
		map.zoom_level = zoom
		map.camera.position = map.map_size*0.5
		map.clamp_camera()
		var party := map.unit_position
		var destination := map.destination
		var initial := map.camera.position
		var start: Vector2 = mini.camera_rect().get_center()+Vector2(2,1)
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.position = start
		press.pressed = true
		mini._gui_input(press)
		assert(mini.camera_dragging and map.camera.position == initial)
		var motion := InputEventMouseMotion.new()
		motion.position = start+Vector2(18,12)
		mini._gui_input(motion)
		assert(map.camera.position.is_equal_approx(initial+Vector2(18,12)/mini.map_bounds().size*map.map_size))
		assert(map.unit_position == party and map.destination == destination and map.selected)
		for corner in [Vector2(-100,-100),Vector2(600,500)]:
			motion.position = corner
			mini._gui_input(motion)
			inside(map)
		press.pressed = false
		mini._gui_input(press)
		assert(not mini.camera_dragging)
		initial = map.camera.position
		motion.position = start
		mini._gui_input(motion)
		assert(map.camera.position == initial)
	# Outside rectangle clicks do not move camera or character; focus loss cancels drag.
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(10,10)
	mini._gui_input(press)
	assert(not mini.camera_dragging)
	press.position = mini.camera_rect().get_center()
	mini._gui_input(press)
	assert(mini.camera_dragging)
	mini._notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	assert(not mini.camera_dragging)
	var saved_position := map.unit_position
	var saved_camera := map.camera.position
	var saved_zoom := map.zoom_level
	clock.set_speed(0)
	map.crowns = 217
	assert(map.balance_label.text == "217")
	map.open_character_info()
	assert(map.character_info.get_node("%PersonName").text == game.player_name)
	assert(map.character_info.get_node("%Age").text == "%d세" % game.player_age)
	assert(map.character_info.get_node("%Gender").text == ("여성" if game.selected_gender == 1 else "남성"))
	for card in map.character_info.grid.get_children():
		assert(card.get_node("%Level").text == "Lv 0" and card.get_node("%Experience").text == "0 / 20")
	var skill = game.ability_progress
	var sword_card = map.character_info.cards["검"]
	skill.add_experience("검", 19)
	assert(sword_card.get_node("%Gauge").value == 19)
	for level in range(1, 30):
		skill.add_experience("검", 1 if level == 1 else level * 20)
		assert(sword_card.get_node("%Level").text == "Lv %d" % level)
		assert(sword_card.get_node("%Experience").text == "0 / %d" % ((level + 1) * 20))
	skill.add_experience("검", 800)
	assert(sword_card.get_node("%Level").text == "Lv 30" and sword_card.get_node("%Gauge").ratio == 1.0)
	skill.add_experience("검", 20)
	skill.add_experience("활", 64)
	assert(map.character_info.cards["활"].get_node("%Experience").text == "4 / 60")
	map.character_info.hide()
	var saved_elapsed: float = clock.elapsed
	game.enter_battle_from_world(map.live_parties[0])
	await process_frame
	assert(game.current_screen == "battle" and not is_instance_valid(game.world))
	assert(game.battle.character_frames == game.character_frames and game.battle.character_name == "제국의 여행자")
	assert(not game.battle.selected and game.battle.map_size == BattleMap.MAP_SIZE)
	var units: Node2D = game.battle.get_node("Units")
	assert(game.battle.player_sprite.get_parent() == units and units.clip_children == CanvasItem.CLIP_CHILDREN_DISABLED)
	assert(game.appearance.weapon == 2)
	assert(game.battle.player_sprite.sprite_frames.get_frame_texture("idle",0).get_image().get_data() == Art.compose(game.appearance).get_data())
	game.battle.hero_group[0].hp = 72
	game.show_world()
	await process_frame
	assert(game.world.character_info.cards["검"].get_node("%Level").text == "Lv 30")
	assert(game.world.crowns == 217 and game.world.hp_label.text == "72")
	assert(game.world.clock.speed == 0 and game.world.clock.elapsed == saved_elapsed)
	assert(game.world.unit_position == saved_position and game.world.camera.position == saved_camera and game.world.zoom_level == saved_zoom)
	assert(get_nodes_in_group("allied_infantry").is_empty() and get_nodes_in_group("enemy_infantry").is_empty())
	assert(game.world.selected and not game.world.moving)
	game.show_creation()
	await process_frame
	assert(not is_instance_valid(game.world) and not is_instance_valid(game.battle_hud))
	assert(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	game.create_button.pressed.emit()
	await game.fade.finished
	await process_frame
	assert(game.world.unit_position == game.world.spawn_position and game.world.zoom_level == 3)
	assert(game.world.character_info.cards["검"].get_node("%Level").text == "Lv 0")
	assert(game.world.crowns == 300 and game.world.hp_label.text == "100")
	assert(game.world.clock.speed == 1 and game.world.clock.date_label.text == "436년 3월 1일")
	print("PASS: creation -> world, 4 native cities with bounded camera-aware hover cards, cleared HUD, persistent selection, fixed idle-first-frame portrait during travel, camera bounds/zoom/resize, calendar, time controls, world/battle continuity and return state")
	quit()
