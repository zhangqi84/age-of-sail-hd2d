# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# #220 回想画廊与剧情改写文本包：A 级演出播放完一次（跳过也算）后解锁写入本地偏好而非存档；
# 画廊清单随描述文件增减变化；独立重看不改 GameState 与三个随机源；改写文本取自 story_modern 包；
# 标题菜单“回想”入口不回答菜单、不改原版选项编号；键盘、手柄、触屏都能操作画廊与重看。
# 输入只注入真实设备事件（Input.parse_input_event）；GUT 界面可能截获触点，被测层临时抬到 100。
extends GutTest

const SAMPLE_KEY: String = "SNR1:00000032"
const SAMPLE_ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
const T_MOTHER: String = "dos-zh:SNR1.MES:byte:00001294"
const T_JOAO: String = "dos-zh:SNR1.MES:byte:0000162A"
const T_MISSION: String = "dos-zh:SNR1.MES:byte:00001962"
const T_ROCK: String = "dos-zh:SNR1.MES:byte:00001A4E"
const T_MENTOR: String = "dos-zh:SNR1.MES:byte:00001A68"
const T_LAST: String = "dos-zh:SNR1.MES:byte:00001AB8"
const MISSION_KEY: String = "story:modern.snr1_00000032.mission"
const MENTOR_KEY: String = "story:modern.snr1_00000032.mentor"
const TEST_DIRECTORY: String = "user://nk2_story_gallery_test"
const TOP_LAYER: int = 100

var original_size: Vector2i
var host: GameUi
var box: GameTextBox
var coordinator: GameUiCoordinator
var backend: MemorySaveBackend
var store: StoryGalleryStore
var replay: StoryReplay
var gallery: StoryGallery
var answers: Array[Choice] = []


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	host = GameUi.new()
	host.layer = TOP_LAYER
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	box.speed = 0
	coordinator = GameUiCoordinator.new()
	coordinator.platform = DesktopPlatformServices.new()
	add_child_autofree(coordinator)
	var settings: AppSettings = AppSettings.new(MemorySaveBackend.new())
	coordinator.configure(
		host,
		box,
		settings,
		settings.load_settings(),
		"user://missing-story-gallery",
		ArtResolver.new("user://missing-story-gallery")
	)
	box.speed = 0
	backend = MemorySaveBackend.new()
	store = StoryGalleryStore.new(backend)
	replay = StoryReplay.new()
	add_child_autofree(replay)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	replay.setup(overlay, box, ArtResolver.new("user://nk2_gallery_art", "user://nk2_none"))
	gallery = StoryGallery.new()
	gallery.setup(store, replay)
	coordinator.attach_gallery(gallery)
	answers.clear()
	_clear_directory()


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	if box.active:
		box.release_for_quit()
	_clear_directory()
	get_window().size = original_size
	await get_tree().process_frame


func frames(count: int = 2) -> void:
	for index: int in count:
		await get_tree().process_frame


func pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)


func key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)


func touch_at(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = point
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await frames(1)


func tap(control: Control) -> void:
	await frames(1)
	assert_true(control.is_visible_in_tree(), "触点目标不可见：%s" % control)
	var point: Vector2 = control.get_global_rect().get_center()
	assert_true(get_viewport().get_visible_rect().has_point(point), "触点在屏幕外，先滚动到目标：%s" % control)
	await touch_at(control.get_global_rect().get_center())
	await frames(1)


## 触屏经引擎鼠标模拟到达全屏热区（与 test_story_director 相同的注入方式）。
func tap_hotspot(hotspot: Control) -> void:
	assert_gte(hotspot.size.y, UiScale.target())
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = hotspot.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await frames(1)


func poll_until(condition: Callable, limit: int = 240) -> bool:
	for frame: int in limit:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func ask(menu: MenuSpec) -> void:
	answers.append(await host.choose(menu))


func title_menu() -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"app.title")
	menu.cancellable = false
	var keys: Array[String] = ["title.load", "title.new", "title.options", "title.quit"]
	for index: int in keys.size():
		menu.options.append(MenuOption.make(index, TextRef.ui(keys[index])))
	return menu


func focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _listed() -> Array[String]:
	var keys: Array[String] = []
	for event_key: String in gallery.buttons:
		keys.append(event_key)
	return keys


func _clear_directory() -> void:
	var folder: DirAccess = DirAccess.open(TEST_DIRECTORY)
	if folder == null:
		return
	for file_name: String in folder.get_files():
		folder.remove(file_name)


func _write(file_name: String, document: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(TEST_DIRECTORY)
	var file: FileAccess = FileAccess.open(TEST_DIRECTORY.path_join(file_name), FileAccess.WRITE)
	var text: String = document if document is String else JSON.stringify(document)
	file.store_string(text)
	file.close()


func _minimal(event_key: String) -> Dictionary:
	return {
		"beats": [{"cue": "start"}, {"cue": "end"}],
		"event": event_key,
		"format": 1,
		"tier": "A",
	}


func _sample_text() -> String:
	return PackFiles.read_text(StoryPresentation.DIRECTORY.path_join("snr1_00000032.json"))


func _state() -> GameState:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	return GameState.from_dict(data.initial_state())


func _seeds(state: GameState) -> Array[int]:
	return [state.rng.main.seed_state, state.rng.story.seed_state, state.rng.ext.seed_state]


func _sample_steps() -> Dictionary:
	var steps: Array = [
		["c0", {"presentation": 2}],
		["c8", {"text_id": T_JOAO}],
		["c7", {}],
		["c0", {"presentation": 1}],
		["c8", {"text_id": T_MISSION}],
		["c7", {}],
		["c8", {"text_id": T_MENTOR}],
		["c7", {}],
	]
	var nodes: Dictionary = {}
	for index: int in steps.size():
		var step: Array = steps[index]
		var next: String = "n%d" % (index + 1) if index + 1 < steps.size() else ""
		nodes["n%d" % index] = {
			"op": "native",
			"command": step[0],
			"args": step[1],
			"successors": [] if next.is_empty() else [next]
		}
	return nodes


## ACC-M13-PRESENT
## 真实 EventRunner 执行 A 级事件并在第一页跳过：解锁写入偏好后端（story_gallery），
## GameState 序列化与随机源不含解锁；新实例从同一后端读回；B 级事件不解锁。
func test_a_level_unlock_goes_to_local_preferences_not_save() -> void:
	var director: StoryDirector = StoryDirector.new()
	add_child_autofree(director)
	var overlay: StoryOverlay = StoryOverlay.new()
	overlay.time_scale = 0.0
	director.setup(overlay, box, ArtResolver.new("user://nk2_gallery_art", "user://nk2_none"))
	director.gallery = store
	var input: GameInteraction = GameInteraction.new(host, box)
	input.story = director
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, input, events, Services.for_state(state, data, events)
	)
	events.emitted.connect(director.on_event)
	var seeds: Array[int] = _seeds(state)
	var done: Array[bool] = [false]
	var run: Callable = func() -> void:
		await EventRunner.new().run(
			ctx,
			{"nodes": _sample_steps()},
			{"id": SAMPLE_ENTRY, "scope": "personal", "start": "n0"}
		)
		done[0] = true
	run.call()
	assert_true(await poll_until(func() -> bool: return box.active and overlay._waiting))
	assert_false(store.is_unlocked(SAMPLE_KEY), "播放完之前不解锁")
	director.request_skip()
	assert_true(await poll_until(func() -> bool: return done[0]), "跳过后事件应结束")
	assert_true(store.is_unlocked(SAMPLE_KEY), "跳过也算播放完一次")
	assert_eq(backend.list(), PackedStringArray([StoryGalleryStore.NAME]), "只写偏好文件")
	var saved: Dictionary = JSON.parse_string(
		backend.read(StoryGalleryStore.NAME).get_string_from_utf8()
	)
	var unlocked: Dictionary = saved["unlocked"]
	assert_true(unlocked.has(SAMPLE_KEY))
	var serialized: String = JSON.stringify(state.to_dict())
	assert_false(serialized.contains(SAMPLE_KEY), "存档字典不含解锁记录")
	assert_false(serialized.contains(StoryGalleryStore.NAME))
	assert_eq(_seeds(state), seeds, "解锁不碰随机")
	assert_true(StoryGalleryStore.new(backend).is_unlocked(SAMPLE_KEY), "重启后从偏好读回")
	# B 级（无描述）事件结束不解锁。
	director.on_event(_event(&"story.event_started", {"entry": "dos-zh:SNR1.DAT:event:00000099"}))
	director.on_event(_event(&"story.event_finished", {}))
	assert_eq(store.unlocked(), PackedStringArray([SAMPLE_KEY]))


func _event(type: StringName, payload: Dictionary) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = type
	event.data = payload
	return event


## ACC-M13-PRESENT
## 清单只来自描述文件：增加、删除文件后重开画廊即变化；元数据定分组与标题，未登记的按脚本归组、
## 显示事件键；格式错误的描述不列出；未解锁显示封蜡与锁定说明且不可选。
func test_gallery_list_follows_description_files() -> void:
	gallery.catalog.directory = TEST_DIRECTORY
	_write("snr1_00000032.json", _sample_text())
	coordinator._open_gallery()
	await frames()
	assert_eq(_listed(), [SAMPLE_KEY] as Array[String])
	var locked: Button = gallery.buttons[SAMPLE_KEY]
	assert_eq(locked.text, host.label(TextRef.ui("gallery.locked")))
	assert_true(locked.disabled)
	assert_true(gallery._replay_button.disabled)
	assert_not_null((locked.get_node(^"Thumbnail") as TextureRect).texture)
	assert_false(locked.has_meta(&"preview_loaded"), "不取未解锁剧情的插图")
	gallery.close()
	_write("snr2_0000004c.json", _minimal("SNR2:0000004C"))
	_write("snr1_0000ffff.json", _minimal("SNR1:0000FFFF"))
	_write("snr3_00000036.json", '{"format": 1}')
	store.unlock("SNR2:0000004C")
	store.unlock("SNR1:0000FFFF")
	coordinator._open_gallery()
	await frames()
	assert_eq(_listed(), [SAMPLE_KEY, "SNR1:0000FFFF", "SNR2:0000004C"] as Array[String])
	var catalina: Button = gallery.buttons["SNR2:0000004C"]
	assert_false(catalina.disabled)
	var title: String = host.text_service.plain(TextRef.of(&"story:gallery.title.snr2_0000004c"))
	assert_eq(catalina.text, title)
	assert_eq(title, "遗剑")
	assert_true(await RealInput.click_control(get_tree(), catalina))
	assert_eq(gallery._caption.text, title)
	assert_false(gallery._replay_button.disabled)
	assert_true(gallery.visible, "点列表先看预览")
	assert_eq(gallery.buttons["SNR1:0000FFFF"].text, "SNR1:0000FFFF", "未登记元数据显示事件键")
	var groups: Array[String] = []
	for group: Dictionary in gallery.catalog.groups():
		groups.append(group["hero"])
	assert_eq(groups, ["joao", "catalina"] as Array[String])
	gallery.close()
	DirAccess.remove_absolute(TEST_DIRECTORY.path_join("snr1_00000032.json"))
	coordinator._open_gallery()
	await frames()
	assert_eq(_listed(), ["SNR1:0000FFFF", "SNR2:0000004C"] as Array[String])
	gallery.close()


## ACC-M13-PRESENT
## 独立重看只按描述播放：台词按拍顺序（改写取自 story_modern 包，参数取解锁时记下的值），
## 不运行剧情 VM；重看前后 GameState 与 main、story、ext 三个随机源都不变；结束回到画廊。
func test_replay_leaves_game_state_and_random_sources_untouched() -> void:
	var state: GameState = _state()
	state.rng.ext.idle_draws(3)
	var before: Dictionary = state.to_dict()
	var seeds: Array[int] = _seeds(state)
	store.unlock(SAMPLE_KEY, {T_MENTOR: ["若昂"]})
	coordinator._open_gallery()
	await frames()
	var rendered: Array[String] = []
	assert_not_null(gallery._preview.texture)
	assert_true(await RealInput.click_control(get_tree(), gallery._replay_button))
	for page: int in 20:
		await poll_until(func() -> bool: return box.active or not replay.playing)
		if not replay.playing:
			break
		box.tick(10.0)
		rendered.append(box.rendered)
		box.advance()
		await frames(1)
	assert_false(replay.playing)
	assert_eq(
		replay.shown,
		[T_MOTHER, T_JOAO, MISSION_KEY, T_ROCK, MENTOR_KEY, T_LAST] as Array[String],
		"逐拍文本（母亲一拍也播放：重看按描述，不按分支）"
	)
	assert_eq(replay.applied_beats, [0, 1, 2, 3, 4, 5, 6, 7] as Array[int])
	var mission: String = host.text_service.plain(TextRef.of(StringName(MISSION_KEY)))
	assert_true(rendered.has(mission))
	assert_true(mission.begins_with("去寻找祭司王约翰"), "#258：沿用用户审定专名")
	assert_true(rendered.has("洛克，我任命你为若昂的教官。把他锻炼成一名真正的水手。"))
	assert_eq(state.to_dict(), before)
	assert_eq(_seeds(state), seeds)
	assert_true(await poll_until(func() -> bool: return gallery.visible), "重看结束回到画廊")
	assert_same(focus(), gallery.buttons[SAMPLE_KEY])
	gallery.close()


## ACC-M13-PRESENT
## 改写文本从剧情改写文本包取得；UI 包不再有 story.modern 键；文本包只收 story: 前缀。
func test_rewrite_text_comes_from_story_pack() -> void:
	var service: TextService = TextService.load_from("res://content/text")
	var mission: String = service.plain(TextRef.of(StringName(MISSION_KEY)))
	assert_true(mission.begins_with("去寻找祭司王约翰"), "#258：沿用用户审定专名")
	var ui_only: TextService = TextService.new()
	ui_only._load_directory("res://content/text/ui", true)
	assert_eq(ui_only.plain(TextRef.of(StringName(MISSION_KEY))), MISSION_KEY, "UI 包里没有")
	var description: StoryPresentation = StoryPresentation.load_for(SAMPLE_KEY)
	var keys: Array[String] = []
	for beat: StoryBeat in description.beats:
		if not beat.text_key.is_empty():
			keys.append(String(beat.text_key))
	assert_eq(keys, [MISSION_KEY, MENTOR_KEY] as Array[String])
	var rejected: StoryBeat = StoryBeat.parse(
		{
			"cue": "text",
			"text_id": T_MISSION,
			"text": {"key": "ui:story.modern.x", "of": T_MISSION, "source": "rewrite"}
		},
		0,
		[]
	)
	assert_null(rejected, "旧 ui:story.modern. 键不再接受")


## ACC-M13-PRESENT
## 标题菜单“回想”入口：原版选项编号不变，入口不回答菜单；返回后焦点回到入口，仍可回答原版选项。
func test_title_entry_opens_gallery_without_answering() -> void:
	ask(title_menu())
	await frames()
	assert_not_null(host._gallery_button)
	var keys: Array[String] = ["title.load", "title.new", "title.options", "title.quit"]
	for index: int in keys.size():
		assert_eq(host._buttons[index].text, host.label(TextRef.ui(keys[index])), "原版选项在前")
	await tap(host._gallery_button)
	assert_true(gallery.visible, "触屏点“回想”打开画廊")
	assert_false(host.active)
	assert_false(host._panel.visible, "画廊期间标题菜单不显示")
	assert_eq(answers.size(), 0, "不回答标题菜单")
	await pad(JOY_BUTTON_B)
	assert_false(gallery.visible, "手柄 B 返回")
	assert_true(host.active)
	assert_same(focus(), host._gallery_button)
	assert_eq(answers.size(), 0)
	await tap(host._buttons[2])
	assert_true(await poll_until(func() -> bool: return answers.size() == 1))
	assert_eq(answers[0].value, 2, "原版选项编号不变")


## ACC-M13-PRESENT
## 键盘、手柄、触屏：手柄 A 选中事件开始重看，键盘 Enter 与触屏点击推进，Esc 跳过回到画廊，
## 触屏点“返回”离开画廊；未解锁的事件不能选中。
func test_keyboard_pad_and_touch_drive_gallery_and_replay() -> void:
	store.unlock(SAMPLE_KEY)
	var overlay: StoryOverlay = replay.presenter as StoryOverlay
	overlay._layer.layer = TOP_LAYER
	coordinator._open_gallery()
	await frames()
	assert_same(focus(), gallery.buttons[SAMPLE_KEY])
	assert_true(coordinator.repeat_allowed(), "画廊内手柄方向连发可用")
	await pad(JOY_BUTTON_A)
	assert_true(await poll_until(func() -> bool: return box.active), "手柄 A 开始重看")
	assert_true(replay.playing)
	assert_false(gallery.visible)
	box.tick(10.0)
	var first: String = box.rendered
	await key(KEY_ENTER)
	assert_true(await poll_until(func() -> bool: return box.active and box.rendered != first))
	box.tick(10.0)
	var second: String = box.rendered
	await tap_hotspot(overlay._hotspot)
	assert_true(
		await poll_until(func() -> bool: return box.active and box.rendered != second), "触屏点击热区推进"
	)
	await key(KEY_ESCAPE)
	assert_true(await poll_until(func() -> bool: return not replay.playing), "Esc 跳过")
	assert_eq(replay.shown.size(), 6, "跳过后其余文本拍只应用画面")
	assert_true(await poll_until(func() -> bool: return gallery.visible))
	assert_same(focus(), gallery.buttons[SAMPLE_KEY])
	# 返回固定在滚动区之外，不必滚到最后一项。
	assert_false(gallery._scroll.is_ancestor_of(gallery.back_button))
	await frames()
	await tap(gallery.back_button)
	assert_false(gallery.visible, "触屏点返回离开画廊")


## RCW-0263：未解锁回想在高 DPI（device_factor=2.0）下，下方翻页铆扣透明热区不得压住「返回」，
## 720p 与 1080p 左键单击「返回」中央均一次退出画廊，且向下铆扣仍可翻页。
func test_locked_gallery_back_button_clickable_at_high_dpi() -> void:
	var saved_dpi: float = UiScale.device_factor
	UiScale.device_factor = 2.0
	for window_size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window_size
		coordinator._open_gallery()
		await frames()
		assert_true(gallery.visible, "%s 打开未解锁回想" % [window_size])
		var back_rect: Rect2 = gallery.back_button.get_global_rect()
		var down_rect: Rect2 = gallery._frame_scroll.down.get_global_rect()
		assert_false(
			down_rect.intersects(back_rect),
			"%s 向下铆扣热区 %s 不得压住返回 %s" % [window_size, down_rect, back_rect]
		)
		var point: Vector2 = back_rect.get_center()
		var down_event: InputEventMouseButton = InputEventMouseButton.new()
		down_event.button_index = MOUSE_BUTTON_LEFT
		down_event.pressed = true
		down_event.position = point
		Input.parse_input_event(down_event)
		await frames()
		var up_event: InputEventMouseButton = InputEventMouseButton.new()
		up_event.button_index = MOUSE_BUTTON_LEFT
		up_event.pressed = false
		up_event.position = point
		Input.parse_input_event(up_event)
		await frames()
		assert_false(gallery.visible, "%s 左键单击返回中央应一次退出回想" % [window_size])
	UiScale.device_factor = saved_dpi
