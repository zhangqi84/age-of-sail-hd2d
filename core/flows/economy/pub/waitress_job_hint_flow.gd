# STORY-27：女侍“探听情报 → 工作的情报”，中文2C12F..2C423（2fd9:719f）。
# 按公共任务V6分派十二种提示；见 docs/research/waitress-job-hint.md §2。
# 只有mode 1/2/6抽一次R150；只有mode 11找到宝物写好感与CB0令牌；mode 4/12转委托调查。
class_name PubWaitressJobHintFlow
extends RefCounted

## 中文2C3D2..2C3FB：原版只扫港号0..39的市场记录；扩展港排在原版之后（R9）。
const ORIGINAL_MARKET_SCAN: int = 40
## 消息385..397（0x181..0x18D）的地区名只有十三个。
const REGION_NAMES: int = 13
const UNKNOWN: int = 399  # 0x18F“对不起，不知道。”


static func run(d: FacilityDialog, npc: PubNpc, port_id: int) -> FlowResult:
	var ctx: FlowContext = d.ctx
	var bank: StoryVars = StoryVars.new(d.state.story, &"public")
	var mode: int = TaskRules.number(bank, 6)
	var target: int = IntOps.u8(TaskRules.number(bank, 17))
	var object: int = IntOps.u8(TaskRules.number(bank, 18))
	var here: int = TaskNativeFlow.original_port(ctx, port_id)
	match mode:
		4, 12:
			return await d.services.fleet.request_pub_investigation(ctx, npc.id)
		9:
			await _show(d, PubText.message(586))
		10:
			await _show(d, PubText.message(587))
		11:
			await _treasure(d, npc, target, object)
		5:
			await _show(d, PubText.message(589))
		3:
			# 原版0x24E带{0:s}却只压了消息号（2C12F+0x16A），实机显示待核对；这里按文意填目标港名。
			var port: int = TaskNativeFlow.original(ctx, "port", target)
			var reading: TextRef = ItemUseFlow.port_reading(ctx, port)
			if reading == null:
				Diagnostics.warn(&"pub.waitress_job_port_missing", {"target": target})
				return d.result(true)
			var parts: Array[TextRef] = [
				PubText.message(590, [TaskUi.port(ctx, port)]), reading, PubText.message(594)
			]
			await _show(d, _join(parts))
		7, 8:
			await _residence(d, target, object, here)
		1:
			await _port_region(d, npc, target, here)
		2, 6:
			await _goods_source(d, npc, object)
		_:
			# 原版其他mode不显示文字，只空等一次键（2fd9:71ce）。
			await d.ctx.ui.wait_continue()
	return d.result()


## 中文2C17C..2C1DD：20袋槽按序，每格先查地图（u8(格-V18)==F6）后查宝物；原版找到即追加后回菜单，不等键。
## 现代化改动（DEC-MODERNIZE，藏宝图调查缺口 2）：话题菜单打开时对白框收起，追加的那句看不到，
## 改为单独说一句（多等一次键），同 RC-173。
## 原版空格FF也参与比较（V18=9时会命中空格并显示乱码名），这里跳过空格。
static func _treasure(d: FacilityDialog, npc: PubNpc, target: int, object: int) -> void:
	for identifier: int in d.state.party.item_ids:
		if identifier < 0:
			continue
		var key: String = String(d.ctx.data.key_of(&"items", identifier))
		if not key.begins_with("original:item:"):
			continue
		var ordinal: int = key.get_slice(":", 2).to_int()
		var name: TextRef = TaskUi.item(d.ctx, identifier)
		if IntOps.u8(ordinal - object) == 0xf6:
			await d.ctx.ui.show_text(PubText.message(1018, [name]))
			return
		if ordinal == object:
			await d.ctx.ui.show_text(PubText.message(1019, [name]))
			# 中文2C1B0..2C1DA：与“航海见闻”共用每日令牌，加10封顶100。
			if not d.state.daily.action_condition_64:
				npc.favor = mini(npc.favor + 10, 100)
				d.state.daily.action_condition_64 = true
			return
	await _show(d, PubText.message(588 if target == 255 else 589))


## 中文2C3A6..2C417：目标港是当前港说585；否则“{国}的皇宫/总督府在{港}港。{坐标}的附近。”
static func _residence(d: FacilityDialog, target: int, nation: int, here: int) -> void:
	if target == here:
		await _show(d, PubText.message(585))
		return
	var port: int = TaskNativeFlow.original(d.ctx, "port", target)
	var reading: TextRef = ItemUseFlow.port_reading(d.ctx, port)
	if reading == null or nation >= CombatText.NATION_OFFSETS.size():
		Diagnostics.warn(&"pub.waitress_job_port_missing", {"target": target, "nation": nation})
		return
	var lead: TextRef = PubText.message(
		591 if nation < 4 else 592, [InvestigationText.nation(nation)]
	)
	var parts: Array[TextRef] = [
		lead, PubText.message(593, [TaskUi.port(d.ctx, port)]), reading, PubText.message(594)
	]
	await _show(d, _join(parts))


## 中文2C238..2C2C8：先抽R150，再看魅力+好感或主角bit10；成功说出目标港所在地区。
static func _port_region(d: FacilityDialog, npc: PubNpc, target: int, here: int) -> void:
	if target == here:
		await _show(d, PubText.message(585))
		return
	if not _knows(d, npc):
		await _show(d, PubText.message(UNKNOWN))
		return
	var port: int = TaskNativeFlow.original(d.ctx, "port", target)
	var market: PortState = d.state.port(port)
	if market == null or market.trade_region_id < 0 or market.trade_region_id >= REGION_NAMES:
		Diagnostics.warn(&"pub.waitress_job_port_missing", {"target": target})
		return
	var parts: Array[TextRef] = [
		PubText.message(401, [TaskUi.port(d.ctx, port)]),
		PubText.message(385 + market.trade_region_id),
		PubText.message(402),
	]
	await _show(d, _join(parts))


## 中文2C2CB..2C3A5：同一R150门；先按港号找“特产=V18且Economy≥10×门槛”的首港，
## 没有再找号最小的含V18的地区；都没有说不知道。
static func _goods_source(d: FacilityDialog, npc: PubNpc, object: int) -> void:
	if not _knows(d, npc):
		await _show(d, PubText.message(UNKNOWN))
		return
	var goods_id: int = TaskNativeFlow.original(d.ctx, "goods", object)
	var goods: GoodsDef = d.ctx.data.goods(goods_id)
	if goods == null:
		Diagnostics.warn(&"pub.waitress_job_goods_missing", {"goods": object})
		await _show(d, PubText.message(UNKNOWN))
		return
	for port: int in _scan_ports(d):
		var market: PortState = d.state.port(port)
		if (
			market != null
			and market.specialty_goods_id == goods_id
			and market.specialty_threshold_tens * 10 <= market.commerce
		):
			await _show(d, PubText.message(400, [goods.name, TaskUi.port(d.ctx, port)]))
			return
	for ordinal: int in REGION_NAMES:
		for row: Dictionary in d.ctx.data.table(&"trade_regions"):
			if row["id"] != ordinal or not TradeRegionDef.new(row).goods_ids.has(goods_id):
				continue
			var parts: Array[TextRef] = [
				PubText.message(202, [goods.name]),
				PubText.message(385 + ordinal),
				PubText.message(203),
			]
			await _show(d, _join(parts))
			return
	await _show(d, PubText.message(UNKNOWN))


## 原版港号0..39在前（按原号），扩展港按ID在后。
static func _scan_ports(d: FacilityDialog) -> Array[int]:
	var result: Array[int] = []
	for ordinal: int in ORIGINAL_MARKET_SCAN:
		var port: int = TaskNativeFlow.original(d.ctx, "port", ordinal)
		if port >= 0:
			result.append(port)
	for market: PortState in d.state.ports:
		if TaskNativeFlow.original_port(d.ctx, market.id) < 0:
			result.append(market.id)
	return result


## 先抽R150再判主角bit10（中文2C25D..2C285），抽签不因bit10省略。
static func _knows(d: FacilityDialog, npc: PubNpc) -> bool:
	var roll: int = d.ctx.rng.main.roll(150, &"pub.waitress.job_hint")
	var hero: Person = d.services.economy.hero()
	var charm: int = 0 if hero == null else hero.charm
	return charm + npc.favor > roll or (hero != null and hero.national_command_modifier)


static func _show(d: FacilityDialog, ref: TextRef) -> void:
	await d.ctx.ui.show_text(ref)


## 新框接377e追加的各段，同一页只等一次键。
static func _join(parts: Array[TextRef]) -> TextRef:
	var result: TextRef = parts[0]
	for index: int in range(1, parts.size()):
		result = ItemUseRules.concat(result, parts[index])
	return result
