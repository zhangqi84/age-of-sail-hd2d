# A3 ⑧ 造船厂盘点与船-11 还原的拍图夹具（主导 11-21）：阶段表与合成状态，由 capture_hd_ui.gd 取用。
# 拆出来是因为主拍图脚本已到 1000 行上限；用法与 capture_hd_ui.gd 的 STAGES 相同。
class_name CaptureShipyard
extends RefCounted

const STAGES: Dictionary = {
	# A3 船-05（定稿 23、24）：先造新船——单件画面“是”→ 选材 → 下单 → 议价卡（帧 23）点“算了”；再买旧船——
	# 船队已满换购第 2 条 → 议价卡答“还价”→ 会计压价建议与开价卡（帧 24，拨到 15,000 拍完取消）。
	&"shipyard_deal_survey":
	{
		&"facility.shipyard": [["sy_d_root_new", 0, 0], ["sy_d_root_used", 1, 1], ["sy_d_end", -1]],
		&"shipyard.ship_detail": [["sy_d_detail_new", 1], ["sy_d_detail_used", 1], ["sy_d_d3", -2]],
		&"shipyard.material": [["sy_d_material", 0]],
		&"confirm":
		[
			["sy_d_order", 1],
			["sy_d_deal_new", -2],
			["sy_d_exchange_ok", 1],
			["sy_d_deal_used", 0],
			["sy_d_c5", -2]
		],
		&"pick": [["sy_d_exchange", 1], ["sy_d_pick_2", -2]],
		&"number": [["sy_d_offer", -2, 0, 15000]],
	},
	# A3 ⑧ 船厂盘点：订单已造好、没有空闲船长——根菜单（船-01）→ 交付确认（船-09）→ 换购（船-02）。
	&"shipyard_order_survey":
	{
		&"facility.shipyard": [["sy_o_root", 0, 0], ["sy_o_root_after", -1]],
		&"confirm":
		[
			["sy_o_finished", 1],
			["sy_o_exchange_ok", 1],
			["sy_o_flagship", 1],
			["sy_o_confirm_4", -2]
		],
		&"pick": [["sy_o_exchange", 0], ["sy_o_pick_2", -2]],
	},
	# A3 船-11（定稿 21、22）：卖旗舰——名单→选新旗舰→清单卡答否→回名单取消。船同码头盘点（三条、带货带水手）。
	&"shipyard_sell_survey":
	{
		&"facility.shipyard": [["sy_s_root", 3, 3], ["sy_s_end", -1]],
		&"pick": [["sy_s_list", 0], ["sy_s_flagship", 0], ["sy_s_back", -2]],
		&"confirm": [["sy_s_card", 0]],
	},
	# A3 ⑧ 船厂待核盘点：订单未完工（船-09 等待天数）、改造→火炮（船-14 炮型表→数量→金额卡答否）、工业投资（船-15）。
	&"shipyard_misc_survey":
	{
		&"facility.shipyard":
		[["sy_m_new", 0, 0], ["sy_m_remodel", 4, 4], ["sy_m_invest", 5, 5], ["sy_m_end", -1]],
		&"shipyard.remodel": [["sy_m_remodel", 1, 1], ["sy_m_remodel_back", -2]],
		&"pick": [["sy_m_gun_ship", 0], ["sy_m_gun_ship_back", -2]],
		&"fleet.cannon": [["sy_m_cannon", 0], ["sy_m_cannon_back", -2]],
		&"number": [["sy_m_gun_number", 2, 0, 2], ["sy_m_invest_number", -2, 0, 10000]],
		&"confirm": [["sy_m_gun_confirm", 0], ["sy_m_confirm_2", -2]],
	},
	# A3 船-15 交易所投资（主导 11-21：与工业投资同卡，两处都拍）：根菜单“投资”→ 数量卡拨到 1,000 拍完取消（拨 10,000，看得清拟投浅色）。
	&"market_invest_survey":
	{
		&"facility.market": [["mk_i_root", 2, 2], ["mk_i_end", -1]],
		&"number": [["mk_i_number", -2, 0, 10000]],
	},
	# A3 船-13（定稿 25、26）：改造→船首像→选圣若昂号→名单（帧 25，焦点移到独角兽）→购买确认卡（帧 26）答否→
	# 回名单取消→回选船取消→回改造菜单取消→离开。旗舰已装海兽（第 1 行“已装备”）。
	&"shipyard_figurehead_survey":
	{
		&"facility.shipyard": [["sy_f_root", 4, 4], ["sy_f_end", -1]],
		&"shipyard.remodel": [["sy_f_remodel", 0, 0], ["sy_f_remodel_back", -2]],
		&"pick":
		[["sy_f_ship", 0], ["sy_f_list", 2, 2], ["sy_f_list_lion", -2, 3], ["sy_f_ship_back", -2]],
		&"confirm": [["sy_f_confirm", 0]],
	},
}


## 合成状态：订单（预备船位一条待交付的船，已造好或还差 5 天）；投资夹具让本港不当首都，才出数量卡。
static func prepare(screen: String, session: GameSession, port_id: int) -> void:
	var state: GameState = session.ctx.state
	if screen in ["shipyard_order_survey", "shipyard_misc_survey"]:
		var yard: FleetService = session.ctx.services.fleet
		var order_uid: int = yard.acquire_ship_at(5, ShipRules.ACTIVE_CAPACITY, false, &"fixture")
		var ordered: bool = yard.prepare_ship(order_uid, 0, 50, port_id)
		var yard_port: PortState = state.port(port_id)
		yard_port.order_days = 0 if screen == "shipyard_order_survey" else 5
		print("NK2_HD_FIXTURE_ORDER ", order_uid, " ", ordered, " ", yard_port.order_days)
	if screen == "shipyard_deal_survey":
		_deal_fleet(session, state)
	if screen == "shipyard_figurehead_survey":
		# 船-13 夹具：现金同定稿帧 25（2 金块 4,580 金币）；本港商业 450 → 五款（海兽到鹰）；旗舰已装海兽。
		state.player.money = 24580
		state.port(port_id).commerce = 450
		var flagship: ShipInventory = ShipRules.inventory(
			state, state.player_fleet().ships[0].ship_uid
		)
		if flagship != null:
			flagship.figurehead = 1
	if screen == "shipyard_misc_survey":
		# A3 船-14：旗舰先装 4 门散弹炮（6 型），炮型表“现装”列有数、选加农炮时出换型红字。
		var armed: FleetShip = session.ctx.services.fleet.descriptor(
			state.player_fleet().ships[0].ship_uid
		)
		if armed != null:
			armed.cannon_type = 6
			armed.cannons = 4
	if screen in ["shipyard_misc_survey", "market_invest_survey"]:
		for capital: NationState in state.nations:
			if capital.capital_port_id == port_id:
				capital.capital_port_id = -1


## 船-05 夹具：现金同定稿帧 23（2 金块 4,580 金币）；一位会计（压价建议）；船队补满 10 条逼出换购，
## 第 2 条取名“圣若昂号”（开价卡“旧船折价（圣若昂号）”）。
static func _deal_fleet(session: GameSession, state: GameState) -> void:
	state.player.money = 24580
	for person: Person in state.persons:
		if person != null and person.id != state.player.hero_id and person.id > 0:
			state.party.person_ids[0] = person.id
			person.post = Person.Post.ACCOUNTANT
			break
	var fleet: FleetService = session.ctx.services.fleet
	for slot: int in range(1, ShipRules.ACTIVE_CAPACITY):
		var uid: int = fleet.acquire_ship_at(0, slot, false, &"fixture")
		fleet.prepare_ship(uid, 0, 50)
		if slot == 1 and state.ship(uid) != null:
			state.ship(uid).custom_name = "圣若昂号"
