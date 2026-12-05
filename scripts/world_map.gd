class_name WorldMap
extends BattleMap
## Native-pixel campaign prototype; shared camera/movement, always-selected party.
const TERRAIN = preload("res://assets/world/imperial_world.png")
const WORLD_CAMERA_SPEED := 840.0
const PartyMarker = preload("res://scripts/world_party_marker.gd")
var party_marker: WorldPartyMarker
var character_appearance: Dictionary = CharacterArt.defaults()
var terrain: Node2D
const Economy = preload("res://scripts/campaign_economy.gd")
var economy: Economy
var cities: Array = []
var spawn_position := Vector2.ZERO
var navigation := WorldNavigation.new()
var route_points := PackedVector2Array()
var route_index := 0
var blocked_cursor := false
var pointer_inside := true
var hud_controls: Array[Control] = []
var city_popup: PanelContainer
var city_lord := Label.new()
var city_title: Label
var hovered_city: Dictionary = {}
var pending_city: Dictionary = {}
var current_city: Dictionary = {}
var entrance_cursor_active := false
var city_entry_cache: Dictionary = {}
var city_panel: PanelContainer
var plaza: ColorRect = preload("res://city_plaza.tscn").instantiate()
var campaign_roster := preload("res://scripts/campaign_roster.gd").new()
var character_age := 20
var character_info: ColorRect = preload("res://character_info.tscn").instantiate()
var troops_popup := preload("res://scripts/world_troops.gd").new()
var city_panel_title: Label
var city_actions: Array[Button] = []
var inventory := preload("res://scripts/world_inventory.gd").new()
const CITY_PANEL_WIDTH := 320
const CITY_BUTTON_WIDTH := 228
const STARTING_CROWNS := 300
var balance_label := Label.new()
var crowns := STARTING_CROWNS:
	set(value):
		crowns = value
		if is_node_ready():
			balance_label.text = str(crowns)
			plaza.update_balance(crowns)
			if not inventory.market_city.is_empty(): inventory.update_balance(crowns)
var hero_hp := BattleUnit.HERO_HP
var status_panel := PanelContainer.new()
signal options_requested
signal bandit_encounter(party: Dictionary)
var bandit_parties: Array[Dictionary] = []
var live_parties: Array[Dictionary] = []
var encounter_party: Dictionary
var hover_details := Label.new()
var hovered_bandit: Dictionary
var bandit_popup := PanelContainer.new()
const CONTACT_DISTANCE := PartyMarker.SIZE.x * PartyMarker.DISPLAY_SCALE
const ESCAPE_SECONDS := 2.0
var encounter_dialog: ColorRect = preload("res://bandit_encounter.tscn").instantiate()
var escape_remaining := 0.0
var minimap: Control
var hp_label := Label.new()
var menu_bar := HBoxContainer.new()
var clock := preload("res://scripts/world_clock.gd").new()
var city_overlay: CanvasLayer

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/world_layout.json"))
	map_size = Vector2(layout.size[0],layout.size[1])
	spawn_position = Vector2(layout.spawn[0],layout.spawn[1])
	navigation.configure(layout.navigation)
	zoom_level = 3.0
	selected = true
	terrain = Node2D.new()
	terrain.show_behind_parent = true
	add_child(terrain)
	for chunk in layout.chunks:
		var tile := Sprite2D.new()
		tile.texture = load("res://assets/world/" + chunk.file)
		tile.centered = false
		tile.position = Vector2(chunk.position[0],chunk.position[1])
		terrain.add_child(tile)
	cities = layout.cities
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/trade_catalog.json"))
	for city: Dictionary in cities:
		city.merge(catalog.cities[city.id], true)
	for goods: Dictionary in catalog.goods:
		goods.id = int(goods.id)
		inventory.goods_by_id[goods.id] = goods
	create_city_popup()
	create_bandits()
	party_marker = PartyMarker.new()
	party_marker.name = "PartyMarker"
	party_marker.setup(character_appearance)
	add_child(party_marker)
	player_sprite = party_marker.portrait
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	camera.limit_smoothed = false
	camera.limit_right = int(map_size.x)
	camera.limit_bottom = int(map_size.y)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.position = spawn_position
	add_child(camera)
	camera.make_current()
	resize_map()
	unit_position = spawn_position
	destination = unit_position
	if economy == null:
		economy = Economy.new()
		economy.initialize(cities, inventory.goods_by_id)
	inventory.economy = economy
	update_sprite()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	Input.set_custom_mouse_cursor(make_entrance_cursor(),Input.CURSOR_CROSS,Vector2(24,16))
	city_overlay.add_child(clock)
	create_city_panel()
	create_world_menu()
	plaza.theme = city_panel.theme
	city_overlay.add_child(plaza)
	plaza.update_balance(crowns)
	var troops_layer := CanvasLayer.new()
	troops_layer.layer = 21 # Above the world pause notice.
	add_child(troops_layer)
	troops_popup.roster = campaign_roster
	troops_layer.add_child(troops_popup)
	character_info.theme = status_panel.theme
	troops_layer.add_child(character_info)
	troops_layer.add_child(encounter_dialog)
	encounter_dialog.theme = GameUITheme.build()
	encounter_dialog.get_node("%Fight").pressed.connect(confirm_battle)
	encounter_dialog.get_node("%Flee").pressed.connect(flee_encounter)
	plaza.hire_requested.connect(hire_soldiers)
	Input.set_custom_mouse_cursor(make_blocked_cursor(),Input.CURSOR_FORBIDDEN,Vector2(12,12))
	get_viewport().size_changed.connect(resize_map)

func create_world_menu() -> void:
	status_panel.theme = GameUITheme.build()
	status_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	status_panel.add_theme_stylebox_override("panel", GameUITheme.panel_style(8))
	city_overlay.add_child(status_panel)
	var stats := HBoxContainer.new()
	status_panel.add_child(stats)
	hp_label.text = str(hero_hp)
	balance_label.text = str(crowns)
	add_status_value(stats, hp_label, preload("res://assets/ui/world/heart.png"), "HP")
	add_status_value(stats, balance_label, preload("res://assets/ui/silver_crown.png"), "크라운")

	menu_bar.theme = status_panel.theme
	menu_bar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	menu_bar.add_theme_constant_override("separation", 4)
	city_overlay.add_child(menu_bar)
	var icons := {
		"캐릭터": preload("res://assets/ui/world/character.png"),
		"인벤토리": preload("res://assets/ui/world/inventory.png"),
		"부대": preload("res://assets/ui/world/troops.png"),
		"저널": preload("res://assets/ui/world/journal.png"),
	}
	for title: String in icons:
		var action := Button.new()
		action.icon = icons[title]
		action.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		action.custom_minimum_size = Vector2(48, 48)
		action.focus_mode = Control.FOCUS_NONE
		action.tooltip_text = title
		action.accessibility_name = title
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var style := GameUITheme.button_style(state)
			style.set_content_margin_all(6)
			action.add_theme_stylebox_override(state, style)
			action.add_theme_color_override("icon_" + state + "_color", Color.WHITE)
		menu_bar.add_child(action)
		if title == "캐릭터":
			action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			action.pressed.connect(open_character_info)
		elif title == "인벤토리":
			action.tooltip_text = "인벤토리 (I)"
			action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			action.pressed.connect(open_inventory)
		elif title == "부대":
			action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			action.pressed.connect(open_troops)
	city_overlay.add_child(inventory)
	inventory.setup(character_appearance, hero_hp)
	inventory.trade_requested.connect(func(slot, count): crowns += inventory.trade(slot, crowns, count))

func add_status_value(row: HBoxContainer, label: Label, texture: Texture2D, title: String) -> void:
	var group := HBoxContainer.new()
	group.alignment = BoxContainer.ALIGNMENT_CENTER
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_theme_constant_override("separation", 8)
	group.tooltip_text = title
	row.add_child(group)
	var icon := TextureRect.new()
	icon.texture = texture
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_child(icon)
	label.accessibility_name = title
	group.add_child(label)

func setup_navigation(overview: Control) -> void:
	minimap = overview
	hud_controls.assign([clock, status_panel, menu_bar, overview])
	get_viewport().size_changed.connect(layout_world_hud)
	layout_world_hud()

func layout_world_hud() -> void:
	if not is_inside_tree(): return
	var viewport := get_viewport_rect().size
	if viewport.x <= 0 or viewport.y <= 0: return
	var factor := minf(1.0, viewport.x / 640.0)
	var width := viewport.x / factor
	var margin := 18.0
	var gap := 8.0
	var menu_x := width - margin - menu_bar.get_combined_minimum_size().x
	var clock_width := clock.get_combined_minimum_size().x
	var centered_x := roundf((width - clock.DATE_WIDTH) / 2)
	var mini_x := width - margin - minimap.size.x
	var clock_x := minf(centered_x, minf(menu_x, mini_x) - gap - clock_width)
	var mini_y := margin + menu_bar.get_combined_minimum_size().y + gap
	var clock_y := margin
	var status_width := minf(400, clock_x - margin - gap)
	if status_width < minimap.size.x:
		status_width = minf(400, menu_x - margin - gap)
		clock_y = margin + 52 + gap
	for control in hud_controls:
		control.scale = Vector2.ONE * factor
	menu_bar.position = Vector2(menu_x, margin) * factor
	status_panel.position = Vector2(margin, margin) * factor
	status_panel.size = Vector2(status_width, 52)
	minimap.position = Vector2(mini_x, mini_y) * factor
	clock.position = Vector2(clock_x, clock_y) * factor
	var city_top := status_panel.get_global_rect().end.y + gap * factor
	if clock.position.x < (margin + CITY_PANEL_WIDTH) * factor:
		city_top = maxf(city_top, clock.get_global_rect().end.y + gap * factor)
	layout_city_panel(Vector2(margin * factor, city_top), viewport.y - margin * factor - city_top, factor)

func open_plaza() -> void:
	if current_city.is_empty(): return
	pan_keys.clear()
	city_popup.hide()
	plaza.show()

func open_market() -> void:
	if current_city.is_empty(): return
	pan_keys.clear()
	city_popup.hide()
	inventory.open_market(current_city, crowns)

func hire_soldiers(kind: String, quantity: int) -> void:
	if not plaza.visible or current_city.is_empty() or not plaza.TROOPS.has(kind) or quantity < 1: return
	var cost: int = plaza.TROOPS[kind]["고용 비용"] * quantity
	if cost > crowns: return
	campaign_roster.hire(kind, "궁병" if kind == "궁병" else "보병", quantity)
	crowns -= cost

func open_character_info() -> void:
	pan_keys.clear()
	city_popup.hide()
	bandit_popup.hide()
	var portrait := character_info.get_node("%Portrait") as TextureRect
	if portrait.texture == null:
		var idle := character_frames.get_frame_texture("idle", 0)
		var cropped := AtlasTexture.new()
		cropped.atlas = idle
		cropped.region = Rect2(idle.get_image().get_used_rect().grow(3))
		portrait.texture = cropped
	character_info.set_profile(character_name, character_age, character_appearance.gender)
	character_info.show()

func open_troops() -> void:
	pan_keys.clear()
	city_popup.hide()
	troops_popup.open()

func open_inventory() -> void:
	pan_keys.clear()
	city_popup.hide()
	inventory.open()

func playable_rect() -> Rect2:
	return Rect2(Vector2(18,32),map_size-Vector2(36,50))

func screen_playable_rect() -> Rect2:
	return Rect2(Vector2.ZERO,viewport_size)

func update_sprite() -> void:
	party_marker.place(unit_position)

func set_moving(value: bool) -> void:
	moving = value
	party_marker.freeze_portrait()
	status_changed.emit()

func can_move_to(point: Vector2) -> bool:
	return playable_rect().has_point(point) and navigation.reachable(unit_position,point)

func issue_move(point: Vector2) -> void:
	# Reject blocked/unreachable orders without cancelling an existing valid route.
	if encounter_dialog.visible or not can_move_to(point): return
	var path := navigation.route(unit_position,point)
	if path.is_empty(): return
	pending_city = {}
	exit_city()
	destination = point
	route_points = path
	route_index = 0
	marker_time = 0.8
	set_moving(unit_position.distance_to(destination)>0.25)
	queue_redraw()

func _physics_process(delta: float) -> void:
	if encounter_dialog.visible: return
	escape_remaining = maxf(0.0, escape_remaining - delta)
	var direction := Vector2(int(pan_keys.get(KEY_D,false))-int(pan_keys.get(KEY_A,false)),int(pan_keys.get(KEY_S,false))-int(pan_keys.get(KEY_W,false)))
	pan_camera(direction,delta)
	var simulation_delta := delta * clock.speed
	if simulation_delta <= 0: return
	var check_contact := escape_remaining <= 0.0 and current_city.is_empty() and not live_parties.is_empty()
	if check_contact:
		var touching := bandit_at(unit_position, CONTACT_DISTANCE + 0.001)
		if not touching.is_empty():
			open_encounter(touching)
			return
	clock.advance(simulation_delta)
	var remaining := MOVE_SPEED * simulation_delta
	while moving and remaining>0:
		var target := route_points[route_index]
		if check_contact:
			var next := unit_position.move_toward(target, remaining)
			var first_hit := INF
			var hit_party: Dictionary
			for party in live_parties:
				var hit := Geometry2D.segment_intersects_circle(unit_position, next, party.position, CONTACT_DISTANCE)
				if hit >= 0 and hit < first_hit:
					first_hit = hit
					hit_party = party
			if not hit_party.is_empty():
				unit_position = unit_position.lerp(next, first_hit)
				update_sprite()
				open_encounter(hit_party)
				return
		var distance := unit_position.distance_to(target)
		if distance<=remaining:
			unit_position = target
			remaining -= distance
			route_index += 1
			if route_index>=route_points.size(): set_moving(false)
		else:
			unit_position = unit_position.move_toward(target,remaining)
			remaining = 0
		update_sprite()
		queue_redraw()
	finish_city_arrival()
	if marker_time>0:
		marker_time = maxf(0,marker_time-simulation_delta)
		queue_redraw()

static func make_blocked_cursor() -> ImageTexture:
	var image := Image.create(24,24,false,Image.FORMAT_RGBA8)
	for y in range(3,21):
		for x in range(3,21):
			var distance := mini(absi(x-y),absi(x+y-23))
			if distance<=3: image.set_pixel(x,y,Color("4c1820") if distance==3 else Color("f04444"))
	return ImageTexture.create_from_image(image)

func cursor_blocked_at(screen_point: Vector2) -> bool:
	return can_interact_at(screen_point) and not can_move_to(screen_to_world(screen_point))

func _process(_delta: float) -> void:
	var point := get_viewport().get_mouse_position()
	var hovered := get_viewport().gui_get_hovered_control()
	var over_ui := is_instance_valid(hovered) and hovered.mouse_filter!=Control.MOUSE_FILTER_IGNORE
	update_city_hover(point,over_ui)
	update_bandit_hover(point, over_ui)
	update_world_cursor(point,over_ui)

func _notification(what: int) -> void:
	super._notification(what)
	if what in [NOTIFICATION_WM_MOUSE_EXIT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		pointer_inside = false
		if is_instance_valid(city_popup): city_popup.hide()
		if is_instance_valid(bandit_popup): bandit_popup.hide()
		hovered_city = {}
		blocked_cursor = false
		entrance_cursor_active = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	elif what in [NOTIFICATION_WM_MOUSE_ENTER,NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		pointer_inside = true

func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	Input.set_custom_mouse_cursor(null,Input.CURSOR_FORBIDDEN)
	Input.set_custom_mouse_cursor(null,Input.CURSOR_CROSS)

func _draw() -> void:
	# The portrait token replaces the battlefield body, ground shadow and selection ring.
	if marker_time > 0:
		var color := Color("f0dfaa")
		color.a = minf(1,marker_time*3)
		var point := destination.round()
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_line(point+direction*3,point+direction*8,color,1,false)

func clamp_camera() -> void:
	# A window wider than the map (e.g. 4K) must still never expose its outside.
	var previous_zoom := zoom_level
	zoom_level = maxf(zoom_level,maxf(viewport_size.x/map_size.x,viewport_size.y/map_size.y))
	super.clamp_camera()
	if not is_equal_approx(previous_zoom,zoom_level): status_changed.emit()

func pan_camera(direction: Vector2, delta: float) -> void:
	var arrows := Vector2(int(pan_keys.get(KEY_RIGHT,false))-int(pan_keys.get(KEY_LEFT,false)),int(pan_keys.get(KEY_DOWN,false))-int(pan_keys.get(KEY_UP,false)))
	var combined := direction + arrows
	if combined == Vector2.ZERO: return
	camera.position += combined.normalized() * WORLD_CAMERA_SPEED * delta / zoom_level
	clamp_camera()

func _unhandled_input(event: InputEvent) -> void:
	if encounter_dialog.visible:
		get_viewport().set_input_as_handled()
		return
	if character_info.visible:
		if event.is_action_pressed("ui_cancel"): character_info.hide()
		get_viewport().set_input_as_handled()
		return
	if troops_popup.visible or plaza.visible:
		if event.is_action_pressed("ui_cancel"):
			if troops_popup.visible: troops_popup.back()
			else: plaza.hide()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event.keycode == KEY_I or event.physical_keycode == KEY_I) and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
			if inventory.visible:
				inventory.hide()
			else:
				open_inventory()
			get_viewport().set_input_as_handled()
			return
	if inventory.visible:
		if event.is_action_pressed("ui_cancel"):
			if inventory.trade_menu.visible: inventory.trade_menu.hide()
			else: inventory.hide()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse and not can_interact_at(event.position): return
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code == KEY_ESCAPE and event.pressed and not event.echo:
			pan_keys.clear()
			options_requested.emit()
			get_viewport().set_input_as_handled()
			return
		if code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			pan_keys[code] = event.pressed
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		var party := bandit_at(screen_to_world(event.position))
		if not party.is_empty():
			issue_move(party.position)
			get_viewport().set_input_as_handled()
			return
		var city := city_at(screen_to_world(event.position))
		if not city.is_empty():
			issue_city_entry(city)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			issue_move(screen_to_world(event.position))
			get_viewport().set_input_as_handled()
			return
	# Left click never deselects or starts a battle-style selection rectangle.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT: return
	super._unhandled_input(event)

func restore_travel(position_in_world: Vector2, camera_position: Vector2, zoom: float, city_id := "") -> void:
	pending_city = {}
	exit_city()
	unit_position = clamp_point(position_in_world) if navigation.open_cell(navigation.cell_at(clamp_point(position_in_world))) else spawn_position
	destination = unit_position
	route_points.clear()
	route_index = 0
	set_moving(false)
	zoom_level = clampf(zoom,MIN_ZOOM,MAX_ZOOM)
	camera.position = camera_position
	clamp_camera()
	update_sprite()
	for city: Dictionary in cities:
		if city.id == city_id and city_bounds(city).has_point(unit_position): enter_city(city)

func can_interact_at(point: Vector2) -> bool:
	if encounter_dialog.visible or character_info.visible or troops_popup.visible or plaza.visible or inventory.visible: return false
	if not screen_playable_rect().has_point(point): return false
	if is_instance_valid(city_panel) and city_panel.visible and city_panel.get_global_rect().has_point(point): return false
	for control in hud_controls:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(point): return false
	return true

func open_encounter(party: Dictionary) -> void:
	encounter_party = party
	pending_city = {}
	route_points.clear()
	route_index = 0
	destination = unit_position
	set_moving(false)
	marker_time = 0
	pan_keys.clear()
	city_popup.hide()
	bandit_popup.hide()
	encounter_dialog.show()
	encounter_dialog.get_node("%Fight").grab_focus()
	clock.set_encounter_paused(true)

func confirm_battle() -> void:
	var fight: Button = encounter_dialog.get_node("%Fight")
	if not encounter_dialog.visible or fight.disabled: return
	fight.disabled = true
	encounter_dialog.get_node("%Flee").disabled = true
	bandit_encounter.emit(encounter_party)

func flee_encounter() -> void:
	if not encounter_dialog.visible: return
	escape_remaining = ESCAPE_SECONDS
	encounter_party = {}
	encounter_dialog.hide()
	clock.set_encounter_paused(false)

func create_bandits() -> void:
	if bandit_parties.is_empty():
		bandit_parties = preload("res://scripts/bandit_party.gd").generate(self)
	for party in bandit_parties:
		if party.soldiers.is_empty() and party.chief.hp <= 0: continue
		live_parties.append(party)
		var marker := PartyMarker.new()
		marker.setup(campaign_roster.appearance_of(party.chief))
		marker.get_node("wObj1").modulate = Color("ef785c")
		add_child(marker)
		marker.place(party.position)
	bandit_popup.theme = GameUITheme.build()
	bandit_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bandit_popup.add_theme_stylebox_override("panel", GameUITheme.panel_style(12))
	city_overlay.add_child(bandit_popup)
	var contents := VBoxContainer.new()
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bandit_popup.add_child(contents)
	var title := Label.new()
	title.text = "도적"
	contents.add_child(title)
	var divider := HSeparator.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(divider)
	contents.add_child(hover_details)
	bandit_popup.hide()

func bandit_at(point: Vector2, radius := 13.0) -> Dictionary:
	for party in live_parties:
		if point.distance_squared_to(party.position) <= radius * radius: return party
	return {}

func update_bandit_hover(point: Vector2, over_ui: bool) -> void:
	var party := bandit_at(screen_to_world(point)) if pointer_inside and not over_ui and can_interact_at(point) else {}
	bandit_popup.visible = not party.is_empty()
	if bandit_popup.visible:
		if not is_same(hovered_bandit, party):
			hovered_bandit = party
			hover_details.text = preload("res://scripts/bandit_party.gd").description(party)
			bandit_popup.reset_size()
		bandit_popup.position = (point + Vector2(18, 16)).clamp(Vector2(6,6), (viewport_size-bandit_popup.size-Vector2(6,6)).max(Vector2(6,6)))

func create_city_popup() -> void:
	city_overlay = CanvasLayer.new()
	city_overlay.layer = 11
	add_child(city_overlay)
	city_popup = PanelContainer.new()
	city_popup.name = "CityPopup"
	city_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	city_popup.custom_minimum_size = Vector2(240,112)
	city_popup.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	city_popup.add_theme_stylebox_override("panel",GameUITheme.panel_style(14))
	city_popup.theme = GameUITheme.build()
	city_overlay.add_child(city_popup)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation",10)
	city_popup.add_child(content)
	city_title = Label.new()
	city_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	city_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	city_title.add_theme_color_override("font_color",GameUITheme.INK)
	content.add_child(city_title)
	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := StyleBoxLine.new()
	line.color = GameUITheme.BUTTON_BORDER
	line.thickness = 1
	rule.add_theme_stylebox_override("separator",line)
	content.add_child(rule)
	city_lord.name = "Lord"
	city_lord.mouse_filter = Control.MOUSE_FILTER_IGNORE
	city_lord.add_theme_color_override("font_color",GameUITheme.INK)
	content.add_child(city_lord)
	city_popup.hide()

func update_city_hover(screen_point: Vector2, over_ui := false) -> void:
	hovered_city = {}
	if pointer_inside and not over_ui and can_interact_at(screen_point):
		hovered_city = city_at(screen_to_world(screen_point))
	if not hovered_city.is_empty() and hovered_city.id == current_city.get("id",""): hovered_city = {}
	if hovered_city.is_empty():
		city_popup.hide()
		return
	city_title.text = display_city_name(hovered_city)
	city_lord.text = "영주 : %s" % hovered_city.lord
	city_popup.size = city_popup.get_combined_minimum_size()
	var position := screen_point+Vector2(18,18)
	if position.x+city_popup.size.x > viewport_size.x-8: position.x = screen_point.x-city_popup.size.x-18
	if position.y+city_popup.size.y > viewport_size.y-8: position.y = screen_point.y-city_popup.size.y-18
	city_popup.position = position.clamp(Vector2(8,8),(viewport_size-city_popup.size-Vector2(8,8)).max(Vector2(8,8)))
	city_popup.show()

static func city_bounds(city: Dictionary) -> Rect2:
	var dimensions := Vector2(city["size"][0],city["size"][1])
	return Rect2(Vector2(city.position[0],city.position[1])-dimensions*0.5,dimensions)

static func display_city_name(city: Dictionary) -> String:
	var value: String = city.name
	return "도시 "+value if value.is_valid_int() else value

func city_at(point: Vector2) -> Dictionary:
	for city: Dictionary in cities:
		if city_bounds(city).has_point(point): return city
	return {}

func city_entry_point(city: Dictionary) -> Vector2:
	var cell := navigation.cell_at(unit_position)
	if not navigation.open_cell(cell): return Vector2.INF
	var component := navigation.components[navigation.index(cell)]
	var key := str(city.id)+":"+str(component)
	if city_entry_cache.has(key): return city_entry_cache[key]
	var center := Vector2(city.position[0],city.position[1])
	var chosen := center if can_move_to(center) else Vector2.INF
	if chosen == Vector2.INF:
		# Choose an actual reachable point inside the city, never teleport across terrain.
		var bounds := city_bounds(city)
		var first := navigation.cell_at(bounds.position)
		var last := navigation.cell_at(bounds.end-Vector2.ONE)
		var best := INF
		for y in range(first.y,last.y+1):
			for x in range(first.x,last.x+1):
				var point := (Vector2(x,y)+Vector2.ONE*0.5)*navigation.cell_size
				if bounds.has_point(point) and can_move_to(point) and point.distance_squared_to(center)<best:
					chosen = point
					best = point.distance_squared_to(center)
	city_entry_cache[key] = chosen
	return chosen

func issue_city_entry(city: Dictionary) -> void:
	var point := city_entry_point(city)
	if point == Vector2.INF: return
	issue_move(point)
	if not destination.is_equal_approx(point): return
	pending_city = city
	finish_city_arrival()

func finish_city_arrival() -> void:
	if moving or pending_city.is_empty(): return
	var city := pending_city
	pending_city = {}
	if unit_position.distance_to(destination)<=0.25 and city_bounds(city).has_point(unit_position): enter_city(city)

func enter_city(city: Dictionary) -> void:
	if city.id != current_city.get("id", ""):
		plaza.select_troop(plaza.DEFAULT_TROOP)
	current_city = city
	clock.set_city_paused(true)
	marker_time = 0.0
	party_marker.hide()
	city_popup.hide()
	city_panel_title.text = display_city_name(city)
	city_panel.show()
	queue_redraw()

func exit_city() -> void:
	plaza.hide()
	current_city = {}
	clock.set_city_paused(false)
	if is_instance_valid(city_panel): city_panel.hide()
	if is_instance_valid(party_marker): party_marker.show()

func create_city_panel() -> void:
	city_panel = PanelContainer.new()
	city_panel.name = "CityPanel"
	city_panel.theme = GameUITheme.build()
	city_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	city_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	city_overlay.add_child(city_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",14)
	city_panel.add_child(content)
	city_panel_title = Label.new()
	city_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	city_panel_title.add_theme_font_size_override("font_size",24)
	content.add_child(city_panel_title)
	content.add_child(HSeparator.new())
	for caption in ["내성","주점","시장","광장","나가기"]:
		var action := Button.new()
		action.text = caption
		action.custom_minimum_size = Vector2(CITY_BUTTON_WIDTH, 52)
		action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		action.focus_mode = Control.FOCUS_NONE
		action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		content.add_child(action)
		city_actions.append(action)
		if caption == "나가기": action.pressed.connect(exit_city)
		if caption == "시장": action.pressed.connect(open_market)
		if caption == "광장": action.pressed.connect(open_plaza)
	city_panel.hide()

func layout_city_panel(origin: Vector2, height: float, hud_scale: float) -> void:
	var factor := minf(hud_scale, maxf(1, height) / city_panel.get_combined_minimum_size().y)
	city_panel.scale = Vector2.ONE * factor
	city_panel.position = origin
	city_panel.size = Vector2(CITY_PANEL_WIDTH, maxf(1, height) / factor)

func refresh_attack_cursor() -> void:
	# World hover owns its cursor; inherited mouse handling must not restore the arrow.
	pass

func update_world_cursor(point: Vector2, over_ui := false) -> void:
	var valid := pointer_inside and not over_ui and can_interact_at(point)
	var city := city_at(screen_to_world(point)) if valid else {}
	var entering: bool = not city.is_empty() and city.id != current_city.get("id","") and city_entry_point(city) != Vector2.INF
	var blocked: bool = valid and not entering and cursor_blocked_at(point)
	if entering != entrance_cursor_active or blocked != blocked_cursor:
		entrance_cursor_active = entering
		blocked_cursor = blocked
		Input.set_default_cursor_shape(Input.CURSOR_CROSS if entering else (Input.CURSOR_FORBIDDEN if blocked else Input.CURSOR_ARROW))

static func make_entrance_cursor() -> ImageTexture:
	var image := Image.create(32,32,false,Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(18,2,13,28),GameUITheme.BORDER)
	image.fill_rect(Rect2i(21,5,7,22),GameUITheme.IVORY)
	image.fill_rect(Rect2i(23,6,5,21),GameUITheme.INK)
	image.fill_rect(Rect2i(16,28,16,3),GameUITheme.BORDER)
	var arrow: Dictionary = {}
	for y in range(7,26):
		for x in range(2,25):
			if (x<16 and y>=14 and y<=18) or (x>=16 and absi(y-16)<=24-x): arrow[Vector2i(x,y)] = true
	for point: Vector2i in arrow:
		var edge := false
		for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if not arrow.has(point+step): edge = true
		image.set_pixelv(point,GameUITheme.BORDER if edge else GameUITheme.IVORY)
	return ImageTexture.create_from_image(image)
