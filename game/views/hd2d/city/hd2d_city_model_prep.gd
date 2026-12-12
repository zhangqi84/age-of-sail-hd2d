# RC-409（RC26 果阿靠港卡死）：换模型户的单面网格与调色副本。拆面要 Mesh.surface_get_arrays、调色要
# Texture2D.get_image，都是要主线程配合的同步调用；城市后台搭建线程里调到，主线程又被挡住时两边互等。
# 改为主线程在 Hd2dCityHouseModels.warm（city.warm，派出搭建任务之前）里拆好、调好放进这里，线程里只读；
# 缺项时主线程现做，线程里不做（WorkerSyncGuard 记 ERROR），分别以整件网格、原图顶上。
# 结果与原先每次现做的逐像素相同（同一份数据，只是提前算好并跨次搭建共用）；换港预热时清空，旧任务手里的照常可用。
class_name Hd2dCityModelPrep
extends RefCounted

## [网格实例号, 面号] → [网格, 单面网格]（存网格本身，实例号不会被重用）。
static var _singles: Dictionary = {}
## [贴图实例号, grade] → [贴图, 副本]。
static var _gradeds: Dictionary = {}
static var _lock: Mutex = Mutex.new()
## 清单工具（tools/hd2d/city_prewarm.gd）搭港时为真：记下搭建中解析过的全部模型 id（note）。
static var recording: bool = false
static var _noted: Dictionary = {}


## 换港预热前清空（弃置的旧任务手里拿到的结果照常可用）。
static func clear() -> void:
	_lock.lock()
	_singles.clear()
	_gradeds.clear()
	_lock.unlock()


## 主线程上先解析本图本区（style_of 与 house_rules 同搭城）启用的房屋模型、可能换上的窄件与门洞补件、本港清单里
## 的其余模型，并拆好面、调好色（Hd2dCityHouseModels.warm 转到这里；RC-409 拆出，原文件到行数上限）。
static func warm_houses(
	resolver: ArtResolver, rules: Dictionary, map_id: int, region: StringName
) -> void:
	if resolver == null:
		return
	warm_listed(resolver, map_id)
	var houses: Dictionary = Hd2dCityHouseStyle.house_rules(
		Hd2dSceneDesc.section(rules, "houses"),
		Hd2dCityHouseStyle.style_of(rules, map_id, region),
		map_id,
		resolver
	)
	var spec: Dictionary = Hd2dSceneDesc.section(houses, "models")
	if not Hd2dSceneDesc.flag(spec, "enabled", false):
		return
	clear()
	for entry: Dictionary in Hd2dCityHouseModels._entries(spec):
		for id: String in Hd2dCityHouseEven.candidates(
			rules, region, resolver, Hd2dCityHouseModels.model_ids(entry)
		):
			prepare(Hd2dCityHouseModels._scene(resolver, id), Hd2dCityHouseModels._grade(entry))
	var raw: Variant = spec.get("flank_props", [])
	for key: Variant in raw if raw is Array else []:
		if str(key).contains(":"):
			Hd2dCityHouseModels._scene(resolver, str(key))


## 本港清单（content/hd2d/city_prewarm.json 的 models.<地图号>）里的模型在主线程先解析好：道具里挂的模型
## （Hd2dCityPropModels.put_model）、成簇模型等不在民居配置里的件，后台搭城线程里不再现解析 GLB。
static func warm_listed(resolver: ArtResolver, map_id: int) -> void:
	var models: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.new().read("city_prewarm.json"), "models"
	)
	var raw: Variant = models.get(str(map_id), [])
	for id: Variant in raw if raw is Array else []:
		Hd2dCityHouseModels._scene(resolver, str(id))
		LoadingPulse.beat()


## 记一次模型解析（只在清单工具搭港时记）。
static func note(id: String) -> void:
	if not recording:
		return
	_lock.lock()
	_noted[id] = true
	_lock.unlock()


## 取出并清空记下的模型 id（按序）。
static func take_noted() -> Array[String]:
	_lock.lock()
	var ids: Array[String] = []
	for id: Variant in _noted.keys():
		ids.append(str(id))
	_noted.clear()
	_lock.unlock()
	ids.sort()
	return ids


## 缓存条数（用例核对）。
static func counts() -> Vector2i:
	_lock.lock()
	var result: Vector2i = Vector2i(_singles.size(), _gradeds.size())
	_lock.unlock()
	return result


## RC-409：主线程上把模型各面拆好、按 grade 调好色，放进缓存，后台搭城线程里只读（Hd2dCityHouseModels.build 用 split、graded）。
static func prepare(scene: PackedScene, grade: Vector4) -> void:
	LoadingPulse.beat()  # 主线程预热时载入底板的罗盘照转
	var root: Node3D = scene.instantiate() as Node3D if scene != null else null
	if root == null:
		return
	var parts: Array = []
	Hd2dCityHouseModels._collect(root, Transform3D(), parts)
	for part: Array in parts:
		var source: MeshInstance3D = part[0]
		for surface: int in source.mesh.get_surface_count():
			split(source.mesh, surface)
			var base: BaseMaterial3D = source.get_active_material(surface) as BaseMaterial3D
			if base != null and base.albedo_texture != null:
				graded(base.albedo_texture, grade)
	root.free()


## 单面网格（缓存）：缺项时主线程现拆；线程里不拆（守卫记 ERROR），返回 null，调用方整件网格顶上。
static func split(mesh: Mesh, surface: int) -> Mesh:
	if mesh.get_surface_count() == 1:
		return mesh
	var key: Array = [mesh.get_instance_id(), surface]
	_lock.lock()
	var hit: Array = _singles.get(key, [])
	_lock.unlock()
	if not hit.is_empty():
		return hit[1]
	if not WorkerSyncGuard.allow("models.single"):
		return null
	var single: Mesh = Hd2dCityHouseModels._single(mesh, surface)
	_lock.lock()
	if not _singles.has(key):
		_singles[key] = [mesh, single]
	var kept: Array = _singles[key]
	_lock.unlock()
	return kept[1]


## 调色副本（缓存）：缺项时主线程现调；线程里不调（守卫记 ERROR），原图顶上。
static func graded(texture: Texture2D, grade: Vector4) -> Texture2D:
	if grade.is_equal_approx(Vector4(1.0, 1.0, 1.0, 0.0)):
		return texture
	var key: Array = [texture.get_instance_id(), grade]
	_lock.lock()
	var hit: Array = _gradeds.get(key, [])
	_lock.unlock()
	if not hit.is_empty():
		return hit[1]
	if not WorkerSyncGuard.allow("models.graded"):
		return texture
	var copy: Texture2D = Hd2dCityHouseModels._graded(texture, grade)
	_lock.lock()
	if not _gradeds.has(key):
		_gradeds[key] = [texture, copy]
	var kept: Array = _gradeds[key]
	_lock.unlock()
	return kept[1]
