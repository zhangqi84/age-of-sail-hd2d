# hd2d.md §2「后处理视觉要求」、§11.2：读 content/hd2d/ 的场景描述。
# 每个文件须登记在 index.json 并与其 SHA-256 一致，不符时整份拒绝并诊断，视图回到代码默认值。
class_name Hd2dSceneDesc
extends RefCounted

const ROOT: String = "res://content/hd2d"
const INDEX: String = "index.json"
var root: String
var _index: Dictionary = {}
var _cache: Dictionary = {}
var _loaded: bool = false


func _init(content_root: String = ROOT) -> void:
	root = content_root


## 场景描述 scenes/<name>.json；缺失、SHA 不符或字段校验不过时返回空字典并记错误。
func scene(scene_name: StringName) -> Dictionary:
	var relative: String = "scenes/%s.json" % scene_name
	return _checked(
		relative, read(relative), Hd2dDescSchema.check_scene(scene_name, read(relative))
	)


## 光照预设 light_presets.json；要求 Hd2dLightPreset 用到的每个键齐全。
func lights() -> Dictionary:
	var relative: String = Hd2dLightPreset.FILE
	var keys: Array[StringName] = []
	for key: StringName in Hd2dLightPreset.TABLE_KEYS.values():
		keys.append(key)
	keys.append(Hd2dLightPreset.STORM)
	return _checked(relative, read(relative), Hd2dDescSchema.check_lights(read(relative), keys))


## 是否登记在 index.json（只查登记，不记诊断）；用来判断某图块组有没有正式映射表。
func listed(relative: String) -> bool:
	_verified_index()
	return not relative.contains("..") and _index.has(relative)


## 图块组映射表 tileset_<n>.json；未登记时返回空字典（不记错误，由调用方走占位）。
func tileset(tileset_id: int) -> Dictionary:
	var relative: String = "tileset_%d.json" % tileset_id
	if not listed(relative):
		return {}
	return _checked(relative, read(relative), Hd2dDescSchema.check_tileset(read(relative)))


## 城市设施挂牌参数 city_signs.json。
func city_signs() -> Dictionary:
	var relative: String = "city_signs.json"
	return _checked(relative, read(relative), Hd2dDescSchema.check_signs(read(relative)))


## 城市道具摆放规则 city_props.json。
func city_props() -> Dictionary:
	var relative: String = "city_props.json"
	return _checked(relative, read(relative), Hd2dDescSchema.check_props(read(relative)))


## 游戏与海港图用实景规则；city_props 保留底图，兼容无扩展美术套与程序建筑。
func city_plan(art: ArtResolver) -> Dictionary:
	var base: Dictionary = city_props()
	if not base.has("houses") or art == null:
		return base
	var layer: Dictionary = read("city_frontages.json")
	if number(layer, "schema", 0) != 1:
		return base
	var plan: Dictionary = base.duplicate(true)
	var houses: Dictionary = section(plan, "houses")
	var regions: Dictionary = section(houses, "regions")
	var additions: Dictionary = section(layer, "regions")
	for name: String in additions:
		var region: Dictionary = section(regions, name)
		var maps: Dictionary = region.get_or_add("map_rules", {})
		var table: Dictionary = section(additions, name)
		for id: String in table:
			var patch: Dictionary = section(table, id)
			var rules: Dictionary = section(patch, "models")
			if not Hd2dCityHouseStyle.available(art, rules):
				continue
			var target: Dictionary = maps.get_or_add(id, {})
			for key: String in patch:
				if key == "castle":
					section(target, key).merge(section(patch, key), true)
				else:
					target[key] = patch[key]
	return plan


## 港口的文化区键（culture_regions.json）；未登记时返回 fallback。
func culture_region(port_key: String, fallback: StringName = &"south_europe") -> StringName:
	var relative: String = "culture_regions.json"
	var desc: Dictionary = _checked(
		relative, read(relative), Hd2dDescSchema.check_regions(read(relative))
	)
	var region: Variant = section(desc, "ports").get(port_key)
	if not region is String:
		return fallback
	var key: String = region
	return StringName(key)


## 港口的气候键（port_climate.json，RC-147）：寒带补给港为 cold，未登记或表未登记时为空（用原画面）。
func port_climate(port_key: String) -> StringName:
	var relative: String = "port_climate.json"
	if not listed(relative):
		return &""
	var desc: Dictionary = _checked(
		relative, read(relative), Hd2dDescSchema.check_climate(read(relative))
	)
	var climate: Variant = section(desc, "ports").get(port_key)
	if not climate is String:
		return &""
	var key: String = climate
	return StringName(key)


## RC-396：没有专用店员图的居民开口时，像章是否照旧用本人脸（keep_own_face 登记的才用）。
func resident_keeps_face(portrait: String) -> bool:
	var relative: String = "resident_clerks.json"
	if portrait.is_empty() or not listed(relative):
		return false
	var desc: Dictionary = _checked(
		relative, read(relative), Hd2dDescSchema.check_resident_clerks(read(relative))
	)
	var raw: Variant = desc.get("keep_own_face", [])
	if not raw is Array:
		return false
	var keep: Array = raw
	return keep.has(portrait)


## RC-346：居民本人就是店员时的专用店员图（resident_clerks.json，键为人物立绘键）；没登记为空。
func resident_clerk(portrait: String) -> StringName:
	var relative: String = "resident_clerks.json"
	if portrait.is_empty() or not listed(relative):
		return &""
	var desc: Dictionary = _checked(
		relative, read(relative), Hd2dDescSchema.check_resident_clerks(read(relative))
	)
	var clerk: Variant = section(desc, "residents").get(portrait)
	if not clerk is String:
		return &""
	var key: String = clerk
	return StringName(key)


func _checked(relative: String, desc: Dictionary, problems: Array[String]) -> Dictionary:
	if desc.is_empty():
		return desc
	for problem: String in problems:
		Diagnostics.error(&"view.hd2d_desc_field", {"path": relative, "problem": problem})
	return {} if not problems.is_empty() else desc


func read(relative: String) -> Dictionary:
	if _cache.has(relative):
		return _cache[relative]
	var result: Dictionary = {}
	if _verified(relative):
		var parsed: Variant = JSON.parse_string(PackFiles.read_text(root.path_join(relative)))
		if parsed is Dictionary:
			result = parsed
		else:
			Diagnostics.error(&"view.hd2d_desc_invalid", {"path": relative})
	_cache[relative] = result
	return result


func _verified(relative: String) -> bool:
	_verified_index()
	if relative.contains("..") or not _index.has(relative):
		Diagnostics.error(&"view.hd2d_desc_unlisted", {"path": relative})
		return false
	var expected: String = _index[relative]
	if PackFiles.sha256(root.path_join(relative)) != expected:
		Diagnostics.error(&"view.hd2d_desc_sha_mismatch", {"path": relative})
		# RC-282：校验值对不上时整份描述作废、画面退回旧画法；打 ERROR（GUT 据此判失败），不静默。
		# 改了 content/hd2d 下的描述文件要跑 tools/hd2d/build_desc_index.py 重建 index.json。
		push_error("HD-2D 描述文件校验值与 index.json 不符，已作废：%s" % relative)
		return false
	return true


func _verified_index() -> void:
	if not _loaded:
		_loaded = true
		var raw: Variant = JSON.parse_string(PackFiles.read_text(root.path_join(INDEX)))
		var index_root: Dictionary = {}
		if raw is Dictionary:
			index_root = raw
		var files: Dictionary = section(index_root, "files")
		if not files.is_empty():
			_index = files
		else:
			Diagnostics.error(&"view.hd2d_desc_index_missing", {"root": root})


## 读字段的类型化取值；缺失或类型不符时用代码默认值（JSON 数字统一按 float）。
static func number(source: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = source.get(key)
	if value is float:
		var real: float = value
		return real
	if value is int:
		var whole: int = value
		return whole
	return fallback


static func flag(source: Dictionary, key: String, fallback: bool) -> bool:
	var value: Variant = source.get(key)
	return value if value is bool else fallback


static func text(source: Dictionary, key: String, fallback: String) -> String:
	var value: Variant = source.get(key)
	return value if value is String else fallback


static func color(source: Dictionary, key: String, fallback: Color) -> Color:
	var value: Variant = source.get(key)
	if not value is String:
		return fallback
	var html: String = value
	return Color.from_string(html, fallback)


## 三档（低、中、高）取值：key 是 3 个数的数组时返回它，否则返回 fallback。
static func tiers(source: Dictionary, key: String, fallback: Array[float]) -> Array[float]:
	var raw: Variant = source.get(key, [])
	if not raw is Array:
		return fallback
	var list: Array = raw
	if list.size() != 3:
		return fallback
	var result: Array[float] = []
	for item: Variant in list:
		if not (item is int or item is float):
			return fallback
		var value: float = item
		result.append(value)
	return result


static func section(source: Dictionary, key: String) -> Dictionary:
	var value: Variant = source.get(key)
	return value if value is Dictionary else {}
