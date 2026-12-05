class_name BattleMap
extends Node2D
signal status_changed
signal pause_changed(paused: bool)
const Ground = preload("res://scripts/battle_ground.gd")
const March = preload("res://scripts/battle_march.gd")
const Combat = preload("res://scripts/battle_combat.gd")
const Layout = preload("res://scripts/formation_layout.gd")
const ATTACK_CURSOR = preload("res://assets/ui/attack_cursor.svg")
const MOVE_SPEED := 76.0
const DRAG_THRESHOLD := 4.0
const MAP_SIZE := Vector2(2560,1600)
const CAMERA_SPEED := 420.0
const MIN_ZOOM := 1.0
const MAX_ZOOM := 3.0
const ZOOM_STEP := 0.25
const BODY_CENTER_X := CharacterArt.BODY_ORIGIN.x + 16
const INFANTRY_COLUMNS := 4
const INFANTRY_ROWS := 5
const FORMATION_SPACING := Vector2(25, 18)
const DEPLOYMENT_OFFSET := 440.0
const CONTACT_SIZE := Vector2(5, 5)
const BODY_CENTER_FROM_FEET := Vector2(0, -13)
const HUD_LAYER := 10
const ALLIED_ROUTE_COLOR := Color("58a6ff")
const ENEMY_ROUTE_COLOR := Color("ff625f")

var friendlies: Array[BattleUnit] = []
var infantry: Array[BattleUnit] = []
var archers: Array[BattleUnit] = []
var joint_members: Array[BattleUnit] = []
var enemies: Array[BattleUnit] = []
var hero_group: Array[BattleUnit] = []
var selection: Array[BattleUnit] = []
const Campaign = preload("res://scripts/campaign_roster.gd")
const TroopData = preload("res://scripts/city_plaza.gd")
var campaign: Campaign
var encounter: Dictionary
var hero_spawn := MAP_SIZE * 0.5 + Vector2(-DEPLOYMENT_OFFSET + 84, 0)
var starting_hp := BattleUnit.HERO_HP
var frame_cache := {}
var groups := {}
var group_titles := {}
var allied_keys: Array[String] = []
var enemy_keys: Array[String] = []
var ranged_keys: Array[String] = []
var packed_counts := {}
var reform_anchors: Dictionary = {}
var joint_order := false
var battle_paused := false
var standard: AnimatedSprite2D # Infantry flag retained for existing callers.
var standards: Dictionary = {}
var roster: ScrollContainer
var order_marker := Vector2.ZERO
var character_frames: SpriteFrames
var character_name := "여행자"
var player_sprite: AnimatedSprite2D
var ground: BattleGround
var unit_position := Vector2.ZERO
var destination := Vector2.ZERO
var selected := false
var moving := false
var dragging := false
var drag_origin := Vector2.ZERO
var drag_end := Vector2.ZERO
var marker_time := 0.0
var map_size := MAP_SIZE
var viewport_size := Vector2.ZERO
var camera: Camera2D
var zoom_level := MIN_ZOOM
var pan_keys: Dictionary = {}
var march: RefCounted
var combat: RefCounted
var selection_ring: Texture2D
var formation_pressed := false
var formation_origin := Vector2.ZERO
var formation_screen_start := Vector2.ZERO
var preview_targets := {}
var pointer_screen := Vector2(-1, -1)
var attack_cursor_active := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground = Ground.new()
	ground.show_behind_parent = true
	add_child(ground)
	var units := Node2D.new()
	units.name = "Units"
	units.y_sort_enabled = true
	add_child(units)
	combat = Combat.new(self)
	march = March.new(self)
	selection_ring = make_selection_ring()
	Input.set_custom_mouse_cursor(ATTACK_CURSOR, Input.CURSOR_CROSS, Vector2(27, 5))
	var hero := BattleUnit.new()
	hero.max_hp = BattleUnit.HERO_HP
	hero.hp = starting_hp
	hero.squad_key = "hero"
	hero.attack_damage = BattleUnit.HERO_DAMAGE
	hero.accuracy = BattleUnit.HERO_ACCURACY
	player_sprite = hero
	player_sprite.sprite_frames = character_frames
	player_sprite.centered = false
	player_sprite.scale = Vector2.ONE
	units.add_child(player_sprite)
	friendlies.append(hero)
	hero_group.append(hero)
	register_group("hero", hero_group, character_name)
	deploy_forces(units)
	create_standard()
	var roster_layer := CanvasLayer.new()
	roster_layer.layer = HUD_LAYER + 2
	add_child(roster_layer)
	roster = preload("res://scripts/battle_roster.gd").new()
	roster.battle = self
	roster_layer.add_child(roster)
	ground.generate(Vector2i(map_size))
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	camera.limit_smoothed = false
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(map_size.x)
	camera.limit_bottom = int(map_size.y)
	camera.position = map_size * 0.5
	add_child(camera)
	camera.make_current()
	resize_map()
	unit_position = hero_spawn
	destination = unit_position
	hero.position = unit_position
	hero.target = unit_position
	hero.flip_h = true
	hero.offset = -sprite_anchor(true)
	hero.enter_idle()
	if not encounter.is_empty(): combat.command(enemies, hero)
	get_viewport().size_changed.connect(resize_map)

func register_group(key: String, members: Array[BattleUnit], title: String) -> void:
	if members.is_empty(): return
	groups[key] = members
	group_titles[key] = title
	packed_counts[key] = members.size()
	if members[0].allied: allied_keys.append(key)
	else: enemy_keys.append(key)
	if members[0].ranged: ranged_keys.append(key)

func deploy_forces(units: Node2D) -> void:
	var by_squad := {}
	for soldier: Dictionary in campaign.soldiers:
		if soldier.squad == 0: continue
		if not by_squad.has(soldier.squad): by_squad[soldier.squad] = []
		by_squad[soldier.squad].append(soldier)
	var ids := by_squad.keys()
	ids.sort()
	var lanes := mini(5, ids.size())
	var front_x := maxf(840.0, 215 + 380 * floori(maxi(0, ids.size()-1) / 5.0))
	var front_edge := front_x
	for i in ids.size():
		var id: int = ids[i]
		var anchor := Vector2(front_x - 380 * floori(i / 5.0), 800 + (i % 5 - (lanes-1)*0.5) * 270)
		var key := "squad_%d" % id
		spawn_group(units, by_squad[id], key, "%d부대" % id, true, anchor)
		for unit: BattleUnit in groups[key]: front_edge = maxf(front_edge, unit.position.x)
	hero_spawn = Vector2(front_edge + 65, 800)
	if not encounter.is_empty():
		spawn_group(units, encounter.soldiers, "enemy", "도적 보병", false, Vector2(1720, 800))
		if encounter.chief.get("hp", BattleUnit.HERO_HP) > 0:
			spawn_group(units, [encounter.chief], "chief", "도적 두목", false, Vector2(1590, 800))

func spawn_group(units: Node2D, records: Array, key: String, title: String, allied: bool, anchor: Vector2) -> void:
	var members: Array[BattleUnit] = []
	var rows := formation_rows(records.size())
	var columns := ceili(records.size() / float(rows))
	for i in records.size():
		var record: Dictionary = records[i]
		var unit := BattleUnit.new()
		unit.campaign_record = record
		unit.squad_key = key
		unit.allied = allied
		unit.ranged = record.kind == "궁병"
		unit.appearance = Campaign.appearance_of(record)
		var cache_key := str([record.weapon, record.tunic, record.kind])
		if not frame_cache.has(cache_key):
			frame_cache[cache_key] = CharacterArt.infantry_frames(unit.appearance, true)
		unit.sprite_frames = frame_cache[cache_key]
		var stats: Dictionary = TroopData.TROOPS[record.kind]
		unit.max_hp = BattleUnit.HERO_HP if key == "chief" else int(stats.HP)
		unit.hp = record.get("hp", unit.max_hp)
		unit.attack_damage = BattleUnit.HERO_DAMAGE if key == "chief" else int(stats["공격력"])
		unit.accuracy = BattleUnit.HERO_ACCURACY if key == "chief" else float(stats["명중률"]) / 100
		var col := floori(i / float(rows))
		var height := mini(rows, records.size()-col*rows)
		unit.formation_slot = Vector2((col-(columns-1)*0.5) * (-1 if allied else 1), i%rows-(height-1)*0.5) * FORMATION_SPACING
		unit.position = anchor + unit.formation_slot
		unit.target = unit.position
		unit.avoid_side = -1.0 if unit.formation_slot.y < 0 else 1.0
		unit.centered = false
		unit.flip_h = allied
		unit.offset = -sprite_anchor(allied)
		units.add_child(unit)
		members.append(unit)
		if allied:
			friendlies.append(unit)
			if unit.ranged: archers.append(unit)
			else: infantry.append(unit)
		else: enemies.append(unit)
		unit.enter_idle()
	register_group(key, members, title)

func formation_rows(count: int) -> int:
	return maxi(INFANTRY_ROWS, ceili(sqrt(float(count))))

func record_battle_result() -> void:
	for unit in friendlies + enemies:
		if not unit.campaign_record.is_empty(): unit.campaign_record.hp = unit.hp
	campaign.soldiers.assign(campaign.soldiers.filter(func(s): return s.get("hp", 1) > 0))
	campaign.remove_empty()
	encounter.soldiers = encounter.soldiers.filter(func(s): return s.get("hp", 1) > 0)

func create_standard() -> void:
	var overlay := CanvasLayer.new()
	overlay.layer = HUD_LAYER + 1
	overlay.follow_viewport_enabled = true
	add_child(overlay)
	var frames := SpriteFrames.new()
	for i in range(1, 9):
		frames.add_frame(&"default", load("res://assets/battle/flag/flag_%02d.png" % i))
	frames.set_animation_speed(&"default", 8.0)
	frames.set_animation_loop(&"default", true)
	for key: String in allied_keys:
		if key == "hero": continue
		var flag := AnimatedSprite2D.new()
		flag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		flag.sprite_frames = frames
		flag.centered = false
		# Preserve the original flag art and its adjusted bottom-left pivot.
		flag.offset = -Vector2(18, 56) + Vector2(-7, -4)
		flag.hide()
		overlay.add_child(flag)
		standards[key] = flag
	if not standards.is_empty(): standard = standards.values()[0]

func place_standard() -> void:
	for key: String in standards:
		var flag: AnimatedSprite2D = standards[key]
		var members: Array[BattleUnit] = Combat.living(combat.group(key))
		var marked := members.any(func(unit: BattleUnit) -> bool: return selection.has(unit))
		flag.visible = marked
		if marked:
			flag.position = reform_anchors.get(key, Combat.center(members)) + BODY_CENTER_FROM_FEET
			if not flag.is_playing(): flag.play()
		else:
			flag.stop()

func refresh_selection() -> void:
	selection.assign(Combat.living(selection))
	selected = selection.has(player_sprite)
	cancel_formation_drag()
	place_standard()
	refresh_attack_cursor()
	status_changed.emit()
	queue_redraw()

func enemy_at(point: Vector2) -> BattleUnit:
	var front: BattleUnit
	for enemy in enemies:
		if not enemy.alive(): continue
		if Rect2(enemy.position + Vector2(-14, -29), Vector2(28, 32)).has_point(point):
			if front == null or enemy.position.y >= front.position.y: front = enemy
	return front

func refresh_attack_cursor() -> void:
	attack_cursor_active = not selection.is_empty() and field_input_at(pointer_screen) and enemy_at(screen_to_world(pointer_screen)) != null
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if attack_cursor_active else Input.CURSOR_ARROW)

func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	Input.set_custom_mouse_cursor(null, Input.CURSOR_CROSS)

func issue_attack(enemy: BattleUnit) -> void:
	if enemy == null or not enemy.alive() or selection.is_empty(): return
	combat.cancel_for(selection)
	combat.command(selection, enemy)
	joint_order = false
	joint_members.clear()
	for key: String in allied_keys:
		if combat.orders.has(key): order_formation(Combat.living(combat.group(key)), Combat.center(Combat.living(enemies)))
	order_marker = enemy.position
	marker_time = 0.8
	status_changed.emit()
	queue_redraw()

func playable_rect() -> Rect2:
	return Rect2(Vector2(18,96), Vector2(maxf(1,map_size.x-36),maxf(1,map_size.y-168)))

func resize_map() -> void:
	if not is_inside_tree(): return
	viewport_size = get_viewport_rect().size
	if is_instance_valid(camera): clamp_camera()
	dragging = false
	queue_redraw()

func screen_playable_rect() -> Rect2:
	return Rect2(Vector2(0,96),Vector2(viewport_size.x,maxf(1,viewport_size.y-96)))

func field_input_at(point: Vector2) -> bool:
	return screen_playable_rect().has_point(point) and not (is_instance_valid(roster) and roster.get_global_rect().has_point(point))

func screen_to_world(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * point

func world_to_screen(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * point

func clamp_camera() -> void:
	var half := (viewport_size / zoom_level).min(map_size) * 0.5
	camera.position = camera.position.clamp(half,map_size-half)
	camera.zoom = Vector2.ONE * zoom_level
	camera.force_update_scroll()
	queue_redraw()

func pan_camera(direction: Vector2, delta: float) -> void:
	# Equal screen-space travel speed at every zoom; diagonals are normalized.
	if direction == Vector2.ZERO: return
	camera.position += direction.normalized() * CAMERA_SPEED * delta / zoom_level
	clamp_camera()

func change_zoom(step: float, screen_anchor: Vector2) -> void:
	var next := clampf(zoom_level + step,MIN_ZOOM,MAX_ZOOM)
	if is_equal_approx(next,zoom_level): return
	var anchor := screen_to_world(screen_anchor)
	zoom_level = next
	camera.zoom = Vector2.ONE * zoom_level
	camera.force_update_scroll()
	camera.position += anchor - screen_to_world(screen_anchor)
	clamp_camera()
	status_changed.emit()

func clamp_point(point: Vector2) -> Vector2:
	var bounds := playable_rect()
	return point.clamp(bounds.position, bounds.end)

func selection_rect() -> Rect2:
	return Rect2(screen_to_world(drag_origin),screen_to_world(drag_end)-screen_to_world(drag_origin)).abs()

func finish_selection(screen_point: Vector2) -> void:
	drag_end = screen_point
	dragging = false
	selection.clear()
	var box := selection_rect()
	var is_box := drag_origin.distance_to(screen_point) >= DRAG_THRESHOLD
	var point := screen_to_world(screen_point)
	var front: BattleUnit
	for unit in friendlies:
		if not unit.alive(): continue
		var bounds := Rect2(unit.position + Vector2(-14,-29), Vector2(28,32))
		if is_box and box.intersects(bounds):
			selection.append(unit)
		elif not is_box and bounds.has_point(point) and (front == null or unit.position.y >= front.position.y):
			front = unit
	if front != null: selection.append(front)
	var selected_keys: Dictionary = {}
	for unit in selection: selected_keys[combat.key_for(unit)] = true
	selection.clear()
	for key: String in allied_keys:
		if selected_keys.has(key): selection.append_array(Combat.living(combat.group(key)))
	refresh_selection()

static func make_selection_ring() -> Texture2D:
	var img := Image.create(23, 11, false, Image.FORMAT_RGBA8)
	for y in 11:
		for x in 23:
			var distance := (Vector2(x-11, y-5) / Vector2(11, 5)).length_squared()
			if distance <= 1:
				img.set_pixel(x, y, Color("65b7ff") if distance > 0.56 else Color("287fce68"))
	return ImageTexture.create_from_image(img)

func cancel_formation_drag() -> void:
	formation_pressed = false
	preview_targets.clear()

func update_formation_preview(point: Vector2) -> void:
	if formation_screen_start.distance_to(point) < DRAG_THRESHOLD or selection.size() <= 1:
		preview_targets.clear()
	else:
		preview_targets = Layout.targets(selection, formation_origin, screen_to_world(point), playable_rect())
	queue_redraw()

func finish_formation_drag(point: Vector2) -> void:
	update_formation_preview(point)
	if preview_targets.is_empty():
		var enemy := enemy_at(screen_to_world(point))
		if enemy != null: issue_attack(enemy)
		else: issue_move(screen_to_world(point))
	else:
		combat.cancel_for(selection)
		var centers := {}
		var counts := {}
		for unit: BattleUnit in preview_targets:
			var key := unit.squad_key
			centers[key] = centers.get(key, Vector2.ZERO) + preview_targets[unit]
			counts[key] = 1 + int(counts.get(key, 0))
		for unit: BattleUnit in preview_targets:
			var key := unit.squad_key
			unit.target = preview_targets[unit]
			unit.formation_slot = unit.target - centers[key] / counts[key]
			unit.march_path.clear()
			packed_counts[key] = counts[key]
			reform_anchors.erase(key)
			if not battle_paused: update_unit_animation(unit)
		order_marker = (formation_origin + screen_to_world(point)) * 0.5
		finish_move_order()
	cancel_formation_drag()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer_screen = event.position
		refresh_attack_cursor()
	if formation_pressed and event is InputEventMouse:
		if event is InputEventMouseMotion:
			update_formation_preview(event.position)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			if field_input_at(event.position): finish_formation_drag(event.position)
			else: cancel_formation_drag()
			queue_redraw()
			get_viewport().set_input_as_handled()
	# A drag begun on the field still ends if the pointer is released over the HUD.
	if dragging and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		finish_selection(event.position)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer_screen = event.position
		refresh_attack_cursor()
	if event is InputEventKey:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if key in [KEY_W,KEY_A,KEY_S,KEY_D]:
			pan_keys[key] = event.pressed
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var point := screen_to_world(event.position)
		var over_field := field_input_at(event.position)
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and attack_cursor_active:
			dragging = false
			issue_attack(enemy_at(point))
			get_viewport().set_input_as_handled()
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed and over_field:
				change_zoom(ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else -ZOOM_STEP,event.position)
				get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and over_field:
				dragging = true
				drag_origin = event.position
				drag_end = event.position
			elif not event.pressed and dragging:
				finish_selection(event.position)
			else: return
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and over_field:
			if not selection.is_empty():
				formation_pressed = true
				formation_screen_start = event.position
				formation_origin = point
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed and formation_pressed:
			finish_formation_drag(event.position)
		else: return
		get_viewport().set_input_as_handled()
		queue_redraw()
	elif event is InputEventMouseMotion and dragging:
		drag_end = event.position
		get_viewport().set_input_as_handled()
		queue_redraw()

func issue_move(point: Vector2) -> void:
	if selection.is_empty(): return
	combat.cancel_for(selection)
	order_marker = order_formation(selection, point)
	finish_move_order()

func finish_move_order() -> void:
	joint_members.assign(selection)
	var keys: Dictionary = {}
	for unit in selection: keys[combat.key_for(unit)] = true
	joint_order = keys.size() > 1
	var hero := hero_group[0]
	destination = hero.target
	moving = not hero.position.is_equal_approx(destination)
	marker_time = 0.8
	status_changed.emit()
	queue_redraw()

func pack_survivors(key: String) -> void:
	var members: Array[BattleUnit] = Combat.living(combat.group(key))
	if members.size() == packed_counts.get(key, -1): return
	packed_counts[key] = members.size()
	if members.is_empty(): return
	var side := -1.0 if members[0].allied else 1.0
	var depth := formation_rows(members.size())
	members.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
		return a.position.x * side < b.position.x * side if a.position.x != b.position.x else a.position.y < b.position.y)
	for start in range(0, members.size(), depth):
		var column := members.slice(start, start + depth)
		column.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return a.position.y < b.position.y)
		for row in range(column.size()): members[start + row] = column[row]
	var slots: Array[Vector2] = []
	var average := Vector2.ZERO
	for i in range(members.size()):
		var column := i / depth
		var row := i % depth
		var count := mini(depth, members.size() - column * depth)
		var slot := Vector2(column * FORMATION_SPACING.x * side, (row - (count-1)*0.5) * FORMATION_SPACING.y)
		slots.append(slot)
		average += slot
	average /= members.size()
	for i in range(members.size()): members[i].formation_slot = slots[i] - average

func reform_group(key: String) -> void:
	var members: Array[BattleUnit] = Combat.living(combat.group(key))
	if members.is_empty():
		reform_anchors.erase(key)
		return
	var anchor := Combat.center(members)
	var placed := order_formation(members, anchor)
	reform_anchors[key] = placed

func order_formation(members: Array[BattleUnit], point: Vector2) -> Vector2:
	if members.is_empty(): return point
	# Retain each soldier's deployed slot even after local avoidance or melee.
	var positions: Array[Vector2] = []
	var centers: Dictionary = {}
	var slot_centers: Dictionary = {}
	for unit in members:
		var key: String = combat.key_for(unit)
		if not centers.has(key):
			pack_survivors(key)
			reform_anchors.erase(key)
			var group: Array[BattleUnit] = Combat.living(combat.group(key))
			centers[key] = Combat.center(group)
			var slots := Vector2.ZERO
			for member in group: slots += member.formation_slot
			slot_centers[key] = slots / group.size()
		positions.append(centers[key] + unit.formation_slot - slot_centers[key])
	var center := Vector2.ZERO
	var formation := Rect2(positions[0], Vector2.ZERO)
	for position in positions:
		center += position
		formation = formation.expand(position)
	center /= members.size()
	var bounds := playable_rect()
	var offset := (point - center).clamp(bounds.position - formation.position, bounds.end - formation.end)
	for i in range(members.size()):
		var unit := members[i]
		var target := positions[i] + offset
		if not unit.target.is_equal_approx(target): unit.march_path.clear()
		unit.target = target
		# Queued orders must not change the frozen pose while paused.
		if not battle_paused: update_unit_animation(unit)
	queue_redraw()
	return center + offset

func update_unit_animation(unit: BattleUnit) -> void:
	if not unit.alive() or unit.swing_time >= 0.0 or unit.shot_time >= 0.0: return
	if unit.position.is_equal_approx(unit.target):
		unit.enter_idle()
	else:
		unit.play("walk")

func set_battle_paused(value: bool) -> void:
	if battle_paused == value: return
	battle_paused = value
	for group in [friendlies, enemies]:
		for unit: BattleUnit in group:
			unit.speed_scale = 0.0 if value else 1.0
			if not value: update_unit_animation(unit)
	for flag: AnimatedSprite2D in standards.values(): flag.speed_scale = 0.0 if value else 1.0
	pause_changed.emit(value)
	status_changed.emit()
	queue_redraw()

func _physics_process(delta: float) -> void:
	var direction := Vector2(int(pan_keys.get(KEY_D,false))-int(pan_keys.get(KEY_A,false)),int(pan_keys.get(KEY_S,false))-int(pan_keys.get(KEY_W,false)))
	pan_camera(direction,delta)
	refresh_attack_cursor()
	# Camera and input stay live; only battlefield simulation is paused.
	if battle_paused: return
	march.begin_frame(delta)
	for unit: BattleUnit in combat.all_units(): unit.motion_start = unit.position
	combat.prepare(delta)
	for key: String in groups:
		var members: Array[BattleUnit] = Combat.living(combat.group(key))
		if not combat.orders.has(key) and not members.is_empty() and members.size() != packed_counts[key]:
			var stationary := members.all(func(unit: BattleUnit) -> bool: return unit.position.is_equal_approx(unit.target))
			if stationary: reform_group(key)
			else:
				var goal := Vector2.ZERO
				for unit in members: goal += unit.target
				order_formation(members, goal / members.size())
	var together: Array[BattleUnit] = []
	if joint_order: together = Combat.living(joint_members)
	var together_keys: Dictionary = {}
	for unit: BattleUnit in together: together_keys[combat.key_for(unit)] = true
	if together_keys.keys().any(func(key: String) -> bool: return combat.orders.has(key)):
		together.clear()
		together_keys.clear()
	if not together.is_empty():
		var others := Combat.living(friendlies)
		for unit: BattleUnit in together: others.erase(unit)
		advance_formation(together, Combat.living(enemies), delta, others)
	for key: String in allied_keys:
		if combat.engaged(key) or together_keys.has(key): continue
		var members := Combat.living(combat.group(key))
		if members.all(func(u): return u.position.is_equal_approx(u.target)): continue
		var others := Combat.living(friendlies)
		for unit in members: others.erase(unit)
		advance_formation(members, Combat.living(enemies), delta, others)
	for key in enemy_keys:
		if not combat.engaged(key):
			var members := Combat.living(combat.group(key))
			var others := Combat.living(enemies)
			for unit in members: others.erase(unit)
			advance_formation(members, Combat.living(friendlies), delta, others)
	combat.step(delta)
	if selection.any(func(unit: BattleUnit) -> bool: return not unit.alive()): refresh_selection()
	unit_position = player_sprite.position
	destination = hero_group[0].target
	moving = unit_position != destination
	place_standard()
	if marker_time > 0:
		marker_time = maxf(0,marker_time-delta)
		queue_redraw()

func advance_formation(members: Array[BattleUnit], blockers: Array[BattleUnit], delta: float, others: Array[BattleUnit] = []) -> void:
	march.advance(members, blockers, delta, others)

# Keep aligned ranks together when no idle ally requires local passage.
func advance_rigid_formation(members: Array[BattleUnit], blockers: Array[BattleUnit], delta: float, others: Array[BattleUnit] = []) -> void:
	if members.is_empty(): return
	var leader := members[0]
	var distance := leader.target - leader.position
	if distance == Vector2.ZERO: return
	var step := distance.limit_length(MOVE_SPEED * delta)
	var fraction := 1.0
	for unit in members:
		var box := unit.contact_box()
		for obstacle in blockers:
			fraction = minf(fraction, contact_fraction(box, step, obstacle.contact_box()))
		for obstacle in others:
			fraction = minf(fraction, contact_fraction(box, step, obstacle.contact_box()))
	var arrived := distance.length() <= MOVE_SPEED * delta
	for unit in members:
		if absf(step.x) > 0.001:
			unit.flip_h = step.x > 0
			unit.offset = -sprite_anchor(unit.flip_h)
		if fraction < 1.0:
			unit.position += step * maxf(0.0, fraction - 0.0001)
			unit.target = unit.position
		elif arrived:
			unit.position = unit.target
		else:
			unit.position += step
		if fraction < 1.0 or arrived: unit.enter_idle()
	queue_redraw()

# Swept AABB on both axes, including fast movement in a long physics tick.
static func contact_fraction(box: Rect2, motion: Vector2, obstacle: Rect2) -> float:
	var enter := -INF
	var leave := INF
	for axis in range(2):
		var gap := obstacle.position[axis] - box.end[axis]
		var far_gap := obstacle.end[axis] - box.position[axis]
		if is_zero_approx(motion[axis]):
			if gap >= 0 or far_gap <= 0: return 1.0
		else:
			var a := gap / motion[axis]
			var b := far_gap / motion[axis]
			enter = maxf(enter, minf(a, b))
			leave = minf(leave, maxf(a, b))
	if enter >= leave or leave <= 0.0: return 1.0
	return clampf(enter, 0.0, 1.0)

static func sprite_anchor(facing_right: bool) -> Vector2:
	var x := CharacterArt.FRAME_SIZE.x - BODY_CENTER_X if facing_right else BODY_CENTER_X
	return Vector2(x, CharacterArt.FEET_Y)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_formation_drag()
		dragging = false
		pan_keys.clear()
		pointer_screen = Vector2(-1, -1)
		refresh_attack_cursor()
		queue_redraw()

func ellipse_points(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(25):
		var a := TAU * i / 24.0
		points.append((center + Vector2(cos(a)*radius,sin(a)*radius*0.4)).round())
	return points

func movement_guides() -> Array[Dictionary]:
	var guides: Array[Dictionary] = []
	for key: String in groups:
		var group := Combat.living(groups[key])
		if group.is_empty(): continue
		var start := Vector2.ZERO
		var finish := Vector2.ZERO
		for unit: BattleUnit in group:
			start += unit.position
			finish += unit.target
		start /= group.size()
		finish /= group.size()
		if group.all(func(unit: BattleUnit) -> bool: return unit.position.is_equal_approx(unit.target)): continue
		guides.append({"start": start, "end": finish, "members": group,
			"color": ALLIED_ROUTE_COLOR if group[0].allied else ENEMY_ROUTE_COLOR})
	return guides

func destination_slots() -> Array[Vector2]:
	var slots: Array[Vector2] = []
	for guide in movement_guides():
		var members: Array[BattleUnit] = guide.members
		if not members[0].allied or combat.engaged(combat.key_for(members[0])): continue
		for unit in members: slots.append(unit.target)
	return slots

func selected_archer_range(key := "archers") -> Dictionary:
	if not groups.has(key): return {}
	var members: Array[BattleUnit] = Combat.living(groups[key])
	if members.is_empty() or not members.any(func(unit: BattleUnit) -> bool: return selection.has(unit)): return {}
	return {"center":Combat.center(members),"radius":combat.ranged.RANGE}

func _draw() -> void:
	# World-space range indicator stays under soldiers, flags and the screen-space HUD.
	for key in ranged_keys:
		var firing_range := selected_archer_range(key)
		if not firing_range.is_empty():
			draw_circle(firing_range.center,firing_range.radius,Color(1,1,1,0.06))
			draw_arc(firing_range.center,firing_range.radius,0,TAU,192,Color(1,1,1,0.45),1.5/zoom_level)
	# Native 20px footprints share the actual movement goals, including paused orders.
	var slots := destination_slots()
	if not preview_targets.is_empty():
		slots.assign(preview_targets.values())
	for slot in slots:
		draw_circle(slot, 10.0, Color(0.20, 0.53, 1.0, 0.30))
		draw_arc(slot, 10.0, 0, TAU, 32, Color(0.35, 0.65, 1.0, 0.6), 1.0)
	# One persistent route per formation/hero, including orders queued in pause.
	for guide in movement_guides():
		var start: Vector2 = guide.start
		var finish: Vector2 = guide.end
		var color: Color = guide.color
		var direction := (finish - start).normalized()
		var arrow_size := minf(8.0 / zoom_level, start.distance_to(finish) * 0.5)
		draw_line(start, finish, color, 2.0 / zoom_level)
		for side in [-1, 1]:
			var wing: Vector2 = finish - direction * arrow_size + direction.orthogonal() * arrow_size * 0.5 * side
			draw_line(finish, wing, color, 2.0 / zoom_level)
	# Ground shadow and selection feedback remain at native resolution.
	draw_colored_polygon(ellipse_points(unit_position+Vector2(1,1),10),Color(0.25,0.27,0.18,0.30))
	for unit in selection:
		if unit.alive(): draw_texture(selection_ring, unit.position.round() - Vector2(11, 5))
	if marker_time > 0:
		var color := Color("f0dfaa")
		color.a = minf(1,marker_time*3)
		var p := order_marker.round()
		for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
			draw_line(p+direction*3,p+direction*8,color,1,false)
	if dragging and drag_origin.distance_to(drag_end) >= DRAG_THRESHOLD:
		var rect := selection_rect()
		draw_rect(rect,Color(0.78,0.90,0.61,0.10))
		draw_rect(rect,Color("e0ecae"),false,1.0/zoom_level)
