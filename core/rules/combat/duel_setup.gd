# #82：临时入口参数；mode=1玩家在边0，mode=0玩家在边1。
class_name DuelSetup
extends RefCounted
var player_id: int = -1
var opponent_id: int = -1
var mode: int = 1
var naval: bool = false
var battle: BattleState
var target: BattleUnit
## DEC-DUEL-CARDS §11.4：对手是海盗舰队旗舰船长时按海盗首领 BOSS 配牌、名器与被动。
var pirate_leader: bool = false
## 甲板读招摆拍用（拍图夹具 --start-balance / --start-momentum）：开局余额（玩家视角，-1 为不改）与玩家气势。
## 正式流程不设。
var debug_balance: int = -1
var debug_momentum: int = 0


## 中文17B98/17C93/17DBA：mode1玩家边0，mode0玩家边1。
func player_side() -> int:
	return 0 if mode == 1 else 1
