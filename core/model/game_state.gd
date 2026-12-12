# K02 S-1..S-3：模板装载、完整校验和现代实体身份。
class_name GameState
extends RefCounted

var player: PlayerState
var party: PartyState
var calendar: Calendar
var daily: DailyState
var voyage: VoyageControl
var settings: SessionSettings
var world: WorldState
var story: StoryState
var persons: Array[Person] = []
var nations: Array[NationState] = []
var hero_fame: Array[HeroFame] = []
var notables: Array[Notable] = []
var pub_npcs: Array[PubNpc] = []
var fleets: Array[Fleet] = []
var ships: Array[Ship] = []
var inventories: Array[ShipInventory] = []
var reserve_ships: Array[FleetShip] = []
var ports: Array[PortState] = []
var port_locations: Array[PortLocation] = []
var discoveries: Array[DiscoveryState] = []
var items: Array[ItemState] = []
var used_ship_stock: Array[UsedShipStock] = []
## #321 航海日志：有效条目按写入先后，最多48条；空列表即原版768字节全FF。
var voyage_log: Array[VoyageLogEntry] = []
## 逻辑库存槽 n 没有有效库存时原记录 +1C（crew_health）的残留值；中文 2FD9:AF82 建船不写 +1C，
## 复用槽沿用旧值。槽数来自数据包开局表（原版模板记录族容量），不写死。
var inventory_slot_health: Array[int] = []
var rng: RngSet
var meta: SaveMeta


static func new_game(data: GameData, hero: int) -> GameState:
	if data == null or hero < 0 or hero > 5:
		Diagnostics.error(&"model.new_game_argument")
		return null
	var result: GameState = template_state(data)
	if result != null:
		result.meta.hero = hero
		# K13正常流程另执行确认后的逐步写入；此兼容入口仍只返回模板。
	return result


static func template_state(data: GameData) -> GameState:
	if data == null:
		return null
	var initial: Dictionary = data.initial_state()
	var static_targets: Dictionary = {}
	for key: String in ["goods", "ship_types", "trade_regions"]:
		var identities: Dictionary = {}
		for row: Dictionary in data.table(StringName(key)):
			var identifier: int = row["id"]
			identities[identifier] = true
		static_targets[key] = identities
	if not StateReferences.validate(initial, static_targets):
		return null
	var result: GameState = from_dict(initial)
	if result == null:
		return null
	result.meta.content_packs = data.packs()
	result.meta.persist_content_packs = true
	result.rng.persist_ext = true
	return result


func to_dict() -> Dictionary:
	var result: Dictionary = {"schema": "initial_state", "schema_version": 1}
	result["player"] = player.to_dict()
	result["party"] = party.to_dict()
	result["calendar"] = calendar.to_dict()
	result["daily"] = daily.to_dict()
	result["voyage"] = voyage.to_dict()
	result["settings"] = settings.to_dict()
	result["world"] = world.to_dict()
	result["story"] = story.to_dict()
	var persons_rows: Array[Dictionary] = []
	for entry: Person in persons:
		persons_rows.append(entry.to_dict())
	result["persons"] = persons_rows
	var nations_rows: Array[Dictionary] = []
	for entry: NationState in nations:
		nations_rows.append(entry.to_dict())
	result["nations"] = nations_rows
	var hero_fame_rows: Array[Dictionary] = []
	for entry: HeroFame in hero_fame:
		hero_fame_rows.append(entry.to_dict())
	result["hero_fame"] = hero_fame_rows
	var notables_rows: Array[Dictionary] = []
	for entry: Notable in notables:
		notables_rows.append(entry.to_dict())
	result["notables"] = notables_rows
	var pub_npcs_rows: Array[Dictionary] = []
	for entry: PubNpc in pub_npcs:
		pub_npcs_rows.append(entry.to_dict())
	result["pub_npcs"] = pub_npcs_rows
	var fleets_rows: Array[Dictionary] = []
	for entry: Fleet in fleets:
		fleets_rows.append(entry.to_dict())
	result["fleets"] = fleets_rows
	var ships_rows: Array[Dictionary] = []
	for entry: Ship in ships:
		ships_rows.append(entry.to_dict())
	result["ships"] = ships_rows
	var inventories_rows: Array[Dictionary] = []
	for entry: ShipInventory in inventories:
		inventories_rows.append(entry.to_dict())
	result["inventories"] = inventories_rows
	var reserve_ships_rows: Array[Dictionary] = []
	for entry: FleetShip in reserve_ships:
		reserve_ships_rows.append(entry.to_dict())
	result["reserve_ships"] = reserve_ships_rows
	var ports_rows: Array[Dictionary] = []
	for entry: PortState in ports:
		ports_rows.append(entry.to_dict())
	result["ports"] = ports_rows
	var port_locations_rows: Array[Dictionary] = []
	for entry: PortLocation in port_locations:
		port_locations_rows.append(entry.to_dict())
	result["port_locations"] = port_locations_rows
	var discoveries_rows: Array[Dictionary] = []
	for entry: DiscoveryState in discoveries:
		discoveries_rows.append(entry.to_dict())
	result["discoveries"] = discoveries_rows
	var items_rows: Array[Dictionary] = []
	for entry: ItemState in items:
		items_rows.append(entry.to_dict())
	result["items"] = items_rows
	var used_ship_stock_rows: Array[Dictionary] = []
	for entry: UsedShipStock in used_ship_stock:
		used_ship_stock_rows.append(entry.to_dict())
	result["used_ship_stock"] = used_ship_stock_rows
	# 空日志省略，保持旧快照与场景摘要形状。
	if not voyage_log.is_empty():
		var voyage_log_rows: Array[Dictionary] = []
		for entry: VoyageLogEntry in voyage_log:
			voyage_log_rows.append(entry.to_dict())
		result["voyage_log"] = voyage_log_rows
	if not inventory_slot_health.is_empty():
		result["inventory_slot_health"] = inventory_slot_health.duplicate()
	result["rng"] = {"main": rng.main.seed_state, "story": rng.story.seed_state}
	if rng.persist_ext or rng.ext.seed_state != rng.initial_ext:
		result["rng"]["ext"] = rng.ext.seed_state
	result["meta"] = meta.to_dict()
	return result


static func from_dict(data: Dictionary) -> GameState:
	if not RecordValidation.check(data, ContentSpecs.INITIAL, ContentSpecs.DEFINITIONS):
		return null
	if not StateReferences.validate(data):
		return null
	var result: GameState = GameState.new()
	var player_data: Dictionary = data["player"]
	result.player = PlayerState.from_dict(player_data)
	if result.player == null:
		return null
	var party_data: Dictionary = data["party"]
	result.party = PartyState.from_dict(party_data)
	if result.party == null:
		return null
	var calendar_data: Dictionary = data["calendar"]
	result.calendar = Calendar.from_dict(calendar_data)
	if result.calendar == null:
		return null
	var daily_data: Dictionary = data["daily"]
	result.daily = DailyState.from_dict(daily_data)
	if result.daily == null:
		return null
	var voyage_data: Dictionary = data["voyage"]
	result.voyage = VoyageControl.from_dict(voyage_data)
	if result.voyage == null:
		return null
	var settings_data: Dictionary = data["settings"]
	result.settings = SessionSettings.from_dict(settings_data)
	if result.settings == null:
		return null
	var world_data: Dictionary = data["world"]
	result.world = WorldState.from_dict(world_data)
	if result.world == null:
		return null
	var story_data: Dictionary = data["story"]
	result.story = StoryState.from_dict(story_data)
	if result.story == null:
		return null
	var persons_rows: Array = data["persons"]
	for row: Dictionary in persons_rows:
		var entry: Person = Person.from_dict(row)
		if entry == null:
			return null
		result.persons.append(entry)
	var nations_rows: Array = data["nations"]
	for row: Dictionary in nations_rows:
		var entry: NationState = NationState.from_dict(row)
		if entry == null:
			return null
		result.nations.append(entry)
	var hero_fame_rows: Array = data["hero_fame"]
	for row: Dictionary in hero_fame_rows:
		var entry: HeroFame = HeroFame.from_dict(row)
		if entry == null:
			return null
		result.hero_fame.append(entry)
	var notables_rows: Array = data["notables"]
	for row: Dictionary in notables_rows:
		var entry: Notable = Notable.from_dict(row)
		if entry == null:
			return null
		result.notables.append(entry)
	var pub_npcs_rows: Array = data["pub_npcs"]
	for row: Dictionary in pub_npcs_rows:
		var entry: PubNpc = PubNpc.from_dict(row)
		if entry == null:
			return null
		result.pub_npcs.append(entry)
	var fleets_rows: Array = data["fleets"]
	for row: Dictionary in fleets_rows:
		var entry: Fleet = Fleet.from_dict(row)
		if entry == null:
			return null
		result.fleets.append(entry)
	var ships_rows: Array = data["ships"]
	for row: Dictionary in ships_rows:
		var entry: Ship = Ship.from_dict(row)
		if entry == null:
			return null
		result.ships.append(entry)
	var inventories_rows: Array = data["inventories"]
	for row: Dictionary in inventories_rows:
		var entry: ShipInventory = ShipInventory.from_dict(row)
		if entry == null:
			return null
		result.inventories.append(entry)
	var reserve_ships_rows: Array = data["reserve_ships"]
	for row: Dictionary in reserve_ships_rows:
		var entry: FleetShip = FleetShip.from_dict(row)
		if entry == null:
			return null
		result.reserve_ships.append(entry)
	var ports_rows: Array = data["ports"]
	for row: Dictionary in ports_rows:
		var entry: PortState = PortState.from_dict(row)
		if entry == null:
			return null
		result.ports.append(entry)
	var port_locations_rows: Array = data["port_locations"]
	for row: Dictionary in port_locations_rows:
		var entry: PortLocation = PortLocation.from_dict(row)
		if entry == null:
			return null
		result.port_locations.append(entry)
	var discoveries_rows: Array = data["discoveries"]
	for row: Dictionary in discoveries_rows:
		var entry: DiscoveryState = DiscoveryState.from_dict(row)
		if entry == null:
			return null
		result.discoveries.append(entry)
	var items_rows: Array = data["items"]
	for row: Dictionary in items_rows:
		var entry: ItemState = ItemState.from_dict(row)
		if entry == null:
			return null
		result.items.append(entry)
	var used_ship_stock_rows: Array = data["used_ship_stock"]
	for row: Dictionary in used_ship_stock_rows:
		var entry: UsedShipStock = UsedShipStock.from_dict(row)
		if entry == null:
			return null
		result.used_ship_stock.append(entry)
	var voyage_log_rows: Array = data.get("voyage_log", [])
	for row: Dictionary in voyage_log_rows:
		var entry: VoyageLogEntry = VoyageLogEntry.from_dict(row)
		if entry == null:
			return null
		result.voyage_log.append(entry)
	var residue_rows: Array = data.get("inventory_slot_health", [])
	for value: Variant in residue_rows:
		# JSON 读入的整数可能是 float；结构与范围已由 Schema 校验。
		if value is int:
			var whole: int = value
			result.inventory_slot_health.append(whole)
		elif value is float:
			var number: float = value
			result.inventory_slot_health.append(int(number))
		else:
			return null
	var seeds: Dictionary = data["rng"]
	var main_seed: int = seeds["main"]
	var story_seed: int = seeds["story"]
	result.rng = RngSet.new()
	result.rng.main = GameRng.create_main(main_seed)
	result.rng.story = GameRng.create_story(story_seed)
	result.rng.initial_ext = main_seed ^ 0x5A5A5A5A
	var ext_seed: int = seeds.get("ext", result.rng.initial_ext)
	result.rng.ext = GameRng.create_ext(ext_seed)
	result.rng.persist_ext = seeds.has("ext")
	var metadata: Dictionary = data["meta"]
	result.meta = SaveMeta.from_dict(metadata)
	return result


func duplicate_state() -> GameState:
	return from_dict(to_dict())


func alloc_uid() -> int:
	var identifier: int = meta.next_uid
	meta.next_uid += 1
	return identifier


func person(identifier: int) -> Person:
	for entry: Person in persons:
		if entry.id == identifier:
			return entry
	return null


func fleet(identifier: int) -> Fleet:
	for entry: Fleet in fleets:
		if entry.uid == identifier:
			return entry
	return null


func ship(identifier: int) -> Ship:
	for entry: Ship in ships:
		if entry.uid == identifier:
			return entry
	return null


func port(identifier: int) -> PortState:
	for entry: PortState in ports:
		if entry.id == identifier:
			return entry
	return null


func player_fleet() -> Fleet:
	var hero: Person = person(player.hero_id)
	if hero == null or hero.fleet_link != Person.FleetLink.FLEET:
		return null
	return fleet(hero.fleet_uid)
