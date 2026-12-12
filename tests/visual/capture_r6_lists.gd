# 验收：无（R6八族GPU视觉夹具；非业务或人工视觉验收，不由GUT自动执行）。
# 合成24行/18项仅验证生产UI；-- --outpath <目录> --data <本次显式构建内容目录>。
extends SceneTree

const FAMILIES: Array[String] = [
	"menu",
	"table",
	"information",
	"saves",
	"preferences",
	"gallery",
	"combat",
	"host_saves",
	"host_table",
	"facility_table"
]
const FIVE_SIZE_FAMILIES: Array[String] = [
	"preferences", "saves", "gallery", "host_saves", "host_table", "facility_table"
]
var _output: String
var _directory: String
var _selected_family: String = ""
var _text: TextService
var _theme: Theme
var _canvas: SubViewport
var _results: Array[Dictionary] = []
var _composite_host: GameUi


class GalleryFixture:
	extends StoryGalleryCatalog

	func groups() -> Array[Dictionary]:
		var events: Array[Dictionary] = []
		for index: int in 24:
			events.append({"event": "fixture:%02d" % index, "title": "ui:gallery.title"})
		return [{"hero": "fixture", "name": "ui:gallery.title", "events": events}]


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("r6-list-shots")
	_directory = OS.get_environment("NEWKOUKAI2_DATA")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		if args[index] == "--outpath" and index + 1 < args.size():
			index += 1
			_output = args[index]
		elif args[index] == "--data" and index + 1 < args.size():
			index += 1
			_directory = args[index]
		elif args[index] == "--family" and index + 1 < args.size():
			index += 1
			_selected_family = args[index]
		elif index == 0:
			_output = args[index]
		elif index == 1:
			_directory = args[index]
		index += 1
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_MINIMIZED
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or _directory.is_empty():
		push_error("R6视觉夹具必须使用实际GPU及显式本次构建内容目录")
		quit(2)
		return
	var text_directory: String = _directory.path_join("text")
	if not DirAccess.dir_exists_absolute(text_directory.path_join("ui")):
		push_error("本次构建内容目录缺少text/ui；禁止回退旧data冒充本次构建")
		quit(2)
		return
	if not _selected_family.is_empty() and _selected_family not in FAMILIES:
		push_error("未知R6视觉诊断族：" + _selected_family)
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	_text = TextService.load_from(text_directory)
	_text.set_locale(&"zh_Hans")
	_canvas = SubViewport.new()
	_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_canvas)
	for family: String in FAMILIES:
		if not _selected_family.is_empty() and family != _selected_family:
			continue
		await _matrix(family, Vector2i(1280, 720), 1.0, Vector2i(1280, 720), "windows_1280")
		await _matrix(family, Vector2i(2532, 1170), 3.0, Vector2i(844, 390), "phone_844pt_3x")
	for family: String in FIVE_SIZE_FAMILIES:
		if not _selected_family.is_empty() and family != _selected_family:
			continue
		await _matrix(family, Vector2i(1920, 1080), 1.0, Vector2i(1920, 1080), "windows_1920")
		await _matrix(family, Vector2i(2400, 1080), 1.0, Vector2i(2400, 1080), "windows_2400")
		await _matrix(family, Vector2i(2560, 1440), 2.0, Vector2i(1280, 720), "retina_1280pt_2x")
	# 旧75例全部保留；画廊补9档位，真实宿主存档/交易/设施交易各15例。
	var expected_count: int = 129
	if not _selected_family.is_empty():
		expected_count = 15 if _selected_family in FIVE_SIZE_FAMILIES else 6
	var valid: bool = _results.size() == expected_count
	for item: Dictionary in _results:
		var passed: bool = item.passed
		valid = valid and passed
	var report: Dictionary = {
		"passed": valid,
		"capture_scope": "complete_matrix" if _selected_family.is_empty() else "family_diagnostic",
		"selected_family": _selected_family,
		"expected_case_count": expected_count,
		"cases": _results,
		"adapter": RenderingServer.get_video_adapter_name(),
		"display_driver": DisplayServer.get_name(),
		"godot": Engine.get_version_info(),
		"data": _directory,
		"ui_hans_sha256": PackFiles.sha256(_directory.path_join("text/ui/zh_hans.json")),
		"ui_hant_sha256": PackFiles.sha256(_directory.path_join("text/ui/zh_hant.json")),
		"font_config_sha256": PackFiles.sha256("res://content/fonts/font_config.json"),
		"fixture_sha256": PackFiles.sha256("res://tests/visual/capture_r6_lists.gd"),
		"boundary": "真实GPU离屏生产组件；24行、日期1550-12-24、金额12345等为合成夹具；无业务执行、非硬件/人工视觉验收"
	}
	var receipt: FileAccess = FileAccess.open(_output.path_join("report.json"), FileAccess.WRITE)
	if receipt == null:
		quit(2)
		return
	receipt.store_string(JSON.stringify(report, "  ") + "\n")
	receipt.close()
	print(
		(
			"R6_LIST_CAPTURE "
			+ JSON.stringify({"count": _results.size(), "passed": valid, "output": _output})
		)
	)
	quit(0 if valid else 1)


func _matrix(
	family: String, pixels: Vector2i, density: float, normalized: Vector2i, tag: String
) -> void:
	for position_name: String in ["top", "middle", "bottom"]:
		_canvas.size = pixels
		UiScale.configure(density, 100, Vector2(pixels))
		await process_frame
		_theme = Theme.new()
		_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
		_theme.default_font_size = UiScale.font_size(24)
		UiSkin.apply(_theme, ArtResolver.new(_directory))
		Diagnostics.clear()
		var controller: FrameScrollController = _build(family)
		controller.art = ArtResolver.new(_directory)
		await _settle()
		var owner: Control = _canvas.gui_get_focus_owner()
		if owner != null:
			owner.release_focus()
		var bar: VScrollBar = controller.scroll.get_v_scroll_bar()
		var limit: float = maxf(0.0, bar.max_value - bar.page)
		var target: float = 0.0 if position_name == "top" else limit
		if position_name == "middle":
			target = limit / 2.0
		controller.scroll.scroll_vertical = (
			roundi(limit) if position_name == "bottom" else controller._snap(target)
		)
		controller.refresh()
		await _settle()
		var first: Button = _first_whole_button(controller)
		var focus_scope: String = "list_row"
		if first == null and is_instance_valid(_composite_host):
			# 单行末页可只有禁用项；保留真实末端，焦点落在真实可用返回行。
			for candidate: Button in _host_buttons(_composite_host):
				if _host_button_visible(_composite_host, candidate):
					first = candidate
					focus_scope = "host_auxiliary"
					break
		if first != null:
			first.grab_focus()
		await _settle()
		RenderingServer.force_draw(false)
		var name: String = "%s_%s_%s" % [family, tag, position_name]
		var item: Dictionary = _geometry(controller)
		var host_rows: Dictionary = _host_presentation()
		item["host_auxiliary_rows"] = host_rows
		item["valid"] = item.valid and host_rows.valid
		item.merge(
			{
				"family": family,
				"name": name,
				"position": position_name,
				"pixels": [pixels.x, pixels.y],
				"normalized_pixels": [normalized.x, normalized.y],
				"density": density,
				"ui_scale": UiScale.factor,
				"row_count": controller.rows().size(),
				"focused": String(first.get_path()) if first != null else "",
				"focus_scope": focus_scope,
				"data": _directory
			}
		)
		var image: Image = _canvas.get_texture().get_image()
		var gpu_image: bool = image != null and not image.is_empty() and image.get_size() == pixels
		var probe: Dictionary = {"valid": false, "reason": "missing_or_wrong_size_gpu_image"}
		var saved: bool = false
		if gpu_image:
			# 门失败也保留原始GPU证据；不能先拒绝再丢掉最需要核验的图。
			var raw_path: String = _output.path_join(name + "_raw.png")
			var raw_saved: bool = image.save_png(raw_path) == OK
			item["raw_path"] = raw_path
			item["raw_sha256"] = PackFiles.sha256(raw_path) if raw_saved else ""
			probe = _pixel_probe(image, controller.frame.get_global_rect())
			var normalized_image: Image = image.duplicate() as Image
			normalized_image.resize(normalized.x, normalized.y, Image.INTERPOLATE_LANCZOS)
			var normalized_path: String = _output.path_join(name + ".png")
			var normalized_saved: bool = normalized_image.save_png(normalized_path) == OK
			item["path"] = normalized_path
			item["sha256"] = PackFiles.sha256(normalized_path) if normalized_saved else ""
			saved = raw_saved and normalized_saved
		var rendered: bool = gpu_image and probe.valid and saved
		item["gpu_image_valid"] = gpu_image
		item["pixel_probe"] = probe
		item["rendered_pixels_valid"] = probe.valid
		item["images_saved"] = saved
		item["diagnostics"] = Diagnostics.history()
		var geometry_valid: bool = item.valid
		var position_valid: bool = true
		if position_name == "bottom":
			var final_limit: float = maxf(0.0, bar.max_value - bar.page)
			var last: Control = controller.rows().back()
			position_valid = (
				absf(controller.scroll.scroll_vertical - final_limit) <= 1.0
				and controller.down.disabled
				and last.modulate.a > 0.0
				and controller.scroll.get_global_rect().grow(0.05).encloses(last.get_global_rect())
			)
		item["position_valid"] = position_valid
		item["passed"] = rendered and geometry_valid and position_valid and first != null
		_results.append(item)
		for child: Node in _canvas.get_children():
			if child is GameUi:
				(child as GameUi).release_for_quit()
			_canvas.remove_child(child)
			child.queue_free()
		await _settle()


func _settle() -> void:
	for frame: int in 6:
		await process_frame


func _label(ref: TextRef) -> String:
	return _text.plain(ref)


func _shell() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme = _theme
	_canvas.add_child(panel)
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(_canvas.size))
	panel.position = safe.position + UiScale.size(24, 32)
	panel.size = Vector2(
		minf(UiScale.px(640), safe.size.x - UiScale.px(48)), safe.size.y - UiScale.px(64)
	)
	panel.position.x = safe.position.x + (safe.size.x - panel.size.x) / 2.0
	return panel


func _build(family: String) -> FrameScrollController:
	_composite_host = null
	if family == "menu":
		var host: GameUi = GameUi.new()
		host.text_service = _text
		_canvas.add_child(host)
		host._root.theme = _theme
		var spec: MenuSpec = MenuSpec.make(&"fixture.r6")
		spec.title = TextRef.ui("gallery.title")
		for index: int in 18:
			spec.options.append(
				MenuOption.make(500 + index, TextRef.ui("save.slot", [index + 1]), index % 7 != 2)
			)
		host.choose(spec)
		return host._frame_scroll
	if family == "combat":
		var combat: CombatOverlay = CombatOverlay.new()
		_canvas.add_child(combat)
		combat.root.theme = _theme
		combat.begin()
		for index: int in 24:
			combat.add_button(
				_label(TextRef.ui("save.slot", [index + 1])),
				&"fixture",
				700 + index,
				index % 7 != 2
			)
		return combat.frame_scroll
	if family == "preferences":
		var preferences: PreferencesPanel = PreferencesPanel.new()
		preferences.theme = _theme
		preferences.platform = DesktopPlatformServices.new()
		_canvas.add_child(preferences)
		preferences.open(AppSettings.defaults(), _text)
		var safe: Rect2 = DisplayLayout.safe_rect(Vector2(_canvas.size))
		preferences.position = safe.position + UiScale.size(24, 32)
		preferences.fit_area(Rect2(Vector2.ZERO, safe.size - UiScale.size(48, 64)))
		return preferences._frame_scroll
	if family == "gallery":
		var gallery: StoryGallery = StoryGallery.new()
		gallery.theme = _theme
		gallery.catalog = GalleryFixture.new()
		gallery.store = StoryGalleryStore.new(MemorySaveBackend.new())
		for index: int in 24:
			if index % 7 != 2:
				gallery.store.unlock("fixture:%02d" % index)
		_canvas.add_child(gallery)
		gallery.fit_area(DisplayLayout.safe_rect(Vector2(_canvas.size)))
		gallery.open(_text)
		return gallery._frame_scroll
	return (
		_build_host_list(family == "host_saves", family == "facility_table")
		if family in ["host_saves", "host_table", "facility_table"]
		else _build_list(family)
	)


## 同一真实GameUi.choose驱动普通复合菜单及设施内子表，不手工修几何。
func _build_host_list(saving: bool, facility: bool) -> FrameScrollController:
	var host: GameUi = GameUi.new()
	host.text_service = _text
	_canvas.add_child(host)
	host._root.theme = _theme
	_composite_host = host
	if facility:
		host.facility_view.open_facility(
			ArtResolver.new(_directory), &"market", 0, "阿姆斯特丹", "交易所", "1550年12月24日", 12345
		)
	if saving:
		var saves: SaveMenuSpec = _save_spec()
		saves.id = &"fixture.host.saves"
		saves.title = TextRef.ui("menu.app.load")
		saves.cancellable = true
		host.choose(saves)
		return host._slot_list._frame_scroll
	var table: TableMenuSpec = _table_spec()
	table.id = &"facility.market.fixture" if facility else &"fixture.host.table"
	table.title = TextRef.ui("common.confirm")
	table.cancellable = true
	host.choose(table)
	return host._table_panel._frame_scroll


## 附属行由真实外层宿主管理；嵌套列表继续使用其自身裁切与整行门。
func _host_presentation() -> Dictionary:
	if not is_instance_valid(_composite_host):
		return {"valid": true, "applicable": false}
	var host: GameUi = _composite_host
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(_canvas.size)).grow(0.05)
	var border: Rect2 = host._panel.get_global_rect().grow(0.05)
	var presentation: Dictionary = _row_presentation(host._frame_scroll)
	var valid: bool = presentation.valid and safe.encloses(host._panel.get_global_rect())
	var auxiliary: Array[Dictionary] = []
	var buttons: Array[Button] = _host_buttons(host)
	for button: Button in buttons:
		var enclosed: bool = border.encloses(button.get_global_rect())
		valid = valid and enclosed
		auxiliary.append(
			{
				"text": button.text,
				"rect": _rect(button.get_global_rect()),
				"enclosed_by_host_panel": enclosed
			}
		)
	valid = valid and not auxiliary.is_empty()
	return {
		"valid": valid,
		"applicable": true,
		"real_choose_host": String(host.get_path()),
		"outer_scroll_allowed": host._scroll_allowed(),
		"panel_rect": _rect(host._panel.get_global_rect()),
		"panel_in_safe_viewport": safe.encloses(host._panel.get_global_rect()),
		"all_host_rows": presentation,
		"auxiliary_buttons": auxiliary
	}


func _host_buttons(host: GameUi) -> Array[Button]:
	var result: Array[Button] = []
	for child: Node in host._list.get_children():
		if child is Button:
			result.append(child as Button)
	if is_instance_valid(host._facility_back) and host._facility_back not in result:
		result.append(host._facility_back)
	return result


func _host_button_visible(host: GameUi, button: Button) -> bool:
	var valid: bool = (
		button.is_visible_in_tree()
		and not button.disabled
		and button.modulate.a > 0
		and host._panel.get_global_rect().grow(0.05).encloses(button.get_global_rect())
	)
	var ancestor: Node = button.get_parent()
	while ancestor is Control:
		var control: Control = ancestor as Control
		valid = valid and control.modulate.a > 0
		if control.clip_contents:
			valid = (
				valid and control.get_global_rect().grow(0.05).encloses(button.get_global_rect())
			)
		ancestor = ancestor.get_parent()
	return valid


func _build_list(family: String) -> FrameScrollController:
	var shell: PanelContainer = _shell()
	if family == "saves":
		var saves: SaveSlotList = SaveSlotList.new()
		shell.add_child(saves)
		saves.build(_save_spec(), _label)
		return saves._frame_scroll
	if family == "information":
		var info: InfoWindow = InfoWindow.new()
		shell.add_child(info)
		var info_spec: InfoPanelSpec = InfoPanelSpec.new()
		for index: int in 24:
			info_spec.fields.append(
				{
					"label": TextRef.ui("ship.name", ["人物 / 船队 %02d" % (index + 1)]),
					"value": TextRef.ui("market.offer", ["航海能力", 50 + index]),
					"active": index % 5 != 0
				}
			)
		info.build_info(info_spec, _label)
		info.fit_area(shell.size - UiScale.size(32, 32))
		return info._frame_scroll
	var table: ListPanel = ListPanel.new()
	shell.add_child(table)
	var spec: TableMenuSpec = _table_spec()
	table.build(spec, _label)
	table.fit_area(shell.size - UiScale.size(32, 32))
	return table._frame_scroll


func _table_spec() -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.columns = [TextRef.ui("gallery.title"), TextRef.ui("sea.information")]
	for index: int in 24:
		spec.options.append(
			MenuOption.make(900 + index, TextRef.ui("save.slot", [index + 1]), index % 7 != 2)
		)
		spec.cells.append(
			[TextRef.ui("save.slot", [index + 1]), TextRef.ui("save.port_id", [index + 1])]
		)
	return spec


func _save_spec() -> SaveMenuSpec:
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	for index: int in 24:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.slot = "fixture_%02d" % index
		status.exists = true
		status.valid = true
		status.info = SaveSlotInfo.new()
		status.info.hero_name = "若昂·莱昂·费雷罗"
		status.info.rank_label = InformationText.rank_name(null, 0, 9)
		status.info.slot = status.slot
		status.info.hero_id = 0
		status.info.port_id = 33
		status.info.port_name = "阿姆斯特丹"
		status.info.kind = &"manual"
		status.info.date = GameDate.new()
		status.info.date.year = 1550
		status.info.date.month = 12
		status.info.date.day = 24
		status.info.game_time_seconds = 360000 + index * 600
		status.info.saved_at_unix = 1700000000 + index * 86400
		spec.slots.append(status)
		spec.options.append(
			MenuOption.make(
				1000 + index,
				TextRef.ui(
					"save.summary",
					[
						TextRef.ui("save.slot", [index + 1]),
						status.info.hero_name,
						1550,
						12,
						24,
						status.info.port_name
					]
				),
				index % 7 != 2
			)
		)
	return spec


func _row_buttons(row: Control) -> Array[Button]:
	var result: Array[Button] = []
	if row is Button:
		result.append(row as Button)
	else:
		for child: Node in row.find_children("*", "Button", true, false):
			result.append(child as Button)
	return result


func _first_whole_button(controller: FrameScrollController) -> Button:
	var clip: Rect2 = controller.scroll.get_global_rect().grow(0.05)
	for row: Control in controller.rows():
		if not clip.encloses(row.get_global_rect()) or row.modulate.a == 0.0:
			continue
		for button: Button in _row_buttons(row):
			if not button.disabled and button.is_visible_in_tree():
				return button
	return null


func _geometry(controller: FrameScrollController) -> Dictionary:
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(_canvas.size)).grow(0.05)
	var clip: Rect2 = controller.scroll.get_global_rect().grow(0.05)
	var frame_safe: bool = safe.encloses(controller.frame.get_global_rect())
	var rows: Array[Dictionary] = []
	var text: Array[Dictionary] = []
	var mechanism_safe: bool = true
	var mechanism_images_safe: bool = true
	var mechanism_images: Array[Dictionary] = []
	var adjacent_safe: bool = true
	var list: ListPanel = controller.frame.get_parent() as ListPanel
	for hint: FacilityScrollHint in [controller.up, controller.down]:
		if hint.visible:
			mechanism_safe = mechanism_safe and safe.encloses(hint.get_global_rect())
			for picture: TextureRect in [hint._slot, hint._clasp]:
				var image_safe: bool = safe.encloses(picture.get_global_rect())
				mechanism_images_safe = mechanism_images_safe and image_safe
				mechanism_images.append(
					{"rect": _rect(picture.get_global_rect()), "safe": image_safe}
				)
			if list != null:
				var header: Control = list.get_child(0) as Control
				var detail: Control = list.selected_text.get_parent() as Control
				adjacent_safe = (
					adjacent_safe
					and not hint.get_global_rect().intersects(header.get_global_rect())
					and not hint.get_global_rect().intersects(detail.get_global_rect())
				)
	var presentation: Dictionary = _row_presentation(controller)
	var save_lines: Array[Dictionary] = []
	var semantics_valid: bool = true
	var valid: bool = (
		frame_safe
		and mechanism_safe
		and mechanism_images_safe
		and adjacent_safe
		and presentation.valid
	)
	for row: Control in controller.rows():
		var enclosed: bool = clip.encloses(row.get_global_rect())
		var shown: bool = row.modulate.a > 0.0
		valid = valid and enclosed == shown
		rows.append(
			{
				"path": String(row.get_path()),
				"rect": _rect(row.get_global_rect()),
				"enclosed": enclosed,
				"alpha": row.modulate.a
			}
		)
		if not shown:
			continue
		var saves: SaveSlotList = controller.frame.get_parent() as SaveSlotList
		if saves != null and row is Button:
			var semantic: Dictionary = _save_semantics(row as Button, saves)
			save_lines.append(semantic)
			semantics_valid = semantics_valid and semantic.valid
		var controls: Array[Control] = []
		for button: Button in _row_buttons(row):
			controls.append(button)
		for child: Node in row.find_children("*", "Label", true, false):
			controls.append(child as Label)
		if row is Label:
			controls.append(row)
		for control: Control in controls:
			var measure: Dictionary = _measure(control)
			text.append(measure)
			var complete: bool = measure.valid
			valid = valid and complete
	return {
		"valid": valid and semantics_valid,
		"plain_rows": presentation,
		"save_semantics": save_lines,
		"save_semantics_valid": semantics_valid,
		"frame_safe": frame_safe,
		"mechanism_safe": mechanism_safe,
		"mechanism_images_safe": mechanism_images_safe,
		"mechanism_images": mechanism_images,
		"adjacent_safe": adjacent_safe,
		"frame": _rect(controller.frame.get_global_rect()),
		"safe": _rect(safe),
		"scroll": _rect(clip),
		"scroll_vertical": controller.scroll.scroll_vertical,
		"frame_ancestors": _frame_ancestors(controller.frame),
		"rows": rows,
		"text": text,
		"mechanism":
		{
			"up_visible": controller.up.visible,
			"up_disabled": controller.up.disabled,
			"down_visible": controller.down.visible,
			"down_disabled": controller.down.disabled,
			"up_rect": _rect(controller.up.get_global_rect()),
			"down_rect": _rect(controller.down.get_global_rect())
		}
	}


## 保留真实空白失败的祖先裁切/透明度证据，不用局部modulate冒称屏幕可见。
func _frame_ancestors(frame: Control) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var node: Node = frame
	while node != null:
		if node is Control:
			var control: Control = node as Control
			result.append(
				{
					"path": String(control.get_path()),
					"rect": _rect(control.get_global_rect()),
					"clip_contents": control.clip_contents,
					"modulate_alpha": control.modulate.a,
					"self_modulate_alpha": control.self_modulate.a,
					"visible": control.is_visible_in_tree()
				}
			)
		node = node.get_parent()
	return result


## 只检整行按钮，铆扣是单独的框体机关，不能套用纯文字行规则。
func _row_presentation(controller: FrameScrollController) -> Dictionary:
	var buttons: Array[Button] = []
	for row: Control in controller.rows():
		for button: Button in _row_buttons(row):
			if button is not FacilityScrollHint and button not in buttons:
				buttons.append(button)
	if is_instance_valid(controller.footer):
		buttons.append(controller.footer)
	for button: Button in controller.extra_buttons:
		if is_instance_valid(button) and button not in buttons:
			buttons.append(button)
	var valid: bool = true
	var focused: int = 0
	var entries: Array[Dictionary] = []
	for button: Button in buttons:
		var empty_states: bool = true
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			empty_states = empty_states and button.get_theme_stylebox(state) is StyleBoxEmpty
		var selected: MenuSelectionStyle = button.get_theme_stylebox(&"focus") as MenuSelectionStyle
		var selected_valid: bool = (
			selected != null
			and selected.frame != null
			and selected.frame.texture != null
			and selected.arrow != null
			and not selected.suppress_when_focused
		)
		var managed_hit: bool = button.has_meta(&"facility_hit_rect")
		var hit: Rect2 = button.get_meta(&"facility_hit_rect", button.get_global_rect())
		var touch_valid: bool = (
			hit.size.x + 0.05 >= 44 * UiScale.device_factor
			and hit.size.y + 0.05 >= 44 * UiScale.device_factor
		)
		var disabled_gray: bool = true
		var info: InfoWindow = controller.frame.get_parent() as InfoWindow
		var inactive: bool = false
		if info != null and button in info._all_buttons:
			inactive = not info._active_rows[info._all_buttons.find(button)]
		if button.disabled:
			disabled_gray = button.get_theme_color(&"font_disabled_color") == Color("9a8a6a")
		if button.disabled or inactive:
			for node: Node in button.find_children("*", "Label", true, false):
				disabled_gray = (
					disabled_gray
					and (node as Label).get_theme_color(&"font_color") == Color("9a8a6a")
				)
		var visible: bool = button.is_visible_in_tree() and button.modulate.a > 0.0
		var focus_valid: bool = not button.has_focus() or (visible and not button.disabled)
		if button.has_focus():
			focused += 1
		var extra_valid: bool = true
		var extra_owned: bool = true
		if button in controller.extra_buttons and visible:
			var border: Control = controller.extra_buttons_frame
			if not is_instance_valid(border):
				border = controller.frame
			extra_owned = border.is_ancestor_of(button)
			extra_valid = (
				extra_owned
				and border.get_global_rect().grow(0.05).encloses(button.get_global_rect())
			)
		var complete: bool = (
			empty_states
			and selected_valid
			and touch_valid
			and disabled_gray
			and focus_valid
			and extra_valid
			and button.alignment == HORIZONTAL_ALIGNMENT_LEFT
		)
		valid = valid and complete
		entries.append(
			{
				"path": String(button.get_path()),
				"empty_states": empty_states,
				"focus_style": selected_valid,
				"touch_44pt": touch_valid,
				"hit_rect": _rect(hit),
				"hit_method": "self-managed" if managed_hit else "native",
				"disabled": button.disabled,
				"disabled_gray": disabled_gray,
				"focused": button.has_focus(),
				"visible": visible,
				"extra_frame": extra_valid,
				"extra_owned_by_frame": extra_owned,
				"left_aligned": button.alignment == HORIZONTAL_ALIGNMENT_LEFT,
				"valid": complete
			}
		)
	var external_focus: bool = false
	if (
		focused == 0
		and is_instance_valid(_composite_host)
		and controller != _composite_host._frame_scroll
	):
		for button: Button in _host_buttons(_composite_host):
			external_focus = (
				external_focus
				or (button.has_focus() and _host_button_visible(_composite_host, button))
			)
	return {
		"valid": valid and (focused == 1 or external_focus),
		"focused_count": focused,
		"external_host_focus": external_focus,
		"buttons": entries
	}


func _save_semantics(button: Button, saves: SaveSlotList) -> Dictionary:
	var index: int = saves._all_buttons.find(button)
	var status: SaveSlotStatus = saves._spec.slots[index]
	var info: SaveSlotInfo = status.info
	var lines: PackedStringArray = button.text.split("\n")
	var line_count: bool = lines.size() == 3
	var semantic: bool = false
	if line_count:
		var rank: String = _label(info.rank_label)
		var time: RegEx = RegEx.create_from_string("[0-9]{4}/[0-9]{2}/[0-9]{2} [0-9]{2}:[0-9]{2}")
		var hours: int = floori(float(info.game_time_seconds) / 3600.0)
		var minutes: int = floori(float(info.game_time_seconds) / 60.0) % 60
		semantic = (
			lines[0].contains(info.hero_name)
			and not rank.is_empty()
			and lines[0].contains(rank)
			and lines[1].contains("1550/12/24")
			and lines[1].contains(str(info.port_name))
			and lines[2].contains("%d:%02d" % [hours, minutes])
			and time.search(lines[2]) != null
		)
	var dangling: bool = false
	for line: String in lines:
		dangling = (
			dangling or line.strip_edges().ends_with("·") or line.strip_edges().ends_with("•")
		)
	var measure: Dictionary = _measure(button)
	var valid: bool = (
		semantic
		and not dangling
		and button.autowrap_mode == TextServer.AUTOWRAP_OFF
		and measure.valid
	)
	return {
		"path": String(button.get_path()),
		"valid": valid,
		"line_count": lines.size(),
		"semantic_lines": semantic,
		"dangling_separator": dangling,
		"wrap_off": button.autowrap_mode == TextServer.AUTOWRAP_OFF,
		"measured": measure.valid
	}


func _measure(control: Control) -> Dictionary:
	var value: String = (control as Button).text if control is Button else (control as Label).text
	var font: Font = control.get_theme_font(&"font")
	var points: int = control.get_theme_font_size(&"font_size")
	if font == null:
		return {
			"path": String(control.get_path()),
			"text": value,
			"valid": false,
			"reason": "missing_font"
		}
	var inset: Vector2 = Vector2.ZERO
	if control is Button:
		inset = control.get_theme_stylebox(&"normal").get_minimum_size()
	var inner: Vector2 = control.size - inset
	var width: float = 0.0
	for line: String in value.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x)
	var height: float = font.get_height(points) * value.split("\n").size()
	var natural_width: float = width
	var wrap: TextServer.AutowrapMode = (
		(control as Button).autowrap_mode if control is Button else (control as Label).autowrap_mode
	)
	if wrap != TextServer.AUTOWRAP_OFF and inner.x > 0:
		var wrapped: Vector2 = font.get_multiline_string_size(
			value,
			HORIZONTAL_ALIGNMENT_LEFT,
			inner.x,
			points,
			-1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		)
		width = wrapped.x
		height = wrapped.y
	var missing: Array[int] = []
	for index: int in value.length():
		var code: int = value.unicode_at(index)
		if code > 32 and not font.has_char(code) and code not in missing:
			missing.append(code)
	var placeholder: bool = value.contains("dos-zh:") or value.begins_with("ui:")
	var complete: bool = (
		missing.is_empty()
		and not placeholder
		and inner.y + 0.5 >= height
		and inner.x + 0.5 >= width
	)
	return {
		"path": String(control.get_path()),
		"text": value,
		"font_size": points,
		"font_height": font.get_height(points),
		"text_width": width,
		"natural_width": natural_width,
		"autowrap_mode": wrap,
		"placeholder": placeholder,
		"text_height": height,
		"inner": [inner.x, inner.y],
		"missing_glyphs": missing,
		"valid": complete
	}


func _rect(value: Rect2) -> Array[float]:
	return [value.position.x, value.position.y, value.size.x, value.size.y]


## 保留“超过两色才算实际渲染”的阈值；逐像素查真实frame区域，避免全屏稀疏网格漏字。
## 达到第三种颜色立即返回；单色/双色区域必须完整扫描且仍拒绝。
func _pixel_probe(image: Image, area: Rect2) -> Dictionary:
	var bounds: Rect2i = Rect2i(Vector2i.ZERO, image.get_size())
	var start: Vector2i = Vector2i(floori(area.position.x), floori(area.position.y))
	var finish: Vector2i = Vector2i(ceili(area.end.x), ceili(area.end.y))
	var region: Rect2i = Rect2i(start, finish - start).intersection(bounds)
	var colors: Dictionary[Color, bool] = {}
	var scanned: int = 0
	for y: int in range(region.position.y, region.end.y):
		for x: int in range(region.position.x, region.end.x):
			colors[image.get_pixel(x, y)] = true
			scanned += 1
			if colors.size() > 2:
				return {
					"valid": true,
					"region": _rect(Rect2(region)),
					"distinct_colors": colors.size(),
					"scanned_pixels": scanned,
					"threshold": 2,
					"method": "frame_exhaustive_until_third_color"
				}
	return {
		"valid": false,
		"region": _rect(Rect2(region)),
		"distinct_colors": colors.size(),
		"scanned_pixels": scanned,
		"threshold": 2,
		"method": "frame_exhaustive_until_third_color"
	}
