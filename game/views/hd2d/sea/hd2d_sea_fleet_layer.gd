# hd2d.md §11.4 V3：舰队层。只画 WorldService.list_visible_fleets()（暴风、雾时 core 返回空表），不多画视窗外的舰队；
# 每支舰队是一艘 Hd2dSeaShip（旗舰船型的 3D 船模，按航向转向，旗帜按国别着色）。
# 船型与国别只经 look 查询拿（视图传入 WorldService.fleet_look，见 Hd2dSeaShip.flag_for），不读舰队里的船只字段；
# 没有查询时全部用默认船型与 npc_flag。
class_name Hd2dSeaFleetLayer
extends Node3D

const BEARINGS: int = 24
## 超过这么多格（跳格、换视窗、停港让位）就直接落位，不补间。
const MOVE_REACH: float = 2.5
## core 每格的分数单位（MoveRules：满 60 进一格）
const FRACTION_UNIT: int = 60
## 一步补间的起止相距超过这么多格（东西向绕回、读档换位）就不补间，直接放到终点
const STEP_SNAP_CELLS: float = 8.0
## RC-438：进港（停港由假变真）时泊位离船超过 MOVE_REACH 格，原位淡出、泊位淡入，各用这么多秒；
## 不横穿名牌、岸角，也不一帧跳过去。
const BERTH_FADE_SECONDS: float = 0.15

## 与旗舰距离不超过十格的行船才换动态旗，远处保留模型原旗。
const PENNANT_RADIUS: float = 10.0
var wind: WindPennant.Wind
var focus_cell: Vector2i
var cell_meters: float = 1.0
var npc_color: Color = Color("c3b68f")
var ships_desc: Dictionary = {}
var resolver: ArtResolver = null
## 舰队外观查询：func(fleet_uid: int) -> Dictionary，返回 ship_type、nation、affiliation（可缺项）。
var look: Callable = Callable()
## 本次同步画出的舰队 uid，顺序同 list_visible_fleets()。
var drawn: Array[int] = []
## 停港船位：func(cell: Vector2i, length_cells: float, uid: int, heading: int) -> Vector3（视图传入，
## 让到徽标旁，按 uid 与别的船错开泊位、按航向让船体不压岸）；为空时用 ship_point。
## 只给停港舰队（docked）用：行进中的舰队按真实格位加格内分数画，贴着港口开过也不让位（RC-438，RC-435 合入后实拍：
## 进港最后一格被泊位让位横挪约 1.6 格、船头跟着甩向再转回）。
var place: Callable = Callable()
## 停港船的画面船头：func(uid: int) -> int（0–7，−1 为没有）。窄港多船停港时泊位换过方向（RC-109 第二轮），
## 船头跟泊位方向转过去；与规则航向相同时不动（进港滑到泊位保持原船头，RC-438）。规则航向与存档不变。
var face: Callable = Callable()
## 港口层（视图传入）：没给 face 时从它取停港船头；不画的舰队从它撤掉泊位登记（RC-453）。
var ports: Hd2dPortMarkerLayer = null
## NAV-16：舰队走一步（新位置离旧位置不超过 MOVE_REACH 格）时补间过去的时长（秒，视图每步传入）；0 时直接落位。
var step_seconds: float = 0.0
## 船随浪：func(center: Vector2, heading: Vector2) -> Vector3（视图传入 Hd2dSeaGround.ship_pose）；为空时船模不起伏。
## RC-456：海面浪谷抬到静水面后，NPC 船模若仍贴在 y=0，暴风浪峰会把船身整个淹掉，所以与旗舰一样随浪。
var pose: Callable = Callable()
var _ships: Dictionary = {}  # uid → Hd2dSeaShip


func configure(desc: Dictionary, meters: float, ship_pose: Callable = Callable()) -> void:
	LoadingPulse.beat()
	cell_meters = meters
	pose = ship_pose
	var fleets: Dictionary = Hd2dSceneDesc.section(desc, "fleets")
	npc_color = Hd2dSceneDesc.color(fleets, "npc_color", npc_color)
	ships_desc = Hd2dSceneDesc.section(desc, "ships")


func _process(_delta: float) -> void:
	if not pose.is_valid():
		return
	for uid: int in drawn:
		var ship: Hd2dSeaShip = _ships.get(uid, null)
		if ship != null and ship.visible:
			var center: Vector2 = Vector2(ship.position.x, ship.position.z) / cell_meters
			var lift: Vector3 = pose.call(center, ship.facing())
			lift.x /= ship.scale.y  # 停港船缩小轮廓，保持水线与浪高一致。
			ship.set_pose(lift)


## 航向 → 24 方位序号（海战按方位取朝向时用；海上船模直接按航向转）。
static func bearing(heading: int) -> int:
	return posmod(6 - 3 * heading, BEARINGS)


## 船只左上格 → 2×2 占地中心（与 classic 的 32 像素船位一致）。
static func ship_point(cell: Vector2i, meters: float) -> Vector3:
	return Vector3((cell.x + 1.0) * meters, 0.0, (cell.y + 1.0) * meters)


## 格内分数（Fleet.fraction_x/y，0–59，满 FRACTION_UNIT 进一格）→ 相对整格船位的偏移（米）：分数 30 为零，
## 0 与 59 约差半格，跨格前后连续（RC-098，见 Hd2dSeaView._flagship_point）。
static func fraction_offset(fraction_x: int, fraction_y: int, meters: float) -> Vector3:
	var half: float = FRACTION_UNIT / 2.0
	var x: float = (clampi(fraction_x, 0, FRACTION_UNIT - 1) - half) / FRACTION_UNIT
	var z: float = (clampi(fraction_y, 0, FRACTION_UNIT - 1) - half) / FRACTION_UNIT
	return Vector3(x, 0.0, z) * meters


## 舰队的表现位置：berth 为停港让位后的船位，不在整格船位上（停港）时照用；在海上时加上格内分数连续摆放
## （RC-098：只按整格摆，斜向航行时两轴跨格不在同一步，船走成横竖相间的阶梯、横着平移）。
static func fleet_point(fleet: Fleet, berth: Vector3, meters: float) -> Vector3:
	if fleet == null or not berth.is_equal_approx(ship_point(NpcRules.position(fleet), meters)):
		return berth
	return berth + fraction_offset(fleet.fraction_x, fleet.fraction_y, meters)


## 走一步时画面船头平滑转向实际位移方向（海流横漂、近岸改向也不横着走）；原地没动（下锚、受阻）时转向规则航向。
static func steer_step(ship: Hd2dSeaShip, start: Vector3, goal: Vector3, heading: int) -> void:
	var motion: Vector2 = Vector2(goal.x - start.x, goal.z - start.z)
	if motion.length_squared() < 1e-8:
		motion = Vector2(MoveRules.VECTORS[posmod(heading, 8)])
	ship.steer(motion)


## 按 core 的可见列表同步：同一舰队复用节点（船模只在船型或旗色变化时重建），离开视窗的删掉。
func configure_wind(field: WindPennant.Wind, player: Hd2dSeaShip, tier: int) -> void:
	field.tier = tier
	wind = field if tier > Hd2dSeaQuality.LOW else null
	if player != null:
		player.set_wind(field)
	for uid: int in drawn:
		var ship: Hd2dSeaShip = ship_of(uid)
		if ship == null or ship.get_meta(&"docked", false):
			continue
		var near: bool = (
			Vector2(ship.position.x, ship.position.z).distance_to(Vector2(focus_cell) * cell_meters)
			<= PENNANT_RADIUS * cell_meters
		)
		ship.set_wind(wind if near else null)


func sync(world: WorldService) -> void:
	LoadingPulse.beat()
	drawn.clear()
	var keep: Dictionary = {}
	if world != null:
		for fleet: Fleet in world.list_visible_fleets():
			var ship: Hd2dSeaShip = _ships.get(fleet.uid, null)
			if stranded(world, fleet):
				# RC-453：出港后仍站在港口格（不可航行）上的舰队不画、不占泊位，已画过的淡出（原版 C34B–C472
				# 只画脚下四格都是水、不在港的舰队；近窗出港后停在港口格不动是原版行为，用户 12-05 定“照原版，只是不画”）
				if ports != null:
					ports.release_berth(fleet.uid)
				if ship != null:
					keep[fleet.uid] = true
					_fade_away(ship)
				continue
			if ship != null and ship.has_meta(&"away"):
				_come_back(ship)
			if ship == null:
				ship = Hd2dSeaShip.new()
				ship.name = "Fleet_%d" % fleet.uid
				ship.set_meta(&"uid", fleet.uid)
				ship.show_placeholder(npc_color)
				add_child(ship)
				_ships[fleet.uid] = ship
			var info: Dictionary = look.call(fleet.uid) if look.is_valid() else {}
			var fallback: Color = Hd2dSceneDesc.color(ships_desc, "npc_flag", Color.WHITE)
			var flag: Color = Hd2dSeaShip.flag_for(ships_desc, info, fallback)
			ship.show_type(resolver, ships_desc, Hd2dSeaShip.type_of(info, ships_desc), flag)
			var drawn_before: bool = ship.has_meta(&"drawn")
			ship.set_heading(fleet.heading, not drawn_before)
			var cell: Vector2i = Vector2i(fleet.world_x, fleet.world_y)
			var in_port: bool = docked(world, fleet)
			var near: bool = cell.distance_to(focus_cell) <= PENNANT_RADIUS
			ship.set_wind(wind if near and not in_port else null)
			var arriving: bool = drawn_before and in_port and not ship.get_meta(&"docked", false)
			ship.set_meta(&"docked", in_port)
			# 靠泊船收小轮廓，停靠期间保持泊位朝向，出港立即恢复。
			ship.scale = Vector3.ONE * (0.74 if in_port else 1.0)
			var berth: Vector3 = (
				place.call(cell, ship.length_cells, fleet.uid, fleet.heading)
				if in_port and place.is_valid()
				else ship_point(cell, cell_meters)
			)
			_move(ship, fleet_point(fleet, berth, cell_meters), drawn_before, not in_port, arriving)
			if in_port:
				var turned: int = _face_of(fleet.uid)
				if turned >= 0 and turned != fleet.heading:
					ship.turn_to(Vector2(MoveRules.VECTORS[turned]), not drawn_before)
			ship.set_meta(&"drawn", true)
			keep[fleet.uid] = true
			drawn.append(fleet.uid)
	for uid: Variant in _ships.keys():
		if not keep.has(uid):
			var gone: Hd2dSeaShip = _ships[uid]
			_ships.erase(uid)
			remove_child(gone)
			Hd2dSeaShip.release(gone)


## 不画的舰队（RC-453）：没有停港标记、却站在不可航行的格上（近窗出港后停在港口格，等远窗调度带走）。
static func stranded(world: WorldService, fleet: Fleet) -> bool:
	var map: WorldMapDef = world.data.world_map() if world != null and world.data != null else null
	return (
		map != null
		and not fleet.status_condition_4
		and not MoveRules.passable(map, NpcRules.position(fleet))
	)


## 停港船的画面船头：有 face 回调时用它，否则问港口层；都没有时为 −1。
func _face_of(uid: int) -> int:
	if face.is_valid():
		return face.call(uid)
	return ports.berth_face(uid) if ports != null else -1


## 淡出后隐藏（BERTH_FADE_SECONDS），不再算画出来的船（drawn、点选、目标圈都不认）。
func _fade_away(ship: Hd2dSeaShip) -> void:
	if ship.has_meta(&"away"):
		return
	var running: Tween = ship.get_meta(&"move") if ship.has_meta(&"move") else null
	if running != null and running.is_valid():
		running.kill()
	ship.set_meta(&"away", true)
	ship.remove_meta(&"drawn")
	ship.remove_meta(&"goal")
	ship.set_meta(&"docked", false)
	if not is_inside_tree() or not ship.visible:
		ship.visible = false
		return
	var tween: Tween = create_tween()
	tween.tween_property(ship, ^"opacity", 0.0, BERTH_FADE_SECONDS)
	tween.tween_callback(ship.hide)
	ship.set_meta(&"move", tween)


## 回到海面（被远窗调度带走后又进视窗）：恢复显示，按新出现的船直接落位。
func _come_back(ship: Hd2dSeaShip) -> void:
	var running: Tween = ship.get_meta(&"move") if ship.has_meta(&"move") else null
	if running != null and running.is_valid():
		running.kill()
	ship.remove_meta(&"move")
	ship.remove_meta(&"away")
	ship.visible = true
	ship.opacity = 1.0


## 停港：core 的停港标记，或人在港口格上（NPC 到达流程把舰队放到港口格；港口格不是海面）。
static func docked(world: WorldService, fleet: Fleet) -> bool:
	return (
		fleet.status_condition_4
		or (world != null and world.get_sea_cell_kind(NpcRules.position(fleet)) == 2)
	)


## 走一步时补间到 target，船头转向位移方向（steer 为 false 时不转：进港滑到泊位保持原船头）；
## 新出现、跳远或关动画时直接落位。目标没变时不打断正在走的补间。
## arriving（停港由假变真、之前画过）且泊位超过 MOVE_REACH 格时改走淡出淡入（RC-438，见 _fade_to）；
## 读档、跳格、换视窗（超过 STEP_SNAP_CELLS）照旧直接落位。
func _move(
	ship: Hd2dSeaShip,
	target: Vector3,
	drawn_before: bool,
	steer: bool = true,
	arriving: bool = false
) -> void:
	var running: Tween = ship.get_meta(&"move") if ship.has_meta(&"move") else null
	if running != null and running.is_valid():
		if ship.get_meta(&"goal", target) == target:
			return
		running.kill()
	if ship.opacity < 1.0:
		ship.opacity = 1.0
	var reach: float = ship.position.distance_to(target)
	var near: bool = reach <= MOVE_REACH * cell_meters
	if drawn_before and near and steer:
		steer_step(ship, ship.position, target, ship.heading)
	var animate: bool = drawn_before and step_seconds > 0.0 and is_inside_tree()
	if animate and not near and arriving and reach <= STEP_SNAP_CELLS * cell_meters:
		_fade_to(ship, target)
		return
	if not animate or not near:
		ship.position = target
		return
	var tween: Tween = create_tween()
	tween.tween_property(ship, ^"position", target, step_seconds)
	ship.set_meta(&"move", tween)
	ship.set_meta(&"goal", target)


## 远泊位进港：原位淡出、换到泊位、再淡入（船头不动）。中途目标变了由 _move 打断并恢复不透明。
func _fade_to(ship: Hd2dSeaShip, target: Vector3) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(ship, ^"opacity", 0.0, BERTH_FADE_SECONDS)
	tween.tween_property(ship, ^"position", target, 0.0)
	tween.tween_property(ship, ^"opacity", 1.0, BERTH_FADE_SECONDS)
	ship.set_meta(&"move", tween)
	ship.set_meta(&"goal", target)


## 当前画出的船节点（按 drawn 顺序）。
func ship_of(uid: int) -> Hd2dSeaShip:
	return _ships.get(uid, null)
