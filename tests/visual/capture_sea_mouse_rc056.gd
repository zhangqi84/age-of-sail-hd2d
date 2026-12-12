# 验收：无（线 6 分派 RC-056 / Codex RCW-0013：只用鼠标出港后，海上点水面、点港口名牌能否航行、靠港；
# 非 GUT，带窗口运行）。读 Codex 留的存档（奥托在伦敦东边海岸旁，1517/5/26），走标题“读档”真实流程进海上，
# 用 Input.parse_input_event 注入左键：1 点报告里的西侧水面屏幕点；2 点选框内船西边 6 格的海面；
# 3 点显示中的港名牌（伦敦）；每次点后等 4 秒，记船格与日期，连拍。存档写在 user://rc056，不碰正式存档。
# 日志行 NK2_RC056。
# 用法：godot --path . -s res://tests/visual/capture_sea_mouse_rc056.gd --
#   --save <slot_01.json> --outpath <目录> --data <内容目录>
extends SceneTree


class TestPlatform:
	extends DesktopPlatformServices

	func storage() -> SaveBackend:
		return UserDirSaveBackend.new("user://rc056")


var _output: String = ""
var _save: String = ""
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _size: Vector2i = Vector2i(1280, 720)
var _main: GameMain
var _fullscreen: bool = false


func _initialize() -> void:
	_output = OS.get_user_data_dir().path_join("rc056")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--outpath":
				_output = value
			"--data":
				_data = value
			"--save":
				_save = value
			"--fullscreen":
				_fullscreen = value == "1"
		index += 2
	DirAccess.make_dir_recursive_absolute(_output)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://rc056"))
	var copy: FileAccess = FileAccess.open("user://rc056/slot_01.json", FileAccess.WRITE)
	copy.store_buffer(PackFiles.read_bytes(_save))
	copy.close()
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(_size)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.views = ViewSet.new()
	_main.platform = TestPlatform.new()
	if not _data.is_empty():
		_main.content_directory = _data
	var data: GameData = GameData.load_from(_main.content_directory)
	_main.injected_data = data
	root.add_child(_main)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	if _fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		await create_timer(1.5).timeout
		_size = DisplayServer.window_get_size()
	print("NK2_RC056 窗口 %s 视口 %s" % [DisplayServer.window_get_size(), root.get_visible_rect().size])
	# 用真实界面走标题“读档”→ 1 号档 → 确认“是”：等界面停在那个菜单上再直接发应答（交互不注入，
	# 否则海上输入也被脚本接管，视图收不到鼠标；注入按键时焦点不一定在第一项）。
	await _answer(&"app.title", 0)
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(_main.session, true)
	var slot: int = -1
	for index: int in menu.slots.size():
		if menu.slots[index].slot == "slot_01":
			slot = index
	await _answer(menu.id, slot)
	await _answer(&"confirm", 1)
	var view: Hd2dSeaView = null
	for wait: int in 60:
		await create_timer(0.5).timeout
		view = _main.interaction.sea_view as Hd2dSeaView
		if view != null and view.controls != null and view.controls.waiting:
			break
	if view == null:
		print("NK2_RC056 没进海上")
		ToolQuit.quit(self, 1)
		return
	await create_timer(1.0).timeout
	_log(view, "start")
	_shot("s0_start")
	# 1 报告里的西侧水面（Codex 窗口客户区 1282×752 里的 601,291，按本窗口等比换算）。
	await _click(view, "west", Vector2(601.0 / 1282.0 * _size.x, 291.0 / 752.0 * _size.y))
	# 2 选框内船西边 6 格。
	await _click(view, "near", view.cell_screen_position(view._position + Vector2i(-6, 0)))
	# 3 显示中的港名牌。
	for id: int in view.port_labels.shown_ids():
		var plate: PanelContainer = view.port_labels.plates[id]
		await _click(view, "port%d" % id, plate.get_global_rect().get_center())
	ToolQuit.quit(self, 0)


## 等界面停在 menu（菜单编号，或 &"confirm" 表示确认框）上，再按点按钮的同一入口 submit 应答 value（会收起面板）；最多等 30 秒。
func _answer(menu: StringName, value: int) -> void:
	for wait: int in 60:
		await create_timer(0.5).timeout
		var ui: GameUi = _main.ui
		var kind: StringName = ui._kind
		if ui.active and (ui.menu_id == menu or kind == menu):
			print("NK2_RC056 应答 %s → %d" % [menu, value])
			ui.submit(Choice.answer(value))
			return
	print("NK2_RC056 等不到 %s（menu_id=%s kind=%s）" % [menu, _main.ui.menu_id, _main.ui._kind])


func _click(view: Hd2dSeaView, label: String, point: Vector2) -> void:
	var cell: Vector2i = view.pick_cell(point)
	var box: Rect2i = Rect2i(view.origin, Vector2i(Hd2dSeaView.PICK_SPAN, Hd2dSeaView.PICK_SPAN))
	print(
		(
			"NK2_RC056 click %s point=%s cell=%s 选框=%s 在选框内=%s 等输入=%s"
			% [label, point, cell, box, box.has_point(cell), view.controls.waiting]
		)
	)
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.position = point
	press.global_position = point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var lift: InputEventMouseButton = press.duplicate() as InputEventMouseButton
	lift.pressed = false
	Input.parse_input_event(lift)
	for second: int in 4:
		await create_timer(1.0).timeout
		_log(view, "%s+%ds" % [label, second + 1])
	_shot("s_%s" % label)


func _log(view: Hd2dSeaView, label: String) -> void:
	var state: GameState = _main.session.ctx.state
	print(
		(
			"NK2_RC056 %s ship=%s tick=%d phase=%s"
			% [label, view._position, state.calendar.tick, _main.session.phase]
		)
	)


func _shot(file: String) -> void:
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png(_output.path_join(file + ".png"))
