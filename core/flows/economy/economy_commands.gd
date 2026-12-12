# K08 EC-1..5：命令只调度流程；未接命令不能伪装成功。
class_name EconomyCommands
extends RefCounted


static func run(
	ctx: FlowContext, facility: StringName, command: StringName, port_id: int
) -> FlowResult:
	if facility in [&"market", &"item_shop"] and command in [&"buy", &"sell"]:
		return await TradeDeskFlow.run(ctx, facility, command, port_id)
	if facility == &"lodge" and command == &"check_in":
		return await LodgeCheckInFlow.run(ctx, port_id)
	if facility == &"lodge" and command == &"rest_until":
		return await LodgeRestUntilFlow.run(ctx, port_id)
	if facility == &"palace" and command == &"meet_ruler":
		return await PalaceMeetRulerFlow.run(ctx, port_id)
	if facility == &"guild" and command == &"job":
		return await GuildJobFlow.run(ctx, port_id)
	if facility == &"church":
		match command:
			&"pray":
				return await ChurchPrayFlow.run(ctx, port_id)
			&"donate":
				return await ChurchDonateFlow.run(ctx, port_id)
	if facility == &"fortune":
		match command:
			&"life":
				return await FortuneLifeFlow.run(ctx, port_id)
			&"career":
				return await FortuneCareerFlow.run(ctx, port_id)
			&"love":
				return await FortuneLoveFlow.run(ctx, port_id)
			&"mates":
				return await FortuneMatesFlow.run(ctx, port_id)
	if facility == &"palace" and command == &"gold":
		return await PalaceGoldFlow.run(ctx, port_id)
	if facility == &"palace" and command == &"ship":
		return await PalaceShipFlow.run(ctx, port_id)
	if facility == &"palace" and command == &"defect":
		return await PalaceDefectFlow.run(ctx, port_id)
	if facility == &"guild" and command == &"country_info":
		return await GuildCountryInfoFlow.run(ctx, port_id)
	if facility == &"lodge" and command == &"port_info":
		return await LodgePortInfoFlow.run(ctx, port_id)
	if facility == &"item_shop" and command == &"buy":
		return await ItemShopBuyFlow.run(ctx, port_id)
	if facility == &"item_shop" and command == &"sell":
		return await ItemShopSellFlow.run(ctx, port_id)
	if facility == &"lodge" and command == &"gossip":
		return await LodgeGossipFlow.run(ctx, port_id)
	if facility == &"harbor":
		match command:
			&"sail":
				return await HarborSailFlow.run(ctx, port_id)
			&"supply":
				return await HarborSupplyFlow.run(ctx, port_id)
			&"moor":
				return await HarborMoorFlow.run(ctx, port_id)
	if facility == &"supply_port":
		match command:
			&"sail":
				return await SupplyPortSailFlow.run(ctx, port_id)
			&"supply":
				return await SupplyPortSupplyFlow.run(ctx, port_id)
			&"rename":
				return await SupplyPortRenameFlow.run(ctx, port_id)
	if facility == &"market":
		if command == &"buy":
			return await BuyFlow.run(ctx, port_id)
		if command == &"sell":
			return await SellFlow.run(ctx, port_id)
		if command == &"invest":
			return await MarketInvestFlow.run(ctx, port_id)
		if command == &"rate":
			return await MarketRateFlow.run(ctx, port_id)
	if facility == &"bank":
		match command:
			&"deposit":
				return await BankDepositFlow.run(ctx, port_id)
			&"withdraw":
				return await BankWithdrawFlow.run(ctx, port_id)
			&"borrow":
				return await BankBorrowFlow.run(ctx, port_id)
			&"repay":
				return await BankRepayFlow.run(ctx, port_id)
	if facility == &"shipyard":
		if not ctx.services.economy.can_enter_shipyard():
			await ShipyardUi.message(ctx, 249)
			var denied: FlowResult = FlowResult.make(FlowResult.Kind.CANCELLED)
			denied.data["shipyard_expelled"] = true
			return denied
		match command:
			&"new", &"new_ship":
				return await ShipyardNewFlow.run(ctx, port_id)
			&"used", &"used_ship":
				return await ShipyardUsedFlow.run(ctx, port_id)
			&"repair":
				return await ShipyardRepairFlow.run(ctx, port_id)
			&"sell":
				return await ShipyardSellFlow.run(ctx, port_id)
			&"remodel":
				return await ShipyardRemodelFlow.run(ctx, port_id)
			&"invest":
				return await ShipyardInvestFlow.run(ctx, port_id)
	if facility == &"pub":
		match command:
			&"recruit_crew":
				return await PubRecruitCrewFlow.run(ctx, port_id)
			&"dismiss_crew":
				return await PubDismissCrewFlow.run(ctx, port_id)
			&"treat":
				return await PubTreatFlow.run(ctx, port_id)
			&"meet":
				return await PubMeetFlow.run(ctx, port_id)
			&"waitress":
				return await PubWaitressFlow.run(ctx, port_id)
			&"gamble":
				return await PubGambleFlow.run(ctx, port_id)
	Diagnostics.error(
		&"economy.command_not_implemented", {"facility": facility, "command": command}
	)
	return FlowResult.make(FlowResult.Kind.CANCELLED)
