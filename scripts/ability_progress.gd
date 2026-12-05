extends RefCounted

signal changed(ability: String)

const MAX_LEVEL := 30
const XP_STEP := 20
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

# Store only earned progress. An absent entry is a new level-zero ability.
var levels: Dictionary[String, int] = {}
var experience: Dictionary[String, int] = {}

static func required_xp(level: int) -> int:
	return XP_STEP * (level + 1) if level < MAX_LEVEL else 0

func add_experience(ability: String, amount: int) -> void:
	var level := int(levels.get(ability, 0))
	if not ABILITIES.has(ability) or amount <= 0 or level == MAX_LEVEL: return
	var xp := int(experience.get(ability, 0))
	while level < MAX_LEVEL:
		var remaining := required_xp(level) - xp
		if amount < remaining:
			xp += amount
			break
		amount -= remaining
		level += 1
		xp = 0
	levels[ability] = level
	experience[ability] = xp
	changed.emit(ability)
