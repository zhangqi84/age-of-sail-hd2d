# 中文B6C6..B8BD八selector共用提示；选择本身零随机，不储存业务副本。
class_name CityPromptFlow
extends RefCounted

## 原版 MESSAGE 625（中文 MESSAGE.DAT 4574）：奥斯曼港口路人问候。
const OTTOMAN_GREETING: int = 625

## RC-072（DEC-MODERNIZE）：城里人物的提示台词挂上说话人名牌。原版台词不带署名，台词本身不动（换行等控制照旧）；
## 流程在出台词前发 city.prompt_speaker 事件给称呼，HD 对话框据此挂名牌，台词出完再发一次空称呼收起。
## 路人写“路人”，站位人物按类型：少年、卫兵、老人；狗（类型 1）的“汪汪！”不挂名牌。
const SPEAKER_KEYS: Dictionary[int, StringName] = {
	0: &"city.speaker.boy",
	2: &"city.speaker.guard",
	3: &"city.speaker.elder",
}
const WALKER_SLOTS: int = 4


static func messages(ctx: FlowContext, port_id: int, selector: int) -> Array[TextRef]:
	var result: Array[TextRef] = []
	var location: PortLocation = NationDomain.location(ctx.state, port_id)
	if location == null:
		Diagnostics.warn(&"city.prompt_location_missing")
		return result
	match selector:
		1:
			result.append(CityText.message(642 + port_id))
		2:
			# B753原day零基；保存镜像的旧字段命名差异另列NR，不私改Calendar。
			result.append(CityText.message(630 + IntOps.u8(ctx.state.calendar.day) % 10))
		3:
			var stock: UsedShipStock = null
			for entry: UsedShipStock in ctx.state.used_ship_stock:
				if entry.id == 0:
					stock = entry
			if stock == null or stock.ship_type_ids.size() < 5:
				Diagnostics.warn(&"city.prompt_stock_missing")
				return result
			for index: int in 5:
				var value: int = stock.ship_type_ids[index]
				if value == -1 or value == 255:
					continue
				# B766 AE7A：value+40是BYTE船实例槽，不是船型。
				for ship: Ship in ctx.state.ships:
					if ship.slot == IntOps.u8(value + 40):
						result.append(
							CityText.message(640, [name_ref(ship.custom_name, ship.name_text_id)])
						)
						return result
				Diagnostics.warn(&"city.prompt_ship_missing", {"slot": IntOps.u8(value + 40)})
				return result
			result.append(CityText.message(641))
		4:
			var greeting: int = 623 + location.nation_id
			# RC-149 / DEC-MODERNIZE：奥斯曼港口的问候原版 625 是日语“Ｋｏｎｎｉｃｈｉｗａ。”，
			# 现代化改为土耳其语；其他国家仍用原文。
			if greeting == OTTOMAN_GREETING:
				result.append(TextRef.ui("city.greeting.ottoman"))
			else:
				result.append(CityText.message(greeting))
		5:
			result.append(port_description(ctx, location))
		6:
			result.append(CityText.message(619 + port_id % 3))
		7:
			var hero: Person = ctx.state.person(ctx.state.player.hero_id)
			if hero != null:
				result.append(CityText.message(622, [CombatText.nation(hero.nation_id)]))
		8:
			result.append(CityText.message(616))
			var economy: PortState = NationDomain.port(ctx.state, port_id)
			if economy == null:
				Diagnostics.warn(&"city.prompt_economy_missing", {"port": port_id})
			elif economy.specialty_goods_id == -1:
				result.append(CityText.message(618))
			else:
				var goods: GoodsDef = ctx.data.goods(economy.specialty_goods_id)
				if goods != null:
					result.append(CityText.message(617, [goods.name]))
	return result


static func speaker(state: CityWalkState) -> TextRef:
	if state.prompt_slot < 0:
		return null
	if state.prompt_slot < WALKER_SLOTS:
		return TextRef.ui(&"city.speaker.passerby")
	var key: StringName = SPEAKER_KEYS.get(state.prompt_type, &"")
	return TextRef.ui(key) if key != &"" else null


static func name_ref(custom: String, text_id: String) -> Variant:
	return custom if not custom.is_empty() else TextRef.of(StringName(text_id))


static func port_description(ctx: FlowContext, port: PortLocation) -> TextRef:
	var name: Variant = name_ref(port.custom_name, port.name_text_id)
	if port.id >= NationDomain.REGULAR_PORTS:
		return CityText.message(578, [name])
	# B7D3→20618按六国全部首都；不能只检查当前港国的首都。
	for id: int in NationDomain.KINGDOMS:
		var nation: NationState = NationDomain.nation(ctx.state, id)
		if nation != null and nation.capital_port_id == port.id:
			return CityText.message(579, [CombatText.nation(port.nation_id), name])
	if port.nation_id == NationDomain.PIRATES:
		return CityText.message(581, [name])
	# B815的两段原字符串；45E63与48403字节等同，前者保留独立出处。
	var qualifier: TextRef = TextRef.of(
		(
			&"dos-zh:MAIN.EXE:byte:00045E5C"
			if port.colonial_label
			else &"dos-zh:MAIN.EXE:byte:00048403"
		)
	)
	return CityText.message(580, [CombatText.nation(port.nation_id), qualifier, name])
