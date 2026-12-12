# 验收：无（RC-097：奥托塞维利亚酒馆剧情整段是门外街景；RC-049：奥托伦敦王宫开场黑底、若昂公爵府剧情黑底）
# 剧情在设施门口或设施里触发时，剧情层下垫这家店的室内背景；走动后触发的剧情不垫。
extends GutTest


class KeyArt:
	extends ArtResolver
	var asked: Array[StringName] = []

	func resolve(id: StringName, _art_set: StringName = &"classic") -> Resource:
		asked.append(id)
		return PlaceholderTexture2D.new() if String(id).begins_with("facility:") else null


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


func test_story_at_pub_door_shows_pub_interior() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	assert_same(FacilityStoryBackdrop.of(host), backdrop, "多次取用同一个")
	var art: KeyArt = KeyArt.new()
	var session: GameSession = _session()
	backdrop.on_event(_event(&"city.door", {"building_id": 1}), session, art)
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_true(backdrop.picture.visible, "门口的剧情垫室内背景")
	var last: StringName = art.asked[art.asked.size() - 1]
	assert_eq(last, FacilityView.background_key(&"pub", 2))
	assert_lt(backdrop.layer, StoryOverlay.LAYER, "在剧情层之下")
	backdrop.on_event(_event(&"story.event_finished"), session, art)
	assert_false(backdrop.picture.visible)


func test_story_after_walking_keeps_street() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var art: KeyArt = KeyArt.new()
	var session: GameSession = _session()
	backdrop.on_event(_event(&"city.door", {"building_id": 1}), session, art)
	backdrop.on_event(_event(&"city.moved"), session, art)
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_false(backdrop.picture.visible, "走动后触发的剧情沿用街景")


## RC-131：剧情中途开打（奥托酒馆马修欢迎会的 E8 单挑）时底图在层 7，会把层 6 的单挑画面和面板整个盖住。
## 开打收起；接舷单挑叠在海战里，单挑结束、海战还在时仍收着；全部打完、剧情未完再放回来。
func test_backdrop_yields_to_combat_inside_story() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var art: KeyArt = KeyArt.new()
	var session: GameSession = _session()
	backdrop.on_event(_event(&"city.door", {"building_id": 1}), session, art)
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_true(backdrop.picture.visible)
	assert_gt(backdrop.layer, 6, "底图在单挑面板层之上，所以开打必须让出")
	backdrop.on_event(_event(&"combat.duel_started"), session, art)
	assert_false(backdrop.picture.visible, "单挑期间不盖住单挑画面")
	backdrop.on_event(_event(&"combat.duel_ended"), session, art)
	assert_true(backdrop.picture.visible, "单挑打完、剧情没完，底图放回来")
	backdrop.on_event(_event(&"combat.started"), session, art)
	backdrop.on_event(_event(&"combat.duel_started"), session, art)
	backdrop.on_event(_event(&"combat.duel_ended"), session, art)
	assert_false(backdrop.picture.visible, "接舷单挑结束、海战还在，仍收着")
	backdrop.on_event(_event(&"combat.ended"), session, art)
	assert_true(backdrop.picture.visible)
	backdrop.on_event(_event(&"story.event_finished"), session, art)
	assert_false(backdrop.picture.visible)


## RC-049：奥托开场就在伦敦王宫里，没有进门事件；按剧情触发的城内活动垫王宫室内图。
func test_story_without_door_uses_trigger_building() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var session: GameSession = _session()
	var art: KeyArt = KeyArt.new()
	backdrop.on_event(_event(&"city.entered"), session, art)
	backdrop.on_event(_event(&"story.event_started", {"building_id": 5}), session, art)
	var last: StringName = art.asked[art.asked.size() - 1]
	assert_true(String(last).begins_with("facility:palace:"), "取王宫室内图：%s" % last)
	assert_true(backdrop.picture.visible)


func test_trigger_building_reads_town_activity() -> void:
	var entry: Dictionary = {
		"trigger": {"kind": "town_context", "params": {"activity": "town_activity_5"}}
	}
	assert_eq(EventRunner.trigger_building(entry), 5)
	assert_eq(EventRunner.trigger_building({"trigger": {"kind": "sea"}}), -1)
	assert_eq(EventRunner.trigger_building({}), -1)


## RC-049：若昂里斯本公爵府（7 号门，不是可进设施）的剧情垫府邸底图，夜里换夜景；别的港没登记府邸图时
## 仍按学者店室内。
func test_residence_door_uses_residence_backdrop_by_time() -> void:
	var directory: String = "user://test_story_residence"
	DirAccess.make_dir_recursive_absolute(directory.path_join("shared"))
	var base: String = FacilityStoryBackdrop.RESIDENCE_PREFIX + "fixture:port"
	var index: Dictionary = {"assets": {base: "a.png", base + "_night": "b.png"}}
	var file: FileAccess = FileAccess.open(
		directory.path_join("shared/index.json"), FileAccess.WRITE
	)
	file.store_string(JSON.stringify(index))
	file.close()
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var session: GameSession = _session()
	var art: KeyArt = KeyArt.new()
	art.art_directory = directory
	var door: GameEvent = _event(
		&"city.door", {"building_id": FacilityStoryBackdrop.RESIDENCE_DOOR}
	)
	backdrop.on_event(door, session, art)
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_eq(art.asked[art.asked.size() - 1], StringName(base), "白天取门厅")
	session.ctx.services.city = CityService.new()
	session.ctx.services.calendar = CalendarService.new(session.ctx.state)
	var city: CityService = session.ctx.services.city
	while (
		(
			FacilityView.lighting_for(city.get_palette_selection(session.ctx.state.calendar.tick))
			!= &"night"
		)
		and session.ctx.state.calendar.tick < 100000
	):
		session.ctx.state.calendar.tick += 1
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_eq(art.asked[art.asked.size() - 1], StringName(base + "_night"), "夜里取会客厅")
	art.art_directory = "user://test_story_residence_none"
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_eq(
		art.asked[art.asked.size() - 1], FacilityView.background_key(&"scholar", 2), "没有府邸图退回学者店"
	)
	DirAccess.remove_absolute(directory.path_join("shared/index.json"))


## RC-049：若昂里斯本公爵府的两张底图（#1102）按港口键登记了白天、夜景两个别名。
func test_lisbon_residence_aliases_are_indexed() -> void:
	var art: ArtResolver = ArtResolver.new()
	var base: StringName = StringName(FacilityStoryBackdrop.RESIDENCE_PREFIX + "original:port:0")
	assert_true(FacilityView.indexed(art, base), "白天门厅")
	assert_eq(
		FacilityView.background_variant(art, base, &"", &"night"), StringName(base + "_night")
	)


## RC-267：零点在港务所等设施里触发的剧情，底图按当前时段取夜景（与普通服务同一套变体），不再是白天图。
func test_facility_story_backdrop_follows_time_of_day() -> void:
	var directory: String = "user://test_story_facility_night"
	DirAccess.make_dir_recursive_absolute(directory.path_join("shared"))
	var base: String = String(FacilityView.background_key(&"pub", 2))
	var index: Dictionary = {"assets": {base: "a.png", base + "_night": "b.png"}}
	var file: FileAccess = FileAccess.open(
		directory.path_join("shared/index.json"), FileAccess.WRITE
	)
	file.store_string(JSON.stringify(index))
	file.close()
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var session: GameSession = _session()
	var art: KeyArt = KeyArt.new()
	art.art_directory = directory
	backdrop.on_event(_event(&"city.door", {"building_id": 1}), session, art)
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_eq(art.asked[art.asked.size() - 1], StringName(base), "缺服务按白天")
	session.ctx.services.city = CityService.new()
	session.ctx.services.calendar = CalendarService.new(session.ctx.state)
	var city: CityService = session.ctx.services.city
	while (
		(
			FacilityView.lighting_for(city.get_palette_selection(session.ctx.state.calendar.tick))
			!= &"night"
		)
		and session.ctx.state.calendar.tick < 100000
	):
		session.ctx.state.calendar.tick += 1
	backdrop.on_event(_event(&"story.event_started"), session, art)
	assert_eq(art.asked[art.asked.size() - 1], StringName(base + "_night"), "夜里取夜景")
	DirAccess.remove_absolute(directory.path_join("shared/index.json"))
