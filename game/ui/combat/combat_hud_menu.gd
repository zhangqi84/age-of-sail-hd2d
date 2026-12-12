# 战斗界面面板当前要作答的菜单。为 null 表示不在等输入，面板收起指令区并不接键。
class_name CombatHudMenu
extends RefCounted

## 输入规格 id（combat.command、combat.move、combat.turn、combat.pick、duel.attack、duel.defend）。
var id: StringName = &""
var options: Array[CombatHudOption] = []
## 地图选格模式：方向键发 &"grid"（值同 CombatOverlay：右 0x1c、左 0x1d、上 0x1e、下 0x1f），
## 确认键发 &"pick"；其余模式方向键只在选项间移焦点。
var grid: bool = false
## 取消键发 &"cancel"；单挑的取消会被流程忽略，仍照发。
var cancellable: bool = true
## 菜单行不抢焦点：方向键和确认键管地图光标（海战移动），行只用鼠标点。
var rows_idle: bool = false
## 只显示不接键（A2 帧 11、12：撤退问句与离场演出时菜单留在原处）。
var held: bool = false
