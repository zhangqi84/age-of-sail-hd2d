# MOD-13:EFFECTIVE:R03：菜单/选择外层轮询每单位消耗一次 R100。
class_name UiPort
extends RefCounted
# 逐类依据见 docs/research/input-wait-rng.md：原版取键例程 1fea:336c 的六处调用都在“先 R100 再取键”的
# 轮询里——列表选择器 1AC70、菜单包装 194CD（含是/否框 1989C）、姓名输入 35935（与登陆选格 3A0C7 共用
# 1fea:3572）、网格选择器 1B014（任意点目的地 3639B）。其他输入不得推测成相同消费。
# 海战命令/移动/转向/选目标（1000:B8B1、BA28、BB0B→B99C→1fea:4684→442D）、单挑攻防（1fea:14F4/153C→4571
# →442D）与俘获选船（列表 1fea:5BD0）都进这些轮询；菜单循环 3F50 每轮先调 3EE0。
# TODO(needs-research): 18.2Hz时钟与原版真实外层轮询换算待动态确认，本批按#28一比一。
const WAIT_DRAWS: Dictionary[StringName, int] = {
	&"choose": 1,
	&"confirm": 1,
	&"input_name": 1,
	&"map_select": 1,
	&"battle_input": 1,
	&"duel_input": 1,
	&"panel_polled": 1
}
## 已核不取随机的等待：数字输入 AB2A（1000:5597 只查键）、继续标记 2000:47AB（291 处消息等待，
## 定时闪烁加查键；剧情 C7 的处理例程 3e09:510E 只调它）、海上 CA6（1000:6E8C 计时加查键）、
## 城市 1fea:BAC6（只在空闲帧的 B469 取随机，等待本身不另取）。不消费，也不再发未核诊断。
const WAIT_FREE: Array[StringName] = [
	&"input_number", &"show_text", &"sea_input", &"continue", &"city_input", &"panel_continue"
]
## 原版看这些信息时其实停在列表/菜单轮询里：船只/人物信息窗不自带等待，看完回到列表 1fea:5BD0
## （D7E8/D81F、海战 ADA7）；他方人物窗 21A39 后直接问是否；粮食分配 2fd9:0B1F、水手比例 1fea:F49D
## 是 4684 菜单；航海日志多页时翻页走 1fea:38C2→3572（单页只等键，见 _panel_kind）。
const PANEL_POLLED: Array[StringName] = [
	&"fleet.information.ship",
	&"fleet.information.person",
	&"combat.information.person",
	&"sea.attack.person",
	&"city.sidebar.rations",
	&"fleet.crew.ratio",
	&"fleet.information.log",
	# RC-121：航海图全图选格走网格选择器 1B014（每次轮询先 R100，sea-chart-window.md §3.1）。
	&"fleet.information.chart"
]
## 原版这些信息窗自带继续标记 47AB 等待：舰队 1fea:D248、主公 CD71、积载 CECC、建议 D062、
## 发现物 3e09:6710（情报菜单经 681C、登陆搜索 399A0、女侍讲见闻 2BBE6 都进这里）、
## 海战船只 1000:ADDC、只有一支敌舰队时的敌方提督 AEBC、敌舰 AF32、作战表 B0BC、侦察舰队窗 2fd9:0231、王宫港口页 2F0B1。
const PANEL_CONTINUE: Array[StringName] = [
	&"fleet.information.fleet",
	&"fleet.information.lord",
	&"fleet.information.cargo",
	&"fleet.information.advice",
	&"fleet.information.discovery",
	&"world.discovery_card",
	&"pub.waitress.discovery",
	&"combat.information.fleet",
	&"combat.information.admiral",
	&"combat.information.ship",
	&"combat.information.enemy_ship_panel",
	&"combat.information.operations",
	&"voyage.scout.panel",
	&"palace.power.ports",
	# 航海图细图看完 183F9 只等任意键，不取随机（sea-chart-window.md §4）。
	&"fleet.information.chart_detail"
]
## RC-357：本端口向玩家展示过的文字、提问、卡片的累计次数（只读计数，不入存档、不影响随机）。
## 调用方前后对比，判断一段流程有没有出过任何东西。
var presented: int = 0
var _interaction: Interaction
var _rng: RngSet
## C8 追加、尚未经 C7 收尾的当前页；只是表现边界，不入存档，其他任何提问都会结束这一页。
var _page: Array[TextRef] = []


func _init(interaction: Interaction, rng: RngSet) -> void:
	_interaction = interaction
	_rng = rng


func _consume(kind: StringName, units: int) -> void:
	if units < 0:
		Diagnostics.error(&"ui.invalid_wait", {"kind": kind, "units": units})
		return
	if WAIT_DRAWS.has(kind):
		_rng.main.idle_draws(units * WAIT_DRAWS[kind])
	elif kind not in WAIT_FREE:
		# TODO(needs-research): 非菜单输入的等待消费次数尚无逐类合同，保守不消费。
		Diagnostics.warn(&"ui.wait_unverified", {"kind": kind, "units": units})


## CONTRACT 18（剧情 C8）：追加文字，不等待确认，不记等待单位、不消耗随机。
## 连续多条 C8 拼接成同一页，中间不停顿；页由 C7 的 wait_continue 或其他提问结束。
func append_text(ref: TextRef) -> void:
	presented += 1
	_page.append(ref)
	await _interaction.append_text(ref)


## CONTRACT 18（剧情 C7）：显示继续标记并等待确认。中文 DOS 解释器分派表 3e09:5055 的 C7 项
## 3e09:510E 只调继续标记 1fea:490B（2000:47AB），不取随机。
func wait_continue() -> Choice:
	presented += 1
	var page: Array[TextRef] = _page.duplicate()
	_page.clear()
	var result: Choice = await _interaction.wait_continue(page)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "wait_continue"})
		result = Choice.new()
		result.cancelled = true
	_consume(&"continue", result.wait_units)
	return result


## 只读面板按原版那一窗的等待方式分类；表外的面板仍未核（发 ui.wait_unverified）。
func _panel_kind(menu: MenuSpec) -> StringName:
	# A3 信息卡、结果卡、签文卡、证书卡（InfoCardSpec）只读、任意键收起，多是替换原版的一句 show_text：
	# 等待同 show_text，不取随机（不把现代卡片的停留时间算进原版菜单轮询）。
	if menu is InfoCardSpec:
		return &"panel_continue"
	var readonly: bool = menu is TableMenuSpec and not (menu as TableMenuSpec).selectable
	if not (menu is InfoPanelSpec or readonly):
		return &"choose"
	if menu.id == &"fleet.information.log":
		# 237DB：只有一页时 183F9 只等键（1fea:3359→31B2），有翻页按钮才进 38C2 轮询。
		var paged: bool = menu.options.any(
			func(option: MenuOption) -> bool: return option.value != 0
		)
		return &"panel_polled" if paged else &"panel_continue"
	if menu.id in PANEL_POLLED:
		return &"panel_polled"
	if menu.id in PANEL_CONTINUE:
		return &"panel_continue"
	return &"panel"


func choose(menu: MenuSpec) -> Choice:
	presented += 1
	_page.clear()
	var result: Choice = await _interaction.choose(menu)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "choose"})
		result = Choice.new()
		result.cancelled = true
	_consume(_answer_kind(menu, result), result.wait_units)
	return result


## RC-260：环境设定打开设置面板，关上才返回。原版这里是菜单轮询 266CF（每单位先 R100），
## 面板按停留时间同样计等待单位、按 choose 取随机；在面板里调几次不再各算一次作答。
func open_settings() -> Choice:
	_page.clear()
	var result: Choice = await _interaction.open_settings()
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "open_settings"})
		result = Choice.cancel()
	_consume(&"choose", result.wait_units)
	return result


## DEC-CREW-ASSIGN-SCREEN：水手分配画面里定总人数（含取消）等同原版输数 AB2A，不取随机；
## 比例箭头等同舰队“水手比例”1fea:F49D 菜单，按 fleet.crew.ratio 取随机。
func _answer_kind(menu: MenuSpec, result: Choice) -> StringName:
	if menu is CrewAssignSpec:
		if not result.cancelled and not CrewAssignSpec.ratio_of(result.value).is_empty():
			return &"panel_polled"
		return &"input_number"
	return _panel_kind(menu)


## card：HD 皮肤下改用账册清单确认卡，只影响表现，作答语义不变。
func confirm(question: TextRef, card: ConfirmCardSpec = null) -> Choice:
	presented += 1
	_page.clear()
	_interaction.set_confirm_card(card)
	var result: Choice = await _interaction.confirm(question)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "confirm"})
		result = Choice.new()
		result.cancelled = true
	# EN 4529：Esc按否处理；只返回是1/否0，没有取消结果。
	# A3 码-03：带文字钮的卡另可答 LINK（只有 HD 卡会答出，经典皮肤仍只有是／否）。
	var linked: bool = (
		card != null
		and card.link != null
		and not result.cancelled
		and result.value == ConfirmCardSpec.LINK
	)
	result.value = (
		ConfirmCardSpec.LINK if linked else (0 if result.cancelled or result.value == 0 else 1)
	)
	# A3 船-05：议价卡的“算了”（取消键）保留取消，由议价流程直接退回；值仍是 0，其余卡照旧没有取消。
	result.cancelled = (
		result.cancelled and card != null and card.layout == ConfirmCardSpec.LAYOUT_DEAL
	)
	# 中文是/否框 1989C（1fea:47FC）：两项菜单经 194CD 进 1fea:3EE0 轮询，每轮先 R100。
	_consume(&"confirm", result.wait_units)
	return result


## DEC-MODERNIZE（RC-101）：同 confirm，但保留取消（Esc、右键、返回）：取消时 cancelled 为真、value 为 0。
## 只给“取消就该直接离开”的确认用；等待消费与 confirm 相同。card 同 confirm：只影响 HD 表现。
func confirm_cancellable(question: TextRef, card: ConfirmCardSpec = null) -> Choice:
	presented += 1
	_page.clear()
	_interaction.set_confirm_card(card)
	var result: Choice = await _interaction.confirm(question)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "confirm"})
		result = Choice.cancel()
	result.value = 0 if result.cancelled or result.value == 0 else 1
	_consume(&"confirm", result.wait_units)
	return result


## unit：每一份的金币（雇水手每人、补给每桶）；大于 0 时界面显示合计（RC-058），不影响作答。
## initial：输入框初值（RC-064 便利，不改合法范围与提交语义）；负数表示从下限起。
## limit_note：上限为 0 时界面写的原因（RC-074）；为空时界面用通用说明。
## heading、status：面板标题与“现有”说明（羊皮纸卡），只影响表现。
## result_line：数量 → 随数量变化的一行 TextRef（RC-228 改装后的炮），只影响表现。
## rows：标题下的两栏行 [TextRef 标签, TextRef 数值]（A3 船-05 要价、旧船折价），只影响表现；
## 第三项为 true 时是警示行，数值写成红字放在“改装后”下面（A3 船-14 换型替换）。
func input_number(
	prompt: TextRef,
	min_v: int,
	max_v: int,
	unit: int = 0,
	initial: int = -1,
	limit_note: TextRef = null,
	heading: TextRef = null,
	status: TextRef = null,
	result_line: Callable = Callable(),
	rows: Array[Array] = []
) -> Choice:
	presented += 1
	_page.clear()
	_interaction.set_number_heading(heading, status, result_line)
	_interaction.set_number_rows(rows)
	_interaction.set_number_unit(unit)
	_interaction.set_number_initial(initial)
	_interaction.set_number_limit_note(limit_note)
	var result: Choice = await _interaction.input_number(prompt, min_v, max_v)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "input_number"})
		result = Choice.new()
		result.cancelled = true
	_consume(&"input_number", result.wait_units)
	return result


## RC-155/156：画一块只读面板（行数不定，可带图），不等待、不抽随机。面板立即出现，中间的 show_text
## （如 RC-156 老板念船型介绍）期间一直留着，紧接着的 confirm 或 input_number 作答后收起。
## 确认照常画问句；数量输入带面板时只画面板不画问句（原版 2A8EB 画完面板直接输数），prompt 仍作流程标识。
## 面板出现后先来的是别的菜单时面板作废。
func attach_panel(panel: InfoPanelSpec) -> void:
	_interaction.set_prompt_panel(panel)


func input_name(prompt: TextRef, max_cells: int, initial: TextRef = null) -> Choice:
	presented += 1
	_page.clear()
	var result: Choice = await _interaction.input_name(prompt, max_cells, initial)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "input_name"})
		result = Choice.new()
		result.cancelled = true
	_consume(&"input_name", result.wait_units)
	return result


## 契约 29（ART-12）：原版在这里画说话人头像；在随后的文字之前调用，原版关窗处以 NONE 收起。
## 不等待、不记等待单位、不抽随机（随机脸由流程先用 DialogPortrait.random_face 抽好）。
func show_portrait(
	kind: DialogPortrait.Kind,
	id: int = -1,
	slot: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
) -> void:
	presented += 1
	_interaction.show_portrait(kind, id, slot)


## A3 ⑥ 王宫拦截（hostile-entry-palace.md §三）：淡出、停顿、淡入，等演完再往下。
## 原版 59AF 只是延时，不查键、不取随机；这里同样不记等待单位、不抽随机。
func blackout(kind: StringName, delay: int) -> void:
	_page.clear()
	await _interaction.blackout(kind, delay)


## A3 ⑧ 改造舱室一屏的说明（见 CabinSpec）：只交给界面，不等待、不抽随机。
func offer_cabins(spec: CabinSpec) -> void:
	_interaction.set_cabins(spec)


func trade_desk() -> bool:
	return _interaction.trade_desk()


func loot_desk() -> bool:
	return _interaction.loot_desk()


func show_text(ref: TextRef, card: ConfirmCardSpec = null) -> Choice:
	presented += 1
	_page.clear()
	_interaction.set_confirm_card(card)
	var result: Choice = await _interaction.show_text(ref)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "show_text"})
		result = Choice.new()
		result.cancelled = true
	_consume(&"show_text", result.wait_units)
	return result


func pick_on_map(spec: MapPickSpec) -> Choice:
	presented += 1
	_page.clear()
	var result: Choice = await _interaction.pick_on_map(spec)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "pick_on_map"})
		result = Choice.new()
		result.cancelled = true
	# 海战选格都经 1000:B99C→1fea:4684 菜单轮询（攻击 BB0B、敌舰情报 BC37、个别指令选船 BB80、锁定目标
	# BBCD）；侦察 1fea:FE57 直接调 4684；俘获选船是列表 1fea:5BD0。
	_consume(&"map_select", result.wait_units)
	return result


func city_input() -> CityCommand:
	_page.clear()
	var result: CityCommand = await _interaction.city_input()
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "city_input"})
		result = CityCommand.new()
		result.action = &"unavailable"
		result.cancelled = true
	# 空闲帧本身就是原版城市等待（BAC6只在B469取随机），等待单位不另算。
	_consume(&"city_input", result.wait_units)
	return result


func sea_input() -> SeaCommand:
	_page.clear()
	var result: SeaCommand = await _interaction.sea_input()
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "sea_input"})
		result = SeaCommand.new()
		result.cancelled = true
	_consume(&"sea_input", result.wait_units)
	return result


func battle_input(spec: BattleInputSpec) -> BattleCommand:
	_page.clear()
	var result: BattleCommand = await _interaction.battle_input(spec)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "battle_input"})
		result = BattleCommand.new()
		result.cancelled = true
	_consume(&"battle_input", result.wait_units)
	return result


func duel_input(spec: DuelInputSpec) -> DuelCommand:
	_page.clear()
	var result: DuelCommand = await _interaction.duel_input(spec)
	if result == null:
		Diagnostics.error(&"ui.missing_answer", {"kind": "duel_input"})
		result = DuelCommand.new()
		result.cancelled = true
	_consume(&"duel_input", result.wait_units)
	return result
