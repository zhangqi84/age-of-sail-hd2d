# 需求：REQ-M02-TEXT   验收：ACC-M02-TEXT、ACC-X-CONTENT
extends GutTest


func test_variant_drops_selector_preserves_nested_argument_and_control_offset() -> void:
	var service: TextService = TextService.new()
	service._packages = {
		"zh_Hans":
		{
			"ui:harbor.confirm": {"variants": {"61": "original"}},
			"original": {"text": "等候{0:d}天", "controls": [{"at": 8, "kind": "WAIT", "value": 18}]}
		}
	}
	var ref: TextRef = TextRef.ui("harbor.confirm", [61, 12])
	var output: FormattedText = service.format(ref)
	assert_eq(output.text, "等候12天")
	assert_eq(output.controls.size(), 1)
	assert_eq(output.controls[0].at, 5)
	assert_eq(ref.args, [61, 12])
	assert_eq(service.plain(TextRef.ui("harbor.confirm", [99, 12])), "")
	assert_eq(service.plain(TextRef.ui("harbor.confirm")), "")


func test_variant_alias_cycle_is_bounded() -> void:
	var service: TextService = TextService.new()
	service._packages = {"zh_Hans": {"ui:cycle": {"text_id": "ui:cycle"}}}
	assert_eq(service.plain(TextRef.ui("cycle")), "")
	assert_eq(service._format_depth, 0)


func test_unknown_ui_key_keeps_diagnostic_identity_instead_of_invented_text() -> void:
	var service: TextService = TextService.new()
	service._packages = {"zh_Hans": {}}
	assert_eq(service.plain(TextRef.ui("unknown.slice.key")), "ui:unknown.slice.key")


func test_presentation_names_do_not_mutate_entity_ids_or_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.template_state(data)
	var ship: Ship = Ship.new()
	ship.uid = 902
	ship.custom_name = "晨星"
	state.ships.append(ship)
	var original: TextRef = TextRef.ui("harbor.quantity", [902, "water", false])
	var before: Dictionary = state.to_dict()
	var displayed: TextRef = PresentationRefs.resolve(original, state, data)
	var name: String = displayed.args[0]
	var kind: TextRef = displayed.args[1]
	var mode: TextRef = displayed.args[2]
	assert_eq(name, "晨星")
	assert_eq(kind.id, &"ui:supply.water")
	assert_eq(mode.id, &"ui:supply.load")
	assert_eq(original.args, [902, "water", false])
	assert_eq(state.to_dict(), before)
	# RC-115：第一行显示当前模式，补给时是“装上”，丢弃时是“卸下”。
	for dumping: bool in [false, true]:
		var toggle: TextRef = PresentationRefs.resolve(
			TextRef.ui("harbor.toggle", [dumping]), state, data
		)
		var current: TextRef = toggle.args[0]
		assert_eq(current.id, &"ui:supply.dump" if dumping else &"ui:supply.load")


func test_market_ids_resolve_only_in_presentation() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.template_state(data)
	for key: String in ["market.offer", "market.price", "market.price_set"]:
		var original: TextRef = TextRef.ui(key, [0, 120])
		var shown: TextRef = PresentationRefs.resolve(original, state, data)
		var name: TextRef = shown.args[0]
		assert_eq(name.id, data.goods(0).name.id)
		var price: int = shown.args[1]
		assert_eq(price, 120)
		assert_eq(original.args, [0, 120])
	var original: TextRef = TextRef.ui("market.specialty", [4, 0])
	var shown: TextRef = PresentationRefs.resolve(original, state, data)
	var name: TextRef = shown.args[1]
	assert_eq(name.id, data.goods(0).name.id)
	assert_eq(original.args, [4, 0])


func test_confirm_resolves_goods_name_once() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.template_state(data)
	var host: GameUi = GameUi.new()
	host.text_service = TextService.new()
	host.text_service._packages = {
		"zh_Hans": {"ui:market.price": {"text": "{0:s} {1:d}", "controls": []}}
	}
	host.reference_resolver = func(ref: TextRef) -> TextRef:
		return PresentationRefs.resolve(ref, state, data)
	add_child_autofree(host)
	_confirm_once(host)
	await get_tree().process_frame
	assert_true(host.active)
	assert_true("120" in host._title.text)
	host.submit(Choice.answer(0))
	await get_tree().process_frame


func _confirm_once(host: GameUi) -> void:
	await host.confirm(TextRef.ui("market.price", [0, 120]))
