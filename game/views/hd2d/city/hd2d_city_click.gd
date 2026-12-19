# 主导 2026-10-27（用户要求只用鼠标能玩通）：HD-2D 城市里左键点到的东西换成寻路目标格。
# - 点到人物（精灵身体附近）：走向他，最后一步撞上他，按原版碰人出提示（CityWalkRules.step 的 B947 分支）；
#   但点处同时落在他身后那道门的门面上时门优先（主导 2026-11-13：门前站着人，点门下半截曾走过去撞人），
#   按点门处理：门格本身按 door_walkthrough 进门，门前非门格有人挡路时绕行或停在占格外；
# - 点到门洞本体或门格：走过去，到门格即进设施（CityWalkFlow 照旧判门）；判定框按门框外沿与凹口进深取，
#   不再按大半径把整面侧墙或屋顶吸进门（用户 2026-12-15 反馈 #5）；
# - 点到能站的格：走过去；点到墙面或屋顶等站不上的格：走到 NEAR_RADIUS 格内最近能站的格；
# - 都没有：返回 (-1, -1)，视图在点处打一个“走不过去”的标记。
# 只读视图与 core 的公有查询，不改规则。
class_name Hd2dCityClick
extends RefCounted

## 附近没有可站格时，改走到这么多格内最近能站的格。
const NEAR_RADIUS: int = 2
## 人物精灵的点击范围：脚下往上 BODY_HEIGHT_M 米、左右各 BODY_HALF_WIDTH_M 米。
const BODY_HEIGHT_M: float = 1.8
const BODY_HALF_WIDTH_M: float = 0.5
## 缺少实测门框时的最小触控范围。
const MIN_DOOR_SIZE: Vector2 = Vector2(1.8, 2.5)
## 直接点门时的门槛下沿余量（米）：贴着门洞下沿，不外溢到街面。
const DOOR_DIRECT_SILL_M: float = 0.35
## 门前站着人时的门槛下沿余量（RCW-0181）：点到人腿挡住的门槛也算点门，门优先于路人对白。
const DOOR_SILL_M: float = 1.0
## 人物离门这么多格（切比雪夫，站位格）以内才算“站在门前”，挡着门面。
const DOOR_CROWD_RADIUS: int = 2
const REFUSE_SECONDS: float = 0.9
## 城市 D 档镜头距离（米），红叉按它为 1 倍。
const CITY_DISTANCE: float = 27.0


## 屏幕点 point 对应的寻路目标格；没有可去的地方时为 (-1, -1)。
static func goal(view: Hd2dCityView, point: Vector2) -> Vector2i:
	var none: Vector2i = Vector2i(-1, -1)
	if view.walk == null or view.stage == null:
		return none
	var actor: Vector2i = _actor_at(view, point)
	if actor.x >= 0:
		var behind: Vector2i = _door_behind(view, point, actor)
		return behind if behind.x >= 0 else actor
	var direct_door: Vector2i = _door_at_point(view, point, false)
	if direct_door.x >= 0:
		return direct_door
	var picked: Vector2i = view.pick_cell(point)
	if picked.x < 0:
		return none
	var map: CityMapDef = view.walk.map
	if CityMapRules.door_at(map, picked) >= 0 or not CityMapRules.is_blocked(map, picked):
		return picked
	return _nearest_open(map, picked)


## 点了走不过去：在点到的地面上短暂打一个红叉。
static func refuse(view: Hd2dCityView, point: Vector2) -> void:
	mark_refused(view.stage, point)


## 在舞台 stage 上屏幕点 point 对应的地面（高 0）处打一个渐隐的红叉；海上视图也用（RC-056）。
## 红叉按离镜头的距离放大，城市镜头（27 米）下与原来一样大，海上远镜头下不至于看不见。
static func mark_refused(stage: Hd2dStage, point: Vector2) -> void:
	var camera: Camera3D = stage.camera()
	var origin: Vector3 = camera.project_ray_origin(point)
	var direction: Vector3 = camera.project_ray_normal(point)
	if absf(direction.y) < 1e-4:
		return
	var hit: Vector3 = origin + direction * (-origin.y / direction.y)
	var mark: Label3D = Label3D.new()
	mark.name = "ClickRefused"
	mark.text = "×"
	mark.modulate = Color(0.9, 0.2, 0.15)
	mark.outline_modulate = Color(0.1, 0.05, 0.03)
	mark.font_size = 96
	mark.pixel_size = 0.006 * maxf(1.0, origin.distance_to(hit) / CITY_DISTANCE)
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.position = hit + Vector3(0, 0.3, 0)
	stage.world.add_child(mark)
	var tween: Tween = mark.create_tween()
	tween.tween_property(mark, "modulate:a", 0.0, REFUSE_SECONDS)
	tween.tween_callback(mark.queue_free)


## 点中的人物所在格（屏幕上落在人物精灵身体范围内）；没有点中为 (-1, -1)。
static func _actor_at(view: Hd2dCityView, point: Vector2) -> Vector2i:
	var camera: Camera3D = view.stage.camera()
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: float = INF
	for actor: CityActor in view.walk.actors:
		var node: Node = view.actors.get_node_or_null("Actor%d" % actor.slot)
		var sprite: Node3D = node as Node3D
		if sprite == null or not sprite.visible:
			continue
		var feet: Vector3 = sprite.global_position
		if camera.is_position_behind(feet):
			continue
		var foot: Vector2 = camera.unproject_position(feet)
		var head: Vector2 = camera.unproject_position(feet + Vector3(0, BODY_HEIGHT_M, 0))
		var side: Vector2 = camera.unproject_position(feet + Vector3(BODY_HALF_WIDTH_M, 0, 0))
		var half: float = absf(side.x - foot.x)
		var top: float = minf(head.y, foot.y)
		var bottom: float = maxf(head.y, foot.y) + half * 0.5
		if point.y < top or point.y > bottom or absf(point.x - foot.x) > half:
			continue
		var distance: float = absf(point.x - foot.x)
		if distance < best_distance:
			best_distance = distance
			best = actor.position
	return best


## 点的是门 goal 且路线中途有非门格被人物占据时，将路线 path 截在进他占格之前，不撞人触发对白
## （门格本身按 DEC-MOVE-CONTINUOUS 附则 1 door_walkthrough 放行）。别的目标原样返回。
static func short_of_crowd(
	view: Hd2dCityView, goal: Vector2i, path: Array[Vector2i]
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = path.duplicate()
	var walk: CityWalkState = view.walk
	if goal.x < 0 or CityMapRules.door_at(walk.map, goal) < 0:
		return cells
	if CityActorRules.occupied(walk, goal) == 0:
		return cells
	for index: int in cells.size():
		if (
			not CityWalkRules.door_walkthrough(walk.map, cells[index])
			and CityActorRules.occupied(walk, cells[index]) != 0
		):
			return cells.slice(0, index)
	return cells


## 点处落在门面上、且人物 actor 站在这道门前时返回门格；否则 (-1, -1)。
static func _door_behind(view: Hd2dCityView, point: Vector2, actor: Vector2i) -> Vector2i:
	return _door_at_point(view, point, true, actor)


## 凹口后壁至门槛外沿，按实际门框取宽高。无凹口时不向墙后扩展。
static func door_box(view: Hd2dCityView, door: Vector2i, sill: float) -> AABB:
	var base: Vector3 = view.door_front(door)
	var size: Vector2 = Hd2dCityWayfinding.door_size(view, door, MIN_DOOR_SIZE)
	var back: float = base.z
	if view.geometry != null and view.geometry.houses != null:
		var notch: float = view.geometry.houses.notch_backs.get(door, base.z)
		back = minf(back, notch)
	return AABB(
		Vector3(base.x - size.x * 0.5, -0.001, back),
		Vector3(size.x, size.y + 0.001, base.z + sill - back)
	)


## 多道门重叠时取射线先碰到的门。
static func _door_at_point(
	view: Hd2dCityView, point: Vector2, crowd_sill: bool, crowd_actor: Vector2i = Vector2i(-1, -1)
) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	if not view.get_viewport().get_visible_rect().has_point(point):
		return best
	var camera: Camera3D = view.stage.camera()
	var map: CityMapDef = view.walk.map
	var origin: Vector3 = camera.project_ray_origin(point)
	var direction: Vector3 = camera.project_ray_normal(point)
	var sill_m: float = DOOR_SILL_M if crowd_sill else DOOR_DIRECT_SILL_M
	var best_depth: float = INF
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if (
			crowd_actor.x >= 0
			and maxi(absi(crowd_actor.x - cell.x), absi(crowd_actor.y - cell.y)) > DOOR_CROWD_RADIUS
		):
			continue
		if not Hd2dCitySigns.is_valid_door(map, cell, building):
			continue
		var box: AABB = door_box(view, cell, sill_m)
		var hit: Variant = box.intersects_ray(origin, direction)
		if hit == null:
			continue
		var contact: Vector3 = hit
		# 射线要穿过门框正面，不能从门楣或侧墙穿进凹口。负高度只可能点中门槛。
		if direction.z < -0.0001:
			var front: float = box.end.z - sill_m
			var face: Vector3 = origin + direction * ((front - origin.z) / direction.z)
			if face.y > box.end.y + 0.001:
				continue
			if face.y >= 0.0 and (face.x < box.position.x or face.x > box.end.x):
				continue
			if crowd_sill and face.y < 0.0 and direction.y < -0.0001:
				var foot: Vector3 = origin - direction * (origin.y / direction.y)
				if foot.z > front + DOOR_DIRECT_SILL_M and absf(foot.x - box.get_center().x) > 0.5:
					continue
		var hit_t: float = origin.distance_squared_to(contact)
		if hit_t < best_depth:
			best_depth = hit_t
			best = cell
	return best


static func _nearest_open(map: CityMapDef, picked: Vector2i) -> Vector2i:
	for radius: int in range(1, NEAR_RADIUS + 1):
		var best: Vector2i = Vector2i(-1, -1)
		var best_distance: float = INF
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell: Vector2i = picked + Vector2i(dx, dy)
				if CityMapRules.is_blocked(map, cell) or CityMapRules.door_at(map, cell) >= 0:
					continue
				var distance: float = Vector2(dx, dy).length()
				if distance < best_distance:
					best_distance = distance
					best = cell
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)
