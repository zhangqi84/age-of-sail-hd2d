# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-284（主导 2026-11-12 定方案 c）挡人的房子与其余淡出构件用同网格的透明幽灵子节点。
extends GutTest


func _opaque() -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	return material


func _mesh(name: String, material: ShaderMaterial) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = name
	node.mesh = BoxMesh.new()
	node.material_override = material
	return node


## 挂幽灵：同网格、不投影、幽灵着色器；不透明材质置 blend_boxes；同一材质共用一份幽灵材质。
func test_attach_shares_material_and_skips_shadow() -> void:
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var material: ShaderMaterial = _opaque()
	var a: MeshInstance3D = _mesh("A", material)
	var b: MeshInstance3D = _mesh("B", material)
	root.add_child(a)
	root.add_child(b)
	var cache: Dictionary = {}
	var created: ShaderMaterial = Hd2dCityGhost.attach(a, material, cache)
	assert_not_null(created, "首次新建幽灵材质")
	assert_null(Hd2dCityGhost.attach(b, material, cache), "同材质共用")
	var ghost: MeshInstance3D = a.get_node(Hd2dCityGhost.GHOST_NAME) as MeshInstance3D
	assert_eq(ghost.mesh, a.mesh)
	assert_eq(ghost.material_override, created)
	assert_eq(created.shader, Hd2dCityGhost.SHADER)
	assert_eq(ghost.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var blend: bool = material.get_shader_parameter(&"blend_boxes")
	assert_true(blend, "不透明材质盒内交给幽灵层")


## attach_all 只补没挂过的；已挂的和幽灵节点自己都不再挂（叠两层会让房子显得更实）；不在登记表里的不挂（树走 attach_city 另挂）。
func test_attach_all_never_doubles() -> void:
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var house: ShaderMaterial = _opaque()
	var plate: ShaderMaterial = _opaque()
	var tree: ShaderMaterial = _opaque()
	var walls: MeshInstance3D = _mesh("Walls", house)
	var board: MeshInstance3D = _mesh("Board", plate)
	var palm: MeshInstance3D = _mesh("Palm", tree)
	root.add_child(walls)
	root.add_child(board)
	root.add_child(palm)
	var registry: Array[ShaderMaterial] = [house, plate]
	var made: ShaderMaterial = Hd2dCityGhost.attach(walls, house, {})
	registry.append(made)
	Hd2dCityGhost.attach_all(root, registry)
	Hd2dCityGhost.attach_all(root, registry)
	assert_true(board.has_node(Hd2dCityGhost.GHOST_NAME), "补挂挂牌")
	var ghost: Node = walls.get_node(Hd2dCityGhost.GHOST_NAME)
	assert_eq(ghost.get_child_count(), 0, "幽灵节点不再挂一层")
	assert_eq(walls.get_child_count(), 1)
	assert_eq(board.get_child_count(), 1, "重复调用不重复挂")
	assert_false(palm.has_node(Hd2dCityGhost.GHOST_NAME), "不在登记表里的不挂")
	assert_eq(registry.size(), 4, "补挂的幽灵材质登记进表")


## 挡人的树也挂幽灵（主导 2026-11-21 A2 重核：前景树半透明露出棋盘网点）：attach_city 给树登记表里的网格挂幽灵，
## 不透明度为 1 − TREE_BOX_FADE（同原网点丢掉的比例），房子照旧 ALPHA。
func test_attach_city_ghosts_trees_with_tree_alpha() -> void:
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var signs: Node3D = Node3D.new()
	add_child_autofree(signs)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(CityMapDef.new(), {}, 1.0)
	var house: ShaderMaterial = _opaque()
	var tree: ShaderMaterial = _opaque()
	geometry.fade_materials.append(house)
	geometry.tree_fade_materials.append(tree)
	var walls: MeshInstance3D = _mesh("Walls", house)
	var palm: MeshInstance3D = _mesh("Palm", tree)
	root.add_child(walls)
	root.add_child(palm)
	var sign_registry: Array[ShaderMaterial] = []
	Hd2dCityGhost.attach_city(root, signs, geometry, sign_registry)
	assert_true(palm.has_node(Hd2dCityGhost.GHOST_NAME), "树挂幽灵")
	var ghost: MeshInstance3D = palm.get_node(Hd2dCityGhost.GHOST_NAME) as MeshInstance3D
	var material: ShaderMaterial = ghost.material_override
	var alpha: float = material.get_shader_parameter(&"ghost_alpha")
	assert_almost_eq(alpha, 1.0 - Hd2dCityGeometry.TREE_BOX_FADE, 0.001, "树的幽灵不透明度")
	assert_true(geometry.tree_fade_materials.has(material), "树的幽灵材质随树的淡出盒更新")
	var blend: bool = tree.get_shader_parameter(&"blend_boxes")
	assert_true(blend, "树的不透明材质盒内交给幽灵层，不再抖网点")
	var wall_ghost: ShaderMaterial = (
		(walls.get_node(Hd2dCityGhost.GHOST_NAME) as MeshInstance3D).material_override
	)
	var house_alpha: float = wall_ghost.get_shader_parameter(&"ghost_alpha")
	assert_almost_eq(house_alpha, Hd2dCityGhost.ALPHA, 0.001, "房子照旧")


## RC-285（RC23 实机：伦敦王宫大道东侧低矮木筋建筑、旅馆对街低段，石板屋面上成排白点）：盒体墙、门窗贴花是
## 合批的 MultiMesh，原来 attach_all 只认 MeshInstance3D，没挂幽灵，主角周围的屏幕圆按网点丢像素；
## 现在同样挂一个共用同一 multimesh 的幽灵子节点，不透明材质置 blend_boxes，不再抖网点。
func test_attach_all_covers_multimesh_boxes() -> void:
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var material: ShaderMaterial = _opaque()
	var boxes: MultiMeshInstance3D = MultiMeshInstance3D.new()
	boxes.name = "Boxes_wall"
	boxes.multimesh = MultiMesh.new()
	boxes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	boxes.multimesh.mesh = BoxMesh.new()
	boxes.multimesh.instance_count = 2
	boxes.material_override = material
	root.add_child(boxes)
	var registry: Array[ShaderMaterial] = [material]
	Hd2dCityGhost.attach_all(root, registry)
	var ghost: MultiMeshInstance3D = (
		boxes.get_node_or_null(Hd2dCityGhost.GHOST_NAME) as MultiMeshInstance3D
	)
	assert_not_null(ghost, "盒体墙 MultiMesh 挂了幽灵子节点")
	if ghost == null:
		return
	assert_eq(ghost.multimesh, boxes.multimesh, "幽灵共用同一 multimesh")
	assert_eq((ghost.material_override as ShaderMaterial).shader, Hd2dCityGhost.SHADER, "幽灵着色器")
	assert_eq(ghost.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "幽灵不投影")
	var blend: bool = material.get_shader_parameter(&"blend_boxes")
	assert_true(blend, "不透明通道不再抖网点")
	assert_eq(registry.size(), 2, "幽灵材质登记进淡出表，随主角位置更新")
	Hd2dCityGhost.attach_all(root, registry)
	assert_eq(boxes.get_child_count(), 1, "再挂一次不叠第二层")
