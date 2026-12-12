# 缺口 #4：设施进门问候（还原原版）。编号与条件见研究 economy-facilities upstream
# game-details/buildings.md “Executable entry-message mapping”；中文版编号相同，
# 银行本行港同为原版港 13（中文 2FD9:9511）。收藏家、制图学者另有流程，不在这里。
class_name FacilityGreeting
extends RefCounted

const IDS: Dictionary[int, StringName] = {
	0: &"dos-zh:MESSAGE.DAT:byte:000007FC",
	1: &"dos-zh:MESSAGE.DAT:byte:00000807",
	17: &"dos-zh:MESSAGE.DAT:byte:0000094F",
	18: &"dos-zh:MESSAGE.DAT:byte:00000967",
	56: &"dos-zh:MESSAGE.DAT:byte:00000DE7",
	66: &"dos-zh:MESSAGE.DAT:byte:00000F02",
	77: &"dos-zh:MESSAGE.DAT:byte:00000FED",
	85: &"dos-zh:MESSAGE.DAT:byte:000010C6",
	91: &"dos-zh:MESSAGE.DAT:byte:00001148",
	97: &"dos-zh:MESSAGE.DAT:byte:000011D4",
	98: &"dos-zh:MESSAGE.DAT:byte:000011F9",
	235: &"dos-zh:MESSAGE.DAT:byte:00001F86",
	298: &"dos-zh:MESSAGE.DAT:byte:0000245A",
	444: &"dos-zh:MESSAGE.DAT:byte:00003073",
	576: &"dos-zh:MESSAGE.DAT:byte:0000401A",
	764: &"dos-zh:MESSAGE.DAT:byte:000056B2",
	803: &"dos-zh:MESSAGE.DAT:byte:00005A7C",
}
## 交易所：贸易名声 1000 起改用带全名的问候 1。
const MARKET_FAME: int = 1000
## 银行：原版港 13 是本行（97），其余为分行（98，带港名）。
const BANK_HEADQUARTERS: int = 13
## 道具店秘密时段 2:00–3:00（tick 6..8），同 PortFlow.is_open 建筑 9。
const SECRET_FROM_TICK: int = 6
const SECRET_UNTIL_TICK: int = 9


static func code(ctx: FlowContext, facility: StringName, port_id: int) -> int:
	match facility:
		&"market":
			var fame: HeroFame = _fame(ctx)
			return 1 if fame != null and fame.trade >= MARKET_FAME else 0
		&"pub":
			return 17 if _waitress_greets(ctx, port_id) else 18
		&"shipyard":
			return 77
		&"harbor", &"supply_port":
			return 56
		&"lodge":
			return 66
		&"palace":
			var fame: HeroFame = _fame(ctx)
			return 444 if fame != null and fame.rank != 0 else 576
		&"guild":
			return 85
		&"bank":
			return 97 if TaskNativeFlow.original_port(ctx, port_id) == BANK_HEADQUARTERS else 98
		&"item_shop":
			var tick: int = ctx.state.calendar.tick
			return 764 if tick >= SECRET_FROM_TICK and tick < SECRET_UNTIL_TICK else 235
		&"church":
			var definition: PortDef = ctx.data.port(port_id)
			return 803 if definition != null and definition.tileset_id == 2 else 91
		&"fortune":
			return 298
	return -1


static func of(ctx: FlowContext, facility: StringName, port_id: int) -> TextRef:
	# 现代化改动（DEC-MODERNIZE，RC-244）：订的船完工后，进门就提示可领取，领取流程不变。
	var port: PortState = ctx.state.port(port_id)
	if facility == &"shipyard" and port != null and port.order_days == 0:
		return TextRef.ui("shipyard.order_ready")
	var selected: int = code(ctx, facility, port_id)
	if not IDS.has(selected):
		return null
	var hero: Person = ctx.state.person(ctx.state.player.hero_id)
	var args: Array = []
	match selected:
		1:
			if hero != null:
				args = [
					InformationText.person_first(hero),
					TextRef.of(StringName(hero.last_name_text_id))
				]
		17:
			args = [
				InformationText.person_first(hero) if hero != null else "", _drink(ctx, port_id)
			]
		18:
			args = [_drink(ctx, port_id)]
		98:
			args = [TaskUi.port(ctx, port_id)]
		444:
			var fame: HeroFame = _fame(ctx)
			args = [
				InformationText.rank_name(ctx.data, ctx.state.player.hero_id, fame.rank),
				TextRef.of(StringName(hero.last_name_text_id)) if hero != null else ""
			]
	# RC-259：1、17 对主角称“先生”，女主角换成称“小姐”的变体。
	return TextRef.of(HeroAddress.text_id(ctx.state, ctx.data, IDS[selected]), args)


static func _fame(ctx: FlowContext) -> HeroFame:
	for fame: HeroFame in ctx.state.hero_fame:
		if fame.id == ctx.state.player.hero_id:
			return fame
	return null


## 中文 2D472 同英文：本港有标志 0x08、0x40 都置位的女侍（只有里斯本的卡洛塔）时说 17。
## 主角 +0x29 位 0x10 原版没有人会置位，按清零处理。
static func _waitress_greets(ctx: FlowContext, port_id: int) -> bool:
	for npc: PubNpc in ctx.state.pub_npcs:
		if npc.port_id == port_id and npc.eligible and npc.excluded:
			return true
	return false


static func _drink(ctx: FlowContext, port_id: int) -> Variant:
	var port: PortState = ctx.state.port(port_id)
	if port == null:
		return ""
	var drink: Dictionary = ctx.data.pub_drink(port.drink_selector)
	if not drink.has("name_text_id"):
		return ""
	var text_id: String = drink["name_text_id"]
	return TextRef.of(StringName(text_id))
