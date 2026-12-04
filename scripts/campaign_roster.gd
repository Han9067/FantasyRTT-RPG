extends RefCounted
## Campaign soldiers keep their identity when transferred. Squad 0 is the reserve.
const CATEGORIES := ["보병", "궁병", "기병"]
const MAX_SQUADS := 20
const CAPACITY := 200

var squads: Dictionary = {} # Global squad number -> category
var soldiers: Array[Dictionary] = []
var next_soldier_id := 1

const WEAPONS := {"검병": "one_sword/1", "도끼병": "one_axe/1", "둔기병": "one_blunt/1", "창병": "two_spear/1", "궁병": CharacterArt.ARCHER_BOW}

static func outfit(soldier: Dictionary) -> void:
	if not soldier.has("tunic"):
		var tunics: Array = CharacterArt.data().body_ids.filter(func(id: String): return id.begins_with("tunic_"))
		soldier.tunic = tunics.pick_random()
	if not soldier.has("weapon"): soldier.weapon = WEAPONS[soldier.kind]

static func appearance_of(soldier: Dictionary) -> Dictionary:
	outfit(soldier)
	var appearance := CharacterArt.infantry_appearance(true, 2)
	appearance.body = CharacterArt.data().body_ids.find(soldier.tunic)
	appearance.equipped_weapon = soldier.weapon
	if soldier.kind in ["궁병", "창병"]:
		appearance.offhand = -1
		appearance.offhand_item = -1
	return appearance

func hire(kind: String, category: String, count: int) -> void:
	for i in count:
		soldiers.append({"id": next_soldier_id, "kind": kind, "category": category,
			"tier": 1, "experience": 0, "squad": 0})
		outfit(soldiers.back())
		next_soldier_id += 1

func group_of(soldier: Dictionary) -> String:
	return "%s · T%d" % [soldier.kind, soldier.tier]

func totals(category: String) -> Dictionary:
	var result := {}
	for soldier in soldiers:
		if soldier.category == category:
			var group := group_of(soldier)
			result[group] = result.get(group, 0) + 1
	return result

func allocation(category: String) -> Dictionary:
	var result := {}
	for id: int in squads:
		if squads[id] == category: result[id] = {}
	for soldier in soldiers:
		if soldier.category == category and soldier.squad != 0:
			var counts: Dictionary = result[soldier.squad]
			var group := group_of(soldier)
			counts[group] = counts.get(group, 0) + 1
	return result

static func headcount(counts: Dictionary) -> int:
	var total := 0
	for count: int in counts.values(): total += count
	return total

func free_number(category: String, plan: Dictionary) -> int:
	for id in range(1, MAX_SQUADS + 1):
		if not plan.has(id) and squads.get(id, category) == category: return id
	return 0

func apply(category: String, plan: Dictionary) -> bool:
	if category not in CATEGORIES: return false
	var remaining := totals(category)
	if remaining.is_empty() and not plan.is_empty(): return false
	for id: int in plan:
		if id < 1 or id > MAX_SQUADS or squads.get(id, category) != category: return false
		var counts: Dictionary = plan[id]
		if headcount(counts) > CAPACITY: return false
		for group: String in counts:
			var count: int = counts[group]
			if count < 0 or count > remaining.get(group, 0): return false
			remaining[group] = remaining.get(group, 0) - count

	var needed := plan.duplicate(true)
	var available := {}
	for soldier in soldiers:
		if soldier.category != category: continue
		var group := group_of(soldier)
		var counts: Dictionary = needed.get(soldier.squad, {})
		if counts.get(group, 0) > 0:
			counts[group] -= 1
		else:
			soldier.squad = 0
			if not available.has(group): available[group] = []
			available[group].append(soldier)
	for id: int in squads.keys():
		if squads[id] == category and not plan.has(id): squads.erase(id)
	for id: int in needed:
		squads[id] = category
		for group: String in needed[id]:
			for i in int(needed[id][group]):
				available[group].pop_back().squad = id
	return true

func remove_empty() -> void:
	var occupied := {}
	for soldier in soldiers: occupied[soldier.squad] = true
	for id: int in squads.keys():
		if not occupied.has(id): squads.erase(id)
