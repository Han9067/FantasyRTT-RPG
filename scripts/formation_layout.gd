extends RefCounted
## Stretch the front along the dragged line. Longer drags open up the frontage.
const SPACING := 18.0
const RANK_SPACING := 25.0
const MAX_RANKS := 10

static func targets(selection: Array[BattleUnit], start: Vector2, finish: Vector2, bounds: Rect2) -> Dictionary:
	var axis := start.direction_to(finish)
	if axis == Vector2.ZERO or selection.is_empty(): return {}
	var center := (start + finish) * 0.5
	var forward := axis.orthogonal()
	var origin := Vector2.ZERO
	for unit in selection: origin += unit.position
	if forward.dot(center - origin / selection.size()) < 0: forward = -forward
	var groups := {}
	var leaders: Array[BattleUnit] = []
	for unit in selection:
		if not unit.alive(): continue
		if unit.squad_key == "hero":
			leaders.append(unit)
		else:
			if not groups.has(unit.squad_key): groups[unit.squad_key] = []
			groups[unit.squad_key].append(unit)
	var result := {}
	var span_limit := minf(bounds.size.x / maxf(0.001, absf(axis.x)), bounds.size.y / maxf(0.001, absf(axis.y)))
	var frontage := 0.0
	var rear := 0.0
	var band_depth := 0.0
	var widest := 0.0
	for key in groups:
		var units: Array = groups[key]
		var max_depth := mini(MAX_RANKS, units.size())
		var depth := maxi(1, max_depth - floori(start.distance_to(finish) / SPACING))
		var files := ceili(float(units.size()) / depth)
		var width := files * SPACING
		if frontage > 0 and frontage + width > span_limit:
			frontage = 0
			rear += band_depth + RANK_SPACING
			band_depth = 0
		units.sort_custom(func(a, b): return a.position.dot(forward) > b.position.dot(forward))
		var index := 0
		for rank in depth:
			var count := floori(float(units.size()) / depth) + int(rank < units.size() % depth)
			var row := units.slice(index, index + count)
			row.sort_custom(func(a, b): return a.position.dot(axis) < b.position.dot(axis))
			for col in count:
				result[row[col]] = axis * (frontage + (col + (files-count)*0.5) * SPACING) - forward * (rear + rank * RANK_SPACING)
			index += count
		widest = maxf(widest, frontage + width)
		frontage += width + SPACING
		band_depth = maxf(band_depth, depth * RANK_SPACING)
	for i in leaders.size():
		result[leaders[i]] = axis * ((widest-SPACING)*0.5 + i * SPACING) + forward * RANK_SPACING
	if result.is_empty(): return result
	var footprint := Rect2(result.values()[0], Vector2.ZERO)
	for pos: Vector2 in result.values(): footprint = footprint.expand(pos)
	var fit := minf(1.0,minf(bounds.size.x/maxf(1,footprint.size.x),bounds.size.y/maxf(1,footprint.size.y)))
	var half := footprint.size * fit * 0.5
	center = center.clamp(bounds.position + half, bounds.end - half)
	for unit in result:
		result[unit] = center + (result[unit] - footprint.get_center()) * fit
	return result
