extends ColorRect

@onready var sheet := PanelContainer.new()

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.12, 0.08, 0.04, 0.48)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = GameUITheme.build()
	add_child(sheet)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 10)
	sheet.add_child(contents)
	var title := Label.new()
	title.text = "부대"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	contents.add_child(title)
	contents.add_child(HSeparator.new())
	for category: String in ["보병", "궁병", "기병"]:
		var section := PanelContainer.new()
		section.name = category
		section.size_flags_vertical = Control.SIZE_EXPAND_FILL
		section.add_theme_stylebox_override("panel", GameUITheme.paper_style(GameUITheme.IVORY, GameUITheme.BORDER, 14))
		contents.add_child(section)
		var heading := Label.new()
		heading.text = category
		heading.size_flags_vertical = Control.SIZE_FILL
		heading.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		section.add_child(heading)
	var close_button := Button.new()
	close_button.name = "Close"
	close_button.text = "닫기"
	close_button.custom_minimum_size = Vector2(144, 44)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(hide)
	contents.add_child(close_button)
	resized.connect(layout_sheet)
	layout_sheet()

func layout_sheet() -> void:
	var logical_size := (size * Vector2(0.62, 0.76)).clamp(Vector2(460, 420), Vector2(840, 680))
	var factor := minf(1.0, minf(size.x / (logical_size.x + 16), size.y / (logical_size.y + 16)))
	sheet.size = logical_size
	sheet.scale = Vector2.ONE * factor
	sheet.position = ((size - sheet.size * factor) * 0.5).round()
