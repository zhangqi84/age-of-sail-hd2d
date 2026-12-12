# DEC-DUEL-CARDS 暗牌交锋的通用菜单：没有 HD 面板时摊成 CombatOverlay 的一列按钮（fill），
# 有 HD 面板时摊成底部指令按钮（hud_menu；暗牌专用界面 11-19 退役后由它接）；状态条写回合、气与交锋结果。
# 只用已有文案键（卡名、按钮、推演选项、回合、气、格挡），数字原样拼接，不新增界面文字。
class_name DuelClashMenu
extends RefCounted

const PLAY: StringName = DuelClashSpec.PLAY
const PASS: StringName = DuelClashSpec.PASS
const PREDICT: StringName = DuelClashSpec.PREDICT
const CANCEL: StringName = &"cancel"
const GAP: String = "　"


## 按询问种类填按钮：扣牌询问列手牌（不可出的置灰）与“不出”；推演询问列四类与取消。
static func fill(overlay: CombatOverlay, spec: DuelClashSpec) -> void:
	overlay.begin()
	if spec.asking == DuelClashSpec.ASK_PREDICT:
		for index: int in DuelClashSpec.PREDICT_KINDS.size():
			var kind: StringName = DuelClashSpec.PREDICT_KINDS[index]
			var key: String = "duel.predict." + ("pass" if kind == &"" else String(kind))
			overlay.add_button(overlay.label(TextRef.ui(key)), PREDICT, index)
		overlay.add_button(overlay.label(TextRef.ui("common.cancel")), CANCEL, 0)
	else:
		for index: int in spec.hand.size():
			overlay.add_button(
				card_label(spec, index, overlay.label), PLAY, index, spec.playable[index]
			)
		overlay.add_button(overlay.label(TextRef.ui("duel.button.pass")), PASS, 0)
	overlay.status.text = status(spec, overlay.label)
	overlay.focus_first()


## HD 面板的底部指令：选项与 fill 一一对应（同动作、同值、同置灰），作答同样经 answer。
## 过渡件（主导 11-19）：玩家走不到（GameMain 固定甲板读招），只供还用 core 默认暗牌规则的走查用例作答；
## 随 core 退役（DuelClashFlow 删除）一起删。
static func hud_menu(spec: DuelClashSpec, label: Callable) -> CombatHudMenu:
	var menu: CombatHudMenu = CombatHudMenu.new()
	menu.id = DuelClashSpec.ID
	if spec.asking == DuelClashSpec.ASK_PREDICT:
		for index: int in DuelClashSpec.PREDICT_KINDS.size():
			var kind: StringName = DuelClashSpec.PREDICT_KINDS[index]
			var key: String = "duel.predict." + ("pass" if kind == &"" else String(kind))
			menu.options.append(
				CombatHudOption.make(str(label.call(TextRef.ui(key))), PREDICT, index)
			)
		menu.options.append(
			CombatHudOption.make(str(label.call(TextRef.ui("common.cancel"))), CANCEL, 0)
		)
	else:
		for index: int in spec.hand.size():
			menu.options.append(
				CombatHudOption.make(
					card_label(spec, index, label), PLAY, index, spec.playable[index]
				)
			)
		menu.options.append(
			CombatHudOption.make(str(label.call(TextRef.ui("duel.button.pass"))), PASS, 0)
		)
	return menu


## 按钮上的一张牌：卡名，攻击牌接伤害（多段写“×段数”），防御牌接格挡值。
static func card_label(spec: DuelClashSpec, index: int, label: Callable) -> String:
	var text: String = card_name(spec.hand[index], label)
	if spec.hits[index] > 0:
		text += " %d" % spec.damage_first[index]
		if spec.hits[index] > 1:
			text += "×%d" % spec.hits[index]
	elif spec.blocks[index] > 0:
		text += " %s%d" % [label.call(TextRef.ui("duel.state.block")), spec.blocks[index]]
	return text


static func card_name(id: StringName, label: Callable) -> String:
	if id == DuelClashCatalog.PASS:
		return label.call(TextRef.ui("duel.button.pass"))
	return label.call(TextRef.ui("duel.card.%s.name" % id))


## 询问时的状态条：回合、气；推演询问换成提问；“先看后出”时附上对手扣下的牌。
static func status(spec: DuelClashSpec, label: Callable) -> String:
	if spec.asking == DuelClashSpec.ASK_PREDICT:
		return label.call(TextRef.ui("duel.predict.prompt"))
	var text: String = label.call(TextRef.ui("duel.hud.round", [spec.round_number]))
	text += GAP + "%s %d" % [label.call(TextRef.ui("duel.hud.energy")), spec.energy]
	if spec.revealed:
		var hand: String = label.call(TextRef.ui("duel.hud.opponent_hand"))
		text += GAP + "%s %s" % [hand, card_name(spec.revealed_card, label)]
	return text


## 一次交锋的结果（combat.duel_clash，双方按玩家、对手排）：“甲 卡名 对 乙 卡名　-我方失血　-对方失血”。
static func clash_status(names: Array[String], data: Dictionary, label: Callable) -> String:
	var final: Array = data.get("final", [DuelClashCatalog.PASS, DuelClashCatalog.PASS])
	var lost: Array = data.get("lost", [0, 0])
	var sides: Array[String] = []
	for side: int in 2:
		var card: StringName = final[side]
		sides.append("%s %s" % [names[side], card_name(card, label)])
	var text: String = label.call(TextRef.ui("duel.status", sides))
	return text + GAP + label.call(TextRef.ui("duel.hud.clash_result", [lost[0], lost[1]]))


## 菜单按钮 → 回答。认不出的动作返回 null。
static func answer(action: StringName, value: int) -> DuelCommand:
	var result: DuelCommand = DuelCommand.new()
	if action == CANCEL:
		result.cancelled = true
	elif action in [PLAY, PASS, PREDICT]:
		result.action = action
		result.value = value
	else:
		return null
	return result
