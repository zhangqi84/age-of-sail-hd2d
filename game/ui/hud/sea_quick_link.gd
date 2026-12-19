# 验收：无（A2 海上 08、09、10、12、14 定稿帧：快捷环、目标船圈、侦察范围框、“靠港”小钮的接线）
# 登陆选点（帧 15）的锚标也从这里接。
# 把界面件接到海上视图的指引层（Hd2dSeaWayfinding，线 1）：
#   点他国船 → 快捷环 → 航行输入 fleet_command（SeaQuickFlow，跳过名单）；
#   鼠标停在港名牌上 → “点击驶往 …”纸签（定稿帧 03，不接输入）；
#   遭遇卡显示／收起 → 目标船圈（来袭红圈）；侦察选格 → 范围框；旗舰邻格有已知港 → 港名牌旁“靠港”小钮。
# 指引层没挂（经典视图、开关关着）时什么都不做，原有菜单路径不受影响。
class_name SeaQuickLink
extends Node

const DOCK_FONT: int = 26
const DOCK_GAP: float = 8.0
## 港名牌下沿到锚标下沿的高度（1920 像素）。
const PORT_MARK: float = 76.0
## 纸签离名牌的间距：让开粗金框（外扩 10）再留 8。
const TIP_GAP: float = 18.0
const LAYER: int = 9
const REFUSED: int = 441
const TOAST_SECONDS: float = 1.8

var coordinator: GameUiCoordinator
var ring: HdQuickRing = HdQuickRing.new()
var dock: Button = Button.new()
var land: Button
var _way: Hd2dSeaWayfinding
var _ports: Array[PortDef] = []
var _dock_cell: Vector2i = Vector2i(-9999, -9999)
var _dock_port: int = -1
var _land_site: int = -1
## 登陆选点进行中；最近一次输入是不是键盘或手柄；最近一次点在屏幕哪里。
var _landing: bool = false
var _keys: bool = false
var _pointer: Vector2 = Vector2(-1.0e6, -1.0e6)
## 纸签的挂点：铺满画布层、不接鼠标。
var _board: Control = Control.new()
var _toast: PanelContainer
## 港名牌旁的“点击驶往 …”纸签与它的文字、倍率（变了重建）。
var _tip: PanelContainer
var _tip_key: Array = []
## 海上确认卡的小卡尺寸与贴目标摆放（SeaConfirmPlace）；留着引用，卡片的回调才一直有效。
var _cards: SeaConfirmPlace


## 挂到协调器下。
static func attach(owner: GameUiCoordinator) -> SeaQuickLink:
	var link: SeaQuickLink = SeaQuickLink.new()
	link.name = "SeaQuickLink"
	link.coordinator = owner
	owner.add_child(link)
	return link


func _ready() -> void:
	# 自带一层画布（HUD 之下、海面指引之上）：两件从一开始就在树里，随本节点一起释放。
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "QuickLayer"
	layer.layer = LAYER
	add_child(layer)
	_board.name = "Board"
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_board)
	layer.add_child(dock)
	land = Button.new()
	layer.add_child(land)
	layer.add_child(ring)
	dock.name = "DockButton"
	dock.focus_mode = Control.FOCUS_NONE
	dock.hide()
	dock.pressed.connect(_dock_pressed)
	land.name = "LandButton"
	land.focus_mode = Control.FOCUS_NONE
	land.hide()
	land.pressed.connect(_land_pressed)
	ring.chosen.connect(_chosen)
	ring.closed.connect(_ring_closed)
	var encounter: SeaEncounterView = coordinator.ui.sea_encounter
	encounter.target_shown.connect(_target_shown)
	encounter.target_hidden.connect(_target_hidden)
	_cards = SeaConfirmPlace.new(coordinator)
	_cards.install(coordinator.ui.confirm_card)


func _process(_delta: float) -> void:
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(coordinator.view)
	if way != _way:
		_bind(way)
	if _way == null:
		dock.hide()
		if land != null:
			land.hide()
		_place_tip()
		return
	# 海战、单挑盖在海上视图上时，指引层（目的地弧线、港名牌、船圈）一起收起，不浮在战斗画面上（RC-339）。
	_way.overlay.visible = not _fighting()
	if _landing and not _keys:
		# 用鼠标选登陆点时不显示键盘的选格光标（它从选格窗一角起步，看着像画错了）。
		var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
		if sea != null and sea.markers != null:
			sea.markers.hide_cursor()
	_way.listed_port = listed_port(coordinator.ui)
	_way.quick_pick = _idle()
	if not _way.quick_pick and ring.visible:
		ring.close()
	_place_dock()
	_place_land()
	_place_tip()


## 委任目的港列表当前行（焦点行，鼠标悬停的行优先）的港口 id；不在这张列表里为 -1。
## 地图上对应港名牌随之加金框（定稿帧 06）。
static func listed_port(ui: GameUi) -> int:
	if ui == null or not ui.active or ui.menu_id not in SeaSubPanel.LEAVES:
		return -1
	var found: int = -1
	var mouse: Vector2 = ui.get_viewport().get_mouse_position()
	for button: Button in ui._buttons:
		if not is_instance_valid(button) or not button.has_meta(&"option"):
			continue
		var option: MenuOption = button.get_meta(&"option")
		if button.is_visible_in_tree() and button.get_global_rect().has_point(mouse):
			return option.value
		if button.has_focus():
			found = option.value
	return found


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		_keys = false
		var mouse: InputEventMouse = event
		_pointer = mouse.position
	elif event is InputEventKey or event is InputEventJoypadButton:
		_keys = true


## 海上选格开始（MapPickSpec.id）与结束（空串）：转给 HUD，底边提示条跟着亮、收。
func pick_cue(id: StringName) -> void:
	if coordinator.hud != null:
		coordinator.hud.set_sea_pick(id)


## “从那无法登陆。”（world.message 441）在海上视图里改成点选处的小纸签加红叉，不进对白框。
func toast(ref: TextRef) -> bool:
	if _way == null or ref == null or ref.id != &"ui:world.message" or ref.args.is_empty():
		return false
	var code: Variant = ref.args[0]
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	if not code is int or code != REFUSED or sea == null or HdMenuLayout.art == null:
		return false
	var at: Vector2 = _pointer
	if _keys or at.x < -1.0e5 or at == Vector2.ZERO:
		var spot: Dictionary = _way.project(sea.player.position)
		at = spot["point"]
	else:
		Hd2dCityClick.mark_refused(sea.stage, at)
	if is_instance_valid(_toast):
		_toast.queue_free()
	var k: float = UiScale.factor / 1.5
	var text: String = UiSkinHd.tighten(coordinator.ui.label(ref))
	_toast = HdWidgets.tag(_board, HdMenuLayout.art, text, &"paper", k)
	_toast.name = "LandingRefused"
	_toast.reset_size()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var corner: Vector2 = at + Vector2(-_toast.size.x * 0.5, 28 * k)
	_toast.position = corner.clamp(safe.position, safe.end - _toast.size)
	# 到时自己收：补间挂在提示本身，提示先被换掉或随界面释放时补间一起没了，不会再回调。
	# 不用 SceneTree 计时器加 lambda 捕获节点：节点先释放时引擎在调用前报
	# “Lambda capture at index 0 was freed”，is_instance_valid 拦不住（结局过场用例偶发失败的来源）。
	var expire: Tween = _toast.create_tween()
	expire.tween_interval(TOAST_SECONDS)
	expire.tween_callback(_toast.queue_free)
	return true


## 规则层事件：侦察选格范围（SeaEncounterCue.SCOUT_WINDOW）、登陆点锚标（SeaLandingCue.POINTS）。
func on_event(event: GameEvent) -> void:
	if _way == null:
		return
	if event.type == SeaLandingCue.POINTS:
		var rows: Array = event.data.get("cells", [])
		_landing_points(rows)
		return
	if event.type != SeaEncounterCue.SCOUT_WINDOW:
		return
	var size: int = event.data.get("size", 0)
	if size <= 0:
		_way.hide_scout_window()
		return
	var x: int = event.data.get("x", 0)
	var y: int = event.data.get("y", 0)
	_way.show_scout_window(Vector2i(x, y), size)


## 能登陆的邻点画锚标（空为收起）；点锚标就是点那一格，仍由海上视图的选格接。
func _landing_points(rows: Array) -> void:
	var cells: Dictionary[Vector2i, bool] = {}
	for row: Array in rows:
		var x: int = row[0]
		var y: int = row[1]
		cells[Vector2i(x, y)] = true
	_landing = not cells.is_empty()
	if cells.is_empty():
		_way.hide_landing()
	else:
		_way.show_landing(cells)


func _bind(way: Hd2dSeaWayfinding) -> void:
	if is_instance_valid(_way) and _way.fleet_clicked.is_connected(_fleet_clicked):
		_way.fleet_clicked.disconnect(_fleet_clicked)
	_way = way
	ring.close()
	_dock_cell = Vector2i(-9999, -9999)
	if _way != null:
		_way.fleet_clicked.connect(_fleet_clicked)
		_way.landing_picked.connect(_landing_picked)


## 在海上自由航行、没有菜单与对白、不在选格、不在海战单挑里：这时点船才出环、“靠港”钮才可点。
## 不看“正在等输入”——那只是每步之间的一瞬（动作经 TravelInput.queue_command 排队）。
func _idle() -> bool:
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	return (
		sea != null
		and sea.controls != null
		and not sea.controls.paused
		and not sea.controls.is_map_mode()
		and not coordinator.ui.active
		and not coordinator.text_box.active
		and not _fighting()
	)


## 海战或单挑在场上：这时点船不出海上快捷环、“靠港”钮不显示（RC-339、RC-341）。
func _fighting() -> bool:
	var host: CombatViewHost = coordinator.combat_host
	return host != null and host.in_combat()


func _fleet_clicked(uid: int, point: Vector2) -> void:
	var session: GameSession = coordinator.session
	if session == null or not _idle():
		return
	var state: GameState = session.ctx.state
	var label: Callable = coordinator.ui.label
	var map: WorldMapDef = session.ctx.data.world_map()
	var entries: Array = []
	for kind: int in 3:
		var caption: String = label.call(InformationText.menu(CommandMenuFlow.TEXT[kind]))
		if (
			kind == SeaQuickFlow.Kind.SCOUT
			and state.fleet(uid) != null
			and SeaQuickFlow.docked(state.fleet(uid), map)
		):
			caption = label.call(TextRef.ui("sea.quick.moored", [caption]))
		var why: StringName = SeaQuickFlow.blocked(state, uid, kind as SeaQuickFlow.Kind, map)
		var reason: String = ""
		if why != &"":
			reason = label.call(TextRef.ui("sea.quick." + String(why)))
		entries.append([UiSkinHd.tighten(caption), reason, why])
	var art: ArtResolver = HdMenuLayout.art
	if art == null:
		return
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var anchor: Vector2 = point
	_way.show_target_ring(uid)
	_way._process(0.0)
	if _way.overlay.ring.has_area():
		anchor = _way.overlay.ring.get_center()
	ring.open(uid, anchor, entries, art, UiScale.factor / 1.5, safe, _ring_blocks())


## 快捷环别压住的：目标船圈、旗舰、各港名牌连同牌下的锚标。
func _ring_blocks() -> Array[Rect2]:
	var blocks: Array[Rect2] = []
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	if _way.overlay.ring.has_area():
		blocks.append(_way.overlay.ring)
	if sea == null or sea.stage == null:
		return blocks
	if sea.player != null and sea.player.visible:
		blocks.append(
			Hd2dSeaFleetPick.hit_rect(
				sea.stage.camera(), sea.player, sea.player.length_cells * sea.cell_size
			)
		)
	if sea.port_labels != null:
		for id: int in sea.port_labels.shown_ids():
			var plate: Control = sea.port_labels.plates[id]
			blocks.append(
				Rect2(plate.position, plate.size).grow_side(
					SIDE_BOTTOM, PORT_MARK * UiScale.factor / 1.5
				)
			)
	return blocks


func _landing_picked(cell: Vector2i) -> void:
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	if sea != null:
		sea.select_map_cell(cell)


func _chosen(kind: int, uid: int) -> void:
	_way.hide_target_ring()
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	if sea != null and _idle():
		var value: int = SeaQuickFlow.encode(uid, kind as SeaQuickFlow.Kind)
		sea.controls.queue_command(&"fleet_command", value)


func _ring_closed() -> void:
	if is_instance_valid(_way):
		_way.hide_target_ring()


func _target_shown(uid: int, hostile: bool) -> void:
	if is_instance_valid(_way):
		_way.show_target_ring(uid, hostile)


func _target_hidden() -> void:
	if is_instance_valid(_way):
		_way.hide_target_ring()


## 旗舰邻格的已知港（同靠港规则 ArrivalRules.PORT_NEIGHBORS）；位置变了才重算。
func _adjacent_port() -> int:
	var session: GameSession = coordinator.session
	var hero: Fleet = session.ctx.state.player_fleet() if session != null else null
	if hero == null:
		return -1
	var cell: Vector2i = NpcRules.position(hero)
	if cell == _dock_cell:
		return _dock_port
	_dock_cell = cell
	_dock_port = -1
	var data: GameData = session.ctx.data
	if _ports.is_empty():
		for identifier: int in data.ids(&"ports"):
			_ports.append(data.port(identifier))
	var known: Array[int] = []
	for location: PortLocation in session.ctx.state.port_locations:
		if location.known:
			known.append(location.id)
	for offset: Vector2i in ArrivalRules.PORT_NEIGHBORS:
		var port_id: int = ArrivalRules.port_at(cell + offset, data.world_map(), _ports, known)
		if port_id >= 0:
			_dock_port = port_id
			break
	return _dock_port


func _place_dock() -> void:
	var port_id: int = _adjacent_port() if _idle() and not ring.visible else -1
	var at: Dictionary = _way.dock_anchor(port_id) if port_id >= 0 else {}
	var shown: bool = at.get("visible", false)
	if not shown or HdMenuLayout.art == null:
		dock.hide()
		return
	var k: float = UiScale.factor / 1.5
	if not dock.visible:
		dock.text = UiSkinHd.tighten(coordinator.ui.label(TextRef.ui("sea.dock")))
		ParchmentSkin.button(dock, HdMenuLayout.art, "primary", TextFit.font_size(DOCK_FONT, k))
		dock.icon = UiSkinHd.icon_or_blank(HdMenuLayout.art, "sail.port_call")
		dock.add_theme_constant_override(&"icon_max_width", roundi(32 * k))
		dock.show()
	dock.size = Hd2dSeaWayfinding.DOCK_BUTTON * k
	var point: Vector2 = at["point"]
	var side: String = at.get("side", "right")
	var x: float = (
		point.x + DOCK_GAP * k if side == "right" else point.x - DOCK_GAP * k - dock.size.x
	)
	dock.position = Vector2(x, point.y - dock.size.y * 0.5)


func _dock_pressed() -> void:
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	if sea != null and _idle():
		sea.controls.queue_command(&"port_call", 0)


## 旗舰邻格的可见有效村落编号（PORT_NEIGHBORS，实时读取以立即响应刚发现的村落）；没有为 -1。
func _adjacent_village() -> int:
	var session: GameSession = coordinator.session
	var hero: Fleet = session.ctx.state.player_fleet() if session != null else null
	if hero == null:
		return -1
	return ArrivalRules.adjacent_visible_village(
		NpcRules.position(hero), session.ctx.state, session.ctx.data
	)


func _place_land() -> void:
	if land == null:
		return
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	var site_id: int = _adjacent_village() if _idle() and not ring.visible else -1
	_land_site = site_id
	var k: float = UiScale.factor / 1.5
	var at: Dictionary = (
		Hd2dSeaClick.village_anchor(sea, site_id, Hd2dSeaWayfinding.DOCK_BUTTON.x * k)
		if sea != null and site_id >= 0
		else {}
	)
	var shown: bool = at.get("visible", false)
	if not shown or HdMenuLayout.art == null:
		land.hide()
		return
	if not land.visible:
		land.text = UiSkinHd.tighten(coordinator.ui.label(TextRef.ui("menu.world.land")))
		ParchmentSkin.button(land, HdMenuLayout.art, "primary", TextFit.font_size(DOCK_FONT, k))
		land.icon = UiSkinHd.icon_or_blank(HdMenuLayout.art, "sail.landing")
		land.add_theme_constant_override(&"icon_max_width", roundi(32 * k))
		land.show()
	land.size = Hd2dSeaWayfinding.DOCK_BUTTON * k
	var point: Vector2 = at["point"]
	var side: String = at.get("side", "right")
	var x: float = (
		point.x + DOCK_GAP * k if side == "right" else point.x - DOCK_GAP * k - land.size.x
	)
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	land.position = Vector2(x, point.y - land.size.y * 0.5).clamp(
		safe.position, safe.end - land.size
	)


func _land_pressed() -> void:
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	var site_id: int = _adjacent_village()
	if sea != null and site_id >= 0 and _idle():
		sea.controls.queue_command(&"landing", site_id + 1)


## “点击驶往 …”纸签要写的港：鼠标停在名牌上、正在自由航行、没开快捷环、旁边没有“靠港”钮；没有为 -1。
func tip_port() -> int:
	if _way == null or _keys or ring.visible or not _idle():
		return -1
	var port_id: int = _way.hovered_port()
	return -1 if dock.visible and port_id == _dock_port else port_id


## 鼠标悬停中的可见村落（用于显示“点击驶往 村落”纸签；已相邻并显示“登陆”钮时不重复提示）。
func _tip_village() -> Dictionary:
	if _way == null or _keys or ring.visible or not _idle():
		return {}
	var sea: Hd2dSeaView = coordinator.view as Hd2dSeaView
	if sea == null:
		return {}
	var hit: Dictionary = Hd2dSeaClick.village_at(sea, _pointer, 4.0, true)
	if hit.is_empty():
		return {}
	return {} if land != null and land.visible and hit["id"] == _land_site else hit


func _place_tip() -> void:
	var port_id: int = tip_port()
	var village: Dictionary = _tip_village() if port_id < 0 else {}
	if (port_id < 0 and village.is_empty()) or HdMenuLayout.art == null:
		if is_instance_valid(_tip):
			_tip.hide()
		return
	var k: float = UiScale.factor / 1.5
	var target_name: String = (
		_port_name(coordinator.session.ctx.state, port_id)
		if port_id >= 0
		else coordinator.ui.label(TextRef.ui("menu.world.village"))
	)
	var text: String = coordinator.ui.label(TextRef.ui("sea.sail_to", [target_name]))
	var key: Array = [text, k]
	if not is_instance_valid(_tip) or key != _tip_key:
		_tip_key = key
		if is_instance_valid(_tip):
			_tip.queue_free()
		var icon: Texture2D = UiSkinHd.icon(HdMenuLayout.art, "info.ships")
		_tip = HdWidgets.tag(_board, HdMenuLayout.art, text, &"paper", k, icon)
		_tip.name = "SailToTip"
	_tip.show()
	_tip.reset_size()
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var box: Rect2 = _way.overlay.highlight if port_id >= 0 else village["rect"]
	_tip.position = tip_spot(box, _tip.size, safe, TIP_GAP * k)


## 纸签位置：名牌金框右侧、上下居中；右侧放不下换到左侧。
static func tip_spot(plate: Rect2, tip: Vector2, safe: Rect2, gap: float) -> Vector2:
	var x: float = plate.end.x + gap
	if x + tip.x > safe.end.x:
		x = plate.position.x - gap - tip.x
	return Vector2(x, plate.get_center().y - tip.y * 0.5).clamp(safe.position, safe.end - tip)


func _port_name(state: GameState, port_id: int) -> String:
	for location: PortLocation in state.port_locations:
		if location.id == port_id:
			if not location.custom_name.is_empty():
				return location.custom_name
			return coordinator.ui.label(TextRef.of(StringName(location.name_text_id)))
	return ""
