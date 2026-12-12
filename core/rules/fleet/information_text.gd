# #143 中文MAIN SHA5854c3fc…，213A3..22806；MESSAGE目录BE16静态核回。
class_name InformationText
extends RefCounted

const SHIP_LABELS: Array[int] = [0x5e3, 0x5ea, 0x5f1, 0x5f8, 0x5ff, 0x604, 0x60b]
## RC-082：中文MAIN 0x47C32..0x47C3F“水/粮食/资材/弹药”，给舰船详情四个补给数值作标签列。
const SUPPLY_LABELS: Array[int] = [0x47c32, 0x47c35, 0x47c3a, 0x47c3f]
## 中文MAIN 21C99..21CB2，DS:082A/0884，每项9字节；人物以稳定key识别。
const SPECIAL_RANK_PERSON: StringName = &"original:person:5"
const RANK_TABLE_FILE: int = 0x3db7a
const SPECIAL_RANK_TABLE_FILE: int = 0x3dbd4
const RANK_ENTRY_BYTES: int = 9
## 中文MAIN 0x3D52E..0x3D567：炮名，按存储炮型0..7（0为未装备）。
const CANNON_NAMES: Array[int] = [
	0x3d52e, 0x3d535, 0x3d53c, 0x3d545, 0x3d550, 0x3d557, 0x3d560, 0x3d567
]
## 中文MAIN 0x3D665..0x3D692：船首像名，按种类1..10（下标为种类-1）。
const FIGUREHEAD_NAMES: Array[int] = [
	0x3d665, 0x3d66a, 0x3d66f, 0x3d676, 0x3d67b, 0x3d67e, 0x3d683, 0x3d688, 0x3d68d, 0x3d692
]

const MESSAGES: Dictionary[int, int] = {
	# #312：MESSAGE.DAT SHA f232fe28…；BE16目录索引848/849/850已核。
	0x350: 0x60a5,
	0x351: 0x60c4,
	0x352: 0x60df,
	0x374: 0x64eb,
	0x375: 0x64f1,
	0x376: 0x6506,
	0x377: 0x650d,
	0x378: 0x6522,
	0x379: 0x6534,
	0x37a: 0x6550,
	0x37b: 0x6561,
	0x37c: 0x657f,
	0x37d: 0x6595,
	0x37e: 0x659b,
	0x37f: 0x65b6,
	0x380: 0x65c2,
	0x381: 0x65c6,
	0x382: 0x65ce,
	0x383: 0x65e6,
	0x384: 0x65fa,
	0x385: 0x6600,
	0x386: 0x661d,
	0x387: 0x663b,
	0x388: 0x6653,
	0x389: 0x6671,
	0x38a: 0x6689,
	0x38b: 0x669f,
	0x38c: 0x66b1,
	0x38d: 0x66b5,
	0x38e: 0x66b9,
	0x38f: 0x66d4,
	0x390: 0x66e6,
	0x391: 0x66f5,
	0x392: 0x6700,
	0x393: 0x6711,
	0x394: 0x671e,
	0x395: 0x6722,
	0x396: 0x672b,
	0x397: 0x673a,
	0x398: 0x6747,
	0x399: 0x675c,
	0x39a: 0x6771,
	0x39b: 0x6793,
	0x39c: 0x67b4,
	0x39d: 0x67d3,
}


static func message(id: int, args: Array = []) -> TextRef:
	return TextRef.of(StringName("dos-zh:MESSAGE.DAT:byte:%08X" % MESSAGES[id]), args)


static func main(offset: int, args: Array = []) -> TextRef:
	return TextRef.of(StringName("dos-zh:MAIN.EXE:byte:%08X" % offset), args)


static func menu(offset: int) -> TextRef:
	return TextRef.of(StringName("dos-zh:MENU.DAT:byte:%08X" % offset))


static func rank_name(data: GameData, person_id: int, rank: int) -> TextRef:
	if rank == 0:
		return message(0x384)
	var special: bool = data != null and data.key_of(&"persons", person_id) == SPECIAL_RANK_PERSON
	var table: int = SPECIAL_RANK_TABLE_FILE if special else RANK_TABLE_FILE
	return main(table + rank * RANK_ENTRY_BYTES)


static func row(key: StringName, value: TextRef) -> Dictionary:
	return {"key": key, "label": null, "value": value}


## RC-082：标签与数值同一行（面板画成标签列＋数值列），翻页时不再分开。
static func labeled(key: StringName, label: TextRef, value: TextRef) -> Dictionary:
	return {"key": key, "label": label, "value": value}


## RC-139：数值改用原版文字色号 ink 来画（原版 MESSAGE 里的 ESC C<n>，例如主公情报关系低于 100
## 时的颜色 2）；只染数值，标签不变。色号由界面层按原版色表换算，表外色号照常色显示。
static func inked(row: Dictionary, ink: int) -> Dictionary:
	var result: Dictionary = row.duplicate()
	result["ink"] = ink
	return result


static func person_name(person: Person) -> TextRef:
	var first: Variant = TextRef.of(StringName(person.first_name_text_id))
	var last: Variant = TextRef.of(StringName(person.last_name_text_id))
	if not person.custom_first_name.is_empty():
		first = person.custom_first_name
	if not person.custom_last_name.is_empty():
		last = person.custom_last_name
	return message(0x381, [first, last])


## 375/376/397原参数是Person记录起点的首名C串，不拼接+0D姓氏。
static func person_first(person: Person) -> Variant:
	return (
		person.custom_first_name
		if not person.custom_first_name.is_empty()
		else TextRef.of(StringName(person.first_name_text_id))
	)


static func ship_name(ship: Ship) -> Variant:
	return (
		ship.custom_name
		if not ship.custom_name.is_empty()
		else TextRef.of(StringName(ship.name_text_id))
	)


## RC-220：逐船列表用的船名。主角舰队里有同名船时带舰队序号，其他情况同 ship_name。
static func listed_ship_name(state: GameState, ship: Ship) -> Variant:
	var name: Variant = ship_name(ship)
	var same: int = 0
	for desc: FleetShip in _active_ships(state):
		var other: Ship = state.ship(desc.ship_uid)
		if (
			other != null
			and other.custom_name == ship.custom_name
			and (not ship.custom_name.is_empty() or other.name_text_id == ship.name_text_id)
		):
			same += 1
	var order: int = fleet_order(state, ship.uid)
	return TextRef.ui("ship.numbered", [name, order]) if same > 1 and order > 0 else name


## 这艘船在主角舰队里排第几（按槽位，从 1 起）；不在舰队里为 0。
static func fleet_order(state: GameState, uid: int) -> int:
	var ships: Array[FleetShip] = _active_ships(state)
	for index: int in ships.size():
		if ships[index].ship_uid == uid:
			return index + 1
	return 0


static func _active_ships(state: GameState) -> Array[FleetShip]:
	var ships: Array[FleetShip] = []
	var fleet: Fleet = state.player_fleet()
	if fleet == null:
		return ships
	for desc: FleetShip in fleet.ships:
		if desc.activity == 1:
			ships.append(desc)
	ships.sort_custom(func(a: FleetShip, b: FleetShip) -> bool: return a.slot < b.slot)
	return ships
