# DEC-DUEL-CARDS 重做稿：暗牌交锋的测试出牌策略；其余询问仍按脚本应答。
# attack 出手里第一张能出的攻招，没有就不出；first 出第一张能出的牌；pass 总是不出。
class_name ClashDuelPolicy
extends ScriptedInteraction

const ATTACK: StringName = &"attack"
const FIRST: StringName = &"first"
const PASS: StringName = &"pass"

var mode: StringName = ATTACK
var catalog: DuelClashCatalog = DuelClashCatalog.standard()
## 每次优先出的牌（在手且能出时）。
var opening: Array[StringName] = []
## 第一次询问先回一次取消。
var cancel_first: bool = false
## 推演询问的回答（DuelClashSpec.PREDICT_KINDS 下标）；-1 先取消一次再按 0 回答。
var predict_answer: int = 0
var specs: Array[DuelClashSpec] = []


func _init(policy: StringName, failure: Callable, answers: Array[Dictionary] = []) -> void:
	super(answers, failure)
	mode = policy


func duel_input(spec: DuelInputSpec) -> DuelCommand:
	var turn: DuelClashSpec = spec as DuelClashSpec
	if turn == null:
		return await super(spec)
	specs.append(turn)
	var command: DuelCommand = DuelCommand.new()
	if cancel_first:
		cancel_first = false
		command.cancelled = true
		return command
	if turn.asking == DuelClashSpec.ASK_PREDICT:
		if predict_answer < 0:
			predict_answer = 0
			command.cancelled = true
			return command
		command.action = DuelClashSpec.PREDICT
		command.value = predict_answer
		return command
	var index: int = _choose(turn)
	command.action = DuelClashSpec.PLAY if index >= 0 else DuelClashSpec.PASS
	command.value = index
	return command


func _choose(turn: DuelClashSpec) -> int:
	for id: StringName in opening:
		var at: int = turn.hand.find(id)
		if at >= 0 and turn.playable[at]:
			return at
	if mode == PASS:
		return -1
	for index: int in turn.hand.size():
		if not turn.playable[index]:
			continue
		if mode == FIRST or catalog.kind_of(turn.hand[index]) == DuelClashCatalog.ATTACK:
			return index
	return -1
