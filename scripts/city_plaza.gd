extends ColorRect

const TROOP_CARDS := {
	"검병": preload("res://assets/ui/plaza/sword.png"),
	"도끼병": preload("res://assets/ui/plaza/axe.png"),
	"둔기병": preload("res://assets/ui/plaza/mace.png"),
	"창병": preload("res://assets/ui/plaza/spear.png"),
	"궁병": preload("res://assets/ui/plaza/bow.png"),
}

@onready var sheet: PanelContainer = $Sheet

func _ready() -> void:
	sheet.add_theme_stylebox_override("panel", GameUITheme.paper_style(Color("825538"), GameUITheme.BORDER, 22))
	$Sheet/Contents/Title.add_theme_color_override("font_color", GameUITheme.IVORY)
	%Portrait.add_theme_stylebox_override("panel", GameUITheme.paper_style(Color("cdb487"), GameUITheme.BORDER, 12))
	for troop_name: String in TROOP_CARDS:
		add_card(troop_name, TROOP_CARDS[troop_name])
	resized.connect(layout_sheet)
	layout_sheet()

func add_card(troop_name: String, emblem: Texture2D) -> void:
	var card := Button.new()
	card.custom_minimum_size = Vector2(96, 96)
	card.accessibility_name = troop_name
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	%Cards.add_child(card)

	var icon := TextureRect.new()
	icon.texture = emblem
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(icon)
	icon.position = Vector2(16, 4)
	icon.size = Vector2(64, 64)

	var label := Label.new()
	label.text = troop_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(label)
	label.position = Vector2(0, 64)
	label.size = Vector2(96, 26)

func layout_sheet() -> void:
	var logical_size := (size * Vector2(0.68, 0.74)).clamp(Vector2(640, 420), Vector2(1040, 720))
	var factor := minf(1.0, minf(size.x / (logical_size.x + 16), size.y / (logical_size.y + 16)))
	sheet.size = logical_size
	sheet.scale = Vector2.ONE * factor
	sheet.position = ((size - sheet.size * factor) * 0.5).round()
