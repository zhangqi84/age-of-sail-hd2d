# A3 ⑥ 王-12／王-13 援助卡（主导 11-12 定：原版没有确认步骤，卡只作结果展示）：
# 资金援助领到后出“资金援助”卡（援助金额、领取后现金）；赠船交付后、命名之前出“船舶援助”卡（船型、耐久、载货、炮门）。
# 数值取 PalaceAid.info 同一口径；只读，不改状态、不取随机，任意键收起。
class_name PalaceAidCard
extends RefCounted


## 资金援助：gold 为领到的金币数，after 为领取后的现金。
static func gold(gold_coins: int, after: int) -> InfoCardSpec:
	var card: InfoCardSpec = InfoCardSpec.card(TextRef.ui("palace.aid.gold"), &"icon.verb.aid_gold")
	card.pairs(
		[
			[TextRef.ui("palace.aid.amount"), TextRef.ui("trade.coins", [gold_coins])],
			[TextRef.ui("palace.aid.after"), DisplayFormat.purse(after)]
		]
	)
	return card


## 船舶援助：船型名与 ShipTypeDef 的耐久、载货、炮门。
static func ship(definition: ShipTypeDef) -> InfoCardSpec:
	var card: InfoCardSpec = InfoCardSpec.card(TextRef.ui("palace.aid.ship"), &"icon.verb.aid_ship")
	card.pairs(
		[
			[TextRef.ui("fleet.scrap_head_type"), TextRef.of(StringName(definition.name_text_id))],
			[TextRef.ui("shipyard.detail_durability"), str(definition.base_durability)],
			[TextRef.ui("shipyard.detail_cargo"), str(definition.capacity)],
			[TextRef.ui("shipyard.detail_cannons"), str(definition.cannon_slots)]
		]
	)
	return card


## 出卡；读档或离开设施后不出。
static func present(d: FacilityDialog, card: InfoCardSpec) -> void:
	if d.valid():
		await d.ctx.ui.choose(card)
