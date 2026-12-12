# L2 落点规则 B（用户 10-26 选定）：设施里打开数量输入时，刚才的菜单留在原位（当时画面的静态快照，
# 选中条照旧），数量面板紧贴它的右侧、顶边对齐。只改表现，作答仍由数量面板负责。
# A2 城市 09、12、16：港内子菜单作答时同样拍下留在原位（根层命令列左侧），接着打开的表格、配给、存档面板
# 贴它左侧、底边对齐；下一个是一般子菜单、或离开港内时撤掉。快照只在面板显示时显示。
class_name HdNumberGhost
extends RefCounted

const NAME: String = "HdMenuGhost"
const PORT_NAME: String = "HdPortMenuGhost"
## 撤掉后等着释放的快照改用的名字（RC-375）。
const GONE: String = "HdGhostGone"
const GAP: float = 16.0
## A3 船-05：暂存的根菜单快照（中间经过单件画面、选材后，议价卡与开价卡仍贴在根菜单右侧，定稿帧 23、24）。
const STASH: StringName = &"root_ghost_stash"
## 选完仍要回看根菜单的中间子菜单（会-07：根菜单“国家情报”→ 国家名单 → 付费 → 卡，定稿帧 07 卡旁是根菜单）：
## 经过这些菜单时留着根菜单快照，选它们也不另拍。
const THROUGH_ROOT: Array[StringName] = [&"guild.country"]


## 设施菜单作答时调用（面板收起之前）：拍下菜单面板留在原位。真实流程是“选项 → 店员台词 → 数量输入”，
## 等到建数量输入时菜单早已收起，所以在作答这一刻拍。
static func capture(ui: GameUi) -> void:
	if _port_menu(ui) or SeaSubPanel.root_open(ui):
		_remember_choice(ui)
		_capture_port(ui)
		return
	if (
		# 无头运行没有画面可取（取视口图会报 texture 为空）。
		DisplayServer.get_name() == "headless"
		or ui._kind != &"menu"
		or not ui.active
		or not is_instance_valid(ui.facility_view)
		or not ui.facility_view.visible
		or not ui._panel.visible
	):
		return
	if ui.menu_id in THROUGH_ROOT and _root_like_ghost(ui):
		return
	var rect: Rect2 = ui._panel.get_global_rect()
	var image: Image = ui.get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	var region: Rect2i = Rect2i(rect).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if not region.has_area():
		return
	# 只有拍到新菜单才替换旧快照；确认框作答不清掉它（交易所：商品 → 价格确认 → 议价数量）。
	release(ui)
	_drop_stash(ui)
	var ghost: TextureRect = TextureRect.new()
	ghost.name = NAME
	ghost.texture = ImageTexture.create_from_image(image.get_region(region))
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.position = Vector2(region.position)
	ghost.size = Vector2(region.size)
	_follow_scale(ghost)
	# A3 ⑥ 王-05（定稿帧 03）：晋见菜单选“势力状况”后菜单停在原位，势力板摆在它右侧。
	ghost.set_meta(&"root_like", FacilityChrome.is_root(ui))
	ui.facility_view.add_child(ghost)
	back_hit(ui, ghost)
	_follow_facility(ui, ghost)


## RC-354（主导 11-22）：快照里菜单末行（“离开”／“退下”）照旧画着，叠透明热区，点了等同右键返回。
## 在收起菜单面板之前调用（要量末行位置）；ghost 已按面板位置摆好。
static func back_hit(ui: GameUi, ghost: Control) -> Control:
	var last: Control = _last_row(ui)
	if last == null:
		return null
	var at: Rect2 = last.get_global_rect()
	var row: Rect2 = Rect2(at.position - ghost.global_position, at.size)
	return BackClick.overlay(ghost, row, true)


## 菜单末行（可见的最后一个按钮）；没有返回 null。
static func _last_row(ui: GameUi) -> Control:
	if not is_instance_valid(ui._list):
		return null
	for index: int in range(ui._list.get_child_count() - 1, -1, -1):
		var row: Button = ui._list.get_child(index) as Button
		if row != null and row.visible:
			return row
	return null


## 离开设施（设施画面收起）时一并撤掉，下次进店不会闪出旧快照。
static func _follow_facility(ui: GameUi, ghost: TextureRect) -> void:
	ghost.visibility_changed.connect(
		func() -> void:
			if not ghost.is_visible_in_tree() and not ghost.get_meta(&"stashed", false):
				release(ui)
				_drop_stash(ui)
	)


## 快照是拍下的像素：窗口改尺寸（界面倍率变了）时按新旧倍率等比缩放位置与大小，不然会停在旧尺寸
## （A3 码-03：1280 档拍下的命令列在 1920 档只剩一半大）。快照撤掉时退订。
static func _follow_scale(ghost: TextureRect) -> void:
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_SCALE
	ghost.set_meta(&"ui_factor", UiScale.factor)
	var rescale: Callable = func() -> void:
		if not is_instance_valid(ghost):
			return
		var before: float = ghost.get_meta(&"ui_factor", UiScale.factor)
		if before <= 0.0 or is_equal_approx(before, UiScale.factor):
			return
		var ratio: float = UiScale.factor / before
		ghost.position *= ratio
		ghost.size *= ratio
		ghost.set_meta(&"ui_factor", UiScale.factor)
	UiScale.listen(rescale)
	ghost.tree_exiting.connect(func() -> void: UiScale.unlisten(rescale))


## 建下一个输入前调用：下一个是数量输入或中间的是/否确认时留着快照，否则撤掉。
static func keep_for(ui: GameUi, next_kind: StringName) -> void:
	HdNumberInput.restore(ui)
	# A3 ③ 名单（&"pick"）也贴在命令列快照右侧，留着它。
	# A3 ⑥ 王-05、④ 会-07（主导 11-16）：根菜单（含晋见菜单）作答后，势力板与子面板区信息卡陪着它的快照，
	# 菜单停在原位、选中条照旧（定稿帧 03、07）。
	var keep: bool = next_kind in [&"number", &"confirm", &"pick"]
	if next_kind == &"menu" and ui.info_dossier.keeps_ghost and _root_like_ghost(ui):
		keep = true
	if not keep:
		_release_facility(ui)
	# 港内快照要等下一个菜单建好才知道是叶子面板还是一般子菜单（HdMenuLayout.fit 撤）。
	if next_kind not in [&"menu", &"number", &"confirm", &"pick"]:
		release_port(ui)


## 这个菜单出现时命令列快照留着（势力板、子面板区信息卡）。
static func beside_menu(menu: MenuSpec) -> bool:
	if menu is PowerBoardSpec or menu.id in THROUGH_ROOT:
		return true
	var card: InfoCardSpec = menu as InfoCardSpec
	return card != null and card.placement == InfoCardSpec.PLACE_PANEL


static func _root_like_ghost(ui: GameUi) -> bool:
	if not is_instance_valid(ui.facility_view):
		return false
	var ghost: Node = ui.facility_view.get_node_or_null(NAME)
	return ghost != null and ghost.get_meta(&"root_like", false)


static func release(ui: GameUi) -> void:
	release_port(ui)
	_release_facility(ui)


static func _release_facility(ui: GameUi) -> void:
	if not is_instance_valid(ui.facility_view):
		return
	var ghost: Node = ui.facility_view.get_node_or_null(NAME)
	if ghost != null and ghost.get_meta(&"root_like", false):
		# A3 船-05：根菜单快照撤掉前暂存，议价卡、开价卡回到子面板区时放回（restore_root）。
		# 不移出节点树（移出后没人释放，退出时贴图泄漏）：改名隐藏，随设施画面一起释放。
		_drop_stash(ui)
		ghost.set_meta(&"stashed", true)
		ghost.name = String(STASH)
		(ghost as CanvasItem).hide()
		ui.facility_view.set_meta(STASH, ghost)
		return
	if ghost != null:
		_discard(ghost)


## RC-375：撤快照不当场移出节点树。设施画面收起时引擎正在给它的子节点发显隐通知，这时 remove_child 会报错、
## 快照也移不走。改名（按名字就找不到了）、隐藏，帧末释放。
static func _discard(ghost: Node) -> void:
	ghost.name = GONE
	(ghost as CanvasItem).hide()
	ghost.queue_free()


## 有快照时数量面板放在它右侧（顶边对齐，不出安全区）；没有时位置不变。
static func beside(ui: GameUi, position: Vector2) -> Vector2:
	var ghost: Control = ui.facility_view.get_node_or_null(NAME) as Control
	if ghost == null:
		return position
	var safe: Rect2 = DisplayLayout.safe_rect(ui.get_viewport().get_visible_rect().size)
	var x: float = ghost.position.x + ghost.size.x + UiScale.px(GAP)
	return Vector2(minf(x, safe.end.x - ui._panel.size.x), ghost.position.y)


## 港内（右下命令列左侧）的一般子菜单：拍它留在原位。
static func _port_menu(ui: GameUi) -> bool:
	return (
		HdMenuLayout.bottom_align
		and ui._kind == &"menu"
		and ui.menu_id in HdSubPanel.ROOTS
		and ui.active
		and ui._panel.visible
		and not is_instance_valid(ui._table_panel)
		and not is_instance_valid(ui._slot_list)
		and not (is_instance_valid(ui.facility_view) and ui.facility_view.visible)
	)


static func _capture_port(ui: GameUi) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rect: Rect2 = ui._panel.get_global_rect()
	if is_instance_valid(ui._title) and ui._title.is_visible_in_tree():
		# 卷轴标题压在面板顶边上方，一起拍。
		rect = rect.merge(ui._title.get_global_rect())
	var image: Image = ui.get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	var region: Rect2i = Rect2i(rect).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if not region.has_area():
		return
	release_port(ui)
	var host: Node = ui._panel.get_parent()
	var ghost: TextureRect = TextureRect.new()
	ghost.name = PORT_NAME
	ghost.texture = ImageTexture.create_from_image(image.get_region(region))
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.position = Vector2(region.position)
	ghost.size = Vector2(region.size)
	ghost.hide()
	host.add_child(ghost)
	host.move_child(ghost, ui._panel.get_index())
	# 只陪着面板显示：面板收起（作答、整个菜单关掉）时快照也收起。
	var follow: Callable = func() -> void:
		if is_instance_valid(ghost) and not ghost.is_queued_for_deletion():
			# 海上只陪委任港名单（RC-337）：根层面板自己在场时不用快照。
			ghost.visible = (
				ui._panel.visible
				and (
					HdMenuLayout.bottom_align
					or (SeaSubPanel.wants(ui) and ui.menu_id in SeaSubPanel.LEAVES)
				)
			)
	ui._panel.visibility_changed.connect(follow)
	ghost.tree_exiting.connect(
		func() -> void:
			if ui._panel.visibility_changed.is_connected(follow):
				ui._panel.visibility_changed.disconnect(follow)
	)


static func port_ghost(ui: GameUi) -> Control:
	if not is_instance_valid(ui._panel) or ui._panel.get_parent() == null:
		return null
	return ui._panel.get_parent().get_node_or_null(PORT_NAME) as Control


static func release_port(ui: GameUi) -> void:
	var ghost: Node = port_ghost(ui)
	# RC-291 复测：设施把菜单面板挪到自己名下后，按面板父节点找不到旧快照；在整个界面里找。
	if ghost == null:
		ghost = ui.find_child(PORT_NAME, true, false)
	if ghost != null:
		_discard(ghost)


## 港内叶子面板（表格、配给、存档）贴子菜单快照左侧、底边对齐；没有快照时返回 rect 原样。
static func port_beside(ui: GameUi, rect: Rect2, safe: Rect2) -> Rect2:
	var ghost: Control = port_ghost(ui)
	if ghost == null or not HdMenuLayout.bottom_align:
		return rect
	var gap: float = UiScale.px(GAP)
	rect.position.x = maxf(safe.position.x, ghost.position.x - gap - rect.size.x)
	rect.position.y = maxf(safe.position.y, ghost.position.y + ghost.size.y - rect.size.y)
	return rect


## 港内根层子菜单作答时记下所选项的文字（如“储存档案”），接着打开的叶子面板卷轴写它（A2 城市 16）。
static func _remember_choice(ui: GameUi) -> void:
	HdSubPanel.leaf_title = ""
	var focus: Control = ui.get_viewport().gui_get_focus_owner()
	for button: Button in ui._buttons:
		if button == focus:
			HdSubPanel.leaf_title = button.text
			return


## A3 船-05：快照已撤、暂存着根菜单快照时放回原位（同一张图，选中条照旧停在进入时的命令上）。
static func restore_root(ui: GameUi) -> void:
	var view: FacilityView = ui.facility_view
	if not is_instance_valid(view) or not view.visible or view.get_node_or_null(NAME) != null:
		return
	if not view.has_meta(STASH):
		return
	var stored: Variant = view.get_meta(STASH)
	view.remove_meta(STASH)
	if stored is TextureRect and is_instance_valid(stored):
		var ghost: TextureRect = stored
		ghost.name = NAME
		ghost.show()
		ghost.set_meta(&"stashed", false)


## 丢掉暂存的根菜单快照（拍到新菜单、离开设施时），节点一并释放。
static func _drop_stash(ui: GameUi) -> void:
	var view: FacilityView = ui.facility_view
	if not is_instance_valid(view) or not view.has_meta(STASH):
		return
	var stored: Variant = view.get_meta(STASH)
	view.remove_meta(STASH)
	if stored is Node and is_instance_valid(stored):
		var node: Node = stored
		node.queue_free()
