extends ColorRect

signal hire_requested(kind: String, quantity: int)

# Tier 1 display values from the campaign 병종 sheet, in card order.
const TROOPS := {
	"검병": {"icon": preload("res://assets/ui/plaza/sword.png"), "HP": 20, "공격력": 8, "방어력": 0, "명중률": 75, "회피율": 10, "이동 속도": 1, "고용 비용": 20},
	"도끼병": {"icon": preload("res://assets/ui/plaza/axe.png"), "HP": 20, "공격력": 8, "방어력": 0, "명중률": 75, "회피율": 10, "이동 속도": 1, "고용 비용": 20},
	"둔기병": {"icon": preload("res://assets/ui/plaza/mace.png"), "HP": 20, "공격력": 8, "방어력": 0, "명중률": 75, "회피율": 10, "이동 속도": 1, "고용 비용": 20},
	"창병": {"icon": preload("res://assets/ui/plaza/spear.png"), "HP": 20, "공격력": 8, "방어력": 0, "명중률": 75, "회피율": 10, "이동 속도": 1, "고용 비용": 20},
	"궁병": {"icon": preload("res://assets/ui/plaza/bow.png"), "HP": 16, "공격력": 8, "방어력": 0, "명중률": 60, "회피율": 10, "이동 속도": 1, "고용 비용": 20},
}
const DEFAULT_TROOP := "검병"
const FIELDS := ["병종 이름", "HP", "공격력", "방어력", "명중률", "회피율", "이동 속도", "고용 비용"]
var selected_troop := DEFAULT_TROOP
var available_crowns := 0
var card_group := ButtonGroup.new()
var value_labels: Dictionary[String, Label] = {}

@onready var sheet: PanelContainer = $Sheet

func _ready() -> void:
	sheet.add_theme_stylebox_override("panel", GameUITheme.paper_style(Color("825538"), GameUITheme.BORDER, 22))
	$Sheet/Contents/Title.add_theme_color_override("font_color", GameUITheme.IVORY)
	%Portrait.add_theme_stylebox_override("panel", GameUITheme.paper_style(Color("cdb487"), GameUITheme.BORDER, 12))
	for troop_name: String in TROOPS:
		add_card(troop_name, TROOPS[troop_name].icon)
	for field in FIELDS:
		add_stat_row(field)
	%Recruit.pressed.connect(func(): hire_requested.emit(selected_troop, int(%Quantity.value)))
	%Quantity.value_changed.connect(update_hire_summary)
	select_troop(DEFAULT_TROOP)
	resized.connect(layout_sheet)
	layout_sheet()

func add_card(troop_name: String, emblem: Texture2D) -> void:
	var card := Button.new()
	card.custom_minimum_size = Vector2(96, 96)
	card.name = troop_name
	card.accessibility_name = troop_name
	card.toggle_mode = true
	card.button_group = card_group
	var selected_style := GameUITheme.paper_style(GameUITheme.IVORY, GameUITheme.PAUSE, 10)
	for state in ["pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(state, selected_style)
	card.pressed.connect(select_troop.bind(troop_name))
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

func add_stat_row(field: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 26
	row.add_theme_constant_override("separation", 6)
	%Stats.add_child(row)
	var caption := Label.new()
	caption.text = field
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_theme_color_override("font_color", GameUITheme.MUTED)
	row.add_child(caption)
	if field == "고용 비용":
		var crown := TextureRect.new()
		crown.texture = preload("res://assets/ui/silver_crown.png")
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crown.custom_minimum_size = Vector2(24, 24)
		row.add_child(crown)
	var value := Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	value_labels[field] = value

func select_troop(troop_name: String) -> void:
	selected_troop = troop_name if TROOPS.has(troop_name) else DEFAULT_TROOP
	var card: Button = %Cards.get_node(selected_troop)
	card.button_pressed = true
	value_labels["병종 이름"].text = selected_troop
	var stats: Dictionary = TROOPS[selected_troop]
	for field in FIELDS:
		if field == "병종 이름": continue
		var suffix := "%" if field in ["명중률", "회피율"] else ""
		value_labels[field].text = str(stats[field]) + suffix
	update_recruitment_limit()

func update_balance(crowns: int) -> void:
	available_crowns = crowns
	update_recruitment_limit()

func update_recruitment_limit() -> void:
	var unit_cost: int = TROOPS[selected_troop]["고용 비용"]
	@warning_ignore("integer_division")
	var affordable := maxi(0, available_crowns / unit_cost)
	var slider: HSlider = %Quantity
	slider.min_value = 1 if affordable > 0 else 0
	slider.max_value = affordable
	slider.editable = affordable > 1
	%Recruit.disabled = affordable == 0
	update_hire_summary(slider.value)

func update_hire_summary(amount: float) -> void:
	var count := int(amount)
	%QuantityLabel.text = "%d명" % count
	%TotalCost.text = str(count * int(TROOPS[selected_troop]["고용 비용"]))

func layout_sheet() -> void:
	var target_width := clampf(size.x * 0.68, 640, 1040) - 200
	# Keep the cards and hiring controls readable in a single layout on narrow screens.
	var logical_width := maxf(target_width, 616)
	var logical_size := Vector2(logical_width, clampf(size.y * 0.74, 646, 720))
	# At the default viewport the portrait is 152 px wide (previously 272).
	# Give it the same share of any extra width as the original 0.55:1 columns.
	%Portrait.custom_minimum_size.x = 152 + floorf((logical_width - 670) * 0.55 / 1.55)
	var factor := minf(target_width / logical_width, minf(size.x / (logical_width + 16), size.y / (logical_size.y + 16)))
	sheet.size = logical_size
	sheet.scale = Vector2.ONE * factor
	sheet.position = ((size - sheet.size * factor) * 0.5).round()
