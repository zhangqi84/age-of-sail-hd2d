# 验收：无（#313 手机设施表格方案夹具；非生产布局、业务测试或用户视觉验收）。
# 复用R6的生产组件、整行/文字/像素检查；仅本文件的子类改变设施占位。
# 用法：godot --path <repo> --rendering-method gl_compatibility
# --script res://tests/visual/capture_r7_facility_table_options.gd --
# --data <本次显式构建内容目录> --outpath <目录>
# 可选 --variant shared|portrait_side|portrait_overlay；--position top|middle|bottom；--size。
# 默认两案×五档；Windows显式密度画布，非Mac或手机硬件。
extends "res://tests/visual/capture_r6_lists.gd"

const OPTIONS: Array[String] = ["shared", "portrait_overlay"]
const SIZES: Array[Dictionary] = [
	{
		"name": "windows_1280",
		"pixels": Vector2i(1280, 720),
		"points": Vector2i(1280, 720),
		"density": 1.0
	},
	{
		"name": "windows_2400",
		"pixels": Vector2i(2400, 1080),
		"points": Vector2i(2400, 1080),
		"density": 1.0
	},
	{
		"name": "windows_1920",
		"pixels": Vector2i(1920, 1080),
		"points": Vector2i(1920, 1080),
		"density": 1.0
	},
	{
		"name": "retina_1280pt_2x",
		"pixels": Vector2i(2560, 1440),
		"points": Vector2i(1280, 720),
		"density": 2.0
	},
	{
		"name": "phone_844pt_3x",
		"pixels": Vector2i(2532, 1170),
		"points": Vector2i(844, 390),
		"density": 3.0
	},
]
const ROW_COUNT: int = 24
var pixels: Vector2i
var points: Vector2i
var density: float
var size_name: String
var _only_size: String = ""
var _only_option: String = ""
var _position_name: String = "top"
var _data: GameData


# 只影响夹具里的设施实例；生产GameUi仍调用原有menu_area及fit_area接口。
class StudyFacility:
	extends FacilityView
	var option: String = "shared"

	func fit_area() -> void:
		super.fit_area()
		if not visible or background.texture == null:
			return
		var d: float = UiScale.device_factor
		var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
		var right: float = safe.end.x - 12 * d
		# 两案均保留原店员纹理；只在此夹具调整其位置与尺寸。
		clerk.size = Vector2(180, 230) * d
		clerk.position = Vector2(right - clerk.size.x, safe.position.y + 55 * d)
		clerk.modulate.a = 0.55 if option == "portrait_overlay" else 1.0
		clerk.show()
		nameplate.position = Vector2(right - 180 * d, safe.position.y + 285 * d)
		nameplate.size = Vector2(180, 28) * d
		dialogue.hide()

	func menu_area(_sub: bool) -> Rect2:
		var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
		var d: float = UiScale.device_factor
		var top: float = maxf(safe.position.y + 52 * d, status.position.y + status.size.y + 8 * d)
		var width: float = safe.size.x - 220 * d
		if option == "portrait_overlay":
			width = safe.size.x - 24 * d
		var bottom: float = safe.end.y - 12 * d
		if option == "portrait_side":
			bottom -= 30 * d
		return Rect2(Vector2(safe.position.x + 12 * d, top), Vector2(width, bottom - top))


# 手机方案的紧凑表格也是夹具专用：44pt行、12pt字不缩，框扣与列标题/详情并排。
class StudyList:
	extends ListPanel

	func fit_area(available: Vector2) -> void:
		if _spec == null:
			return
		if _rows.get_child_count() > 0 and available == _available_size:
			return
		_available_size = available
		var d: float = UiScale.device_factor
		var border: StyleBox = _frame.get_theme_stylebox("panel")
		var hot: float = maxf(44 * d, 44 * UiScale.factor)
		_top_mechanism_gap.custom_minimum_size.y = maxf(
			0, hot - border.get_content_margin(SIDE_TOP)
		)
		_bottom_mechanism_gap.custom_minimum_size.y = maxf(
			0, hot - border.get_content_margin(SIDE_BOTTOM)
		)
		_header.custom_minimum_size.y = 22 * d
		_detail.hide()
		_detail.custom_minimum_size = Vector2.ZERO
		_detail.size = Vector2.ZERO
		add_theme_constant_override("separation", 0)
		var fixed: float = (
			_header.get_combined_minimum_size().y
			+ border.get_minimum_size().y
			+ _top_mechanism_gap.custom_minimum_size.y
			+ _bottom_mechanism_gap.custom_minimum_size.y
		)
		_pitch = ceili(maxf(44 * d, 48 * UiScale.factor))
		rows_per_page = maxi(1, floori((available.y - fixed) / _pitch))
		_row_scroll.custom_minimum_size = Vector2(44 * d, rows_per_page * _pitch)
		_frame_scroll.layout(UiScale.factor, _pitch)
		page = clampi(page, 0, page_count() - 1)
		_render_page()


class StudyHost:
	extends GameUi
	var option: String = "shared"

	func _ready() -> void:
		super._ready()
		# 只替换夹具实例；其他宿主、列表、返回行和框扣均沿生产装配。
		_root.remove_child(facility_view)
		facility_view.free()
		var study: StudyFacility = StudyFacility.new()
		study.option = option
		facility_view = study
		_root.add_child(study)
		# 原生产设施先于菜单创建；替换后仍须放在底层，满屏背景不能遮住真实表格。
		_root.move_child(study, 0)
		study.settings_requested.connect(preferences_requested.emit)


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("r7-facility-table-options")
	_directory = OS.get_environment("NEWKOUKAI2_DATA")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var argument: String = args[index]
		if (
			argument not in ["--outpath", "--data", "--variant", "--position", "--size"]
			or index + 1 >= args.size()
		):
			push_error("未知参数或缺值：" + argument)
			quit(2)
			return
		index += 1
		match argument:
			"--outpath":
				_output = args[index]
			"--data":
				_directory = args[index]
			"--variant":
				_only_option = args[index]
			"--position":
				_position_name = args[index]
			"--size":
				_only_size = args[index]
		index += 1
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_MINIMIZED
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or _directory.is_empty():
		push_error("R7方案必须使用实际GPU及显式本次构建内容目录")
		quit(2)
		return
	if (
		(not _only_option.is_empty() and _only_option not in OPTIONS)
		or _position_name not in ["top", "middle", "bottom"]
	):
		push_error("未知方案或滚动位置")
		quit(2)
		return
	if not DirAccess.dir_exists_absolute(_directory.path_join("text/ui")):
		push_error("本次构建缺少text/ui；不回退旧内容")
		quit(2)
		return
	_data = GameData.load_from(_directory)
	if _data == null or _data.count(&"goods") < ROW_COUNT:
		push_error("本次内容包不足24项商品，不能构造同源对比表")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(_output) != OK:
		quit(2)
		return
	_text = TextService.load_from(_directory.path_join("text"))
	_text.set_locale(&"zh_Hans")
	# 仅夹具文案：商品名来自本次内容包；报价为明确登记的合成数值，不声称真实行情。
	var entries: Dictionary = _text._packages["zh_Hans"]
	for key: String in ["title", "goods", "quote", "number"]:
		var captions: Dictionary = {
			"title": "交易所行情（合成展示）", "goods": "商品", "quote": "报价", "number": "{0:s}"
		}
		entries["ui:fixture.r7." + key] = {"text": captions[key], "controls": []}
	_canvas = SubViewport.new()
	_canvas.size = Vector2i(1280, 720)
	_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_canvas)
	var expected: int = 0
	for size: Dictionary in SIZES:
		if not _only_size.is_empty() and _only_size != size.name:
			continue
		pixels = size.pixels
		points = size.points
		density = size.density
		size_name = size.name
		_canvas.size = pixels
		for option: String in OPTIONS:
			if _only_option.is_empty() or _only_option == option:
				expected += 1
				await _capture_option(option)
	var passed: bool = expected > 0 and _results.size() == expected
	for item: Dictionary in _results:
		passed = passed and item.passed
	var report: Dictionary = {
		"passed": passed,
		"cases": _results,
		"adapter": RenderingServer.get_video_adapter_name(),
		"display_driver": DisplayServer.get_name(),
		"godot": Engine.get_version_info(),
		"data": _directory,
		"data_manifest_sha256": PackFiles.sha256(_directory.path_join("manifest.json")),
		"font_config_sha256": PackFiles.sha256("res://content/fonts/font_config.json"),
		"fixture_sha256":
		PackFiles.sha256("res://tests/visual/capture_r7_facility_table_options.gd"),
		"r6_base_sha256": PackFiles.sha256("res://tests/visual/capture_r6_lists.gd"),
		"ui_hans_sha256": PackFiles.sha256(_directory.path_join("text/ui/zh_hans.json")),
		"ui_hant_sha256": PackFiles.sha256(_directory.path_join("text/ui/zh_hant.json")),
		"boundary": "仅手机方案夹具；商品名来自显式内容包，24行报价100+17*i为合成数据；未修改生产布局、未执行交易、非真机或用户选定方案"
	}
	var file: FileAccess = FileAccess.open(_output.path_join("report.json"), FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print(
		(
			"R7_TABLE_OPTIONS "
			+ JSON.stringify({"passed": passed, "count": _results.size(), "output": _output})
		)
	)
	_canvas.queue_free()
	await process_frame
	quit(0 if passed else 1)


func _table_spec() -> TableMenuSpec:
	var spec: TableMenuSpec = TableMenuSpec.new()
	spec.id = &"facility.market.fixture.r7"
	spec.title = TextRef.ui("fixture.r7.title")
	spec.columns = [TextRef.ui("fixture.r7.goods"), TextRef.ui("fixture.r7.quote")]
	spec.cancellable = true
	var identifiers: PackedInt32Array = _data.ids(&"goods")
	for index: int in ROW_COUNT:
		var goods: GoodsDef = _data.goods(identifiers[index])
		spec.options.append(MenuOption.make(goods.id, goods.name, index % 7 != 2))
		spec.cells.append([goods.name, TextRef.ui("fixture.r7.number", [str(100 + 17 * index)])])
	return spec


func _capture_option(option: String) -> void:
	UiScale.configure(density, 100, Vector2(pixels))
	await process_frame
	_theme = Theme.new()
	_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	_theme.default_font_size = UiScale.font_size(24)
	var art: ArtResolver = ArtResolver.new(_directory)
	UiSkin.apply(_theme, art)
	Diagnostics.clear()
	var host: StudyHost = StudyHost.new()
	host.option = option
	host.text_service = _text
	_canvas.add_child(host)
	host._root.theme = _theme
	_composite_host = host
	host.facility_view.open_facility(
		art,
		&"market",
		0,
		"阿姆斯特丹",
		"交易所",
		"1550年12月24日 12:00",
		12345,
		&"",
		_text.plain(TextRef.ui("facility.clerk")),
		",",
		_text.plain(TextRef.ui("facility.status.heading", ["阿姆斯特丹", "交易所"]))
	)
	host.choose(_table_spec())
	await _settle()
	var previous: ListPanel = host._table_panel
	host._list.remove_child(previous)
	previous.queue_free()
	var study: StudyList = StudyList.new()
	host._table_panel = study
	host._list.add_child(study)
	study.answered.connect(host.submit)
	study.build(_table_spec(), host.label)
	host._layout()
	await _settle()
	if option == "portrait_overlay":
		host.facility_view.clerk.z_index = 30
		host._table_panel._header.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		host._table_panel._header.custom_minimum_size.x = (
			host._table_panel._header.size.x - 220 * density
		)
		for row: Button in host._table_panel._all_buttons:
			var cells: HBoxContainer = row.get_child(0) as HBoxContainer
			cells.offset_right = -220 * density
	var detail: Label = Label.new()
	detail.add_theme_font_size_override("font_size", ceili(12 * density))
	detail.add_theme_color_override(
		"font_color", Color("3b2416") if option == "portrait_overlay" else Color("f6ebc8")
	)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.position = Vector2(
		host.facility_view.nameplate.position.x,
		host.facility_view.nameplate.get_global_rect().end.y + 4 * density
	)
	detail.size = Vector2(180, 48) * density
	detail.text = host._table_panel.selected_text.text
	host._root.add_child(detail)
	var box: GameTextBox = _dialogue(host, option)
	var controller: FrameScrollController = host._table_panel._frame_scroll
	controller.art = art
	await _settle()
	var bar: VScrollBar = controller.scroll.get_v_scroll_bar()
	var limit: float = maxf(0.0, bar.max_value - bar.page)
	var target: float = limit * 0.5 if _position_name == "middle" else limit
	controller.scroll.scroll_vertical = (
		0
		if _position_name == "top"
		else (roundi(limit) if _position_name == "bottom" else controller._snap(target))
	)
	controller.refresh()
	await _settle()
	var first: Button = _first_whole_button(controller)
	if first == null:
		first = host._facility_back
	first.grab_focus()
	await _settle()
	RenderingServer.force_draw(false)
	var item: Dictionary = _geometry(controller)
	var auxiliary: Dictionary = _host_presentation()
	var visible_count: int = 0
	var visible_ids: Array[int] = []
	var effective_clip: Rect2 = _visible_clip(controller.scroll)
	for index: int in controller.rows().size():
		var row: Control = controller.rows()[index]
		if (
			row.is_visible_in_tree()
			and row.modulate.a > 0
			and effective_clip.grow(0.05).encloses(row.get_global_rect())
		):
			visible_count += 1
			visible_ids.append(host._table_panel._spec.options[index].value)
	var image: Image = _canvas.get_texture().get_image()
	var pixels_valid: bool = image != null and not image.is_empty() and image.get_size() == pixels
	var ui_pixels: Dictionary = await _panel_visibility_probe(host._panel, image)
	var saved: bool = false
	var name: String = "facility_table_%s_%s_%s" % [size_name, option, _position_name]
	if pixels_valid:
		var raw_path: String = _output.path_join(name + "_raw.png")
		var normal_path: String = _output.path_join(name + ".png")
		var raw_saved: bool = image.save_png(raw_path) == OK
		var normal: Image = image.duplicate() as Image
		normal.resize(points.x, points.y, Image.INTERPOLATE_LANCZOS)
		saved = normal.save_png(normal_path) == OK and raw_saved
		item.merge(
			{
				"raw_path": raw_path,
				"raw_sha256": PackFiles.sha256(raw_path),
				"path": normal_path,
				"sha256": PackFiles.sha256(normal_path)
			}
		)
		item["pixel_probe"] = _pixel_probe(image, controller.frame.get_global_rect())
	var pixel_probe: Dictionary = item.get("pixel_probe", {"valid": false})
	item.merge(
		{
			"option": option,
			"caption": _caption(option),
			"caption_with_rows": "%s · 完整可见%d行" % [_caption(option), visible_count],
			"difference_from_confirmed": _differences(option),
			"position": _position_name,
			"canvas_pixels": [pixels.x, pixels.y],
			"window_points": [points.x, points.y],
			"device_scale": density,
			"visible_rows": visible_count,
			"visible_goods_ids": visible_ids,
			"effective_clip_after_all_ancestors": _rect(effective_clip),
			"rows_per_page": host._table_panel.rows_per_page,
			"row_count": ROW_COUNT,
			"host": auxiliary,
			"facility_status": _rect(host.facility_view.status.get_global_rect()),
			"clerk_visible": host.facility_view.clerk.is_visible_in_tree(),
			"dialogue_visible": box.is_panel_visible(),
			"dialogue_rect": _rect(box._panel.get_global_rect()),
			"nameplate_visible": host.facility_view.nameplate.is_visible_in_tree(),
			"dialogue_text": box.rendered,
			"selected_detail":
			{
				"rect": _rect(detail.get_global_rect()),
				"text": detail.text,
				"nameplate_rect": _rect(host.facility_view.nameplate.get_global_rect()),
				"clear":
				not detail.get_global_rect().intersects(
					host.facility_view.nameplate.get_global_rect()
				)
			},
			"diagnostics": Diagnostics.history(),
			"ui_pixels": ui_pixels,
			"passed":
			(
				item.valid
				and auxiliary.valid
				and pixel_probe.valid
				and ui_pixels.valid
				and pixels_valid
				and saved
				and visible_count >= 3
				and not detail.get_global_rect().intersects(
					host.facility_view.nameplate.get_global_rect()
				)
				and DisplayLayout.safe_rect(Vector2(pixels)).encloses(detail.get_global_rect())
				and host.facility_view.clerk.is_visible_in_tree()
				and host.facility_view.clerk.texture != null
			)
		}
	)
	_results.append(item)
	host.release_for_quit()
	box.release_for_quit()
	for child: Node in _canvas.get_children():
		_canvas.remove_child(child)
		child.queue_free()
	_composite_host = null
	await _settle()


func _visible_clip(control: Control) -> Rect2:
	var clip: Rect2 = Rect2(Vector2.ZERO, Vector2(pixels))
	var ancestor: Node = control
	while ancestor != null:
		if ancestor is Control and (ancestor as Control).clip_contents:
			clip = clip.intersection((ancestor as Control).get_global_rect())
		ancestor = ancestor.get_parent()
	return clip


## 背景本身也超过两色；须与隐藏菜单的同一GPU画面作差，证明菜单确实贡献了像素。
func _panel_visibility_probe(panel: Control, visible: Image) -> Dictionary:
	if visible == null or visible.is_empty():
		return {"valid": false, "reason": "missing_visible_image"}
	var area: Rect2i = Rect2i(panel.get_global_rect()).intersection(
		Rect2i(Vector2i.ZERO, visible.get_size())
	)
	panel.hide()
	await _settle()
	RenderingServer.force_draw(false)
	var hidden: Image = _canvas.get_texture().get_image()
	panel.show()
	await _settle()
	if hidden == null or hidden.is_empty() or hidden.get_size() != visible.get_size():
		return {"valid": false, "reason": "missing_hidden_comparison"}
	var samples: int = 0
	var changed: int = 0
	# 每2像素采样整片菜单区域，超过2%才算菜单自身可见，不能由背景花纹通过。
	for y: int in range(area.position.y, area.end.y, 2):
		for x: int in range(area.position.x, area.end.x, 2):
			samples += 1
			var a: Color = visible.get_pixel(x, y)
			var b: Color = hidden.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.03:
				changed += 1
	var fraction: float = float(changed) / maxi(1, samples)
	return {
		"valid": fraction >= 0.02,
		"method": "menu_visible_vs_hidden_gpu_difference",
		"region": _rect(Rect2(area)),
		"samples": samples,
		"changed": changed,
		"changed_fraction": fraction,
		"minimum_fraction": 0.02
	}


func _dialogue(host: StudyHost, option: String) -> GameTextBox:
	var box: GameTextBox = GameTextBox.new()
	_canvas.add_child(box)
	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	coordinator.ui = host
	box._panel.theme = coordinator._dialogue_theme(host.facility_view.layout_scale())
	coordinator.free()
	var safe: Rect2 = DisplayLayout.safe_rect(Vector2(pixels))
	box.presentation_area = Rect2(
		Vector2(safe.position.x + 12 * density, safe.end.y - 38 * density),
		Vector2(safe.size.x - 24 * density, 26 * density)
	)
	var message: FormattedText = FormattedText.new()
	message.text = "欢迎光临，请查看商品行情。"
	box.speed = 0
	box.append(message)
	box.tick(1.0)
	host.facility_view.dialogue.hide()
	# 表格浏览阶段共享原对白空间；方案二另保一行店员提示，使用透明窄条。
	box._panel.hide()
	if option == "portrait_side":
		var caption: Label = Label.new()
		caption.text = message.text
		caption.add_theme_font_size_override("font_size", ceili(12 * density))
		caption.position = Vector2(18 * density, safe.end.y - 34 * density)
		caption.size = Vector2(safe.size.x - 36 * density, 22 * density)
		caption.add_theme_color_override("font_color", Color("f6ebc8"))
		host._root.add_child(caption)
	return box


func _caption(option: String) -> String:
	return {
		"shared": "方案一：表格与对白切换",
		"portrait_side": "方案二：侧置店员与单行提示",
		"portrait_overlay": "方案二：半透明店员叠右侧"
	}[option]


func _differences(option: String) -> Array[String]:
	var shared: Array[String] = [
		"保留店员原纹理；至少3完整商品行", "夹具专用44pt紧凑行、12pt字体；选中详情移入右侧店员区", "仅展示表格浏览阶段，未实现生产切换行为"
	]
	if option == "shared":
		shared.append("左表右店员，浏览时复用原对白高度")
	elif option == "portrait_side":
		shared.append("左表右店员，底部保留独立单行店员提示")
	else:
		shared.append("表格扩宽；店员55%透明叠右侧，文字列避开立绘")
	return shared
