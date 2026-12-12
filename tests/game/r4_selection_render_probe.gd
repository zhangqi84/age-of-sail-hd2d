# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 单进程渲染探针：必须使用真实渲染后端；不手动发送NOTIFICATION_DRAW。
# 用法：在仓库目录运行godot --rendering-method gl_compatibility
# 接 --script res://tests/game/r4_selection_render_probe.gd
# 输出R4_SELECTION_OWNER_PROBE的owner与frame；exit0仅证明真实Button绘制owner命中，非视觉验收。
# 不使用--headless；宿主可最小化，10秒看门狗超时exit2。
extends SceneTree


class SelectionProbe:
	extends MenuSelectionStyle
	var owners: Array[String] = []
	var frames: Array[Rect2] = []

	func _draw(canvas: RID, area: Rect2) -> void:
		var owner: CanvasItem = get_current_item_drawn()
		owners.append(String(owner.name) if owner != null else "null")
		super._draw(canvas, area)

	func _draw_frame(canvas: RID, area: Rect2) -> void:
		frames.append(area)
		frame.draw(canvas, area)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 先装看门狗，后续依赖或绘制回调出错时也不能留下悬挂的引擎进程。
	create_timer(10.0).timeout.connect(
		func() -> void:
			push_error("R4_SELECTION_OWNER_PROBE 超时")
			quit(2)
	)
	root.size = Vector2i(640, 360)
	var button: Button = Button.new()
	button.name = "SelectionOwnerProbe"
	button.position = Vector2(100, 100)
	button.size = Vector2(300, 80)
	button.text = "选中"
	var theme: Theme = Theme.new()
	UiSkin.apply(theme, ArtResolver.new())
	button.theme = theme
	var focus: MenuSelectionStyle = theme.get_stylebox(&"focus", &"Button") as MenuSelectionStyle
	var probe: SelectionProbe = SelectionProbe.new(focus.frame, focus.arrow)
	button.add_theme_stylebox_override(&"focus", probe)
	root.add_child(button)
	button.grab_focus()
	button.queue_redraw()
	for index: int in 8:
		await process_frame
	print("R4_SELECTION_OWNER_PROBE owners=", probe.owners, " frames=", probe.frames)
	quit(0 if probe.owners.has("SelectionOwnerProbe") else 1)
