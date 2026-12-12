# 需求：REQ-M05-NAV   验收：ACC-M05-NAV
extends HdReleaseTest
var original_size: Vector2i


## ACC-M13-INPUT-C24
func test_info_button_visibility_and_touch_target() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	assert_false(overlay.info_button.visible)
	overlay.set_info_available(true)
	watch_signals(overlay)
	await RealInput.press(self, overlay.info_button)
	assert_signal_emit_count(overlay, "info_requested", 1)
	assert_true(overlay.info_button.custom_minimum_size.x >= UiScale.target())
	assert_true(overlay.info_button.custom_minimum_size.y >= UiScale.target())
	overlay.set_info_available(false)
	assert_false(overlay.info_button.visible)


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	get_window().size = Vector2i(960, 640)


func after_each() -> void:
	get_window().size = original_size
	await super.after_each()


class SyntheticArt:
	extends ArtResolver
	var image: Texture2D
	var requested: Array[StringName] = []
	var sets: Array[StringName] = []

	func resolve(id: StringName, art_set: StringName = &"classic") -> Resource:
		requested.append(id)
		sets.append(art_set)
		return image


func _art() -> SyntheticArt:
	var resolver: SyntheticArt = SyntheticArt.new()
	var image: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	resolver.image = ImageTexture.create_from_image(image)
	return resolver


func _event(kind: StringName, payload: Dictionary = {}) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = kind
	event.data = payload
	return event


func test_all_domain_events_are_observed_without_extra_dialogs_or_rng() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	Diagnostics.clear()
	var payload: Dictionary = {"id": 7, "kind": 2, "count": 2}
	for kind: StringName in SeaOverlay.IMAGE_EVENTS:
		var event: GameEvent = _event(kind, payload)
		overlay.on_event(event)
		assert_same(overlay.last_event, event)
		assert_false(overlay._panel.visible, "缺图不弹灰色占位")
		assert_null(overlay.picture.texture)
		assert_eq(event.data, payload)
	assert_eq(Diagnostics.history().size(), SeaOverlay.IMAGE_EVENTS.size())
	# 同类缺图只诊断一次。
	overlay.on_event(_event(&"world.sea_event", payload))
	assert_eq(Diagnostics.history().size(), SeaOverlay.IMAGE_EVENTS.size())
	for kind: StringName in SeaOverlay.NOTICE_EVENTS:
		var event: GameEvent = _event(kind)
		overlay.on_event(event)
		assert_same(overlay.last_event, event)
	overlay.on_event(_event(&"voyage.moved"))
	assert_false(overlay._panel.visible)


## 取过的插图（画框等界面切图 ui:* 不算）。
func _pictures(resolver: SyntheticArt) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: StringName in resolver.requested:
		if not String(id).begins_with("ui:"):
			result.append(id)
	return result


## 2026-11-02：奇异事件按稳定 picture_id 从 shared 集取图，不要色表绑定标记；没有 picture_id 不猜图。
func test_sea_event_picture_resolves_from_shared_set() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	var resolver: SyntheticArt = _art()
	overlay.resolver = resolver
	overlay.on_event(_event(&"world.sea_event", {"kind": 1}))
	assert_true(resolver.requested.is_empty(), "没有 picture_id 不按 kind 猜图")
	assert_false(overlay._panel.visible)
	overlay.on_event(_event(&"world.sea_event", {"kind": 1, "picture_id": "sea_event:kraken"}))
	assert_eq(_pictures(resolver), [&"sea_event:kraken"])
	assert_true(resolver.sets.all(func(art_set: StringName) -> bool: return art_set == &"shared"))
	assert_same(overlay.picture.texture, resolver.image)
	assert_true(overlay._panel.visible)
	overlay.clear_picture()
	assert_false(overlay._panel.visible)


## 发现物、宝箱由随后的发现物卡出图：覆盖层不再弹图片框（以前弹灰色占位），并收起之前的奇异事件图。
func test_discovery_events_do_not_pop_picture() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	var resolver: SyntheticArt = _art()
	overlay.resolver = resolver
	overlay.on_event(_event(&"world.sea_event", {"picture_id": "sea_event:kraken"}))
	assert_true(overlay._panel.visible)
	for kind: StringName in [
		&"world.discovered", &"world.discovery_chest", &"world.discovery_card"
	]:
		overlay.on_event(_event(kind, {"id": 5, "picture_id": "discovery:5"}))
		assert_false(overlay._panel.visible, String(kind))
	assert_eq(_pictures(resolver), [&"sea_event:kraken"])


func test_layout_protects_player_rect_and_text_still_finishes() -> void:
	var box: GameTextBox = GameTextBox.new()
	add_child_autofree(box)
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var player: Rect2 = Rect2(Vector2(viewport.x * 0.5, viewport.y * 0.7), Vector2(32, 32))
	box.set_avoid_rect(player)
	box.speed = 0
	box.set_process(false)
	var text: FormattedText = FormattedText.new()
	text.text = "合成海上提示"
	_present(box, text)
	await get_tree().process_frame
	box.tick(0)
	assert_eq(box.rendered, "合成海上提示")
	assert_false(
		Rect2(box._panel.position, box._panel.size).intersects(player),
		str([viewport, box._panel.position, box._panel.size, player])
	)
	box.advance()
	assert_false(box.active)
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	overlay.resolver = _art()
	overlay.on_event(_event(&"world.sea_event", {"picture_id": "sea_event:kraken"}))
	assert_true(overlay._panel.visible)


## A2 海上定稿帧 21：HD 皮肤边长 1920 档 600；用户 2026-11-20 改为放在画面中央——在对白框以上的区域里
## 水平、垂直居中，不压齿轮、不压对白框；1280 档按比例缩，同样居中、不出界。
func test_hd_picture_centered_above_dialog() -> void:
	var size: Vector2i = get_tree().root.size
	for view: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		get_tree().root.size = view
		UiScale.configure(1.0, 100, Vector2(view))
		await wait_process_frames(2)
		var k: float = UiScale.factor / 1.5
		var overlay: SeaOverlay = SeaOverlay.new()
		add_child_autofree(overlay)
		overlay.resolver = _art()
		var gear: Rect2 = Rect2(Vector2(view.x - 110 * k, 15 * k), Vector2(84, 80) * k)
		overlay.set_preferences_rect(gear)
		overlay.on_event(_event(&"world.sea_event", {"picture_id": "sea_event:kraken"}))
		var rect: Rect2 = Rect2(overlay._panel.position, overlay._panel.size)
		var safe: Rect2 = DisplayLayout.safe_rect(Vector2(view))
		var text_top: float = safe.position.y + safe.size.y * SeaOverlay.HD_TEXT_TOP
		assert_true(overlay._panel.visible, str(view))
		assert_almost_eq(rect.size, Vector2(600, 600) * k, Vector2.ONE, "%s：边长" % view)
		assert_almost_eq(rect.get_center().x, safe.get_center().x, 1.0, "%s：水平居中" % view)
		assert_almost_eq(
			rect.position.y - safe.position.y, text_top - rect.end.y, 1.0, "%s：上下留白相等" % view
		)
		assert_lt(rect.end.y, text_top, "%s：在对白框上方" % view)
		assert_true(safe.encloses(rect), "%s：不出界" % view)
		assert_false(rect.intersects(gear), str([rect, gear]))
		# 左上顶栏横过中线：画框不往右躲，只把上沿压到顶栏下面，仍水平居中。
		var bar: Rect2 = Rect2(Vector2(10, 10) * k, Vector2(1100, 60) * k)
		overlay.set_preferences_rect(bar)
		rect = Rect2(overlay._panel.position, overlay._panel.size)
		assert_almost_eq(rect.get_center().x, safe.get_center().x, 1.0, "%s：顶栏下仍居中" % view)
		assert_gt(rect.position.y, bar.end.y, "%s：让开顶栏" % view)
		assert_lt(rect.end.y, text_top, "%s：顶栏下仍在对白框上方" % view)
		overlay.free()
	get_tree().root.size = size
	UiScale.configure(1.0, 100)


func _present(box: GameTextBox, text: FormattedText) -> void:
	await box.present(text)


func test_world_messages_pass_through_and_only_unknown_confirms_are_blocked() -> void:
	# 世界消息全部按中文记录号绑定，表现层不再改写；只拦未登记的确认号。
	for message: int in [427, 476, 430, 999]:
		var original: TextRef = TextRef.ui("world.message", [message, 3])
		assert_same(SeaPresentationRefs.resolve(original), original)
	for confirm: int in [417, 440, 785]:
		var bound: TextRef = TextRef.ui("world.confirm", [confirm])
		assert_same(SeaPresentationRefs.resolve(bound), bound)
	var unknown: TextRef = TextRef.ui("world.confirm", [447])
	assert_eq(SeaPresentationRefs.resolve(unknown).id, &"ui:world.confirm_unbound_blocked")
	assert_eq(unknown.args, [447])


func test_confirm_panel_avoids_injected_player_rect() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	add_child_autofree(host)
	var player: Rect2 = Rect2(Vector2(400, 100), Vector2(32, 32))
	host.set_avoid_rect(player)
	_confirm(host)
	await get_tree().process_frame
	assert_false(Rect2(host._panel.position, host._panel.size).intersects(player))
	await RealInput.press(self, host._buttons[1])
	assert_false(host.active)


func _confirm(host: GameUi) -> void:
	await host.confirm(TextRef.ui("synthetic.confirm"))


func test_t6_real_ui_keys_format_in_both_locales_without_original_assets() -> void:
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	var refs: Array[TextRef] = [
		TextRef.ui("world.number", [999]),
		TextRef.ui("world.confirm", [999]),
		TextRef.ui("voyage.landing.point", [5, 7]),
		TextRef.ui("menu.voyage.landing"),
		TextRef.ui("menu.world.land"),
		TextRef.ui("menu.world.village"),
	]
	for command: String in ["search", "gift", "plunder", "sail", "wait", "repair"]:
		refs.append(TextRef.ui("world.landing.command", [command]))
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		Diagnostics.clear()
		for ref: TextRef in refs:
			var shown: TextRef = SeaPresentationRefs.resolve(ref)
			var text: String = service.plain(shown)
			assert_false(text.is_empty(), String(ref.id))
			assert_false(text.begins_with("ui:"), String(ref.id))
		for item: Dictionary in Diagnostics.history():
			var code: StringName = item["code"]
			assert_false(
				(
					code
					in [
						&"text.missing",
						&"text.variant_missing",
						&"text.argument_missing",
						&"text.argument_type"
					]
				)
			)
		# 原文别名仅断言版本绑定的稳定ID，不在仓库复制原版文字。
		var entries: Dictionary = service._packages[String(locale)]
		var message: Dictionary = entries["ui:world.message"]
		var confirms: Dictionary = entries["ui:world.confirm"]
		var casualty_id: String = message.variants["427"]
		var landing_id: String = confirms.variants["440"]
		assert_eq(casualty_id, "dos-zh:MESSAGE.DAT:byte:00002F11")
		assert_eq(landing_id, "dos-zh:MESSAGE.DAT:byte:00002FE6")
		for key: String in [
			"ui:world.weather_warning",
			"ui:world.weather_begin",
			"ui:world.weather_end",
			"ui:world.storm_lost",
			"ui:world.storm_rescued",
			"ui:world.ship_missing",
			"ui:world.sea_event",
			"ui:world.rats",
			"ui:world.scurvy",
			"ui:world.fragment"
		]:
			var family: Dictionary = entries[key]
			for selector: String in family.variants:
				var target: String = family.variants[selector]
				assert_true(target.begins_with("dos-zh:MESSAGE.DAT:byte:"), key + selector)


func test_world_confirmation_family_covers_every_literal_call() -> void:
	var declared: Array[int] = SeaPresentationRefs.CHINESE_CONFIRMS.duplicate()
	declared.sort()
	assert_eq(declared, [211, 219, 417, 424, 433, 436, 439, 440, 481, 497, 785])
	var first: RegEx = RegEx.new()
	first.compile("^([0-9a-fx]+)")
	var alternate: RegEx = RegEx.new()
	alternate.compile("else (0x[0-9a-f]+|[0-9]+)")
	var seen: Array[int] = []
	var folder: DirAccess = DirAccess.open("res://core/flows/world")
	for filename: String in folder.get_files():
		if not filename.ends_with(".gd"):
			continue
		var source: String = PackFiles.read_text("res://core/flows/world/" + filename)
		for line: String in source.split("\n"):
			# RC-280：confirm_text(原消息号, 改写问句) 同样登记原消息号（参谋、原文绑定照旧）。
			# A2 海上确认卡：dialog.ask(消息号) 是带纯问句卡的同一确认，一样登记。
			var call: String = "dialog.confirm("
			for other: String in ["dialog.confirm_text(", "dialog.ask("]:
				if line.contains(other):
					call = other
			if not line.contains(call):
				continue
			var expression: String = line.get_slice(call, 1)
			var match_first: RegExMatch = first.search(expression)
			assert_not_null(match_first, filename)
			if match_first != null:
				var code: String = match_first.get_string(1)
				var value: int = code.hex_to_int() if code.begins_with("0x") else code.to_int()
				assert_true(value in declared, filename)
				seen.append(value)
			var match_alternate: RegExMatch = alternate.search(expression)
			if match_alternate != null:
				var code: String = match_alternate.get_string(1)
				var value: int = code.hex_to_int() if code.begins_with("0x") else code.to_int()
				assert_true(value in declared, filename)
				seen.append(value)
	seen.sort()
	assert_eq(seen, declared)
	# 每个登记的确认号在两个语言包里都有原文绑定；439 是“从村落”+440 的接续模板。
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		var entries: Dictionary = service._packages[String(locale)]
		var confirms: Dictionary = entries["ui:world.confirm"]
		var selectors: Array[int] = []
		for selector: String in confirms.variants:
			selectors.append(selector.to_int())
			var target: String = confirms.variants[selector]
			if selector == "439":
				assert_eq(target, "ui:world.join2")
			else:
				assert_true(target.begins_with("dos-zh:MESSAGE.DAT:byte:"), selector)
		selectors.sort()
		assert_eq(selectors, declared)


func test_unknown_confirmation_disables_yes_and_keeps_return_available() -> void:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	host.text_service._load_directory("res://content/text/ui", true)
	host.reference_resolver = func(ref: TextRef) -> TextRef:
		return PresentationRefs.resolve(ref, null, null)
	add_child_autofree(host)
	_unknown_confirm(host)
	assert_true(host._buttons[0].disabled)
	assert_false(host._buttons[1].disabled)
	assert_true(host._title.text.contains("尚未"))
	await RealInput.press(self, host._buttons[1])
	assert_false(host.active)


func _unknown_confirm(host: GameUi) -> void:
	await host.confirm(TextRef.ui("world.confirm", [999]))


func test_sea_event_without_art_is_text_only_and_clears_previous_picture() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	var resolver: SyntheticArt = _art()
	overlay.resolver = resolver
	overlay.on_event(_event(&"world.sea_event", {"picture_id": "sea_event:kraken"}))
	assert_true(overlay._panel.visible)
	resolver.image = null
	Diagnostics.clear()
	overlay.on_event(_event(&"world.sea_event", {"kind": 2, "picture_id": "sea_event:missing"}))
	assert_false(overlay._panel.visible)
	assert_null(overlay.picture.texture)
	assert_eq(Diagnostics.history().size(), 1)
	var issue: Dictionary = Diagnostics.history()[0]
	var code: StringName = issue.code
	assert_eq(code, &"view.event_picture_unbound")
	overlay.on_event(_event(&"world.sea_event", {"kind": 2, "picture_id": "sea_event:missing"}))
	assert_eq(Diagnostics.history().size(), 1)


## #326：侧栏四个按钮自上而下为 MENU26..29，点击发 info_requested 或对应旅行动作；同宽成列且在安全区内。
func test_sidebar_column_emits_original_four_rows() -> void:
	var overlay: SeaOverlay = SeaOverlay.new()
	add_child_autofree(overlay)
	watch_signals(overlay)
	overlay.set_info_available(true)
	assert_eq(overlay.sidebar_buttons.size(), 4)
	for button: Button in overlay.sidebar_buttons:
		assert_true(button.visible)
		await RealInput.press(self, button)
	assert_signal_emit_count(overlay, "info_requested", 1)
	assert_signal_emit_count(overlay, "sidebar_requested", 3)
	assert_signal_emitted_with_parameters(overlay, "sidebar_requested", [&"menu"])
	var safe: Rect2 = DisplayLayout.safe_rect(overlay.get_viewport().get_visible_rect().size)
	for index: int in range(1, 4):
		var above: Rect2 = overlay.sidebar_buttons[index - 1].get_global_rect()
		var rect: Rect2 = overlay.sidebar_buttons[index].get_global_rect()
		assert_eq(rect.position.x, above.position.x)
		assert_eq(rect.size, above.size)
		assert_gt(rect.position.y, above.end.y - 0.5)
	assert_true(safe.encloses(overlay.sidebar_rect()))
