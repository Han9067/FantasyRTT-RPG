extends SceneTree
var game: Control

func _initialize() -> void:
	call_deferred("run")

func mouse(map: WorldMap, point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	map._unhandled_input(event)

func walk_to_city(map: WorldMap) -> void:
	for i in range(3600):
		var before := map.unit_position
		map._physics_process(1.0/60.0)
		assert(map.navigation.segment_clear(before,map.unit_position), "City orders must follow walkable terrain")
		if not map.current_city.is_empty(): return
		assert(map.party_marker.visible and not map.city_panel.visible, "Do not enter before arrival")
	assert(false, "City order failed to arrive")

func check_roster_limits() -> void:
	var roster := preload("res://scripts/campaign_roster.gd").new()
	assert(not roster.apply("기병", {1: {}}))
	roster.hire("검병", "보병", 201)
	roster.hire("궁병", "궁병", 1)
	var swords := {"검병 · T1": 200}
	var plan := {1: swords}
	assert(roster.apply("보병", plan))
	var identities := roster.soldiers.duplicate(true)
	assert(roster.apply("보병", plan) and identities == roster.soldiers)
	assert(not roster.apply("보병", {1: {"검병 · T1": 201}}))
	assert(not roster.apply("궁병", {1: {"궁병 · T1": 1}}))
	for id in range(2, 21): plan[id] = {}
	assert(roster.apply("보병", plan) and roster.free_number("궁병", {}) == 0)
	roster.remove_empty()
	assert(roster.squads.size() == 1)
	assert(roster.apply("보병", {2: swords}))
	assert(roster.allocation("보병") == {2: swords})
	assert(roster.apply("보병", {}))
	for soldier in roster.soldiers: assert(soldier.squad == 0)
	assert(roster.soldiers.size() == 202)

func run() -> void:
	check_roster_limits()
	root.size = Vector2i(1280,800)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.show_world()
	await process_frame
	var map: WorldMap = game.world
	map.set_physics_process(false)
	map.escape_remaining = INF # Exercise these travel routes independently of random encounters.
	map.set_process(false)
	assert(not map.city_panel.visible and map.current_city.is_empty())
	for index in range(4):
		var action: Button = map.menu_bar.get_child(index)
		assert(action.text.is_empty() and action.icon != null)
		assert(action.accessibility_name == ["캐릭터", "인벤토리", "부대", "저널"][index])
		assert(action.size == Vector2(48, 48))
		assert(not map.can_interact_at(action.get_global_rect().get_center()))
		if index == 0:
			action.pressed.emit()
			await process_frame
			assert(map.character_info.visible and not map.can_interact_at(Vector2(20, 320)))
			var portrait := map.character_info.get_node("%Portrait").texture as AtlasTexture
			assert(portrait.atlas == game.character_frames.get_frame_texture("idle", 0))
			var cards := map.character_info.get_node("%AbilityCards") as GridContainer
			assert(cards.columns == 5 and cards.get_child_count() == 11)
			var last_card := cards.get_child(-1) as PanelContainer
			assert(last_card.position.x == cards.get_child(0).position.x)
			assert(last_card.position.y > cards.get_child(5).position.y)
			last_card.mouse_entered.emit()
			assert(map.character_info.get_node("%Description").visible)
			assert(map.character_info.get_node("%DescriptionText").text == "레벨이 향상 될 수록 거래, 인물간의 호감에 영향")
			map.character_info.get_node("%Close").pressed.emit()
			assert(not map.character_info.get_node("%Description").visible)
			assert(not map.character_info.visible)
		elif index == 2:
			action.pressed.emit()
			await process_frame
			assert(map.troops_popup.visible and not map.can_interact_at(Vector2(20, 320)))
			var previous_bottom := 0.0
			for category: String in ["보병", "궁병", "기병"]:
				var section := map.troops_popup.sheet.find_child(category, true, false) as PanelContainer
				assert(section.find_children("*", "Label", true, false)[0].text == category and section.global_position.y >= previous_bottom)
				assert((section.find_children("*", "Button", true, false).back() as Button).disabled)
				previous_bottom = section.get_global_rect().end.y
			map.troops_popup.sheet.find_child("Close", true, false).pressed.emit()
			assert(not map.troops_popup.visible)
		elif index != 1:
			action.pressed.emit()
			assert(not map.inventory.visible)
	map.enter_city(map.cities[0])
	map.menu_bar.get_child(1).pressed.emit()
	await process_frame
	await process_frame
	assert(map.inventory.visible and map.inventory.slot_grid.columns == 8)
	assert(map.inventory.slot_grid.get_child_count() == 64)
	for slot in map.inventory.slot_grid.get_children(): assert(slot.size == Vector2(64, 64))
	assert(map.inventory.sheet.get_global_rect().get_center().distance_to(Vector2(640, 400)) < 1)
	assert(not map.can_interact_at(Vector2(640, 400)))
	for slot in map.inventory.slot_grid.get_children():
		assert(slot.item.is_empty() and slot.get_child(0).texture == null)
		slot.mouse_entered.emit()
		assert(not map.inventory.item_popup.visible)
		slot.mouse_exited.emit()
	# Exercise populated slots explicitly without giving the player test weapons.
	var poses := {
		"one_sword/1": Vector2(PI / 4, 2), "two_axe/2": Vector2(PI / 4, 2),
		"one_shield/1": Vector2(0, 2), "two_spear/13": Vector2(PI / 4, 1.5),
		"two_polearm/1": Vector2(PI / 4, 1.5),
		"bow/1": Vector2(-PI / 4, 2)
	}
	for id in poses:
		var item: Dictionary = CharacterArt.data().weapon_items[id]
		map.inventory.set_slot_item(0, item)
		var weapon_slot = map.inventory.slot_grid.get_child(0)
		var art := CharacterArt.part_image(item.sheet, item.slot)
		var pose: Vector2 = poses[id]
		var expected := map.inventory.weapon_icon_image(art, pose.x, pose.y)
		assert(weapon_slot.get_child(0).texture.get_image().get_data() == expected.get_data())
		assert(weapon_slot.get_child(0).stretch_mode == TextureRect.STRETCH_KEEP_CENTERED)
		weapon_slot.mouse_entered.emit()
		assert(map.inventory.item_popup.visible and not map.inventory.item_title.text.is_empty())
		assert(map.inventory.price_text.text == "100")
		assert(map.inventory.get_global_rect().encloses(map.inventory.item_popup.get_global_rect()))
		weapon_slot.mouse_exited.emit()
		assert(not map.inventory.item_popup.visible)
	var view: TextureRect = map.inventory.slot_grid.get_child(0).get_child(0)
	for dimensions in [Vector2i(32, 32), Vector2i(32, 64), Vector2i(96, 48)]:
		var texture := ImageTexture.create_from_image(Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8))
		map.inventory.set_slot_texture(0, texture)
		assert(view.texture == texture and view.size == Vector2(64, 64))
		var mode := TextureRect.STRETCH_KEEP_ASPECT_CENTERED if dimensions.x > 64 else TextureRect.STRETCH_KEEP_CENTERED
		assert(view.stretch_mode == mode)
	# Check the bag path against the equipped icons, including a two-handed spear.
	var gear: GridContainer = map.inventory.sheet.find_children("*", "GridContainer", true, false)[0]
	for i in range(9):
		var cell := gear.get_child(i) as Panel
		assert(cell.size == Vector2(64, 64))
		if i == 0:
			var equipment := cell.get_child(0) as TextureRect
			var art := CharacterArt.equipped_weapon(map.character_appearance)
			cell.mouse_entered.emit()
			assert(map.inventory.item_popup.visible)
			assert(not map.inventory.quantity_text.visible and map.inventory.price_text.text == "100")
			assert(map.inventory.item_title.text == "%s%d" % [CharacterArt.TYPE_LABELS[art.family].replace(" ", ""), art.number])
			cell.mouse_exited.emit()
			map.inventory.set_slot_item(0, art)
			assert(view.texture == equipment.texture)
		else:
			var empty := cell.get_child(0) as Label
			if i == 2: assert(empty.text == "무기2")
			assert(empty.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and empty.vertical_alignment == VERTICAL_ALIGNMENT_CENTER)
	map.inventory.set_slot_item(0, CharacterArt.data().weapon_items["two_spear/13"])
	assert(view.texture.get_width() <= 64 and view.texture.get_height() <= 64)
	map.inventory.set_slot_item(0, CharacterArt.data().weapon_items["one_sword/1"], 40)
	assert(map.inventory.slot_grid.get_child(0).quantity == 1 and map.inventory.slot_grid.get_child(0).count_text.text == "")
	var arrow := {"id": "arrow_01", "name": "화살", "family": "arrow", "sheet": CharacterArt.data().arrow, "slot": 0}
	map.inventory.set_slot_item(0, arrow, 40)
	var stack = map.inventory.slot_grid.get_child(0)
	stack.mouse_entered.emit()
	assert(stack.count_text.text == "40" and map.inventory.quantity_text.text == "수량 : 40")
	assert(map.inventory.item_title.text == "화살" and map.inventory.price_text.is_visible_in_tree())
	map.inventory.set_slot_item(0, {})
	assert(view.texture == null)
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	map._unhandled_input(cancel)
	assert(not map.inventory.visible and map.current_city == map.cities[0])
	map.exit_city()

	for rate in [0, 1, 2, 4]:
		map.clock.set_speed(rate)
		map.enter_city(map.cities[0])
		var elapsed := map.clock.elapsed
		map.clock.speed_buttons[1].pressed.emit()
		map._physics_process(1.0)
		assert(map.clock.speed == 0 and map.clock.elapsed == elapsed and map.clock.speed_buttons[0].button_pressed)
		for action in map.clock.speed_buttons: assert(action.disabled)
		map.city_actions.back().pressed.emit()
		assert(map.clock.speed == rate)
		for action in map.clock.speed_buttons: assert(not action.disabled)
	# The drawn frame has exactly three extra native pixels, not a scaled texture.
	var frame := GameUITheme.panel_style().texture.get_image()
	for y in range(5): assert(frame.get_pixel(16,y) == GameUITheme.BORDER)
	assert(frame.get_pixel(16,5) != GameUITheme.BORDER)
	for zoom in [1.0,3.0]:
		for city: Dictionary in map.cities:
			var center := Vector2(city.position[0],city.position[1])
			map.restore_travel(map.spawn_position,center,zoom)
			var point := map.world_to_screen(center)
			map.update_city_hover(point)
			map.update_world_cursor(point)
			assert(map.entrance_cursor_active and not map.blocked_cursor)
			assert(map.city_popup.visible)
			var motion := InputEventMouseMotion.new()
			motion.position = point
			map._unhandled_input(motion)
			assert(map.entrance_cursor_active and not map.attack_cursor_active, "World motion must preserve entrance hover; actual cursor is checked in Chromium")
			mouse(map,point)
			assert(map.pending_city.id == city.id and map.moving and map.party_marker.visible)
			assert(map.city_bounds(city).has_point(map.destination))
			walk_to_city(map)
			assert(map.current_city.id == city.id and not map.party_marker.visible and map.city_panel.visible)
			assert(not map.moving and map.pending_city.is_empty() and not map.city_popup.visible)
			assert(map.city_panel.size.x == 320 and map.city_panel.position == Vector2(18, map.status_panel.get_global_rect().end.y + 8))
			assert(map.city_panel_title.text == map.display_city_name(city))
			map.update_city_hover(point)
			map.update_world_cursor(point)
			assert(not map.city_popup.visible and not map.entrance_cursor_active)
	print("PASS: all four cities at 1x/3x, entrance cursor, walkable routes, arrival-only entry and 320px panel")
	await process_frame
	assert(map.city_actions.size() == 5)
	for action in map.city_actions:
		assert(action.size.x == 228, "City buttons must use 80% of their previous 285px width")
		assert(absf(action.get_global_rect().get_center().x - map.city_panel.get_global_rect().get_center().x) <= 0.5, "Centering may round by half a pixel for an odd button width")
	assert(map.city_actions[3].text == "광장" and map.city_actions[3].position.y > map.city_actions[2].position.y)
	assert(map.city_actions[4].text == "나가기" and map.city_actions[4].position.y > map.city_actions[3].position.y)
	map.city_actions[3].pressed.emit()
	await process_frame
	var recruitment := map.plaza.get_node("Sheet/Contents/RecruitmentPanel") as PanelContainer
	var plaza_exit := map.plaza.get_node("Sheet/Contents/Exit") as Button
	assert(map.plaza.visible and recruitment.size.y > 0)
	var cards := map.plaza.get_node("%Cards") as HBoxContainer
	assert(cards.get_child_count() == 5 and map.plaza.selected_troop == "검병")
	var names := ["검병", "도끼병", "둔기병", "창병", "궁병"]
	for i in names.size():
		var card := cards.get_child(i) as Button
		assert(card.accessibility_name == names[i] and card.size.x == card.size.y)
		card.pressed.emit()
		assert(card.button_pressed and card.button_group.get_pressed_button() == card)
		assert(map.plaza.value_labels["병종 이름"].text == names[i])
		assert(map.plaza.value_labels["HP"].text == ("16" if i == 4 else "20"))
		assert(map.plaza.value_labels["명중률"].text == ("60%" if i == 4 else "75%"))
		assert((card.get_child(0) as TextureRect).texture != null)
		assert(map.plaza.value_labels["이동 속도"].text == "1")
		assert(map.plaza.value_labels["고용 비용"].text == "20")
	var recruit_quantity := map.plaza.get_node("%Quantity") as HSlider
	var starting_balance := map.crowns
	map.crowns = 300
	assert(recruit_quantity.min_value == 1 and recruit_quantity.max_value == 15 and recruit_quantity.editable)
	recruit_quantity.value = 15
	assert(map.plaza.get_node("%QuantityLabel").text == "15명")
	assert(map.plaza.get_node("%TotalCost").text == "300")
	for balance in [39, 19, 0]:
		map.crowns = balance
		var limit := 1 if balance >= 20 else 0
		assert(recruit_quantity.max_value == limit and recruit_quantity.value == limit and not recruit_quantity.editable)
		assert(map.plaza.get_node("%TotalCost").text == str(limit * 20))
	map.crowns = 40
	assert(recruit_quantity.min_value == 1 and recruit_quantity.value == 1 and recruit_quantity.max_value == 2 and recruit_quantity.editable)
	map.crowns = starting_balance
	var stats := map.plaza.get_node("%Stats")
	assert(stats.get_child_count() == 8)
	assert(stats.get_child(-2).get_child(0).text == "이동 속도")
	assert(stats.get_child(-1).get_child(0).text == "고용 비용")
	for row in stats.get_children(): assert(row.size == stats.get_child(0).size)
	var details := recruitment.get_node("Layout/Details")
	assert(details.get_node("Portrait").size.x > 0 and details.get_node("Information").position.x > details.get_node("Portrait").position.x)
	var hire_button := details.get_node("Information/Column/Footer/Recruit") as Button
	assert(not hire_button.disabled and hire_button.text == "고용" and hire_button.size.x == 151)
	assert(recruit_quantity.global_position.y + recruit_quantity.size.y <= hire_button.global_position.y)
	assert(absf(recruit_quantity.get_global_rect().get_center().x - details.get_node("Information").get_global_rect().get_center().x) <= 1)
	assert(absf(plaza_exit.get_global_rect().get_center().x - map.plaza.size.x / 2) <= 1.0)
	assert(plaza_exit.global_position.y >= recruitment.get_global_rect().end.y)
	assert(not map.can_interact_at(Vector2.ZERO))
	recruit_quantity.value = 3
	hire_button.pressed.emit()
	assert(map.crowns == starting_balance - 60 and map.campaign_roster.soldiers.size() == 3)
	map.crowns = starting_balance
	plaza_exit.pressed.emit()
	assert(not map.plaza.visible and map.city_panel.visible and map.clock.city_paused)
	map.city_actions[3].pressed.emit()
	assert(map.plaza.selected_troop == "궁병" and cards.get_child(4).button_pressed)
	map._unhandled_input(cancel)
	assert(not map.plaza.visible and map.city_panel.visible and not map.inventory.visible)
	map.open_troops()
	var popup := map.troops_popup
	popup.edit("궁병")
	popup.create_squad()
	popup.rows[1].slider.value = 2
	popup.create_squad()
	popup.apply_changes()
	assert(map.campaign_roster.squads.size() == 2)
	popup.edit("궁병")
	popup.disband(1)
	popup.back()
	assert(map.campaign_roster.allocation("궁병")[1]["궁병 · T1"] == 2)
	popup.back()
	assert(map.campaign_roster.squads.size() == 1)
	var original := map.unit_position
	var current := map.current_city
	for i in range(3):
		assert(map.city_actions[i].text == ["내성","주점","시장"][i])
		if i>0: assert(map.city_actions[i].position.y > map.city_actions[i-1].position.y)
		map.city_actions[i].pressed.emit()
		assert(map.current_city == current and map.unit_position == original and not map.party_marker.visible)
	assert(map.inventory.visible and map.inventory.market_city == current.id)
	var inv = map.inventory
	assert(inv.window_title.text == "시장" and map.city_title.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT)
	assert(inv.market_grid.columns == 8 and inv.market_grid.get_child_count() == 64)
	assert(not inv.people_section.visible and not inv.middle.visible)
	for i in current.products.size():
		var cell = inv.market_grid.get_child(i)
		assert(cell.item.id == current.products[i] and cell.quantity == map.economy.markets[current.id].stock[cell.item.id] and cell.count_text.text == str(cell.quantity))
	var first = inv.market_grid.get_child(0)
	var bag_slot = inv.slot_grid.get_child(0)
	var initial_stock: int = first.quantity
	var stock: Dictionary = map.economy.markets[current.id].stock
	var id: int = first.item.id
	first.mouse_entered.emit()
	for quantity in [250, 129, 5]:
		stock[id] = quantity
		inv.refresh_market()
		assert(inv.price_text.get_theme_color("font_color") == Color.WHITE)
	stock[id] = initial_stock
	inv.refresh_market()
	var balance := 300
	var price := map.economy.quote(current.id, first.item.id, true)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	balance -= price
	first.gui_input.emit(click)
	balance -= map.economy.quote(current.id, first.item.id, true)
	first.gui_input.emit(click)
	assert(map.crowns == balance and first.quantity == initial_stock - 2 and bag_slot.quantity == 2)
	balance += map.economy.quote(current.id, bag_slot.item.id, false)
	bag_slot.gui_input.emit(click)
	assert(map.crowns == balance and first.quantity == initial_stock - 1 and bag_slot.quantity == 1)
	first.mouse_entered.emit()
	assert(inv.item_popup.visible and inv.item_title.text == first.item.name and inv.quantity_text.text == "수량 : %d" % (initial_stock - 1))
	assert(inv.quantity_text.visible and inv.price_text.text == str(map.economy.quote(current.id, first.item.id, true)))
	bag_slot.mouse_entered.emit()
	assert(inv.price_text.get_theme_color("font_color") == Color.WHITE)
	assert(inv.price_text.text == str(map.economy.quote(current.id, first.item.id, false)))
	map.crowns = 0
	first.mouse_entered.emit()
	assert(inv.price_text.get_theme_color("font_color") == Color("#ff6860"))
	first.gui_input.emit(click)
	assert(map.crowns == 0 and first.quantity == initial_stock - 1 and bag_slot.quantity == 1)
	assert(inv.toast.visible and inv.toast.text == inv.LOW_FUNDS)
	map.crowns = balance
	assert(inv.price_text.get_theme_color("font_color") == Color.WHITE)
	var menu = inv.trade_menu
	var single_cost := map.economy.quote(current.id, id, true)
	var next_cost := map.economy.quote_at_stock(id, true, first.quantity - 1)
	map.crowns = single_cost + next_cost
	click.button_index = MOUSE_BUTTON_LEFT
	first.gui_input.emit(click)
	assert(menu.actions.is_visible_in_tree() and menu.action_button.text == "구매")
	menu.action_button.pressed.emit()
	assert(menu.quantity_panel.is_visible_in_tree() and menu.slider.max_value == 2)
	await process_frame
	assert(menu.one_button.size == menu.max_button.size)
	assert(menu.slider.size.x >= 268)
	assert(menu.confirm_button.global_position.y - menu.amount.get_global_rect().end.y == 17)
	menu.max_button.pressed.emit()
	assert(menu.amount.text == "2")
	menu.one_button.pressed.emit()
	assert(menu.amount.text == "1" and menu.slider.value == 1)
	menu.max_button.pressed.emit()
	assert(menu.amount.text == "2")
	menu.confirm_button.pressed.emit()
	assert(map.crowns == 0 and bag_slot.quantity == 3)
	bag_slot.gui_input.emit(click)
	menu.action_button.pressed.emit()
	assert(menu.slider.max_value == 3 and menu.confirm_button.text == "판매")
	menu.slider.value = 2
	menu.confirm_button.pressed.emit()
	assert(first.quantity == initial_stock - 1 and bag_slot.quantity == 1)
	var sword = CharacterArt.data().weapon_items["one_sword/1"]
	var equipment_slot = inv.slot_grid.get_child(1)
	inv.set_slot_item(1, sword)
	equipment_slot.gui_input.emit(click)
	map._unhandled_input(cancel)
	assert(equipment_slot.item == sword and not menu.visible and inv.visible)
	equipment_slot.gui_input.emit(click)
	menu.action_button.pressed.emit()
	assert(not menu.visible and equipment_slot.item.is_empty())
	var resale = inv.market_grid.get_child(map.economy.markets[current.id].order.size())
	assert(resale.item == sword and resale.quantity == 1)
	resale.gui_input.emit(click)
	menu.action_button.pressed.emit()
	assert(equipment_slot.item == sword and resale.item.is_empty())
	inv.set_slot_item(1, arrow, 4)
	equipment_slot.gui_input.emit(click)
	menu.action_button.pressed.emit()
	assert(menu.slider.max_value == 4)
	menu.slider.value = 4
	menu.confirm_button.pressed.emit()
	assert(resale.item == arrow and resale.quantity == 4)
	resale.gui_input.emit(click)
	menu.action_button.pressed.emit()
	assert(menu.slider.max_value == 4)
	menu.slider.value = 4
	menu.confirm_button.pressed.emit()
	assert(equipment_slot.quantity == 4 and resale.item.is_empty())
	inv.set_slot_item(1, {})
	# Empty a middle market stack, then sell a middle bag stack. Both grids
	# retain the next item's identity, count and position across the row break.
	var middle_slot = inv.market_grid.get_child(7)
	var next_slot = inv.market_grid.get_child(8)
	var next_item = next_slot.item
	var next_count = next_slot.quantity
	var bought_item = middle_slot.item
	map.crowns = 100000
	inv.set_slot_item(1, sword)
	inv.set_slot_item(2, arrow, 4)
	stock[bought_item.id] = 1
	inv.refresh_market()
	click.button_index = MOUSE_BUTTON_RIGHT
	middle_slot.gui_input.emit(click)
	assert(middle_slot.item == next_item and middle_slot.quantity == next_count)
	assert(inv.slot_grid.get_child(3).item == bought_item)
	equipment_slot.gui_input.emit(click)
	assert(equipment_slot.item == arrow and equipment_slot.quantity == 4)
	assert(inv.slot_grid.get_child(2).item == bought_item and inv.slot_grid.get_child(3).item.is_empty())
	inv.slot_grid.get_child(2).gui_input.emit(click)
	assert(stock[bought_item.id] == 1 and middle_slot.item == next_item)
	inv.set_slot_item(1, {})
	map.crowns = balance
	map._unhandled_input(cancel)
	assert(not inv.visible and map.current_city.id == current.id)
	map.open_inventory()
	bag_slot.mouse_entered.emit()
	assert(inv.item_title.text == first.item.name and inv.quantity_text.visible and inv.middle.visible)
	assert(inv.price_text.text == str(int(bag_slot.item.price)))
	inv.hide()
	map.city_actions.back().pressed.emit()
	assert(map.current_city.is_empty() and map.party_marker.visible and not map.city_panel.visible)
	assert(map.unit_position == original and not map.moving, "Exit button must restore the party without issuing travel")
	map.enter_city(current)
	assert(map.plaza.selected_troop == "검병" and cards.get_child(0).button_pressed)
	mouse(map,Vector2(200,400),MOUSE_BUTTON_RIGHT)
	assert(map.current_city == current and map.unit_position == original, "Panel clicks cannot issue map orders")
	map.update_world_cursor(Vector2(200,400))
	assert(not map.entrance_cursor_active and not map.blocked_cursor)
	root.size = Vector2i(960,720)
	await process_frame
	await process_frame
	assert(map.city_panel.size.x == 320 and map.city_panel.get_global_rect().end.y == 702)
	for action in map.city_actions: assert(action.size.x == 228)
	# A battle round trip preserves the occupied city and hidden party.
	game.enter_battle_from_world(map.live_parties[0])
	await process_frame
	game.show_world()
	await process_frame
	map = game.world
	assert(map.campaign_roster.allocation("궁병")[1]["궁병 · T1"] == 2)
	map.set_process(false)
	map.set_physics_process(false)
	map.escape_remaining = INF # Exercise these travel routes independently of random encounters.
	assert(map.current_city.id == current.id and map.city_panel.visible and not map.party_marker.visible)
	assert(map.clock.speed == 0 and map.clock.travel_speed == 4)
	map.open_market()
	assert(map.inventory.market_grid.get_child(0).quantity == initial_stock - 1 and map.inventory.slot_grid.get_child(0).quantity == 1)
	assert(map.crowns == balance)
	map.inventory.hide()
	print("PASS: city stock, shared bag and tooltip quantities, purchase/sale prices, insufficient funds and battle continuity")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	map._unhandled_input(escape)
	assert(game.campaign_menu.visible and game.campaign_menu.mode == "options")
	game.campaign_menu.back()
	map.city_actions.back().pressed.emit()
	assert(map.clock.speed == 4)
	assert(map.current_city.is_empty() and map.party_marker.visible and not map.city_panel.visible)
	print("PASS: 80%-width centered buttons, city exit and Escape menu, placeholder button order/no effects, UI input isolation, panel resize, battle return and Escape exit")
	# A new valid travel order cancels entry; invalid terrain preserves the valid order.
	map.restore_travel(map.spawn_position,map.spawn_position,3)
	map.issue_city_entry(map.cities[1])
	var pending := map.pending_city
	var destination := map.destination
	map.issue_move(Vector2(1264,624)) # River.
	assert(map.pending_city == pending and map.destination == destination)
	var field := map.spawn_position+Vector2(80,0)
	map.issue_move(field)
	assert(map.pending_city.is_empty())
	for i in range(180): map._physics_process(1.0/60.0)
	assert(map.unit_position.is_equal_approx(field) and map.current_city.is_empty() and map.party_marker.visible)
	map.issue_city_entry(map.cities[1])
	walk_to_city(map)
	map.issue_move(field)
	assert(map.current_city.is_empty() and not map.city_panel.visible and map.party_marker.visible and map.moving)
	# A city already at the current position opens immediately; ordinary travel through it does not.
	map.restore_travel(map.city_entry_point(map.cities[1]),map.spawn_position,3)
	map.issue_city_entry(map.cities[1])
	assert(not map.current_city.is_empty() and not map.moving)
	map.update_world_cursor(Vector2(640,42),true)
	assert(not map.entrance_cursor_active)
	game.show_creation()
	await process_frame
	print("PASS: replacement/cancelled entry orders, no premature entry, immediate same-position entry and cursor cleanup")
	quit()
