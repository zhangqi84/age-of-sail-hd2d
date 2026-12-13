# A2 海上确认卡的摆放（定稿帧 14、17、20；主导 2026-11-16）：海上的纯问句卡用小卡，贴着它问的东西放——
# 靠港卡在港口锚标右下，登陆卡在旗舰旁，面板里点出的卡（赠礼、掠夺、出航）在面板上方；
# 不压港名牌、锚标、“靠港”钮和自己的船，几个方位都放不下才退回居中。只读视图位置，不动规则层。
class_name SeaConfirmPlace
extends RefCounted

const GAP: float = 18.0
## 一格在屏幕上占多大不好直接量，取相邻格中心的间距。
const SHIP_CELLS: float = 0.8
const MARK_CELLS: float = 0.8
## 常驻栏占的角（1920 设计值）：左上资源条与菜单钮、左下舰队栏。卡片不压它们。
const TOP_BAR: Vector2 = Vector2(1130, 150)
const FLEET_BAR: Vector2 = Vector2(HdFleetBar.WIDTH + 32.0, HdFleetBar.HEIGHT + 24.0)
## 贴着目标放不下时，离远一点再试。
const REACH: Array[float] = [1.0, 4.0, 8.0]
## 靠港的问句（原文与卡片版）；登陆问句贴着旗舰放。
const DOCK_ASKS: Array[StringName] = [&"ui:voyage.enter_port", &"ui:sea.dock.ask"]
const NEAR_SHIP_ASKS: Array[StringName] = [&"ui:sea.land.ask", &"ui:sea.land.ask_wild"]

var coordinator: GameUiCoordinator


func _init(owner: GameUiCoordinator) -> void:
	coordinator = owner


func install(card: ConfirmCardView) -> void:
	card.compact_for = compact
	card.place_for = place


## 海上（HD-2D 海面在场）的纯问句卡用小卡。
func compact(_spec: ConfirmCardSpec) -> bool:
	return _sea() != null


## 卡左上角；overhang 是蜡封伸出卡顶的高度。放不下或不在海上返回 null（居中）。
func place(spec: ConfirmCardSpec, size: Vector2, overhang: float) -> Variant:
	var sea: Hd2dSeaView = _sea()
	if sea == null or spec.ask == null:
		return null
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(sea.get_viewport().get_visible_rect().size)
	var state: GameState = coordinator.session.ctx.state
	var hero: Vector2i = NpcRules.position(state.player_fleet())
	var cell: float = sea.cell_screen_position(hero + Vector2i.RIGHT).distance_to(
		sea.cell_screen_position(hero)
	)
	var ship: Rect2 = _around(sea.cell_screen_position(hero), cell * SHIP_CELLS)
	var landing: SeaLandingView = coordinator.ui.sea_landing
	if landing.visible and landing.panel.visible:
		var box: Rect2 = landing.panel.get_global_rect()
		var top: float = box.position.y - SeaLandingView.TITLE_HEIGHT * k * 0.5
		# “友好度 +5”纸签浮在面板上沿，卡片再让上去。
		if is_instance_valid(landing.gain) and landing.gain.visible:
			top = minf(top, landing.gain.get_global_rect().position.y)
		return _above(box, top - GAP * k - size.y, size, overhang, safe, ship)
	var avoid: Array[Rect2] = [
		ship,
		Rect2(safe.position, TOP_BAR * k),
		Rect2(Vector2(safe.position.x, safe.end.y - FLEET_BAR.y * k), FLEET_BAR * k),
	]
	var target: Rect2 = ship
	if spec.ask.id in DOCK_ASKS:
		var port: PortDef = coordinator.session.ctx.data.port(state.world.current_port_id)
		if port != null:
			target = _around(
				sea.cell_screen_position(Vector2i(port.world_x, port.world_y)), cell * MARK_CELLS
			)
			avoid.append(target)
		var plate: Control = null
		if sea.port_labels != null:
			plate = sea.port_labels.plates.get(state.world.current_port_id, null)
		if plate != null and plate.visible:
			var name_box: Rect2 = Rect2(plate.position, plate.size)
			# 名牌右边紧挨着“靠港”钮，一并让开。
			name_box.size.x += (Hd2dSeaWayfinding.DOCK_BUTTON.x + SeaQuickLink.DOCK_GAP) * k
			avoid.append(name_box)
	elif spec.ask.id not in NEAR_SHIP_ASKS:
		return null
	for reach: float in REACH:
		var at: Variant = _beside(target, size, overhang, safe, avoid, GAP * k * reach)
		if at != null:
			return at
	return null


## 目标四角与四边依次试（右下起，照定稿帧 14），取第一个在屏内又谁都不压的。
static func _beside(
	target: Rect2, size: Vector2, overhang: float, safe: Rect2, avoid: Array[Rect2], gap: float
) -> Variant:
	var right: float = target.end.x + gap
	var left: float = target.position.x - gap - size.x
	var below: float = target.end.y + gap + overhang
	var above: float = target.position.y - gap - size.y
	var middle_x: float = target.get_center().x - size.x * 0.5
	var middle_y: float = target.get_center().y - size.y * 0.5
	var tries: Array[Vector2] = [
		Vector2(right, below),
		Vector2(right, middle_y),
		Vector2(right, above),
		Vector2(left, below),
		Vector2(left, middle_y),
		Vector2(left, above),
		Vector2(middle_x, below),
		Vector2(middle_x, above),
	]
	for at: Vector2 in tries:
		# 蜡封伸出卡顶，一并算进占位。
		var box: Rect2 = Rect2(at - Vector2(0, overhang), size + Vector2(0, overhang))
		if not safe.encloses(box):
			continue
		var clear: bool = true
		for other: Rect2 in avoid:
			clear = clear and not box.intersects(other)
		if clear:
			return at
	return null


## 面板上方：先对齐面板中线，压到旗舰就改靠面板右沿、左沿；都压就还是居中线。
static func _above(
	panel: Rect2, y: float, size: Vector2, overhang: float, safe: Rect2, ship: Rect2
) -> Vector2:
	var middle: float = panel.get_center().x - size.x * 0.5
	for x: float in [middle, panel.end.x - size.x, panel.position.x]:
		var at: Vector2 = _clamp(Vector2(x, y), size, overhang, safe)
		if not Rect2(at - Vector2(0, overhang), size + Vector2(0, overhang)).intersects(ship):
			return at
	return _clamp(Vector2(middle, y), size, overhang, safe)


static func _clamp(at: Vector2, size: Vector2, overhang: float, safe: Rect2) -> Vector2:
	return Vector2(
		clampf(at.x, safe.position.x, maxf(safe.position.x, safe.end.x - size.x)),
		clampf(at.y, safe.position.y + overhang, maxf(safe.position.y, safe.end.y - size.y))
	)


static func _around(center: Vector2, half: float) -> Rect2:
	return Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)


func _sea() -> Hd2dSeaView:
	if coordinator == null or coordinator.session == null:
		return null
	return coordinator.view as Hd2dSeaView
