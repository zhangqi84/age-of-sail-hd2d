# 主导 2026-10-27（用户要求只用鼠标能玩通）：HD-2D 城市里左键点到的东西换成寻路目标格。
# - 点到人物（精灵身体附近）：走向他，最后一步撞上他，按原版碰人出提示（CityWalkRules.step 的 B947 分支）；
#   但点处同时落在他身后那道门的门面上时门优先（主导 2026-11-13：门前站着人，点门下半截曾走过去撞人），
#   按点门处理：绕开他进门，他站在门格上时停在跟前等；
# - 点到能站的格或门格：走过去，到门格即进设施（CityWalkFlow 照旧判门）；
# - 点到房子、挂牌等站不上的格：走到 DOOR_RADIUS 格内最近的门；附近没有门就走到 NEAR_RADIUS 格内最近能站的格；
# - 都没有：返回 (-1, -1)，视图在点处打一个“走不过去”的标记。
# 只读视图与 core 的公有查询，不改规则。
class_name Hd2dCityClick
extends RefCounted

## 点到站不上的格时，找门的切比雪夫半径（点挂牌、门两侧墙面、屋顶都算这道门）。
const DOOR_RADIUS: int = 4
## 附近没有门时，改走到这么多格内最近能站的格。
const NEAR_RADIUS: int = 2
## 人物精灵的点击范围：脚下往上 BODY_HEIGHT_M 米、左右各 BODY_HALF_WIDTH_M 米。
const BODY_HEIGHT_M: float = 1.8
const BODY_HALF_WIDTH_M: float = 0.5
## 门面的点击范围（门优先于站在门前的人物）：门面前沿往上 DOOR_HEIGHT_M 米、左右各 DOOR_HALF_WIDTH_M 米，下沿到门槛（DOOR_SILL_M）。
const DOOR_HEIGHT_M: float = 2.4
const DOOR_HALF_WIDTH_M: float = 0.9
## 门槛（RCW-0181）：门面点击范围往下延到门面前沿往外这么多米的地面，门前站着人时点他腿上那截门槛也算点门。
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
	var picked: Vector2i = view.pick_cell(point)
	if picked.x < 0:
		return none
	var map: CityMapDef = view.walk.map
	if CityMapRules.door_at(map, picked) >= 0 or not CityMapRules.is_blocked(map, picked):
		return picked
	var door: Vector2i = _nearest_door(map, picked)
	if door.x >= 0:
		return door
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


## 点的是门 goal、门格上站着人（寻路把他当作所点人物放行了）时，路线 path 截在进他占格之前：走到跟前停下，
## 不撞人触发对白（RCW-0181，连续移动没有逐格的 _crowded_door 拦截）。别的目标原样返回。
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
		if CityActorRules.occupied(walk, cells[index]) != 0:
			return cells.slice(0, index)
	return cells


## 点处落在门面上、且人物 actor 站在这道门前时返回门格；否则 (-1, -1)。
static func _door_behind(view: Hd2dCityView, point: Vector2, actor: Vector2i) -> Vector2i:
	var camera: Camera3D = view.stage.camera()
	var map: CityMapDef = view.walk.map
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if maxi(absi(actor.x - cell.x), absi(actor.y - cell.y)) > DOOR_CROWD_RADIUS:
			continue
		if not Hd2dCitySigns.is_valid_door(map, cell, building):
			continue
		var base: Vector3 = view.door_front(cell)
		if camera.is_position_behind(base):
			continue
		var foot: Vector2 = camera.unproject_position(base)
		var head: Vector2 = camera.unproject_position(base + Vector3(0, DOOR_HEIGHT_M, 0))
		var side: Vector2 = camera.unproject_position(base + Vector3(DOOR_HALF_WIDTH_M, 0, 0))
		var sill: Vector2 = camera.unproject_position(base + Vector3(0, 0, DOOR_SILL_M))
		var half: float = absf(side.x - foot.x)
		if (
			point.y >= minf(head.y, foot.y)
			and point.y <= maxf(maxf(head.y, foot.y), sill.y)
			and absf(point.x - foot.x) <= half
		):
			return cell
	return Vector2i(-1, -1)


static func _nearest_door(map: CityMapDef, picked: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: int = DOOR_RADIUS + 1
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		var distance: int = maxi(absi(cell.x - picked.x), absi(cell.y - picked.y))
		if distance < best_distance:
			best_distance = distance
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
				if CityMapRules.is_blocked(map, cell):
					continue
				var distance: float = Vector2(dx, dy).length()
				if distance < best_distance:
					best_distance = distance
					best = cell
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)
