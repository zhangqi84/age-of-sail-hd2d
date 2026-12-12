# 验收：无（测试工具：等待循环按游戏时间设上限）
# 无头跑 GUT 时帧率不封顶：快机器（Mac M4）上每个处理帧只过零点几毫秒的游戏时间，
# “最多等 N 个处理帧”在快机器上折合的游戏时间远短于慢机器。#1828 起单挑有垫步、重受击这类长动画，
# 按处理帧数设的上限在本机会先于动画放完用尽（RC-483 本机复跑时三条用例卡死）。改为累加每帧的游戏时间
# （get_process_delta_time，已含 Engine.time_scale），到秒数上限才放弃；机器快慢只影响墙钟，不影响判定。
# 用法：var budget := GameTimeBudget.new(秒)；
# while budget.left(): await tree.process_frame; budget.spend(node)
class_name GameTimeBudget
extends RefCounted

## 上限（游戏秒）。
var limit: float = 0.0
## 已过的游戏时间（秒）。
var spent: float = 0.0


func _init(seconds: float) -> void:
	limit = seconds


## 还没到上限。
func left() -> bool:
	return spent < limit


## 记下 node 所在树刚过完的这一帧的游戏时间。
func spend(node: Node) -> void:
	spent += node.get_process_delta_time()
