# 验收：无（RC-301 P2，RCW-0175：回想重看马修码头剧情整段全黑，实玩垫着港口底图）
# 实玩剧情垫设施、府邸底图时，解锁回想一并记下底图美术键；重看照它铺底图、压暗与实玩相同。
# 旧版本解锁没有记录时按剧情触发数据（城内活动＋港口）推底图；街上、海上剧情推不出，仍按 RC-128 全黑。
extends GutTest

const SAMPLE_KEY: String = "SNR1:00000032"
const SAMPLE_ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
const PUB_KEY: StringName = &"facility:pub:fixture"


class KeyArt:
	extends ArtResolver

	func resolve(id: StringName, _art_set: StringName = &"classic") -> Resource:
		return PlaceholderTexture2D.new() if String(id).begins_with("facility:") else null


var box: GameTextBox
var original_size: Vector2i


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	box = GameTextBox.new()
	add_child_autofree(box)
	box.speed = 0


func after_each() -> void:
	if box.active:
		box.release_for_quit()
	get_window().size = original_size
	await get_tree().process_frame


func _event(type: StringName, payload: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = payload
	return event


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


## 实玩底图层按剧情入口报出所垫底图的键；剧情结束后仍取得到（导演组件解锁时用），别的入口取不到。
func test_backdrop_reports_key_for_entry() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var session: GameSession = _session()
	var art: KeyArt = KeyArt.new()
	backdrop.on_event(_event(&"city.door", {"building_id": 1}), session, art)
	backdrop.on_event(_event(&"story.event_started", {"entry": SAMPLE_ENTRY}), session, art)
	var pub: StringName = FacilityView.background_key(&"pub", 2)
	assert_eq(backdrop.key_for(SAMPLE_ENTRY), pub, "门口剧情记下酒馆底图键")
	backdrop.on_event(_event(&"story.event_finished"), session, art)
	assert_eq(backdrop.key_for(SAMPLE_ENTRY), pub, "结束后解锁时仍取得到")
	assert_eq(backdrop.key_for("dos-zh:SNR1.DAT:event:00000099"), &"", "别的剧情取不到")
	backdrop.on_event(_event(&"city.moved"), session, art)
	backdrop.on_event(_event(&"story.event_started", {"entry": SAMPLE_ENTRY}), session, art)
	assert_eq(backdrop.key_for(SAMPLE_ENTRY), &"", "街上剧情不垫底图")


## A 级剧情播完解锁时，记录里带上实玩底图键；重启读回仍在，之后无底图的解锁不冲掉它。
func test_unlock_records_backdrop() -> void:
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: StoryGalleryStore = StoryGalleryStore.new(backend)
	var director: StoryDirector = StoryDirector.new()
	add_child_autofree(director)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	director.setup(overlay, box, ArtResolver.new("user://nk2_rc301_art", "user://nk2_none"))
	director.gallery = store
	var asked: Array[String] = []
	director.backdrop_key = func(entry: String) -> StringName:
		asked.append(entry)
		return PUB_KEY
	director.on_event(_event(&"story.event_started", {"entry": SAMPLE_ENTRY}))
	director.request_skip()
	director.on_event(_event(&"story.event_finished"))
	assert_eq(asked, [SAMPLE_ENTRY] as Array[String], "按本次剧情入口取底图键")
	assert_eq(store.backdrop_for(SAMPLE_KEY), PUB_KEY)
	var reloaded: StoryGalleryStore = StoryGalleryStore.new(backend)
	assert_eq(reloaded.backdrop_for(SAMPLE_KEY), PUB_KEY, "重启后读回")
	reloaded.unlock(SAMPLE_KEY, {})
	assert_eq(reloaded.backdrop_for(SAMPLE_KEY), PUB_KEY, "无底图的解锁不冲掉")
	assert_eq(reloaded.backdrop_for("SNR1:00000099"), &"", "没记录为空")


func _play(store: StoryGalleryStore, fallback: Callable = Callable()) -> Dictionary:
	var replay: StoryReplay = StoryReplay.new()
	add_child_autofree(replay)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	replay.setup(overlay, box, KeyArt.new())
	replay.store = store
	if fallback.is_valid():
		replay.fallback_backdrop = fallback
	var seen: Dictionary = {}
	replay.play(StoryPresentation.load_for(SAMPLE_KEY))
	await poll_until(func() -> bool: return box.active or not replay.playing)
	seen["picture"] = overlay._picture.visible and overlay._picture.texture != null
	seen["backdrop"] = overlay._backdrop
	for page: int in 30:
		if not replay.playing:
			break
		box.tick(10.0)
		box.advance()
		await poll_until(func() -> bool: return box.active or not replay.playing)
	seen["playing"] = replay.playing
	seen["after"] = overlay._picture.visible
	return seen


func poll_until(condition: Callable) -> void:
	for frame: int in 60:
		if condition.call():
			return
		await get_tree().process_frame


## 有底图记录：重看铺这张底图，按描述的舞台底幕压暗（与实玩同）；播完收起。
func test_replay_shows_recorded_backdrop() -> void:
	var store: StoryGalleryStore = StoryGalleryStore.new(MemorySaveBackend.new())
	store.unlock(SAMPLE_KEY, {}, PUB_KEY)
	var seen: Dictionary = await _play(store)
	var picture: bool = seen["picture"]
	var backdrop: StringName = seen["backdrop"]
	var playing: bool = seen["playing"]
	var after: bool = seen["after"]
	assert_true(picture, "重看铺实玩底图")
	assert_eq(backdrop, StoryPresentation.BACKDROP_STAGE, "压暗与实玩相同，不是全黑")
	assert_false(playing, "播完")
	assert_false(after, "播完收起底图")


## 没有底图记录（街上剧情、旧版本解锁）：仍全黑（RC-128），不铺图。
func test_replay_without_record_stays_black() -> void:
	var store: StoryGalleryStore = StoryGalleryStore.new(MemorySaveBackend.new())
	store.unlock(SAMPLE_KEY, {})
	var seen: Dictionary = await _play(store)
	var picture: bool = seen["picture"]
	var backdrop: StringName = seen["backdrop"]
	assert_false(picture)
	assert_eq(backdrop, StoryPresentation.BACKDROP_BLACK)


## 跟进：旧解锁没记底图时，按剧情触发数据（城内活动＋港口）推出与实玩门口相同的设施底图；
## 没写港口或活动（街上、海战前后）时推不出。
func test_trigger_key_matches_live_backdrop() -> void:
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var session: GameSession = _session()
	var art: KeyArt = KeyArt.new()
	backdrop.on_event(_event(&"city.door", {"building_id": 1}), session, art)
	backdrop.on_event(_event(&"story.event_started", {"entry": SAMPLE_ENTRY}), session, art)
	var live: StringName = backdrop.key_for(SAMPLE_ENTRY)
	var entry: Dictionary = {
		"id": SAMPLE_ENTRY,
		"trigger":
		{
			"kind": "town_context",
			"params": {"activity": "town_activity_1", "port": {"_id": 0, "kind": "port"}}
		}
	}
	assert_ne(live, &"")
	assert_eq(backdrop.trigger_key(session.ctx.data, art, entry), live, "与实玩门口底图相同")
	var street: Dictionary = {
		"id": SAMPLE_ENTRY,
		"trigger": {"kind": "town_context", "params": {"activity": "town_activity_1"}}
	}
	assert_eq(backdrop.trigger_key(session.ctx.data, art, street), &"", "没写港口推不出")
	var battle: Dictionary = {"id": SAMPLE_ENTRY, "trigger": {"kind": "battle_after"}}
	assert_eq(backdrop.trigger_key(session.ctx.data, art, battle), &"", "海战前后推不出")


## 跟进：解锁记录里没有底图键时，重看按推出的底图铺图（旧版本解锁也有背景）。
func test_replay_falls_back_to_trigger_backdrop() -> void:
	var store: StoryGalleryStore = StoryGalleryStore.new(MemorySaveBackend.new())
	store.unlock(SAMPLE_KEY, {})
	var seen: Dictionary = await _play(
		store, func(key: String) -> StringName: return PUB_KEY if key == SAMPLE_KEY else &""
	)
	var picture: bool = seen["picture"]
	var backdrop: StringName = seen["backdrop"]
	assert_true(picture, "旧解锁按剧情推出的底图铺图")
	assert_eq(backdrop, StoryPresentation.BACKDROP_STAGE)


## 跟进（真实数据，需 NEWKOUKAI2_DATA）：每段回想都在已载入剧本里找得到条目；
## RCW-0175 的马修码头剧情（SNR3:0000043A）推得出能载入的底图。
func test_real_catalog_derives_backdrops() -> void:
	var root: String = OS.get_environment("NEWKOUKAI2_DATA")
	if root.is_empty():
		pending("需要 NEWKOUKAI2_DATA")
		return
	var data: GameData = GameData.load_from(root)
	var service: StoryService = StoryCatalog.load_from(root, data)
	var art: ArtResolver = ArtResolver.new(root)
	var host: Node = Node.new()
	add_child_autofree(host)
	var backdrop: FacilityStoryBackdrop = FacilityStoryBackdrop.of(host)
	var derived: int = 0
	var keys: PackedStringArray = StoryGalleryCatalog.new().event_keys()
	assert_gt(keys.size(), 0)
	for key: String in keys:
		var entry: Dictionary = StoryCatalog.entry_for(service, key)
		assert_false(entry.is_empty(), "找得到条目：%s" % key)
		if not backdrop.trigger_key(data, art, entry).is_empty():
			derived += 1
	gut.p("推得出底图的回想：%d／%d" % [derived, keys.size()])
	var matthew: StringName = backdrop.trigger_key(
		data, art, StoryCatalog.entry_for(service, "SNR3:0000043A")
	)
	assert_ne(matthew, &"", "马修码头剧情推得出底图")
	assert_not_null(art.resolve(matthew, &"shared"), "底图能载入：%s" % matthew)
