# 只把既有实体ID转成显示名称，不改变选项值、领域状态或随机。
class_name PresentationRefs
extends RefCounted


static func resolve(ref: TextRef, state: GameState, data: GameData) -> TextRef:
	var args: Array = ref.args.duplicate()
	for index: int in args.size():
		if args[index] is TextRef:
			var nested: TextRef = args[index]
			args[index] = resolve(nested, state, data)
	if state != null and not args.is_empty():
		match ref.id:
			&"ui:fleet.ship", &"ui:harbor.cell", &"ui:harbor.quantity", &"ui:ship.name":
				var uid: int = args[0]
				var ship: Ship = state.ship(uid)
				if ship != null:
					args[0] = InformationText.listed_ship_name(state, ship)
			&"ui:voyage.enter_port", &"ui:sea.dock.ask":
				var port_id: int = args[0]
				for port: PortLocation in state.port_locations:
					if port.id == port_id:
						args[0] = (
							port.custom_name
							if not port.custom_name.is_empty()
							else TextRef.of(StringName(port.name_text_id))
						)
						break
	# core 只传商品稳定 ID；显示名在表现层转换，保留原版参数顺序。
	var goods_arg: int = -1
	if ref.id in [&"ui:market.offer", &"ui:market.price", &"ui:market.price_set"]:
		goods_arg = 0
	elif ref.id in [&"ui:market.specialty", &"ui:market.quantity_prelude"]:
		goods_arg = 1
	if data != null and goods_arg >= 0 and args.size() > goods_arg:
		var goods_id: int = args[goods_arg]
		var goods: GoodsDef = data.goods(goods_id)
		if goods != null:
			args[goods_arg] = goods.name
	if ref.id in [&"ui:harbor.cell", &"ui:harbor.quantity"] and args.size() >= 2:
		var kind: String = args[1]
		args[1] = TextRef.ui("supply." + kind)
		if args.size() >= 3:
			args[2] = TextRef.ui("supply.dump" if args[2] else "supply.load")
	# RC-115 / 中文 2D031..2D0C2：第一行印当前模式（装上/卸下），不是点了以后切到的模式。
	if ref.id == &"ui:harbor.toggle" and not args.is_empty():
		args[0] = TextRef.ui("supply.dump" if args[0] else "supply.load")
	var result: TextRef = TextRef.of(ref.id, args)
	result.line = ref.line
	return ModernUiRefs.resolve(SeaPresentationRefs.resolve(result), state, data)
