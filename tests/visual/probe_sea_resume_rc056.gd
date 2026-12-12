# 验收：无（RC-056 / Codex RCW-0013 第 103 阶段：从恢复档重开后海上时间在走，点指令、航海、Tab、Esc、
# 海面都没反应，按 5 进选目标模式才能点。非 GUT，可无头运行）。把 --suspend 指定的恢复档放进 user://rc056，
# 走标题的“继续上次”真实流程进海上，每秒记一次输入状态（等输入、暂停、选目标模式、界面模态、焦点、鼠标下的控件），
# 再注入左键点船西边 4 格的海面和侧栏“指令”。日志行 NK2_PROBE。
# 用法：godot [--headless] --path . -s res://tests/visual/probe_sea_resume_rc056.gd --
#   --suspend <suspend.json> --data <内容目录> [--aim dx,dy]
extends SceneTree


class TestPlatform:
	extends DesktopPlatformServices

	func storage() -> SaveBackend:
		return UserDirSaveBackend.new("user://rc056probe")


const NO_AIM: int = 9999

var _suspend: String = ""
var _aim: Vector2i = Vector2i(NO_AIM, NO_AIM)
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _main: GameMain


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--suspend":
				_suspend = value
			"--data":
				_data = value
			"--aim":
				var parts: PackedStringArray = value.split(",")
				if parts.size() == 2:
					_aim = Vector2i(int(parts[0]), int(parts[1]))
		index += 2
	var folder: String = ProjectSettings.globalize_path("user://rc056probe")
	DirAccess.make_dir_recursive_absolute(folder)
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	var copy: FileAccess = FileAccess.open("user://rc056probe/suspend.json", FileAccess.WRITE)
	copy.store_buffer(PackFiles.read_bytes(_suspend))
	copy.close()
	_run.call_deferred()


func _run() -> void:
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.views = ViewSet.new()
	_main.platform = TestPlatform.new()
	if not _data.is_empty():
		_main.content_directory = _data
	_main.injected_data = GameData.load_from(_main.content_directory)
	root.add_child(_main)
	# 无头运行时窗口只有几十像素，界面会把海面挤满；按设计尺寸放大视口。
	root.size = Vector2i(1280, 720)
	await _answer(&"confirm", 1)
	var view: Hd2dSeaView = null
	for wait: int in 60:
		await create_timer(0.5).timeout
		view = _main.interaction.sea_view as Hd2dSeaView
		if view != null and view.controls != null and view.is_inside_tree():
			break
	if view == null:
		print("NK2_PROBE 没进海上 phase=%s" % _main.session.phase)
		ToolQuit.quit(self, 1)
		return
	for second: int in 4:
		await create_timer(1.0).timeout
		_log(view, "idle%d" % second)
	# 11-12 线 2：旧版固定点“船西 4 南 3”。rc056 档的船停在港边两格宽的水道里，那一格是陆地，自动航行寻路
	# 失败，弹出“找不到通往目的港的航路。”等确认，tick 因此停住，不是流程死锁。船占 2×2 格（MoveRules.passable），
	# 水道里看着是水的格子也可能开不进去。改为挑选框内离船三格以上、最近的可通行格；--aim dx,dy 可指定偏移
	# （例如故意点陆地看提示）。
	var aim: Vector2i = _aim_cell(view) if _aim.x == NO_AIM else view._position + _aim
	var map: WorldMapDef = _main.session.ctx.data.world_map()
	print("NK2_PROBE aim=%s 地形码=%d 可通行=%s" % [aim, map.tile(aim), MoveRules.passable(map, aim)])
	var point: Vector2 = view.cell_screen_position(aim)
	await _click(view, "sea", point)
	var hud: GameHud = _main.presentation.hud
	for button: Button in hud.command_buttons:
		print(
			(
				"NK2_PROBE 侧栏 %s rect=%s 可见=%s 禁用=%s"
				% [
					button.name,
					button.get_global_rect(),
					button.is_visible_in_tree(),
					button.disabled
				]
			)
		)
	if not hud.command_buttons.is_empty():
		await _click(view, "command0", hud.command_buttons[0].get_global_rect().get_center())
	ToolQuit.quit(self, 0)


## 选框内离船至少三格、按距离最近的可通行格（船占 2×2，同 MoveRules.passable）。
func _aim_cell(view: Hd2dSeaView) -> Vector2i:
	var map: WorldMapDef = _main.session.ctx.data.world_map()
	var best: Vector2i = view._position
	var best_distance: int = NO_AIM
	for y: int in Hd2dSeaView.PICK_SPAN:
		for x: int in Hd2dSeaView.PICK_SPAN:
			var cell: Vector2i = view.origin + Vector2i(x, y)
			var offset: Vector2i = (cell - view._position).abs()
			var distance: int = maxi(offset.x, offset.y)
			if distance >= 3 and distance < best_distance and MoveRules.passable(map, cell):
				best = cell
				best_distance = distance
	return best


func _answer(menu: StringName, value: int) -> void:
	for wait: int in 60:
		await create_timer(0.5).timeout
		var ui: GameUi = _main.ui
		if ui.active and (ui.menu_id == menu or ui._kind == menu):
			print("NK2_PROBE 应答 %s → %d" % [menu, value])
			ui.submit(Choice.answer(value))
			return
	print("NK2_PROBE 等不到 %s（menu_id=%s kind=%s）" % [menu, _main.ui.menu_id, _main.ui._kind])


func _click(view: Hd2dSeaView, label: String, point: Vector2) -> void:
	var viewport: Viewport = root
	var under: Control = viewport.gui_get_hovered_control()
	print("NK2_PROBE click %s point=%s cell=%s" % [label, point, view.pick_cell(point)])
	_log(view, label + "-before")
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.position = point
	press.global_position = point
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	under = viewport.gui_get_hovered_control()
	print("NK2_PROBE 鼠标下 %s" % [_path(under)])
	var lift: InputEventMouseButton = press.duplicate() as InputEventMouseButton
	lift.pressed = false
	Input.parse_input_event(lift)
	for second: int in 3:
		await create_timer(1.0).timeout
		_log(view, "%s+%ds" % [label, second + 1])


func _log(view: Hd2dSeaView, label: String) -> void:
	var state: GameState = _main.session.ctx.state
	var controls: TravelInput = view.controls
	var focus: Control = root.gui_get_focus_owner()
	var box: GameTextBox = _main.interaction.text_box
	if box.active:
		print("NK2_PROBE 提示框等确认：%s" % box.rendered)
	print(
		(
			(
				"NK2_PROBE %s ship=%s target=%s tick=%d phase=%s waiting=%s paused=%s map=%s auto=%s"
				+ " ui.active=%s ui.kind=%s menu=%s focus=%s"
			)
			% [
				label,
				view._position,
				Vector2i(state.player_fleet().target_x, state.player_fleet().target_y),
				state.calendar.tick,
				_main.session.phase,
				controls.waiting,
				controls.paused,
				controls._map_mode,
				state.voyage.auto_navigation,
				_main.ui.active,
				_main.ui._kind,
				_main.ui.menu_id,
				_path(focus)
			]
		)
	)


func _path(node: Node) -> String:
	return "无" if node == null else str(node.get_path())
