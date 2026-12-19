# gdlint: disable=max-public-methods
# K03 C-8：校验后一次发布内容包；没有原版文件读取或第三方运行时依赖。
class_name GameData
extends RefCounted

const TABLES: Dictionary = {
	"ports": "PortDef",
	"persons": "PersonDef",
	"items": "ItemDef",
	"discoveries": "DiscoveryDef",
	"ship_types": "ShipTypeDef",
	"trade_regions": "TradeRegionDef"
}

# DOS中文版固定目录完整集合；合法单行不能替代完整内容包。
const TABLE_COUNTS: Dictionary[String, int] = {
	"ports": 130,
	"persons": 120,
	"items": 100,
	"discoveries": 100,
	"ship_types": 25,
	"trade_regions": 13,
	"goods": 46
}

var _version: String = ""
var _initial: Dictionary = {}
var _tables: Dictionary = {}
var _packs: Array[Dictionary] = []
var _owners: Dictionary = {}
var _keys: Dictionary = {}
var _city_maps: Dictionary[int, Dictionary] = {}
var _pack_initials: Dictionary[String, Dictionary] = {}
var _facilities: Dictionary = {}
var _yard_additions: Dictionary[int, Array] = {}
var _panel_models: Dictionary[int, int] = {}
var _pack_texts: Dictionary[String, Dictionary] = {}
var _world_map: WorldMapDef
var _navigation: Dictionary = {}
var _world_regions: Dictionary[int, Vector3i] = {}
var _sea_event_queue: Array[Vector3i] = []
var _npc_graph: NpcGraph
var _source_names: Dictionary = {}
var _name_parts: Dictionary[Vector3i, StringName] = {}
var _raw_name_text: Dictionary = {}
var _name_warning: bool = false
var _ending_sequences: Dictionary = {}


## #157：内容表只读副本，视图/流程不能修改已校验内容包。
func ending_sequences() -> Dictionary:
	return _ending_sequences.duplicate(true)


func pack_initial(identifier: String) -> Dictionary:
	var fragment: Dictionary = _pack_initials.get(identifier, {})
	return fragment.duplicate(true)


func has_pack_initial(identifier: String) -> bool:
	return _pack_initials.has(identifier)


## 正式入口仅启用随构建交付的官方包。旧数据和无包测试仍可单独运行。
static func load_installed(directory: String) -> GameData:
	return load_from(directory, [], null, true)


func pack_texts() -> Dictionary:
	return _pack_texts.duplicate(true)


static func load_from(
	directory: String,
	enabled_packs: PackedStringArray = [],
	profile: DataLoadProfile = null,
	include_bundled: bool = false
) -> GameData:
	if profile == null:
		profile = DataLoadProfile.new()
	# 数据包（.nkp，docs/architecture/nkp-format.md）：表格、事件、地图、原版图打包后由这里挂载，
	# 下面按 manifest 的相对路径读取不变。
	PackFiles.mount_catalog(directory)
	var manifest: Dictionary = _read_object(directory.path_join("manifest.json"))
	if not RecordValidation.check(
		manifest, ContentSpecs.DOCUMENTS["manifest"], ContentSpecs.DEFINITIONS
	):
		return null
	if not manifest["verified"]:
		Diagnostics.warn(&"data.unverified_package")
	# TODO(needs-research): 内容包保守映射与未完成初始化的边界由导入器逐项给出。
	var limitations: Array = manifest["limitations"]
	if not limitations.is_empty():
		Diagnostics.warn(&"data.research_limitations", {"items": limitations})
	var result: GameData = GameData.new()
	result._version = manifest["data_version"]
	var seen: Dictionary = {}
	var files: Array = manifest["files"]
	profile.mark("manifest")
	for item: Variant in files:
		if not item is Dictionary:
			Diagnostics.error(&"data.manifest_entry")
			return null
		var entry: Dictionary = item
		if not entry.get("path") is String or not entry.get("sha256") is String:
			Diagnostics.error(&"data.manifest_entry")
			return null
		var relative: String = entry["path"]
		var expected: String = entry["sha256"]
		var permitted: bool = relative == "initial_state.json"
		for table_name: String in TABLES:
			permitted = permitted or relative == "tables/" + table_name + ".json"
		permitted = (
			permitted
			or (
				relative
				in [
					"tables/goods.json",
					"tables/facilities.json",
					"tables/navigation.json",
					"tables/world.json",
					"tables/ending_sequences.json"
				]
			)
		)
		var payload: bool = is_content_payload(relative)
		permitted = permitted or payload
		if not permitted or seen.has(relative):
			Diagnostics.error(&"data.manifest_path", {"path": relative})
			return null
		seen[relative] = true
		var path: String = directory.path_join(relative)
		profile.mark("path_validation")
		if PackFiles.sha256(path) != expected:
			Diagnostics.error(&"data.sha_mismatch", {"path": relative})
			return null
		profile.mark("hash")
		if payload:
			if relative == "text/zh_hant_original.json":
				var original_text: Dictionary = _read_object(path)
				if original_text.has("name_parts") and not result._load_name_parts(original_text):
					Diagnostics.error(&"data.name_parts_invalid")
					return null
			if relative == "text/zh_hant.json":
				var names: Dictionary = _read_object(path).get("entries", {})
				for name_id: String in names:
					if names[name_id] is Dictionary:
						var entry_name: Dictionary = names[name_id]
						if entry_name.get("text") is String:
							result._source_names[name_id] = entry_name["text"]
				profile.mark("source_names")
			if relative == "maps/world.json":
				result._world_map = WorldMapDef.from_dict(_read_object(path))
				if result._world_map == null:
					return null
				profile.mark("world_map")
			if relative.begins_with("maps/city/") and relative.ends_with(".json"):
				var city_document: Dictionary = _read_object(path)
				profile.mark("city_json")
				var city: CityMapDef = CityMapDef.from_dict(city_document)
				if city == null or result._city_maps.has(city.id):
					Diagnostics.error(&"data.city_map_invalid", {"path": relative})
					return null
				result._city_maps[city.id] = city_document
				profile.mark("city_validation")
			continue
		var document: Dictionary = _read_object(path)
		profile.mark("table_json")
		if relative == "tables/ending_sequences.json":
			if not RecordValidation.check(
				document, ContentSpecs.DOCUMENTS["ending_sequences"], ContentSpecs.DEFINITIONS
			):
				return null
			var ending_routes: Dictionary = document["routes"]
			if ending_routes.is_empty():
				return null
			for route_key: String in ending_routes:
				if (
					not route_key.is_valid_int()
					or route_key != str(route_key.to_int())
					or route_key.to_int() < 0
				):
					return null
			result._ending_sequences = document
		elif relative == "tables/world.json":
			if not result._load_world(document):
				return null
		elif relative == "tables/navigation.json":
			if not result._load_navigation(document):
				return null
		elif relative == "tables/facilities.json":
			if not result._load_facilities(document):
				return null
		elif relative == "initial_state.json":
			if not RecordValidation.check(document, ContentSpecs.INITIAL, ContentSpecs.DEFINITIONS):
				return null
			result._initial = document
			profile.mark("initial_validation")
		else:
			var key: String = relative.get_file().get_basename()
			if not result._load_table(key, document):
				return null
		profile.mark("table_validation")
	if result._initial.is_empty() or result._tables.size() != 7:
		Diagnostics.error(&"data.incomplete_package")
		return null
	var meta: Dictionary = result._initial["meta"]
	if meta["data_version"] != result._version:
		Diagnostics.error(&"data.version_mismatch")
		return null
	if include_bundled:
		enabled_packs = enabled_packs.duplicate()
		for identifier: String in ["ext_ming"]:
			if seen.has("packs/%s/pack.json" % identifier) and identifier not in enabled_packs:
				enabled_packs.append(identifier)
	if not enabled_packs.is_empty():
		# 包合并在全部原版文件校验之后执行，失败不发布半成品。
		if not ContentPackLoader.merge_into(result, directory, enabled_packs, seen):
			return null
	var static_targets: Dictionary = {}
	for key: String in ["goods", "ship_types", "trade_regions"]:
		var identities: Dictionary = {}
		for row: Dictionary in result.table(StringName(key)):
			var identifier: int = row["id"]
			identities[identifier] = true
		static_targets[key] = identities
	for region: Dictionary in result.table(&"trade_regions"):
		var identifiers: Array = region["goods_ids"]
		var goods_ids: Dictionary = static_targets["goods"]
		for identifier: int in identifiers:
			if identifier != -1 and not goods_ids.has(identifier):
				Diagnostics.error(&"data.region_goods_missing")
				return null
	if not ContentPackLoader.complete(result):
		return null
	profile.mark("references_and_packs")
	profile.finish()
	return result


static func is_content_payload(relative: String) -> bool:
	# #286：完整MIT授权随音乐包分发；只开放来源锁定的单一许可路径。
	if relative == "music/remaster/licenses/musescore_general_license.md":
		return true
	# 资源只校验清单SHA，由各服务按需加载；不将PNG/OGG当成静态表。
	var expression: RegEx = RegEx.new()
	expression.compile(
		(
			"^(maps|images|font|text|music|sfx|events|packs)/([a-z0-9_-]+/)*"
			+ "[a-z0-9_-]+(\\.idx)?\\.(json|png|ogg)$"
		)
	)
	return expression.search(relative) != null


func data_version() -> String:
	return _version


## #67：原版完整性仅在装载时约束；查询按世界坐标，不把实体数量写进规则。
# gdlint: disable=max-returns
func _load_world(document: Dictionary) -> bool:
	if document.get("schema") != "world" or document.get("schema_version") != 1:
		return false
	if not document.get("regions") is Array:
		return false
	var rows: Array = document.regions
	if rows.size() != 450:
		return false
	var regions: Dictionary[int, Vector3i] = {}
	for entry: Variant in rows:
		if not entry is Dictionary:
			return false
		var row: Dictionary = entry
		for key: String in ["id", "summer", "winter", "current"]:
			if not row.has(key) or not (row[key] is int or row[key] is float):
				return false
			var value: float = row[key]
			if value != floor(value) or value < 0 or value > (449 if key == "id" else 255):
				return false
		var identifier: int = row.id
		if regions.has(identifier):
			return false
		var summer: int = row.summer
		var winter: int = row.winter
		var current: int = row.current
		regions[identifier] = Vector3i(summer, winter, current)
	var queue: Array[Vector3i] = []
	if document.has("event_queue"):
		queue = _parse_event_queue(document.event_queue)
		if queue.is_empty():
			return false
	var graph: NpcGraph
	if document.has("npc"):
		graph = NpcGraph.parse(document.npc)
		if graph == null:
			return false
	_world_regions = regions
	_sea_event_queue = queue
	_npc_graph = graph
	return true


# gdlint: enable=max-returns


func _parse_event_queue(value: Variant) -> Array[Vector3i]:
	var queue: Array[Vector3i] = []
	if not value is Array:
		return queue
	var rows: Array = value
	if rows.size() != 40:
		return queue
	for index: int in rows.size():
		var entry: Variant = rows[index]
		if not entry is Dictionary:
			return []
		var row: Dictionary = entry
		for key: String in ["id", "x", "y", "kind"]:
			if not _facility_integer(row.get(key), 0, 9 if key == "kind" else 65535):
				return []
		var identifier: int = row.id
		if identifier != index:
			return []
		var x: int = row.x
		var y: int = row.y
		var kind: int = row.kind
		queue.append(Vector3i(x, y, kind))
	return queue


func sea_event_queue() -> Array[Vector3i]:
	return _sea_event_queue.duplicate()


func npc_graph() -> NpcGraph:
	if _npc_graph == null:
		return null
	var result: NpcGraph = NpcGraph.new()
	result.nodes.assign(_npc_graph.nodes.duplicate(true))
	result.selectors.assign(_npc_graph.selectors)
	result.nearest_last = _npc_graph.nearest_last
	return result


## MOD08 wind-season：30×15个72单位网格；月份为0基，三月/九月结束时切表。
func weather_region(pos: Vector2i, month: int) -> Vector2i:
	if pos.x < 0 or pos.y < 0 or pos.x >= 2160 or pos.y >= 1080 or month < 0 or month > 11:
		Diagnostics.warn(&"data.weather_position_invalid")
		return Vector2i(-1, -1)
	var identifier: int = IntOps.div_trunc(pos.y, 72) * 30 + IntOps.div_trunc(pos.x, 72)
	if not _world_regions.has(identifier):
		Diagnostics.warn(&"data.weather_region_missing", {"id": identifier})
		return Vector2i(-1, -1)
	var value: Vector3i = _world_regions[identifier]
	return Vector2i(value.x if month >= 3 and month <= 8 else value.y, value.z)


## #60 批准统一加载；旧内容包无此表时只拒绝设施命令，不猜缺省价格。
func pub_drink_price(identifier: int) -> int:
	var drink: Dictionary = pub_drink(identifier)
	return drink.get("price", -1)


func pub_drink(identifier: int) -> Dictionary:
	for row: Dictionary in _facilities.get("drinks", []):
		if row["id"] == identifier:
			return row.duplicate(true)
	Diagnostics.warn(&"data.drink_missing", {"id": identifier})
	return {}


func gun_cargo_weight(gun_type: int) -> int:
	if gun_type == 0:
		return 0
	for row: Dictionary in _facilities.get("guns", []):
		if row["id"] == gun_type:
			return row["cargo_weight"]
	Diagnostics.warn(&"data.gun_weight_missing", {"id": gun_type})
	return -1


func shipyard_models(family: String, selector: int) -> Array[int]:
	var result: Array[int] = []
	for row: Dictionary in _facilities.get(family, []):
		if row["id"] == selector:
			var values: Array = row["values"]
			result.assign(values)
			return result
	Diagnostics.warn(&"data.shipyard_models_missing", {"family": family, "id": selector})
	return result


## 新造扩展按港追加，不能把共享同一原版船厂表的邻港一同解锁。
func build_models(port_id: int, selector: int) -> Array[int]:
	var result: Array[int] = shipyard_models("build", selector)
	for identifier: int in _yard_additions.get(port_id, []):
		result.append(identifier)
	return result


func _load_facilities(document: Dictionary) -> bool:
	if document.get("schema") != "facilities" or document.get("schema_version") != 1:
		Diagnostics.error(&"data.facilities_header")
		return false
	# 原版完整性，不以数量边界推断运行时扩展ID。
	var sizes: Dictionary = {"drinks": 14, "used": 11, "build": 11, "shared": 1, "guns": 7}
	for family: String in sizes:
		if not document.get(family) is Array:
			Diagnostics.error(&"data.facilities_incomplete", {"family": family})
			return false
		var rows: Array = document[family]
		if rows.size() != sizes[family]:
			Diagnostics.error(&"data.facilities_incomplete", {"family": family})
			return false
		for index: int in rows.size():
			var identifier: int = index + 1 if family == "guns" else index
			if not _facility_row_valid(rows[index], family, identifier):
				Diagnostics.error(&"data.facilities_row", {"family": family, "id": identifier})
				return false
	_facilities = document.duplicate(true)
	return true


static func _facility_row_valid(value: Variant, family: String, identifier: int) -> bool:
	if not value is Dictionary:
		return false
	var row: Dictionary = value
	if not _facility_integer(row.get("id"), identifier, identifier):
		return false
	if family == "guns":
		return (
			_facility_integer(row.get("cargo_weight"), 0, 32767)
			and _facility_integer(row.get("price"), 0, 65535)
		)
	if family == "drinks":
		return (
			_facility_integer(row.get("price"), 1, 255)
			and row.get("name_text_id") is String
			and not str(row["name_text_id"]).is_empty()
		)
	return _facility_models_valid(row, 18 if family == "shared" else 8)


static func _facility_models_valid(row: Dictionary, width: int) -> bool:
	if not row.get("values") is Array or not row.get("source_id") is String:
		return false
	var values: Array = row["values"]
	if values.size() != width:
		return false
	for value: Variant in values:
		if not _facility_integer(value, 0, 24) and not _facility_integer(value, 255, 255):
			return false
	return true


static func _facility_integer(value: Variant, low: int, high: int) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var number: float = value
	return is_finite(number) and number == floor(number) and number >= low and number <= high


func initial_state() -> Dictionary:
	return _initial.duplicate(true)


## #118：内容表显式声明可选身份；包合并完整性已核对静态人物与初态人物集合。
func selectable_heroes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Dictionary in table(&"persons"):
		if row.has("hero_choice_text_id"):
			var identifier: int = row["id"]
			result.append({"id": identifier, "text_id": row["hero_choice_text_id"]})
	return result


## RC-259：可选主角是否为女性（人物表 hero_gender）；没写的按男性，原版对主角的通用称呼是“先生”。
func hero_is_female(person_id: int) -> bool:
	for row: Dictionary in _rows(&"persons"):
		var identifier: int = row["id"]
		if identifier == person_id:
			return row.get("hero_gender", "male") == "female"
	return false


func ids(table_name: StringName) -> PackedInt32Array:
	var values: PackedInt32Array = []
	# RC-180：只读 id，直接遍历内部行；table() 会深拷贝整张表，海上每步上百次调用时一步要卡几十毫秒。
	for row: Dictionary in _rows(table_name):
		var raw_id: Variant = row.get("id")
		if raw_id is not int and raw_id is not float:
			push_warning("GameData.ids: %s 存在非数值编号（id=%s），已跳过" % [table_name, raw_id])
			continue
		var identifier: int = raw_id
		values.append(identifier)
	values.sort()
	return values


## 港口和发现物按世界坐标预筛，保留 ids() 的编号顺序。不要为视距外的行创建定义对象。
func world_ids_in(table_name: StringName, area: Rect2i) -> PackedInt32Array:
	var result: PackedInt32Array = []
	for row: Dictionary in _rows(table_name):
		var raw_id: Variant = row.get("id")
		if raw_id is not int and raw_id is not float:
			push_warning("GameData.world_ids_in: %s 存在非数值编号（id=%s），已跳过" % [table_name, raw_id])
			continue
		var identifier: int = raw_id
		var raw_x: Variant = row.get("world_x")
		var raw_y: Variant = row.get("world_y")
		if (raw_x is not int and raw_x is not float) or (raw_y is not int and raw_y is not float):
			push_warning(
				"GameData.world_ids_in: %s 存在非数值坐标（id=%d），退回全部有效编号" % [table_name, identifier]
			)
			return ids(table_name)
		var x: int = raw_x
		var y: int = raw_y
		if area.has_point(Vector2i(x, y)):
			result.append(identifier)
	result.sort()
	return result


func count(table_name: StringName) -> int:
	return ids(table_name).size()


func has_id(table_name: StringName, identifier: int) -> bool:
	return ids(table_name).has(identifier)


func pool(table_name: StringName, owner: StringName) -> PackedInt32Array:
	var result: PackedInt32Array = []
	for identifier: int in ids(table_name):
		if _owners.get("%s:%d" % [table_name, identifier], &"original") == owner:
			result.append(identifier)
	return result


func key_of(table_name: StringName, identifier: int) -> StringName:
	var key: String = _find(String(table_name), identifier).get("key", "")
	return StringName(key)


func id_of(key: StringName) -> int:
	if not _keys.has(String(key)):
		Diagnostics.error(&"data.key_missing", {"key": key})
		return -1
	return _keys[String(key)]


func packs() -> Array[Dictionary]:
	return _packs.duplicate(true)


func table(table_name: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _tables.has(String(table_name)):
		Diagnostics.error(&"data.table_missing", {"table": table_name})
		return result
	var rows: Array[Dictionary] = _tables[String(table_name)]
	result.assign(rows.duplicate(true))
	return result


## 内部表的行数组本身（不复制，只读用）；表不存在时与 table() 一样报错并返回空数组。
func _rows(table_name: StringName) -> Array[Dictionary]:
	if not _tables.has(String(table_name)):
		Diagnostics.error(&"data.table_missing", {"table": table_name})
		var empty: Array[Dictionary] = []
		return empty
	var rows: Array[Dictionary] = _tables[String(table_name)]
	return rows


## 仅供测试：返回内部表的行数组本身（不复制），测试可以就地修改行来构造场景。
## 生产代码一律使用 table()，不得调用本函数。表不存在时返回空数组。
func rows_for_test(table_name: StringName) -> Array[Dictionary]:
	var empty: Array[Dictionary] = []
	if not _tables.has(String(table_name)):
		return empty
	var rows: Array[Dictionary] = _tables[String(table_name)]
	return rows


func port(identifier: int) -> PortDef:
	var row: Dictionary = _find("ports", identifier)
	return null if row.is_empty() else PortDef.new(row)


func goods(identifier: int) -> GoodsDef:
	var row: Dictionary = _find("goods", identifier)
	return null if row.is_empty() else GoodsDef.new(row)


func ship_type(identifier: int) -> ShipTypeDef:
	var row: Dictionary = _find("ship_types", identifier)
	return null if row.is_empty() else ShipTypeDef.new(row)


func item(identifier: int) -> ItemDef:
	var row: Dictionary = _find("items", identifier)
	return null if row.is_empty() else ItemDef.new(row)


func person_template(identifier: int) -> PersonDef:
	var row: Dictionary = _find("persons", identifier)
	return null if row.is_empty() else PersonDef.new(row)


func discovery(identifier: int) -> DiscoveryDef:
	var row: Dictionary = _find("discoveries", identifier)
	return null if row.is_empty() else DiscoveryDef.new(row)


func event_script(script_id: StringName) -> EventScript:
	Diagnostics.warn(&"data.events_not_built", {"id": script_id})
	return null


func city_map(port_id: int) -> CityMapDef:
	var definition: PortDef = port(port_id)
	if definition == null:
		return null
	# 首选此港数据；扩展港可显式复用既有地图/图块组合。无ID区间推断。
	var candidates: Array = _city_maps.values()
	if _city_maps.has(port_id):
		candidates.push_front(_city_maps[port_id])
	for candidate: Dictionary in candidates:
		if (
			candidate["map_id"] == definition.map_id
			and candidate["tileset_id"] == definition.tileset_id
		):
			# 产品差异的覆盖补丁（CityMapPatches，补给港码头楼与民居对调）；原版导入数据本体不改。
			var result: CityMapDef = CityMapDef.from_dict(candidate.duplicate(true))
			CityMapPatches.apply(result)
			return result
	Diagnostics.warn(&"data.city_map_missing", {"id": port_id, "map_id": definition.map_id})
	return null


func world_map() -> WorldMapDef:
	if _world_map == null:
		Diagnostics.warn(&"data.world_map_not_built")
	return _world_map


func _load_navigation(document: Dictionary) -> bool:
	if document.get("schema") != "navigation" or document.get("schema_version") != 1:
		return false
	for name: String in ["wind_table", "panel_wind_read_domain"]:
		if not document.get(name) is Array:
			return false
		var values: Array = document[name]
		if values.size() != (64 if name == "wind_table" else 89):
			return false
		for value: Variant in values:
			if not _facility_integer(value, 0, 255):
				return false
	for index: int in 64:
		if document["wind_table"][index] != document["panel_wind_read_domain"][index]:
			return false
	_navigation = document.duplicate(true)
	return true


func wind_coefficient(row: int, column: int, panel: bool = false) -> int:
	if panel:
		column = _panel_models.get(column, column)
	var values: Array = _navigation.get("panel_wind_read_domain" if panel else "wind_table", [])
	var index: int = row * 8 + column
	# 没有登记面板基准的扩展船型仍按原边界拒绝。
	if (
		row < 0
		or row > (8 if panel else 7)
		or column < 0
		or column > (24 if panel else 7)
		or index >= values.size()
	):
		Diagnostics.warn(
			&"navigation.wind_index_missing", {"row": row, "column": column, "panel": panel}
		)
		return -1
	return values[index]


func _find(key: String, identifier: int) -> Dictionary:
	# RC-180：只复制找到的那一行（调用方拿到的仍是独立副本），不再为查一行深拷贝整张表。
	for row: Dictionary in _rows(StringName(key)):
		if row["id"] == identifier:
			return row.duplicate(true)
	Diagnostics.error(&"data.id_missing", {"table": key, "id": identifier})
	return {}


func _load_table(key: String, document: Dictionary) -> bool:
	if (
		document.get("schema") != key
		or document.get("schema_version") != 1
		or not document.get("entries") is Array
	):
		Diagnostics.error(&"data.table_header", {"table": key})
		return false
	var document_spec: Dictionary = ContentSpecs.DOCUMENTS[key]
	if not RecordValidation.check(document, document_spec, ContentSpecs.DEFINITIONS):
		return false
	var seen: Dictionary = {}
	var rows: Array[Dictionary] = []
	var entries: Array = document["entries"]
	if entries.size() != TABLE_COUNTS[key]:
		Diagnostics.error(&"data.table_incomplete", {"table": key})
		return false
	for value: Variant in entries:
		var row: Dictionary = value
		var identifier: int = row["id"]
		if seen.has(identifier) or identifier < 0 or identifier >= TABLE_COUNTS[key]:
			Diagnostics.error(&"data.duplicate_id", {"table": key, "id": identifier})
			return false
		seen[identifier] = true
		if not _original_row(key, identifier, row):
			return false
		rows.append(row.duplicate(true))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] < b["id"])
	_tables[key] = rows
	return true


func _original_row(key: String, identifier: int, row: Dictionary) -> bool:
	if ContentPackPolicy.SINGULAR.has(key):
		var expected_key: String = "original:%s:%d" % [ContentPackPolicy.SINGULAR[key], identifier]
		if row["key"] != expected_key:
			Diagnostics.error(&"data.original_key")
			return false
		_keys[expected_key] = identifier
	if key == "trade_regions":
		var prices: Array = row["sell_prices"]
		if prices.size() != TABLE_COUNTS["goods"]:
			Diagnostics.error(&"data.original_prices_incomplete")
			return false
		for index: int in prices.size():
			var price: Dictionary = prices[index]
			if price["goods_id"] != index:
				Diagnostics.error(&"data.original_prices_order")
				return false
	return true


static func _read_object(path: String) -> Dictionary:
	if not PackFiles.exists(path):
		Diagnostics.error(&"data.open_failed", {"path": path})
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(PackFiles.read_text(path)) != OK or not parser.data is Dictionary:
		Diagnostics.error(&"data.invalid_json", {"path": path})
		return {}
	var document: Dictionary = parser.data
	return document


## 原名比较使用已验SHA的中文版原文，不因UI语言变化而改变重名门。
func original_name(text_id: String) -> String:
	if _raw_name_text.has(text_id):
		return _raw_name_text[text_id]
	return _source_names.get(text_id, "")


## 中文1D7CE..1D83B的两次R16：查询只返回已验证文本ID，不消费随机。
func name_part(nation: int, candidate: int, last: bool) -> StringName:
	var key: Vector3i = Vector3i(nation, candidate, int(last))
	if not _name_parts.has(key):
		if not _name_warning:
			_name_warning = true
			Diagnostics.warn(&"data.name_parts_missing")
		return &""
	return _name_parts[key]


func _load_name_parts(document: Dictionary) -> bool:
	if not document.get("name_parts") is Array or not document.get("entries") is Dictionary:
		return false
	var rows: Array = document.name_parts
	var entries: Dictionary = document.entries
	# 固定原版目录完整性；扩展人物不借用未知的姓名池。
	if rows.size() != 96:
		return false
	var parts: Dictionary[Vector3i, StringName] = {}
	var texts: Dictionary = {}
	for value: Variant in rows:
		if not _name_row_valid(value):
			return false
		var row: Dictionary = value
		var nation: int = row.nation
		var candidate: int = row.candidate
		for half: int in 2:
			var key: Vector3i = Vector3i(nation, candidate, half)
			var identifier: String = row["last" if half else "first"]
			if parts.has(key) or not _name_text_valid(entries.get(identifier)):
				return false
			var entry: Dictionary = entries[identifier]
			parts[key] = StringName(identifier)
			texts[identifier] = entry.text
	_name_parts = parts
	_raw_name_text = texts
	_name_warning = false
	return true


func _name_row_valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var row: Dictionary = value
	if not _facility_integer(row.get("nation"), 0, 5):
		return false
	if not _facility_integer(row.get("candidate"), 0, 15):
		return false
	var nation: int = row.nation
	var candidate: int = row.candidate
	for half: int in 2:
		var offset: int = (nation * 16 + candidate) * 26 + half * 13
		if row.get("last" if half else "first") != "dos-zh:NAME.TBL:byte:%08X" % offset:
			return false
	return true


func _name_text_valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var entry: Dictionary = value
	return entry.get("text") is String and not str(entry.text).is_empty()
