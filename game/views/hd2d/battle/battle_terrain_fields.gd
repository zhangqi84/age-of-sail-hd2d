# hd2d.md §11.4 V5：海战地形场计算（从 BattleTerrain 搬出，纯静态，可在后台线程跑，便于测试）。
# 按规则地形类别算高度图、离岸距离、水深与碎浪离岸距离、绘制岸图用的有符号离岸距离与六边格离海距离。
# 只读规则地形类别，不读规则状态、不碰规则随机流。BattleTerrain 保留外部引用的常量别名。
class_name BattleTerrainFields
extends RefCounted

## 战场外四周多铺的格数：规则视窗贴边时镜头仍看得到陆海（横向画面比视窗宽）。
const MARGIN: Vector2i = Vector2i(10, 8)
## 高度采样：每格几个网格点（粗格先硬采样、模糊，再放大到细格）。
const COARSE: int = 2
const FINE: int = 4
## 高度图的值域（与区块一致：16 位映射到 hrange，着色器再乘 hscale）。
const HRANGE: Vector2 = Vector2(-1.0, 24.0)
const HSCALE: float = 0.9
## 各类格的地面高度（格心处，世界单位）：海底、海岸、内陆基准与内陆起伏幅度。
const SEA_FLOOR: float = -0.9
const COAST_HEIGHT: float = 0.12
const LAND_HEIGHT: float = 0.45
const LAND_RELIEF: float = 0.9
## 离岸越远地势越高（效果图第四轮：岸后是起伏的山坡）：每离岸一格升高多少、最多升多少。
## battle.json 的 land 段可覆盖（rise_per_cell、rise_max、relief）。
const INLAND_RISE: float = 0.75
const INLAND_RISE_MAX: float = 6.5
const COAST_RANGE: float = 2.4
## 绘制图模式下陆地压平的高度（略高于海岸，绘制图平面再高一点盖住）。
const PAINTED_LAND: float = 0.3
## 绘制图的岸线至少收进规则陆地格边界多少格（用户 2026-10-24：船不能进到贴图的过渡带，规则海格上只显示引擎海面）。
const PAINT_INSET: float = 0.6
## 绘制图下地面在水面下多留一段平台（格，RC-424）。岸图淡入段最宽到约 0.9 格（侧岸扭动 + edge_warp），
## 原来地面在岸线距离 0.15 格起就抬出水面，侧岸透明处露出规则陆格的绿地，陆格边界是直的，看着又是一刀切。
## 只把抬起处往内陆推，水下坡（透过海面看到的浅水色）位置不变，正面岸的浅水带照旧。再留约半格给高度图的模糊。
const PAINT_GROUND_SHELF: float = 1.15


## 地形场（静态，便于测试）：hmap（16 位高度，RG8）、coast（离岸距离，R）、depth（水深 R，碎浪离岸距离 G）、
## 以及是否有陆地。网格覆盖 region：战场四周外扩 MARGIN 格，越界格取最近的战场格。
static func fields_for(
	classes: PackedByteArray, cell_size: float, land_params: Dictionary = {}
) -> Dictionary:
	var rise_per_cell: float = Hd2dSceneDesc.number(land_params, "rise_per_cell", INLAND_RISE)
	var rise_max: float = Hd2dSceneDesc.number(land_params, "rise_max", INLAND_RISE_MAX)
	var relief: float = Hd2dSceneDesc.number(land_params, "relief", LAND_RELIEF)
	var profile: String = land_params.get("profile", "")
	# painted：整张海岸绘制图（hd2d-battle-coast-paintings.md），陆地压平，同样按平滑后的离岸距离取高。
	var painted: bool = profile == "painted"
	var terrace: bool = profile == "terrace" or painted
	var hex: BattleHexProjection = BattleHexProjection.new(1.0)
	var grid: Vector2i = Vector2i(BattleMap.WIDTH, BattleMap.HEIGHT) + MARGIN * 2
	var coarse: Vector2i = grid * COARSE
	var height: PackedFloat32Array = []
	height.resize(coarse.x * coarse.y)
	var land: PackedByteArray = []
	land.resize(coarse.x * coarse.y)
	var any_land: bool = false
	var kinds: PackedByteArray = []
	kinds.resize(coarse.x * coarse.y)
	for y: int in coarse.y:
		for x: int in coarse.x:
			var point: Vector3 = Vector3(
				(x + 0.5) / COARSE - MARGIN.x, 0.0, (y + 0.5) / COARSE - MARGIN.y
			)
			var cell: Vector2i = hex.cell_at(point)
			cell = Vector2i(
				clampi(cell.x, 0, BattleMap.WIDTH - 1), clampi(cell.y, 0, BattleMap.HEIGHT - 1)
			)
			var kind: int = classes[cell.y * BattleMap.WIDTH + cell.x]
			kinds[y * coarse.x + x] = kind
			land[y * coarse.x + x] = 1 if kind != CombatService.TerrainClass.WATER else 0
			any_land = any_land or kind != CombatService.TerrainClass.WATER
	# 离岸距离（格）先算，内陆高度随它升高。
	var inland_cells: PackedFloat32Array = _distance(land, coarse, 1)
	var sea_distance: PackedFloat32Array = _distance(land, coarse, 0)
	var signed: PackedFloat32Array = []
	# 绘制图：按规则陆地格的真实边界（细格）算离海距离，岸线收进陆地格（见 PAINT_INSET）。
	var hex_inland: PackedFloat32Array = []
	if painted:
		hex_inland = _hex_inland(classes, grid, inland_cells, sea_distance)
	if terrace:
		signed = _smoothed_signed(inland_cells, sea_distance, coarse)
		inland_cells = signed.duplicate()
		for index: int in inland_cells.size():
			inland_cells[index] = maxf(inland_cells[index], 0.0)
	for y: int in coarse.y:
		for x: int in coarse.x:
			var index: int = y * coarse.x + x
			var kind: int = kinds[index]
			var value: float = SEA_FLOOR
			if terrace and any_land:
				# 台地剖面整片按平滑后的有符号离岸距离取高：陆上按剖面，海上一格内从岸高降到海底。
				# 不再按六边格类别分海岸与陆地，岸线与陡坎不带半格的扇贝（第八轮北地点的波浪）。
				var along: float = signed[index] / COARSE
				if painted:
					# 地面在画的岸线外一律沉到水下（再多沉 0.15 格），透明的过渡带底下是引擎海面；岸线往内陆再留
					# PAINT_GROUND_SHELF 格贴着水面下的平台，岸图半透明处底下是浅水，不露地面。
					var fine_index: int = (
						floori((y + 0.5) * FINE / COARSE) * grid.x * FINE
						+ floori((x + 0.5) * FINE / COARSE)
					)
					along = minf(along, hex_inland[fine_index] - PAINT_INSET) - 0.15
					if along > 0.0:
						along = maxf(along - PAINT_GROUND_SHELF, 0.0)
				var at: Vector2 = Vector2(
					(x + 0.5) / COARSE - MARGIN.x, (y + 0.5) / COARSE - MARGIN.y
				)
				if along <= 0.0 and painted:
					value = lerpf(-0.08, SEA_FLOOR, smoothstep(0.0, 1.0, -along))
				elif along <= 0.0:
					value = lerpf(COAST_HEIGHT, SEA_FLOOR, smoothstep(0.0, 1.0, -along))
				elif painted:
					value = lerpf(COAST_HEIGHT, PAINTED_LAND, smoothstep(0.0, 0.4, along))
				else:
					value = terrace_height(along, at, land_params)
			elif kind == CombatService.TerrainClass.COAST:
				value = COAST_HEIGHT
			elif kind == CombatService.TerrainClass.LAND:
				var point: Vector2 = Vector2(
					(x + 0.5) / COARSE - MARGIN.x, (y + 0.5) / COARSE - MARGIN.y
				)
				var inland: float = inland_cells[index] / COARSE
				if terrace:
					value = terrace_height(inland, point, land_params)
				else:
					var rise: float = minf(inland * rise_per_cell, rise_max)
					value = (
						LAND_HEIGHT
						+ rise * (0.55 + 0.9 * _relief(point * 0.6))
						+ relief * _relief(point)
					)
			height[index] = value
	# 台地剖面的岩岸陡坎只有约一格宽，只模糊一遍，免得磨成缓坡。
	for _pass: int in 1 if terrace else 2:
		height = _blur(height, coarse)
	var land_distance: PackedFloat32Array = inland_cells
	var inland_image: Image = Image.create_empty(coarse.x, coarse.y, false, Image.FORMAT_RF)
	var signed_image: Image = Image.create_empty(coarse.x, coarse.y, false, Image.FORMAT_RF)
	var smooth: Image = Image.create_empty(coarse.x, coarse.y, false, Image.FORMAT_RF)
	var coast: Image = Image.create_empty(coarse.x, coarse.y, false, Image.FORMAT_RG8)
	var depth: Image = Image.create_empty(coarse.x, coarse.y, false, Image.FORMAT_RG8)
	var cells_per_sample: float = cell_size / COARSE
	for y: int in coarse.y:
		for x: int in coarse.x:
			var index: int = y * coarse.x + x
			smooth.set_pixel(x, y, Color(height[index], 0.0, 0.0))
			var inland: float = land_distance[index] * cells_per_sample
			inland_image.set_pixel(x, y, Color(land_distance[index] / COARSE, 0.0, 0.0))
			var reach: float = signed[index] if terrace else land_distance[index]
			signed_image.set_pixel(x, y, Color(reach / COARSE, 0.0, 0.0))
			var near: float = (
				0.0 if land[index] == 0 else clampf(1.0 - inland / COAST_RANGE, 0.0, 1.0)
			)
			coast.set_pixel(x, y, Color(near, 0.0, 0.0))
			var offshore: float = sea_distance[index] * cells_per_sample
			var surf: float = offshore
			if painted and not signed.is_empty():
				surf = BattleSurf.offshore_at(signed, hex_inland, Vector2i(x, y), grid.x, cell_size)
			depth.set_pixel(
				x, y, Color(clampf(offshore / 6.0, 0.0, 1.0), clampf(surf / 6.0, 0.0, 1.0), 0.0)
			)
	# 顶点按高度图格点取（texelFetch）：浮点高度先放大到细格让岸线圆滑，再编成 16 位两字节。
	# 离岸、水深是线性取样，粗格即可。
	var fine: Vector2i = grid * FINE + Vector2i.ONE
	smooth.resize(fine.x, fine.y, Image.INTERPOLATE_CUBIC)
	var hmap: Image = Image.create_empty(fine.x, fine.y, false, Image.FORMAT_RG8)
	var smoothed: PackedFloat32Array = smooth.get_data().to_float32_array()
	for y: int in fine.y:
		for x: int in fine.x:
			var raw: float = smoothed[y * fine.x + x]
			var encoded: int = clampi(
				roundi(inverse_lerp(HRANGE.x, HRANGE.y, raw / HSCALE) * 65535.0), 0, 65535
			)
			hmap.set_pixel(x, y, Color8(encoded >> 8, encoded & 0xff, 0))
	var hex_image: Image = null
	if painted:
		# RC-369：浮点图整块写入（与逐点 set_pixel 存的同是 32 位浮点，逐位一致）。
		hex_image = Image.create_from_data(
			grid.x * FINE, grid.y * FINE, false, Image.FORMAT_RF, hex_inland.to_byte_array()
		)
	return {
		"hex": hex_image,
		"hmap": hmap,
		"coast": coast,
		"depth": depth,
		"any_land": any_land,
		"height": smooth,
		"inland": inland_image,
		"signed": signed_image,
	}


## 台地剖面（第三轮，效果图第 4 轮）：岸边 → 岩岸陡坎 → 台地缓坡（小镇）→ 山坡逐级升高（脊线与山谷）→ 远山。
## inland 为离岸格数，point 为格坐标（噪声用），高度单位为世界单位。参数见 battle.json land 段。
static func terrace_height(inland: float, point: Vector2, land: Dictionary) -> float:
	var cliff_from: float = Hd2dSceneDesc.number(land, "cliff_from", 0.3)
	var cliff_to: float = Hd2dSceneDesc.number(land, "cliff_to", 1.2)
	var cliff: float = Hd2dSceneDesc.number(land, "cliff_height", 2.6)
	var terrace_to: float = Hd2dSceneDesc.number(land, "terrace_to", 4.0)
	var terrace_rise: float = Hd2dSceneDesc.number(land, "terrace_rise", 0.35)
	var hill_rise: float = Hd2dSceneDesc.number(land, "hill_rise", 1.35)
	var hill_max: float = Hd2dSceneDesc.number(land, "rise_max", 12.0)
	var ridge: float = Hd2dSceneDesc.number(land, "relief", 1.2)
	# 陡坎宽窄与高低沿岸变化，岸线不是一条直坎。
	var wobble: float = (_relief(point * 0.8) - 0.5) * 0.5
	var t: float = clampf(
		(inland - cliff_from - wobble) / maxf(cliff_to - cliff_from, 0.1), 0.0, 1.0
	)
	var value: float = (
		COAST_HEIGHT + cliff * (0.8 + 0.4 * _relief(point * 0.5)) * smoothstep(0.0, 1.0, t)
	)
	if inland > cliff_to:
		value += (minf(inland, terrace_to) - cliff_to) * terrace_rise
		value += 0.35 * ridge * (_relief(point * 1.3) - 0.5)
	# 第二道坎（step_at 格处升 step_height，约半格宽）：画面只露出一条陆地时多一层台地。
	var step_height: float = Hd2dSceneDesc.number(land, "step_height", 0.0)
	if step_height > 0.0:
		var step_at: float = Hd2dSceneDesc.number(land, "step_at", terrace_to)
		value += step_height * smoothstep(0.0, 1.0, (inland - step_at - wobble) / 0.5)
	if inland > terrace_to:
		var hill: float = minf((inland - terrace_to) * hill_rise, hill_max)
		# 脊线：两层噪声相乘，坡上有山梁与山谷，不是均匀的斜面。
		var shape: float = 0.55 + 0.9 * _relief(point * 0.45) * (0.6 + 0.8 * _relief(point * 1.1))
		value += hill * shape * minf(1.0, (inland - terrace_to) / 1.5)
	return value


## 内陆起伏：格坐标散列的平滑噪声，0–1。只做画面，不读规则随机。
static func _relief(point: Vector2) -> float:
	var base: Vector2 = point * 0.35
	var cell: Vector2 = base.floor()
	var f: Vector2 = base - cell
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var a: float = _hash(cell)
	var b: float = _hash(cell + Vector2(1, 0))
	var c: float = _hash(cell + Vector2(0, 1))
	var d: float = _hash(cell + Vector2(1, 1))
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)


static func _hash(point: Vector2) -> float:
	var h: int = (int(point.x) * 73856093) ^ (int(point.y) * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xffff) / 65535.0


## 台地剖面用的离岸距离：六边格拼出的岸线是一串半格的扇贝，陡坎沿它走会成锯齿（第六轮北地点）。
## 取有符号距离（陆上为正、海上为负）模糊六遍（三遍仍留半格起伏的波浪）陡坎与岩壁沿平滑的曲线走（调用方截到 0 以上作离岸距离，海上部分用来降到海底）。
static func _smoothed_signed(
	inland: PackedFloat32Array, sea: PackedFloat32Array, size: Vector2i
) -> PackedFloat32Array:
	var signed: PackedFloat32Array = inland.duplicate()
	for index: int in signed.size():
		signed[index] = inland[index] - sea[index]
	for _pass: int in 6:
		signed = _blur(signed, size)
	return signed


## 细格（每格 FINE 点）上到最近规则海格的距离（格）：陆上为正，海上为负的半个细格。
## 粗格离岸、离海都超过 1.5 格的地方直接沿用粗格类别，只在岸线附近逐点判格（省时）。
static func _hex_inland(
	classes: PackedByteArray, grid: Vector2i, inland: PackedFloat32Array, sea: PackedFloat32Array
) -> PackedFloat32Array:
	var hex: BattleHexProjection = BattleHexProjection.new(1.0)
	var size: Vector2i = grid * FINE
	var coarse_width: int = grid.x * COARSE
	var mask: PackedByteArray = []
	mask.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var coarse_index: int = (
				floori(float(y * COARSE) / FINE) * coarse_width + floori(float(x * COARSE) / FINE)
			)
			var land: int = 0
			if inland[coarse_index] >= 3.0:
				land = 1
			elif sea[coarse_index] < 3.0:
				var point: Vector3 = Vector3(
					(x + 0.5) / FINE - MARGIN.x, 0.0, (y + 0.5) / FINE - MARGIN.y
				)
				var cell: Vector2i = hex.cell_at(point)
				cell = Vector2i(
					clampi(cell.x, 0, BattleMap.WIDTH - 1), clampi(cell.y, 0, BattleMap.HEIGHT - 1)
				)
				var kind: int = classes[cell.y * BattleMap.WIDTH + cell.x]
				land = 1 if kind != CombatService.TerrainClass.WATER else 0
			mask[y * size.x + x] = land
	var distance: PackedFloat32Array = _distance(mask, size, 1)
	for index: int in distance.size():
		distance[index] = (distance[index] - 0.5) / FINE
	# 两遍 5 点平滑：岸线不跟着六边格的锯齿起伏（扇贝），收边 PAINT_INSET 已计入平滑带来的外扩。
	for _pass: int in 2:
		distance = _box5(distance, size)
	return distance


## 5 点横、竖两向盒式平滑（边缘按最近点延伸）。RC-369：内部点展开求和，累加顺序与边缘的通用写法相同（结果逐位一致）。
static func _box5(values: PackedFloat32Array, size: Vector2i) -> PackedFloat32Array:
	var w: int = size.x
	var h: int = size.y
	var across: PackedFloat32Array = values.duplicate()
	for y: int in h:
		var row: int = y * w
		for x: int in w:
			var index: int = row + x
			if x >= 2 and x < w - 2:
				across[index] = (
					(
						0.0
						+ values[index - 2]
						+ values[index - 1]
						+ values[index]
						+ values[index + 1]
						+ values[index + 2]
					)
					/ 5.0
				)
				continue
			var total: float = 0.0
			for dx: int in range(-2, 3):
				total += values[row + clampi(x + dx, 0, w - 1)]
			across[index] = total / 5.0
	var result: PackedFloat32Array = across.duplicate()
	for y: int in h:
		var inner: bool = y >= 2 and y < h - 2
		for x: int in w:
			var index: int = y * w + x
			if inner:
				result[index] = (
					(
						0.0
						+ across[index - 2 * w]
						+ across[index - w]
						+ across[index]
						+ across[index + w]
						+ across[index + 2 * w]
					)
					/ 5.0
				)
				continue
			var total: float = 0.0
			for dy: int in range(-2, 3):
				total += across[clampi(y + dy, 0, h - 1) * w + x]
			result[index] = total / 5.0
	return result


## 3×3 平均（边缘按最近点延伸）。RC-369：内部点展开求和，累加顺序同边缘写法（先行后列），结果逐位一致。
static func _blur(values: PackedFloat32Array, size: Vector2i) -> PackedFloat32Array:
	var w: int = size.x
	var h: int = size.y
	var result: PackedFloat32Array = values.duplicate()
	for y: int in h:
		var inner: bool = y >= 1 and y < h - 1
		for x: int in w:
			var index: int = y * w + x
			if inner and x >= 1 and x < w - 1:
				var up: int = index - w
				var down: int = index + w
				result[index] = (
					(
						0.0
						+ values[up - 1]
						+ values[up]
						+ values[up + 1]
						+ values[index - 1]
						+ values[index]
						+ values[index + 1]
						+ values[down - 1]
						+ values[down]
						+ values[down + 1]
					)
					/ 9.0
				)
				continue
			var total: float = 0.0
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var sx: int = clampi(x + dx, 0, w - 1)
					var sy: int = clampi(y + dy, 0, h - 1)
					total += values[sy * w + sx]
			result[index] = total / 9.0
	return result


## 两遍倒角距离（单位：粗格）：mask 等于 inside 的点到最近的另一类点的距离；另一类点为 0。
static func _distance(mask: PackedByteArray, size: Vector2i, inside: int) -> PackedFloat32Array:
	var far: float = float(size.x + size.y)
	var result: PackedFloat32Array = []
	result.resize(size.x * size.y)
	for index: int in mask.size():
		result[index] = far if mask[index] == inside else 0.0
	var diagonal: float = 1.41421356
	for y: int in size.y:
		for x: int in size.x:
			var index: int = y * size.x + x
			var best: float = result[index]
			if x > 0:
				best = minf(best, result[index - 1] + 1.0)
			if y > 0:
				best = minf(best, result[index - size.x] + 1.0)
				if x > 0:
					best = minf(best, result[index - size.x - 1] + diagonal)
				if x < size.x - 1:
					best = minf(best, result[index - size.x + 1] + diagonal)
			result[index] = best
	for y: int in range(size.y - 1, -1, -1):
		for x: int in range(size.x - 1, -1, -1):
			var index: int = y * size.x + x
			var best: float = result[index]
			if x < size.x - 1:
				best = minf(best, result[index + 1] + 1.0)
			if y < size.y - 1:
				best = minf(best, result[index + size.x] + 1.0)
				if x < size.x - 1:
					best = minf(best, result[index + size.x + 1] + diagonal)
				if x > 0:
					best = minf(best, result[index + size.x - 1] + diagonal)
			result[index] = best
	return result
