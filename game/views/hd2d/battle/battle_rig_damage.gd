# 只替换当前舰船的表面材质。共享模型、贴图与其他船不变。修好或切换模型时恢复原覆盖。
extends RefCounted

const CUT = preload("battle_rig_damage.gdshader")
const WEAR = preload("battle_ship_wear.gdshader")
const SAILS := ["canvas", "linen"]
const RIG := ["spar", "rope", "flag", "bamboo", "silk", "oak", "teak"]
const HULL := ["hull_side", "strakes", "paint_gold", "port_frame", "port_lid", "red", "gold", "ink"]
var _original: Dictionary[int,Material] = {}
var _mesh: MeshInstance3D
var _amount: float = -1


func apply(part: MeshInstance3D, amount: float, uid: int) -> void:
	if not is_instance_valid(_mesh) or _mesh != part:
		_original.clear()
		_mesh = part
		_amount = -1
	if is_equal_approx(amount, _amount):
		return
	_amount = amount
	for index: int in part.mesh.get_surface_count():
		var current := part.get_active_material(index)
		if current == null:
			continue
		var name: String = current.resource_name
		var sail: bool = name in SAILS
		var hull: bool = name in HULL
		var active: bool = (
			(sail and amount > 0.20) or (hull and amount > 0.38) or (name in RIG and amount > 0.65)
		)
		if not active:
			if _original.has(index):
				part.set_surface_override_material(index, _original[index])
				_original.erase(index)
			continue
		if _original.has(index):
			var active_mat := current as ShaderMaterial
			active_mat.set_shader_parameter("damage", amount)
			if active_mat.get_shader_parameter("has_wear"):
				active_mat.set_shader_parameter("wear", _wear_of(_original[index], amount))
			continue
		if not current is BaseMaterial3D:
			continue
		var base := current as BaseMaterial3D
		var wear_pass := _wear_pass(current.next_pass)
		_original[index] = part.get_surface_override_material(index)
		var mat := ShaderMaterial.new()
		mat.shader = CUT
		mat.resource_name = name
		# 焦黑折叠至首遍 discard 之后，清空第二遍 next_pass，彻底消除孔洞和断桅后方染色。
		mat.next_pass = null if wear_pass != null else current.next_pass
		var ship_seed: float = float(posmod(uid, 97))
		mat.set_shader_parameter("tint", base.albedo_color)
		mat.set_shader_parameter("cloth", base.albedo_texture)
		mat.set_shader_parameter("rough", base.roughness)
		mat.set_shader_parameter("seed", ship_seed)
		mat.set_shader_parameter("height", part.mesh.get_aabb().end.y)
		mat.set_shader_parameter("damage", amount)
		mat.set_shader_parameter("hull", hull)
		mat.set_shader_parameter("sail", sail)
		mat.set_shader_parameter("has_wear", wear_pass != null)
		if wear_pass != null:
			mat.set_shader_parameter("wear", _wear_value(wear_pass, amount))
			mat.set_shader_parameter("wear_seed", _float_param(wear_pass, "seed", ship_seed))
			mat.set_shader_parameter("wear_scale", _float_param(wear_pass, "scale", 3.0))
			var scorch: Variant = wear_pass.get_shader_parameter("scorch")
			if scorch is Color:
				mat.set_shader_parameter("scorch", scorch)
		part.set_surface_override_material(index, mat)


static func is_damage_material(mat: Material) -> bool:
	var sm := mat as ShaderMaterial
	return sm != null and sm.shader == CUT


static func has_folded_wear(mat: Material) -> bool:
	if not is_damage_material(mat):
		return false
	var flag: Variant = (mat as ShaderMaterial).get_shader_parameter("has_wear")
	return flag is bool and flag


## 预热节点：仅在所属视口实际可绘制 3D 时扣减帧数，满两帧才回调完成并自毁；提前离树或释放即断连，不误判已完成。
class _PrimeNode:
	extends Node3D
	var _frames: int = 2
	var _on_done: Callable

	func _ready() -> void:
		if not RenderingServer.frame_post_draw.is_connected(_on_post_draw):
			RenderingServer.frame_post_draw.connect(_on_post_draw)

	func _exit_tree() -> void:
		if RenderingServer.frame_post_draw.is_connected(_on_post_draw):
			RenderingServer.frame_post_draw.disconnect(_on_post_draw)

	func _on_post_draw() -> void:
		if not _can_render():
			return
		_frames -= 1
		if _frames <= 0:
			if RenderingServer.frame_post_draw.is_connected(_on_post_draw):
				RenderingServer.frame_post_draw.disconnect(_on_post_draw)
			if _on_done.is_valid():
				_on_done.call()
			queue_free()

	func _can_render() -> bool:
		if not is_inside_tree() or not is_visible_in_tree():
			return false
		var vp: Viewport = get_viewport()
		if vp == null or vp.disable_3d:
			return false
		if vp is SubViewport:
			var svp: SubViewport = vp
			if (
				svp.render_target_update_mode == SubViewport.UPDATE_DISABLED
				or svp.size.x <= 0
				or svp.size.y <= 0
			):
				return false
			var cur: Node = svp.get_parent()
			while cur != null:
				if (
					(cur is CanvasItem and not (cur as CanvasItem).visible)
					or (cur is CanvasLayer and not (cur as CanvasLayer).visible)
				):
					return false
				cur = cur.get_parent()
		return true


static func can_render_3d(node: Node3D) -> bool:
	if node == null or not node.is_inside_tree() or not node.is_visible_in_tree():
		return false
	var vp: Viewport = node.get_viewport()
	if vp == null or vp.disable_3d:
		return false
	if vp is SubViewport:
		var svp: SubViewport = vp
		if (
			svp.render_target_update_mode == SubViewport.UPDATE_DISABLED
			or svp.size.x <= 0
			or svp.size.y <= 0
		):
			return false
		var cur: Node = svp.get_parent()
		while cur != null:
			if (
				(cur is CanvasItem and not (cur as CanvasItem).visible)
				or (cur is CanvasLayer and not (cur as CanvasLayer).visible)
			):
				return false
			cur = cur.get_parent()
	return true


## 开战时在画面内放极小预热面，提前编译船损裁切（含首遍焦黑与阴影通道）及完整船体焦黑管线，避免首击卡顿。
## 仅在所属视口实际可绘制 3D 时启动，绘制两帧后才经 on_done 标为完成；无头模式直接回调完成不建节点。
static func prime(parent: Node3D, point: Vector3, on_done: Callable = Callable()) -> Node3D:
	if DisplayServer.get_name() == "headless":
		if on_done.is_valid():
			on_done.call()
		return null
	if not can_render_3d(parent):
		return null
	var holder := _make_prime_holder(point, on_done)
	parent.add_child(holder)
	return holder


static func _make_prime_holder(point: Vector3, on_done: Callable = Callable()) -> Node3D:
	var holder := _PrimeNode.new()
	holder.name = "DamagePrime"
	holder.position = point
	holder.scale = Vector3.ONE * 0.001
	holder._on_done = on_done

	var cut_quad := QuadMesh.new()
	var cut_mat := ShaderMaterial.new()
	cut_mat.shader = CUT
	cut_mat.set_shader_parameter("damage", 0.5)
	cut_mat.set_shader_parameter("height", 1.0)
	cut_mat.set_shader_parameter("hull", true)
	cut_mat.set_shader_parameter("sail", false)
	cut_mat.set_shader_parameter("has_wear", true)
	cut_mat.set_shader_parameter("wear", 0.5)
	cut_quad.material = cut_mat
	var cut_node := MeshInstance3D.new()
	cut_node.name = "CutPrime"
	cut_node.mesh = cut_quad
	cut_node.extra_cull_margin = 16384.0
	cut_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(cut_node)

	var wear_quad := QuadMesh.new()
	var base_mat := StandardMaterial3D.new()
	var wear_mat := ShaderMaterial.new()
	wear_mat.shader = WEAR
	wear_mat.set_shader_parameter("wear", 0.5)
	base_mat.next_pass = wear_mat
	wear_quad.material = base_mat
	var wear_node := MeshInstance3D.new()
	wear_node.name = "WearPrime"
	wear_node.mesh = wear_quad
	wear_node.extra_cull_margin = 16384.0
	wear_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	holder.add_child(wear_node)
	return holder


static func _wear_pass(pass_mat: Material) -> ShaderMaterial:
	var sm := pass_mat as ShaderMaterial
	if sm != null and sm.shader == WEAR:
		return sm
	return null


static func _float_param(sm: ShaderMaterial, key: StringName, fallback: float) -> float:
	var value: Variant = sm.get_shader_parameter(key)
	if value is float or value is int:
		var v: float = value
		return v
	return fallback


static func _wear_value(wear_pass: ShaderMaterial, fallback: float) -> float:
	return clampf(_float_param(wear_pass, "wear", fallback), 0.0, 1.0)


static func _wear_of(original: Material, fallback: float) -> float:
	if original == null:
		return fallback
	var wear_pass := _wear_pass(original.next_pass)
	return _wear_value(wear_pass, fallback) if wear_pass != null else fallback
