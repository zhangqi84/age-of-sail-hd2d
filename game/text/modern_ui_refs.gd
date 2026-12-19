# #119：明确现代UI投影；不把英文消息编号当中文，不改变core参数/状态。
class_name ModernUiRefs
extends RefCounted
const UNBOUND: Array[StringName] = [
	&"ui:city.message", &"ui:combat.message", &"ui:facility.message", &"ui:story.message"
]
const CHOICES: Dictionary = {
	&"ui:fleet.post":
	["unemployed", "admiral", "captain", "first_mate", "accountant", "navigator", "unassigned"],
	&"ui:harbor.moor.command": ["moor_store", "moor_restore", "moor_exchange"],
	&"ui:pub.person_action": ["treat", "talk", "hire"],
	&"ui:shipyard.remodel": ["figurehead", "cannons", "capacity", "rename"],
	&"ui:world.repair.component": ["hull", "rudder", "sails"],
	&"ui:fleet.ratio_arrow":
	["pub.crew.panel.drive", "pub.crew.panel.lookout", "pub.crew.panel.deck"],
}
static var _warned: Dictionary = {}


static func resolve(ref: TextRef, state: GameState, data: GameData) -> TextRef:
	# RCW-0283：无道具的原版金币片段在界面里与清单采用相同的入账说明。
	if ref.id == CombatText.IDS[560]:
		return TextRef.ui("combat.loot.gold", ref.args)
	if ref.id in UNBOUND:
		# TODO(needs-research): 入口未走既有TextX原文绑定时，明确告知未完成，参数只进诊断。
		var identity: String = (
			String(ref.id) + (str(ref.args[0]) if not ref.args.is_empty() else "")
		)
		if not _warned.has(identity):
			_warned[identity] = true
			Diagnostics.warn(
				&"view.ui_text_unbound", {"id": ref.id, "args": ref.args.duplicate(true)}
			)
		return ref
	var args: Array = ref.args.duplicate()
	if args.is_empty():
		return ref
	if CHOICES.has(ref.id):
		var names: Array = CHOICES[ref.id]
		var selected: int = args[0]
		if selected >= 0 and selected < names.size():
			var name: String = names[selected]
			args[0] = TextRef.ui(name if "." in name else "modern." + name)
		if ref.id == &"ui:fleet.ratio_arrow" and args.size() >= 2:
			args[1] = TextRef.ui("modern.increase" if args[1] == 1 else "modern.decrease")
	if state != null:
		args = _names(ref.id, args, state, data)
	if (
		ref.id
		in [
			&"ui:combat.cargo.item",
			&"ui:combat.loot.item",
			&"ui:shipyard.cargo.item",
			&"ui:world.cargo.item"
		]
	):
		var kind: StringName = args[0]
		var identifier: int = args[1]
		var goods: GoodsDef = data.goods(identifier) if data != null and kind == &"goods" else null
		args[0] = (
			goods.name
			if goods != null
			else (
				TextRef.ui("modern.goods_unavailable")
				if kind == &"goods"
				else TextRef.ui("supply." + String(kind))
			)
		)
	var result: TextRef = TextRef.of(ref.id, args)
	result.line = ref.line
	return result


static func _names(id: StringName, args: Array, state: GameState, data: GameData) -> Array:
	if id in [&"ui:combat.ship", &"ui:world.ship", &"ui:shipyard.finished", &"ui:market.cargo"]:
		var uid: int = args[0]
		var ship: Ship = state.ship(uid)
		if ship != null:
			args[0] = InformationText.listed_ship_name(state, ship)
		else:
			args[0] = TextRef.ui("modern.ship_unavailable")
	if id == &"ui:market.cargo" and data != null:
		var identifier: int = args[1]
		var goods: GoodsDef = data.goods(identifier)
		args[1] = goods.name if goods != null else TextRef.ui("modern.goods_unavailable")
	if id == &"ui:fleet.level_up":
		var identifier: int = args[0]
		var person: Person = state.person(identifier)
		# 自定义名只取名，不用不带分隔点的整串 custom_name。
		args[0] = (
			InformationText.person_first(person)
			if person != null
			else TextRef.ui("modern.person_unavailable")
		)
		args[1] = TextRef.ui("modern.navigation" if args[1] == &"navigation" else "modern.battle")
	if id == &"ui:lodge.port_info":
		var identifier: int = args[0]
		args[0] = TextRef.ui("modern.port_unavailable")
		for location: PortLocation in state.port_locations:
			if location.id == identifier:
				args[0] = (
					location.custom_name
					if not location.custom_name.is_empty()
					else TextRef.of(location.name_text_id)
				)
		var nation_id: int = args[2]
		args[2] = CombatText.nation(nation_id)
		# CITY-9：六国支持度逐国一行（原版 lodge.portinfo 的“国名 百分比”），不把数组原样打印。
		if args[1] is Array:
			var support: Array = args[1]
			var rows: Array = []
			for nation: int in support.size():
				rows.append(
					TextRef.ui("modern.support_row", [CombatText.nation(nation), support[nation]])
				)
			args[1] = _lines(rows)
	if id == &"ui:guild.national_info" and args.size() >= 6:
		args = _national(args)
	return args


## CITY-9、NAV-19：国家情报按原版渲染器 32FC6 的口径显示——友好度减 100，对各国关系减 30，
## 同盟、封锁作为标记跟在那一国后面；对自己那一项不列。只改显示，参数来自 core 的只读缓存。
static func _national(args: Array) -> Array:
	var self_id: int = args[0] if args[0] is int else -1
	if args[2] is int:
		var friendship: int = args[2]
		args[2] = str(friendship - 100)
	if args[3] is Array:
		var relations: Array = args[3]
		var allied: Array = args[4] if args[4] is Array else []
		var blockaded: Array = args[5] if args[5] is Array else []
		var rows: Array = []
		for nation: int in relations.size():
			if nation == self_id or not relations[nation] is int:
				continue
			var value: int = relations[nation]
			var allied_mark: Variant = (
				TextRef.ui("modern.allied") if nation < allied.size() and allied[nation] else ""
			)
			var blockade_mark: Variant = (
				TextRef.ui("modern.blockaded")
				if nation < blockaded.size() and blockaded[nation]
				else ""
			)
			rows.append(
				TextRef.ui(
					"modern.relation_row",
					[CombatText.nation(nation), str(value - 30), allied_mark, blockade_mark]
				)
			)
		args[3] = _lines(rows)
	args[4] = ""
	args[5] = ""
	return args


## 多行拼接：二分嵌套，嵌套深度只随行数对数增长（国家数不写死，R9）。
static func _lines(rows: Array) -> Variant:
	if rows.is_empty():
		return ""
	if rows.size() == 1:
		return rows[0]
	var middle: int = rows.size() >> 1
	return TextRef.ui("modern.lines", [_lines(rows.slice(0, middle)), _lines(rows.slice(middle))])
