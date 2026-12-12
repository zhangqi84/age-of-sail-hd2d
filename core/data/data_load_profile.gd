## #75：可选装载观测接口；core不读平台时钟或环境变量。调用方可注入派生实现。
class_name DataLoadProfile
extends RefCounted


func mark(_stage: String) -> void:
	pass


func finish() -> void:
	pass
