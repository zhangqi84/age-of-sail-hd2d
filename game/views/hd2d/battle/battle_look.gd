# 海战光照与天气观感（主线二打磨，10-26 用户选定第一档“暴风观感”）：
# - 光照预设沿用海上（light_presets.json），battle.json light_overrides 段可按预设键逐项覆盖（暴风时把船照亮到看得清）；
# - 海岸绘制图是不受光的整张画，跟着预设的 sprite_tint 一起变暗，海陆不再像两张图；
# - 暴风对海面的额外压暗由 battle.json water.storm（0–1）控制，海上视图不受影响。
class_name BattleLook
extends RefCounted


## 按当前钟点与暴风选光照预设并应用到舞台与地形；返回已应用的键（与 last_key 相同时不重复应用）。
## 地形还没建时不记键，建好后下一次 refresh 再补上地形的色调。
static func apply_light(
	stage: Hd2dStage,
	terrain: BattleTerrain,
	session: GameSession,
	reader: Hd2dSceneDesc,
	desc: Dictionary,
	last_key: StringName
) -> StringName:
	var key: StringName = &"day"
	if session != null and session.ctx != null and session.ctx.services.world != null:
		var world: WorldService = session.ctx.services.world
		key = Hd2dLightPreset.key_for(world.get_palette_selection(), world.is_storm())
	if key == last_key:
		return key
	var presets: Dictionary = merged_presets(
		reader.lights(), Hd2dSceneDesc.section(desc, "light_overrides")
	)
	var preset: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, key)
	stage.apply_light(preset)
	# battle.json sun 段可改太阳方位、高度（让岸后山坡一面受光一面背光）；不写时用光照预设。
	var sun: Dictionary = Hd2dSceneDesc.section(desc, "sun")
	if sun.has("yaw_degrees"):
		stage.sun.rotation_degrees.y = Hd2dSceneDesc.number(sun, "yaw_degrees", 0.0)
	if sun.has("pitch_degrees"):
		stage.sun.rotation_degrees.x = Hd2dSceneDesc.number(sun, "pitch_degrees", -45.0)
	if terrain == null:
		return &""
	var day: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, &"day")
	var look: BattleWaterLook = terrain.water_look
	terrain.set_light_tint(
		preset.sprite_tint,
		BattleWaterLook.hue_comp(preset, day, look.hue_keep),
		BattleWaterLook.surf_gain(preset, day, look.surf_lum_follow)
	)
	return key


## 光照预设表按 overrides（{预设键: {字段: 值}}）逐项覆盖，原表不改。
static func merged_presets(presets: Dictionary, overrides: Dictionary) -> Dictionary:
	if overrides.is_empty():
		return presets
	var result: Dictionary = presets.duplicate(true)
	var table: Dictionary = result.get("presets", {})
	for key: Variant in overrides:
		if not overrides[key] is Dictionary:
			continue
		var values: Dictionary = overrides[key]
		var base: Dictionary = table.get(key, {})
		base.merge(values, true)
		table[key] = base
	result["presets"] = table
	return result
