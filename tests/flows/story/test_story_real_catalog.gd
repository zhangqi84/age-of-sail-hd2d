# 需求：REQ-M09-VM   验收：ACC-M09-VM、ACC-M09-BINDING
# M3-F：真实转换内容的全量计数、命名绑定、文本外键与 DOS 版本差（需 NEWKOUKAI2_DATA）。
# 计数来自 mod09-story-tasks-handoff.md 与 dos-v1/families/dispatch/summary.json 的研究结论。
extends GutTest

const FORBIDDEN_KEYS: Array[String] = ["binding_type", "field_offset", "bound_field", "text_index"]


func _root() -> String:
	return OS.get_environment("NEWKOUKAI2_DATA")


func _service(root: String) -> StoryService:
	return StoryCatalog.load_from(root, GameData.load_from(root))


func _known_class(name: String) -> bool:
	for classes: Array in StoryProjection.OWNER_CLASSES.values():
		if classes.has(name):
			return true
	return false


func _field_exists(path: String) -> bool:
	var class_key: String = path.get_slice(".", 0)
	var key: String = path.get_slice(".", 1).get_slice("[", 0)
	if class_key == "StoryTextContext":
		return key == "colony_name_text_id"
	var definition: Dictionary = ContentSpecs.DEFINITIONS.get(class_key, {})
	if definition.is_empty() and StoryProjection.STATIC_TABLES.has(class_key):
		var document: Dictionary = ContentSpecs.DOCUMENTS[StoryProjection.STATIC_TABLES[class_key]]
		definition = document["properties"]["entries"]["items"]
	var properties: Dictionary = definition.get("properties", {})
	return properties.has(key)


## ACC-M09-VM-C56
## ACC-M09-BINDING-C22
func test_catalog_counts_entries_nodes_bindings_and_six_endings() -> void:
	var root: String = _root()
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var service: StoryService = _service(root)
	assert_not_null(service)
	if service == null:
		return
	var entries: int = 0
	var nodes: int = 0
	var bindings: int = 0
	var endings: Array[int] = []
	var original: int = 0
	for descriptor: Dictionary in service.scripts:
		if descriptor["pack"] != "original":
			continue
		original += 1
		var script: Dictionary = descriptor["script"]
		var script_entries: Array = script["entries"]
		var script_nodes: Dictionary = script["nodes"]
		entries += script_entries.size()
		nodes += script_nodes.size()
		for node: Dictionary in script_nodes.values():
			if node["op"] != "native":
				continue
			var command: String = node["command"]
			if command in ["d0", "dc"]:
				bindings += 1
			elif command == "f4":
				var hero: int = node["args"]["hero"]["_id"]
				endings.append(hero)
	endings.sort()
	assert_eq(original, 7)
	assert_eq(entries, 745)
	assert_eq(nodes, 24731)
	assert_eq(bindings, 878)
	assert_eq(endings, [0, 1, 2, 3, 4, 5])


## ACC-M09-BINDING-C22
## ACC-M09-VM-C56
func test_binding_views_are_named_fields_and_every_text_id_resolves() -> void:
	var root: String = _root()
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var service: StoryService = _service(root)
	if service == null:
		fail_test("目录加载失败")
		return
	var bad_fields: Array[String] = []
	var leaked: Array[String] = []
	var missing_text: Array[String] = []
	var checked_text: int = 0
	for descriptor: Dictionary in service.scripts:
		var script: Dictionary = descriptor["script"]
		var script_nodes: Dictionary = script["nodes"]
		for identifier: String in script_nodes:
			var node: Dictionary = script_nodes[identifier]
			var copy: Dictionary = node.duplicate(true)
			copy.erase("metadata")
			var serialized: String = JSON.stringify(copy)
			for key: String in FORBIDDEN_KEYS:
				if serialized.contains('"%s"' % key):
					leaked.append(identifier)
			if node["op"] != "native":
				continue
			var args: Dictionary = node["args"]
			if args.has("view"):
				for part: Dictionary in args["view"]["parts"]:
					var path: String = part["field"]
					if not _known_class(path.get_slice(".", 0)) or not _field_exists(path):
						bad_fields.append(identifier + " " + path)
			if args.has("text_id"):
				checked_text += 1
				var text_id: String = args["text_id"]
				if not service.runner.text_entries.has(text_id):
					missing_text.append(text_id)
	assert_eq(bad_fields, [] as Array[String])
	assert_eq(leaked, [] as Array[String], "执行字段不得残留原版偏移/类型码")
	assert_eq(missing_text, [] as Array[String])
	assert_gt(checked_text, 4000)


## ACC-M09-VM-C55
func test_dos_ali_gift_scans_all_twenty_slots_before_granting_first_free() -> void:
	var root: String = _root()
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var data: GameData = GameData.load_from(root)
	var service: StoryService = StoryCatalog.load_from(root, data)
	if service == null:
		fail_test("目录加载失败")
		return
	# dispatch/contracts.json Ali-first-free-slot：SNR6 3793..3875（0xED1..0xF23），物品 0x25。
	var script: Dictionary = service.scripts[6]["script"]
	var start: String = "dos-zh:SNR6.DAT:instruction:00000EC9"
	var grant: String = "dos-zh:SNR6.DAT:instruction:00000F23"
	# [初始物品槽, 期望物品槽, 是否授予]；先记首空位，但继续检查后续是否已持有 37。
	var rows: Array = []
	var slots: Array[int] = []
	slots.resize(20)
	slots.fill(1)
	slots[4] = -1
	slots[17] = 37
	rows.append([slots.duplicate(), slots.duplicate(), false])
	slots[17] = 1
	var granted: Array[int] = slots.duplicate()
	granted[4] = 37
	slots[11] = -1
	granted[11] = -1
	rows.append([slots.duplicate(), granted, true])
	var full: Array[int] = []
	full.resize(20)
	full.fill(2)
	rows.append([full.duplicate(), full.duplicate(), false])
	for row: Array in rows:
		var state: GameState = GameState.from_dict(data.initial_state())
		var events: EventBus = EventBus.new()
		var ctx: FlowContext = FlowContext.new(
			state, data, FacilityInteraction.new(), events, Services.for_state(state, data, events)
		)
		var initial: Array[int] = row[0]
		state.party.item_ids = initial.duplicate()
		var result: FlowResult = await service.runner.run(
			ctx, script, {"id": "ali", "scope": "personal", "start": start}
		)
		assert_eq(result.kind, FlowResult.Kind.OK)
		var expected: Array[int] = row[1]
		assert_eq(state.party.item_ids, expected)
		var path: Array = result.data["path"]
		var reached: bool = row[2]
		assert_eq(path.has(grant), reached)


## ACC-M09-BINDING-C23
func test_transport_sale_domain_excludes_region_seven_ff_for_original_origin_ports() -> void:
	var root: String = _root()
	if root.is_empty():
		pending("本机转换内容未配置")
		return
	var data: GameData = GameData.load_from(root)
	var state: GameState = GameState.from_dict(data.initial_state())
	# binding/region-sale-domain.json：region7 第6个销售槽为 FF，原样保留不过滤。
	var regions: Dictionary = {}
	for row: Dictionary in data.table(&"trade_regions"):
		var region_id: int = row["id"]
		regions[region_id] = row
	var region7: Array = regions[7]["goods_ids"]
	var sixth: int = region7[5]
	assert_eq(sixth, -1)
	for region: int in regions:
		if region == 7:
			continue
		var goods: Array = regions[region]["goods_ids"]
		for index: int in 6:
			var good: int = goods[index]
			assert_ne(good, -1, "region %d slot %d" % [region, index])
	# 运输起点 0..41 的地区交域不含 7，正常任务选不到 FF。
	for port: PortState in state.ports:
		var key: String = String(data.key_of(&"ports", port.id))
		if not key.begins_with("original:port:"):
			continue
		var raw: int = key.get_slice(":", 2).to_int()
		if raw < 42:
			assert_ne(port.trade_region_id, 7, "port %d" % raw)
