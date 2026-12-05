extends ColorRect

const Progress = preload("res://scripts/ability_progress.gd")
const Card = preload("res://ability_card.tscn")
var progress := Progress.new()
var cards: Dictionary[String, PanelContainer] = {}

@onready var sheet: PanelContainer = $Sheet
@onready var portrait_frame: PanelContainer = %PortraitFrame
@onready var grid: GridContainer = %AbilityCards
@onready var description: PanelContainer = %Description
@onready var description_text: Label = %DescriptionText

func _ready() -> void:
	var card_style := GameUITheme.paper_style(GameUITheme.IVORY, GameUITheme.BUTTON_BORDER, 8)
	description.add_theme_stylebox_override("panel", GameUITheme.panel_style(12))
	sheet.add_theme_stylebox_override("panel", GameUITheme.paper_style(Color("825538"), GameUITheme.BORDER, 22))
	%Title.add_theme_color_override("font_color", GameUITheme.IVORY)
	portrait_frame.add_theme_stylebox_override("panel", GameUITheme.paper_style(Color("d6d6d6"), GameUITheme.BORDER, 12))
	for ability: String in Progress.ABILITIES:
		var card := Card.instantiate() as PanelContainer
		card.add_theme_stylebox_override("panel", card_style)
		grid.add_child(card)
		cards[ability] = card
		card.get_node("%AbilityName").text = ability
		refresh_card(ability)
		card.mouse_entered.connect(show_description.bind(card, ability))
		card.mouse_exited.connect(description.hide)
	progress.changed.connect(refresh_card)
	resized.connect(layout_sheet)
	visibility_changed.connect(description.hide)
	layout_sheet()

func refresh_card(ability: String) -> void:
	var card := cards[ability]
	var level := int(progress.levels.get(ability, 0))
	var xp := int(progress.experience.get(ability, 0))
	var needed := Progress.required_xp(level)
	var gauge := card.get_node("%Gauge") as ProgressBar
	card.get_node("%Level").text = "Lv %d" % level
	gauge.max_value = maxi(needed, 1)
	gauge.value = xp if needed else gauge.max_value
	card.get_node("%Experience").text = "%d / %d" % [xp, needed] if needed else "최고 레벨"

func set_profile(full_name: String, age: int, gender: int) -> void:
	%PersonName.text = full_name
	%Age.text = "%d세" % age
	%Gender.text = "여성" if gender == 1 else "남성"

func layout_sheet() -> void:
	var narrow := size.x < 800
	portrait_frame.custom_minimum_size = Vector2(96, 96) if narrow else Vector2(132, 132)
	var preferred_width := clampf(size.x - 32, 440, 720) if narrow else clampf(size.x * 0.72, 740, 980)
	sheet.size = Vector2(preferred_width, 0)
	var factor := minf(1, minf(size.x / (sheet.size.x + 16), size.y / (sheet.size.y + 16)))
	sheet.scale = Vector2.ONE * factor
	sheet.position = ((size - sheet.size * factor) * 0.5).round()
	description.hide()

func show_description(card: Control, ability: String) -> void:
	var width := clampf(size.x - 48, 1, 280)
	description_text.custom_minimum_size.x = width
	description_text.size.x = width
	description_text.text = Progress.ABILITIES[ability]
	description.reset_size()
	var bounds := card.get_global_rect()
	var point := Vector2(bounds.position.x, bounds.end.y + 6)
	if point.y + description.size.y > size.y - 6:
		point.y = bounds.position.y - description.size.y - 6
	description.position = point.clamp(Vector2(6, 6), (size - description.size - Vector2(6, 6)).max(Vector2(6, 6)))
	description.show()
