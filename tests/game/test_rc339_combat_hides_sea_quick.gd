# 需求：A2 海上快捷环与靠港钮只在海上航行时响应   验收：无（RC-339、RC-341 回归：海战单挑时海上快捷层与指引层让开）
extends GutTest


func test_host_reports_combat_while_duel_or_battle_mounted() -> void:
	var host: CombatViewHost = autofree(CombatViewHost.new())
	assert_false(host.in_combat(), "没有海战单挑时不算战斗中")
	var duel: DuelViewBase = autofree(DuelViewBase.new())
	host.duel = duel
	assert_true(host.in_combat(), "单挑在场上算战斗中")
	host.duel = null
	var battle: BattleViewBase = autofree(BattleViewBase.new())
	host.battle = battle
	assert_true(host.in_combat(), "海战在场上算战斗中")


func test_quick_link_steps_aside_in_combat() -> void:
	var coordinator: GameUiCoordinator = autofree(GameUiCoordinator.new())
	var host: CombatViewHost = autofree(CombatViewHost.new())
	coordinator.combat_host = host
	var link: SeaQuickLink = autofree(SeaQuickLink.new())
	# 没进场景树，_ready 没把环、靠港钮、纸签挂点收为子节点：单独释放，免得退出时报文字资源泄漏。
	for part: Node in [link.ring, link.dock, link._board]:
		autofree(part)
	link.coordinator = coordinator
	assert_false(link._fighting(), "海上航行时快捷层照常")
	host.duel = autofree(DuelViewBase.new())
	assert_true(link._fighting(), "单挑在场上时快捷层让开")
	assert_false(link._idle(), "单挑在场上时不算空闲：点船不出环、靠港钮不显示")
