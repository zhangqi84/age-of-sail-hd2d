class_name SaveSlotInfo
extends RefCounted
var slot: String
var hero_id: int
var hero_name: String
## 由已读状态与原爵位表只读投影；不写回存档格式。
var rank_label: TextRef
var date: GameDate
var port_id: int = -1
var port_name: Variant = ""
var game_time_seconds: int = 0
var saved_at_unix: int
var kind: StringName
## C1：终局存档标记副本；空表示普通存档。
var ending: Dictionary = {}
## A2 城市帧 16：存档时的持有金钱（state.player.money 原值，界面按 DisplayFormat 拆金块与金币）。
var gold: int = 0
## A2 城市帧 16：存档缩略图 PNG 字节；旧档或没有时为空，界面不显示。
var thumbnail: PackedByteArray = PackedByteArray()
## A2 城市帧 16：主角全名“名·姓”（含玩家改过的名、姓；人物记录缺失时为 null）。
var hero_full: TextRef


## RC-442：存读档列表用的最小状态，只建 from_loaded 要读的几项：主角（PlayerState）、主角爵位（HeroFame）、
## 日历、世界（当前港口）、主角人物、所在港口位置。各项用模型自己的 from_dict，取到的值与完整读档相同；
## 缺项或校验不过返回 null（列表照旧标损坏）。其余状态不建，不做完整校验（见 SaveStore._status_of）。
static func summary_state(state: Dictionary) -> GameState:
	var view: GameState = GameState.new()
	for key: String in ["player", "calendar", "world"]:
		if not state.get(key) is Dictionary:
			return null
	var player: Dictionary = state["player"]
	var calendar: Dictionary = state["calendar"]
	var world: Dictionary = state["world"]
	view.player = PlayerState.from_dict(player)
	view.calendar = Calendar.from_dict(calendar)
	view.world = WorldState.from_dict(world)
	if (
		view.player == null
		or view.calendar == null
		or view.world == null
		or not CalendarRules.valid(view.calendar)
	):
		return null
	var hero: int = view.player.hero_id
	for row: Dictionary in _rows(state, "hero_fame", hero):
		var fame: HeroFame = HeroFame.from_dict(row)
		if fame == null:
			return null
		view.hero_fame.append(fame)
	var ports: Array[int] = [view.world.current_port_id]
	for row: Dictionary in _rows(state, "persons", hero):
		var person: Person = Person.from_dict(row)
		if person == null:
			return null
		view.persons.append(person)
		ports.append(person.port_id)
	for port: int in ports:
		for row: Dictionary in _rows(state, "port_locations", port):
			var location: PortLocation = PortLocation.from_dict(row)
			if location == null:
				return null
			view.port_locations.append(location)
	return view


## state[key] 里 id 等于 identifier 的行（JSON 读回的数字是浮点，按整数比）。
static func _rows(state: Dictionary, key: String, identifier: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var rows: Variant = state.get(key)
	if not rows is Array:
		return found
	var list: Array = rows
	for row: Variant in list:
		if not row is Dictionary:
			continue
		var entry: Dictionary = row
		var key_id: Variant = entry.get("id")
		if not (key_id is int or key_id is float):
			continue
		var number: float = key_id
		if int(number) == identifier:
			found.append(entry)
	return found


static func from_loaded(
	name: String, loaded: SaveLoadResult, data: GameData = null
) -> SaveSlotInfo:
	var result: SaveSlotInfo = SaveSlotInfo.new()
	result.slot = name
	result.hero_id = loaded.state.player.hero_id
	result.hero_name = loaded.state.player.custom_name
	for fame: HeroFame in loaded.state.hero_fame:
		if fame.id == result.hero_id:
			result.rank_label = InformationText.rank_name(data, result.hero_id, fame.rank)
			break
	result.date = GameDate.from_calendar(loaded.state.calendar)
	result.saved_at_unix = loaded.data.saved_at_unix
	result.kind = loaded.data.kind
	result.ending = loaded.data.ending.duplicate(true)
	result.game_time_seconds = loaded.data.game_time_seconds
	result.gold = loaded.state.player.money
	result.thumbnail = loaded.data.thumbnail
	var person: Person = loaded.state.person(result.hero_id)
	if person != null:
		result.hero_full = InformationText.person_name(person)
	# RC-167：存档所在港口取世界状态的当前港口（城内、港口菜单都记在这里）。主角随舰队走，人物记录的
	# port_id 一直是 -1，按它取会把城内存档标成“海上”；只有当前港口缺失的旧档才退回人物记录。
	if loaded.data.resume_point != &"sea":
		result.port_id = loaded.state.world.current_port_id
		var hero: Person = loaded.state.person(result.hero_id)
		if result.port_id < 0 and hero != null:
			result.port_id = hero.port_id
		for location: PortLocation in loaded.state.port_locations:
			if location.id == result.port_id:
				result.port_name = (
					location.custom_name
					if not location.custom_name.is_empty()
					else TextRef.of(StringName(location.name_text_id))
				)
				break
	return result
