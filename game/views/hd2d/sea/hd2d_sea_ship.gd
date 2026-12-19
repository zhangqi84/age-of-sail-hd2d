# 海上一艘船（旗舰或 NPC 舰队）：按船型载入 3D 船模 original:ship_type:{n}:model，按航向转向，旗帜按国别着色。
# 船模约定（content/art/hd2d/sea/manifest.json）：船头朝 +X、船长 1 个模型单位、材质名 flag 的面为素白旗帜。
# 船长按场景描述 ships 段换算成格。没有船模（测试环境、素材缺失）时显示占位剪影公告板，接口不变。
# 海战视图（V5）用同一份船模与约定。
class_name Hd2dSeaShip
extends Node3D

const FLAG_MATERIAL: String = "flag"
## 画面船头转到新方向用的时长（秒，lerp_angle 匀速插过去）
const TURN_SECONDS: float = 0.15

## 随整棵树释放的船模：网格与材质攥到下一帧（见 release；RC1 预检，海上视图随阶段切换整棵释放时同样会报）。
static var _dying: Array[Resource] = []

var pennant: WindPennant
var ship_type: int = -1
var heading: int = 0
var flag_color: Color = Color.WHITE
## 船长（格），船模缩放用；占位剪影不缩放。
var length_cells: float = 1.0
var model: Node3D = null
var placeholder: Hd2dBillboard = null
## 画面船头（绕 Y 轴的弧度，约定同 yaw_for）。RC-098：海上跟船的实际位移方向转（steer），海流横漂、近岸改向时
## 也不横着走；heading 只记规则航向（规则、存档不动）。
var yaw: float = 0.0
## 整体不透明度 0–1（RC-438：远泊位进港原位淡出、泊位淡入）。船模、占位剪影一起淡，目标圈按它淡（Hd2dSeaWayfinding）。
var opacity: float = 1.0:
	set = set_opacity
## 扩展船可在 ships.pennant_roots 以模型资源 ID 指定网格局部挂点 [x,y,z]。
var _root_override: Vector3 = Vector3.INF
var _turn_from: float = 0.0
var _turn_to: float = 0.0
var _turn_left: float = 0.0


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or model == null:
		return
	_hold(model, _dying)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and not tree.process_frame.is_connected(_bury):
		tree.process_frame.connect(_bury, CONNECT_ONE_SHOT)


static func _bury() -> void:
	_dying.clear()


## 先显示占位剪影；拿到船型与解析器后调 show_type 换成船模。
func show_placeholder(color: Color) -> void:
	if placeholder == null:
		placeholder = Hd2dBillboard.new()
		placeholder.name = "Placeholder"
		add_child(placeholder)
	placeholder.show_texture(Hd2dPlaceholder.ship(color))
	placeholder.visible = model == null


## 换成船型 type_id 的船模；船型与旗色都没变时不重建。取不到船模时保留占位。
func show_type(resolver: ArtResolver, ships: Dictionary, type_id: int, flag: Color) -> void:
	LoadingPulse.beat()
	if type_id == ship_type and flag == flag_color and model != null:
		return
	ship_type = type_id
	flag_color = flag
	if model != null:
		pennant = null
		remove_child(model)
		release(model)
		model = null
	var scene: PackedScene = (
		resolver.resolve_model(model_id(type_id), &"hd2d") if resolver != null else null
	)
	if scene != null:
		model = scene.instantiate() as Node3D
	if model == null:
		if placeholder != null:
			placeholder.visible = true
		return
	model.name = "Model"
	length_cells = length_for(ships, type_id)
	var roots: Dictionary = Hd2dSceneDesc.section(ships, "pennant_roots")
	var custom: Variant = roots.get(String(model_id(type_id)))
	_root_override = Vector3.INF
	if custom is Array:
		var xyz: Array = custom
		if xyz.size() == 3 and xyz.all(func(v: Variant) -> bool: return v is float or v is int):
			var x: float = xyz[0]
			var y: float = xyz[1]
			var z: float = xyz[2]
			_root_override = Vector3(x, y, z)
	model.scale = Vector3.ONE * length_cells
	tint_flags(model, flag)
	add_child(model)
	if placeholder != null:
		placeholder.visible = false
	model.rotation.y = yaw
	if opacity < 1.0:
		set_opacity(opacity)


func show_flagship(
	resolver: ArtResolver,
	ships: Dictionary,
	info: Dictionary,
	wind: WindPennant.Wind,
	direction: int,
	snap: bool
) -> void:
	var flag: Color = Hd2dSceneDesc.color(ships, "player_flag", Hd2dSeaView.PLAYER_COLOR)
	show_type(resolver, ships, type_of(info, ships), flag)
	set_wind(wind)
	set_heading(direction, snap)


## 只有航行视图传入风场。靠泊、远离或降低画质时恢复该实例原有的国别旗。
func set_wind(wind: WindPennant.Wind) -> void:
	if wind == null:
		if pennant != null:
			pennant.unmount()
			release(pennant)
			pennant = null
	elif model != null:
		if pennant == null:
			pennant = WindPennant.mount(model, wind, flag_color, _root_override)
			if opacity < 1.0:
				set_opacity(opacity)
		else:
			pennant.mesh = WindPennant.strip(wind.tier)
			pennant.material_override = wind.paint_for(flag_color)


## 整船淡到 value（1 为不透明）：船下所有几何体的 transparency 一起设。
func set_opacity(value: float) -> void:
	opacity = clampf(value, 0.0, 1.0)
	for node: Node in find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).transparency = 1.0 - opacity


## 放掉船模（海战视图休眠时省显存），换回占位剪影；船型与旗色保留，再调 show_type 按原样重建。
func drop_model() -> void:
	if model != null:
		pennant = null
		remove_child(model)
		release(model)
		model = null
	if placeholder != null:
		placeholder.visible = true


## 释放船模（或含船模的节点）。#555：引擎释放渲染实例前会先刷新所有待更新的实例；同一帧刚建的船模
## （无头的 Dummy 渲染器下任何时候）仍在待更新列表里，而节点析构时旗帜的复制材质先于实例放掉，刷新时
## 就读到失效的材质，报 Parameter "material" is null。这里先攥住网格与材质，等节点释放完再放手。
static func release(node: Node) -> void:
	var keep: Array[Resource] = []
	_hold(node, keep)
	node.free()
	keep.clear()


static func _hold(node: Node, keep: Array[Resource]) -> void:
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node
		if mesh_node.material_override != null:
			keep.append(mesh_node.material_override)
		if mesh_node.mesh != null:
			keep.append(mesh_node.mesh)
			for index: int in mesh_node.mesh.get_surface_count():
				var own: Material = mesh_node.get_surface_override_material(index)
				if own != null:
					keep.append(own)
				var shared: Material = mesh_node.mesh.surface_get_material(index)
				if shared != null:
					keep.append(shared)
	for child: Node in node.get_children():
		_hold(child, keep)


## 航向 0–7（0 为北、顺时针每 45°）。船模船头朝 +X，绕 Y 轴转到航向；占位剪影只记方位。
## snap 为假时只记航向，画面船头由 steer 管。
func set_heading(value: int, snap: bool = true) -> void:
	heading = posmod(value, 8)
	set_meta(&"bearing", Hd2dSeaFleetLayer.bearing(heading))
	if snap:
		_turn_left = 0.0
		_turn_to = yaw_for(heading)
		_set_yaw(_turn_to)


## 画面船头在 TURN_SECONDS 内平滑转向 direction（世界 xz 平面，+x 东、+y 为 +z 南）；方向不变时不重新起转。
func steer(direction: Vector2) -> void:
	if direction.length_squared() < 1e-10:
		return
	var goal: float = atan2(-direction.y, direction.x)
	if absf(angle_difference(_turn_to, goal)) < 1e-4:
		return
	_turn_from = yaw
	_turn_to = goal
	_turn_left = TURN_SECONDS
	set_process(true)


## 画面船头转向 direction：snap 时立即到位（新画出的船），否则同 steer 平滑转过去。
func turn_to(direction: Vector2, snap: bool) -> void:
	if not snap:
		steer(direction)
		return
	if direction.length_squared() < 1e-10:
		return
	_turn_left = 0.0
	_turn_to = atan2(-direction.y, direction.x)
	_set_yaw(_turn_to)


## 画面船头的朝向（世界 xz 平面单位向量，+y 为 +z 南）。
func facing() -> Vector2:
	return Vector2(cos(yaw), -sin(yaw))


func _process(delta: float) -> void:
	# RC-443：逐帧日志分段 sea_ships（日志关着时不记）
	var started: int = FrameLog.begin()
	_process_body(delta)
	FrameLog.lap(&"sea_ships", started)


func _process_body(delta: float) -> void:
	if _turn_left <= 0.0:
		set_process(false)
		return
	_turn_left = maxf(0.0, _turn_left - delta)
	_set_yaw(lerp_angle(_turn_from, _turn_to, 1.0 - _turn_left / TURN_SECONDS))


func _set_yaw(value: float) -> void:
	yaw = value
	if model != null:
		model.rotation.y = yaw


## 船随浪：pose 为 Hd2dSeaSurface.ship_pose 的（浮起高度，纵摇，横摇）。只转船模，不动节点位置。
func set_pose(pose: Vector3) -> void:
	if model == null:
		return
	model.position.y = pose.x
	model.rotation.z = pose.y
	model.rotation.x = pose.z


static func model_id(type_id: int) -> StringName:
	return StringName("original:ship_type:%d:model" % type_id)


## 外观查询结果里的船型；缺项、不是数或为 −1（没有旗舰）时取场景描述的默认船型。
static func type_of(info: Dictionary, ships: Dictionary) -> int:
	var fallback: int = int(Hd2dSceneDesc.number(ships, "default_type", 0))
	var value: int = whole(info.get("ship_type"), -1)
	return value if value >= 0 else fallback


## 外观查询结果 → 旗色：affiliation 为 pirate 用 pirate_flag，为 nation 按 nation_flags[nation]，
## 其余（none、缺项、表里没有的国家）用 fallback。
static func flag_for(ships: Dictionary, info: Dictionary, fallback: Color) -> Color:
	var affiliation: Variant = info.get("affiliation", &"none")
	if affiliation is StringName or affiliation is String:
		var kind: String = str(affiliation)
		if kind == "pirate":
			return Hd2dSceneDesc.color(ships, "pirate_flag", fallback)
		if kind == "nation":
			return nation_flag(ships, whole(info.get("nation"), -1), fallback)
	return fallback


## 数值（JSON 的数可能是 float）→ 整数；不是数时用 fallback。
static func whole(raw: Variant, fallback: int) -> int:
	if raw is int:
		return raw
	if raw is float:
		var value: float = raw
		return int(value)
	return fallback


## 航向 → 绕 Y 轴的角度（弧度）：航向方向 (sin, −cos)（+z 为南），船头 +X 转过去。
static func yaw_for(value: int) -> float:
	var angle: float = posmod(value, 8) * PI / 4.0
	return atan2(cos(angle), sin(angle))


## 船长（格）：把 length_m 表里最短到最长的设计船长线性压到 min_cells–max_cells（用户 2026-10-22：
## 航行时船模整体偏小，全部明显放大，最小的船也要一眼看清；保留大小船的差别）。表里没有的船型取默认船型的长度。
static func length_for(ships: Dictionary, type_id: int) -> float:
	# 扩展船型独立选择显示档位，不改变原有船长的归一化区间。
	var extensions: Dictionary = ships.get("length_basis", {})
	type_id = whole(extensions.get(str(type_id)), type_id)
	var lengths: Variant = ships.get("length_m", [])
	var table: Array = lengths if lengths is Array else []
	var fallback: int = int(Hd2dSceneDesc.number(ships, "default_type", 0))
	var index: int = type_id if type_id >= 0 and type_id < table.size() else fallback
	var shortest: float = INF
	var longest: float = -INF
	for raw: Variant in table:
		if raw is int or raw is float:
			var value: float = raw
			shortest = minf(shortest, value)
			longest = maxf(longest, value)
	var low: float = Hd2dSceneDesc.number(ships, "min_cells", 1.5)
	var high: float = maxf(low, Hd2dSceneDesc.number(ships, "max_cells", 3.5))
	if index < 0 or index >= table.size() or not (table[index] is int or table[index] is float):
		return high
	var meters: float = table[index]
	if longest <= shortest:
		return high
	return lerpf(low, high, (meters - shortest) / (longest - shortest))


## 国别旗色：nation_flags[nation]，国别未知（负数或超出表）时用 fallback。
static func nation_flag(ships: Dictionary, nation: int, fallback: Color) -> Color:
	var raw: Variant = ships.get("nation_flags", [])
	var table: Array = raw if raw is Array else []
	if nation < 0 or nation >= table.size() or not table[nation] is String:
		return fallback
	var text: String = table[nation]
	return Color.from_string(text, fallback)


## 把船模里材质名为 flag 的面换成旗色（复制材质，不改共享的原材质）。
static func tint_flags(
	node: Node, color: Color, flags: Dictionary[Material, StandardMaterial3D] = {}
) -> void:
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node
		if mesh_node.mesh != null:
			for index: int in mesh_node.mesh.get_surface_count():
				var source: Material = mesh_node.mesh.surface_get_material(index)
				if source is StandardMaterial3D and source.resource_name == FLAG_MATERIAL:
					if not flags.has(source):
						var flag: StandardMaterial3D = (source as StandardMaterial3D).duplicate()
						flag.albedo_color = color
						flags[source] = flag
					mesh_node.set_surface_override_material(index, flags[source])
	for child: Node in node.get_children():
		tint_flags(child, color, flags)
