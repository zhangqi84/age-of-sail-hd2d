# 验收：无（#265 独立视觉夹具，不由GUT自动执行；实际画面仍需用户验收）。
# 生产UI与合成菜单状态夹具，不代表完整业务流程截图。
# 用法：godot --path <repo> --script res://tests/visual/capture_facilities.gd
# 后接用户参数：-- <output-dir> [data-dir] [long|rc360]（像素窗框底边的 border 模式随像素皮肤删除）
extends SceneTree

var output: String = ""
var results: Array[Dictionary] = []


class CaptureCase:
	extends RefCounted
	var name: String
	var facility: StringName
	var port_key: StringName
	var dimensions: Vector2i
	var density: float
	var normalized: Vector2i
	var strict_reference: bool
	var page: int = -1
	## 日历 tick；-1 用夹具缺省（71，夜里）。
	var tick: int = -1

	func _init(
		capture_name: String,
		kind: StringName,
		port: StringName,
		pixels: Vector2i,
		device_density: float = 1.0,
		output_pixels: Vector2i = Vector2i.ZERO,
		check_reference: bool = true
	) -> void:
		name = capture_name
		facility = kind
		port_key = port
		dimensions = pixels
		density = device_density
		normalized = pixels if output_pixels == Vector2i.ZERO else output_pixels
		strict_reference = check_reference


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("facility-shots")
	if DisplayServer.get_name() != "headless":
		# 实际GPU只渲染离屏画布；宿主最小化，六夹具共用一个进程，不反复弹窗口。
		root.mode = Window.MODE_MINIMIZED
	run.call_deferred()


func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1280, 720)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if args.size() > 1:
		directory = args[1]
	if directory.is_empty():
		directory = "res://data"
	var art: ArtResolver = ArtResolver.new(directory)
	var data: GameData = GameData.load_from(directory)
	if data == null:
		push_error("截图夹具未找到有效生成数据")
		quit(2)
		return
	var cases: Array[CaptureCase] = []
	for pixels: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2400, 1080)]:
		var suffix: String = "_%dx%d" % [pixels.x, pixels.y]
		cases.append(CaptureCase.new("market" + suffix, &"market", &"original:port:33", pixels))
		cases.append(
			CaptureCase.new("istanbul_palace" + suffix, &"palace", &"original:port:2", pixels)
		)
	# 与桌面截图区分：这些尺寸明确是窗口物理点×设备密度得到的物理像素。
	for kind: StringName in [&"market", &"palace"]:
		var prefix: String = "istanbul_palace" if kind == &"palace" else "market"
		var port: StringName = &"original:port:2" if kind == &"palace" else &"original:port:33"
		cases.append(
			CaptureCase.new(
				prefix + "_retina_1280x720pt_2x",
				kind,
				port,
				Vector2i(2560, 1440),
				2.0,
				Vector2i(1280, 720)
			)
		)
		cases.append(
			CaptureCase.new(
				prefix + "_phone_844x390pt_3x",
				kind,
				port,
				Vector2i(2532, 1170),
				3.0,
				Vector2i(844, 390),
				false
			)
		)
		cases.append(
			CaptureCase.new(
				prefix + "_small_retina_640x360pt_2x",
				kind,
				port,
				Vector2i(1280, 720),
				2.0,
				Vector2i(640, 360),
				false
			)
		)
	# 可单独补截机关的顶部/中间/末页，不重复十二个基准夹具。
	if args.size() > 2 and args[2] == "long":
		cases.clear()
		for page: int in [0, 1, 99]:
			var long_case: CaptureCase = CaptureCase.new(
				"market_long_page_%d" % page, &"market", &"original:port:33", Vector2i(1280, 720)
			)
			long_case.page = page
			cases.append(long_case)
	# RC-360：图块组 3 里文化区对不上的三座补给港（旅顺、北海道、贝尔格莱德），白天、黄昏码头 1920、1280 各一张。
	if args.size() > 2 and args[2] == "rc360":
		cases.clear()
		# 每 12 tick 一段（ScenePaletteRules.CLOCK_PERIODS）：24～47 白天，48～59 黄昏。夜景沿用缺省 71。
		var times: Dictionary = {"day": 30, "dusk": 54}
		for port: int in [106, 110, 103]:
			for time: String in times:
				for pixels: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
					var shot: CaptureCase = CaptureCase.new(
						"rc360_supply_port_%d_%s_%dx%d" % [port, time, pixels.x, pixels.y],
						&"supply_port",
						StringName("original:port:%d" % port),
						pixels,
						1.0,
						Vector2i.ZERO,
						false
					)
					shot.tick = times[time]
					cases.append(shot)
	for fixture: CaptureCase in cases:
		canvas.size = fixture.dimensions
		await process_frame
		var facility: StringName = fixture.facility
		var ui: GameUi = GameUi.new()
		var box: GameTextBox = GameTextBox.new()
		var coordinator: GameUiCoordinator = GameUiCoordinator.new()
		canvas.add_child(ui)
		canvas.add_child(box)
		canvas.add_child(coordinator)
		coordinator.set_process(false)
		var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
		# 与生产组合根同一路径装配TextService、字体、皮肤和状态投影。
		coordinator.configure(ui, box, store, store.load_settings(), directory, art)
		# 离屏画布不继承宿主窗口密度；每例显式配置，真实Retina使用双倍物理画布。
		UiScale.configure(fixture.density, 100, Vector2(fixture.dimensions))
		var session: GameSession = GameSession.new(
			data, GameInteraction.new(ui, box), EventBus.new()
		)
		if not session.reset_title():
			push_error("capture fixture cannot load initial state")
			quit(2)
			return
		coordinator.attach_session(session)
		# 同生产boot成功路径关闭载入提示；以下状态值仅是明确登记的合成UI夹具。
		coordinator.loading.hide()
		session.ctx.state.calendar.year_offset = 16
		session.ctx.state.calendar.month = 4
		session.ctx.state.calendar.day = 21
		session.ctx.state.calendar.tick = 71
		if fixture.tick >= 0:
			session.ctx.state.calendar.tick = fixture.tick
		session.ctx.state.player.money = 12345
		var port_id: int = data.id_of(fixture.port_key)
		session.ctx.services.economy.begin_facility(facility, port_id)
		coordinator.present_facility(session.ctx.services.economy.active_facility())
		var menu: MenuSpec = MenuSpec.make(StringName("facility." + String(facility)))
		# 合成命令表只用于显示，不执行业务命令或替代费用/禁用验收。
		var commands: Array = FacilityMenuFlow.COMMANDS[facility]
		for index: int in commands.size():
			menu.options.append(
				MenuOption.make(index, TextRef.ui("facility.%s.%s" % [facility, commands[index]]))
			)
		if fixture.page >= 0:
			menu.options.clear()
			for index: int in 12:
				menu.options.append(MenuOption.make(index, TextRef.ui("common.confirm")))
		ui.choose(menu)
		# 合成对白通过真实文字宿主显示，检验正文与对话框；不运行设施业务。
		var example: FormattedText = FormattedText.new()
		example.text = "欢迎来到王宫，请问有何贵干？" if facility == &"palace" else "欢迎光临，请问需要什么？"
		box._start(example)
		box.tick(10.0)
		coordinator.present_facility(session.ctx.services.economy.active_facility())
		for frame: int in 5:
			await process_frame
		if fixture.page >= 0:
			for page: int in fixture.page:
				ui._rivet_down.pressed.emit()
				await process_frame
			ui._buttons[mini(ui._buttons.size() - 1, ui._scroll.scroll_vertical / 68)].grab_focus()
			await process_frame
		RenderingServer.force_draw(false)
		var image: Image = canvas.get_texture().get_image()
		var row: Dictionary = {
			"fixture": fixture.name,
			"facility": facility,
			"port_key": fixture.port_key,
			"device_scale": fixture.density,
			"window_points":
			[fixture.dimensions.x / fixture.density, fixture.dimensions.y / fixture.density],
			"canvas_pixels": [fixture.dimensions.x, fixture.dimensions.y],
			"normalized_pixels": [fixture.normalized.x, fixture.normalized.y],
			"background_id": ui.facility_view.background_id,
			"clerk_id": ui.facility_view.clerk_id,
			"date_time": ui.facility_view.date_label.text,
			"dialogue_example": box.rendered,
			"money": ui.facility_view.money_label.text,
			"path": "",
			"sha256": "",
			"passed": false
		}
		var layout: Dictionary = layout_report(ui, coordinator, canvas)
		if fixture.page >= 0:
			var whole_rows: bool = true
			for button: Button in ui._buttons:
				if button.modulate.a > 0.0:
					whole_rows = (
						whole_rows
						and ui._scroll.get_global_rect().grow(0.05).encloses(
							button.get_global_rect()
						)
					)
			row["scroll_mechanism"] = {
				"page_clicks": fixture.page,
				"scroll_vertical": ui._scroll.scroll_vertical,
				"whole_rows": whole_rows,
				"up_dim": ui._rivet_up.disabled,
				"down_dim": ui._rivet_down.disabled,
				"back_pinned":
				ui._panel.get_global_rect().encloses(ui._facility_back.get_global_rect())
			}
			layout["valid"] = layout["valid"] and whole_rows
		if fixture.strict_reference:
			var reference: Dictionary = reference_report(ui, box, canvas)
			row["reference_overlay"] = reference
			layout["valid"] = layout["valid"] and reference["valid"]
		else:
			row["reference_overlay"] = {
				"applicable": false, "reason": "物理点下限退化档：以完整字形与热区/安全容纳核验，不强求桌面确认稿矩形"
			}
		var glyphs: Dictionary = glyph_report(ui, box)
		row["glyphs"] = glyphs
		layout["valid"] = layout["valid"] and glyphs["valid"]
		row["layout"] = layout
		if image == null or image.is_empty():
			row["reason"] = "empty_render_target"
		else:
			var pixels: Dictionary = pixel_report(image, fixture.dimensions)
			row.merge(pixels)
			if not pixels["valid"]:
				row["reason"] = "invalid_rendered_pixels"
				results.append(row)
				ui.release_for_quit()
				coordinator.queue_free()
				box.queue_free()
				ui.queue_free()
				await process_frame
				continue
			var raw_path: String = output.path_join(fixture.name + "_raw.png")
			if image.save_png(raw_path) != OK:
				row["reason"] = "raw_png_write_failed"
				results.append(row)
				ui.release_for_quit()
				coordinator.queue_free()
				box.queue_free()
				ui.queue_free()
				await process_frame
				continue
			row["raw_path"] = fixture.name + "_raw.png"
			row["raw_sha256"] = PackFiles.sha256(raw_path)
			row["raw_width"] = image.get_width()
			row["raw_height"] = image.get_height()
			if image.get_size() != fixture.normalized:
				image.resize(fixture.normalized.x, fixture.normalized.y, Image.INTERPOLATE_LANCZOS)
			var path: String = output.path_join(fixture.name + ".png")
			if image.save_png(path) == OK:
				row["path"] = fixture.name + ".png"
				row["sha256"] = PackFiles.sha256(path)
				row["width"] = image.get_width()
				row["height"] = image.get_height()
				row["passed"] = layout["valid"]
				if not row["passed"]:
					row["reason"] = "invalid_visible_layout"
		results.append(row)
		ui.release_for_quit()
		coordinator.queue_free()
		box.queue_free()
		ui.queue_free()
		await process_frame
	var report: Dictionary = {
		"display_driver": DisplayServer.get_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"canvas":
		"SubViewport.UPDATE_ALWAYS；三Windows档、1280x720pt@2x Retina、844x390pt@3x手机、640x360pt@2x小窗",
		"device_scale": UiScale.device_factor,
		"ui_scale": UiScale.factor,
		"images": results,
		"passed": true,
		"boundary": "生产UI夹具；不代表真实业务完整覆盖或视觉验收"
	}
	for row: Dictionary in results:
		if not row.passed:
			report["passed"] = false
	var file: FileAccess = FileAccess.open(
		output.path_join("capture-report.json"), FileAccess.WRITE
	)
	file.store_string(JSON.stringify(report, "  ") + "\n")
	print(JSON.stringify(report))
	quit(0 if report.passed else 2)


## 同时核验实际可视控件，不能把有像素但菜单/数字消失的画面算通过。
func layout_report(ui: GameUi, coordinator: GameUiCoordinator, canvas: SubViewport) -> Dictionary:
	var view: FacilityView = ui.facility_view
	var selected: Button = canvas.gui_get_focus_owner() as Button
	var selected_visible: bool = (
		selected != null
		and selected in ui._buttons
		and is_equal_approx(selected.modulate.a, 1.0)
		and ui._scroll.get_global_rect().grow(0.05).encloses(selected.get_global_rect())
	)
	var captions_fit: bool = true
	for caption: Label in [view.date_label, view.money_label]:
		var width: float = (
			caption
			. get_theme_font(&"font")
			. get_string_size(
				caption.text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				caption.get_theme_font_size(&"font_size")
			)
			. x
		)
		captions_fit = (
			captions_fit
			and not caption.text.is_empty()
			and caption.size.x >= width
			and view.status.get_global_rect().encloses(caption.get_global_rect())
		)
	var separated: bool = (
		not coordinator.preference_button.visible
		and view.settings_button.is_visible_in_tree()
		and view.settings_button.get_global_rect().size.x >= 44.0 * UiScale.device_factor
		and view.settings_button.get_global_rect().size.y >= 44.0 * UiScale.device_factor
		and not view.settings_button.get_global_rect().intersects(
			view.money_label.get_global_rect()
		)
	)
	var centered: bool = view.nameplate.vertical_alignment == VERTICAL_ALIGNMENT_CENTER
	return {
		"valid":
		(
			selected_visible
			and captions_fit
			and separated
			and centered
			and not coordinator.loading.visible
		),
		"command_count": ui._buttons.size(),
		"selected": selected.text if selected != null else "",
		"selected_visible": selected_visible,
		"date_money_fit": captions_fit,
		"preference_separate": separated,
		"nameplate_centered": centered,
		"loading_visible": coordinator.loading.visible,
		"status_rect":
		[view.status.position.x, view.status.position.y, view.status.size.x, view.status.size.y],
		"menu_rect":
		[ui._panel.position.x, ui._panel.position.y, ui._panel.size.x, ui._panel.size.y],
		"nameplate_rect":
		[
			view.nameplate.position.x,
			view.nameplate.position.y,
			view.nameplate.size.x,
			view.nameplate.size.y
		],
		"dialogue_rect":
		[
			view.dialogue.position.x,
			view.dialogue.position.y,
			view.dialogue.size.x,
			view.dialogue.size.y
		],
	}


## 网格抽样核验实际渲染内容；空图、尺寸错误、单色及近黑幕均不能标为截图通过。
func pixel_report(image: Image, expected_pixels: Vector2i) -> Dictionary:
	var colors: Dictionary = {}
	var low: float = 1.0
	var high: float = 0.0
	for y: int in 18:
		for x: int in 32:
			var color: Color = image.get_pixel(
				mini(image.get_width() - 1, floori(float(x * image.get_width()) / 32.0)),
				mini(image.get_height() - 1, floori(float(y * image.get_height()) / 18.0))
			)
			colors[color.to_html()] = true
			var light: float = color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
			low = minf(low, light)
			high = maxf(high, light)
	return {
		"valid": image.get_size() == expected_pixels and colors.size() >= 16 and high - low >= 0.05,
		"sample_colors": colors.size(),
		"luminance_range": high - low
	}


## 坐标来自6254244781更正后的确认稿×2；按控件实际矩形独立比较，不能只比较实现公式。
func reference_report(ui: GameUi, box: GameTextBox, canvas: SubViewport) -> Dictionary:
	var scale: float = minf(float(canvas.size.x) / 1280.0, float(canvas.size.y) / 720.0)
	var origin: Vector2 = (Vector2(canvas.size) - Vector2(1280, 720) * scale) * 0.5
	var rows: int = 0
	for child: Node in ui._list.get_children():
		if child is Button:
			rows += 1
	var total_rows: int = ui._buttons.size() + (1 if is_instance_valid(ui._facility_back) else 0)
	var menu_height: float = minf(62.0 + total_rows * 68.0, 402.0)
	var references: Dictionary = {
		"status": Rect2(24, 16, 1228, 48),
		"menu": Rect2(40, 88, 378, menu_height),
		"nameplate": Rect2(60, 504, 198, 32),
		"dialogue": Rect2(40, 520, 1198, 182)
	}
	var actual: Dictionary = {
		"status": ui.facility_view.status.get_global_rect(),
		"menu": ui._panel.get_global_rect(),
		"nameplate": ui.facility_view.nameplate.get_global_rect(),
		"dialogue": box._panel.get_global_rect()
	}
	var measurements: Array[Dictionary] = []
	var passed: bool = true
	for key: String in references:
		var design: Rect2 = references[key]
		var expected: Rect2 = Rect2(origin + design.position * scale, design.size * scale)
		var measured: Rect2 = actual[key]
		var delta: Vector4 = Vector4(
			measured.position.x - expected.position.x,
			measured.position.y - expected.position.y,
			measured.size.x - expected.size.x,
			measured.size.y - expected.size.y
		)
		var within: bool = (
			maxf(maxf(absf(delta.x), absf(delta.y)), maxf(absf(delta.z), absf(delta.w))) <= 4.0
		)
		passed = passed and within
		measurements.append(
			{
				"key": key,
				"actual":
				[measured.position.x, measured.position.y, measured.size.x, measured.size.y],
				"expected":
				[expected.position.x, expected.position.y, expected.size.x, expected.size.y],
				"delta": [delta.x, delta.y, delta.z, delta.w],
				"within_4px": within
			}
		)
	var body: Vector2 = box._body.get_global_position()
	var expected_body: Vector2 = origin + Vector2(100, 580) * scale
	var body_ok: bool = (
		absf(body.x - expected_body.x) <= 4.0
		and absf(body.y - expected_body.y) <= 4.0
		and not box.rendered.is_empty()
	)
	return {
		"valid": passed and body_ok,
		"tolerance_px": 4,
		"rectangles": measurements,
		"body_actual": [body.x, body.y],
		"body_expected": [expected_body.x, expected_body.y],
		"body_valid": body_ok,
		"row_count": rows,
		"reference": "6254244781确认稿格等比×2；黄线为参考线不绘入UI"
	}


## 读取真实字体与富文本行偏移，记录实际字形高度和可用内矩形。
func glyph_report(ui: GameUi, box: GameTextBox) -> Dictionary:
	var measures: Array[Dictionary] = []
	var valid: bool = true
	var name: Label = ui.facility_view.nameplate
	var name_font: Font = name.get_theme_font(&"font")
	var name_size: int = name.get_theme_font_size(&"font_size")
	var name_ink: Vector2 = name_font.get_string_size(
		name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size
	)
	name_ink.y = maxf(
		name_ink.y, name_font.get_ascent(name_size) + name_font.get_descent(name_size)
	)
	var name_inset: Vector2 = name.get_theme_stylebox(&"normal").get_minimum_size()
	var name_valid: bool = (
		name.size.x - name_inset.x >= name_ink.x and name.size.y - name_inset.y >= name_ink.y
	)
	valid = valid and name_valid
	measures.append(
		{
			"control": "nameplate",
			"valid": name_valid,
			"font_size": name_size,
			"ink": [name_ink.x, name_ink.y],
			"inner": [name.size.x - name_inset.x, name.size.y - name_inset.y]
		}
	)
	var body: RichTextLabel = box._body
	var body_font: Font = body.get_theme_font(&"normal_font")
	var body_size: int = body.get_theme_font_size(&"normal_font_size")
	var body_ink: Vector2 = body_font.get_string_size(
		box.rendered, HORIZONTAL_ALIGNMENT_LEFT, -1, body_size
	)
	var ascent: float = body_font.get_ascent(body_size)
	var descent: float = body_font.get_descent(body_size)
	var offset: float = body.get_line_offset(0) if body.get_line_count() > 0 else 0.0
	var body_inset: Vector2 = body.get_theme_stylebox(&"normal").get_minimum_size()
	var content_height: float = body.get_content_height()
	var body_valid: bool = (
		body.size.x - body_inset.x >= body_ink.x
		and body.size.y - body_inset.y >= maxf(content_height, offset + ascent + descent)
		and box._panel.get_global_rect().encloses(body.get_global_rect())
		and not box.rendered.is_empty()
	)
	valid = valid and body_valid
	measures.append(
		{
			"control": "dialogue_body",
			"valid": body_valid,
			"font_size": body_size,
			"ascent": ascent,
			"descent": descent,
			"line_offset": offset,
			"content_height": content_height,
			"inner": [body.size.x - body_inset.x, body.size.y - body_inset.y]
		}
	)
	for button: Button in ui._buttons:
		if not button.is_visible_in_tree() or button.modulate.a <= 0.0:
			continue
		var font: Font = button.get_theme_font(&"font")
		var points: int = button.get_theme_font_size(&"font_size")
		var ink: Vector2 = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
		ink.y = maxf(ink.y, font.get_ascent(points) + font.get_descent(points))
		var inset: Vector2 = button.get_theme_stylebox(&"normal").get_minimum_size()
		var button_valid: bool = (
			button.size.x - inset.x >= ink.x and button.size.y - inset.y >= ink.y
		)
		valid = valid and button_valid
		measures.append(
			{
				"control": "command",
				"caption": button.text,
				"valid": button_valid,
				"ink": [ink.x, ink.y],
				"inner": [button.size.x - inset.x, button.size.y - inset.y]
			}
		)
	return {"valid": valid, "measurements": measures}
