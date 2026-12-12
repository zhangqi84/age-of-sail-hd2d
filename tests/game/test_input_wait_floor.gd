# 需求：REQ-M13-INPUT、REQ-M03-RNG   验收：ACC-M13-INPUT、ACC-X-RNG-BOUND
# 主导 10-29 选方案 B：原版取键例程 1fea:336c 的轮询先取 R100 再取键，作答再快也至少转一轮。
# 经真实 GameInteraction → UiPort → GameRng：菜单、是/否框、姓名输入、海上选格在宿主时钟不走时
# 各记 1 个等待单位、各取 1 次主域 R100（docs/research/input-wait-rng.md）。
extends HdReleaseTest


class InstantSeaView:
	extends SeaViewBase

	func pick_on_map(_spec: MapPickSpec) -> Choice:
		return Choice.answer(0)


class InstantBattleView:
	extends BattleViewBase

	func request_input(_spec: BattleInputSpec) -> BattleCommand:
		var command: BattleCommand = BattleCommand.new()
		command.action = &"wait"
		return command


class InstantDuelView:
	extends DuelViewBase

	func request_input(_spec: DuelInputSpec) -> DuelCommand:
		var command: DuelCommand = DuelCommand.new()
		command.value = 1
		return command


var host: GameUi
var box: GameTextBox
var input: GameInteraction
var session: GameSession


func before_each() -> void:
	await super.before_each()
	host = GameUi.new()
	host.text_service = TextService.new()
	box = GameTextBox.new()
	add_child_autofree(host)
	add_child_autofree(box)
	input = GameInteraction.new(host, box, func() -> int: return 0)
	session = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.rng.main.set_trace(true)


func after_each() -> void:
	if host.active:
		host.cancel()
	await get_tree().process_frame
	await super.after_each()


func _draws() -> Array[RngTraceEntry]:
	return session.ctx.rng.main.trace()


func _assert_one_more(before: int, answer: Choice, label: String) -> void:
	assert_eq(answer.wait_units, 1, label)
	assert_eq(_draws().size(), before + 1, label)
	var last: RngTraceEntry = _draws()[-1]
	assert_eq(last.bound, 100, label)
	assert_eq(last.tag, &"ui.menu.idle", label)


func test_instant_answers_draw_one_r100_for_every_polled_input() -> void:
	var holder: Array[Choice] = []
	var menu: MenuSpec = MenuSpec.make(&"test")
	menu.options = [MenuOption.make(1, TextRef.ui("test"))]
	var ask_menu: Callable = func() -> void: holder.append(await session.ctx.ui.choose(menu))
	ask_menu.call()
	await get_tree().process_frame
	await RealInput.press(self, host._buttons[0])
	await get_tree().process_frame
	_assert_one_more(0, holder[-1], "菜单")

	var ask_confirm: Callable = func() -> void:
		holder.append(await session.ctx.ui.confirm(TextRef.ui("test")))
	ask_confirm.call()
	await get_tree().process_frame
	await RealInput.press(self, host._buttons[0])
	await get_tree().process_frame
	assert_eq(holder[-1].value, 1)
	_assert_one_more(1, holder[-1], "是/否")

	var ask_name: Callable = func() -> void:
		holder.append(await session.ctx.ui.input_name(TextRef.ui("test"), 6))
	ask_name.call()
	await get_tree().process_frame
	host._edit.text = "船長甲"
	host._accept_edit()
	await get_tree().process_frame
	_assert_one_more(2, holder[-1], "姓名")

	var sea: InstantSeaView = InstantSeaView.new()
	add_child_autofree(sea)
	input.sea_view = sea
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"voyage.destination"
	_assert_one_more(3, await session.ctx.ui.pick_on_map(pick), "海上选格")
	assert_eq(_draws().size(), 4)


## 不轮询取键的输入不保底：数字输入在宿主时钟不走时仍是 0 单位、零抽取。
func test_number_input_keeps_zero_units_and_draws_nothing() -> void:
	var holder: Array[Choice] = []
	var ask: Callable = func() -> void:
		holder.append(await session.ctx.ui.input_number(TextRef.ui("test"), 3, 9))
	ask.call()
	await get_tree().process_frame
	host._number.get_line_edit().text = "5"
	host._accept_edit()
	await get_tree().process_frame
	assert_eq(holder[-1].wait_units, 0)
	assert_eq(_draws().size(), 0)


## 海战命令（1000:B8B1→1fea:46EC）与单挑攻防（1fea:14F4→4571）也进菜单轮询：瞬间作答各记 1 单位、取 1 次。
func test_instant_battle_and_duel_inputs_draw_one_r100() -> void:
	var battle: InstantBattleView = InstantBattleView.new()
	var duel: InstantDuelView = InstantDuelView.new()
	add_child_autofree(battle)
	add_child_autofree(duel)
	input.battle_view = battle
	input.duel_view = duel
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	var command: BattleCommand = await session.ctx.ui.battle_input(spec)
	assert_eq(command.wait_units, 1)
	assert_eq(_draws().size(), 1)
	var duel_spec: DuelInputSpec = DuelInputSpec.new()
	duel_spec.id = &"duel.attack"
	var answer: DuelCommand = await session.ctx.ui.duel_input(duel_spec)
	assert_eq(answer.wait_units, 1)
	assert_eq(_draws().size(), 2)
	for entry: RngTraceEntry in _draws():
		assert_eq(entry.tag, &"ui.menu.idle")
