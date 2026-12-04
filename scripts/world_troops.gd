extends ColorRect

const Roster = preload("res://scripts/campaign_roster.gd")
var roster: Roster
var sheet := PanelContainer.new()
var content := VBoxContainer.new()
var category := ""
var group := ""
var plan: Dictionary
var totals: Dictionary
var rows := {}
var list_scroll: ScrollContainer
var list: VBoxContainer
var reserve_text: Label
var create_button: Button
var limit_text: Label

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.12, 0.08, 0.04, 0.48)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = GameUITheme.build()
	add_child(sheet)
	sheet.add_child(content)
	content.add_theme_constant_override("separation", 10)
	resized.connect(layout_sheet)
	layout_sheet()

func layout_sheet() -> void:
	var logical := (size * Vector2(0.70, 0.82)).clamp(Vector2(650, 580), Vector2(980, 760))
	var factor := minf(1, minf(size.x / (logical.x + 16), size.y / (logical.y + 16)))
	sheet.size = logical
	sheet.scale = Vector2.ONE * factor
	sheet.position = ((size - logical * factor) * 0.5).round()

func clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func label(parent: Control, caption: String) -> Label:
	var item := Label.new()
	item.text = caption
	parent.add_child(item)
	return item

func button(parent: Control, caption: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = caption
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.pressed.connect(action)
	parent.add_child(item)
	return item

func header(title: String) -> void:
	clear_children(content)
	rows.clear()
	var heading := label(content, title)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 26)
	content.add_child(HSeparator.new())

func open() -> void:
	show()
	overview()

func overview() -> void:
	category = ""
	plan = {}
	header("부대")
	var count := label(content, "보유 부대   %d / %d" % [roster.squads.size(), Roster.MAX_SQUADS])
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for branch: String in Roster.CATEGORIES:
		var groups := roster.allocation(branch)
		var total := Roster.headcount(roster.totals(branch))
		var reserve := total
		for counts: Dictionary in groups.values(): reserve -= Roster.headcount(counts)
		var section := PanelContainer.new()
		section.name = branch
		section.size_flags_vertical = Control.SIZE_EXPAND_FILL
		section.add_theme_stylebox_override("panel", GameUITheme.paper_style(GameUITheme.IVORY, GameUITheme.BORDER, 12))
		content.add_child(section)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		section.add_child(row)
		var summary := VBoxContainer.new()
		summary.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(summary)
		label(summary, branch).add_theme_font_size_override("font_size", 22)
		label(summary, "상비군 %d명" % reserve)
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.add_child(scroll)
		var cards := HBoxContainer.new()
		scroll.add_child(cards)
		var ids := groups.keys()
		ids.sort()
		for id: int in ids:
			var card := button(cards, "%d부대\n%d/%d" % [id, Roster.headcount(groups[id]), Roster.CAPACITY], edit.bind(branch, id))
			card.custom_minimum_size = Vector2(88, 88)
			card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			card.add_theme_font_size_override("font_size", 16)
			card.add_theme_stylebox_override("normal", GameUITheme.paper_style(GameUITheme.PAPER, GameUITheme.BUTTON_BORDER, 6))
			for state in ["hover", "pressed", "focus"]:
				var style := card.get_theme_stylebox(state).duplicate() as StyleBox
				style.set_content_margin_all(6)
				card.add_theme_stylebox_override(state, style)
		var assign_button := button(row, "부대 배정", edit.bind(branch))
		assign_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		assign_button.disabled = total == 0
		if assign_button.disabled: assign_button.mouse_default_cursor_shape = Control.CURSOR_ARROW
	var close := button(content, "닫기", back)
	close.name = "Close"
	close.custom_minimum_size = Vector2(144, 44)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func back() -> void:
	if not category.is_empty():
		overview()
	else:
		roster.remove_empty()
		hide()

func edit(branch: String, focus_id := 0) -> void:
	totals = roster.totals(branch)
	if totals.is_empty(): return
	category = branch
	plan = roster.allocation(category)
	var keys := totals.keys()
	keys.sort()
	group = "" if keys.is_empty() else keys[0]
	header("%s 부대 배정" % category)
	var bar := HBoxContainer.new()
	content.add_child(bar)
	var picker := OptionButton.new()
	picker.accessibility_name = "배정할 병종과 티어"
	for key: String in keys: picker.add_item(key)
	picker.disabled = keys.is_empty()
	if keys.is_empty(): picker.add_item("보유 병사 없음")
	picker.item_selected.connect(func(index: int):
		group = picker.get_item_text(index)
		refresh_numbers())
	bar.add_child(picker)
	reserve_text = label(bar, "")
	reserve_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reserve_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	create_button = button(bar, "부대 생성", create_squad)
	limit_text = label(content, "")
	list_scroll = ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(list_scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(list)
	content.add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(footer)
	button(footer, "적용", apply_changes)
	button(footer, "취소", overview)
	build_rows(focus_id)

func create_squad() -> void:
	if category.is_empty() or totals.is_empty(): return
	var id := roster.free_number(category, plan)
	if id == 0: return
	plan[id] = {}
	build_rows(id)

func disband(id: int) -> void:
	plan.erase(id)
	build_rows()

func build_rows(focus_id := 0) -> void:
	clear_children(list)
	rows.clear()
	var ids := plan.keys()
	if ids.is_empty():
		var hint := label(list, "부대를 생성하면 인원을 배정할 수 있습니다.")
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ids.sort()
	for id: int in ids:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", GameUITheme.paper_style(GameUITheme.IVORY, GameUITheme.BORDER, 12))
		list.add_child(panel)
		var column := VBoxContainer.new()
		panel.add_child(column)
		var top := HBoxContainer.new()
		column.add_child(top)
		label(top, "%d부대" % id).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var capacity := label(top, "")
		button(top, "해산", disband.bind(id))
		var bottom := HBoxContainer.new()
		column.add_child(bottom)
		var slider := HSlider.new()
		slider.step = 1
		slider.accessibility_name = "%d부대 배정 인원" % id
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bottom.add_child(slider)
		var quantity := label(bottom, "")
		quantity.custom_minimum_size.x = 60
		quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rows[id] = {"slider": slider, "capacity": capacity, "quantity": quantity}
		slider.value_changed.connect(change_count.bind(id))
		if id == focus_id: scroll_to_panel.call_deferred(panel)
	refresh_numbers()

func scroll_to_panel(panel: Control) -> void:
	if is_instance_valid(panel) and is_instance_valid(list_scroll) and list_scroll.is_ancestor_of(panel):
		list_scroll.ensure_control_visible(panel)

func change_count(value: float, id: int) -> void:
	if group.is_empty(): return
	plan[id][group] = int(value)
	refresh_numbers()

func refresh_numbers() -> void:
	var pool := Roster.headcount(totals)
	var remaining: int = totals.get(group, 0)
	for counts: Dictionary in plan.values():
		pool -= Roster.headcount(counts)
		remaining -= int(counts.get(group, 0))
	reserve_text.text = "상비군 %d명" % pool
	if not group.is_empty(): reserve_text.text += "  ·  선택 병종 %d명" % remaining
	var other_squads := roster.squads.size() - roster.squads.values().count(category)
	limit_text.text = "전체 부대   %d / %d" % [other_squads + plan.size(), Roster.MAX_SQUADS]
	create_button.disabled = roster.free_number(category, plan) == 0
	for id: int in rows:
		var used := Roster.headcount(plan[id])
		var current: int = plan[id].get(group, 0)
		var slider: HSlider = rows[id].slider
		slider.set_block_signals(true)
		slider.max_value = current + mini(remaining, Roster.CAPACITY - used)
		slider.value = current
		slider.editable = slider.max_value > 0
		slider.set_block_signals(false)
		rows[id].capacity.text = "%d / %d" % [used, Roster.CAPACITY]
		rows[id].quantity.text = "%d명" % current

func apply_changes() -> void:
	if roster.apply(category, plan): overview()
