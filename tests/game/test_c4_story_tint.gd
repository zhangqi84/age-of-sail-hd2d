# 验收：无（C4 第 4 步：剧情演出统一解析——背景与时段）
# 室内剧情的立绘按时段乘色：黄昏与设施里店员、女侍同一规则（FacilityView.tint_for），夜晚用偏暖烛光色；
# 白天、街上与海上剧情为白色。
# 时段三档只在核心 StageResolver.daypart 一处映射。
extends GutTest


class KeyArt:
	extends ArtResolver

	func resolve(id: StringName, _art_set: StringName = &"classic") -> Resource:
		return PlaceholderTexture2D.new() if String(id).begins_with("facility:") else null


func test_lighting_uses_core_daypart() -> void:
	for period: int in [
		ScenePaletteRules.NIGHT,
		ScenePaletteRules.MORNING,
		ScenePaletteRules.DAY,
		ScenePaletteRules.EVENING,
		ScenePaletteRules.FOG
	]:
		var selection: Vector2i = Vector2i(period, 0)
		assert_eq(FacilityView.lighting_for(selection), StageResolver.daypart(selection))


func test_overlay_multiplies_tint_on_speaker() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	add_child_autofree(overlay)
	overlay.configure(ArtResolver.new(), box)
	overlay.begin_event("dos-zh:SNR1.DAT:event:test", StoryPresenterBase.TIER_B, false)
	var dusk: Color = Color(0.9, 0.7, 0.6)
	overlay.set_light_tint(dusk)
	assert_eq(overlay._solo.self_modulate, dusk, "单人立绘乘时段色")
	overlay.set_light_tint(Color.WHITE)
	assert_eq(overlay._solo.self_modulate, Color.WHITE, "剧情结束回白色")
	var tier_a: StoryOverlay = StoryOverlay.new()
	tier_a.time_scale = 0.0
	add_child_autofree(tier_a)
	tier_a.configure(ArtResolver.new(), box)
	tier_a.begin_event("dos-zh:SNR1.DAT:event:test", StoryPresenterBase.TIER_A, false)
	tier_a.select_window(1, [1] as Array[int])
	tier_a.show_portrait(1, 19)
	tier_a.set_light_tint(dusk)
	var stand: TextureRect = tier_a._stands[StoryOverlay.STAND_RIGHT]
	assert_eq(stand.self_modulate, Color(1, 1, 1) * dusk, "说话人亮度再乘时段色")


func test_backdrop_tint_white_by_day_and_after_story() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var seen: Array[Color] = []
	backdrop.tint_changed.connect(func(tint: Color) -> void: seen.append(tint))
	var session: GameSession = _session()
	backdrop.on_event(_event(&"city.door", {"building_id": 3}), session, KeyArt.new())
	backdrop.on_event(_event(&"story.event_started"), session, KeyArt.new())
	assert_not_null(backdrop.picture.texture, "门口剧情垫室内底图")
	assert_eq(backdrop.tint, Color.WHITE, "缺城市、日历服务时按白天，不乘色")
	backdrop.tint = Color(0.5, 0.5, 0.5)
	backdrop.on_event(_event(&"story.event_finished"), session, KeyArt.new())
	assert_eq(backdrop.tint, Color.WHITE, "剧情结束回白色")
	assert_eq(seen, [Color.WHITE] as Array[Color], "回白色时通知演出层")


func _session() -> GameSession:
	var data: GameData = GameData.new()
	var ports: Array[Dictionary] = [{"id": 0, "key": "fixture:port", "tileset_id": 2}]
	data._tables["ports"] = ports
	var events: EventBus = EventBus.new()
	var interaction: ScriptedInteraction = ScriptedInteraction.new([], fail_test)
	var current: GameSession = GameSession.new(data, interaction, events)
	var state: GameState = GameState.new()
	state.player = PlayerState.new()
	state.calendar = Calendar.new()
	state.world = WorldState.new()
	state.world.current_port_id = 0
	state.rng = current.session_rng
	current.ctx = FlowContext.new(state, data, interaction, events, Services.new())
	return current


func _event(type: StringName, data: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = data
	return event


## 用户 11-12 选 D：夜晚剧情立绘偏暖，不用店员那档灰蓝夜色；黄昏仍同店员。
func test_story_night_tint_is_warm() -> void:
	assert_eq(FacilityStoryBackdrop.STORY_NIGHT_TINT, Color(0.70, 0.62, 0.52))
	var tint: Color = FacilityStoryBackdrop.STORY_NIGHT_TINT
	assert_gt(tint.r, tint.b, "偏暖：红多于蓝")
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	assert_ne(FacilityView.tint_for(desc, &"night"), tint, "店员夜色不动")
	assert_eq(backdrop._tint_for_time(&"dusk"), FacilityView.tint_for(desc, &"dusk"), "黄昏同店员")
	assert_eq(backdrop._tint_for_time(&"night"), tint)
	assert_eq(backdrop._tint_for_time(&"day"), Color.WHITE)
