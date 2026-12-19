# RC-457（用户 2026-12-05 批准的产品差异 DEC-CITY-CAMERA-ZONE）：城市镜头区域。主角走进配置的区域（王宫大道）时，
# 镜头俯角不变、平滑拉远到 zoom 倍距离，离开时拉回；城市镜头固定 44°、竖直视野 24°，默认距离下站在王宫门前
# 只看得到正面离地约 5.7 米以下，拉远后一屏完整看到两侧圆塔、门楼与后面主楼的屋顶轮廓。
# 配置按港写在分户规则的 map_rules.{地图号}.camera_zones（Hd2dCityHouseStyle.house_rules 合并，不写死港号）：
#   [{"rect": [x, z, 宽, 深]（原版格）, "zoom": 倍数, "lead": 焦点往北移（米）, "seconds": 过渡秒数,
#     "margin": 离开回差（格）, "tilt": 移轴强度系数（拉远时收一档，城头与旗不糊）}]
# lead 让镜头往王宫那边多看一段（主角落到画面偏下），不用把倍数加到人物太小（r6 自审：1.6 倍人物约 33 像素，
# 站大道中段仍看不全正立面）；焦点照旧受取景限位夹住。
# 进区域按 rect 判定，离开要走出 rect 外扩 margin 格（区域边缘来回走不抖）。移轴、景深随距离重算
# （Hd2dStage.set_distance）；点地行走、遮挡淡出、人物免模糊都按当前镜头，照常工作。
# 没有 camera_zones 的港不碰镜头距离，行为与没有本类时逐值一致。
class_name Hd2dCityCameraZoom
extends RefCounted

const DEFAULT_SECONDS: float = 0.6
const DEFAULT_MARGIN: float = 1.5

## 本港区域（读自几何的分户规则）；几何换了重读。
var zones: Array[Dictionary] = []
## 拉远前的镜头距离（场景描述 camera.distance）。
var base_distance: float = 0.0
## 当前倍数、过渡起点倍数、目标倍数，过渡进度（0–1）。
var factor: float = 1.0
var from_factor: float = 1.0
var target_factor: float = 1.0
## 焦点往北移的米数（与倍数同一条缓动）。
var lead: float = 0.0
var from_lead: float = 0.0
var target_lead: float = 0.0
## 移轴强度系数（与倍数同一条缓动；区域外为 1）。
var tilt: float = 1.0
var from_tilt: float = 1.0
var target_tilt: float = 1.0
var progress: float = 1.0
var seconds: float = DEFAULT_SECONDS
## 主角所在的区域下标；不在任何区域时为 -1。
var active: int = -1
var _geometry: Hd2dCityGeometry


## 区域取景变化时通知城市视图重新对焦；全城管线预热期间不读取也不改写镜头距离。
func advance(delta: float, view: Hd2dCityView) -> bool:
	if (
		view.stage == null
		or view.geometry == null
		or view.hero == null
		or Hd2dCityPipelinePrewarm.is_active(view)
	):
		return false
	var reset_needed: bool = false
	if view.geometry != _geometry:
		reset_needed = _load(view)
	if zones.is_empty():
		return reset_needed
	# 菜单、设置或弹窗暂停城内输入期间冻结区域过渡，恢复后再从原进度继续推进。
	if view.controls != null and (view.controls.paused or view.controls.movement_blocked):
		return reset_needed
	var cell: Vector2 = Vector2(view.hero.position.x, view.hero.position.z) / view.cell_size
	if not step(cell, delta):
		return reset_needed
	view.stage.set_distance(base_distance * factor, progress >= 1.0, tilt)
	return true


## 直接落到指定格所属区域的终态（进港首帧、读档落位对位，不做 0→1 漂移；纯逻辑，用例可直接调）。
func snap(cell: Vector2) -> bool:
	var next: int = _zone_at(cell)
	var next_factor: float = zoom_of(next)
	var next_lead: float = lead_of(next)
	var next_tilt: float = tilt_of(next)
	var changed: bool = (
		active != next
		or not is_equal_approx(factor, next_factor)
		or not is_equal_approx(lead, next_lead)
		or not is_equal_approx(tilt, next_tilt)
	)
	active = next
	factor = next_factor
	from_factor = factor
	target_factor = factor
	lead = next_lead
	from_lead = lead
	target_lead = lead
	tilt = next_tilt
	from_tilt = tilt
	target_tilt = tilt
	progress = 1.0
	return changed


## 立即把当前几何与主角位置对应的区域镜头落实到舞台（进城、读档落位、预热结束用，不受菜单暂停阻断）。
func snap_view(view: Hd2dCityView) -> bool:
	if (
		view.stage == null
		or view.geometry == null
		or view.hero == null
		or Hd2dCityPipelinePrewarm.is_active(view)
	):
		return false
	if view.geometry != _geometry:
		return _load(view)
	if zones.is_empty() or view.cell_size <= 0.0:
		return false
	var before_factor: float = factor
	var before_lead: float = lead
	var before_tilt: float = tilt
	var cell: Vector2 = Vector2(view.hero.position.x, view.hero.position.z) / view.cell_size
	snap(cell)
	var base: float = base_distance if base_distance > 0.0 else _canonical_distance(view)
	var expected: float = base * factor
	var distance_changed: bool = (
		not is_equal_approx(before_factor, factor)
		or not is_equal_approx(before_tilt, tilt)
		or (view.stage.rig != null and not is_equal_approx(view.stage.rig.distance, expected))
	)
	if distance_changed and base > 0.0:
		view.stage.set_distance(expected, true, tilt)
	return distance_changed or not is_equal_approx(before_lead, lead)


## 加载遮罩收起前兜底同步区域镜头，避免预热超时收尾时出现首帧错位。
static func snap_if_city(view: Node) -> void:
	if view is Hd2dCityView:
		var city: Hd2dCityView = view as Hd2dCityView
		if city.is_inside_tree() and city.zoom != null and city.zoom.snap_view(city):
			city._refocus()


## 城内读档恢复站位（city.resumed）：在首次引导弹窗出现前即同步主角、朝向与区域镜头。
func sync_resumed(view: Hd2dCityView) -> void:
	view.refresh()
	if view.walk == null or view.hero == null:
		return
	view.walker.place(view.walk.position(), view.walk.fraction)
	if view.continuous_walk:
		view.hero.position = view.snap_point(view._shown_point())
	else:
		view.hero.position = view.feet_point(view.walk.position())
	view._walk_key = ""
	view.hero.play(Hd2dSpriteAnimator.IDLE, Hd2dSpriteAnimator.direction_name(view.walk.direction))
	snap_view(view)
	view._refocus()


## 按主角位置（格，可带小数）选目标倍数并推进过渡；倍数变了返回真（纯逻辑，用例直接调）。
func step(cell: Vector2, delta: float) -> bool:
	var next: int = pick(cell)
	if next != active:
		# 离开区域时用刚离开那个区域的过渡时长。
		seconds = _seconds_of(next if next >= 0 else active)
		active = next
		from_factor = factor
		target_factor = zoom_of(active)
		from_lead = lead
		target_lead = lead_of(active)
		from_tilt = tilt
		target_tilt = tilt_of(active)
		var differs: bool = (
			not is_equal_approx(from_factor, target_factor)
			or not is_equal_approx(from_lead, target_lead)
			or not is_equal_approx(from_tilt, target_tilt)
		)
		progress = 0.0 if differs else 1.0
	if progress >= 1.0:
		return false
	progress = minf(1.0, progress + delta / maxf(0.01, seconds))
	var eased: float = smoothstep(0.0, 1.0, progress)
	factor = lerpf(from_factor, target_factor, eased)
	lead = lerpf(from_lead, target_lead, eased)
	tilt = lerpf(from_tilt, target_tilt, eased)
	return true


## 主角所在的区域：已在区域里时，走出 rect 外扩 margin 才算离开（回差）；否则取第一个包含主角的区域。
func pick(cell: Vector2) -> int:
	if active >= 0 and active < zones.size():
		var margin: float = Hd2dSceneDesc.number(zones[active], "margin", DEFAULT_MARGIN)
		if area_of(active).grow(margin).has_point(cell):
			return active
	return _zone_at(cell)


func _zone_at(cell: Vector2) -> int:
	for index: int in zones.size():
		if area_of(index).has_point(cell):
			return index
	return -1


func area_of(index: int) -> Rect2:
	var raw: Variant = zones[index].get("rect", [])
	var values: Array = raw if raw is Array else []
	if values.size() < 4:
		return Rect2()
	return Rect2(_real(values[0]), _real(values[1]), _real(values[2]), _real(values[3]))


static func _real(value: Variant) -> float:
	if value is float:
		var real: float = value
		return real
	if value is int:
		var whole: int = value
		return whole
	return 0.0


func zoom_of(index: int) -> float:
	if index < 0:
		return 1.0
	return clampf(Hd2dSceneDesc.number(zones[index], "zoom", 1.0), 1.0, 3.0)


func tilt_of(index: int) -> float:
	if index < 0:
		return 1.0
	return clampf(Hd2dSceneDesc.number(zones[index], "tilt", 1.0), 0.0, 1.0)


func lead_of(index: int) -> float:
	if index < 0:
		return 0.0
	return clampf(
		Hd2dSceneDesc.number(zones[index], "lead", 0.0), 0.0, minf(12.0, zoom_of(index) * 4.2)
	)


## 读区域；倍数没回到 1 时先把镜头还原（换港）。
func configure(found: Array[Dictionary], distance: float) -> void:
	zones = found
	base_distance = distance
	factor = 1.0
	from_factor = 1.0
	target_factor = 1.0
	lead = 0.0
	from_lead = 0.0
	target_lead = 0.0
	tilt = 1.0
	from_tilt = 1.0
	target_tilt = 1.0
	progress = 1.0
	active = -1


## 换城或冷启动预热前重置区域缩放并把镜头还原到舞台基准距离，避免上一港拉远态串进新港。
func reset(view: Hd2dCityView) -> void:
	var base: float = _canonical_distance(view)
	if (
		view.stage != null
		and (not is_equal_approx(factor, 1.0) or not is_equal_approx(tilt, 1.0))
		and base > 0.0
	):
		view.stage.set_distance(base, true, 1.0)
	_geometry = null
	configure([], base)


func _canonical_distance(view: Hd2dCityView) -> float:
	if view.stage == null:
		return 0.0
	if view.stage.base_distance > 0.0:
		return view.stage.base_distance
	return view.stage.rig.distance if view.stage.rig != null else 0.0


func _load(view: Hd2dCityView) -> bool:
	var base: float = _canonical_distance(view)
	var before_factor: float = factor
	var before_lead: float = lead
	var before_tilt: float = tilt
	_geometry = view.geometry
	var found: Array[Dictionary] = []
	var raw: Variant = view.geometry.houses.spec.get("camera_zones", [])
	if raw is Array:
		var items: Array = raw
		for item: Variant in items:
			if item is Dictionary:
				found.append(item)
	configure(found, base)
	if not zones.is_empty() and view.hero != null and view.cell_size > 0.0:
		var cell: Vector2 = Vector2(view.hero.position.x, view.hero.position.z) / view.cell_size
		snap(cell)
	var expected: float = base * factor
	var distance_changed: bool = (
		not is_equal_approx(before_factor, factor)
		or not is_equal_approx(before_tilt, tilt)
		or (view.stage.rig != null and not is_equal_approx(view.stage.rig.distance, expected))
	)
	if distance_changed and base > 0.0:
		view.stage.set_distance(expected, true, tilt)
	return distance_changed or not is_equal_approx(before_lead, lead)


func _seconds_of(index: int) -> float:
	if index < 0 or index >= zones.size():
		return DEFAULT_SECONDS
	return clampf(Hd2dSceneDesc.number(zones[index], "seconds", DEFAULT_SECONDS), 0.1, 3.0)
