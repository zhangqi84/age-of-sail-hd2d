# 验收：无（RC25 实机 12-06：RC-452 150% 港内“情报”子菜单越出窗口上沿；RC-460 随身物长名卡格缺数量；RC-461 动作栏开着改界面缩放后纸框不重排）
# 港内船锚钮子菜单（底边贴死往上长）放不下时整块等比缩小，底边、右缘不动；随身物卡格名称加“×N”放不下时缩字、
# 再截名字，数量始终完整、不越出卡格裁切区；动作栏开着时改倍率，纸框与内容一起按新倍率重排。
extends HdReleaseTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const PERCENTS: Array[int] = [100, 125, 150]
const PORT_ANCHOR: Rect2 = Rect2(1200, 128, 360, 800)

var host: GameUi
var saved: Array = []
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.ensure()
	window_size = get_window().size
	saved = [
		HdMenuLayout.art, HdMenuLayout.anchor, HdMenuLayout.bottom_align, HdMenuLayout.hide_back
	]
	HdMenuLayout.art = ArtResolver.new()
	HdMenuLayout.anchor = PORT_ANCHOR
	HdMenuLayout.bottom_align = true
	HdMenuLayout.hide_back = true


func after_each() -> void:
	if is_instance_valid(host) and host.active:
		host.release_for_quit()
	HdMenuLayout.art = saved[0]
	HdMenuLayout.anchor = saved[1]
	HdMenuLayout.bottom_align = saved[2]
	HdMenuLayout.hide_back = saved[3]
	get_window().size = window_size
	UiScale.configure(1.0, 100, Vector2(window_size))
	await get_tree().process_frame
	await super.after_each()


func _host() -> GameUi:
	var ui: GameUi = GameUi.new()
	ui.text_service = TextService.load_from("res://content/text")
	add_child_autofree(ui)
	return ui


## 港内“情报”子菜单：九项（实机 RC25 的情报菜单）。
func _information() -> MenuSpec:
	var options: Array[MenuOption] = []
	for index: int in 9:
		options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var spec: MenuSpec = MenuSpec.make(&"fleet.information", options)
	spec.title = TextRef.ui("sea.information")
	return spec


func test_port_sub_menu_fits_window() -> void:
	for window: Vector2i in SIZES:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		var safe: Rect2 = DisplayLayout.safe_rect(viewport).grow(0.5)
		for percent: int in PERCENTS:
			UiScale.configure(1.0, percent, viewport)
			host = _host()
			var ui: GameUi = host
			var spec: MenuSpec = _information()
			var task: Callable = func() -> void: await ui.choose(spec)
			task.call()
			await wait_process_frames(4)
			var tag: String = "%dx%d %d%%" % [window.x, window.y, percent]
			var rect: Rect2 = host._panel.get_global_rect()
			var shown: Vector2 = host._panel.size.max(host._panel.get_combined_minimum_size())
			rect.size = shown * host._panel.scale.x
			assert_true(safe.encloses(rect), "%s：子菜单整块在窗口内 %s" % [tag, rect])
			var k: float = UiScale.factor / 1.5
			var bar_end: float = (
				DisplayLayout.safe_rect(viewport).position.y + GameHud.TOP_BAR.end.y * k
			)
			assert_gte(rect.position.y, bar_end, "%s：不压顶栏 %s" % [tag, rect])
			var bottom: float = (
				DisplayLayout.safe_rect(viewport).end.y - (1080.0 - PORT_ANCHOR.end.y) * k
			)
			if host._panel.scale.x < 1.0:
				assert_almost_eq(rect.end.y, minf(bottom, safe.end.y), 2.0, "%s：缩小后底边不动" % tag)
			host.release_for_quit()
			await wait_process_frames(2)


## 随身物三张卡：第三列放长名（实机“私掠许可书(E) ×1”），另一张更长的名字逼出截名。
func _bag(labels: Array[String]) -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.pick"
	spec.title = TextRef.ui("item.inventory")
	spec.empty_text = TextRef.ui("item.none")
	for slot: int in labels.size():
		spec.options.append(MenuOption.make(slot, TextRef.ui(labels[slot])))
		spec.cells.append(
			[TextRef.ui("common.yes"), TextRef.ui("common.no"), TextRef.ui("item.empty")]
		)
		spec.row_metadata.append({"item_id": slot, "slot": slot, "image_selector": 0})
	return spec


func test_bag_caption_keeps_count() -> void:
	var labels: Array[String] = ["common.yes", "save.load_failed", "task.current.none", "common.no"]
	for percent: int in PERCENTS:
		get_window().size = Vector2i(1920, 1080)
		await get_tree().process_frame
		UiScale.configure(1.0, percent, get_viewport().get_visible_rect().size)
		host = _host()
		var ui: GameUi = host
		var spec: ItemMenuSpec = _bag(labels)
		var task: Callable = func() -> void: await ui.choose(spec)
		task.call()
		await wait_process_frames(4)
		var bag: ItemBagView = host.item_bag
		var clip: Control = bag.find_child("CardsClip", true, false) as Control
		assert_not_null(clip, "有卡格裁切区")
		for card: Button in bag._cards:
			var caption: Label = card.get_parent().get_node(^"Caption") as Label
			var tag: String = "%d%% %s" % [percent, caption.text]
			assert_true(caption.text.ends_with(" ×1"), "%s：数量完整" % tag)
			var font: Font = caption.get_theme_font(&"font")
			var size: int = caption.get_theme_font_size(&"font_size")
			var width: float = font.get_string_size(caption.text, 0, -1, size).x
			assert_lte(width, caption.size.x + 0.5, "%s：字宽不超过标签宽" % tag)
			if clip != null:
				var rect: Rect2 = caption.get_global_rect()
				assert_true(clip.get_global_rect().grow(0.5).encloses(rect), "%s：不越出裁切区" % tag)
		host.release_for_quit()
		await wait_process_frames(2)


func _action() -> ItemMenuSpec:
	var spec: ItemMenuSpec = ItemMenuSpec.new()
	spec.id = &"item.action"
	spec.options = [
		MenuOption.make(0, TextRef.ui("common.yes")), MenuOption.make(1, TextRef.ui("common.no"))
	]
	spec.title = TextRef.ui("common.yes")
	spec.fields = [
		{
			"label": TextRef.ui("item.description"),
			"value": TextRef.ui("item.description_unverified")
		}
	]
	return spec


## 动作栏开着时改倍率（100→125、150→100），纸框按新倍率重排：动作钮在纸框里，纸框宽随倍率变。
func test_action_bar_relayouts_on_scale_change() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	var froms: Array[int] = [100, 150]
	var tos: Array[int] = [125, 100]
	for at: int in froms.size():
		UiScale.configure(1.0, froms[at], viewport)
		host = _host()
		var ui: GameUi = host
		var pick: ItemMenuSpec = _bag(["common.yes", "common.no"])
		var first: Callable = func() -> void: await ui.choose(pick)
		first.call()
		await wait_process_frames(3)
		await RealInput.press(self, host.item_bag._cards[0])
		await wait_process_frames(1)
		var action: ItemMenuSpec = _action()
		var second: Callable = func() -> void: await ui.choose(action)
		second.call()
		await wait_process_frames(3)
		var bag: ItemBagView = host.item_bag
		var before: float = (bag.get_node(^"Paper") as Control).size.x
		var tag: String = "%d%%→%d%%" % [froms[at], tos[at]]
		# 设置画面盖过：随身物先藏起，改完倍率回来再显示（实机经齿轮“画面”改缩放）。
		bag.hide()
		UiScale.configure(1.0, tos[at], viewport)
		UiScale.announce()
		bag.show()
		await wait_process_frames(3)
		var paper: Control = bag.get_node(^"Paper") as Control
		var expected: float = ItemBagView.PANEL.size.x * UiScale.factor / 1.5
		assert_almost_eq(paper.size.x, expected, 1.0, "%s：纸框按新倍率（重排前 %.0f）" % [tag, before])
		var paper_rect: Rect2 = paper.get_global_rect().grow(1.0)
		for name: String in ["Action_0", "Action_1"]:
			var button: Control = bag.find_child(name, true, false) as Control
			assert_not_null(button, "%s：动作栏仍在 %s" % [tag, name])
			if button != null:
				assert_true(
					paper_rect.encloses(button.get_global_rect()), "%s：%s 在纸框里" % [tag, name]
				)
		assert_eq(bag._slot, 0, "%s：改倍率不换当前道具" % tag)
		assert_eq(bag._cards[1].focus_mode, Control.FOCUS_NONE, "%s：键盘仍停在动作栏" % tag)
		assert_false(bag._cards[1].disabled, "%s：其他道具仍可点选" % tag)
		host.release_for_quit()
		await wait_process_frames(2)


## RC25 实拍 150%：命令列快照按倍率向左长，随身物纸框右缘压住它的图标；纸框右缘要停在快照左侧。
func test_bag_clears_port_column() -> void:
	get_window().size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var viewport: Vector2 = get_viewport().get_visible_rect().size
	for percent: int in PERCENTS:
		UiScale.configure(1.0, percent, viewport)
		host = _host()
		# 实机挡着的是 HUD 命令列（按分组找）；125% 档换成子菜单快照，两种来源都要让。
		var ghost: Control = Control.new()
		if percent == 125:
			ghost.name = HdNumberGhost.PORT_NAME
			host._panel.get_parent().add_child(ghost)
		else:
			ghost.add_to_group(GameHud.COMMAND_GROUP)
			add_child_autofree(ghost)
		var k: float = UiScale.factor / 1.5
		# 实机 150% 命令列左缘约在 1405（设计 1576 按倍率左移）。
		ghost.global_position = Vector2(1576.0 - 171.0 * (k - 0.6667) * 3.0, 350.0 * k)
		ghost.size = Vector2(300, 400)
		var ui: GameUi = host
		var spec: ItemMenuSpec = _bag(["common.yes", "common.no"])
		var task: Callable = func() -> void: await ui.choose(spec)
		task.call()
		await wait_process_frames(4)
		var paper: Control = host.item_bag.get_node(^"Paper") as Control
		var rect: Rect2 = paper.get_global_rect()  # 已含整屏缩放
		var tag: String = "%d%%" % percent
		assert_lte(rect.end.x, ghost.global_position.x + 0.5, "%s：纸框不压命令列 %s" % [tag, rect])
		assert_true(DisplayLayout.safe_rect(viewport).grow(0.5).encloses(rect), "%s：纸框在屏内" % tag)
		host.release_for_quit()
		await wait_process_frames(2)
