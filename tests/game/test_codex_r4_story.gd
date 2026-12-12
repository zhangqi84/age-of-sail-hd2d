# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# #266：七个若昂描述、真实 KAO 立绘、画廊重看及同一路线的 A/跳过/无演出等价性。
# 路线使用真实生成数据及已登记的 RouteDriver 成长构造，不写剧情旗标、不替换规则结果。
extends GutTest

const KEYS: PackedStringArray = [
	"SNR1:00000032",
	"SNR1:00000D8E",
	"SNR1:00000D96",
	"SNR1:00002010",
	"SNR1:00002AEF",
	"SNR1:000031AD",
	"SNR1:00003382",
]
const DELIVERED: Array[int] = [18, 19, 23, 25, 31, 32, 94, 98]


class RecordedOverlay:
	extends StoryOverlay
	var illustrations: Array[StringName] = []
	var portraits: Array[int] = []

	func show_illustration(art_id: StringName, transition: StringName, seconds: float) -> void:
		illustrations.append(art_id)
		super.show_illustration(art_id, transition, seconds)

	func show_portrait(slot: int, member: int) -> void:
		portraits.append(member)
		super.show_portrait(slot, member)


class PresentedRouteInteraction:
	extends RouteInteraction
	var director: StoryDirector
	var service: TextService
	var skip_a: bool = false

	func append_text(ref: TextRef) -> void:
		await super.append_text(ref)
		if skip_a:
			director.request_skip()
		director.append_text(ref, service.format(director.display_ref(ref)))

	func wait_continue(_page: Array[TextRef]) -> Choice:
		await super.wait_continue(_page)
		# 延迟确认让真实导演/文字框先进入 C7 等待；不把等待时长写入规则。
		_advance.call_deferred()
		await director.wait_continue()
		return Choice.answer(0)

	func choose(menu: MenuSpec) -> Choice:
		director.close_page()
		return await super.choose(menu)

	func confirm(question: TextRef) -> Choice:
		director.close_page()
		return await super.confirm(question)

	func _advance() -> void:
		director.text_box.tick(100.0)
		director.text_box.advance()


func _box() -> GameTextBox:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	box.speed = 0
	return box


func _overlay() -> RecordedOverlay:
	var overlay: RecordedOverlay = RecordedOverlay.new()
	overlay.time_scale = 0.0
	return overlay


func _seeds(state: GameState) -> Array[int]:
	return [state.rng.main.seed_state, state.rng.story.seed_state, state.rng.ext.seed_state]


## ACC-M13-PRESENT
## KAO 0..5 是已确认六主角，须使用本人已交付 person bust；其他 KAO 仍用原成员键。
func test_live_overlay_uses_the_actual_hero_portrait() -> void:
	var box: GameTextBox = _box()
	var overlay: RecordedOverlay = _overlay()
	add_child_autofree(overlay)
	var resolver: ArtResolver = ArtResolver.new()
	resolver.strict = true
	overlay.configure(resolver, box)
	overlay.begin_event("r4_portraits", StoryPresenterBase.TIER_A, true)
	for member: int in [0, 1, 2, 3, 4, 5]:
		overlay.show_portrait(2, member)
		var expected: Texture2D = (
			resolver.resolve(StringName("original:person:%d:bust" % member), &"shared") as Texture2D
		)
		assert_not_null(expected)
		assert_same(overlay._stands[StoryPresenterBase.STAND_LEFT].texture, expected)
		assert_false(overlay._placeholders[StoryPresenterBase.STAND_LEFT])
	for member: int in DELIVERED:
		overlay.show_portrait(1, member)
		var expected: Texture2D = (
			resolver.resolve(StringName("original:portrait:%d" % member), &"shared") as Texture2D
		)
		assert_same(overlay._stands[StoryPresenterBase.STAND_RIGHT].texture, expected)
		assert_false(overlay._placeholders[StoryPresenterBase.STAND_RIGHT])
	assert_eq(resolver.strict_report(), [] as Array[Dictionary])
	overlay.end_event()


## ACC-M13-PRESENT
## 真正交付的八位 KAO 各自解析到自身 manifest，不借用其他人物；七张 xa 均能加载。
func test_seven_descriptions_and_delivered_portraits_resolve() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	var catalog: StoryGalleryCatalog = StoryGalleryCatalog.new()
	for index: int in KEYS.size():
		assert_true(catalog.event_keys().has(KEYS[index]))
		var description: StoryPresentation = catalog.description(KEYS[index])
		assert_not_null(description)
		if description == null:
			continue
		var illustration: StringName = StringName("story:xa1_%d" % (index + 1))
		assert_not_null(resolver.resolve(illustration, &"shared"), String(illustration))
		assert_true(
			description.beats.any(
				func(beat: StoryBeat) -> bool: return beat.illustration == illustration
			)
		)
	for member: int in DELIVERED:
		var key: StringName = StringName("original:portrait:%d" % member)
		assert_not_null(resolver.resolve(key, &"shared"), String(key))
		var path: String = "res://content/art/shared/portraits/portrait_%d/manifest.json" % member
		var manifest: Dictionary = JSON.parse_string(PackFiles.read_text(path))
		var original_kao: float = manifest["original_kao"]
		assert_eq(original_kao, float(member))
		var entity_key: String = manifest["entity_key"]
		assert_eq(entity_key, String(key))


## ACC-M13-PRESENT
## 七事件均可正常逐拍重看并跳过；重看不执行 VM、不触及 GameState 或任何随机源。
func test_gallery_replays_all_seven_without_state_or_rng_changes() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var before: Dictionary = state.to_dict()
	var seeds: Array[int] = _seeds(state)
	var box: GameTextBox = _box()
	var replay: StoryReplay = StoryReplay.new()
	add_child_autofree(replay)
	var overlay: RecordedOverlay = _overlay()
	replay.setup(overlay, box, ArtResolver.new())
	replay.text_service = TextService.load_from("res://data/text")
	var catalog: StoryGalleryCatalog = StoryGalleryCatalog.new()
	for key: String in KEYS:
		var description: StoryPresentation = catalog.description(key)
		assert_not_null(description)
		if description == null:
			continue
		for skip: bool in [false, true]:
			replay.play(description)
			var frames: int = 0
			while replay.playing and frames < 100:
				frames += 1
				if skip:
					replay.request_skip()
				else:
					box.tick(100.0)
					box.advance()
				await get_tree().process_frame
			assert_false(replay.playing, key)
			assert_eq(replay.applied_beats.size(), description.beats.size(), key)
			var text_count: int = 0
			for beat: StoryBeat in description.beats:
				if beat.cue == StoryBeat.CUE_TEXT:
					text_count += 1
			assert_eq(replay.shown.size(), text_count, key)
	assert_eq(state.to_dict(), before)
	assert_eq(_seeds(state), seeds)


func _route(data: GameData, mode: String, directory: String) -> Dictionary:
	var scenario: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/scenarios/route_joao.json")
	)
	var driver: RouteDriver = RouteDriver.new(scenario)
	var director: StoryDirector
	var overlay: RecordedOverlay
	if mode != "none":
		director = StoryDirector.new()
		add_child_autofree(director)
		overlay = _overlay()
		director.setup(overlay, _box(), ArtResolver.new())
		var interaction: PresentedRouteInteraction = PresentedRouteInteraction.new()
		interaction.director = director
		interaction.service = TextService.load_from(directory.path_join("text"))
		interaction.skip_a = mode == "skip"
		driver.interaction_factory = func() -> RouteInteraction: return interaction
		driver.session_ready = func(session: GameSession) -> void:
			session.events.emitted.connect(director.on_event)
	var code: int = await driver.run(data, directory)
	assert_eq(code, 0, "route_joao " + mode)
	var state: GameState = driver.session.ctx.state
	var summary: Dictionary = driver.summary()
	var result: Dictionary = {
		"summary": summary,
		"state": state.to_dict(),
		"rng": _seeds(state),
	}
	if overlay != null:
		result["illustrations"] = overlay.illustrations.duplicate()
		result["portraits"] = overlay.portraits.duplicate()
		if director.text_box.active:
			director.text_box.dismiss()
		director.text_box.queue_free()
		director.queue_free()
		await get_tree().process_frame
	return result


## ACC-M13-PRESENT
## 同一真实 route_joao、同 seed、同答案、同合法构造三次执行；摘要、完整状态与三 RNG 都逐项相同。
func test_real_joao_route_a_skip_and_none_are_identical() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("未配置真实生成数据；不计为通过")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var plain: Dictionary = await _route(data, "none", directory)
	var normal: Dictionary = await _route(data, "a", directory)
	var skipped: Dictionary = await _route(data, "skip", directory)
	for presented: Dictionary in [normal, skipped]:
		var presented_summary: Dictionary = presented["summary"]
		var plain_summary: Dictionary = plain["summary"]
		assert_eq(presented_summary, plain_summary, "相同完整路线摘要")
		var presented_state: Dictionary = presented["state"]
		var plain_state: Dictionary = plain["state"]
		assert_eq(presented_state, plain_state, "相同完整状态")
		var presented_rng: Array = presented["rng"]
		var plain_rng: Array = plain["rng"]
		assert_eq(presented_rng, plain_rng, "main/story/ext 三源相同")
		var art: Array = presented["illustrations"]
		assert_true(art.has(&"story:xa1_2"), "真实路线刺客事件触发插图")
		assert_true(art.has(&"story:xa1_3"), "真实路线审判会触发插图")
		var members: Array = presented["portraits"]
		assert_true(members.has(18), "真实 CC 经导演显示莱昂本人")
		assert_true(members.has(31), "真实 CC 经导演显示洛克本人")
	var plain_summary: Dictionary = plain["summary"]
	var route_entries: Array = plain_summary["entries"]
	print(
		"R4_STORY_ROUTE_EQ ",
		(
			JSON
			. stringify(
				{
					"status": plain["summary"]["status"],
					"phase": plain["summary"]["final_phase"],
					"rng": plain["rng"],
					"events": route_entries.size(),
					"state_sha256": JSON.stringify(plain["state"]).sha256_text(),
					"summary_sha256": JSON.stringify(plain["summary"]).sha256_text(),
					"a_illustrations": normal["illustrations"],
					"skip_illustrations": skipped["illustrations"],
				}
			)
		)
	)
