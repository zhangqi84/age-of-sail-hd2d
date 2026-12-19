# K13 AP-1：具体动作键由所属模块契约补充，不使用原版寄存器协议。
class_name SeaCommand
extends RefCounted
var action: StringName
# info：独立MENU26情报入口，只在海上及登陆状态使用。
# organization/command：海上侧栏MENU27（人事）/MENU28（指令），#326。
var value: int = 0
## #1904：仅手动 move 可有精细航向。零向量沿用八向，非零为主轴绝对值 1024 的格内位移方向。
var course: Vector2i = Vector2i.ZERO
var wait_units: int = 0
var cancelled: bool = false
