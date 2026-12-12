# gdlint: disable=max-returns
# K11 ST-3：MOD09:A 命名字段投影，不保留地址、不按脚本反射调用方法。
# 共享槽是唯一允许Variant的业务域；所有实体字段先验证已生成白名单。
class_name StoryProjection
extends RefCounted
const ReferenceWord = preload("res://core/rules/story/story_reference_word.gd")
# MOD07:R03：当前舰队10槽，储备30槽；不是实体总数。
const COLLECTIONS: Dictionary[String, String] = {
	"Person": "persons",
	"NationState": "nations",
	"HeroFame": "hero_fame",
	"Notable": "notables",
	"PubNpc": "pub_npcs",
	"Fleet": "fleets",
	"Ship": "ships",
	"ShipInventory": "inventories",
	"PortState": "ports",
	"PortLocation": "port_locations",
	"DiscoveryState": "discoveries",
	"ItemState": "items",
	"UsedShipStock": "used_ship_stock"
}
const STATIC_TABLES: Dictionary[String, StringName] = {
	"PersonDef": &"persons",
	"GoodsDef": &"goods",
	"ItemDef": &"items",
	"DiscoveryDef": &"discoveries",
	"TradeRegionDef": &"trade_regions",
	"ShipTypeDef": &"ship_types",
	"PortDef": &"ports"
}
const OWNER_CLASSES: Dictionary[String, Array] = {
	"person": ["Person", "PersonDef"],
	"hero": ["HeroFame"],
	"nation": ["NationState"],
	"player": ["PlayerState"],
	"party": ["PartyState"],
	"port": ["PortState", "PortLocation", "PortDef"],
	"fleet": ["Fleet"],
	"fleet_ship": ["FleetShip"],
	"ship": ["Ship"],
	"ship_inventory": ["ShipInventory"],
	"ship_type": ["ShipTypeDef"],
	"notable": ["Notable"],
	"pub_npc": ["PubNpc"],
	"discovery": ["DiscoveryDef", "DiscoveryState"],
	"item": ["ItemDef", "ItemState"],
	"trade_region": ["TradeRegionDef"],
	"goods": ["GoodsDef"],
	"used_ship_stock": ["UsedShipStock"],
	"colony": ["StoryTextContext"]
}
var valid: bool = true
var formatted_text: String = ""
var current_port: int = -1
var text_context: StoryTextContext = StoryTextContext.new()
## #322：转换器生成的原DS地址表（实体类别→base/stride/fields）；空表时一律不换算。
var reference_addresses: Dictionary = {}
var _ctx: FlowContext
var _bank: StoryVars


func _init(ctx: FlowContext, bank: StoryVars) -> void:
	_ctx = ctx
	_bank = bank


## D0捕获LOW8一次；可复用实体从原槽选择后只保存UID，不追随槽复用。
func bind(entity: Dictionary, view: Dictionary) -> Dictionary:
	var id: int = entity.get("_id", 0)
	if entity.has("capture_id"):
		var capture: Dictionary = entity["capture_id"]
		var value: Variant = _bank.read(_text(capture["name"]))
		if not value is int:
			return fail_reference(&"story.capture_not_number")
		var number: int = value
		id = IntOps.u8(number)
	var owner: Dictionary = {"kind": entity["kind"], "id": id, "identity": "id"}
	var kind: String = entity["kind"]
	if kind == "colony":
		if not text_context.load_colony(id):
			return fail_reference(&"story.colony_unloaded")
		# 所有已绑定引用观察同一上下文；不把临时内容伪装成永久殖民实体。
		owner["id"] = 0
	elif kind in ["ship", "fleet", "ship_inventory"]:
		var collection: String = {
			"ship": "ships", "fleet": "fleets", "ship_inventory": "inventories"
		}[kind]
		var rows: Array = _ctx.state.get(collection)
		var found: bool = false
		for row: RefCounted in rows:
			if row.get("slot") == id:
				owner["id"] = row.get("ship_uid" if kind == "ship_inventory" else "uid")
				owner["identity"] = "ship_uid" if kind == "ship_inventory" else "uid"
				found = true
				break
		if not found:
			return fail_reference(&"story.capture_missing_entity")
	elif kind == "fleet_ship":
		var fleet: Fleet = _ctx.state.player_fleet()
		var rows: Array[FleetShip] = []
		var local: int = id
		if id < ShipRules.ACTIVE_CAPACITY and fleet != null:
			rows = fleet.ships
			owner["fleet_uid"] = fleet.uid
		else:
			rows = _ctx.state.reserve_ships
			local -= ShipRules.ACTIVE_CAPACITY
		for row: FleetShip in rows:
			if row.slot == local and row.ship_uid >= 0:
				owner["id"] = row.ship_uid
				owner["identity"] = "ship_uid"
				break
		if owner["identity"] != "ship_uid":
			return fail_reference(&"story.capture_missing_ship")
	return {"entity": owner, "view": view.duplicate(true)}


func evaluate(expression: Dictionary) -> Variant:
	match expression.get("kind", ""):
		"literal":
			var number: int = expression["value"]
			return IntOps.u16(number)
		"variable":
			return _bank.read(_text(expression["name"]))
		"flag":
			return 1 if _bank.flag(_text(expression["name"])) else 0
		"state":
			return _state_value(_text(expression["name"]))
		"reference_value":
			var reference: Dictionary = _reference(expression)
			if not valid:
				return 0
			var projection: Dictionary = _case(expression, reference)
			if not valid:
				return 0
			var parts: Array = projection["parts"]
			if projection["kind"] == "field_text":
				if _record(parts[0]).get("value_kind") == "text_reference":
					# MOD09 DOS name_cells：04显式加载名称引用；D0只得到单元。
					var loaded: Dictionary = reference.duplicate(true)
					loaded["view"] = {
						"owner_policy": "retain_captured_owner",
						"parts": [{"field": parts[0]["field"], "value_kind": "text"}]
					}
					return loaded
				return field(reference, _text(parts[0]["field"]))
			var result: int = 0
			for part: Dictionary in parts:
				warn_pending(part)
				var raw: Variant = field(reference, _text(part["field"]))
				var encoded: int = _encode(raw, part)
				var shift: int = part["shift"]
				var mask: int = part["mask"]
				result |= (encoded << shift) & mask
			var mask: int = projection["mask"]
			return result & mask
	fail_reference(&"story.expression_invalid")
	return 0


func write(expression: Dictionary, value: Variant) -> void:
	match expression.get("kind", ""):
		"variable":
			_bank.write(_text(expression["name"]), value)
		"flag":
			var flag_value: bool = value != 0
			_bank.set_flag(_text(expression["name"]), flag_value)
		"reference_value":
			var reference: Dictionary = _reference(expression)
			if not valid:
				return
			var projection: Dictionary = _case(expression, reference)
			if not valid:
				return
			var parts: Array = projection["parts"]
			for part: Dictionary in parts:
				warn_pending(part)
				if projection["kind"] == "field_text":
					set_field(reference, _text(part["field"]), value)
					continue
				if not value is int:
					fail_reference(&"story.write_not_number")
					return
				var mask: int = part["mask"]
				var shift: int = part["shift"]
				var preserve: int = part["preserve_mask"]
				var old_value: int = _encode(field(reference, _text(part["field"])), part)
				var updated: int = (old_value & preserve) | ((value & mask) >> shift)
				# CH SNR0:27FE：同一标志字节含静态category和动态发现旗标。
				# 只允许组合投影原样带回静态位，不开放静态表writer。
				if parts.size() > 1 and STATIC_TABLES.has(_text(part["field"]).get_slice(".", 0)):
					if updated != old_value:
						fail_reference(&"story.readonly_field")
						return
					continue
				match part["encoding"]:
					"boolean":
						set_field(reference, _text(part["field"]), updated != 0)
					"enum":
						var codes: Dictionary = part["codes"]
						var found: bool = false
						for key: String in codes:
							if codes[key] == updated:
								set_field(reference, _text(part["field"]), key)
								found = true
								break
						if not found:
							fail_reference(&"story.enum_invalid")
					_:
						set_field(reference, _text(part["field"]), updated)
		_:
			fail_reference(&"story.target_invalid")


## 命名数组末后一位只可比较/移动，解引用必须失败。
func field(reference: Dictionary, path: String) -> Variant:
	var location: Dictionary = _location(reference, path)
	if not valid:
		return 0
	var record: Dictionary = location["record"]
	var key: String = location["field"]
	var value: Variant = record[key]
	var owner: RefCounted = location["object"]
	if owner is Person and key == "raw_fleet_index":
		var person: Person = owner
		if person.fleet_link == Person.FleetLink.NONE:
			return 255
		if person.fleet_link == Person.FleetLink.RESERVED_FE:
			return 254
		if person.fleet_link == Person.FleetLink.FLEET:
			for fleet: Fleet in _ctx.state.fleets:
				if fleet.uid == person.fleet_uid:
					return fleet.slot
			fail_reference(&"story.dangling_person_fleet")
			return 0
	if location["index"] >= 0:
		var array: Array = value
		var index: int = location["index"]
		if index >= array.size():
			fail_reference(&"story.array_bounds")
			return 0
		value = array[index]
		if path.begins_with("TradeRegionDef.sell_prices"):
			var row: Dictionary = value
			value = row["price"]
	return value


func set_field(reference: Dictionary, path: String, value: Variant) -> void:
	var location: Dictionary = _location(reference, path)
	if not valid:
		return
	var owner: RefCounted = location["object"]
	if owner == null:
		fail_reference(&"story.readonly_field")
		return
	var key: String = location["field"]
	if owner is Person and key == "raw_fleet_index":
		# MOD09 persons:2C：保留FF/FE语义；真实槽只在写入时解析为UID。
		var person: Person = owner
		var raw: int = IntOps.u8(_integer(value))
		person.raw_fleet_index = raw
		person.fleet_uid = -1
		person.fleet_link = Person.FleetLink.NONE if raw == 255 else Person.FleetLink.RESERVED_FE
		if raw < 254:
			person.fleet_link = Person.FleetLink.DANGLING
			for fleet: Fleet in _ctx.state.fleets:
				if fleet.slot == raw:
					person.fleet_link = Person.FleetLink.FLEET
					person.fleet_uid = fleet.uid
					break
			if person.fleet_link == Person.FleetLink.DANGLING:
				Diagnostics.warn(&"story.dangling_person_fleet", {"person": person.id, "raw": raw})
		return
	if location["index"] >= 0:
		var array: Array = owner.get(key)
		var index: int = location["index"]
		if index >= array.size():
			fail_reference(&"story.array_bounds")
			return
		# 数值外键的FF保留空槽，不把现代id限制为BYTE。
		if key in ["item_ids", "person_ids", "cargo_goods_ids"] and value == 255:
			value = -1
		array[index] = value
		return
	var schema: Dictionary = location["schema"]
	if schema.get("type") == "integer" and value is int:
		var minimum: int = schema.get("minimum", 0)
		var maximum: int = schema.get("maximum", 2147483647)
		if minimum < 0:
			if maximum == 32767:
				value = IntOps.s16(_integer(value))
			elif maximum == 127:
				value = IntOps.s8(_integer(value))
	if owner is HeroFame and key == "rank" and value is int:
		# RC-200：委托交差的爵位 +1 原脚本不封顶，0F 结局读回后继续游戏会超过公爵；卡在最高爵位。
		var rank: int = value
		value = clampi(rank, 0, TaskRules.MAX_RANK)
	if owner is Person and key in ["post", "fleet_link"]:
		var codes: Array[String] = Person.POST_KEYS if key == "post" else Person.FLEET_LINK_KEYS
		var enum_key: String = value
		owner.set(key, codes.find(enum_key))
	else:
		var fame: HeroFame = owner as HeroFame
		var before: int = fame.get(key) if fame != null and value is int else 0
		owner.set(key, value)
		if fame != null and value is int and _ctx != null:
			# 通知卡片（11-03）：剧情脚本改名声、授爵晋升（SNR0 各委托交差的爵位 +1）也发事件。
			var after: int = fame.get(key)
			if key in ["trade", "piracy", "adventure", "rank"]:
				FameEvents.emit(_ctx.events, StringName(key), before, after, &"story")


## #322 中文DC处理函数3710B：变量里存的是“基址+步长×槽(u8)+字段偏移”的u16地址。只换算表中
## 登记的类别与单字段视图；未登记返回-1，由调用方报错，不回退成0。
func reference_address(reference: Dictionary) -> int:
	var entity: Dictionary = reference.get("entity", {})
	var view: Dictionary = reference.get("view", {})
	var parts: Array = view.get("parts", [])
	var kind: String = entity.get("kind", "")
	if parts.size() != 1 or not reference_addresses.has(kind):
		return -1
	var spec: Dictionary = reference_addresses[kind]
	var offsets: Dictionary = spec["fields"]
	var field: String = _record(parts[0]).get("field", "")
	if not offsets.has(field):
		return -1
	var index: int = _original_index(entity)
	if index < 0:
		return -1
	var base: int = spec["base"]
	var stride: int = spec["stride"]
	var offset: int = offsets[field]
	return IntOps.u16(base + IntOps.u16(stride * IntOps.u8(index)) + offset)


## 现代引用保存uid；地址按原版槽号计算。只支持地址表实际登记的类别。
func _original_index(entity: Dictionary) -> int:
	if entity.get("kind", "") == "fleet" and entity.get("identity", "") == "uid":
		var uid: int = entity.get("id", -1)
		var fleet: Fleet = _ctx.state.fleet(uid)
		return fleet.slot if fleet != null else -1
	return -1


func fail_reference(code: StringName) -> Dictionary:
	valid = false
	Diagnostics.error(code)
	return {}


func warn_pending(description: Dictionary) -> void:
	if description.get("semantics") == "needs-research":
		Diagnostics.warn(&"story.needs_research", {"diagnostic": description.get("diagnostic", "")})


func _reference(expression: Dictionary) -> Dictionary:
	var reference: Variant = _bank.read(_text(expression["variable"]))
	if not reference is Dictionary:
		return fail_reference(&"story.expected_reference")
	var record: Dictionary = reference
	if not record.has("view"):
		return fail_reference(&"story.expected_reference")
	return reference


func _case(expression: Dictionary, reference: Dictionary) -> Dictionary:
	var view: Dictionary = reference["view"]
	var names: Array[String] = []
	for part: Dictionary in view["parts"]:
		names.append(_text(part["field"]))
	names.sort()
	for candidate: Dictionary in expression["cases"]:
		var expected: Array = candidate["when_fields"]
		if names == expected:
			return candidate["projection"]
	return fail_reference(&"story.projection_unmatched")


func _encode(value: Variant, part: Dictionary) -> int:
	match part["encoding"]:
		"boolean":
			var mask: int = part["mask"]
			var shift: int = part["shift"]
			return (mask >> shift) if value else 0
		"enum":
			var codes: Dictionary = part["codes"]
			if not codes.has(value):
				fail_reference(&"story.enum_invalid")
				return 0
			return codes[value]
	if value is int or value is float:
		var number: int = value
		return number
	fail_reference(&"story.field_not_numeric")
	return 0


## #252：已核人物标量身份按unsigned WORD比较；字段访问仍完全走有名投影。
## 其余引用沿用同槽/FF和数组游标规则，未知域不猜指针。
func compare_references(left: Variant, right: Variant, operator: String) -> bool:
	var left_word: int = _comparison_word(left)
	var right_word: int = _comparison_word(right)
	if left_word >= 0 and right_word >= 0:
		match operator:
			"equal":
				return left_word == right_word
			"not_equal":
				return left_word != right_word
			"greater_or_equal":
				return left_word >= right_word
			"less_or_equal":
				return left_word <= right_word
		fail_reference(&"story.comparison_unknown")
		return false
	if left is Dictionary and right is Dictionary:
		var a: Dictionary = left
		var b: Dictionary = right
		if operator in ["equal", "not_equal"]:
			var same: bool = a == b
			var ca: Dictionary = _cursor(a)
			var cb: Dictionary = _cursor(b)
			if not ca.is_empty() and not cb.is_empty():
				same = ca == cb
			return same if operator == "equal" else not same
		var ca: Dictionary = _cursor(a)
		var cb: Dictionary = _cursor(b)
		if (
			ca.is_empty()
			or cb.is_empty()
			or ca["entity"] != cb["entity"]
			or ca["array"] != cb["array"]
		):
			fail_reference(&"story.reference_order_unproven")
			return false
		return (
			ca["index"] >= cb["index"]
			if operator == "greater_or_equal"
			else ca["index"] <= cb["index"]
		)
	var sentinel: Variant = right if left is Dictionary else left
	if sentinel is int and sentinel in [255, 65535] and operator in ["equal", "not_equal"]:
		return operator == "not_equal"
	fail_reference(&"story.reference_comparison_unproven")
	return false


func _comparison_word(value: Variant) -> int:
	if value is int:
		var number: int = value
		return IntOps.u16(number)
	if value is Dictionary:
		var reference: Dictionary = value
		return ReferenceWord.value(reference)
	return -1


func _cursor(reference: Dictionary) -> Dictionary:
	var view: Dictionary = reference.get("view", {})
	var parts: Array = view.get("parts", [])
	if parts.size() != 1:
		return {}
	var path: String = parts[0]["field"]
	if not path.contains("["):
		return {}
	var location: Dictionary = _location(reference, path)
	if not valid:
		return {}
	var record: Dictionary = location["record"]
	var array: Array = record[location["field"]]
	var index: int = location["index"]
	if index > array.size():
		fail_reference(&"story.array_bounds")
		return {}
	return {"entity": reference["entity"], "array": path.get_slice("[", 0), "index": index}


func validate_cursor(reference: Dictionary) -> void:
	if _cursor(reference).is_empty():
		fail_reference(&"story.array_view")


func string_id(reference: Dictionary) -> String:
	var view: Dictionary = reference.get("view", {})
	var parts: Array = view.get("parts", [])
	if parts.size() != 1 or _record(parts[0]).get("value_kind") != "text":
		fail_reference(&"story.expected_string_reference")
		return ""
	var value: Variant = field(reference, _text(parts[0]["field"]))
	if not value is String:
		fail_reference(&"story.expected_string_reference")
		return ""
	return value


func _location(reference: Dictionary, path: String) -> Dictionary:
	var pieces: PackedStringArray = path.split(".")
	if pieces.size() != 2 or not reference.has("entity"):
		return fail_reference(&"story.field_invalid")
	var class_key: String = pieces[0]
	var key: String = pieces[1].get_slice("[", 0)
	if class_key == "StoryTextContext":
		var entity: Dictionary = reference["entity"]
		if (
			entity.get("kind") != "colony"
			or key != "colony_name_text_id"
			or text_context.colony_name_text_id.is_empty()
		):
			return fail_reference(&"story.colony_unloaded")
		return {
			"object": null,
			"record": {key: text_context.colony_name_text_id},
			"field": key,
			"index": -1,
			"schema": {"type": "string"}
		}
	var index: int = -1
	var end_cursor: bool = false
	if pieces[1].contains("["):
		var subscript: String = pieces[1].get_slice("[", 1).trim_suffix("]")
		if subscript == "selected_index":
			index = reference.get("selected_index", -1)
		elif subscript == "length":
			end_cursor = true
			index = 0
		elif subscript.is_valid_int():
			index = subscript.to_int()
		else:
			return fail_reference(&"story.array_cursor_unreadable")
		if index < 0:
			return fail_reference(&"story.array_bounds")
	var definition: Dictionary = ContentSpecs.DEFINITIONS.get(class_key, {})
	if definition.is_empty() and STATIC_TABLES.has(class_key):
		var document: Dictionary = ContentSpecs.DOCUMENTS[STATIC_TABLES[class_key]]
		definition = document["properties"]["entries"]["items"]
	var properties: Dictionary = definition.get("properties", {})
	if not properties.has(key):
		return fail_reference(&"story.field_unknown")
	var entity: Dictionary = reference["entity"]
	var classes: Array = OWNER_CLASSES.get(entity.get("kind", ""), [])
	if not classes.has(class_key):
		return fail_reference(&"story.owner_mismatch")
	var id: int = entity["id"]
	var owner: RefCounted = null
	var record: Dictionary = {}
	if STATIC_TABLES.has(class_key):
		if _ctx.data != null:
			for row: Dictionary in _ctx.data.table(STATIC_TABLES[class_key]):
				if row["id"] == id:
					record = row
					break
	elif class_key == "PlayerState":
		owner = _ctx.state.player
	elif class_key == "PartyState":
		owner = _ctx.state.party
	elif class_key == "FleetShip":
		var fleet: Fleet = _ctx.state.player_fleet()
		var rows: Array[FleetShip] = _ctx.state.reserve_ships
		if entity.has("fleet_uid"):
			if fleet == null or fleet.uid != entity["fleet_uid"]:
				return fail_reference(&"story.captured_fleet_changed")
			rows = fleet.ships
		for row: FleetShip in rows:
			if row.ship_uid == id:
				owner = row
	elif COLLECTIONS.has(class_key):
		var rows: Array = _ctx.state.get(COLLECTIONS[class_key])
		var identity: String = entity.get("identity", "id")
		for row: RefCounted in rows:
			if row.get(identity) == id:
				owner = row
				break
	if owner != null:
		record = owner.call("to_dict")
	if not record.has(key):
		return fail_reference(&"story.entity_missing")
	if end_cursor:
		var array: Array = record[key]
		index = array.size()
	return {
		"object": owner, "record": record, "field": key, "index": index, "schema": properties[key]
	}


func _state_value(name: String) -> Variant:
	match name:
		"formatted_text":
			return formatted_text
		"year":
			return _ctx.state.calendar.year_offset
		"month":
			return _ctx.state.calendar.month
		"day":
			return _ctx.state.calendar.day
		"tick":
			return _ctx.state.calendar.tick
		"current_port":
			return IntOps.u8(current_port)
		"world_cell":
			# MOD09 global-v2：世界格编号按24像素网格，最后WORD截断。
			var fleet: Fleet = _ctx.state.player_fleet()
			if fleet == null:
				fail_reference(&"story.player_fleet_missing")
				return 0
			return IntOps.u16(
				IntOps.div_trunc(fleet.world_x, 24) + 90 * IntOps.div_trunc(fleet.world_y, 24)
			)
		"duel_balance":
			return _ctx.services.get_duel_balance(_ctx)
	fail_reference(&"story.state_selector_unknown")
	return 0


static func _text(value: Variant) -> String:
	var result: String = value
	return result


static func _integer(value: Variant) -> int:
	var result: int = value
	return result


static func _record(value: Variant) -> Dictionary:
	var result: Dictionary = value
	return result
