# HD 单挑界面的只读状态（docs/art/ui-hd2d.md §6.9）。由单挑视图整份发给 HdDuelHud.show_state。
class_name DuelHudState
extends RefCounted

## 回合牌显示的交锋序号（从 1 起；0 表示尚未交锋，回合牌隐藏）。
var exchange: int = 0
var max_exchanges: int = 0
## 我方在左，对手在右。
var player: DuelHudSide
var opponent: DuelHudSide
var message: String = ""
var menu: CombatHudMenu
