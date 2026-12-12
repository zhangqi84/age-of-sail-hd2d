# 需求：REQ-M07-SUMMARY、REQ-M10-COMMAND、REQ-M02-TEXT   验收：ACC-M07-SUMMARY、ACC-M10-COMMAND、ACC-X-CONTENT
extends GutTest

var _seen: Dictionary[StringName, bool] = {}
var _refs: Array[TextRef] = []


## ACC-M07-SUMMARY-C26
## ACC-M07-SUMMARY-C14
func test_real_information_fields_and_nested_refs_resolve_without_text_errors() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var data: GameData = GameData.load_from(directory)
	assert_not_null(data)
	if data == null:
		return
	var state: GameState = GameState.template_state(data)
	assert_not_null(state)
	if state == null:
		return
	var fleet: FleetService = FleetService.new(state, data, EventBus.new())
	var text: TextService = TextService.load_from(directory.path_join("text"))
	# 原内容读取data；UI覆盖层读取本次待发布源，避免陈旧生成包掩盖新增框架键。
	text._load_directory("res://content/text/ui", true)
	_seen.clear()
	_track(TextRef.ui("sea.information"))
	_refs.clear()
	_track(TextRef.ui("sea.information"))
	for offset: int in InfoMenuFlow.OFFSETS:
		_track(InformationText.menu(offset))
	for offset: int in InformationFlow.OFFSETS:
		_track(InformationText.menu(offset))
	for option: MenuOption in InfoPanelSpec.new().options:
		_track(option.label)
	_packet(fleet.get_lord_info())
	for id: int in fleet.list_information_people():
		_packet(fleet.get_person_info(id, true))
	for desc: FleetShip in SupplyRules.active(state):
		_packet(fleet.get_ship_info(desc.ship_uid))
		_packet(fleet.get_cargo_info(desc.ship_uid))
	for owner: Fleet in state.fleets:
		_packet(fleet.get_fleet_info(owner.uid))
		var admiral: Person = state.person(owner.admiral_id)
		if admiral == null:
			continue
		_packet(fleet.get_person_info(admiral.id, false))
		for desc: FleetShip in owner.ships:
			if desc.activity != 1:
				continue
			var unit: BattleUnit = BattleUnit.new()
			unit.ship_uid = desc.ship_uid
			unit.crew = desc.crew
			unit.durability = desc.durability
			unit.max_durability = desc.max_durability
			unit.rudder = desc.rudder
			unit.sails = desc.sails
			_packet(InformationPanelRules.enemy_ship(state, data, unit, admiral.id))
	var target: BattleUnit = BattleUnit.new()
	target.ordinal = 2
	for role: int in [0, 0x80]:
		target.role = role
		for orders: int in 256:
			var refs: Array[TextRef] = InformationPanelRules.status(
				{"flagship": false, "orders": orders, "target": target}
			)
			for ref: TextRef in refs:
				_track(ref)
	for ref: TextRef in InformationPanelRules.status({"flagship": true}):
		_track(ref)
	# 所有已绑定MESSAGE入口均需真实目录身份；参数只验证实际产生的调用，避免填假参数。
	for offset: int in InformationText.MESSAGES.values():
		var id: StringName = StringName("dos-zh:MESSAGE.DAT:byte:%08X" % offset)
		assert_true(_exists(text, id), String(id))
	assert_gt(_refs.size(), 20, "必须实际覆盖窗口字段，不只验菜单标题")
	Diagnostics.clear()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		for ref: TextRef in _refs:
			assert_true(_exists(text, ref.id), String(ref.id))
			var rendered: FormattedText = text.format(ref)
			assert_false(rendered.text.contains("dos-zh:"), String(ref.id))
			assert_false(rendered.text.contains("{0:"), String(ref.id))
	for issue: Dictionary in Diagnostics.history():
		var code: StringName = issue["code"]
		assert_false(
			(
				code
				in [
					&"text.missing",
					&"text.argument_missing",
					&"text.argument_type",
					&"text.invalid_format",
					&"text.reference_cycle"
				]
			),
			str(issue)
		)


func _packet(info: Dictionary) -> void:
	var title: TextRef = info.get("title")
	if title != null:
		_track(title)
	var fields: Array = info.get("fields", [])
	for field: Dictionary in fields:
		var label: TextRef = field.get("label")
		var value: TextRef = field.get("value")
		if label != null:
			_track(label)
		if value != null:
			_track(value)


func _track(ref: TextRef) -> void:
	# 保留同ID不同参数调用；身份另去重，格式化必须覆盖实际参数组合。
	_refs.append(ref)
	_seen[ref.id] = true
	for argument: Variant in ref.args:
		if argument is TextRef:
			var nested: TextRef = argument
			_track(nested)


func _exists(service: TextService, id: StringName) -> bool:
	for locale: String in service._packages:
		var entries: Dictionary = service._packages[locale]
		if entries.has(String(id)):
			return true
	return false
