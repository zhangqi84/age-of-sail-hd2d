# RC-073：挡住主角的整栋房子（Hd2dCityView 每次对焦时调用，结果交给遮挡半透明着色器的 fade_box_*）。
# 阿姆斯特丹夜里主角走到大屋子北侧，镜头一侧整片屋顶压满下半屏，只在主角周围开一个小圆洞，人和路都看不清；
# 改为镜头到主角身体、头顶的视线穿过的房子整栋半透明（主角自己站着的那户不算，例如站在门位凹口里；
# 占地全在主角北面的房子也不算，例如贴门站着时要进的那栋，RC-163）。
# 低模树同理（RC-045 复看）：视线穿过的树整棵半透明，主角身后、身旁没挡住的树不透。
class_name Hd2dCityOccluders
extends RefCounted

## 着色器最多接几个盒子（与 hd2d_occluder_fade.gdshader 的 FADE_BOXES 一致）。
const MAX_BOXES: int = 4
## 包围盒在出檐之外再外扩（米）：檐线、窗台、门楼与挂件；南面另加门楼凸出 FRONT_EXTRA。
const MARGIN: float = 0.15
const FRONT_EXTRA: float = 0.4
## 屋脊以上再留的高度（米）：烟囱、阶梯山墙顶。
const ROOF_ALLOWANCE: float = 1.5
## 教堂钟楼（有 tower 的户）顶高留量（米）。
const TOWER_ALLOWANCE: float = 20.0
## 不掀顶（树、截图夹具）时的掀顶高度。
const NO_CUT: float = 1.0e6
## 主角脚前地面目标点离地高度（米）：略高于地面，视线不贴着地皮擦过低矮灌木。
const FRONT_GROUND_LIFT: float = 0.3


## 从镜头 eye 看主角各点 targets 时挡在中间的房子包围盒，按离主角由近到远取前 MAX_BOXES 个。
## hero 为主角脚下的点：脚下所在的那户不算挡人。
static func boxes(
	houses: Array[Hd2dCityHouses.House], eye: Vector3, targets: Array[Vector3], hero: Vector3
) -> Array[AABB]:
	var result: Array[AABB] = []
	result.assign(_hit_houses(houses, eye, targets, hero).keys())
	return result


## 同 boxes，另给每个盒子的掀顶高度（檐口，世界 y）：挡人的房子檐口以上（屋顶、烟囱、山墙尖）整片隐去，
## 墙仍半透明（RC-073 遗留，RC2 塞维利亚、伦敦：屋顶只淡一半时主角像站在屋顶上，路分不清）。
## tower_size 为钟楼边长（Hd2dCityHouses.tower_size）：伸出占地的半截钟楼也包进盒里；attached 为紧贴各户的
## 留存盒体（Hd2dCityGeometry.leftover_boxes），并进那户的盒子，跟着一起淡出、掀顶。
## cutaway 为剖开高度（米，city_props.json 的 houses.cutaway_m）：给了时掀顶高度取它与檐口的低者，
## 挡人的那户只剩这么高的墙脚（RC-073 RC3 伦敦：掀顶后整面临街墙仍半透明压在主角身上）。
## cut 为假时不掀顶（RC-284，用户 2026-11-12 选“只半透明不露底座”）：掀顶高度一律 NO_CUT，整栋只半透明。
static func cut_boxes(
	houses: Array[Hd2dCityHouses.House],
	eye: Vector3,
	targets: Array[Vector3],
	hero: Vector3,
	tower_size: float = 0.0,
	attached: Dictionary = {},
	cutaway: float = NO_CUT,
	cut: bool = true
) -> Dictionary[AABB, float]:
	return _hit_houses(houses, eye, targets, hero, tower_size, attached, cutaway, cut)


static func _hit_houses(
	houses: Array[Hd2dCityHouses.House],
	eye: Vector3,
	targets: Array[Vector3],
	hero: Vector3,
	tower_size: float = 0.0,
	attached: Dictionary = {},
	cutaway: float = NO_CUT,
	cut: bool = true
) -> Dictionary[AABB, float]:
	var eaves: Dictionary[AABB, float] = {}
	var found: Array[Array] = []
	for house: Hd2dCityHouses.House in houses:
		if hero.x > house.wx0 and hero.x < house.wx1 and hero.z > house.wz0 and hero.z < house.wz1:
			continue
		# 镜头在南、往北看：占地全在主角脚下以北的房子挡不到主角。包围盒南面按出檐、门楼外扩约 1 米，
		# 主角贴门站着时落进外扩，要进的那栋原先被当成挡人的掀掉（RC-163，伦敦旅馆门口）。
		if house.wz1 + house.overhang.w <= hero.z:
			continue
		var box: AABB = bounds(house, tower_size)
		# 留存条与户分开判视线，挡了再合起来淡出、掀顶：合并后的外包盒会把两户之间门位凹口前的空地也包进去，
		# 主角站在凹口门前时两侧的户被当成挡人掀掉（新大陆试点，哈瓦那港务所门口）。
		var parts: Array[AABB] = [box]
		if attached.has(house):
			var strip: AABB = attached[house]
			parts.append(strip.grow(MARGIN))
			box = box.merge(strip)
		var nearest: float = INF
		for part: AABB in parts:
			for target: Vector3 in targets:
				var hit: Variant = part.intersects_segment(eye, target)
				if hit != null:
					var point: Vector3 = hit
					nearest = minf(nearest, point.distance_to(target))
		if nearest < INF:
			found.append([nearest, box])
			eaves[box] = minf(house.eave, cutaway) if cut else NO_CUT
	var result: Dictionary[AABB, float] = {}
	for box: AABB in _nearest(found):
		result[box] = eaves[box]
	return result


## 主角脚下 point 以南（+z）各 meters 米处、离地 FRONT_GROUND_LIFT 米的点：树的遮挡目标，挡住主角脚前路面的树也淡出。
static func front_ground(point: Vector3, meters: Array[float]) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for distance: float in meters:
		result.append(point + Vector3(0.0, FRONT_GROUND_LIFT, distance))
	return result


## 从镜头 eye 看主角各点 targets 时挡在中间的树（Hd2dCityTrees.planted 的包围盒外扩 MARGIN），
## 按离主角由近到远取前 MAX_BOXES 个。
static func trees(spots: Array, eye: Vector3, targets: Array[Vector3]) -> Array[AABB]:
	var found: Array[Array] = []
	for spot: Array in spots:
		var box: AABB = spot[4]
		box = box.grow(MARGIN)
		for target: Vector3 in targets:
			var hit: Variant = box.intersects_segment(eye, target)
			if hit != null:
				var point: Vector3 = hit
				found.append([point.distance_to(target), box])
				break
	return _nearest(found)


## [离主角的距离, 包围盒] 按距离由近到远取前 MAX_BOXES 个包围盒。
static func _nearest(found: Array[Array]) -> Array[AABB]:
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var result: Array[AABB] = []
	for entry: Array in found.slice(0, MAX_BOXES):
		var box: AABB = entry[1]
		result.append(box)
	return result


## 一户的包围盒：占地加出檐再外扩 MARGIN（南面多 FRONT_EXTRA），高到屋脊（檐口加半跨乘坡度）再留 ROOF_ALLOWANCE；有钟楼的户再加高，
## 并把伸出占地的钟楼包进去。
static func bounds(house: Hd2dCityHouses.House, tower_size: float = 0.0) -> AABB:
	var span: float = (house.wz1 - house.wz0) if house.ridge_x else (house.wx1 - house.wx0)
	var top: float = house.eave + span * 0.5 * house.slope + ROOF_ALLOWANCE
	if not is_nan(house.tower.x):
		top = maxf(top, house.eave + TOWER_ALLOWANCE)
	var eaves: Vector4 = house.overhang
	var low: Vector3 = Vector3(house.wx0 - eaves.x - MARGIN, -0.1, house.wz0 - eaves.z - MARGIN)
	var high: Vector3 = Vector3(
		house.wx1 + eaves.y + MARGIN, top, house.wz1 + eaves.w + MARGIN + FRONT_EXTRA
	)
	var box: AABB = AABB(low, high - low)
	if not is_nan(house.tower.x) and tower_size > 0.0:
		# 钟楼一半伸出北墙（主导 2026-10-28 复看塞维利亚：伸出的半截不在盒里，掀顶后剩一根白竖条）。
		var half: float = tower_size * 0.5 + MARGIN
		box = box.merge(
			AABB(
				Vector3(house.tower.x - half, low.y, house.tower.y - half),
				Vector3(half * 2.0, top - low.y, half * 2.0)
			)
		)
	return box


## 幽灵通道不写深度；由实际遮挡状态决定是否补主角轮廓。
static func outline(hero: Hd2dCharacter, enabled: bool) -> void:
	if hero != null and hero.xray_material != null:
		hero.xray_material.set_shader_parameter(&"outline", enabled)


## 树挡住前路也会淡出，但只有树的实际包围盒挡住身体或头部才描边。
static func covers_body(boxes: Array[AABB], eye: Vector3, targets: Array[Vector3]) -> bool:
	for box: AABB in boxes:
		var canopy: AABB = box.grow(-MARGIN)
		for target: Vector3 in targets:
			if canopy.intersects_segment(eye, target) != null:
				return true
	return false
