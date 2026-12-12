# 验收：无（RC-452 实拍 125%：舰队人事面板没缩、右缘出屏；满 20 件的随身物面板整块不见）
# 整屏视图按 PanelFit.fit_screen 缩：外壳是零尺寸 Control（FleetPanelShell）时也要往里取面板；
# 随身物满 20 槽（卡格裁切＋翻页铆扣）在 125%、150% 下纸框整块在屏内、看得见，150% 时卷轴标题不顶进顶栏。
# 主导 12-05：提示条与盖着的子画面相交时让到面板下方，让不开就整条收起（HintGuard），不许半遮。
extends HdReleaseTest

const SLOTS: int = 20
const PERCENTS: Array[int] = [100, 125, 150]

var host: GameUi
var saved: Array = []
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	saved = [HdMenuLayout.art, HdMenuLayout.anchor, HdMenuLayout.bottom_align]
	window_size = get_window().size
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.bottom_align = true
	HdMenuLayout.anchor = Rect2(Vector2(1200, 128), Vector2(360, 800))


func after_each() -> void:
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	get_window().size = window_size
	UiScale.configure(1.0, 100, Vector2(window_size))
	await super.after_each()


## 外壳是零尺寸 Control、真正的面板在它下面一层：照样算进内容，放不下就缩。
func test_zero_size_shell_counts_its_panel() -> void:
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var view: Control = Control.new()
	add_child_autofree(view)
	view.size = viewport
	var shell: Control = Control.new()
	view.add_child(shell)
	var panel: Panel = Panel.new()
	panel.position = Vector2(viewport.x * 0.15, viewport.y * 0.15)
	panel.size = Vector2(viewport.x * 0.95, viewport.y * 0.9)
	shell.add_child(panel)
	var scale: float = PanelFit.fit_screen(view)
	assert_lt(scale, 1.0, "零尺寸外壳下的面板放不下：缩小")
	var shown: Rect2 = panel.get_global_rect()
	assert_true(PanelFit.bounds(viewport).grow(0.5).encloses(shown), "面板在可用区内 %s" % shown)


## 150% 实拍：面板比屏幕还大（不在原点）时不能当成铺满全屏的底图跳过。
func test_oversize_panel_is_not_backdrop() -> void:
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var view: Control = Control.new()
	add_child_autofree(view)
	view.size = viewport
	var backdrop: ColorRect = ColorRect.new()
	backdrop.size = viewport
	view.add_child(backdrop)
	var shell: Control = Control.new()
	view.add_child(shell)
	var panel: Panel = Panel.new()
	panel.position = viewport * 0.18
	panel.size = viewport * 1.12
	shell.add_child(panel)
	assert_lt(PanelFit.fit_screen(view), 1.0, "比屏幕还大的面板：缩小")
	var shown: Rect2 = panel.get_global_rect()
	assert_true(PanelFit.bounds(viewport).grow(0.5).encloses(shown), "面板在可用区内 %s" % shown)


## 提示条与子画面面板相交：下方放得下就让到面板下方；放不下就整条收起；不相交不动。
func test_hint_guard_moves_or_hides() -> void:
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport)
	var root: Control = Control.new()
	add_child_autofree(root)
	var hints: HdKeyHints = HdKeyHints.new()
	hints.steady = true
	root.add_child(hints)
	hints.show_hints({&"mouse": [["", "", "返回"]]})
	hints.fit(safe, 1.0)
	var home: Vector2 = hints.position
	var cover: Control = Control.new()
	cover.size = viewport
	root.add_child(cover)
	var panel: Panel = Panel.new()
	cover.add_child(panel)
	var list: Array[Control] = [cover]
	var guard: HintGuard = HintGuard.new(hints, func() -> Array[Control]: return list)
	root.add_child(guard)
	# 面板盖住提示条上半、下方还有地方：让到面板下方。
	var hint_rect: Rect2 = hints.get_global_rect()
	panel.position = Vector2(0, hint_rect.position.y - 200)
	panel.size = Vector2(viewport.x, 200 + hint_rect.size.y * 0.5)
	var room: bool = (
		panel.position.y + panel.size.y + HintGuard.GAP + hint_rect.size.y <= safe.end.y
	)
	guard.settle(home, 1.0)
	if room:
		assert_false(hints.blocked, "下方放得下：不收起")
		assert_gte(hints.get_global_rect().position.y, panel.position.y + panel.size.y, "让到面板下方")
	else:
		assert_true(hints.blocked, "下方放不下：整条收起")
	# 面板一直盖到安全区底边：让不开，整条收起。
	panel.size = Vector2(viewport.x, safe.end.y - panel.position.y)
	guard.settle(home, 1.0)
	assert_true(hints.blocked, "让不开：收起")
	assert_false(hints.visible, "收起后不显示")
	# 面板挪开：回原位、重新显示。
	panel.position = Vector2(0, 0)
	panel.size = Vector2(100, 100)
	guard.settle(home, 1.0)
	assert_false(hints.blocked, "不相交：不收起")
	assert_eq(hints.position, home, "不相交：回原位")


func test_full_bag_visible_and_inside() -> void:
	get_window().size = Vector2i(1920, 1080)
	await wait_process_frames(3)
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(0.5)
	for percent: int in PERCENTS:
		UiScale.configure(1.0, percent, viewport)
		host = GameUi.new()
		add_child_autofree(host)
		host.text_service = TextService.load_from("res://content/text")
		var ui: GameUi = host
		var spec: ItemMenuSpec = _full()
		var task: Callable = func() -> void: await ui.choose(spec)
		task.call()
		await wait_process_frames(6)
		var bag: ItemBagView = host.item_bag
		var paper: Control = bag.get_node_or_null(^"Paper") as Control
		var tag: String = "倍率 %d%%" % percent
		print(
			(
				"NK2_RC452 bag %s visible=%s scale=%s pos=%s paper=%s"
				% [
					tag,
					bag.is_visible_in_tree(),
					bag.scale,
					bag.global_position,
					paper.get_global_rect() if paper != null else Rect2()
				]
			)
		)
		assert_true(bag.is_visible_in_tree(), "%s：随身物面板显示" % tag)
		assert_not_null(paper, "%s：有纸框" % tag)
		if paper != null:
			var rect: Rect2 = paper.get_global_rect()
			assert_true(safe.encloses(rect), "%s：纸框整块在屏内 %s" % [tag, rect])
			assert_gt(rect.size.x, viewport.x * 0.3, "%s：纸框没被缩没 %s" % [tag, rect])
			# 150% 实拍：纸框向上长进顶栏，卷轴标题被切掉一半。卷轴（纸框上沿再往上半个标题高）要在顶栏下沿之下。
			var k: float = UiScale.factor / 1.5
			var bar_end: float = safe.position.y + GameHud.TOP_BAR.end.y * k
			var title: float = HdSubPanel.TITLE_HEIGHT * 0.5 * k * bag.scale.y
			assert_gte(rect.position.y - title, bar_end, "%s：卷轴标题不压顶栏 %s" % [tag, rect])
		host.release_for_quit()
		await wait_process_frames(2)


## 20 种不同道具填满随身物（同 test_rc427_item_bag_pages）。
func _full() -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	for slot: int in SLOTS:
		spec.options.append(MenuOption.make(slot, TextRef.ui("common.yes")))
		spec.cells.append(
			[TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")]
		)
		spec.row_metadata.append({"item_id": slot, "slot": slot, "image_selector": 0})
	return spec
