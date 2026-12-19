# hd2d-city.md §1.3“港内停泊的船只复用 H3 的船只”（RC-111）：原版画在港内水面上的帆船（映射表 sail、hull 类格）
# 原来立成 3 米素白帆盒与船体盒，水面上一大块浅色平顶。这里把四邻相连的 sail、hull 格连成一簇，整簇换成
# 海上视图的 3D 船模（original:ship_type:{n}:model，船头朝 +X、船长 1 个模型单位，见 Hd2dSeaShip）：
# 船长取簇宽，船身落在簇最南的船体行上（原版帆画在船体北边的几行里，是帆的高度，不是船的占地）。
# 八邻相连成簇（组 0 的船帆与船尾斜着相接）；只换贴着水、宽与高都不小于 min_cells 格的簇（横停在水上的船），
# 宽过 max_cells 格的（两船相接）按宽均分成几艘。图块道具已整片替换的船台不换；船模取不到时不替换，
# 保留映射表的盒体作占位。
# 组 1、2 竖在岸上船台的船（不贴水，宽不少于 berth_min_cells、长不短于宽）原来也不换，帆格立成 3 米高的素白盒子
# （RC-252，布里斯托尔码头，线 6 发布模式盘点 b/040）：改成船头朝 berth_heading 的船模立在船台上，船长取簇长。
# 摆法写在 city_props.json 的 moored_ships 段。只读几何的公有查询，不抽随机。
class_name Hd2dCityMooredShips
extends RefCounted

## 算作港内帆船的类别。
const CATEGORIES: Array[String] = ["sail", "hull"]

## 主线程预先解析过的船模：船模的资源路径 → PackedScene。后台搭城线程里只读这里，不在线程里加载 glb（本机实拍时
## 线程里首次加载船模把搭城卡住）。键不用解析器实例号（线 8 两小时轮换普查 2026-11-22：每重建一次会话多存一份
## 船模）；路径取不到（缺图）的不存。
static var _warm: Dictionary = {}
## 保护 _warm：主线程 warm 写入时，弃置的旧搭城任务或新任务可能正在线程里读（同 RC-459）。
static var _lock: Mutex = Mutex.new()

## 被船模替换的格 → 所在簇（Rect2i，格坐标）；船模取不到时为空表。
var cells: Dictionary = {}
## 换成船模的簇（格坐标）。
var clusters: Array[Rect2i] = []
## 岸上船台竖着的船（格坐标，RC-252）。
var berths: Array[Rect2i] = []
var _scene: PackedScene
var _spec: Dictionary
var _berth_cells: Dictionary = {}


func _init(geometry: Hd2dCityGeometry) -> void:
	_spec = Hd2dSceneDesc.section(geometry.prop_rules, "moored_ships")
	if _spec.is_empty() or geometry.art == null:
		return
	var type_id: int = int(Hd2dSceneDesc.number(_spec, "ship_type", 0))
	var key: String = geometry.art.asset_path(Hd2dSeaShip.model_id(type_id), &"hd2d")
	_lock.lock()
	var warmed: PackedScene = _warm.get(key)
	_lock.unlock()
	_scene = (
		warmed
		if warmed != null
		else geometry.art.resolve_model(Hd2dSeaShip.model_id(type_id), &"hd2d")
	)
	if _scene == null:
		return
	var map: CityMapDef = geometry.map
	var seen: Dictionary = {}
	for y: int in map.height:
		for x: int in map.width:
			var start: Vector2i = Vector2i(x, y)
			if seen.has(start) or not _is_ship(geometry, start):
				continue
			var members: Array[Vector2i] = []
			var queue: Array[Vector2i] = [start]
			seen[start] = true
			while not queue.is_empty():
				var cell: Vector2i = queue.pop_back()
				members.append(cell)
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						var next: Vector2i = cell + Vector2i(dx, dy)
						if seen.has(next) or not _is_ship(geometry, next):
							continue
						seen[next] = true
						queue.append(next)
			var bounds: Rect2i = Rect2i(start, Vector2i.ONE)
			var wet: bool = false
			for cell: Vector2i in members:
				bounds = bounds.merge(Rect2i(cell, Vector2i.ONE))
				for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					wet = wet or _category(geometry, cell + step) == "water"
			var least: int = int(Hd2dSceneDesc.number(_spec, "min_cells", 4))
			var narrow: int = int(Hd2dSceneDesc.number(_spec, "berth_min_cells", 3))
			if not wet and bounds.size.x >= narrow and bounds.size.y >= bounds.size.x:
				berths.append(bounds)
				for cell: Vector2i in members:
					_berth_cells[cell] = true
			elif not wet or bounds.size.x < least or bounds.size.y < least:
				continue
			else:
				clusters.append(bounds)
			for cell: Vector2i in members:
				cells[cell] = bounds


## 主线程上先解析 rules（city_props.json）登记的港内船模，后台搭城时直接取用。
static func warm(resolver: ArtResolver, rules: Dictionary) -> void:
	var spec: Dictionary = Hd2dSceneDesc.section(rules, "moored_ships")
	if spec.is_empty() or resolver == null:
		return
	var type_id: int = int(Hd2dSceneDesc.number(spec, "ship_type", 0))
	var key: String = resolver.asset_path(Hd2dSeaShip.model_id(type_id), &"hd2d")
	if key.is_empty():
		return
	_lock.lock()
	var known: bool = _warm.has(key)
	_lock.unlock()
	if known:
		return
	var scene: PackedScene = resolver.resolve_model(Hd2dSeaShip.model_id(type_id), &"hd2d")
	if scene != null:
		_lock.lock()
		if not _warm.has(key):
			_warm[key] = scene
		_lock.unlock()


## 预热过的船模条数（用例核对不随会话重建增长）。
static func warmed_count() -> int:
	_lock.lock()
	var count: int = _warm.size()
	_lock.unlock()
	return count


## 该格的盒体被港内船模替换。
func covers(cell: Vector2i) -> bool:
	return cells.has(cell)


## 该格在岸上船台的船下面（地面铺码头，不铺水）。
func on_berth(cell: Vector2i) -> bool:
	return _berth_cells.has(cell)


## 地面底色的类别键：港内船下是水，岸上船台的船下是码头，其余照 fallback。
func ground_key(cell: Vector2i, fallback: String) -> String:
	if not cells.has(cell):
		return fallback
	return "quay" if _berth_cells.has(cell) else "water"


## 每簇一艘船模（宽过 max_cells 格的均分成几艘）：船长为簇宽乘 fill，船头朝 heading（0 为北、顺时针每 45°，默认 2 朝东），船身中线落在簇最南一行。
func build(geometry: Hd2dCityGeometry) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "MooredShips"
	var size: float = geometry.cell_size
	var fill: float = Hd2dSceneDesc.number(_spec, "fill", 1.0)
	var yaw: float = Hd2dSeaShip.yaw_for(int(Hd2dSceneDesc.number(_spec, "heading", 2)))
	# 码头共用船旗。将引用留在父节点上，直到最后一艘船释放完覆盖材质。
	var flags: Dictionary[Material, StandardMaterial3D] = {}
	holder.set_meta(&"flag_materials", flags)
	var flag: Color = Hd2dSceneDesc.color(_spec, "flag", Color.WHITE)
	var longest: float = Hd2dSceneDesc.number(_spec, "max_cells", 8)
	for bounds: Rect2i in clusters:
		var count: int = ceili(bounds.size.x / longest)
		var length: float = bounds.size.x * size / count
		for index: int in count:
			var model: Node3D = _scene.instantiate() as Node3D
			if model == null:
				continue
			model.name = "MooredShip_%d_%d_%d" % [bounds.position.x, bounds.position.y, index]
			model.scale = Vector3.ONE * length * fill
			model.rotation.y = yaw
			model.position = Vector3(
				bounds.position.x * size + length * (index + 0.5),
				Hd2dSceneDesc.number(_spec, "lift", 0.0),
				(bounds.end.y - 0.5) * size
			)
			Hd2dSeaShip.tint_flags(model, flag, flags)
			holder.add_child(model)
	var berth_yaw: float = Hd2dSeaShip.yaw_for(int(Hd2dSceneDesc.number(_spec, "berth_heading", 0)))
	var berth_fill: float = Hd2dSceneDesc.number(_spec, "berth_fill", fill)
	for bounds: Rect2i in berths:
		var model: Node3D = _scene.instantiate() as Node3D
		if model == null:
			continue
		model.name = "BerthShip_%d_%d" % [bounds.position.x, bounds.position.y]
		model.scale = Vector3.ONE * bounds.size.y * size * berth_fill
		model.rotation.y = berth_yaw
		model.position = Vector3(
			(bounds.position.x + bounds.size.x * 0.5) * size,
			Hd2dSceneDesc.number(_spec, "lift", 0.0),
			(bounds.position.y + bounds.size.y * 0.5) * size
		)
		Hd2dSeaShip.tint_flags(model, flag, flags)
		holder.add_child(model)
	return holder


static func _is_ship(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	return _category(geometry, cell) in CATEGORIES and geometry.tile_prop(cell).is_empty()


## 格的映射表类别；出图时为空。
static func _category(geometry: Hd2dCityGeometry, cell: Vector2i) -> String:
	if not Rect2i(Vector2i.ZERO, Vector2i(geometry.map.width, geometry.map.height)).has_point(cell):
		return ""
	return geometry.category(cell)
