# 布局方案底图（主导 10-26 派单 L1/L2）：进里斯本城后各拍一张带界面与不带任何界面的整屏，供叠画方案。
# 用法：godot --path . -s res://tests/visual/capture_layout_base.gd -- <输出目录> <数据目录>
extends "res://tests/visual/capture_ui_consistency.gd"


func run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.views = ViewSet.new()
	main.content_directory = args[1] if args.size() > 1 else main.content_directory
	data = GameData.load_from(main.content_directory)
	main.injected_data = data
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		func(_message: String) -> void: pass
	)
	root.add_child(main)
	for frame: int in 6:
		await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.size = Vector2i(1920, 1080)
	await _new_session()
	_enter_lisbon()
	# 等城市后台搭建与着色器编译停下来（同加载遮罩的判据，这里直接多等几秒）。
	for frame: int in 360:
		await process_frame
	_place = "layout"
	await shot("city_ui")
	# 界面层的显隐会被各自的布局逻辑恢复；整层平移到画面外最稳。
	for node: Node in main.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).offset = Vector2(100000, 0)
	for node: Node in main.find_children("*", "Control", true, false):
		var parent: Node = node.get_parent()
		if parent == main or parent is CanvasLayer:
			(node as Control).visible = false
	await shot("city_clean")
	print("UI_SHOTS ", index.size())
	quit(0)
