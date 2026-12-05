extends ColorRect

# Display columns from the campaign's 능력치 sheet, in sheet order.
const ABILITIES := {
	"체력": "레벨이 향상 될 수록 HP가 상승",
	"검": "레벨이 향상 될 수록 검의 숙련도 상승",
	"도끼": "레벨이 향상 될 수록 도끼의 숙련도 상승",
	"둔기": "레벨이 향상 될 수록 둔기의 숙련도 상승",
	"창": "레벨이 향상 될 수록 창의 숙련도 상승",
	"장병기": "레벨이 향상 될 수록 장병기의 숙련도 상승",
	"활": "레벨이 향상 될 수록 활의 숙련도 상승",
	"보병": "레벨이 향상 될 수록 보병 병사들에게 긍정적 영향",
	"궁병": "레벨이 향상 될 수록 궁병 병사들에게 긍정적 영향",
	"기병": "레벨이 향상 될 수록 기병 병사들에게 긍정적 영향",
	"화술": "레벨이 향상 될 수록 거래, 인물간의 호감에 영향",
}

@onready var sheet: PanelContainer = $Sheet
@onready var details: BoxContainer = %Layout
@onready var portrait_frame: PanelContainer = %PortraitFrame
@onready var grid: GridContainer = %AbilityCards
@onready var description: PanelContainer = %Description
@onready var description_text: Label = %DescriptionText

func _ready() -> void:
	var card_style := GameUITheme.paper_style(GameUITheme.IVORY, GameUITheme.BUTTON_BORDER, 8)
	description.add_theme_stylebox_override("panel", GameUITheme.panel_style(12))
	for ability: String in ABILITIES:
		var card := PanelContainer.new()
		card.custom_minimum_size.y = 54
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", card_style)
		grid.add_child(card)
		var label := Label.new()
		label.text = ability
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(label)
		card.mouse_entered.connect(show_description.bind(card, ability))
		card.mouse_exited.connect(description.hide)
	resized.connect(layout_sheet)
	visibility_changed.connect(description.hide)
	layout_sheet()

func layout_sheet() -> void:
	var narrow := size.x < 800
	details.vertical = narrow
	portrait_frame.custom_minimum_size = Vector2(96, 96) if narrow else Vector2(168, 168)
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
	description_text.text = ABILITIES[ability]
	description.reset_size()
	var bounds := card.get_global_rect()
	var point := Vector2(bounds.position.x, bounds.end.y + 6)
	if point.y + description.size.y > size.y - 6:
		point.y = bounds.position.y - description.size.y - 6
	description.position = point.clamp(Vector2(6, 6), (size - description.size - Vector2(6, 6)).max(Vector2(6, 6)))
	description.show()
