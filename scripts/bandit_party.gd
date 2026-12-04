extends RefCounted

const Campaign = preload("res://scripts/campaign_roster.gd")
const KINDS := ["검병", "도끼병", "둔기병"]

const PARTY_COUNT := 3
const MIN_SEPARATION := 56.0

static func generate(map: WorldMap) -> Array[Dictionary]:
	var candidates: Array[Vector2] = []
	for y in range(-120, 121, 8):
		for x in range(-120, 121, 8):
			var delta := Vector2(x,y)
			if delta.length() < 56 or delta.length() > 120: continue
			var point := map.spawn_position + delta
			if not map.navigation.reachable(map.spawn_position, point): continue
			if map.cities.any(func(city): return WorldMap.city_bounds(city).grow(40).has_point(point)): continue
			var clear := true
			for dy in range(-12,13,4):
				for dx in range(-12,13,4):
					if not map.navigation.open_cell(map.navigation.cell_at(point+Vector2(dx,dy))):
						clear = false
						break
				if not clear: break
			if clear: candidates.append(point)
	candidates.shuffle()
	var parties: Array[Dictionary] = []
	for point in candidates:
		if parties.any(func(p): return point.distance_to(p.position) < MIN_SEPARATION): continue
		parties.append(create_party(point))
		if parties.size() == PARTY_COUNT: break
	return parties

static func create_party(point: Vector2) -> Dictionary:
	var guaranteed_kinds := KINDS.duplicate()
	guaranteed_kinds.shuffle()
	var soldiers := []
	for i in randi_range(2,20):
		var kind: String = guaranteed_kinds[i] if i < guaranteed_kinds.size() else KINDS.pick_random()
		var soldier := {"id":i+1, "kind":kind, "tier":1}
		Campaign.outfit(soldier)
		soldiers.append(soldier)
	soldiers.shuffle()
	var chief := {"kind":"도끼병", "tier":1, "hp":BattleUnit.HERO_HP, "tunic":"tunic_black", "weapon":"one_axe/1"}
	return {"position":point, "soldiers":soldiers, "chief":chief}

static func description(party: Dictionary) -> String:
	var soldiers: Array = party.soldiers
	var lines := PackedStringArray(["지휘관", "도적 두목  1명" if party.chief.hp > 0 else "없음", "", "부대  %d개" % int(not soldiers.is_empty())])
	if not soldiers.is_empty():
		lines.append("1부대  ·  보병 %d명" % soldiers.size())
		for kind: String in KINDS:
			var n := soldiers.filter(func(s): return s.kind == kind).size()
			if n > 0: lines.append("  %s  %d명" % [kind,n])
	return "\n".join(lines)
