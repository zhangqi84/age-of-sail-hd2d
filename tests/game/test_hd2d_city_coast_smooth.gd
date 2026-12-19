# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-20 对账清单“印度港海岸线阶梯锯齿”：原版岸线一格一级，图块里没画斜边，
# 港内水面按细格模糊再取阈值（coast_smooth），岸线穿过台阶中点走斜线；露出的一角铺陆地邻格的地面。
extends GutTest

const INDIA: Array[int] = [81, 82, 83, 85, 92]


func _geometry(
	id: int, smooth: bool = true, region: StringName = &"india", every: bool = false
) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, ArtResolver.new(), region
	)
	var rules: Dictionary = reader.city_props().duplicate(true)
	if not smooth:
		rules.erase("coast_smooth")
	elif every:
		# 推广后的样子：各区开关全开。
		var rule: Dictionary = rules["coast_smooth"]
		var regions: Dictionary = rule["regions"]
		for key: Variant in regions.keys():
			regions[key] = true
	geometry.prop_rules = rules
	return geometry


## 单独构造缺少像素掩码的阶梯岸，继续验证旧地图和扩展地图的平滑算法。
## 正式图块已有水角，按锁定规则不再参与模糊，见全港水线测试。
func _stepped(id: int, smooth: bool = true, region: StringName = &"india") -> Hd2dCityGeometry:
	var geometry: Hd2dCityGeometry = _geometry(id, smooth, region)
	if geometry != null:
		geometry.tiles = geometry.tiles.duplicate(true)
		for row: Dictionary in geometry.tiles.values():
			if row.get("category") == "shore":
				row.erase("water_mask")
	return geometry


## 每一细格行从西往东第一处水陆交界的列；相邻两行交界跳 FINE 格（一整格）以上算一级台阶，返回台阶行占比。
func _step_share(fine: PackedByteArray, width: int, height: int) -> float:
	var columns: Array[int] = []
	for y: int in height:
		for x: int in width - 1:
			if fine[y * width + x] != fine[y * width + x + 1]:
				columns.append(x)
				break
	var steps: int = 0
	for index: int in range(1, columns.size()):
		if absi(columns[index] - columns[index - 1]) >= Hd2dCityHarbor.FINE:
			steps += 1
	return float(steps) / maxf(columns.size() - 1, 1.0)


func test_india_coast_has_no_cell_steps() -> void:
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _stepped(id)
		if geometry == null:
			return
		var plain: Hd2dCityGeometry = _stepped(id, false)
		assert_gt(Hd2dCityHarbor.smooth_radius(geometry), 0, "港 %d 开岸线平滑" % id)
		assert_eq(Hd2dCityHarbor.smooth_radius(plain), 0, "去掉配置时不平滑")
		var width: int = geometry.map.width * Hd2dCityHarbor.FINE
		var height: int = geometry.map.height * Hd2dCityHarbor.FINE
		var before: float = _step_share(Hd2dCityHarbor.fine_cells(plain), width, height)
		var after: float = _step_share(Hd2dCityHarbor.fine_cells(geometry), width, height)
		gut.p("港 %d 台阶行占比 %.3f → %.3f" % [id, before, after])
		assert_gt(before, 0.05, "港 %d 原岸线是整格台阶" % id)
		assert_lt(after, 0.03, "港 %d 平滑后基本没有整格台阶" % id)


## 只改水、岸、地面平面格；船体、码头、盒体格的细格与不平滑时一致。
func test_smoothing_keeps_other_cells() -> void:
	for id: int in INDIA:
		var geometry: Hd2dCityGeometry = _stepped(id)
		if geometry == null:
			return
		var plain: Hd2dCityGeometry = _stepped(id, false)
		var smooth: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var original: PackedByteArray = Hd2dCityHarbor.fine_cells(plain)
		var map: CityMapDef = geometry.map
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var changed: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				var editable: bool = Hd2dCityHarbor.smoothable(geometry, cell)
				for index: int in Hd2dCityHarbor.FINE * Hd2dCityHarbor.FINE:
					var at: int = (
						(y * Hd2dCityHarbor.FINE + index / Hd2dCityHarbor.FINE) * stride
						+ x * Hd2dCityHarbor.FINE
						+ index % Hd2dCityHarbor.FINE
					)
					if smooth[at] == original[at]:
						continue
					changed += 1
					assert_true(editable, "港 %d 改动只落在平面格 %s" % [id, cell])
		assert_gt(changed, 0, "港 %d 岸线有改动" % id)


## 挨岸水格平滑后露出的一角铺陆地邻格的地面材质，不是水的占位色。
func test_exposed_bank_has_ground() -> void:
	for id: int in [85, 92]:
		var geometry: Hd2dCityGeometry = _stepped(id)
		if geometry == null:
			return
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		var layers: Image = _layers(root)
		assert_not_null(layers, "港 %d 找得到地面层号图" % id)
		if layers == null:
			return
		var fine: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var map: CityMapDef = geometry.map
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var exposed: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				if geometry.category(cell) != "water":
					continue
				var dry: bool = false
				for index: int in Hd2dCityHarbor.FINE * Hd2dCityHarbor.FINE:
					var at: int = (
						(y * Hd2dCityHarbor.FINE + index / Hd2dCityHarbor.FINE) * stride
						+ x * Hd2dCityHarbor.FINE
						+ index % Hd2dCityHarbor.FINE
					)
					dry = dry or fine[at] == 0
				if not dry:
					continue
				exposed += 1
				assert_gt(layers.get_pixelv(cell).r8, 0, "港 %d 露底水格 %s 有地面材质" % [id, cell])
		assert_gt(exposed, 0, "港 %d 有平滑后露底的水格" % id)


## 没列在 coast_smooth 里的港（里斯本）不平滑。
func test_other_ports_unchanged() -> void:
	var geometry: Hd2dCityGeometry = _geometry(0, true, &"south_europe")
	if geometry == null:
		return
	assert_eq(Hd2dCityHarbor.smooth_radius(geometry), 0, "里斯本不平滑（南欧区开关关着）")
	var south: Hd2dCityGeometry = _geometry(3, true, &"south_europe")
	assert_eq(Hd2dCityHarbor.smooth_radius(south), 0, "南欧区开关关着")


## 推广约束（主导 2026-11-20）：各区全开时，码头、岸沿、铺石、墙、船等不可平滑格与原版像素掩码格周围 1 格内、
## 窄水道里，细格与不平滑时逐像素一致；可平滑的岸线仍有改动。
func test_locked_edges_unchanged_when_every_region_on() -> void:
	var samples: Dictionary = {
		0: &"south_europe", 27: &"north_europe", 2: &"islamic", 94: &"china", 98: &"japan"
	}
	for id: int in samples:
		var region: StringName = samples[id]
		var geometry: Hd2dCityGeometry = _geometry(id, true, region, true)
		if geometry == null:
			return
		var plain: Hd2dCityGeometry = _geometry(id, false, region)
		assert_gt(Hd2dCityHarbor.smooth_radius(geometry), 0, "港 %d 全开时平滑" % id)
		var smooth: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var original: PackedByteArray = Hd2dCityHarbor.fine_cells(plain)
		var map: CityMapDef = geometry.map
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
		var locked_changed: int = 0
		var changed: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				var guard: bool = _near_locked(geometry, water, cell)
				for index: int in Hd2dCityHarbor.FINE * Hd2dCityHarbor.FINE:
					var at: int = (
						(y * Hd2dCityHarbor.FINE + index / Hd2dCityHarbor.FINE) * stride
						+ x * Hd2dCityHarbor.FINE
						+ index % Hd2dCityHarbor.FINE
					)
					if smooth[at] == original[at]:
						continue
					changed += 1
					if guard:
						locked_changed += 1
		gut.p("港 %d 改动细格 %d" % [id, changed])
		assert_eq(locked_changed, 0, "港 %d 锁定格周围 1 格内逐像素不变" % id)


## 本格或 8 邻格是不可平滑格、原版掩码格或窄水道水格。
func _near_locked(geometry: Hd2dCityGeometry, water: PackedByteArray, cell: Vector2i) -> bool:
	var map: CityMapDef = geometry.map
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var near: Vector2i = cell + Vector2i(dx, dy)
			if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
				continue
			if not Hd2dCityHarbor.smoothable(geometry, near):
				return true
			if not geometry.art_key(near, "water_mask").is_empty():
				return true
			if (
				water[near.y * map.width + near.x] == 1
				and Hd2dCityHarbor._narrow(water, map, near, 2)
			):
				return true
	return false


func _layers(root: Node) -> Image:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		var material: ShaderMaterial = mesh.material_override as ShaderMaterial
		if material == null:
			continue
		var texture: Variant = material.get_shader_parameter(&"cell_layers")
		if texture is Texture2D:
			var image: Texture2D = texture
			return image.get_image()
	return null


## 北欧返修（主导 2026-11-20）：运河、水池等静水面不画碎沫与浪线（浪花量贴图 A 为 0），开阔水面照旧。
func test_calm_water_has_no_surf() -> void:
	var geometry: Hd2dCityGeometry = _geometry(33, true, &"north_europe", true)
	if geometry == null:
		return
	var tuning: Dictionary = Hd2dCityHarbor.smooth_tuning(geometry)
	assert_false(tuning.is_empty(), "北欧有画面参数")
	var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
	var image: Image = Hd2dCityHarbor._surf_map(geometry, water, tuning, Color(0.3, 0.6, 0.64, 0.5))
	var map: CityMapDef = geometry.map
	var open: PackedByteArray = Hd2dCityHarbor._open_water(water, map)
	var calm: int = 0
	var lively: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var at: int = y * map.width + x
			if water[at] == 0:
				continue
			var alpha: float = image.get_pixel(x, y).a
			if open[at] == 0 or Hd2dCityHarbor._narrow(water, map, Vector2i(x, y), 3):
				calm += 1
				assert_almost_eq(alpha, 0.0, 0.01, "静水格 %s 不画碎沫" % Vector2i(x, y))
			else:
				lively += 1
				assert_gt(alpha, 0.4, "开阔水格 %s 照旧" % Vector2i(x, y))
	assert_gt(calm, 0, "阿姆斯特丹有运河、水池")
	assert_gt(lively, 0, "阿姆斯特丹有开阔水面")
	var india: Hd2dCityGeometry = _geometry(85)
	if india != null:
		assert_true(Hd2dCityHarbor.smooth_tuning(india).is_empty(), "印度没有画面参数，水面照旧")


## 水面只往空地上扩：人站不上去的陆地格、石材路面格、图块道具格平滑前后细格一致（伦敦白沫压木箱与砖地）。
func test_water_does_not_grow_onto_props_or_paving() -> void:
	for id: int in [29, 33]:
		var region: StringName = &"north_europe"
		var geometry: Hd2dCityGeometry = _geometry(id, true, region, true)
		if geometry == null:
			return
		var plain: Hd2dCityGeometry = _geometry(id, false, region)
		var smooth: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var original: PackedByteArray = Hd2dCityHarbor.fine_cells(plain)
		var map: CityMapDef = geometry.map
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				if water[y * map.width + x] == 1:
					continue
				var guarded: bool = (
					not geometry.stands_on(cell)
					or Hd2dCityPaving.stone(geometry, cell) == 255
					or not geometry.tile_prop(cell).is_empty()
				)
				if not guarded:
					continue
				for index: int in Hd2dCityHarbor.FINE * Hd2dCityHarbor.FINE:
					var at: int = (
						(y * Hd2dCityHarbor.FINE + index / Hd2dCityHarbor.FINE) * stride
						+ x * Hd2dCityHarbor.FINE
						+ index % Hd2dCityHarbor.FINE
					)
					assert_eq(smooth[at], original[at], "港 %d 格 %s 不长出水面" % [id, cell])


## 可走的陆地格平滑后格心周围半格（中间 2×2 细格）仍是地面（主导 2026-11-20 卑尔根：岬角尖削圆后人物像踩在水里）。
func test_walkable_cells_keep_ground_under_feet() -> void:
	var worst: int = 0
	var pairs: Array = _region_maps(
		[&"north_europe", &"islamic", &"americas", &"africa", &"southeast_asia", &"japan", &"china"]
	)
	assert_gt(pairs.size(), 30, "港表里找得到各区地图")
	for pair: Array in pairs:
		var id: int = pair[0]
		var region: StringName = pair[1]
		var geometry: Hd2dCityGeometry = _geometry(id, true, region)
		if geometry == null:
			return
		var smooth: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var map: CityMapDef = geometry.map
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
		var wet: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				if water[y * map.width + x] == 1 or not geometry.stands_on(cell):
					continue
				for index: int in 4:
					var fx: int = x * Hd2dCityHarbor.FINE + 1 + index % 2
					var fy: int = y * Hd2dCityHarbor.FINE + 1 + index / 2
					if smooth[fy * stride + fx] == 1:
						wet += 1
						assert_eq(smooth[fy * stride + fx], 0, "港 %d 可走格 %s 格心不露水" % [id, cell])
						break
		worst = maxi(worst, wet)
	gut.p("已开区各港格心露水的可走格最多 %d 格" % worst)


## 伊斯兰按用户 2026-11-20 选的“整条平滑成斜线”：铺石岸也平滑（水面会长上石材格）、不换逐格浪花，只开格心不露水。
func test_islamic_uses_india_profile_with_feet_guard() -> void:
	var geometry: Hd2dCityGeometry = _stepped(73, true, &"islamic")
	if geometry == null:
		return
	var tuning: Dictionary = Hd2dCityHarbor.smooth_tuning(geometry)
	assert_false(Hd2dSceneDesc.flag(tuning, "surf_map", true), "伊斯兰不换逐格浪花")
	assert_false(Hd2dSceneDesc.flag(tuning, "guard_props", true), "伊斯兰铺石岸也平滑")
	assert_true(Hd2dSceneDesc.flag(tuning, "keep_feet", false), "伊斯兰保留格心不露水")
	# 对照：同港按北欧那样不让水面长上道具、石材、站不上去的格，伊斯兰的平滑改动应更多（铺石岸也平滑）。
	var guarded: Hd2dCityGeometry = _stepped(73, true, &"islamic")
	var rules: Dictionary = guarded.prop_rules.duplicate(true)
	var smooth_rule: Dictionary = rules["coast_smooth"]
	var tunings: Dictionary = smooth_rule["tuning"]
	var islamic: Dictionary = tunings["islamic"]
	islamic["guard_props"] = true
	guarded.prop_rules = rules
	var plain: Hd2dCityGeometry = _stepped(73, false, &"islamic")
	var original: PackedByteArray = Hd2dCityHarbor.fine_cells(plain)
	var changed: int = 0
	var changed_guarded: int = 0
	var smooth: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
	var fenced: PackedByteArray = Hd2dCityHarbor.fine_cells(guarded)
	for at: int in original.size():
		changed += int(smooth[at] != original[at])
		changed_guarded += int(fenced[at] != original[at])
	gut.p("港 73 平滑改动细格 %d（北欧式护格时 %d）" % [changed, changed_guarded])
	assert_gt(changed, changed_guarded, "伊斯兰铺石岸、道具格旁也平滑，改动比护格时多")


## 港表里属于这些文化区的 [地图号, 文化区]（同一地图同一区只取一次；补给港共用地图 100，按区各取一次）。
func _region_maps(regions: Array) -> Array:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("tables/ports.json")
	if directory.is_empty() or not PackFiles.exists(path):
		return []
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var table: Dictionary = parsed if parsed is Dictionary else {}
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var seen: Dictionary = {}
	var result: Array = []
	for raw: Variant in table.get("entries", []):
		var entry: Dictionary = raw
		var region: StringName = reader.culture_region(str(entry["key"]))
		var id: int = entry["map_id"]
		if region in regions and not seen.has([id, region]):
			seen[[id, region]] = true
			result.append([id, region])
	return result


## 热带三区（用户 2026-11-20 选“沙岸平滑，石堤边不加白沫”）：贴着码头、石堤等人造直边的水格浪花量为 0，
## 挨沙土岸的水格照常；码头石材格平滑前后细格一致（直边不磨）；土色主街挨水处照常平滑。
func test_tropics_hard_edges_calm_sand_surfs() -> void:
	for id: int in [46, 52]:
		var geometry: Hd2dCityGeometry = _geometry(id, true, &"americas")
		if geometry == null:
			return
		var tuning: Dictionary = Hd2dCityHarbor.smooth_tuning(geometry)
		assert_true(Hd2dSceneDesc.flag(tuning, "hard_calm", false), "港 %d 开 hard_calm" % id)
		var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
		var hard: PackedByteArray = Hd2dCityHarbor._hard_edges(geometry, water, tuning)
		# 海区浪花量很低（如非洲港 65 的 0.15，A 通道 0.075）时也按 surf_floor 补到下限。
		var surf: Image = Hd2dCityHarbor._surf_map(geometry, water, tuning, Color(1, 1, 1, 0.075))
		var map: CityMapDef = geometry.map
		var calm: int = 0
		var lively: int = 0
		for y: int in map.height:
			for x: int in map.width:
				if water[y * map.width + x] == 0:
					continue
				var alpha: float = surf.get_pixel(x, y).a
				if hard[y * map.width + x] == 1:
					calm += 1
					assert_almost_eq(alpha, 0.0, 0.01, "港 %d 直边旁水格 %d,%d 不画碎沫" % [id, x, y])
				elif alpha > 0.4:
					lively += 1
		assert_gt(calm, 0, "港 %d 有贴着人造直边的水格" % id)
		assert_gt(lively, 0, "港 %d 其余水格照常有浪花" % id)
		var plain: Hd2dCityGeometry = _geometry(id, false, &"americas")
		var smooth: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var original: PackedByteArray = Hd2dCityHarbor.fine_cells(plain)
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var quays: int = 0
		for y: int in map.height:
			for x: int in map.width:
				if water[y * map.width + x] == 1:
					continue
				if not Hd2dCityHarbor.quay_stone(geometry, Vector2i(x, y)):
					continue
				quays += 1
				for index: int in Hd2dCityHarbor.FINE * Hd2dCityHarbor.FINE:
					var at: int = (
						(y * Hd2dCityHarbor.FINE + index / Hd2dCityHarbor.FINE) * stride
						+ x * Hd2dCityHarbor.FINE
						+ index % Hd2dCityHarbor.FINE
					)
					assert_eq(smooth[at], original[at], "港 %d 石材格 %d,%d 不磨" % [id, x, y])
		assert_gt(quays, 0, "港 %d 有码头石材格" % id)


## 沙土岸的岸形不受 guard_stone 影响（主导 2026-11-20：65 沙岸退回圆角台阶，是土色主街被当石材护住）：
## 开与不开 guard_stone 平滑结果逐细格一致，只有码头石材格两格内可以不同。
func test_tropics_sand_shape_ignores_guard_stone() -> void:
	for pair: Array in [
		[65, &"africa"], [88, &"southeast_asia"], [46, &"americas"], [52, &"americas"]
	]:
		var id: int = pair[0]
		var region: StringName = pair[1]
		var geometry: Hd2dCityGeometry = _geometry(id, true, region)
		if geometry == null:
			return
		var loose: Hd2dCityGeometry = _geometry(id, true, region)
		var rules: Dictionary = loose.prop_rules.duplicate(true)
		var smooth_rule: Dictionary = rules["coast_smooth"]
		var tunings: Dictionary = smooth_rule["tuning"]
		var tuning: Dictionary = tunings[str(region)]
		tuning["guard_stone"] = false
		loose.prop_rules = rules
		# 走游戏里同一条路径：先搭城（铺地会改写格的材质键），再取细格。
		add_child_autofree(geometry.build())
		add_child_autofree(loose.build())
		var guarded: PackedByteArray = Hd2dCityHarbor.fine_cells(geometry)
		var free: PackedByteArray = Hd2dCityHarbor.fine_cells(loose)
		var map: CityMapDef = geometry.map
		var near_quay: PackedByteArray = PackedByteArray()
		near_quay.resize(map.width * map.height)
		for y: int in map.height:
			for x: int in map.width:
				if not Hd2dCityHarbor.quay_stone(geometry, Vector2i(x, y)):
					continue
				for dy: int in range(-2, 3):
					for dx: int in range(-2, 3):
						var nx: int = clampi(x + dx, 0, map.width - 1)
						var ny: int = clampi(y + dy, 0, map.height - 1)
						near_quay[ny * map.width + nx] = 1
		var stride: int = map.width * Hd2dCityHarbor.FINE
		var differ: int = 0
		for at: int in guarded.size():
			var cell: int = (
				(at / stride) / Hd2dCityHarbor.FINE * map.width
				+ (at % stride) / Hd2dCityHarbor.FINE
			)
			if near_quay[cell] == 0 and guarded[at] != free[at]:
				differ += 1
		assert_eq(differ, 0, "港 %d 码头石材以外的岸形与不护石材时一致" % id)


## 游戏里先搭城（铺地把沙地格的材质键换成本区的地面键）再判码头石材：非洲港 65 的码头、主街、空地同是
## ground_earth，搭城后沙地格的材质也是 ground_earth。只比材质会把整片沙地当码头护住，岸线退回台阶
## （主导 2026-11-20 实拍核出；无头不搭城时材质还是图块的 ground_dirt，漏掉了）。
func test_quay_stone_after_build_ignores_same_ground() -> void:
	var geometry: Hd2dCityGeometry = _geometry(65, true, &"africa")
	if geometry == null:
		return
	add_child_autofree(geometry.build())
	var map: CityMapDef = geometry.map
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	var quay_key: String = Hd2dSceneDesc.text(keys, "quay", "")
	var same_material: int = 0
	var quay: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if (
				Hd2dCityPaving.stone(geometry, cell) == 255
				and geometry.art_key(cell, "material") == quay_key
			):
				same_material += 1
			quay += int(Hd2dCityHarbor.quay_stone(geometry, cell))
	gut.p("港 65 搭城后材质等于码头键的石材格 %d，算作码头石材 %d" % [same_material, quay])
	assert_gt(same_material, 0, "搭城后沙地格的材质与码头键相同（只比材质会误护）")
	assert_eq(quay, 0, "码头与主街、空地同一种地面时不算码头石材")


## 日本（主导 2026-11-20 定 A）：堺 98 的沙色岸是铺地类图块、连同旁边的岸格都锁定不平滑，锁定的岸边不画碎沫；
## 长崎 99 码头间一格宽的运河不画碎沫（直边格本身也不留浪花量，按格过滤不渗进水道）。
func test_japan_locked_edges_calm() -> void:
	for id: int in [98, 99]:
		var geometry: Hd2dCityGeometry = _geometry(id, true, &"japan")
		if geometry == null:
			return
		add_child_autofree(geometry.build())
		var tuning: Dictionary = Hd2dCityHarbor.smooth_tuning(geometry)
		var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
		var editable: PackedByteArray = Hd2dCityHarbor.editable_cells(geometry)
		var surf: Image = Hd2dCityHarbor._surf_map(geometry, water, tuning, Color(1, 1, 1, 0.5))
		var map: CityMapDef = geometry.map
		var checked: int = 0
		for y: int in map.height:
			for x: int in map.width:
				if water[y * map.width + x] == 1 or editable[y * map.width + x] == 1:
					continue
				assert_almost_eq(
					surf.get_pixel(x, y).a, 0.0, 0.01, "港 %d 锁定岸格 %d,%d 不留浪花量" % [id, x, y]
				)
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var near: Vector2i = Vector2i(x, y) + step
					if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
						continue
					if water[near.y * map.width + near.x] == 0:
						continue
					checked += 1
					assert_almost_eq(
						surf.get_pixelv(near).a, 0.0, 0.01, "港 %d 锁定岸旁水格 %s 不画碎沫" % [id, near]
					)
		assert_gt(checked, 0, "港 %d 有锁定岸旁的水格" % id)


## 北欧近岸浪线门槛（主导 2026-11-21 斯德哥尔摩 37：浪花量低的静水面上一道道淡色弧线）：港内水面材质带
## line_min_surf，北欧取配置值；没写的区（印度）为 0，浪线照旧。
func test_north_europe_line_min_surf() -> void:
	var geometry: Hd2dCityGeometry = _geometry(37, true, &"north_europe")
	if geometry == null:
		return
	var harbor: Hd2dCityHarbor = Hd2dCityHarbor.new()
	var node: MeshInstance3D = harbor.build(geometry)
	assert_not_null(node, "37 有港内水面")
	if node == null:
		return
	node.free()
	var gate: float = harbor.material.get_shader_parameter(&"line_min_surf")
	assert_almost_eq(gate, 0.5, 0.001, "北欧浪线门槛")
	var india: Hd2dCityHarbor = Hd2dCityHarbor.new()
	var water: MeshInstance3D = india.build(_geometry(82))
	if water != null:
		water.free()
	var none: float = india.material.get_shader_parameter(&"line_min_surf")
	assert_almost_eq(none, 0.0, 0.001, "印度没写，浪线照旧")


## 南欧（主导 2026-11-20）：普通港是原版像素掩码曲线岸、里斯本已验收，一个像素都不动——开关只列补给港地图 100。
## 普通港 18 张图不平滑（smooth_radius 为 0 时岸形、浪花量贴图、离岸距离图都走原逻辑），细格与去掉配置时逐格一致；
## 南欧补给港照常平滑。
func test_south_europe_only_supply_port() -> void:
	var pairs: Array = _region_maps([&"south_europe"])
	assert_gt(pairs.size(), 18, "港表里找得到南欧各图（含补给港）")
	var regular: int = 0
	for pair: Array in pairs:
		var id: int = pair[0]
		var geometry: Hd2dCityGeometry = _geometry(id, true, &"south_europe")
		if geometry == null:
			return
		if id == 100:
			assert_gt(Hd2dCityHarbor.smooth_radius(geometry), 0, "南欧补给港平滑")
			continue
		regular += 1
		assert_eq(Hd2dCityHarbor.smooth_radius(geometry), 0, "南欧港 %d 不平滑" % id)
		assert_true(Hd2dCityHarbor.smooth_tuning(geometry).is_empty(), "南欧港 %d 不取画面参数" % id)
		var plain: Hd2dCityGeometry = _geometry(id, false, &"south_europe")
		assert_eq(
			Hd2dCityHarbor.fine_cells(geometry),
			Hd2dCityHarbor.fine_cells(plain),
			"南欧港 %d 细格与去掉配置时一致" % id
		)
	assert_eq(regular, 18, "南欧普通港 18 张图")
