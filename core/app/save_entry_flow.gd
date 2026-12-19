# K13 AP-5：中文1C168与26836/2683F；DEC-LOAD-TRANSACTION。
class_name SaveEntryFlow
extends RefCounted
const MANUAL_SLOT_COUNT: int = 10


static func run(session: GameSession, loading: bool = true) -> FlowResult:
	var resume: StringName = save_resume(session)
	if not loading and (not session.manual_save_open or resume == &""):
		Diagnostics.warn(&"app.save_point_rejected")
		return FlowResult.make(FlowResult.Kind.CANCELLED)
	if session.save_store == null:
		Diagnostics.warn(&"app.save_backend_unwired")
		return FlowResult.make()
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var focus: int = -1
	while ctx.state == owner:
		var menu: SaveMenuSpec = build_menu(session, loading)
		menu.initial_focus = focus
		var choice: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner:
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
		if choice.cancelled or choice.value == 255:
			return FlowResult.make()
		if choice.value < 0 or choice.value >= menu.options.size():
			continue
		focus = choice.value
		var status: SaveSlotStatus = menu.slots[choice.value]
		var slot: String = status.slot
		if loading:
			var loaded: SaveLoadResult = session.save_store.load(slot)
			if loaded.error != OK:
				await ctx.ui.show_text(load_failure(loaded.reason))
				continue
			var prompt: TextRef = TextRef.ui("save.load_confirm")
			if not loaded.data.ending.is_empty():
				prompt = TextRef.ui("save.load_ending_confirm")
			var confirmed: Choice = await ctx.ui.confirm(prompt)
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if confirmed.value == 0:
				continue
			if not adopt_loaded(session, loaded):
				await ctx.ui.show_text(TextRef.ui("save.load_failed"))
				continue
			return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED, 1)
		# A2 城市 16（主导 11-18）：空档位直接写入（随后出“已存档”短讯）；覆盖旧档仍先问。
		if status.exists:
			var confirmed: Choice = await ctx.ui.confirm(
				TextRef.ui("save.write_confirm", [menu.options[choice.value].label])
			)
			if ctx.state != owner:
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
			if confirmed.value == 0:
				continue
		var error: Error = write(session, slot, &"manual", resume)
		if error != OK:
			await ctx.ui.show_text(TextRef.ui("save.write_failed"))
			continue
		return FlowResult.make(FlowResult.Kind.OK, 1)
	return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)


## 手动存档的恢复点：海上航行（原版入口）为 sea；DEC-CITY-SAVE 港内漫步为 city；其余为空（不可存）。
static func save_resume(session: GameSession) -> StringName:
	var port_id: int = session.ctx.state.world.current_port_id
	if session.phase == GameFlow.Phase.SEA and port_id == -1:
		return &"sea"
	if (
		session.phase == GameFlow.Phase.PORT
		and port_id >= 0
		and not session.ctx.services.city.capture_resume(port_id).is_empty()
	):
		return &"city"
	return &""


static func write(
	session: GameSession,
	slot: String,
	kind: StringName,
	resume: StringName,
	ending: Dictionary = {}
) -> Error:
	if session.save_store == null:
		return ERR_UNCONFIGURED
	var timestamp: int = 0
	if session.timestamp_clock.is_valid():
		timestamp = session.timestamp_clock.call()
	else:
		Diagnostics.warn(&"app.timestamp_clock_unwired")
	var city_mark: Dictionary = {}
	if resume == &"city":
		# DEC-CITY-SAVE：城内档必须带站位；不在该港漫步时不写半截存档。
		city_mark = session.ctx.services.city.capture_resume(
			session.ctx.state.world.current_port_id
		)
		if city_mark.is_empty():
			return ERR_UNAVAILABLE
	var captured: SaveData = SaveData.capture(
		session.ctx.state, maxi(0, timestamp), kind, resume, ending, city_mark
	)
	captured.game_time_seconds = session.sample_elapsed()
	captured.thumbnail = _thumbnail(session)
	return session.save_store.save(slot, captured)


## 缩略图只是显示用：取不到、太大或不是 PNG 都不影响存档本身。
static func _thumbnail(session: GameSession) -> PackedByteArray:
	if not session.thumbnail_provider.is_valid():
		return PackedByteArray()
	var value: Variant = session.thumbnail_provider.call()
	if not value is PackedByteArray:
		Diagnostics.warn(&"app.thumbnail_not_bytes")
		return PackedByteArray()
	var bytes: PackedByteArray = value
	if bytes.is_empty():
		return bytes
	if not SaveData.valid_thumbnail(bytes):
		Diagnostics.warn(&"app.thumbnail_rejected", {"size": bytes.size()})
		return PackedByteArray()
	return bytes


static func autosave(session: GameSession) -> void:
	var slot: String = session.save_store.next_auto_slot() if session.save_store != null else ""
	var error: Error = write(session, slot, &"auto", &"port")
	if error == OK:
		session.events.emit(&"app.autosaved", {"slot": slot})
	else:
		Diagnostics.warn(&"app.autosave_failed", {"error": error})
		await session.ctx.ui.show_text(TextRef.ui("save.auto_failed"))


## latest_slot由调用方按同一次槽状态计算一次后传入（C9），不在逐槽标签内重复解码。
static func slot_label(
	_session: GameSession,
	slot: String,
	summaries: Array[SaveSlotInfo],
	number: int,
	latest_slot: String = ""
) -> TextRef:
	var label: TextRef = _slot_name(slot, number, latest_slot)
	for info: SaveSlotInfo in summaries:
		if info.slot != slot:
			continue
		var hero: Variant = info.hero_name
		if info.hero_name.is_empty():
			hero = TextRef.ui("hero.%d" % info.hero_id)
		var place: Variant = TextRef.ui("save.at_sea")
		if info.port_id >= 0:
			place = info.port_name
			if place is String and place == "":
				place = TextRef.ui("save.port_id", [info.port_id])
		var summary: TextRef = TextRef.ui(
			"save.summary", [label, hero, info.date.year, info.date.month, info.date.day, place]
		)
		# C1：终局存档读回直接播放结局后回标题，列表中明确标出。
		return TextRef.ui("save.ending_slot", [summary]) if not info.ending.is_empty() else summary
	return TextRef.ui("save.empty_slot", [label])


## 中文1BC03/1BF8B..1C041：十槽与日期；其他摘要为DEC-SAVE-POINT增补。
static func build_menu(session: GameSession, loading: bool) -> SaveMenuSpec:
	var menu: SaveMenuSpec = SaveMenuSpec.new()
	menu.id = &"app.load" if loading else &"app.save"
	menu.title = TextRef.ui("menu." + String(menu.id))
	menu.saving = not loading
	var summaries: Array[SaveSlotInfo] = []
	# C9：每次构建菜单只做一轮槽解码；最新自动槽由同一结果推出。
	# RC-442：菜单只做轻量解析（只是状态层坏的档点读档时由 load() 校验出来并提示）。
	var statuses: Array[SaveSlotStatus] = session.save_store.list_menu_status()
	if loading:
		# C8：旧auto迁移失败时只读显示，不删除、不让它从列表消失。
		var legacy: SaveSlotStatus = session.save_store.legacy_auto_status()
		if legacy != null:
			statuses.append(legacy)
	var latest: SaveSlotStatus = SaveStore.latest_auto_of(statuses)
	var latest_slot: String = latest.slot if latest != null else ""
	for status: SaveSlotStatus in statuses:
		if status.valid:
			summaries.append(status.info)
	for status: SaveSlotStatus in statuses:
		if status.slot == "suspend" or (not loading and SaveStore.AUTO_SLOTS.has(status.slot)):
			continue
		var index: int = menu.options.size()
		var label: TextRef = slot_label(session, status.slot, summaries, index + 1, latest_slot)
		if status.exists and not status.valid:
			var name_ref: TextRef = _slot_name(status.slot, index + 1, latest_slot)
			var key: String = "save.corrupt_slot"
			if status.reason == &"save_version":
				key = "save.version_slot"
			elif status.reason in [&"content_packs", &"pack_initial_missing", &"pack_initial"]:
				key = "save.content_slot"
			label = TextRef.ui(key, [name_ref])
		menu.options.append(
			MenuOption.make(index, label, not loading or not status.exists or status.valid)
		)
		menu.slots.append(status)
	return menu


## 战败后只提供能继续航行的普通档。先按摘要排序，再逐槽校验正文，点击时仍复验原槽。
static func latest_loadable_status(session: GameSession) -> SaveSlotStatus:
	if session.save_store == null:
		return null
	var statuses: Array[SaveSlotStatus] = session.save_store.list_menu_status()
	var legacy: SaveSlotStatus = session.save_store.legacy_auto_status()
	if legacy != null:
		statuses.append(legacy)
	var candidates: Array[SaveSlotStatus] = []
	for status: SaveSlotStatus in statuses:
		if status.slot == "suspend" or not status.valid or not status.info.ending.is_empty():
			continue
		candidates.append(status)
	candidates.sort_custom(
		func(a: SaveSlotStatus, b: SaveSlotStatus) -> bool:
			return a.info.saved_at_unix > b.info.saved_at_unix
	)
	for candidate: SaveSlotStatus in candidates:
		var loaded: SaveLoadResult = session.save_store.load(candidate.slot)
		if loaded.error == OK and loaded.data != null and loaded.data.ending.is_empty():
			return candidate
	return null


static func load_slot_direct(session: GameSession, slot: String) -> FlowResult:
	var reason: StringName = &""
	if session.save_store != null and slot != "suspend":
		var loaded: SaveLoadResult = session.save_store.load(slot)
		reason = loaded.reason
		if loaded.error == OK and loaded.data != null and loaded.data.ending.is_empty():
			if adopt_loaded(session, loaded):
				return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED, 1)
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	await ctx.ui.show_text(load_failure(reason))
	if session.ctx != ctx or ctx.state != owner:
		return FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	return FlowResult.make(FlowResult.Kind.CANCELLED)


## DEC-LOAD-TRANSACTION：普通读档和挂起恢复共用完整采用步骤。
static func adopt_loaded(session: GameSession, loaded: SaveLoadResult) -> bool:
	if loaded == null or loaded.error != OK or loaded.data == null:
		return false
	if not session.adopt(loaded.state):
		return false
	session.resume_point = loaded.data.resume_point
	session.ending_resume = loaded.data.ending.duplicate(true)
	session.restart_elapsed(loaded.data.game_time_seconds)
	session.from_port = -1
	session.set_step_input(&"")
	session.ctx.services.calendar.on_load_resume()
	if session.ctx.services.story != null:
		session.ctx.services.story.request_load_rerun(session.ctx.state)
	session.ctx.services.city.reset()
	if session.resume_point == &"city":
		session.ctx.services.city.set_pending_resume(loaded.data.city)
	(session.ctx.services.world as WorldService).restore_saved_sea_origin()
	SuspendFlow.clear(session)
	# 中文1BD3F/1BE9E：采用成功后先清旧效果音，再按新档天气续播。
	AudioCues.sfx_clear(session.ctx)
	AudioCues.resume_storm(session.ctx)
	session.events.emit(&"app.loaded", {"music": session.ctx.state.settings.enabled_option_2})
	return true


static func load_failure(reason: StringName) -> TextRef:
	match reason:
		&"save_version":
			return TextRef.ui("save.load_version")
		&"content_packs", &"pack_initial_missing", &"pack_initial":
			return TextRef.ui("save.load_content")
		&"checksum":  # 预留给未来存储后端的完整性校验；当前后端不产生此原因。
			return TextRef.ui("save.load_checksum")
		&"json", &"header", &"state", &"static_references", &"nation_events", &"save_version_invalid":
			return TextRef.ui("save.load_corrupt")
		_:
			return TextRef.ui("save.load_failed")


static func _slot_name(slot: String, number: int, latest_slot: String) -> TextRef:
	if slot == SaveStore.LEGACY_AUTO_SLOT:
		return TextRef.ui("save.legacy_auto")
	var automatic_index: int = SaveStore.AUTO_SLOTS.find(slot)
	if automatic_index < 0:
		return TextRef.ui("save.slot", [number])
	var key: String = "save.auto_latest" if latest_slot == slot else "save.auto_slot"
	return TextRef.ui(key, [automatic_index + 1])


## 中文1C8FF/1C903→1C0E2：mode3/2同一保存界面，取消仍继续结局。
## CAF=82只失效原港图缓存；现代读档已有CityService.reset，CAF不新增持久字段。
## ending为EndingFlow.terminal_mark，仅退休传入；读回时直接重放生涯画面（C1）。
static func ending_save(session: GameSession, mode: int, ending: Dictionary = {}) -> bool:
	# 中文1BF1C..32按CA4:40/02归一化mode，1C017写槽标签+13；共用保存器，mode记录原调用。
	if session.save_store == null:
		Diagnostics.warn(&"app.save_backend_unwired")
		return false
	var ctx: FlowContext = session.ctx
	var owner: GameState = ctx.state
	var focus: int = -1
	while ctx.state == owner:
		var menu: SaveMenuSpec = build_menu(session, false)
		# A4 结-02（主导定：与存读档面板同款，只换标题和一行说明）。
		menu.title = TextRef.ui("ending.save.title")
		menu.note = TextRef.ui("ending.save.note")
		menu.initial_focus = focus
		var choice: Choice = await ctx.ui.choose(menu)
		if ctx.state != owner or choice.cancelled or choice.value == 255:
			return false
		if choice.value < 0 or choice.value >= menu.slots.size():
			continue
		focus = choice.value
		var status: SaveSlotStatus = menu.slots[choice.value]
		var answer: Choice = await ctx.ui.confirm(
			TextRef.ui(
				"save.write_confirm" if status.exists else "save.new_confirm",
				[menu.options[choice.value].label]
			)
		)
		if ctx.state != owner:
			return false
		if answer.cancelled or answer.value == 0:
			continue
		var resume: StringName = &"port" if owner.world.current_port_id >= 0 else &"sea"
		var error: Error = write(session, status.slot, &"ending", resume, ending)
		session.events.emit(
			&"app.ending_saved", {"mode": mode, "slot": status.slot, "error": error}
		)
		if error != OK:
			await ctx.ui.show_text(TextRef.ui("save.write_failed"))
		return error == OK
	return false
