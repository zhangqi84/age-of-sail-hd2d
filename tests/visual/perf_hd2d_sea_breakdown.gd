# 验收：无（NAV-23 海上高档开销拆分；非 GUT，带窗口运行）。
# 与 capture_hd2d_sea.gd 同一起点进海上，在每种天气下先测高档基线，再逐项关掉高档独有的开销各测一次，
# 打印帧时间与 GPU 渲染时间的 p50/p95（关垂直同步）。关一项测完即还原，再测下一项。
# 用法：godot --path . -s res://tests/visual/perf_hd2d_sea_breakdown.gd -- --data <内容目录>
#   [--port 0] [--size 1920x1080] [--only day|night|storm|fog] [--frames 180] [--variants a,b,c]
# --variants 只测列出的项（逗号分隔，base 总是先测）；组合项用 + 连接，如 tree_shadow_off+smaa。
# --vsync 保持垂直同步（与 tests/perf/scene_frame_bench.gd 同口径：画面在预算内时 p50 贴着 16.7 ms）。
# --vram 测完基线后按场景里用到的贴图估算显存明细（4.7 没有逐张列贴图显存的接口），列前 20 张与按归属分组。
extends "res://tests/visual/capture_hd2d_sea.gd"

const WARMUP: int = 40
## 夜灯点光的照射半径（米，sea.json night_light.range × 1 米/格），数视锥内的灯用。
const OMNI_RANGE: float = 3.0
var _frames: int = 180
var _variants: PackedStringArray = PackedStringArray()
var _shadow_mode: int = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
## 按每个实测场景保存原值。海上高档用 FXAA，且超过 1200 像素时关景深，
## 不能按通用高档常量恢复，否则会把额外的开销带进后续样本。
var _msaa_was: Viewport.MSAA
var _screen_aa_was: Viewport.ScreenSpaceAA
var _scale_was: float
var _shadow_was: bool
var _ssao_was: bool
var _glow_was: bool
var _far_was: bool
var _near_was: bool
var _tilt_was: bool = false
var _vsync: bool = false
var _vram: bool = false
## --snap：每项测完存一张整屏截图到 --outpath，对照画面差别。
var _snap: bool = false
var _sun_basis: Basis = Basis.IDENTITY


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--frames")
	if at >= 0 and at + 1 < args.size():
		_frames = maxi(30, args[at + 1].to_int())
	var listed: int = args.find("--variants")
	if listed >= 0 and listed + 1 < args.size():
		_variants = args[listed + 1].split(",", false)
	_vsync = args.has("--vsync")
	_vram = args.has("--vram")
	_snap = args.has("--snap")
	super._initialize()


func _shot(label: String) -> void:
	if not _vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view: Hd2dSeaView = _find_view(root)
	if view == null:
		push_error("NK2_PERF 找不到海上视图")
		return
	# 本机接两块屏、刷新率不同：窗口落到哪块屏上帧时间下限就不同，测之前固定到主屏并打印实际尺寸
	var screen: int = DisplayServer.get_primary_screen()
	if DisplayServer.window_get_current_screen() != screen:
		DisplayServer.window_set_current_screen(screen)
		for frame: int in 10:
			await process_frame
	var stage: Hd2dStage = view.stage
	var viewport: Viewport = stage.get_viewport()
	print(
		(
			"NK2_PERF_SCREEN 屏 %d/%d 刷新 %.0f Hz 缩放 %.1f 窗口 %s 渲染 %s"
			% [
				DisplayServer.window_get_current_screen(),
				DisplayServer.get_screen_count(),
				DisplayServer.screen_get_refresh_rate(screen),
				DisplayServer.screen_get_scale(screen),
				DisplayServer.window_get_size(),
				viewport.get_visible_rect().size,
			]
		)
	)
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	var variants: Array[String] = [
		"base",
		"no_msaa",
		"no_shadow",
		"no_ssao",
		"no_glow",
		"no_dof",
		"no_tilt",
		"no_overlays",
		"scale_0.8",
		"terrain_medium",
		"no_terrain",
		"all_post_off",
	]
	if not _variants.is_empty():
		variants = ["base"]
		variants.append_array(_variants)
	_msaa_was = viewport.msaa_3d
	_screen_aa_was = viewport.screen_space_aa
	_scale_was = viewport.scaling_3d_scale
	_shadow_was = stage.sun.shadow_enabled
	_ssao_was = stage.environment.ssao_enabled
	_glow_was = stage.environment.glow_enabled
	_far_was = stage.attributes.dof_blur_far_enabled
	_near_was = stage.attributes.dof_blur_near_enabled
	_tilt_was = stage.tilt.visible
	for variant: String in variants:
		for part: String in variant.split("+"):
			_toggle(view, part, true)
		var result: Dictionary = await _measure(viewport)
		if _snap:
			var image: Image = root.get_texture().get_image()
			image.save_png(_output.path_join("%s_%s.png" % [label, variant.replace("+", "_")]))
		for part: String in variant.split("+"):
			_toggle(view, part, false)
		if variant == "base" and _vram:
			_vram_report(label)
		print(
			(
				"NK2_PERF %s %-14s frame p50=%.1f p95=%.1f gpu=%.1f/%.1f cpu=%.1f vram=%.0fMiB %s"
				% [
					label,
					variant,
					result["frame50"],
					result["frame95"],
					result["gpu50"],
					result["gpu95"],
					result["cpu50"],
					Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
					result["info"],
				]
			)
		)


## on 为真时关掉（或降档）该项，为假时还原为高档。
func _toggle(view: Hd2dSeaView, variant: String, on: bool) -> void:
	var stage: Hd2dStage = view.stage
	var environment: Environment = stage.environment
	if variant.begins_with("plaque_glow_"):
		# 夜里徽标受光叠层的强度倍数
		view.ports.plaque_glow = (
			variant.trim_prefix("plaque_glow_").to_float()
			if on
			else Hd2dPortMarkerLayer.PLAQUE_GLOW
		)
		view.ports.set_night(view.ports.night)
		return
	if variant.begins_with("lamp_gain_"):
		# 夜灯照地面、海面的强度倍数（NAV-23 区块着色器算的灯光），调亮度用
		view.ports.surface_gain = (
			variant.trim_prefix("lamp_gain_").to_float() if on else Hd2dPortMarkerLayer.SURFACE_GAIN
		)
		return
	match variant:
		"no_msaa":
			stage.get_viewport().msaa_3d = (Viewport.MSAA_DISABLED if on else _msaa_was)
		"no_shadow":
			stage.sun.shadow_enabled = not on and _shadow_was
		"no_ssao":
			environment.ssao_enabled = not on and _ssao_was
		"no_glow":
			environment.glow_enabled = not on and _glow_was
		"no_dof":
			stage.attributes.dof_blur_far_enabled = not on and _far_was
			stage.attributes.dof_blur_near_enabled = not on and _near_was
		"no_tilt":
			stage.tilt.visible = not on and _tilt_was
		"no_overlays":
			var overlays: Node = view.get_node_or_null("Overlays")
			if overlays is CanvasLayer:
				(overlays as CanvasLayer).visible = not on
		"scale_0.8", "scale_0.9":
			stage.get_viewport().scaling_3d_scale = (
				variant.trim_prefix("scale_").to_float() if on else _scale_was
			)
		"terrain_medium":
			view.ground.set_tier(Hd2dStage.TIER_MEDIUM if on else Hd2dStage.TIER_HIGH)
		"no_terrain":
			if view.ground.terrain != null:
				view.ground.terrain.visible = not on
		"dof_low":
			# 景深采样降档（默认为项目设置的中档）；海上远景虚化观感用户已确认，降档只降采样数
			RenderingServer.camera_attributes_set_dof_blur_quality(
				(
					RenderingServer.DOF_BLUR_QUALITY_VERY_LOW
					if on
					else RenderingServer.DOF_BLUR_QUALITY_MEDIUM
				),
				true
			)
		"ssao_low":
			RenderingServer.environment_set_ssao_quality(
				(
					RenderingServer.ENV_SSAO_QUALITY_VERY_LOW
					if on
					else RenderingServer.ENV_SSAO_QUALITY_MEDIUM
				),
				true,
				0.5,
				2,
				50.0,
				300.0
			)
		"tree_shadow_off", "tree_shadow_orig":
			_tree_shadows(view, on, variant == "tree_shadow_orig")
		"shadow_ortho":
			if on:
				_shadow_mode = stage.sun.directional_shadow_mode
			stage.sun.directional_shadow_mode = (
				(
					DirectionalLight3D.SHADOW_ORTHOGONAL as DirectionalLight3D.ShadowMode
					if on
					else _shadow_mode
				)
				as DirectionalLight3D.ShadowMode
			)
		"lod_2", "lod_4":
			# 网格 LOD 切换阈值（视口默认 1 像素）：树冠在可见与阴影两趟都换更低的自动简化模型
			stage.get_viewport().mesh_lod_threshold = (
				variant.trim_prefix("lod_").to_float() if on else 1.0
			)
		"filter_very_low", "filter_hard":
			# 阳光阴影的软阴影采样档（项目默认 2 = 软·低）：分开阴影图绘制与主画面采样两部分开销
			RenderingServer.directional_soft_shadow_filter_set_quality(
				(
					(
						RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
						if variant == "filter_very_low"
						else RenderingServer.SHADOW_QUALITY_HARD
					)
					if on
					else RenderingServer.SHADOW_QUALITY_SOFT_LOW
				)
			)
		"shadow_1024":
			RenderingServer.directional_shadow_atlas_set_size(1024 if on else 2048, true)
		"water_detail_1":
			for chunk: Hd2dSeaChunk in _sea_chunks(view):
				if chunk.water_mat != null:
					chunk.water_mat.set_shader_parameter("detail", 1 if on else 2)
		"smaa", "fxaa":
			stage.get_viewport().msaa_3d = (Viewport.MSAA_DISABLED if on else _msaa_was)
			var mode: Viewport.ScreenSpaceAA = (
				Viewport.SCREEN_SPACE_AA_SMAA
				if variant == "smaa"
				else Viewport.SCREEN_SPACE_AA_FXAA
			)
			stage.get_viewport().screen_space_aa = (mode if on else _screen_aa_was)
		"no_night_lights":
			# 夜灯整盏关掉（点光与两盏灯笼一起）
			for lamp: Node3D in view.ports.night_lights():
				lamp.visible = not on and view.ports.night
		"omni":
			# 旧做法对照：区块着色器不算灯光，每盏夜灯挂回 OmniLight3D（参数同 sea.json night_light）
			_omni(view, on)
		"day_sun_dir", "sun_mid":
			# 夜里用白天的阳光方向（看阴影开销是否随光向变化）；sun_mid 取夜晚与白天光向的中间
			if on:
				_sun_basis = stage.sun.basis
				stage.sun.rotation_degrees = (
					Vector3(-48.54, -104.04, 0.0)
					if variant == "day_sun_dir"
					else Vector3(-51.5, -71.0, 0.0)
				)
			else:
				stage.sun.basis = _sun_basis
		"no_port_glow":
			if view.port_glow != null:
				view.port_glow.visible = not on
		"all_post_off":
			environment.ssao_enabled = not on and _ssao_was
			environment.glow_enabled = not on and _glow_was
			stage.attributes.dof_blur_far_enabled = not on and _far_was
			stage.attributes.dof_blur_near_enabled = not on and _near_was
			stage.tilt.visible = not on and _tilt_was
			stage.get_viewport().msaa_3d = (Viewport.MSAA_DISABLED if on else _msaa_was)
	if variant == "base" and on:
		_print_lights(view)


## 夜灯数：挂着的、显示中的，以及落在镜头视锥里的。
func _print_lights(view: Hd2dSeaView) -> void:
	var lamps: Array[Node3D] = view.ports.night_lights()
	var shown: int = 0
	var framed: int = 0
	for lamp: Node3D in lamps:
		if not lamp.is_visible_in_tree():
			continue
		shown += 1
		if _in_view(view, lamp):
			framed += 1
	print("NK2_PERF_LIGHTS 夜灯 挂着=%d 显示=%d 在视锥内=%d" % [lamps.size(), shown, framed])


static func _in_view(view: Hd2dSeaView, lamp: Node3D) -> bool:
	for plane: Plane in view.stage.camera().get_frustum():
		if plane.distance_to(lamp.global_position) > OMNI_RANGE:
			return false
	return true


## 每盏夜灯挂回或去掉一盏点光（旧做法），同时关或开区块着色器里的灯光。
func _omni(view: Hd2dSeaView, on: bool) -> void:
	view.ports.surface_gain = 0.0 if on else Hd2dPortMarkerLayer.SURFACE_GAIN
	view.ports.plaque_glow = 0.0 if on else Hd2dPortMarkerLayer.PLAQUE_GLOW
	view.ports.set_night(view.ports.night)
	for lamp: Node3D in view.ports.night_lights():
		var old: Node = lamp.get_node_or_null("Omni")
		if old != null:
			lamp.remove_child(old)
			old.free()
		if on:
			var light: OmniLight3D = OmniLight3D.new()
			light.name = "Omni"
			light.light_color = view.ports.lamp_color()
			light.light_energy = 2.5
			light.omni_range = OMNI_RANGE
			lamp.add_child(light)


## 树投影（NAV-23 起由椭球替身画阴影图）：off 时隐藏替身；orig 为真时改回旧做法（树本身投影、替身隐藏），对照用。
func _tree_shadows(view: Hd2dSeaView, on: bool, orig: bool) -> void:
	for chunk: Hd2dSeaChunk in _sea_chunks(view):
		for key: Variant in chunk._tree_secs:
			var entry: Dictionary = chunk._tree_secs[key]
			var casters: Array = entry.get("shadow", [])
			for raw: Variant in casters:
				var caster: MultiMeshInstance3D = raw
				caster.visible = not on and Hd2dSeaQuality.TREE_SHADOW[chunk.tier]
			if not orig:
				continue
			var trees: Array = entry.get("mmi", [])
			for raw: Variant in trees:
				var tree: MultiMeshInstance3D = raw
				tree.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					if on
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)


static func _sea_chunks(view: Hd2dSeaView) -> Array[Hd2dSeaChunk]:
	var result: Array[Hd2dSeaChunk] = []
	if view.ground.terrain == null:
		return result
	for found: Node in view.ground.terrain.find_children("*", "Node3D", true, false):
		if found is Hd2dSeaChunk:
			result.append(found)
	return result


func _measure(viewport: Viewport) -> Dictionary:
	var rid: RID = viewport.get_viewport_rid()
	# 窗口被别的窗口挡住时 macOS 不再绘制它，帧间隔掉到 8 ms 左右、截图停在旧画面：每项先提到前台，测时失焦就标无效
	DisplayServer.window_move_to_foreground()
	for frame: int in WARMUP:
		await process_frame
	var lost: int = 0
	var frames: PackedFloat32Array = PackedFloat32Array()
	var gpu: PackedFloat32Array = PackedFloat32Array()
	var cpu: PackedFloat32Array = PackedFloat32Array()
	var last: int = Time.get_ticks_usec()
	for frame: int in _frames:
		await process_frame
		var now: int = Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		if not DisplayServer.window_is_focused():
			lost += 1
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	return {
		"frame50": _pct(frames, 0.5),
		"frame95": _pct(frames, 0.95),
		"gpu50": _pct(gpu, 0.5),
		"gpu95": _pct(gpu, 0.95),
		"cpu50": _pct(cpu, 0.5),
		"info": _render_info(rid) + ("  无效：%d 帧窗口不在前台" % lost if lost > 0 else ""),
	}


## 最后一帧的绘制量：可见与阴影两趟各自的物体数、三角形数、绘制调用数（对比 #702 前后区块用）。
static func _render_info(rid: RID) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for pass_type: int in [
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
	]:
		var kind: RenderingServer.ViewportRenderInfoType = (
			pass_type as RenderingServer.ViewportRenderInfoType
		)
		(
			parts
			. append(
				(
					"%s 物体=%d 三角=%dk 调用=%d"
					% [
						(
							"可见"
							if pass_type == RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
							else "阴影"
						),
						RenderingServer.viewport_get_render_info(
							rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME
						),
						(
							RenderingServer.viewport_get_render_info(
								rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
							)
							/ 1000
						),
						RenderingServer.viewport_get_render_info(
							rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
						),
					]
				)
			)
		)
	return "  ".join(parts)


static func _pct(values: PackedFloat32Array, q: float) -> float:
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(int(q * (sorted.size() - 1)), 0, sorted.size() - 1)]


static func _find_view(node: Node) -> Hd2dSeaView:
	if node is Hd2dSeaView:
		return node
	for child: Node in node.get_children():
		var found: Hd2dSeaView = _find_view(child)
		if found != null:
			return found
	return null


## 显存明细（估算）：遍历场景里的材质与贴图，按尺寸、层数与像素格式算字节（带 mipmap 时乘 4/3），
## 同一张贴图只算一次；另列各视口的渲染尺寸与多重采样。只读，不改画面。
func _vram_report(label: String) -> void:
	var seen: Dictionary = {}  # RID → [字节, 描述, 归属]
	for node: Node in root.find_children("*", "", true, false):
		for material: Material in _materials_of(node):
			_textures_in(material, _owner_key(node), seen)
		for key: String in ["texture", "texture_normal", "icon"]:
			if key in node:
				var raw: Variant = node.get(key)
				if raw is Texture:
					var found: Texture = raw
					_count_texture(found, _owner_key(node), seen)
	var rows: Array = seen.values()
	rows.sort_custom(func(a: Array, b: Array) -> bool: return _row_bytes(a) > _row_bytes(b))
	var total: int = 0
	var groups: Dictionary = {}
	for raw: Variant in rows:
		var row: Array = raw
		total += _row_bytes(row)
		var key: String = row[2]
		var sofar: int = groups.get(key, 0)
		groups[key] = sofar + _row_bytes(row)
	print(
		(
			"NK2_VRAM %s 估算贴图 %d 张 %.1f MiB；渲染统计 贴图 %.1f MiB 缓冲 %.1f MiB 总 %.1f MiB"
			% [
				label,
				rows.size(),
				total / 1048576.0,
				(
					RenderingServer.get_rendering_info(
						RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED
					)
					/ 1048576.0
				),
				(
					RenderingServer.get_rendering_info(
						RenderingServer.RENDERING_INFO_BUFFER_MEM_USED
					)
					/ 1048576.0
				),
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			]
		)
	)
	for index: int in mini(20, rows.size()):
		var row: Array = rows[index]
		print("NK2_VRAM_TOP %6.1f MiB  %s  [%s]" % [_row_bytes(row) / 1048576.0, row[1], row[2]])
	var keys: Array = groups.keys()
	keys.sort_custom(
		func(a: String, b: String) -> bool: return _group_bytes(groups, a) > _group_bytes(groups, b)
	)
	for key: Variant in keys:
		var bytes: int = groups[key]
		print("NK2_VRAM_GROUP %6.1f MiB  %s" % [bytes / 1048576.0, str(key)])
	for node: Node in root.find_children("*", "Viewport", true, false):
		var port: Viewport = node
		print(
			(
				"NK2_VRAM_VIEWPORT %s msaa=%d scale=%.2f"
				% [port.get_path(), port.msaa_3d, port.scaling_3d_scale]
			)
		)


static func _group_bytes(groups: Dictionary, key: String) -> int:
	var bytes: int = groups[key]
	return bytes


static func _row_bytes(row: Array) -> int:
	var bytes: int = row[0]
	return bytes


## 节点的归属：节点路径里第一个能说明用途的名字（区块、海战、单挑、界面……），否则取前 4 级。
static func _owner_key(node: Node) -> String:
	var names: PackedStringArray = str(node.get_path()).split("/", false)
	for name: String in names:
		if (
			name.begins_with("Terrain")
			or name.begins_with("Chunk")
			or name.begins_with("c0")
			or name.begins_with("c1")
		):
			return "海上区块"
	return "/".join(names.slice(0, mini(4, names.size())))


static func _materials_of(node: Node) -> Array[Material]:
	var out: Array[Material] = []
	if node is GeometryInstance3D:
		var geometry: GeometryInstance3D = node
		if geometry.material_override != null:
			out.append(geometry.material_override)
		if geometry.material_overlay != null:
			out.append(geometry.material_overlay)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		var instance: MeshInstance3D = node
		mesh = instance.mesh
		for surface: int in instance.get_surface_override_material_count():
			var override: Material = instance.get_surface_override_material(surface)
			if override != null:
				out.append(override)
	elif node is MultiMeshInstance3D:
		var multi: MultiMeshInstance3D = node
		if multi.multimesh != null:
			mesh = multi.multimesh.mesh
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


func _textures_in(material: Material, owner: String, seen: Dictionary) -> void:
	if material is ShaderMaterial:
		var shader_material: ShaderMaterial = material
		if shader_material.shader == null:
			return
		for uniform: Dictionary in shader_material.shader.get_shader_uniform_list():
			var name: String = uniform["name"]
			var raw: Variant = shader_material.get_shader_parameter(name)
			if raw is Texture:
				var found: Texture = raw
				_count_texture(found, owner, seen)
	else:
		for property: Dictionary in material.get_property_list():
			var name: String = property["name"]
			var raw: Variant = material.get(name)
			if raw is Texture:
				var found: Texture = raw
				_count_texture(found, owner, seen)


static func _count_texture(texture: Texture, owner: String, seen: Dictionary) -> void:
	var rid: RID = texture.get_rid()
	if not rid.is_valid() or seen.has(rid):
		return
	var width: int = 0
	var height: int = 0
	var layers: int = 1
	var format: int = Image.FORMAT_RGBA8
	var mipmaps: bool = false
	if texture is Texture2D:
		var flat: Texture2D = texture
		width = flat.get_width()
		height = flat.get_height()
		if texture is ImageTexture:
			var image_texture: ImageTexture = texture
			format = image_texture.get_format()
		var image: Image = null
		if texture is ImageTexture:
			image = (texture as ImageTexture).get_image()
		if image != null:
			mipmaps = image.has_mipmaps()
	elif texture is TextureLayered:
		var layered: TextureLayered = texture
		width = layered.get_width()
		height = layered.get_height()
		layers = layered.get_layers()
		format = layered.get_format()
		mipmaps = layered.has_mipmaps()
	elif texture is Texture3D:
		var volume: Texture3D = texture
		width = volume.get_width()
		height = volume.get_height()
		layers = volume.get_depth()
		format = volume.get_format()
		mipmaps = volume.has_mipmaps()
	var bytes: float = float(width) * height * layers * _bytes_per_pixel(format)
	if mipmaps:
		bytes *= 4.0 / 3.0
	var path: String = texture.resource_path
	var name: String = path if not path.is_empty() else texture.get_class()
	seen[rid] = [int(bytes), "%dx%dx%d fmt%d %s" % [width, height, layers, format, name], owner]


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
		Image.FORMAT_DXT3, Image.FORMAT_DXT5, Image.FORMAT_BPTC_RGBA, Image.FORMAT_ETC2_RGBA8:
			return 1.0
	return 4.0
