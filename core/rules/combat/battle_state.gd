# #72：K12独占临时状态，不加入GameState或存档Schema。
class_name BattleState
extends RefCounted

var sides: Array[BattleSide] = []
var map: BattleMap
var round_seq: int = 0
## RC-225：已开始的回合数，只供界面显示；round_seq 是回合内 0..39 的序位，不能当回合数。
var round_number: int = 0
var log: Array[TextRef] = []
var wind_strength: int = 0
var wind_direction: int = 0
var result_code: int = 0
# 中文14FA2/17DBA：仅本海战的对手缓存与推移余额，不进存档。
var duel_balance: int = 100
var duel_opponent_id: int = -1
## 中文149E3、FA0A：逻辑13×12窗口，只在初始化和玩家成功course/转向更新。
var viewport: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(13, 12))
## RC-262：胜利后进入战利品分配（俘船、分货）；只供界面换阶段标题，不影响规则、不进存档。
var spoils: bool = false


## 界面显示的回合数：第一回合开始前（战前对话）也算第 1 回合。
func shown_round() -> int:
	return maxi(round_number, 1)


func center_player() -> void:
	for side: BattleSide in sides:
		if side.is_player and not side.units.is_empty():
			var pos: Vector2i = side.units[0].position
			viewport.position = Vector2i(clampi(pos.x - 6, 0, 39), clampi(pos.y - 6, 0, 36))
			return


func _init() -> void:
	for index: int in 4:
		var side: BattleSide = BattleSide.new()
		side.index = index
		sides.append(side)
