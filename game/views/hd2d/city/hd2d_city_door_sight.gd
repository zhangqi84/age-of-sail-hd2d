# 门前视线（主导转用户 2026-10-27：北欧屋顶陡高，游玩镜头里门前的屋顶把门和挂牌挡住大半，合入前先修）。
# 规则：游玩镜头俯角 camera_pitch_degrees（与 city.json 的 camera.pitch_degrees 一致）从南往北看，
# 从门面前沿、sight_height 高（门扇中段；只保挂牌板顶时门仍被挡，2026-10-27 补拍发现）处
# 往镜头方向拉一条视线；门南边 reach_m 以内、横向挡住
# 门中心左 left_m 到右 right_m（门与挂牌）的户，屋面不能高过这条视线：
# 先放缓屋顶坡度（不缓于 min_pitch_degrees），还不够就减一层再算；只剩一层仍挡就“切去”屋顶：
# 压到 flat_pitch_degrees 的近乎平顶，檐口再降但不低于 min_eave；仍挡的（贴着门的户）
# 交给遮挡半透明。规则在城市分户规则的 door_sight 段，enabled 为真的文化区才生效。
class_name Hd2dCityDoorSight
extends RefCounted

## 山墙朝街的户，屋脊高度从北端瓦边起算（收瓦边挑出的距离，米）。
const VERGE: float = 0.4


## 按规则 rule 调整 created 里挡门的户（改坡度、层数、檐口高），返回调整了的户数。
## faces 为门面格集合（Hd2dCityGeometry._door_faces 的键），门占门面格起两列。
static func clear(
	created: Array, faces: Dictionary, cell_meters: float, storey_rise: float, rule: Dictionary
) -> int:
	if not Hd2dSceneDesc.flag(rule, "enabled", false):
		return 0
	var rise: float = tan(deg_to_rad(Hd2dSceneDesc.number(rule, "camera_pitch_degrees", 44.0)))
	var height: float = Hd2dSceneDesc.number(rule, "sight_height", 1.0)
	var left: float = Hd2dSceneDesc.number(rule, "left_m", 1.0)
	var right: float = Hd2dSceneDesc.number(rule, "right_m", 2.3)
	var reach: float = Hd2dSceneDesc.number(rule, "reach_m", 14.0)
	var limits: Dictionary = {
		"least": tan(deg_to_rad(Hd2dSceneDesc.number(rule, "min_pitch_degrees", 25.0))),
		"flat": tan(deg_to_rad(Hd2dSceneDesc.number(rule, "flat_pitch_degrees", 3.0))),
		"lowest_eave": Hd2dSceneDesc.number(rule, "min_eave", 2.4),
	}
	var changed: Dictionary = {}
	for raw: Variant in faces:
		var face: Vector2i = raw
		var front: float = (face.y + 1) * cell_meters
		var center: float = (face.x + 1) * cell_meters
		for item: Variant in created:
			var house: Hd2dCityHouses.House = item
			var north: float = house.z0 * cell_meters
			if north < front - 0.01 or north - front > reach:
				continue
			if house.x1 * cell_meters <= center - left or house.x0 * cell_meters >= center + right:
				continue
			if _fit(house, front, cell_meters, rise, height, limits, storey_rise):
				changed[house] = true
	return changed.size()


## 门面前沿 front 处的视线下，house 能达到的屋脊高与檐口高；超了先放缓坡度，再减层；
## 只剩一层仍挡时“切去”屋顶：压到近乎平顶（limits.flat），檐口再降，不低于 limits.lowest_eave。
static func _fit(
	house: Hd2dCityHouses.House,
	front: float,
	cell_meters: float,
	rise: float,
	height: float,
	limits: Dictionary,
	storey_rise: float
) -> bool:
	var least: float = limits["least"]
	var flat: float = limits["flat"]
	var lowest: float = limits["lowest_eave"]
	var changed: bool = false
	var north: float = house.z0 * cell_meters
	var half: float = (
		(house.z1 - house.z0) * cell_meters * 0.5
		if house.ridge_x
		else (house.x1 - house.x0) * cell_meters * 0.5
	)
	# 檐口朝街：屋脊在进深一半处；山墙朝街：屋脊从北端瓦边起就是最高。
	var ridge_at: float = north + half if house.ridge_x else north - VERGE
	var ridge_room: float = height + (ridge_at - front) * rise
	var eave_room: float = height + (north - front) * rise
	while true:
		if house.eave + house.slope * half <= ridge_room and house.eave <= eave_room:
			return changed
		var slope: float = (ridge_room - house.eave) / half
		if house.eave <= eave_room and slope >= least:
			house.slope = slope
			return true
		if house.storeys > 1:
			house.storeys -= 1
			house.eave -= storey_rise
			changed = true
			continue
		break
	var gentle: float = (ridge_room - house.eave) / half
	if house.eave <= eave_room and gentle >= flat:
		house.slope = minf(house.slope, gentle)
		return true
	house.slope = flat
	house.eave = clampf(minf(eave_room, ridge_room - flat * half), lowest, house.eave)
	return true


## 门面格 face 前的视线是否被 houses 里某户挡住（测试与排查用）：返回挡住的户的屋脊超出量（米），没有为 0。
static func worst(houses: Array, face: Vector2i, cell_meters: float, rule: Dictionary) -> float:
	var rise: float = tan(deg_to_rad(Hd2dSceneDesc.number(rule, "camera_pitch_degrees", 44.0)))
	var height: float = Hd2dSceneDesc.number(rule, "sight_height", 1.0)
	var left: float = Hd2dSceneDesc.number(rule, "left_m", 1.0)
	var right: float = Hd2dSceneDesc.number(rule, "right_m", 2.3)
	var reach: float = Hd2dSceneDesc.number(rule, "reach_m", 14.0)
	var front: float = (face.y + 1) * cell_meters
	var center: float = (face.x + 1) * cell_meters
	var result: float = 0.0
	for item: Variant in houses:
		var house: Hd2dCityHouses.House = item
		var north: float = house.z0 * cell_meters
		if north < front - 0.01 or north - front > reach:
			continue
		if house.x1 * cell_meters <= center - left or house.x0 * cell_meters >= center + right:
			continue
		var half: float = (
			(house.z1 - house.z0) * cell_meters * 0.5
			if house.ridge_x
			else (house.x1 - house.x0) * cell_meters * 0.5
		)
		var ridge_at: float = north + half if house.ridge_x else north - VERGE
		if house.has_meta(&"street_box"):
			var actual: AABB = house.get_meta(&"street_box")
			ridge_at = actual.position.z
		var over: float = house.eave + house.slope * half - (height + (ridge_at - front) * rise)
		result = maxf(result, over)
	return result
