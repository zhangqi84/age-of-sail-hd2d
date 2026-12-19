# 需求：REQ-M06-SHIPYARD   验收：ACC-M06-SHIPYARD、ACC-M07-SHIPS
# #1895 随包船型按港解锁，旧档加载、订单和交船均沿用正式流程。
extends GutTest

const PORT: int = 94
const SHIP: int = 1000


func _install() -> String:
	var directory: String = SyntheticData.write_package()
	var manifest: Dictionary = GameData._read_object(directory.path_join("manifest.json"))
	var files: Array = manifest["files"]
	var header: Dictionary = GameData._read_object("res://content/packs/ext_ming/pack.json")
	var names: Array[String] = ["registry.json", "ext_ming/pack.json"]
	for entry: Dictionary in header["files"]:
		names.append("ext_ming/" + entry["path"])
	for name: String in names:
		var relative: String = "packs/" + name
		var path: String = directory.path_join(relative)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(FileAccess.get_file_as_bytes("res://content/" + relative))
		file.close()
		files.append({"path": relative, "sha256": PackFiles.sha256(path)})
	PackFixture._write(directory.path_join("manifest.json"), manifest)
	return directory


func test_only_quanzhou_unlocks_at_one_thousand() -> void:
	var directory: String = _install()
	var data: GameData = GameData.load_installed(directory)
	assert_not_null(data)
	if data == null:
		return
	data._facilities = {"build": [{"id": 8, "values": [17, 255, 255, 255, 255, 255, 255, 255]}]}
	data.rows_for_test(&"ship_types")[17]["industry_requirement_factor"] = 1
	assert_false(SHIP in data.build_models(95, 8))
	assert_false(SHIP in data.build_models(97, 8))
	assert_false(SHIP in data.shipyard_models("build", 8))
	var state: GameState = GameState.template_state(data)
	state.port(PORT).ship_stock_selector = 8
	await _order_and_deliver(data, state)


func _order_and_deliver(data: GameData, state: GameState) -> void:
	var answers: Array[Dictionary] = [
		{"expect": "shipyard.ship_detail", "cancelled": true},
		{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.PREV},
		{"expect": "shipyard.ship_detail", "choose": ShipDetailSpec.YES},
		{"expect": "shipyard.material", "choose": 2},
		{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
		{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
		{"expect": "input_name:ui:fleet.ship_name", "cancelled": true},
		{"expect": "input_number:ui:shipyard.crew_capacity", "cancelled": true},
		{"expect": "show_text:ui:shipyard.message"},
		{"expect": "confirm:ui:shipyard.finished", "choose": 1},
	]
	var scripted: ScriptedInteraction = ScriptedInteraction.new(answers, fail_test)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, scripted, events, Services.for_state(state, data, events)
	)
	var port: PortState = state.port(PORT)
	port.order_days = 255
	port.market_rates.fill(50)
	state.player.money = 600000
	state.person(0).post = Person.Post.ADMIRAL
	state.party.person_ids[0] = 1
	state.person(1).post = Person.Post.FIRST_MATE
	port.industry = 999
	await ShipyardNewFlow.run(ctx, PORT)
	var first: ShipDetailSpec = scripted.menus[0] as ShipDetailSpec
	port.industry = 1000
	var result: FlowResult = await ShipyardNewFlow.run(ctx, PORT)
	var last: ShipDetailSpec = scripted.menus[2] as ShipDetailSpec
	assert_eq(last.pages, first.pages + 1)
	assert_eq([last.ship_type, last.cargo], [SHIP, 1320])
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(port.order_days, 72)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data, events)
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), OK)
	var restored: SaveLoadResult = store.load("slot_01")
	assert_eq(restored.error, OK)
	if restored.error != OK:
		return
	ctx = FlowContext.new(
		restored.state, data, scripted, events, Services.for_state(restored.state, data, events)
	)
	for day: int in 72:
		NationCalendarFlow.daily(ctx, ctx.services.world as WorldService)
	assert_eq(ctx.state.port(PORT).order_days, 0)
	await ShipyardNewFlow.run(ctx, PORT)
	assert_eq(ctx.state.port(PORT).order_days, 255)
	var ship: Ship = ctx.state.ship(result.value)
	assert_eq([ship.type_id, ship.crew_capacity, ship.cargo_capacity], [SHIP, 300, 870])
	assert_eq(ctx.services.fleet.descriptor(result.value).activity, 1)
	assert_eq(scripted.remaining(), 0)


func test_installed_data_and_original_save() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("需要含大明包的 NEWKOUKAI2_DATA")
		return
	var original: GameData = GameData.load_from(directory)
	var data: GameData = GameData.load_installed(directory)
	assert_not_null(data)
	if data == null:
		return
	if not data.has_id(&"ship_types", SHIP):
		pending("旧数据未附带大明包")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text.add_pack_texts(data.pack_texts())
	text.set_locale(&"zh_Hans")
	assert_eq(text.plain(data.ship_type(SHIP).name), "大明郑和宝船")
	text.set_locale(&"zh_Hant")
	assert_eq(text.plain(data.ship_type(SHIP).name), "大明鄭和寶船")
	for row: int in 9:
		assert_eq(data.wind_coefficient(row, SHIP, true), data.wind_coefficient(row, 16, true))
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, original)
	assert_eq(store.save("slot_01", SaveData.capture(GameState.template_state(original), 1)), OK)
	var restored: SaveLoadResult = SaveStore.new(backend, data).load("slot_01")
	assert_eq(restored.error, OK)
	if restored.error == OK:
		await _order_and_deliver(data, restored.state)
