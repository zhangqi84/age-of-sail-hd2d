# 验收：无（RC 复测用构造存档的读档首屏截图；非 GUT，带窗口运行）
# 走标题“读档”真实流程读一份海上档（拷进 user://probe_capture/slot_10.json，不碰正式存档），
# 等海上视图停在等输入后再等 2 秒，截一张首屏。日志行 NK2_PROBE_SHOT。
# 用法：godot --path . -s res://tests/visual/capture_probe_save.gd -- --ui-skin=hd
#   --save <slot_10.json> --out <png 路径> --data <内容目录>
extends SceneTree

const STORE: String = "user://probe_capture"
const SLOT: String = "slot_10"


class TestPlatform:
	extends DesktopPlatformServices

	func storage() -> SaveBackend:
		return UserDirSaveBackend.new("user://probe_capture")


var _save: String = ""
var _out: String = ""
var _data: String = OS.get_environment("NEWKOUKAI2_DATA")
var _size: Vector2i = Vector2i(1280, 720)
var _main: GameMain


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var index: int = 0
	while index < args.size():
		var value: String = args[index + 1] if index + 1 < args.size() else ""
		match args[index]:
			"--out":
				_out = value
				index += 2
			"--data":
				_data = value
				index += 2
			"--save":
				_save = value
				index += 2
			_:
				index += 1
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STORE))
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var copy: FileAccess = FileAccess.open(STORE.path_join(SLOT + ".json"), FileAccess.WRITE)
	copy.store_buffer(FileAccess.get_file_as_bytes(_save))
	copy.close()
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(_size)
	_main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	_main.views = ViewSet.new()
	_main.platform = TestPlatform.new()
	if not _data.is_empty():
		_main.content_directory = _data
	_main.injected_data = GameData.load_from(_main.content_directory)
	root.add_child(_main)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	await _answer(&"app.title", 0)
	var menu: SaveMenuSpec = SaveEntryFlow.build_menu(_main.session, true)
	var slot: int = -1
	for row: int in menu.slots.size():
		if menu.slots[row].slot == SLOT:
			slot = row
	await _answer(menu.id, slot)
	await _answer(&"confirm", 1)
	var view: Hd2dSeaView = null
	for wait: int in 240:
		await create_timer(0.25).timeout
		view = _main.interaction.sea_view as Hd2dSeaView
		if view != null and view.presented:
			break
		if wait % 8 == 0:
			_log_view(view)
	if view == null or not view.presented:
		_log_view(view)
		print(
			(
				"NK2_PROBE_SHOT 海上视图没就绪 ui=%s/%s/%s"
				% [_main.ui.active, _main.ui.menu_id, _main.ui._kind]
			)
		)
		root.get_texture().get_image().save_png(_out.get_basename() + "_fail.png")
		ToolQuit.quit(self, 1)
		return
	await create_timer(3.0).timeout
	print(
		(
			"NK2_PROBE_SHOT 等输入=%s 港=%d"
			% [view.controls.waiting, _main.session.ctx.state.world.current_port_id]
		)
	)
	RenderingServer.force_draw(false)
	var error: Error = root.get_texture().get_image().save_png(_out)
	print("NK2_PROBE_SHOT %s %s 船格 %s" % [_out, error, view._position])
	ToolQuit.quit(self, 0 if error == OK else 1)


## 等界面停在 menu（菜单编号，或 &"confirm" 表示确认框）上，再按点按钮的同一入口 submit 应答 value；最多等 30 秒。
func _answer(menu: StringName, value: int) -> void:
	for wait: int in 60:
		await create_timer(0.5).timeout
		var ui: GameUi = _main.ui
		if ui.active and (ui.menu_id == menu or ui._kind == menu):
			ui.submit(Choice.answer(value))
			return
	print("NK2_PROBE_SHOT 等不到 %s（menu_id=%s kind=%s）" % [menu, _main.ui.menu_id, _main.ui._kind])


## 海上视图没就绪时记下卡在哪一项（_is_presentable 的各条件）。
func _log_view(view: Hd2dSeaView) -> void:
	if view == null:
		print("NK2_PROBE_VIEW 没有海上视图 sea_view=%s" % _main.interaction.sea_view)
		return
	var streaming: bool = view.ground != null and view.ground.is_streaming()
	var ready: bool = view.ground != null and view.ground.is_ready_at(view._position)
	print(
		(
			"NK2_PROBE_VIEW active=%s cover=%s streaming=%s ready=%s light=%s 船格=%s"
			% [
				view._active,
				view.cover != null and view.cover.visible,
				streaming,
				ready,
				view._light_settled(),
				view._position
			]
		)
	)
