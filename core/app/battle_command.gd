# K13 AP-1：具体动作键由所属模块契约补充，不使用原版寄存器协议。
class_name BattleCommand
extends RefCounted
var action: StringName
var value: int = 0
var wait_units: int = 0
var cancelled: bool = false
