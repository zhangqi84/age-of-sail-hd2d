# hd2d.md §11.4 V5 BattleUnitLayer：list_visible_units → 每艘一条 3D 船模（复用海上的 Hd2dSeaShip 与船模约定），
# 船头按规则方向 d 转到邻格方向（看得出舷侧射界），脚下敌我识别环（我方蓝色实线、敌方红橙虚线），旗舰旁加旗徽。
# 船随海面同一组浪起伏；逐格移动、转向、沉没只是补间，规则位置以 core 为准。只读，不改状态、不抽随机。
class_name BattleUnitLayer
extends Node3D

const MARK_SHADER: Shader = preload("res://game/views/hd2d/battle/battle_mark.gdshader")
## 转向角速度（弧度/秒，动画速度 1 时）。
const TURN_SPEED: float = 4.5
const MODE_ALLY: int = 0
const MODE_ENEMY: int = 1
const MODE_FLAGSHIP: int = 2
const MODE_HULL: int = 3
const RigDamage = preload("battle_rig_damage.gd")
const WEAR_SHADER: Shader = preload("battle_ship_wear.gdshader")
## 受损时不烧的船模材质（帆、旗、缆绳），名称取自船模 glb。
const SPARED_MATERIALS: Array[String] = ["canvas", "flag", "rope", "linen", "silk"]

static var _trail_cache: ImageTexture

var projection: BattleHexProjection = BattleHexProjection.new()
var terrain: BattleTerrain
var resolver: ArtResolver
## Hd2dSeaShip.show_type 用的船长表（换算到世界单位）与最短船长。
var ships: Dictionary = {}
var min_length: float = 1.6
## 船随浪摇摆的放大倍数（battle.json ships.sway_gain，打磨第二档）：静止时也看得出船浮在水上。
var sway_gain: float = 1.0
## 船身吃水投影与白沫的不透明度（ships.hull_foam）；0 不画。
var hull_alpha: float = 0.0
var ally_color: Color = Color("4fa3ff")
var enemy_color: Color = Color("ff7a3d")
## 友军援军的底圈色（RC-270：与我方同形、换色）。
var friend_color: Color = Color("5fd08a")
var flagship_color: Color = Color("f2c14e")
var animation_speed: float = 1.0
## uid → Entry
var entries: Dictionary = {}
var _decals: Dictionary = {}
var _time: float = 0.0


class Entry:
	extends RefCounted
	var uid: int = -1
	var root: Node3D
	var ship: Hd2dSeaShip
	var ring: MeshInstance3D
	var flag: MeshInstance3D
	## 船身吃水的淡投影与白沫（挂在船节点下，随偏航转）。
	var hull: MeshInstance3D
	## 规则格与方向（core 最近一次给的）。
	var cell: Vector2i = Vector2i.ZERO
	var direction: int = 0
	var side: int = 0
	var ally: bool = true
	var durability: int = 0
	var max_durability: int = 0
	## 当前画面上的偏航角与目标偏航角。
	var yaw: float = 0.0
	var yaw_target: float = 0.0
	var length: float = 1.0
	## 移动计划中的预览格与方向（combat.move_preview）；x < 0 表示没有预览。
	var preview_cell: Vector2i = Vector2i(-1, -1)
	var preview_direction: int = 0
	## 正在补间（移动、沉没）或等着补间时 show_units 不改位置。
	var busy: bool = false
	var sinking: bool = false
	## 受损外观的乘色层（battle_ship_wear.gdshader），第一次受损时建。
	var wear: ShaderMaterial
	var damage: Dictionary[int,RigDamage] = {}


func configure(
	hex: BattleHexProjection, ground: BattleTerrain, art: ArtResolver, ship_desc: Dictionary
) -> void:
	projection = hex
	terrain = ground
	resolver = art
	ships = ship_desc
	min_length = Hd2dSceneDesc.number(ship_desc, "min_units", min_length)
	sway_gain = Hd2dSceneDesc.number(ship_desc, "sway_gain", sway_gain)
	hull_alpha = Hd2dSceneDesc.number(ship_desc, "hull_foam", hull_alpha)
	ally_color = Hd2dSceneDesc.color(ship_desc, "ally_ring", ally_color)
	enemy_color = Hd2dSceneDesc.color(ship_desc, "enemy_ring", enemy_color)
	friend_color = Hd2dSceneDesc.color(ship_desc, "friend_ring", friend_color)
	flagship_color = Hd2dSceneDesc.color(ship_desc, "flagship_mark", flagship_color)
	for key: String in ["side_ally", "side_enemy", "flagship"]:
		var texture: Texture2D = null
		if resolver != null:
			texture = resolver.resolve(BattleGrid.id_for(key), &"hd2d") as Texture2D
		_decals[key] = texture


## 同步可见单位，按 BattleUnit.id() 区分。looks：id → {"type": 船型, "flag": 旗色, "ally": 是否我方阵营,
## "own": 是否玩家自己的舰队；同阵营而非自己的是友军援军}。
## 不再可见的船移除（正在沉没的除外，沉没补间结束后自己移除）。
func show_units(units: Array[BattleUnit], looks: Dictionary) -> void:
	var seen: Dictionary = {}
	for unit: BattleUnit in units:
		seen[unit.id()] = true
		var look: Dictionary = looks.get(unit.id(), {})
		var entry: Entry = entries.get(unit.id())
		if entry == null:
			entry = _create(unit, look)
		entry.side = unit.side
		entry.durability = unit.durability
		entry.max_durability = unit.max_durability
		_style(entry, look, unit.ordinal == 0)
		if entry.busy:
			continue
		var turned: bool = entry.direction != unit.direction
		entry.cell = unit.position
		entry.direction = unit.direction
		var shown: Vector2i = entry.preview_cell if entry.preview_cell.x >= 0 else unit.position
		var heading: int = entry.preview_direction if entry.preview_cell.x >= 0 else unit.direction
		entry.root.position = projection.center(shown)
		entry.yaw_target = BattleHexProjection.yaw(heading)
		if not turned or animation_speed <= 0.0:
			entry.yaw = entry.yaw_target
	for uid: int in entries.keys():
		var entry: Entry = entries[uid]
		if not seen.has(uid) and not entry.sinking:
			_remove(uid)


func has_unit(uid: int) -> bool:
	return entries.has(uid)


## 船中心的世界坐标（找不到时为原点）。
func unit_point(uid: int) -> Vector3:
	var entry: Entry = entries.get(uid)
	return entry.root.global_position if entry != null else Vector3.ZERO


## 船头方向（平面单位向量）。
func unit_forward(uid: int) -> Vector2:
	var entry: Entry = entries.get(uid)
	if entry == null:
		return Vector2(1, 0)
	return Vector2(cos(entry.yaw), -sin(entry.yaw))


func unit_length(uid: int) -> float:
	var entry: Entry = entries.get(uid)
	return entry.length if entry != null else 1.0


## 船宽的一半（世界单位，落水点避开船身用）：船模包围盒在船节点坐标里水平两边取较短的一边；
## 没有船模时按船长的 0.15 估。
func unit_half_beam(uid: int) -> float:
	var entry: Entry = entries.get(uid)
	if entry == null:
		return projection.cell_size * 0.15
	var box: AABB = _model_box(entry)
	if box.size == Vector3.ZERO:
		return entry.length * 0.15
	return minf(box.size.x, box.size.z) * 0.5


## 船身连桅的可见高度（世界单位，特效按船高定尺寸用）：船模各网格包围盒在船节点坐标里的合并高度；
## 没有船模（占位剪影）时按船长的 0.8 估。
func unit_height(uid: int) -> float:
	var entry: Entry = entries.get(uid)
	if entry == null:
		return projection.cell_size * 0.8
	var box: AABB = _model_box(entry)
	return box.size.y if box.size != Vector3.ZERO else entry.length * 0.8


## 船模各网格包围盒在船节点坐标里的合并（没有船模或不在场景树里时为空）。
func _model_box(entry: Entry) -> AABB:
	var box: AABB = AABB()
	if entry.ship.model == null or not entry.ship.is_inside_tree():
		return box
	var first: bool = true
	var inverse: Transform3D = entry.ship.global_transform.affine_inverse()
	for node: Node in entry.ship.model.find_children("*", "VisualInstance3D", true, false):
		var visual: VisualInstance3D = node
		var local: AABB = inverse * visual.global_transform * visual.get_aabb()
		box = local if first else box.merge(local)
		first = false
	return box


## 移动计划中的预览（combat.move_preview）：船画在预览格并转到预览方向；point 为 (-1, -1) 时回到规则格。
func preview(uid: int, point: Vector2i, direction: int) -> void:
	var entry: Entry = entries.get(uid)
	if entry == null or entry.busy:
		return
	entry.preview_cell = point
	entry.preview_direction = direction
	var cell: Vector2i = point if point.x >= 0 else entry.cell
	var heading: int = direction if point.x >= 0 else entry.direction
	entry.root.position = projection.center(cell)
	entry.yaw_target = BattleHexProjection.yaw(heading)
	if animation_speed <= 0.0:
		entry.yaw = entry.yaw_target


## 撤掉全部移动预览，船回到规则格。
func clear_previews() -> void:
	for uid: int in entries:
		var entry: Entry = entries[uid]
		if entry.preview_cell.x >= 0:
			preview(uid, Vector2i(-1, -1), entry.direction)


## 扣住一艘船：之后的 show_units 不改它的位置与朝向，等 move_along 从原规则格补间过去。
## core 先改位置再发 combat.moved，快照里已是终点，不扣住的话船会先跳到终点。
func hold(uid: int) -> void:
	var entry: Entry = entries.get(uid)
	if entry != null:
		entry.busy = true


## combat.moved：从规则格起沿 positions 逐格滑行（每格 step_seconds 秒），途中按步向转向，最后转到 direction。
## positions 不含起点；原地转向时同一格会重复出现。
func move_along(uid: int, positions: Array, direction: int, step_seconds: float) -> void:
	var entry: Entry = entries.get(uid)
	if entry == null:
		return
	entry.busy = true
	entry.preview_cell = Vector2i(-1, -1)
	var previous: Vector2i = entry.cell
	for raw: Variant in positions:
		if not raw is Vector2i:
			continue
		var cell: Vector2i = raw
		var step: int = BattleHexProjection.step_direction(previous, cell)
		if step >= 0:
			entry.yaw_target = BattleHexProjection.yaw(step)
		var target: Vector3 = projection.center(cell)
		if step_seconds > 0.0 and is_inside_tree():
			var start: Vector3 = entry.root.position
			var slide: Callable = _slide.bind(entry, start, target)
			var tween: Tween = create_tween()
			tween.tween_method(slide, 0.0, 1.0, step_seconds)
			await tween.finished
			if not is_instance_valid(entry.root):
				return
		entry.root.position = target
		previous = cell
	entry.cell = previous
	entry.direction = direction
	entry.yaw_target = BattleHexProjection.yaw(direction)
	if step_seconds <= 0.0:
		entry.yaw = entry.yaw_target
	entry.busy = false
	if terrain != null:
		terrain.set_wake(
			Vector2(entry.root.position.x, entry.root.position.z),
			unit_forward(uid),
			entry.length,
			0.0
		)


func _slide(weight: float, entry: Entry, start: Vector3, target: Vector3) -> void:
	# 补间挂在船只层上，滑行途中船被移除（沉没、画面收起）时不再写已释放的船节点。
	if not is_instance_valid(entry.root):
		return
	entry.root.position = start.lerp(target, weight)
	if terrain != null:
		var point: Vector2 = Vector2(entry.root.position.x, entry.root.position.z)
		terrain.set_wake(point, Vector2(cos(entry.yaw), -sin(entry.yaw)), entry.length, 0.8)


## combat.ship_sunk：船倾斜、下沉（seconds 秒），结束后移除。动画速度 0 时立即移除。
## look 给了横倾段（heel_share > 0）时先横倾、再船头扎下去（打磨第 11 项）；倾角按 look。
func sink(uid: int, seconds: float, look: BattleSinkFx = null) -> void:
	var entry: Entry = entries.get(uid)
	if entry == null:
		return
	entry.busy = true
	entry.sinking = true
	entry.ring.visible = false
	entry.flag.visible = false
	if seconds > 0.0 and is_inside_tree():
		var heel: float = deg_to_rad(look.heel_degrees if look != null else 18.0)
		var pitch: float = deg_to_rad(look.pitch_degrees if look != null else 28.0)
		var first: float = seconds * (look.heel_share if look != null else 0.0)
		var tween: Tween = create_tween()
		tween.set_parallel(true)
		if first > 0.0:
			# 第一段：横倾、略沉，船身还在水面上；chain 之后第二段整体接在它后面。
			tween.tween_property(entry.ship, "rotation:z", -heel, first).set_ease(Tween.EASE_OUT)
			tween.tween_property(entry.ship, "position:y", -entry.length * 0.12, first)
			tween.chain()
		else:
			tween.tween_property(entry.ship, "rotation:z", -heel, seconds)
		tween.tween_property(entry.ship, "rotation:x", pitch, seconds - first).set_ease(
			Tween.EASE_IN
		)
		(
			tween
			. tween_property(entry.ship, "position:y", -entry.length * 0.9, seconds - first)
			. set_ease(Tween.EASE_IN)
		)
		await tween.finished
	if entries.get(uid) == entry:
		_remove(uid)


## A2 帧 12（V7 离场淡出）：撤退的船朝场外驶出 cells 格，不透明度 1→0.45→0，身后留白色航迹，放完移除。
## 返回补间（跳过时由调用方快进）；动画速度 0 或不在树上时立即移除并返回 null。
func leave_field(uid: int, step: Vector2i, cells: int, seconds: float) -> Tween:
	var entry: Entry = entries.get(uid)
	if entry == null:
		return null
	entry.busy = true
	# 规则层已把船标为离场，show_units 不再列它；演出放完前别被当成消失的船直接移走。
	entry.sinking = true
	if seconds <= 0.0 or not is_inside_tree():
		_remove(uid)
		return null
	var start: Vector3 = entry.root.position
	var target: Vector3 = projection.center(entry.cell + step * cells)
	var way: Vector2 = Vector2(target.x - start.x, target.z - start.z)
	if way.length() > 0.0:
		entry.yaw_target = atan2(-way.y, way.x)
	var parts: Array[GeometryInstance3D] = []
	for node: Node in entry.root.find_children("*", "GeometryInstance3D", true, false):
		if node != entry.ring:
			parts.append(node as GeometryInstance3D)
	var trail: MeshInstance3D = _trail()
	add_child(trail)
	var ring: ShaderMaterial = entry.ring.material_override as ShaderMaterial
	var tint: Color = Color.WHITE
	var raw: Variant = ring.get_shader_parameter("tint") if ring != null else null
	if raw is Color:
		tint = raw
	var fade: Callable = _fade_out.bind(entry, start, target, parts, trail, tint)
	var tween: Tween = create_tween()
	tween.tween_method(fade, 0.0, 1.0, seconds)
	tween.finished.connect(_left.bind(uid, entry, trail, tint))
	return tween


## 离场航迹（V7 白色航迹）：像水痕的一道白沫，靠船一端浓、两端渐隐，越往后越宽越淡（向两侧扩散）。
static func _trail() -> MeshInstance3D:
	var trail: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE
	trail.mesh = plane
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.albedo_texture = _trail_texture()
	trail.material_override = material
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.visible = false
	return trail


## 航迹贴图（横向 u：0 起点、1 船尾；纵向 v：横截面）：截面是高斯白沫，宽度从船尾向起点张开；
## 纵向两端平滑淡出，中段带几道顺流的细纹，免得像一条平直白带。生成一次后缓存。
static func _trail_texture() -> ImageTexture:
	if _trail_cache != null:
		return _trail_cache
	var width: int = 192
	var height: int = 48
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	for x: int in width:
		var u: float = float(x) / float(width - 1)
		var along: float = smoothstep(0.0, 0.55, u) * (1.0 - smoothstep(0.9, 1.0, u))
		var spread: float = lerpf(0.42, 0.14, u)
		for y: int in height:
			var v: float = (float(y) / float(height - 1) - 0.5) / spread
			var across: float = exp(-v * v * 2.2)
			var streak: float = 0.78 + 0.22 * sin(v * 9.0 + u * 5.0)
			var alpha: float = clampf(along * across * streak * 0.9, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	_trail_cache = ImageTexture.create_from_image(image)
	return _trail_cache


func _fade_out(
	weight: float,
	entry: Entry,
	start: Vector3,
	target: Vector3,
	parts: Array[GeometryInstance3D],
	trail: MeshInstance3D,
	tint: Color
) -> void:
	if not is_instance_valid(entry.root):
		return
	entry.root.position = start.lerp(target, ease(weight, -1.6))
	var alpha: float = (
		lerpf(1.0, 0.45, weight * 2.0) if weight < 0.5 else lerpf(0.45, 0.0, weight * 2.0 - 1.0)
	)
	for part: GeometryInstance3D in parts:
		if is_instance_valid(part):
			part.transparency = 1.0 - alpha
	var ring: ShaderMaterial = entry.ring.material_override as ShaderMaterial
	if ring != null:
		ring.set_shader_parameter("tint", Color(tint, tint.a * alpha))
	# 航迹从起点拉到船尾，船走远了它也跟着淡（不随船完全消失前先没）。
	var forward: Vector3 = Vector3(cos(entry.yaw), 0.0, -sin(entry.yaw))
	var stern: Vector3 = entry.root.position - forward * entry.length * 0.35
	var span: Vector3 = Vector3(stern.x - start.x, 0.0, stern.z - start.z)
	if is_instance_valid(trail) and span.length() > 0.05:
		trail.visible = true
		trail.position = Vector3((start.x + stern.x) * 0.5, 0.06, (start.z + stern.z) * 0.5)
		trail.rotation = Vector3(0.0, atan2(-span.z, span.x), 0.0)
		trail.scale = Vector3(span.length(), 1.0, entry.length * 0.55)
		var material: StandardMaterial3D = trail.material_override as StandardMaterial3D
		material.albedo_color = Color(1, 1, 1, minf(1.0, alpha * 2.0))
	if terrain != null:
		var point: Vector2 = Vector2(entry.root.position.x, entry.root.position.z)
		terrain.set_wake(point, Vector2(cos(entry.yaw), -sin(entry.yaw)), entry.length, 0.8)


func _left(uid: int, entry: Entry, trail: MeshInstance3D, tint: Color) -> void:
	if is_instance_valid(trail):
		trail.queue_free()
	if terrain != null and is_instance_valid(entry.root):
		var point: Vector2 = Vector2(entry.root.position.x, entry.root.position.z)
		terrain.set_wake(point, Vector2(cos(entry.yaw), -sin(entry.yaw)), entry.length, 0.0)
	if is_instance_valid(entry.root):
		# 船模回收后会被别的船复用：先把淡出改回不透明、底圈改回原色。
		for node: Node in entry.root.find_children("*", "GeometryInstance3D", true, false):
			(node as GeometryInstance3D).transparency = 0.0
		var ring: ShaderMaterial = entry.ring.material_override as ShaderMaterial
		if ring != null:
			ring.set_shader_parameter("tint", tint)
	if entries.get(uid) == entry:
		_remove(uid)


## 耐久比（0–1）；冒烟、着火阈值由特效播放器按场景描述判断。
func durability_ratio(uid: int) -> float:
	var entry: Entry = entries.get(uid)
	if entry == null or entry.max_durability <= 0:
		return 1.0
	return clampf(float(entry.durability) / float(entry.max_durability), 0.0, 1.0)


func ship_node(uid: int) -> Hd2dSeaShip:
	var entry: Entry = entries.get(uid)
	return entry.ship if entry != null else null


func _create(unit: BattleUnit, look: Dictionary) -> Entry:
	var entry: Entry = Entry.new()
	entry.uid = unit.id()
	entry.cell = unit.position
	entry.direction = unit.direction
	entry.yaw = BattleHexProjection.yaw(unit.direction)
	entry.yaw_target = entry.yaw
	entry.root = Node3D.new()
	entry.root.name = "Unit%d" % unit.id()
	entry.root.position = projection.center(unit.position)
	add_child(entry.root)
	entry.ring = _mark(projection.cell_size * 1.15)
	entry.root.add_child(entry.ring)
	entry.flag = _mark(projection.cell_size * 0.34)
	entry.flag.position = Vector3(0.46, 0.0, 0.34) * projection.cell_size
	entry.root.add_child(entry.flag)
	entry.ship = Hd2dSeaShip.new()
	entry.ship.name = "Ship"
	entry.root.add_child(entry.ship)
	entry.hull = _mark(1.0)
	entry.hull.name = "HullFoam"
	var hull: ShaderMaterial = entry.hull.material_override
	hull.set_shader_parameter("mode", MODE_HULL)
	hull.set_shader_parameter("tint", Color(1.0, 1.0, 1.0, hull_alpha))
	hull.set_shader_parameter("lift", 0.03)
	entry.ship.add_child(entry.hull)
	entry.ship.show_placeholder(_ring_color(look))
	var type_id: int = look.get("type", -1)
	var flag_color: Color = look.get("flag", Color.WHITE)
	entry.ship.show_type(resolver, ships, type_id, flag_color)
	# 船模本身朝 +X（航向 2 = 东不转），船身偏航由 Ship 节点转。
	entry.ship.set_heading(2)
	_fit(entry)
	entry.length = (
		entry.ship.model.scale.x if entry.ship.model != null else projection.cell_size * 0.8
	)
	_fit_hull(entry)
	entries[unit.id()] = entry
	return entry


## 吃水投影与白沫按船长拉伸（白沫圈落在船舷外：船宽约为船长的 0.3），沉没时收起。
func _fit_hull(entry: Entry) -> void:
	entry.hull.visible = hull_alpha > 0.0 and not entry.sinking
	entry.hull.scale = Vector3(entry.length * 1.5, 1.0, entry.length * 0.6)


## 受损外观（打磨第二档）：amount 0–1，船模的船体各面在原材质后多画一遍乘色的焦黑斑块；帆、旗、缆绳
## （SPARED_MATERIALS）保持原色（用户 2026-10-27 定：只焦黑船体）。0 时斑块收起。船模重建（换船型、
## 单挑回来）后下一次调用会重新挂上。
func set_wear(uid: int, amount: float) -> void:
	var entry: Entry = entries.get(uid)
	if entry == null or entry.ship.model == null:
		return
	if amount <= 0.0 and entry.wear == null:
		return
	if entry.wear == null:
		entry.wear = ShaderMaterial.new()
		entry.wear.shader = WEAR_SHADER
		entry.wear.set_shader_parameter("seed", float(posmod(uid, 97)))
	entry.wear.set_shader_parameter("wear", clampf(amount, 0.0, 1.0))
	var live: Dictionary[int, bool] = {}
	for node: Node in entry.ship.model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var id: int = part.get_instance_id()
		live[id] = true
		if not entry.damage.has(id):
			entry.damage[id] = RigDamage.new()
		_scorch_hull(part, entry.wear)
		entry.damage[id].apply(part, clampf(amount, 0, 1), uid)
	for cached_id: int in entry.damage.keys():
		if not live.has(cached_id):
			entry.damage.erase(cached_id)


static func is_scorched(mat: Material, wear: ShaderMaterial) -> bool:
	if mat == null:
		return false
	return mat.next_pass == wear or RigDamage.has_folded_wear(mat)


## 船体各面换成自带 next_pass 焦黑层的材质副本（不改共享的原材质）；已挂过的面不重复复制。
static func _scorch_hull(mesh_node: MeshInstance3D, wear: ShaderMaterial) -> void:
	if mesh_node.mesh == null:
		return
	for index: int in mesh_node.mesh.get_surface_count():
		var current: Material = mesh_node.get_surface_override_material(index)
		if current == null:
			current = mesh_node.mesh.surface_get_material(index)
		if current == null or current.resource_name in SPARED_MATERIALS:
			continue
		if current.next_pass == wear or RigDamage.is_damage_material(current):
			continue
		var scorched: Material = current.duplicate()
		scorched.resource_name = current.resource_name
		scorched.next_pass = wear
		mesh_node.set_surface_override_material(index, scorched)


func _fit(entry: Entry) -> void:
	if entry.ship.model != null and entry.ship.model.scale.x < min_length:
		entry.ship.model.scale = Vector3.ONE * min_length


## 单挑期间（海战视图休眠，线 6 10-25 显存）放掉各船船模；restore_models 按原船型、旗色重建。
func release_models() -> void:
	for uid: int in entries:
		var entry: Entry = entries[uid]
		entry.damage.clear()
		entry.ship.drop_model()


func restore_models() -> void:
	for uid: int in entries:
		var entry: Entry = entries[uid]
		entry.ship.show_type(resolver, ships, entry.ship.ship_type, entry.ship.flag_color)
		_fit(entry)


func _style(entry: Entry, look: Dictionary, flagship: bool) -> void:
	var ally: bool = look.get("ally", true)
	entry.ally = ally
	var ring: ShaderMaterial = entry.ring.material_override
	var key: String = "side_ally" if ally else "side_enemy"
	ring.set_shader_parameter("mode", MODE_ALLY if ally else MODE_ENEMY)
	ring.set_shader_parameter("tint", _ring_color(look))
	_decal(ring, key)
	entry.ring.visible = not entry.sinking
	var mark: ShaderMaterial = entry.flag.material_override
	mark.set_shader_parameter("mode", MODE_FLAGSHIP)
	mark.set_shader_parameter("tint", flagship_color)
	_decal(mark, "flagship")
	entry.flag.visible = flagship and not entry.sinking


## 底圈色：我方、友军援军、敌方三色（looks 的 ally 为同阵营、own 为玩家自己的舰队）。
func _ring_color(look: Dictionary) -> Color:
	if not look.get("ally", true):
		return enemy_color
	return ally_color if look.get("own", true) else friend_color


func _decal(material: ShaderMaterial, key: String) -> void:
	var texture: Texture2D = _decals.get(key)
	material.set_shader_parameter("use_decal", texture != null)
	if texture != null:
		material.set_shader_parameter("decal", texture)


func _mark(size: float) -> MeshInstance3D:
	var mark: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(size, size)
	plane.subdivide_width = 3
	plane.subdivide_depth = 3
	mark.mesh = plane
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = MARK_SHADER
	mark.material_override = material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark


func _remove(uid: int) -> void:
	var entry: Entry = entries.get(uid)
	entries.erase(uid)
	if entry != null and is_instance_valid(entry.root):
		remove_child(entry.root)
		Hd2dSeaShip.release(entry.root)


func _process(delta: float) -> void:
	_time += delta
	var waves: Dictionary = terrain.wave_uniforms() if terrain != null else {}
	var step: float = TURN_SPEED * delta * maxf(animation_speed, 0.0)
	for uid: int in entries:
		var entry: Entry = entries[uid]
		if animation_speed <= 0.0:
			entry.yaw = entry.yaw_target
		else:
			var delta_yaw: float = BattleHexProjection.turn_delta(entry.yaw, entry.yaw_target)
			entry.yaw += clampf(delta_yaw, -step, step)
		entry.ship.rotation.y = entry.yaw
		if terrain != null and not entry.sinking:
			var point: Vector2 = Vector2(entry.root.position.x, entry.root.position.z)
			entry.ship.set_pose(
				terrain.ship_pose(point, unit_forward(uid), entry.length) * sway_gain
			)
		_fit_hull(entry)
		for mark: MeshInstance3D in [entry.ring, entry.flag, entry.hull]:
			var material: ShaderMaterial = mark.material_override
			material.set_shader_parameter("time", _time)
			for key: String in waves:
				material.set_shader_parameter(key, waves[key])
