# 需求：单挑甲板读招（用户 2026-11-09 定 v3）   验收：无（docs/design/duel-deck.md §1 流程用例的出牌策略）
# 测试用出牌策略：有够得着的攻击牌就出推动最大的，否则进步；其余询问按脚本应答。
class_name DeckDuelPolicy
extends ScriptedInteraction

## 第一次询问先回一次取消。
var cancel_first: bool = false
## 有主动特技时先用掉。
var use_skill: bool = false
var specs: Array[DeckDuelSpec] = []


func duel_input(spec: DuelInputSpec) -> DuelCommand:
	var turn: DeckDuelSpec = spec as DeckDuelSpec
	if turn == null:
		return await super(spec)
	specs.append(turn)
	var command: DuelCommand = DuelCommand.new()
	if cancel_first:
		cancel_first = false
		command.cancelled = true
		return command
	if use_skill and turn.skill_uses > 0 and turn.revealed.is_empty():
		command.action = DeckDuelSpec.SKILL
		return command
	command.action = DeckDuelSpec.PLAY
	command.value = _choose(turn)
	return command


static func _choose(turn: DeckDuelSpec) -> int:
	var best: int = turn.actions.find(DeckDuelSide.FORWARD)
	var best_push: int = -1
	for index: int in turn.actions.size():
		var row: Dictionary = turn.cards.get(turn.actions[index], {})
		if DeckDuelRules.kind(row) != DeckDuelRules.ATTACK:
			continue
		if DeckDuelCatalog.number(row, "reach") < turn.distance:
			continue
		var push: int = DeckDuelCatalog.number(row, "push")
		if push > best_push:
			best_push = push
			best = index
	return best
