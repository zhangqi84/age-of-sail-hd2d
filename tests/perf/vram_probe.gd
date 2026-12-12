# 验收：无（M7-2、HD2D-12 显存分项探针：非业务验收，只给压显存的人看各项占多少）。
# 4.7 没有逐资源列显存的脚本接口，这里分两层：
# - 引擎计数：总显存、贴图、缓冲三项读自 RenderingServer，其余（渲染目标、阴影图集、内部缓冲）为差值；
# - 估算明细：遍历场景树里实际引用的贴图与网格，按尺寸、格式、顶点数算字节，列前 N 项与按归属分组，
#   另列各 3D 视口的渲染尺寸、多重采样与阴影图集设置。估算值与引擎计数对不上的部分归“未归属”。
class_name VramProbe
extends RefCounted

const MIB: float = 1048576.0
## 网格每顶点按位置 12、法线与切线 8、UV 8、颜色 4 字节估算；索引按 4 字节。
const VERTEX_BYTES: int = 32
const INDEX_BYTES: int = 4


static func report(root: Node, top: int = 10) -> Dictionary:
	var total: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var textures: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED
	)
	var buffers: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_BUFFER_MEM_USED
	)
	var seen: Dictionary = {}  # RID → {bytes, kind, name, owner}
	for node: Node in root.find_children("*", "", true, false):
		var owner: String = _owner_key(node)
		for material: Material in _materials_of(node):
			_textures_in(material, owner, seen)
		for key: String in ["texture", "texture_normal", "icon"]:
			if key in node:
				var raw: Variant = node.get(key)
				if raw is Texture:
					var found: Texture = raw
					_count_texture(found, owner, seen)
		_count_meshes(node, owner, seen)
	var rows: Array = seen.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["bytes"] > b["bytes"])
	var groups: Dictionary = {}
	var by_kind: Dictionary = {"texture": 0, "mesh": 0}
	for raw: Variant in rows:
		var row: Dictionary = raw
		var key: String = "%s / %s" % [row["kind"], row["owner"]]
		groups[key] = _int(groups.get(key, 0)) + _int(row["bytes"])
		by_kind[row["kind"]] = _int(by_kind[row["kind"]]) + _int(row["bytes"])
	var group_rows: Array = []
	for key: String in groups:
		group_rows.append({"group": key, "bytes": groups[key]})
	group_rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return a["bytes"] > b["bytes"]
	)
	return {
		"engine":
		{
			"total": total,
			"textures": textures,
			"buffers": buffers,
			"other": total - textures - buffers,
		},
		"estimated": by_kind,
		"top": rows.slice(0, top),
		"groups": group_rows.slice(0, 20),
		"viewports": _viewports(root),
		"directional_shadow_size":
		_int(
			ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 0)
		),
	}


static func print_report(label: String, data: Dictionary) -> void:
	var engine: Dictionary = data["engine"]
	var estimated: Dictionary = data["estimated"]
	print(
		(
			(
				"NK2_VRAM %s 总 %.1f MiB = 贴图 %.1f + 缓冲 %.1f + 其他（渲染目标、阴影、内部）%.1f；"
				+ "估算 场景贴图 %.1f 网格 %.1f"
			)
			% [
				label,
				_int(engine["total"]) / MIB,
				_int(engine["textures"]) / MIB,
				_int(engine["buffers"]) / MIB,
				_int(engine["other"]) / MIB,
				_int(estimated["texture"]) / MIB,
				_int(estimated["mesh"]) / MIB,
			]
		)
	)
	for raw: Variant in data["top"]:
		var row: Dictionary = raw
		print(
			(
				"NK2_VRAM_TOP %s %6.1f MiB %s %s [%s]"
				% [label, _int(row["bytes"]) / MIB, row["kind"], row["name"], row["owner"]]
			)
		)
	for raw: Variant in data["groups"]:
		var row: Dictionary = raw
		print("NK2_VRAM_GROUP %s %6.1f MiB %s" % [label, _int(row["bytes"]) / MIB, row["group"]])
	for raw: Variant in data["viewports"]:
		var row: Dictionary = raw
		print("NK2_VRAM_VIEWPORT %s %s" % [label, JSON.stringify(row)])


## 节点的归属：所在视图（Sea、Battle、Duel、City）加上地形节点；海上视图的地形记为“海上区块”。
## 只认名字会把海战视图里同样叫 Terrain 的地形算进海上区块，所以先找视图再找地形。
static func _owner_key(node: Node) -> String:
	var names: PackedStringArray = str(node.get_path()).split("/", false)
	var view: String = ""
	for name: String in names:
		if view.is_empty() and name in ["Sea", "Battle", "Duel", "City"]:
			view = name
		elif not view.is_empty() and (name.begins_with("Terrain") or name.begins_with("Chunk")):
			return "海上区块" if view == "Sea" else "%s 地形" % view
	if not view.is_empty():
		return view
	return "/".join(names.slice(0, mini(4, names.size())))


static func _materials_of(node: Node) -> Array[Material]:
	var out: Array[Material] = []
	if node is GeometryInstance3D:
		var geometry: GeometryInstance3D = node
		if geometry.material_override != null:
			out.append(geometry.material_override)
		if geometry.material_overlay != null:
			out.append(geometry.material_overlay)
	var mesh: Mesh = _mesh_of(node)
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node
		for surface: int in instance.get_surface_override_material_count():
			var override: Material = instance.get_surface_override_material(surface)
			if override != null:
				out.append(override)
	if mesh != null:
		for surface: int in mesh.get_surface_count():
			var own: Material = mesh.surface_get_material(surface)
			if own != null:
				out.append(own)
	if node is CanvasItem:
		var item: CanvasItem = node
		if item.material != null:
			out.append(item.material)
	return out


static func _mesh_of(node: Node) -> Mesh:
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node
		return instance.mesh
	if node is MultiMeshInstance3D:
		var multi: MultiMeshInstance3D = node
		if multi.multimesh != null:
			return multi.multimesh.mesh
	return null


static func _textures_in(material: Material, owner: String, seen: Dictionary) -> void:
	if material is ShaderMaterial:
		var shader_material: ShaderMaterial = material
		if shader_material.shader == null:
			return
		for uniform: Dictionary in shader_material.shader.get_shader_uniform_list():
			var uniform_name: StringName = uniform["name"]
			var raw: Variant = shader_material.get_shader_parameter(uniform_name)
			if raw is Texture:
				var found: Texture = raw
				_count_texture(found, owner, seen)
		return
	for property: Dictionary in material.get_property_list():
		var property_name: StringName = property["name"]
		var raw: Variant = material.get(property_name)
		if raw is Texture:
			var found: Texture = raw
			_count_texture(found, owner, seen)


static func _count_texture(texture: Texture, owner: String, seen: Dictionary) -> void:
	var rid: RID = texture.get_rid()
	if not rid.is_valid() or seen.has(rid):
		return
	var size: Vector3i = Vector3i(0, 0, 1)
	var format: int = Image.FORMAT_RGBA8
	var mipmaps: bool = false
	if texture is Texture2D:
		var flat: Texture2D = texture
		size = Vector3i(flat.get_width(), flat.get_height(), 1)
		# 读回一张图拿真实格式（导入的贴图可能是显存压缩格式）；探针只在测完帧后调用。
		var image: Image = flat.get_image()
		if image != null:
			format = image.get_format()
			mipmaps = image.has_mipmaps()
	elif texture is TextureLayered:
		var layered: TextureLayered = texture
		size = Vector3i(layered.get_width(), layered.get_height(), layered.get_layers())
		format = layered.get_format()
		mipmaps = layered.has_mipmaps()
	elif texture is Texture3D:
		var volume: Texture3D = texture
		size = Vector3i(volume.get_width(), volume.get_height(), volume.get_depth())
		format = volume.get_format()
		mipmaps = volume.has_mipmaps()
	var bytes: float = float(size.x) * size.y * size.z * _bytes_per_pixel(format)
	if mipmaps:
		bytes *= 4.0 / 3.0
	var path: String = texture.resource_path
	seen[rid] = {
		"bytes": int(bytes),
		"kind": "texture",
		"name":
		(
			"%s %dx%dx%d fmt%d"
			% [path if not path.is_empty() else texture.get_class(), size.x, size.y, size.z, format]
		),
		"owner": owner,
	}


static func _count_meshes(node: Node, owner: String, seen: Dictionary) -> void:
	var mesh: Mesh = _mesh_of(node)
	if mesh != null and not seen.has(mesh.get_rid()):
		var bytes: int = 0
		var vertices: int = 0
		for surface: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(surface)
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			vertices += positions.size()
			bytes += positions.size() * VERTEX_BYTES
			if arrays[Mesh.ARRAY_INDEX] != null:
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				bytes += indices.size() * INDEX_BYTES
		var path: String = mesh.resource_path
		seen[mesh.get_rid()] = {
			"bytes": bytes,
			"kind": "mesh",
			"name": "%s %d 顶点" % [path if not path.is_empty() else mesh.get_class(), vertices],
			"owner": owner,
		}
	if node is MultiMeshInstance3D:
		var multi: MultiMeshInstance3D = node
		if multi.multimesh != null and not seen.has(multi.multimesh.get_rid()):
			var count: int = multi.multimesh.instance_count
			seen[multi.multimesh.get_rid()] = {
				"bytes": multi.multimesh.buffer.size() * 4,
				"kind": "mesh",
				"name": "MultiMesh %d 实例" % count,
				"owner": owner,
			}


static func _viewports(root: Node) -> Array:
	var out: Array = []
	var ports: Array[Node] = [root]
	ports.append_array(root.find_children("*", "Viewport", true, false))
	for node: Node in ports:
		var port: Viewport = node
		var pixels: Vector2i = Vector2i(port.get_visible_rect().size)
		(
			out
			. append(
				{
					"path": str(port.get_path()),
					"pixels": [pixels.x, pixels.y],
					"msaa_3d": port.msaa_3d,
					"scaling_3d_scale": port.scaling_3d_scale,
					"screen_space_aa": port.screen_space_aa,
					"positional_shadow_atlas_size": port.positional_shadow_atlas_size,
					"disable_3d": port.disable_3d,
				}
			)
		)
	return out


static func _bytes_per_pixel(format: int) -> float:
	match format:
		Image.FORMAT_L8, Image.FORMAT_R8:
			return 1.0
		Image.FORMAT_LA8, Image.FORMAT_RG8, Image.FORMAT_RH:
			return 2.0
		Image.FORMAT_RGB8, Image.FORMAT_RGBA8, Image.FORMAT_RF, Image.FORMAT_RGH:
			return 4.0
		Image.FORMAT_RGBAH, Image.FORMAT_RGF:
			return 8.0
		Image.FORMAT_RGBF:
			return 12.0
		Image.FORMAT_RGBAF:
			return 16.0
		Image.FORMAT_DXT1, Image.FORMAT_ETC2_RGB8, Image.FORMAT_ETC:
			return 0.5
		Image.FORMAT_DXT3, Image.FORMAT_DXT5, Image.FORMAT_BPTC_RGBA:
			return 1.0
		Image.FORMAT_ETC2_RGBA8, Image.FORMAT_ASTC_4x4:
			return 1.0
	return 4.0


static func _int(value: Variant) -> int:
	var out: int = value
	return out
