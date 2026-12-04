extends BattleMap
## Isolated reference formations for battle mechanics regression tests.

func deploy_forces(units: Node2D) -> void:
	deploy_infantry(units, true)
	deploy_infantry(units, false)
	deploy_infantry(units, true, true)
	register_group("infantry", infantry, "보병")
	register_group("archers", archers, "궁병")
	register_group("enemy", enemies, "적 보병")

func deploy_infantry(units: Node2D, allied: bool, archer := false) -> void:
	var group: StringName = &"allied_archers" if archer else (&"allied_infantry" if allied else &"enemy_infantry")
	var variants: Array[SpriteFrames] = []
	for i in range(5):
		var appearance := CharacterArt.archer_appearance(allied, i) if archer else CharacterArt.infantry_appearance(allied, i)
		variants.append(CharacterArt.infantry_frames(appearance, true))
	for row in range(INFANTRY_ROWS):
		for column in range(INFANTRY_COLUMNS):
			var sprite := BattleUnit.new()
			sprite.squad_key = "archers" if archer else ("infantry" if allied else "enemy")
			sprite.appearance = CharacterArt.archer_appearance(allied, (row + 2 * column) % 5) if archer else CharacterArt.infantry_appearance(allied, (row + 2 * column) % 5)
			sprite.allied = allied
			sprite.ranged = archer
			if archer:
				sprite.max_hp = 6
				sprite.hp = 6
				sprite.accuracy = 0.6
			sprite.avoid_side = -1.0 if row < INFANTRY_ROWS / 2 else 1.0
			sprite.centered = false
			sprite.flip_h = allied
			sprite.sprite_frames = variants[(row + 2 * column) % variants.size()]
			var side := -1 if allied else 1
			var slot := Vector2(column - (INFANTRY_COLUMNS - 1) * 0.5, row - (INFANTRY_ROWS - 1) * 0.5)
			sprite.position = map_size * 0.5 + Vector2(side * DEPLOYMENT_OFFSET, 0) + slot * FORMATION_SPACING
			if archer: sprite.position.y += 160.0
			sprite.formation_slot = slot * FORMATION_SPACING
			sprite.target = sprite.position
			sprite.offset = -sprite_anchor(sprite.flip_h)
			if allied:
				if archer: archers.append(sprite)
				else: infantry.append(sprite)
				friendlies.append(sprite)
			else:
				enemies.append(sprite)
			units.add_child(sprite)
			sprite.add_to_group(group)
			sprite.enter_idle()
