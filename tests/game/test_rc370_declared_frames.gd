# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-370（#1578 起读 gait 开关时对每个路人逐个试取走、跑、待机各方向，站立路人没声明这些帧，RC16 走查记 40 条严格缺图）。
# 探测只查索引里声明过的动作与方向；真要播而没登记的仍记缺图。
extends GutTest


func _strict_resolver() -> ArtResolver:
	var art: ArtResolver = ArtResolver.new()
	art.strict = true
	return art


func _hd2d_assets() -> Dictionary:
	var raw: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://content/art/hd2d/index.json")
	)
	var index: Dictionary = raw
	var assets: Dictionary = index["assets"]
	return assets


## 索引里的人物前缀 → 声明过的“动作:方向”。
func _declared() -> Dictionary:
	var found: Dictionary = {}
	for key: String in _hd2d_assets():
		var parts: PackedStringArray = key.split(":")
		if parts.size() < 4 or not parts[-2] in ["idle", "walk", "run"]:
			continue
		var prefix: String = ":".join(parts.slice(0, -2))
		var list: Array = found.get_or_add(prefix, [])
		list.append("%s:%s" % [parts[-2], parts[-1]])
	return found


## 每个只声明了待机的人物：按城市视图的建法（朝声明过的方向）建出来并读开关，不记严格缺图。
func test_idle_only_people_report_nothing() -> void:
	var art: ArtResolver = _strict_resolver()
	var declared: Dictionary = _declared()
	var checked: int = 0
	for prefix: String in declared:
		var list: Array = declared[prefix]
		if list.any(func(item: String) -> bool: return not item.begins_with("idle:")):
			continue
		var sprite: Hd2dCharacter = Hd2dCharacter.new()
		var first: String = list[0]
		sprite.animator.direction = StringName(first.get_slice(":", 1))
		sprite.setup(art, prefix, Hd2dPlaceholder.figure(Color.WHITE))
		assert_true(sprite.has_art(), "%s 显示待机帧" % prefix)
		assert_false(sprite.motion_drive, "%s 没开按位移换帧" % prefix)
		sprite.move_state(5.0, &"down")
		sprite.facing_side_bias()
		sprite.gait()
		sprite.eight_directions = true
		sprite.steer_key(1, Vector2(2.3, 2.3), 3.0)
		sprite.free()
		checked += 1
	assert_gt(checked, 0, "索引里有只声明待机的人物")
	assert_eq(art.strict_report(), [] as Array[Dictionary], "不记严格缺图")


## 若昂的开关照旧从 gait 读到，各方向探测不记严格缺图。
func test_hero_probes_report_nothing() -> void:
	var art: ArtResolver = _strict_resolver()
	var hero: Hd2dCharacter = Hd2dCharacter.new()
	hero.setup(art, "original:person:0", Hd2dPlaceholder.figure(Color.WHITE))
	hero.eight_directions = true
	for direction: StringName in Hd2dSpriteAnimator.DIRECTIONS8:
		for state: StringName in [
			Hd2dSpriteAnimator.IDLE, Hd2dSpriteAnimator.WALK, Hd2dSpriteAnimator.RUN
		]:
			hero.play(state, direction)
			assert_true(hero.has_art(), "%s %s 有正式帧" % [state, direction])
	assert_eq(art.strict_report(), [] as Array[Dictionary], "斜向探测不记严格缺图")
	hero.free()


## 反例：整个没登记的人物，待机仍记严格缺图。
func test_unregistered_person_still_reported() -> void:
	var art: ArtResolver = _strict_resolver()
	var sprite: Hd2dCharacter = Hd2dCharacter.new()
	sprite.setup(art, "hd2d:npc:rc370:nobody", Hd2dPlaceholder.figure(Color.WHITE))
	var ids: Array = art.strict_report().map(func(row: Dictionary) -> String: return str(row["id"]))
	assert_eq(ids, ["hd2d:npc:rc370:nobody:idle:down"], "只记要播的那一条")
	sprite.free()


## 反例：有待机没走路帧的人物被要求走，仍记走路缺图（退到待机）。
func test_playing_undeclared_walk_still_reported() -> void:
	var art: ArtResolver = _strict_resolver()
	var sprite: Hd2dCharacter = Hd2dCharacter.new()
	sprite.setup(art, "hd2d:npc:africa:guard", Hd2dPlaceholder.figure(Color.WHITE))
	sprite.play(Hd2dSpriteAnimator.WALK, &"down")
	var ids: Array = art.strict_report().map(func(row: Dictionary) -> String: return str(row["id"]))
	assert_eq(ids, ["hd2d:npc:africa:guard:walk:down"], "要播的走路缺图照记")
	assert_eq(sprite.animator.state, Hd2dSpriteAnimator.IDLE, "退到待机")
	sprite.free()
