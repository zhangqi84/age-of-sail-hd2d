# 验收：无（RC-452：界面倍率 125%、150% 下整屏面板超出屏幕；用户 12-05 定放不下就整块等比缩小）
# 用户原话：“应该适配缩小，展示效果接近 125% 的状态”——不只是挪位置，也不许出界。
# 存读档面板：三档窗口 × 五档倍率，整块（含底部“确认”“返回”）在安全区内；放得下的档位不缩、位置照旧；
# 1920×1080 150% 放不下时缩小，缩后效果接近 125%。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [80, 90, 100, 125, 150]

var original_size: Vector2i
var _anchor: Rect2
var _bottom_align: bool
var _art: ArtResolver


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	_anchor = HdMenuLayout.anchor
	_bottom_align = HdMenuLayout.bottom_align
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.bottom_align = false
	_art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()


func after_each() -> void:
	await super.after_each()
	HdMenuLayout.anchor = _anchor
	HdMenuLayout.bottom_align = _bottom_align
	HdMenuLayout.art = _art
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	var theme: Theme = Theme.new()
	theme.default_font = FontResolver.new().resolve(host.text_service.locale())
	theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(theme, ArtResolver.new())
	host._root.theme = theme
	UiSkin.prepare_root(host._root)
	return host


func _spec() -> SaveMenuSpec:
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"app.load"
	spec.title = TextRef.ui("save.tab_load")
	spec.cancellable = true
	for index: int in 8:
		spec.options.append(MenuOption.make(index, TextRef.ui("save.empty_slot", [index + 1])))
		spec.slots.append(SaveSlotStatus.new())
	return spec


func test_save_panel_shrinks_to_fit() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(0.5)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			var host: GameUi = _host()
			var ui: GameUi = host
			var spec: SaveMenuSpec = _spec()
			var waiter: Callable = func() -> void: await ui.choose(spec)
			waiter.call()
			await wait_process_frames(4)
			var tag: String = "%dx%d 倍率 %d%%" % [window.x, window.y, percent]
			var panel: Rect2 = host._panel.get_global_rect()
			var k: float = UiScale.factor / 1.5
			var natural: Vector2 = HdSaveLayout.PANEL.size * k
			var fits: bool = (
				natural.y + HdSaveLayout.PANEL.position.y * k
				<= PanelFit.bounds(viewport).end.y - DisplayLayout.safe_rect(viewport).position.y
			)
			print("NK2_RC452 save %s panel=%s scale=%s" % [tag, panel, host._panel.scale])
			assert_true(safe.encloses(panel), "%s：面板整块在屏内 %s" % [tag, panel])
			for path: NodePath in [^"HdSaveButtons/Confirm", ^"HdSaveButtons/Back"]:
				var button: Control = host._menu_column.get_node_or_null(path) as Control
				if button != null and button.is_visible_in_tree():
					assert_true(safe.encloses(button.get_global_rect()), "%s：%s 在屏内" % [tag, path])
			if fits:
				assert_eq(host._panel.scale, Vector2.ONE, "%s：放得下不缩" % tag)
			if window == Vector2i(1920, 1080) and percent == 150:
				assert_lt(host._panel.scale.x, 1.0, "1920 150%：缩小")
				assert_gt(host._panel.scale.x, 0.7, "1920 150%：缩得不过头（接近 125%）")
			host.release_for_quit()
			await wait_process_frames(2)


## PanelFit 本身：放得下不动；只是位置出界时平移不缩；尺寸放不下时等比缩小、顶边可保持；reset 还原。
func test_panel_fit_rules() -> void:
	var bounds: Rect2 = Rect2(0, 0, 1000, 600)
	var node: Control = Control.new()
	add_child_autofree(node)
	node.position = Vector2(100, 100)
	node.size = Vector2(400, 300)
	assert_eq(PanelFit.fit(node, Rect2(Vector2.ZERO, node.size), bounds), 1.0, "放得下")
	assert_eq(node.position, Vector2(100, 100), "放得下不动")
	node.position = Vector2(800, 100)
	assert_eq(PanelFit.fit(node, Rect2(Vector2.ZERO, node.size), bounds), 1.0, "只出界不缩")
	assert_true(bounds.encloses(node.get_global_rect()), "平移进来")
	PanelFit.reset(node)
	assert_eq(node.position, Vector2(800, 100), "reset 还原位置")
	node.position = Vector2(100, 100)
	node.size = Vector2(500, 900)
	var scale: float = PanelFit.fit(node, Rect2(Vector2.ZERO, node.size), bounds, true)
	assert_almost_eq(scale, 600.0 / 900.0, 0.001, "按高等比缩小")
	assert_true(bounds.grow(0.5).encloses(node.get_global_rect()), "缩后在可用区内")
	PanelFit.reset(node)
	assert_eq(node.scale, Vector2.ONE, "reset 还原缩放")
	# 一组：三块并排，同比缩小、相对位置不变、互不重叠。
	var blocks: Array[Control] = []
	for index: int in 3:
		var block: Control = Control.new()
		add_child_autofree(block)
		block.position = Vector2(50 + index * 450, 50)
		block.size = Vector2(400, 300)
		blocks.append(block)
	var group: float = PanelFit.fit_group(blocks, bounds, true)
	assert_lt(group, 1.0, "三块总宽 1300 放不下 1000：缩小")
	for index: int in 3:
		assert_true(bounds.grow(0.5).encloses(blocks[index].get_global_rect()), "第 %d 块在内" % index)
		if index > 0:
			assert_false(
				blocks[index].get_global_rect().intersects(blocks[index - 1].get_global_rect()),
				"相邻两块不重叠"
			)
	assert_almost_eq(blocks[0].get_global_rect().position.y, 50.0, 0.5, "顶边不动")
