# 验收：无（RC-280，RCW-0161：村落赠礼后顶栏食物仍是旧值，打开搜索结果才更新）
# 真实会话在海上（登陆点也是海上顶栏）：赠礼扣粮、掠夺分粮、伤亡减员之后不等别的画面，
# 顶栏资源条与舰队栏水手数当场等于模型值。
extends UiWalkTest


func test_gift_plunder_and_casualties_refresh_the_hud_at_once() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	var coordinator: GameUiCoordinator = main.presentation
	# 开局主角没有船（同 test_rc076）：按造船厂获得路径给一艘，主角任船长、配满船员；出港后算出航中。
	var fleet: FleetService = ctx.services.fleet
	var type_id: int = data.table(&"ship_types")[0]["id"]
	var uid: int = fleet.acquire_ship_at(type_id, 0)
	var inventory: ShipInventory = ShipRules.inventory(ctx.state, uid)
	inventory.captain_id = ctx.state.player.hero_id
	var ship: FleetShip = fleet.descriptor(uid)
	ship.crew = ctx.state.ship(uid).crew_capacity
	ship.activity = 1
	ctx.state.world.current_port_id = -1
	coordinator._update_hud()
	await get_tree().process_frame
	# 赠礼：LandingFlow.gift 走 apply_world_inventory 扣 20。
	inventory.food = 100
	coordinator._update_hud()
	ctx.services.fleet.apply_world_inventory(ship.ship_uid, {"food": inventory.food - 20})
	_assert_sea_fields(coordinator, "赠礼")
	# 掠夺：分粮走 assign_cargo_pool。
	var pool: ShipCargoPool = ShipCargoPool.new()
	var food: ShipCargoAmount = ShipCargoAmount.new(&"food", -1, 50)
	pool.items.append(food)
	var aboard: ShipCargoPool = ShipCargoPool.read_inventory(inventory, true)
	var before: int = inventory.food
	var limit: int = pool.limit(aboard, food, ctx.state.ship(uid).cargo_capacity)
	assert_gt(limit, 0, "船上还装得下")
	ctx.services.fleet.assign_cargo_pool(ship.ship_uid, pool, aboard, food, mini(limit, 50))
	assert_ne(inventory.food, before, "掠夺分到了粮")
	_assert_sea_fields(coordinator, "掠夺")
	# 伤亡：set_casualty_crew 减员。
	ctx.services.fleet.set_casualty_crew(ship.ship_uid, maxi(1, ship.crew / 2))
	var totals: Array[Vector2i] = HdFleetBar.totals(ctx.state, ctx.state.player_fleet())
	var shown: String = coordinator.hud.fleet_bar.bars[1].value_label.text
	assert_string_contains(shown, str(totals[2].x), "伤亡后舰队栏水手数当场更新")


## 顶栏资源条（不含日期）逐项等于按当前模型重算的值。
func _assert_sea_fields(coordinator: GameUiCoordinator, note: String) -> void:
	var shown: Array[String] = coordinator.hud._sea_fields
	var expected: Array[String] = SeaGauges.bar(session.ctx.state, shown[0], main.ui.label).fields
	assert_eq(shown, expected, "%s后顶栏当场等于模型" % note)
