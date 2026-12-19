## 海战镜头只改变正交相机焦点。每次从规则视窗重新求解，避免累计偏移和干扰演出震屏。
class_name BattleFraming
extends RefCounted

const LIMIT: float = 4.5


static func apply(view: Hd2dBattleView) -> void:
	if view.board == null or view.board.stage == null or not view._shown_view.has_area():
		return
	var area: Rect2i = view._shown_view
	var middle: Vector2 = Vector2(area.position) + Vector2(area.size) * 0.5
	var framing: Dictionary = Hd2dSceneDesc.section(view._scene_desc, "framing")
	middle += Vector2(
		Hd2dSceneDesc.number(framing, "focus_x_cells", 0.0),
		Hd2dSceneDesc.number(framing, "focus_y_cells", 0.0)
	)
	# 北缘让出桅顶和朝北箭尖的余量，南缘保留原有舰栏偏移。
	if area.position.y == 0:
		middle.y = minf(middle.y, area.get_center().y)
	middle += Hd2dBattleView.land_bias(view._terrain_classes, area, framing)
	var base: Vector3 = Vector3(middle.x, 0.0, middle.y + 0.25) * view.cell_size
	view.board.stage.focus_on(base)
	if not is_instance_valid(view.hud) or not view.hud.is_inside_tree():
		return
	var actor: BattleUnit
	var target: BattleUnit
	for unit: BattleUnit in view.units:
		if unit.id() == view._selected_uid:
			actor = unit
		if view._pick != null and unit.position == view._cursor:
			target = unit
	var cell: Vector2i = view._preview if view._pick == null else view._cursor
	if cell.x < 0 and actor != null:
		cell = actor.position
	if not area.has_point(cell):
		return
	var point: Vector2 = view.cell_screen_position(cell)
	var dx: Vector2 = (view.cell_screen_position(cell + Vector2i(2, 0)) - point) * 0.5
	var dz: Vector2 = view.cell_screen_position(cell + Vector2i.DOWN) - point
	var basis: Transform2D = Transform2D(dx, dz, Vector2.ZERO)
	if is_zero_approx(basis.determinant()):
		return
	var scale: float = UiScale.factor / 1.5
	var half: Vector2 = Vector2(dx.length(), dz.length()) * 0.56
	var box: Rect2 = Rect2(point - half, half * 2.0)
	if view._pick == null and actor != null and view.unit_layer.has_unit(actor.id()):
		var actual: Rect2 = Hd2dBattleRetreat.ship_box(view, actor.id())
		actual.position += (
			point - Hd2dBattleRetreat._screen(view, view.unit_layer.unit_point(actor.id()))
		)
		box = box.merge(actual)
	elif target != null and view.unit_layer.has_unit(target.id()):
		box = Hd2dBattleRetreat.ship_box(view, target.id())
	box = box.grow(5.0 * scale)
	var safe: Rect2 = DisplayLayout.safe_rect(view.get_viewport().get_visible_rect().size)
	var targeting: bool = view._pick != null and view._pick.id == &"combat.attack"
	var panels: Array[Rect2] = view.hud.focus_keepouts(targeting)
	for index: int in panels.size():
		panels[index] = panels[index].grow(2.0)
	var delta: Vector2 = Vector2.INF
	# 选格不搬动旗舰的船框。离船时同时约束两处，放不下时先保旗舰。
	if view._pick != null and actor != null and view.unit_layer.has_unit(actor.id()):
		var hull: Rect2 = Hd2dBattleRetreat.ship_box(view, actor.id()).grow(5.0 * scale)
		delta = correction([hull, box], safe, panels, basis)
		if not delta.is_finite():
			delta = correction([hull, box], safe, view.hud.visible_keepouts(false), basis)
		if not delta.is_finite():
			delta = correction([hull], safe, panels, basis)
		if not delta.is_finite():
			delta = correction([hull], safe, view.hud.visible_keepouts(false), basis)
	elif view._pick == null and CombatGeometry.edge(cell):
		var outward: Vector2 = (basis * Vector2(Hd2dBattleRetreat.exit_step(cell))).normalized()
		for way: Vector2 in HdBattleRetreat.directions(outward):
			var arrow: Rect2 = HdBattleRetreat.arrow_bounds(
				point + way * HdBattleRetreat.ARROW_FROM * scale,
				point + way * HdBattleRetreat.ARROW_TO * scale,
				scale
			)
			delta = correction([box, arrow], safe, panels, basis)
			if delta.is_finite():
				break
	if not delta.is_finite():
		delta = correction([box], safe, panels, basis)
	if delta.is_finite():
		view.board.stage.focus_on(base - Vector3(delta.x, 0, delta.y) * view.cell_size)


## 最短平移必在原位或贴住某条边。枚举这些横纵坐标，按世界格长比较。
static func correction(
	boxes: Array[Rect2], safe: Rect2, panels: Array[Rect2], basis: Transform2D
) -> Vector2:
	var xs: Array[float] = [0.0]
	var ys: Array[float] = [0.0]
	for box: Rect2 in boxes:
		xs.append(safe.position.x - box.position.x)
		xs.append(safe.end.x - box.end.x)
		ys.append(safe.position.y - box.position.y)
		ys.append(safe.end.y - box.end.y)
		for panel: Rect2 in panels:
			xs.append(panel.position.x - box.end.x)
			xs.append(panel.end.x - box.position.x)
			ys.append(panel.position.y - box.end.y)
			ys.append(panel.end.y - box.position.y)
	var inverse: Transform2D = basis.affine_inverse()
	var best: Vector2 = Vector2.INF
	for x: float in xs:
		for y: float in ys:
			var shift: Vector2 = Vector2(x, y)
			var delta: Vector2 = inverse * shift
			if delta.length_squared() >= best.length_squared():
				continue
			if maxf(absf(delta.x), absf(delta.y)) > LIMIT:
				continue
			if _clear(boxes, shift, safe, panels):
				best = delta
				if best == Vector2.ZERO:
					return best
	return best


static func _clear(boxes: Array[Rect2], shift: Vector2, safe: Rect2, panels: Array[Rect2]) -> bool:
	for box: Rect2 in boxes:
		var moved: Rect2 = Rect2(box.position + shift, box.size).grow(-0.01)
		if not safe.encloses(moved):
			return false
		for panel: Rect2 in panels:
			if moved.intersects(panel):
				return false
	return true
