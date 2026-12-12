# #82：余额与海战胜负分开；20交换超时不等于胜利。
class_name DuelOutcome
extends RefCounted
var balance: int = 100
var exchanges: int = 0
var midpoint_success: bool = false
var result_code: int = 0
var flow_result: FlowResult = FlowResult.make()
