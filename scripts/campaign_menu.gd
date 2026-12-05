extends CanvasLayer

signal save_requested(slot: int)
signal load_requested(data: Dictionary)

var store := preload("res://scripts/campaign_saves.gd").new()
var shade := ColorRect.new()
var column := VBoxContainer.new()
var title := Label.new()
var mode := ""
var pending_slot := 0

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	shade.theme = GameUITheme.build()
	shade.color = Color(0, 0, 0, 0.5)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	panel.add_child(column)
	column.custom_minimum_size.x = 258
	column.add_theme_constant_override("separation", 8)
	column.add_child(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(HSeparator.new())
	hide()

func page(next_mode: String, heading: String) -> void:
	mode = next_mode
	for child in column.get_children().slice(2):
		column.remove_child(child)
		child.queue_free()
	title.text = heading
	show()

func action(caption: String, callback := Callable(), disabled := false) -> void:
	var button := Button.new()
	button.text = caption
	button.disabled = disabled
	column.add_child(button)
	if callback.is_valid(): button.pressed.connect(callback)

func options() -> void:
	page("options", "옵션")
	action("저장", slots.bind(true))
	for caption in ["옵션", "도움말", "크레딧"]: action(caption)

func slots(saving: bool) -> void:
	page("save" if saving else "load", "저장" if saving else "불러오기")
	for slot in range(1, store.SLOT_COUNT + 1):
		var data := store.read_slot(slot)
		var caption := str(data.name) if not data.is_empty() else ("읽기 오류" if store.occupied(slot) else "빈 슬롯")
		action("%d번  ·  %s" % [slot, caption], choose.bind(slot), not saving and data.is_empty())
	action("뒤로", back)

func choose(slot: int) -> void:
	if mode == "load":
		var data := store.read_slot(slot)
		if data.is_empty(): return
		hide()
		load_requested.emit(data)
	elif mode == "save" and store.occupied(slot):
		pending_slot = slot
		page("confirm", "%d번 슬롯을 덮어쓰겠습니까?" % slot)
		action("예", func(): save_requested.emit(pending_slot))
		action("아니오", slots.bind(true))
	elif mode == "save":
		save_requested.emit(slot)

func report_saved(slot: int, error: Error) -> void:
	slots(true)
	title.text = "%d번 슬롯에 저장했습니다" % slot if error == OK else "저장하지 못했습니다"

func back() -> void:
	match mode:
		"save": options()
		"confirm": slots(true)
		_: hide()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()
