# RC-475：P0 走查在甲板读招牌桌（HdDuelDeckBoard，生产单挑规则）上的操作，供 UiWalker 调用。
# 像玩家一样用当前设备操作：摊牌时点牌堆／按确认洗牌发牌；出牌询问时鼠标点牌再点“出牌”钮，键盘左右移到那张、
# 确认选中、再确认出牌；终局点“继续”；取消是 Esc／右键，应收起选中的牌。
class_name UiDeckWalk
extends RefCounted

## 牌桌出这么多次牌还没分出胜负就收手（保险；正式装配回归 test_duel_deck_formal_flow 同一出法一般二三十手内终局）。
const ASKS: int = 80


## step 用的记录：洗过牌、出过几次牌、试过取消、到过终局。
static func new_log() -> Dictionary:
	return {"asks": 0, "dealt": false, "cancel_tried": false, "result": false}


## 走查策略的一步（kind() 为 &"deck" 时调用）：摊牌时洗牌发牌；第一次询问先选中再取消（Esc／右键），
## 之后出最靠前的一项（够得着的牌、上前、其余），直到终局点“继续”。
static func step(w: UiWalker, log: Dictionary) -> Dictionary:
	var table: HdDuelDeckBoard = board(w)
	if table.deal_waiting:
		log["dealt"] = true
		w.where = "单挑/摊牌"
		return {"op": UiWalker.PICK, "value": 0}
	if result_shown(w):
		log["result"] = true
		w.where = "单挑/终局"
		return {"op": UiWalker.PICK, "value": 0}
	var choices: Array[int] = values(w)
	var asks: int = log["asks"]
	w.where = "单挑/牌桌第 %d 问" % (asks + 1)
	if choices.is_empty():
		w.issue("牌桌在等出牌，却没有能出的牌")
		w.stopped = true
		return {"op": UiWalker.CANCEL}
	if not log["cancel_tried"]:
		log["cancel_tried"] = true
		var first: int = choices[0]
		var check: Callable = func() -> void:
			await select(w, first)
			if table.hand.selected != first:
				w.issue("没选中牌桌第 %d 项" % first)
			await w.act({"op": UiWalker.CANCEL})
		return {"op": UiWalker.CALL, "call": check}
	log["asks"] = asks + 1
	if asks + 1 > ASKS:
		w.issue("牌桌出了 %d 次牌还没分出胜负" % ASKS)
		w.stopped = true
		return {"op": UiWalker.CANCEL}
	return {"op": UiWalker.PICK, "value": choices[0]}


## 牌桌；不在画面上时为空。
static func board(w: UiWalker) -> HdDuelDeckBoard:
	var host: CombatViewHost = w.main.combat_host
	if host == null or not host.duel is Hd2dDuelView:
		return null
	var found: HdDuelDeckBoard = (host.duel as Hd2dDuelView).deck
	return found if is_instance_valid(found) and found.is_visible_in_tree() else null


## 牌桌在等玩家：摊牌等洗牌、出牌询问、终局结果卷轴。
static func waiting(w: UiWalker) -> bool:
	var table: HdDuelDeckBoard = board(w)
	if table == null or table.paused:
		return false
	if table.deal_waiting:
		return table.pool.waiting and not table.pool.busy
	return table.waiting and (table.hand.active or result_shown(w))


static func result_shown(w: UiWalker) -> bool:
	var table: HdDuelDeckBoard = board(w)
	if table == null:
		return false
	var button: Button = table.get(&"_result_button")
	return button.is_visible_in_tree()


## 可选的项（托盘里的下标），按玩家常用的顺序：够得着的牌、上前圆钮、其余能出的。
## 摊牌等洗牌、终局卷轴时只有一项 0（洗牌、继续）。
static func values(w: UiWalker) -> Array[int]:
	var table: HdDuelDeckBoard = board(w)
	var result: Array[int] = []
	if table == null:
		return result
	if table.deal_waiting or result_shown(w):
		result.append(0)
		return result
	var hand: HdDuelDeckHand = table.hand
	var spec: DeckDuelSpec = table.get(&"_spec")
	var forward: int = spec.actions.find(DeckDuelSide.FORWARD) if spec != null else -1
	var discs: Array[int] = []
	var rest: Array[int] = []
	for index: int in hand.items.size():
		if not hand._playable(index):
			continue
		var card: HdDuelDeckCard = hand.items[index] as HdDuelDeckCard
		if card != null and not card.far:
			result.append(index)
		elif card == null and (hand.items[index] as HdDuelDeckRound).action == forward:
			discs.append(index)
		else:
			rest.append(index)
	result.append_array(discs)
	result.append_array(rest)
	return result


## 按一项：摊牌时洗牌发牌；终局点“继续”；出牌询问时选中第 value 项再出。
static func pick(w: UiWalker, value: int) -> void:
	var table: HdDuelDeckBoard = board(w)
	if table.deal_waiting:
		if w.mode == &"mouse":
			await w.click(table.pool)
		else:
			await w.key(&"app_confirm")
		if is_instance_valid(table) and table.deal_waiting:
			w.issue("摊牌时%s没有洗牌发牌" % ("点牌堆" if w.mode == &"mouse" else "按确认"))
		return
	if result_shown(w):
		var button: Button = table.get(&"_result_button")
		await w.press(button)
		if is_instance_valid(table) and table.waiting:
			w.issue("终局点“继续”没有反应")
		return
	var hand: HdDuelDeckHand = table.hand
	if value < 0 or value >= hand.items.size() or not hand._playable(value):
		w.issue("牌桌第 %d 项不存在或不能出" % value)
		return
	await select(w, value)
	if hand.selected != value:
		w.issue("没选中牌桌第 %d 项（选中 %d）" % [value, hand.selected])
		return
	if w.mode == &"mouse":
		await w.click(hand.confirm_button)
	else:
		await w.key(&"app_confirm")
	if is_instance_valid(table) and table.waiting and hand.active:
		w.issue("选中第 %d 项后出牌没有反应" % value)


## 只选中第 value 项、不出：鼠标点那张牌或圆钮；键盘左右移到它再按确认。
static func select(w: UiWalker, value: int) -> void:
	var hand: HdDuelDeckHand = board(w).hand
	var item: Control = hand.items[value]
	if w.mode == &"mouse":
		if not item.is_visible_in_tree():
			w.issue("要点的牌不可见：%s" % item.name)
			return
		await w._mouse_button(
			item.get_global_transform_with_canvas() * _point(hand, item), MOUSE_BUTTON_LEFT
		)
		await w._settle()
		return
	for step: int in hand.items.size() + 1:
		if hand.hover == value:
			break
		await w.key(&"app_right" if hand.hover < value else &"app_left")
	if hand.hover != value:
		w.issue("键盘移不到牌桌第 %d 项" % value)
	await w.key(&"app_confirm")


## 取消：键盘 Esc、鼠标右键，都应收起选中的牌。
static func cancel(w: UiWalker) -> void:
	var hand: HdDuelDeckHand = board(w).hand
	if w.mode == &"mouse":
		await w._right_click(w.main.get_viewport().get_visible_rect().get_center())
		await w._settle()
	else:
		await w.key(&"app_cancel")
	if hand.selected >= 0:
		w.issue("牌桌上%s没有收起选中的牌" % ("右键" if w.mode == &"mouse" else "Esc"))


## 手牌扇形排开、右邻压着右半边：点牌左四分之一处（最右一张点中间）；圆钮点圆心。
static func _point(hand: HdDuelDeckHand, item: Control) -> Vector2:
	var card: HdDuelDeckCard = item as HdDuelDeckCard
	if card == null:
		return item.size * 0.5
	var last: bool = hand.cards.find(card) == hand.cards.size() - 1
	return Vector2(item.size.x * (0.5 if last else 0.25), item.size.y * 0.5)
