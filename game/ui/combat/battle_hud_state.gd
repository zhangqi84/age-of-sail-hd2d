# HD 海战界面的只读状态（docs/art/ui-hd2d.md §6.8）。由海战视图在数据变化时整份发给
# HdBattleHud.show_state；面板只按它画，不读 core 状态。
class_name BattleHudState
extends RefCounted

## 回合（BattleState.shown_round）。
var round: int = 0
## 风向序号 0–5，与视图的六向标签同序（↑↗↘↓↙↖）；-1 表示未知。
var wind_direction: int = -1
var wind_strength: int = 0
var own_ships: int = 0
var enemy_ships: int = 0
## 我方里的友军援军艘数（RC-270；own_ships 已含）。
var friend_ships: int = 0
## 我方舰栏：正在下令的船；null 时隐藏。
var own: CombatHudUnit
## 敌舰栏：当前目标或选格光标下的敌船；null 时隐藏。
var enemy: CombatHudUnit
## 最近一条战斗记录（combat.log 的文字）；空串不显示。
var message: String = ""
var menu: CombatHudMenu
## RC-262：胜利后的战利品分配阶段；顶栏换阶段标题、不写回合与舰数，菜单换分配标题。
var spoils: bool = false
## A2 第 1～4 帧：攻击选目标进行中（底部提示条）。
var pick_attacking: bool = false
## 光标下可选目标的动作：0 无，1 炮击，2 接舷（Hd2dBattleTargetPick）；大于 0 时敌舰栏换成羊皮纸目标卡。
var pick_action: int = 0
## 点到不能打的格时提示条临时写的原因；空串写操作提示。
var pick_reason: String = ""
## 接舷钩索标记的屏幕位置（两船中点）；x < 0 不画。
var pick_hook: Vector2 = Vector2(-1, -1)
